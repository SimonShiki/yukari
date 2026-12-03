export const REPOSITORY_SLUG = 'SimonShiki/yukari';
export const UPDATES_SCHEMA_VERSION = 1;

export type UpdateChannel = 'stable' | 'canary';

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
