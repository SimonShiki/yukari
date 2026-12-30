import {
    DEFAULT_SITE_URL,
    MAX_CANARY_HISTORY,
    REPOSITORY_SLUG,
    UPDATES_SCHEMA_VERSION,
    type CanaryManifest,
    type CanaryReleaseItem,
    type ChangelogDocument,
    type ChangelogLocale,
    type ChannelRelease,
    type HistoryManifest,
    type HistoryReleaseItem,
    type LatestStableManifest,
    type LocalizedText,
    type UpdateAsset,
    type UpdateChannel,
    type UpdatesManifest
} from './types.ts';

const SEMVER_TAG_RE = /^v?(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)$/i;
const ASSET_VERSION_RE = /^yukari[-_](\d+\.\d+\.\d+)/i;
const IGNORED_TAGS = new Set(['natives', 'flutter-linux-engine']);
const NEXT_LINK_RE = /<([^>]+)>;\s*rel="next"/i;

function asRecord(value: unknown): Record<string, unknown> | null {
    return value && typeof value === 'object' && !Array.isArray(value) ? (value as Record<string, unknown>) : null;
}

function asNonEmptyString(value: unknown): string | null {
    if (typeof value !== 'string') {
        return null;
    }
    const trimmed = value.trim();
    return trimmed.length > 0 ? trimmed : null;
}

function parseGitHubAssets(rawAssets: unknown): UpdateAsset[] {
    if (!Array.isArray(rawAssets)) {
        return [];
    }
    const assets: UpdateAsset[] = [];
    for (const item of rawAssets) {
        const asset = asRecord(item);
        if (!asset) {
            continue;
        }
        const name = asNonEmptyString(asset.name);
        const url = asNonEmptyString(asset.browser_download_url);
        if (!name || !url) {
            continue;
        }
        assets.push({
            name,
            url,
            size: typeof asset.size === 'number' && Number.isFinite(asset.size) ? asset.size : 0,
            digest: asNonEmptyString(asset.digest)
        });
    }
    return assets;
}

function parseManifestAssets(rawAssets: unknown): UpdateAsset[] | null {
    if (!Array.isArray(rawAssets)) {
        return null;
    }
    const assets: UpdateAsset[] = [];
    for (const item of rawAssets) {
        const asset = asRecord(item);
        if (!asset) {
            return null;
        }
        const name = asNonEmptyString(asset.name);
        const url = asNonEmptyString(asset.url);
        if (!name || !url || typeof asset.size !== 'number' || !Number.isFinite(asset.size)) {
            return null;
        }
        assets.push({
            name,
            url,
            size: asset.size,
            digest: asNonEmptyString(asset.digest)
        });
    }
    return assets;
}

export function extractNextLinkUrl(linkHeader: string | null): string | null {
    if (!linkHeader) {
        return null;
    }
    return NEXT_LINK_RE.exec(linkHeader)?.[1] ?? null;
}

export function extractReleaseVersion(tagName: string, assets: readonly UpdateAsset[]): string {
    const tagMatch = SEMVER_TAG_RE.exec(tagName.trim());
    if (tagMatch) {
        return tagMatch[1];
    }
    for (const asset of assets) {
        if (asset.name.toLowerCase().includes('service-module')) {
            continue;
        }
        const assetMatch = ASSET_VERSION_RE.exec(asset.name);
        if (assetMatch) {
            return assetMatch[1];
        }
    }
    return tagName.replace(/^v/i, '');
}

export function parseGitHubRelease(raw: unknown): ChannelRelease | null {
    const record = asRecord(raw);
    if (!record || record.draft === true) {
        return null;
    }
    const tagName = asNonEmptyString(record.tag_name);
    const htmlUrl = asNonEmptyString(record.html_url);
    if (!tagName || !htmlUrl || IGNORED_TAGS.has(tagName.toLowerCase())) {
        return null;
    }
    const publishedAt = asNonEmptyString(record.published_at) ?? asNonEmptyString(record.created_at);
    if (!publishedAt) {
        return null;
    }
    const assets = parseGitHubAssets(record.assets);
    if (assets.length === 0) {
        return null;
    }
    return {
        tagName,
        version: extractReleaseVersion(tagName, assets),
        name: asNonEmptyString(record.name) ?? tagName,
        prerelease: Boolean(record.prerelease),
        publishedAt,
        commit: asNonEmptyString(record.target_commitish),
        htmlUrl,
        notes: asNonEmptyString(record.body),
        assets
    };
}

function parseChannelRelease(raw: unknown): ChannelRelease | null {
    if (raw === null) {
        return null;
    }
    const record = asRecord(raw);
    if (!record) {
        return null;
    }
    const tagName = asNonEmptyString(record.tagName);
    const version = asNonEmptyString(record.version);
    const name = asNonEmptyString(record.name);
    const publishedAt = asNonEmptyString(record.publishedAt);
    const htmlUrl = asNonEmptyString(record.htmlUrl);
    const assets = parseManifestAssets(record.assets);
    if (
        !tagName ||
        !version ||
        !name ||
        typeof record.prerelease !== 'boolean' ||
        !publishedAt ||
        !htmlUrl ||
        !assets
    ) {
        return null;
    }
    return {
        tagName,
        version,
        name,
        prerelease: record.prerelease,
        publishedAt,
        commit: asNonEmptyString(record.commit),
        htmlUrl,
        notes: asNonEmptyString(record.notes),
        assets
    };
}

function parseDateDesc(a: string, b: string): number {
    const timeA = Date.parse(a);
    const timeB = Date.parse(b);
    if (Number.isNaN(timeA) || Number.isNaN(timeB)) {
        return 0;
    }
    return timeB - timeA;
}

function parseSemverCore(version: string): [number, number, number] | null {
    const match = /^(\d+)\.(\d+)\.(\d+)/.exec(version);
    if (!match) {
        return null;
    }
    return [Number(match[1]), Number(match[2]), Number(match[3])];
}

export function compareStableReleasesDesc(a: ChannelRelease, b: ChannelRelease): number {
    const coreA = parseSemverCore(a.version);
    const coreB = parseSemverCore(b.version);
    if (coreA && coreB) {
        for (let i = 0; i < 3; i++) {
            if (coreA[i] !== coreB[i]) {
                return coreB[i] - coreA[i];
            }
        }
    }
    return parseDateDesc(a.publishedAt, b.publishedAt);
}

export function selectAllReleases(
    rawReleases: readonly unknown[],
    latestStableRaw?: unknown
): { stable: ChannelRelease[]; canary: ChannelRelease[] } {
    const byTag = new Map<string, ChannelRelease>();
    for (const raw of rawReleases) {
        const parsed = parseGitHubRelease(raw);
        if (parsed) {
            byTag.set(parsed.tagName, parsed);
        }
    }

    const all = Array.from(byTag.values());
    const stable = all.filter(release => !release.prerelease).sort(compareStableReleasesDesc);
    if (stable.length === 0 && latestStableRaw) {
        const fallback = parseGitHubRelease(latestStableRaw);
        if (fallback && !fallback.prerelease) {
            stable.push(fallback);
        }
    }

    const canary = all
        .filter(release => release.prerelease)
        .sort((a, b) => parseDateDesc(a.publishedAt, b.publishedAt))
        .slice(0, MAX_CANARY_HISTORY);

    return { stable, canary };
}

export function selectChannelReleases(
    rawReleases: readonly unknown[],
    latestStableRaw?: unknown
): Record<UpdateChannel, ChannelRelease | null> {
    const { stable, canary } = selectAllReleases(rawReleases, latestStableRaw);
    return {
        stable: stable[0] ?? null,
        canary: canary[0] ?? null
    };
}

export function createEmptyManifest(generatedAt = new Date().toISOString()): UpdatesManifest {
    return {
        schemaVersion: UPDATES_SCHEMA_VERSION,
        generatedAt,
        repository: REPOSITORY_SLUG,
        channels: {
            stable: null,
            canary: null
        }
    };
}

export function buildUpdatesManifest(
    rawReleases: readonly unknown[],
    options?: { latestStableRaw?: unknown; generatedAt?: string }
): UpdatesManifest {
    return {
        schemaVersion: UPDATES_SCHEMA_VERSION,
        generatedAt: options?.generatedAt ?? new Date().toISOString(),
        repository: REPOSITORY_SLUG,
        channels: selectChannelReleases(rawReleases, options?.latestStableRaw)
    };
}

export function releasePageUrls(siteUrl: string, anchor: string): LocalizedText {
    const base = siteUrl.replace(/\/$/, '') || DEFAULT_SITE_URL;
    const encoded = encodeURIComponent(anchor);
    return {
        en: `${base}/changelog#${encoded}`,
        zh: `${base}/zh/changelog#${encoded}`
    };
}

export function releaseChangelogUrls(siteUrl: string, version: string): LocalizedText {
    const base = siteUrl.replace(/\/$/, '') || DEFAULT_SITE_URL;
    const encoded = encodeURIComponent(version);
    return {
        en: `${base}/updates/changelogs/${encoded}.en.json`,
        zh: `${base}/updates/changelogs/${encoded}.zh.json`
    };
}

export function buildLatestStableManifest(
    latest: HistoryReleaseItem | null,
    generatedAt: string
): LatestStableManifest {
    return {
        schemaVersion: UPDATES_SCHEMA_VERSION,
        generatedAt,
        stable: latest
            ? {
                  version: latest.version,
                  tagName: latest.tagName,
                  publishedAt: latest.publishedAt,
                  breaking: latest.breaking,
                  pageUrl: latest.pageUrl,
                  changelogUrl: latest.changelogUrl
              }
            : null
    };
}

export function buildHistoryManifest(releases: HistoryReleaseItem[], generatedAt: string): HistoryManifest {
    return {
        schemaVersion: UPDATES_SCHEMA_VERSION,
        generatedAt,
        repository: REPOSITORY_SLUG,
        releases
    };
}

export function buildCanaryManifest(releases: CanaryReleaseItem[], generatedAt: string): CanaryManifest {
    return {
        schemaVersion: UPDATES_SCHEMA_VERSION,
        generatedAt,
        repository: REPOSITORY_SLUG,
        releases
    };
}

export function buildChangelogDocument(input: {
    version: string;
    tagName: string;
    locale: ChangelogLocale;
    isFallback: boolean;
    breaking: boolean;
    publishedAt: string;
    pageUrl: string;
    markdown: string;
}): ChangelogDocument {
    return {
        schemaVersion: UPDATES_SCHEMA_VERSION,
        version: input.version,
        tagName: input.tagName,
        locale: input.locale,
        isFallback: input.isFallback,
        breaking: input.breaking,
        publishedAt: input.publishedAt,
        pageUrl: input.pageUrl,
        markdown: input.markdown
    };
}

export function parseUpdatesManifest(raw: unknown): UpdatesManifest | null {
    const record = asRecord(raw);
    if (
        !record ||
        record.schemaVersion !== UPDATES_SCHEMA_VERSION ||
        typeof record.generatedAt !== 'string' ||
        typeof record.repository !== 'string'
    ) {
        return null;
    }
    const channels = asRecord(record.channels);
    if (!channels || !('stable' in channels) || !('canary' in channels)) {
        return null;
    }
    const stable = parseChannelRelease(channels.stable);
    const canary = parseChannelRelease(channels.canary);
    if ((channels.stable !== null && !stable) || (channels.canary !== null && !canary)) {
        return null;
    }
    return {
        schemaVersion: UPDATES_SCHEMA_VERSION,
        generatedAt: record.generatedAt,
        repository: record.repository,
        channels: { stable, canary }
    };
}

function parseLocalizedText(raw: unknown): LocalizedText | null {
    const record = asRecord(raw);
    const en = asNonEmptyString(record?.en);
    const zh = asNonEmptyString(record?.zh);
    return en && zh ? { en, zh } : null;
}

export function parseHistoryManifest(raw: unknown): HistoryManifest | null {
    const record = asRecord(raw);
    if (
        !record ||
        record.schemaVersion !== UPDATES_SCHEMA_VERSION ||
        typeof record.generatedAt !== 'string' ||
        typeof record.repository !== 'string' ||
        !Array.isArray(record.releases)
    ) {
        return null;
    }
    const releases: HistoryReleaseItem[] = [];
    for (const item of record.releases) {
        const entry = asRecord(item);
        const tagName = asNonEmptyString(entry?.tagName);
        const version = asNonEmptyString(entry?.version);
        const name = asNonEmptyString(entry?.name);
        const publishedAt = asNonEmptyString(entry?.publishedAt);
        const htmlUrl = asNonEmptyString(entry?.htmlUrl);
        const pageUrl = parseLocalizedText(entry?.pageUrl);
        const changelogUrl = parseLocalizedText(entry?.changelogUrl);
        const assets = parseManifestAssets(entry?.assets);
        if (!tagName || !version || !name || !publishedAt || !htmlUrl || !pageUrl || !changelogUrl || !assets) {
            return null;
        }
        releases.push({
            tagName,
            version,
            name,
            publishedAt,
            breaking: Boolean(entry?.breaking),
            htmlUrl,
            pageUrl,
            changelogUrl,
            assets
        });
    }
    return {
        schemaVersion: UPDATES_SCHEMA_VERSION,
        generatedAt: record.generatedAt,
        repository: record.repository,
        releases
    };
}

export function parseCanaryManifest(raw: unknown): CanaryManifest | null {
    const record = asRecord(raw);
    if (
        !record ||
        record.schemaVersion !== UPDATES_SCHEMA_VERSION ||
        typeof record.generatedAt !== 'string' ||
        typeof record.repository !== 'string' ||
        !Array.isArray(record.releases)
    ) {
        return null;
    }
    const releases: CanaryReleaseItem[] = [];
    for (const item of record.releases) {
        const entry = asRecord(item);
        const tagName = asNonEmptyString(entry?.tagName);
        const version = asNonEmptyString(entry?.version);
        const name = asNonEmptyString(entry?.name);
        const publishedAt = asNonEmptyString(entry?.publishedAt);
        const htmlUrl = asNonEmptyString(entry?.htmlUrl);
        const assets = parseManifestAssets(entry?.assets);
        if (!tagName || !version || !name || !publishedAt || !htmlUrl || !assets) {
            return null;
        }
        releases.push({
            tagName,
            version,
            name,
            publishedAt,
            commit: asNonEmptyString(entry?.commit),
            htmlUrl,
            notes: asNonEmptyString(entry?.notes),
            assets
        });
    }
    return {
        schemaVersion: UPDATES_SCHEMA_VERSION,
        generatedAt: record.generatedAt,
        repository: record.repository,
        releases
    };
}
