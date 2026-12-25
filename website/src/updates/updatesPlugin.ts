import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import type { Plugin } from 'vite';
import { isSafeVersionSegment, loadLocalChangelog, resolveLocalizedChangelog } from './changelogs.ts';
import { parseReleaseMarkdown } from './markdown.ts';
import {
    buildCanaryManifest,
    buildChangelogDocument,
    buildHistoryManifest,
    buildLatestStableManifest,
    createEmptyManifest,
    extractNextLinkUrl,
    parseCanaryManifest,
    parseHistoryManifest,
    parseUpdatesManifest,
    releaseChangelogUrls,
    releasePageUrls,
    selectAllReleases
} from './releases.ts';
import {
    DEFAULT_SITE_URL,
    REPOSITORY_SLUG,
    UPDATES_SCHEMA_VERSION,
    type CanaryReleaseItem,
    type ChannelRelease,
    type HistoryReleaseItem,
    type RenderedCanaryRelease,
    type RenderedStableRelease,
    type SiteUpdatesData,
    type UpdatesManifest
} from './types.ts';

const UPDATES_VIRTUAL_ID = 'virtual:yukari/updates';
const RESOLVED_UPDATES_ID = `\0${UPDATES_VIRTUAL_ID}`;
const CHANGELOG_VIRTUAL_ID = 'virtual:yukari/changelog';
const RESOLVED_CHANGELOG_ID = `\0${CHANGELOG_VIRTUAL_ID}`;
const GITHUB_API_BASE = `https://api.github.com/repos/${REPOSITORY_SLUG}/releases`;
const DEV_CACHE_TTL_MS = 10 * 60 * 1000;
const FETCH_TIMEOUT_MS = 8000;
const MAX_RELEASE_PAGES = 10;

interface ResolvedBundle {
    manifest: UpdatesManifest;
    siteData: SiteUpdatesData;
}

function githubHeaders(): Record<string, string> {
    const headers: Record<string, string> = {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'yukari-website-build',
        'X-GitHub-Api-Version': '2022-11-28'
    };
    const token = process.env.GITHUB_TOKEN ?? process.env.GH_TOKEN;
    if (token) {
        headers.Authorization = `Bearer ${token}`;
    }
    return headers;
}

async function fetchGitHubPage(url: string, allowNotFound = false): Promise<{ data: unknown; nextUrl: string | null }> {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), FETCH_TIMEOUT_MS);
    try {
        const response = await fetch(url, {
            signal: controller.signal,
            headers: githubHeaders()
        });
        if (allowNotFound && response.status === 404) {
            return { data: null, nextUrl: null };
        }
        if (!response.ok) {
            throw new Error(`GitHub API ${response.status} ${response.statusText} for ${url}`);
        }
        return {
            data: await response.json(),
            nextUrl: extractNextLinkUrl(response.headers.get('link'))
        };
    } finally {
        clearTimeout(timer);
    }
}

async function fetchAllGitHubReleases(): Promise<unknown[]> {
    const releases: unknown[] = [];
    let nextUrl: string | null = `${GITHUB_API_BASE}?per_page=100`;
    for (let page = 0; page < MAX_RELEASE_PAGES && nextUrl; page++) {
        const result = await fetchGitHubPage(nextUrl);
        if (!Array.isArray(result.data)) {
            throw new Error('Expected an array from GitHub releases API');
        }
        releases.push(...result.data);
        nextUrl = result.nextUrl;
    }
    return releases;
}

async function readJsonFile<T>(filePath: string, parser: (raw: unknown) => T | null): Promise<T | null> {
    try {
        const raw = await readFile(filePath, 'utf8');
        return parser(JSON.parse(raw));
    } catch {
        return null;
    }
}

async function writeJsonFile(filePath: string, data: unknown): Promise<void> {
    await mkdir(dirname(filePath), { recursive: true });
    await writeFile(filePath, `${JSON.stringify(data, null, 4)}\n`, 'utf8');
}

function isFreshDevCache(manifest: UpdatesManifest): boolean {
    const generatedAt = Date.parse(manifest.generatedAt);
    return !Number.isNaN(generatedAt) && Date.now() - generatedAt < DEV_CACHE_TTL_MS;
}

function toHistorySeed(
    releases: ChannelRelease[],
    existingManifest: UpdatesManifest | null,
    existingHistory: HistoryReleaseItem[] | null,
    siteUrl: string
): Array<{ meta: HistoryReleaseItem; githubNotes: string | null }> {
    if (releases.length > 0) {
        return releases.map(release => ({
            meta: {
                tagName: release.tagName,
                version: release.version,
                name: release.name,
                publishedAt: release.publishedAt,
                breaking: false,
                htmlUrl: release.htmlUrl,
                pageUrl: releasePageUrls(siteUrl, release.version),
                changelogUrl: releaseChangelogUrls(siteUrl, release.version),
                assets: release.assets
            },
            githubNotes: release.notes
        }));
    }
    if (existingHistory && existingHistory.length > 0) {
        return existingHistory.map(item => ({
            meta: item,
            githubNotes:
                existingManifest?.channels.stable?.tagName === item.tagName
                    ? existingManifest.channels.stable.notes
                    : null
        }));
    }
    const legacy = existingManifest?.channels.stable;
    if (!legacy) {
        return [];
    }
    return [
        {
            meta: {
                tagName: legacy.tagName,
                version: legacy.version,
                name: legacy.name,
                publishedAt: legacy.publishedAt,
                breaking: false,
                htmlUrl: legacy.htmlUrl,
                pageUrl: releasePageUrls(siteUrl, legacy.version),
                changelogUrl: releaseChangelogUrls(siteUrl, legacy.version),
                assets: legacy.assets
            },
            githubNotes: legacy.notes
        }
    ];
}

function toCanarySeed(
    releases: ChannelRelease[],
    existingManifest: UpdatesManifest | null,
    existingCanary: CanaryReleaseItem[] | null
): CanaryReleaseItem[] {
    if (releases.length > 0) {
        return releases.map(release => ({
            tagName: release.tagName,
            version: release.version,
            name: release.name,
            publishedAt: release.publishedAt,
            commit: release.commit,
            htmlUrl: release.htmlUrl,
            notes: release.notes,
            assets: release.assets
        }));
    }
    if (existingCanary && existingCanary.length > 0) {
        return existingCanary;
    }
    const legacy = existingManifest?.channels.canary;
    return legacy
        ? [
              {
                  tagName: legacy.tagName,
                  version: legacy.version,
                  name: legacy.name,
                  publishedAt: legacy.publishedAt,
                  commit: legacy.commit,
                  htmlUrl: legacy.htmlUrl,
                  notes: legacy.notes,
                  assets: legacy.assets
              }
          ]
        : [];
}

async function resolveBundle(root: string, isBuild: boolean, siteUrl: string): Promise<ResolvedBundle> {
    const publicDir = resolve(root, 'public');
    const updatesDir = resolve(publicDir, 'updates');
    const changelogsDir = resolve(root, '../changelogs');
    const manifestPath = resolve(publicDir, 'updates.json');
    const historyPath = resolve(updatesDir, 'history.json');
    const canaryPath = resolve(updatesDir, 'canary.json');

    const existingManifest = await readJsonFile(manifestPath, parseUpdatesManifest);
    const existingHistory = await readJsonFile(historyPath, parseHistoryManifest);
    const existingCanary = await readJsonFile(canaryPath, parseCanaryManifest);

    let manifest = existingManifest;
    let fetchedStable: ChannelRelease[] = [];
    let fetchedCanary: ChannelRelease[] = [];

    if (isBuild || !existingManifest || !isFreshDevCache(existingManifest)) {
        try {
            const rawReleases = await fetchAllGitHubReleases();
            let grouped = selectAllReleases(rawReleases);
            if (grouped.stable.length === 0) {
                const latest = await fetchGitHubPage(`${GITHUB_API_BASE}/latest`, true);
                grouped = selectAllReleases(rawReleases, latest.data);
            }
            fetchedStable = grouped.stable;
            fetchedCanary = grouped.canary;
            manifest = {
                schemaVersion: UPDATES_SCHEMA_VERSION,
                generatedAt: new Date().toISOString(),
                repository: REPOSITORY_SLUG,
                channels: {
                    stable: fetchedStable[0] ?? null,
                    canary: fetchedCanary[0] ?? null
                }
            };
            await writeJsonFile(manifestPath, manifest);
        } catch (error) {
            const message = error instanceof Error ? error.message : String(error);
            console.warn(`[yukari:updates] Failed to fetch GitHub releases (${message}); using fallback metadata.`);
            if (!manifest) {
                manifest = createEmptyManifest();
                await writeJsonFile(manifestPath, manifest);
            }
        }
    }

    const resolvedManifest = manifest ?? createEmptyManifest();
    const stableSeed = toHistorySeed(fetchedStable, resolvedManifest, existingHistory?.releases ?? null, siteUrl);
    const canaryItems = toCanarySeed(fetchedCanary, resolvedManifest, existingCanary?.releases ?? null);

    const renderedStable: RenderedStableRelease[] = [];
    const historyItems: HistoryReleaseItem[] = [];

    for (const { meta, githubNotes } of stableSeed) {
        const local = await loadLocalChangelog(changelogsDir, meta.version);
        const en = resolveLocalizedChangelog(local, githubNotes, 'en');
        const zh = resolveLocalizedChangelog(local, githubNotes, 'zh');
        const pageUrl = releasePageUrls(siteUrl, meta.version);
        const changelogUrl = releaseChangelogUrls(siteUrl, meta.version);
        const item: HistoryReleaseItem = {
            ...meta,
            breaking: local.breaking || meta.breaking,
            pageUrl,
            changelogUrl
        };
        historyItems.push(item);

        if (isSafeVersionSegment(meta.version)) {
            await Promise.all([
                writeJsonFile(
                    resolve(updatesDir, 'changelogs', `${meta.version}.en.json`),
                    buildChangelogDocument({
                        version: meta.version,
                        tagName: meta.tagName,
                        locale: 'en',
                        isFallback: en.isFallback,
                        breaking: item.breaking,
                        publishedAt: meta.publishedAt,
                        pageUrl: pageUrl.en,
                        markdown: en.markdown
                    })
                ),
                writeJsonFile(
                    resolve(updatesDir, 'changelogs', `${meta.version}.zh.json`),
                    buildChangelogDocument({
                        version: meta.version,
                        tagName: meta.tagName,
                        locale: 'zh',
                        isFallback: zh.isFallback,
                        breaking: item.breaking,
                        publishedAt: meta.publishedAt,
                        pageUrl: pageUrl.zh,
                        markdown: zh.markdown
                    })
                )
            ]);
        }

        renderedStable.push({
            ...item,
            content: {
                en: { blocks: parseReleaseMarkdown(en.markdown), isFallback: en.isFallback },
                zh: { blocks: parseReleaseMarkdown(zh.markdown), isFallback: zh.isFallback }
            }
        });
    }

    const renderedCanary: RenderedCanaryRelease[] = canaryItems.map(item => ({
        ...item,
        notesBlocks: parseReleaseMarkdown(item.notes)
    }));

    const generatedAt = resolvedManifest.generatedAt;
    await Promise.all([
        writeJsonFile(
            resolve(updatesDir, 'latest.json'),
            buildLatestStableManifest(historyItems[0] ?? null, generatedAt)
        ),
        writeJsonFile(historyPath, buildHistoryManifest(historyItems, generatedAt)),
        writeJsonFile(canaryPath, buildCanaryManifest(canaryItems, generatedAt))
    ]);

    return {
        manifest: resolvedManifest,
        siteData: {
            generatedAt,
            repository: resolvedManifest.repository,
            stable: renderedStable,
            canary: renderedCanary
        }
    };
}

export function yukariUpdatesPlugin(siteUrl?: string): Plugin {
    let root = '.';
    let isBuild = false;
    let bundlePromise: Promise<ResolvedBundle> | null = null;
    const normalizedSiteUrl = siteUrl?.trim().replace(/\/$/, '') || DEFAULT_SITE_URL;

    function ensureBundle(): Promise<ResolvedBundle> {
        bundlePromise ??= resolveBundle(root, isBuild, normalizedSiteUrl);
        return bundlePromise;
    }

    return {
        name: 'yukari:updates',
        configResolved(config) {
            root = config.root;
            isBuild = config.command === 'build';
        },
        async buildStart() {
            await ensureBundle();
        },
        resolveId(id) {
            if (id === UPDATES_VIRTUAL_ID) {
                return RESOLVED_UPDATES_ID;
            }
            if (id === CHANGELOG_VIRTUAL_ID) {
                return RESOLVED_CHANGELOG_ID;
            }
        },
        async load(id) {
            if (id === RESOLVED_UPDATES_ID) {
                const { manifest } = await ensureBundle();
                return `export const updatesManifest = ${JSON.stringify(manifest)};`;
            }
            if (id === RESOLVED_CHANGELOG_ID) {
                const { siteData } = await ensureBundle();
                return `export const changelogData = ${JSON.stringify(siteData)};`;
            }
        }
    };
}
