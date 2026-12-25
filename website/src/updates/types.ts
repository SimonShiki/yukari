export const REPOSITORY_SLUG = 'SimonShiki/yukari';
export const DEFAULT_SITE_URL = 'https://yukari.simonshiki.top';
export const UPDATES_SCHEMA_VERSION = 1;
export const MAX_CANARY_HISTORY = 10;

export type UpdateChannel = 'stable' | 'canary';
export type ChangelogLocale = 'en' | 'zh';

export interface LocalizedText {
    en: string;
    zh: string;
}

export interface UpdateAsset {
    name: string;
    url: string;
    size: number;
    digest: string | null;
}

export interface ChannelRelease {
    tagName: string;
    version: string;
    name: string;
    prerelease: boolean;
    publishedAt: string;
    commit: string | null;
    htmlUrl: string;
    notes: string | null;
    assets: UpdateAsset[];
}

export interface UpdatesManifest {
    schemaVersion: typeof UPDATES_SCHEMA_VERSION;
    generatedAt: string;
    repository: string;
    channels: Record<UpdateChannel, ChannelRelease | null>;
}

export interface LatestStableManifest {
    schemaVersion: typeof UPDATES_SCHEMA_VERSION;
    generatedAt: string;
    stable: {
        version: string;
        tagName: string;
        publishedAt: string;
        breaking: boolean;
        pageUrl: LocalizedText;
        changelogUrl: LocalizedText;
    } | null;
}

export interface ChangelogDocument {
    schemaVersion: typeof UPDATES_SCHEMA_VERSION;
    version: string;
    tagName: string;
    locale: ChangelogLocale;
    isFallback: boolean;
    breaking: boolean;
    publishedAt: string;
    pageUrl: string;
    markdown: string;
}

export interface HistoryReleaseItem {
    tagName: string;
    version: string;
    name: string;
    publishedAt: string;
    breaking: boolean;
    htmlUrl: string;
    pageUrl: LocalizedText;
    changelogUrl: LocalizedText;
    assets: UpdateAsset[];
}

export interface HistoryManifest {
    schemaVersion: typeof UPDATES_SCHEMA_VERSION;
    generatedAt: string;
    repository: string;
    releases: HistoryReleaseItem[];
}

export interface CanaryReleaseItem {
    tagName: string;
    version: string;
    name: string;
    publishedAt: string;
    commit: string | null;
    htmlUrl: string;
    notes: string | null;
    assets: UpdateAsset[];
}

export interface CanaryManifest {
    schemaVersion: typeof UPDATES_SCHEMA_VERSION;
    generatedAt: string;
    repository: string;
    releases: CanaryReleaseItem[];
}

export type ReleaseInline =
    | { type: 'text'; value: string }
    | { type: 'code'; value: string }
    | { type: 'strong'; children: ReleaseInline[] }
    | { type: 'em'; children: ReleaseInline[] }
    | { type: 'link'; href: string; external: boolean; label: string };

export type ReleaseBlock =
    | { type: 'heading'; level: 3 | 4 | 5 | 6; children: ReleaseInline[] }
    | { type: 'paragraph'; children: ReleaseInline[] }
    | { type: 'list'; items: ReleaseInline[][] }
    | { type: 'blockquote'; lines: ReleaseInline[][] }
    | { type: 'hr' };

export interface RenderedChangelogLocale {
    blocks: ReleaseBlock[];
    isFallback: boolean;
}

export interface RenderedStableRelease extends HistoryReleaseItem {
    content: Record<ChangelogLocale, RenderedChangelogLocale>;
}

export interface RenderedCanaryRelease extends CanaryReleaseItem {
    notesBlocks: ReleaseBlock[];
}

export interface SiteUpdatesData {
    generatedAt: string;
    repository: string;
    stable: RenderedStableRelease[];
    canary: RenderedCanaryRelease[];
}
