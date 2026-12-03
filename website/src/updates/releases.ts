import {
    REPOSITORY_SLUG,
    UPDATES_SCHEMA_VERSION,
    type ChannelRelease,
    type UpdateAsset,
    type UpdateChannel,
    type UpdatesManifest
} from './types.ts';

const SEMVER_TAG_RE = /^v?(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)$/i;
const ASSET_VERSION_RE = /^yukari[-_](\d+\.\d+\.\d+)/i;
const IGNORED_TAGS = new Set(['natives']);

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

function compareNewestFirst(a: ChannelRelease, b: ChannelRelease): number {
    const timeA = Date.parse(a.publishedAt);
    const timeB = Date.parse(b.publishedAt);
    if (Number.isNaN(timeA) || Number.isNaN(timeB)) {
        return 0;
    }
    return timeB - timeA;
}

export function selectChannelReleases(
    rawReleases: readonly unknown[],
    latestStableRaw?: unknown
): Record<UpdateChannel, ChannelRelease | null> {
    const parsed = rawReleases
        .map(parseGitHubRelease)
        .filter((release): release is ChannelRelease => release !== null)
        .sort(compareNewestFirst);

    let stable = parsed.find(release => !release.prerelease) ?? null;
    if (!stable && latestStableRaw) {
        const fallbackStable = parseGitHubRelease(latestStableRaw);
        if (fallbackStable && !fallbackStable.prerelease) {
            stable = fallbackStable;
        }
    }

    const canary = parsed.find(release => release.prerelease) ?? null;
    return { stable, canary };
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
