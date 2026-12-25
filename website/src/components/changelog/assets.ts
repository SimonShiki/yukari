import type { UpdateAsset } from '../../updates/types';
import type { ChangelogStrings } from './i18n';

export type AssetGroupKey = 'app' | 'cli' | 'service' | 'other';

export interface AssetGroup {
    key: AssetGroupKey;
    label: string;
    assets: UpdateAsset[];
}

export function classifyAsset(name: string): AssetGroupKey {
    const lower = name.toLowerCase();
    if (lower.startsWith('yukari-service-module')) {
        return 'service';
    }
    if (lower.startsWith('yukari-cli')) {
        return 'cli';
    }
    if (/^yukari[-_]\d/.test(lower)) {
        return 'app';
    }
    return 'other';
}

export function groupReleaseAssets(assets: readonly UpdateAsset[], strings: ChangelogStrings): AssetGroup[] {
    const buckets: Record<AssetGroupKey, UpdateAsset[]> = {
        app: [],
        cli: [],
        service: [],
        other: []
    };
    for (const asset of assets) {
        buckets[classifyAsset(asset.name)].push(asset);
    }
    const labels: Record<AssetGroupKey, string> = {
        app: strings.groupApp,
        cli: strings.groupCli,
        service: strings.groupService,
        other: strings.groupOther
    };
    const order: AssetGroupKey[] = ['app', 'cli', 'service', 'other'];
    return order
        .filter(key => buckets[key].length > 0)
        .map(key => ({
            key,
            label: labels[key],
            assets: [...buckets[key]].sort((a, b) => a.name.localeCompare(b.name))
        }));
}

export function formatAssetSize(bytes: number): string {
    if (!Number.isFinite(bytes) || bytes <= 0) {
        return '—';
    }
    if (bytes < 1024) {
        return `${bytes} B`;
    }
    const kb = bytes / 1024;
    if (kb < 1024) {
        return `${kb < 10 ? kb.toFixed(1) : Math.round(kb)} KB`;
    }
    const mb = kb / 1024;
    return `${mb.toFixed(1)} MB`;
}

export function normalizeSha256(digest: string | null): string | null {
    if (!digest) {
        return null;
    }
    const cleaned = digest
        .trim()
        .replace(/^sha256:/i, '')
        .toLowerCase();
    return /^[0-9a-f]{64}$/.test(cleaned) ? cleaned : null;
}

export function describeAssetPlatform(name: string): string | null {
    const lower = name.toLowerCase();
    if (lower.endsWith('-windows-x64-setup.exe')) {
        return 'Windows · x64 Installer';
    }
    if (lower.endsWith('-windows-x64.zip')) {
        return 'Windows · x64 Portable';
    }
    if (lower.endsWith('-android-arm64-v8a.apk')) {
        return 'Android · arm64-v8a';
    }
    if (lower.endsWith('-android-x86_64.apk')) {
        return 'Android · x86_64';
    }
    if (lower.startsWith('yukari-service-module.zip.sig')) {
        return 'Ed25519 signature';
    }
    if (lower.startsWith('yukari-service-module.zip')) {
        return 'KernelSU module';
    }

    const arch = /[-_.](amd64|x86_64|x64)(?=[-_.])/.test(lower)
        ? 'x64'
        : /[-_.](arm64|aarch64)(?=[-_.])/.test(lower)
          ? 'arm64'
          : null;
    if (lower.endsWith('.appimage')) {
        return arch ? `Linux · AppImage (${arch})` : 'Linux · AppImage';
    }
    if (lower.endsWith('.deb')) {
        return arch ? `Linux · .deb (${arch})` : 'Linux · .deb';
    }
    if (lower.endsWith('.rpm')) {
        return arch ? `Linux · .rpm (${arch})` : 'Linux · .rpm';
    }
    if (lower.endsWith('.pkg.tar.xz')) {
        return arch ? `Linux · pacman (${arch})` : 'Linux · pacman';
    }
    if (lower.endsWith('.tar.gz')) {
        return arch ? `Linux · tar.gz (${arch})` : 'Linux · tar.gz';
    }
    return null;
}
