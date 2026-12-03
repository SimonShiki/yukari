import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import type { Plugin } from 'vite';
import { buildUpdatesManifest, createEmptyManifest, parseUpdatesManifest } from './releases.ts';
import { REPOSITORY_SLUG, type UpdatesManifest } from './types.ts';

const VIRTUAL_MODULE_ID = 'virtual:yukari/updates';
const RESOLVED_VIRTUAL_MODULE_ID = `\0${VIRTUAL_MODULE_ID}`;
const GITHUB_API_BASE = `https://api.github.com/repos/${REPOSITORY_SLUG}/releases`;
const DEV_CACHE_TTL_MS = 10 * 60 * 1000;
const FETCH_TIMEOUT_MS = 8000;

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

async function fetchGitHubJson(url: string, allowNotFound = false): Promise<unknown> {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), FETCH_TIMEOUT_MS);
    try {
        const response = await fetch(url, {
            signal: controller.signal,
            headers: githubHeaders()
        });
        if (allowNotFound && response.status === 404) {
            return null;
        }
        if (!response.ok) {
            throw new Error(`GitHub API ${response.status} ${response.statusText} for ${url}`);
        }
        return response.json();
    } finally {
        clearTimeout(timer);
    }
}

async function readExistingManifest(filePath: string): Promise<UpdatesManifest | null> {
    try {
        const raw = await readFile(filePath, 'utf8');
        return parseUpdatesManifest(JSON.parse(raw));
    } catch {
        return null;
    }
}

async function writeManifestFile(filePath: string, manifest: UpdatesManifest): Promise<void> {
    await mkdir(dirname(filePath), { recursive: true });
    await writeFile(filePath, `${JSON.stringify(manifest, null, 4)}\n`, 'utf8');
}

function isFreshDevCache(manifest: UpdatesManifest): boolean {
    const generatedAt = Date.parse(manifest.generatedAt);
    return !Number.isNaN(generatedAt) && Date.now() - generatedAt < DEV_CACHE_TTL_MS;
}

async function resolveUpdatesManifest(root: string, isBuild: boolean): Promise<UpdatesManifest> {
    const manifestPath = resolve(root, 'public/updates.json');
    const existing = await readExistingManifest(manifestPath);

    if (!isBuild && existing && isFreshDevCache(existing)) {
        return existing;
    }

    try {
        const releasesPayload = await fetchGitHubJson(`${GITHUB_API_BASE}?per_page=30`);
        if (!Array.isArray(releasesPayload)) {
            throw new Error('Expected an array from GitHub releases API');
        }
        const initial = buildUpdatesManifest(releasesPayload);
        const manifest = initial.channels.stable
            ? initial
            : buildUpdatesManifest(releasesPayload, {
                  latestStableRaw: await fetchGitHubJson(`${GITHUB_API_BASE}/latest`, true)
              });
        await writeManifestFile(manifestPath, manifest);
        return manifest;
    } catch (error) {
        const message = error instanceof Error ? error.message : String(error);
        console.warn(`[yukari:updates] Failed to fetch GitHub releases (${message}); using fallback metadata.`);
        if (existing) {
            return existing;
        }
        const empty = createEmptyManifest();
        await writeManifestFile(manifestPath, empty);
        return empty;
    }
}

export function yukariUpdatesPlugin(): Plugin {
    let root = '.';
    let isBuild = false;
    let manifestPromise: Promise<UpdatesManifest> | null = null;

    function ensureManifest(): Promise<UpdatesManifest> {
        manifestPromise ??= resolveUpdatesManifest(root, isBuild);
        return manifestPromise;
    }

    return {
        name: 'yukari:updates',
        configResolved(config) {
            root = config.root;
            isBuild = config.command === 'build';
        },
        async buildStart() {
            await ensureManifest();
        },
        resolveId(id) {
            if (id === VIRTUAL_MODULE_ID) {
                return RESOLVED_VIRTUAL_MODULE_ID;
            }
        },
        async load(id) {
            if (id !== RESOLVED_VIRTUAL_MODULE_ID) {
                return;
            }
            const manifest = await ensureManifest();
            return `export const updatesManifest = ${JSON.stringify(manifest)};`;
        }
    };
}
