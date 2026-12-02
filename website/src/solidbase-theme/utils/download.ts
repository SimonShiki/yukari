export const GITHUB_RELEASES_URL = 'https://github.com/SimonShiki/yukari/releases';
export const GITHUB_LATEST_RELEASE_URL = 'https://github.com/SimonShiki/yukari/releases/latest';
export const GITHUB_LATEST_API_URL = 'https://api.github.com/repos/SimonShiki/yukari/releases/latest';
export const CN_GITHUB_PROXY = 'https://gh-proxy.org/';
export const RELEASE_CACHE_KEY = 'yukari:latest-release';
export const RELEASE_CACHE_TTL_MS = 10 * 60 * 1000;

const CHINA_TIMEZONES = new Set([
    'Asia/Shanghai',
    'Asia/Chongqing',
    'Asia/Harbin',
    'Asia/Urumqi',
    'Asia/Kashgar',
    'PRC'
]);

export type TargetOs = 'windows' | 'linux' | 'android' | 'unsupported';
export type TargetArch = 'x64' | 'arm64';
export type LinuxPackageFormat = 'deb' | 'rpm' | 'pacman' | 'appimage';

export interface DetectedPlatform {
    os: TargetOs;
    arch: TargetArch;
    linuxFormat?: LinuxPackageFormat;
}

export interface ReleaseAsset {
    name: string;
    browser_download_url: string;
}

export interface LatestRelease {
    tagName: string;
    htmlUrl: string;
    assets: ReleaseAsset[];
}

export interface ResolvedDownload {
    url: string;
    releasesUrl: string;
    version: string | null;
    assetName: string | null;
    platform: DetectedPlatform;
    accelerated: boolean;
}

interface NavigatorUAData {
    platform?: string;
    getHighEntropyValues?: (hints: string[]) => Promise<{ architecture?: string; platform?: string }>;
}

interface CachedRelease {
    timestamp: number;
    release: LatestRelease;
}

function detectLinuxFormat(userAgent: string): LinuxPackageFormat {
    if (/ubuntu|debian|mint|pop!_os|kali|raspbian|elementary/i.test(userAgent)) {
        return 'deb';
    }
    if (/fedora|red hat|rhel|centos|rocky|alma|opensuse|suse/i.test(userAgent)) {
        return 'rpm';
    }
    if (/\barch\b|manjaro|endeavouros|cachyos|garuda/i.test(userAgent)) {
        return 'pacman';
    }
    return 'appimage';
}

export function detectPlatformFromSignals(input: {
    userAgent: string;
    platform?: string;
    uaDataPlatform?: string;
    uaDataArch?: string;
}): DetectedPlatform {
    const ua = input.userAgent;
    const plat = input.platform ?? '';
    const uaPlat = input.uaDataPlatform ?? '';
    const uaArch = input.uaDataArch ?? '';

    if (uaPlat.toLowerCase() === 'android' || /android/i.test(ua)) {
        const isX64 = uaArch === 'x86' || /x86_64|x86|i686/i.test(ua);
        return { os: 'android', arch: isX64 ? 'x64' : 'arm64' };
    }

    if (/windows/i.test(uaPlat) || /win(dows|32|64)/i.test(ua) || /win/i.test(plat)) {
        return { os: 'windows', arch: 'x64' };
    }

    const isLinux =
        /linux/i.test(uaPlat) ||
        (/linux/i.test(ua) && !/android|cros/i.test(ua)) ||
        (/linux/i.test(plat) && !/android/i.test(ua));
    if (isLinux) {
        const isArm64 = uaArch === 'arm' || /aarch64|arm64|armv8/i.test(ua) || /aarch64|arm64/i.test(plat);
        return {
            os: 'linux',
            arch: isArm64 ? 'arm64' : 'x64',
            linuxFormat: detectLinuxFormat(ua)
        };
    }

    return { os: 'unsupported', arch: 'x64' };
}

export function detectMainlandChina(input: { timeZone?: string; languages?: readonly string[] }): boolean {
    if (input.timeZone && CHINA_TIMEZONES.has(input.timeZone)) {
        return true;
    }
    const primaryLang = input.languages?.[0];
    return Boolean(primaryLang && /-cn$/i.test(primaryLang));
}

export function selectReleaseAsset(assets: readonly ReleaseAsset[], platform: DetectedPlatform): ReleaseAsset | null {
    if (platform.os === 'unsupported') {
        return null;
    }

    const appAssets = assets.filter(asset => !asset.name.toLowerCase().includes('service-module'));

    if (platform.os === 'windows') {
        return (
            appAssets.find(asset => /windows.*\.exe$/i.test(asset.name)) ??
            appAssets.find(asset => /\.exe$/i.test(asset.name)) ??
            null
        );
    }

    if (platform.os === 'android') {
        const pattern = platform.arch === 'x64' ? /android.*x86_64.*\.apk$/i : /android.*arm64.*\.apk$/i;
        return appAssets.find(asset => pattern.test(asset.name)) ?? null;
    }

    const archPattern = platform.arch === 'arm64' ? /(arm64|aarch64)/i : /(amd64|x86_64)/i;
    const formatPatterns: Record<LinuxPackageFormat, RegExp> = {
        deb: /\.deb$/i,
        rpm: /\.rpm$/i,
        pacman: /\.pkg\.tar\.xz$/i,
        appimage: /\.appimage$/i
    };
    const format = platform.linuxFormat ?? 'appimage';
    const preferred = appAssets.find(asset => archPattern.test(asset.name) && formatPatterns[format].test(asset.name));
    if (preferred || format === 'appimage') {
        return preferred ?? null;
    }
    return appAssets.find(asset => archPattern.test(asset.name) && formatPatterns.appimage.test(asset.name)) ?? null;
}

export function applyDownloadProxy(url: string, isMainlandChina: boolean): string {
    if (isMainlandChina && url.startsWith('https://github.com/')) {
        return `${CN_GITHUB_PROXY}${url}`;
    }
    return url;
}

export function resolveDownload(
    release: LatestRelease | null,
    platform: DetectedPlatform,
    isMainlandChina: boolean
): ResolvedDownload {
    const asset = release ? selectReleaseAsset(release.assets, platform) : null;
    if (asset) {
        return {
            url: applyDownloadProxy(asset.browser_download_url, isMainlandChina),
            releasesUrl: GITHUB_RELEASES_URL,
            version: release?.tagName ?? null,
            assetName: asset.name,
            platform,
            accelerated: isMainlandChina
        };
    }
    return {
        url: release?.htmlUrl ?? GITHUB_LATEST_RELEASE_URL,
        releasesUrl: GITHUB_RELEASES_URL,
        version: release?.tagName ?? null,
        assetName: null,
        platform,
        accelerated: false
    };
}

export async function detectClientPlatform(): Promise<DetectedPlatform> {
    const nav = navigator as Navigator & { userAgentData?: NavigatorUAData };
    let uaDataPlatform = nav.userAgentData?.platform;
    let uaDataArch: string | undefined;

    if (nav.userAgentData?.getHighEntropyValues) {
        try {
            const values = await nav.userAgentData.getHighEntropyValues(['architecture', 'platform']);
            uaDataPlatform = values.platform ?? uaDataPlatform;
            uaDataArch = values.architecture;
        } catch {
            // Fall back to low-entropy UA signals.
        }
    }

    return detectPlatformFromSignals({
        userAgent: navigator.userAgent,
        platform: navigator.platform,
        uaDataPlatform,
        uaDataArch
    });
}

export function detectClientMainlandChina(): boolean {
    let timeZone: string | undefined;
    try {
        timeZone = Intl.DateTimeFormat().resolvedOptions().timeZone;
    } catch {
        timeZone = undefined;
    }
    const languages = navigator.languages?.length ? navigator.languages : [navigator.language];
    return detectMainlandChina({ timeZone, languages });
}

function parseLatestRelease(data: unknown): LatestRelease | null {
    if (!data || typeof data !== 'object') {
        return null;
    }
    const record = data as Record<string, unknown>;
    if (typeof record.tag_name !== 'string' || typeof record.html_url !== 'string' || !Array.isArray(record.assets)) {
        return null;
    }
    const assets: ReleaseAsset[] = [];
    for (const item of record.assets) {
        if (!item || typeof item !== 'object') {
            continue;
        }
        const asset = item as Record<string, unknown>;
        if (typeof asset.name === 'string' && typeof asset.browser_download_url === 'string') {
            assets.push({ name: asset.name, browser_download_url: asset.browser_download_url });
        }
    }
    return {
        tagName: record.tag_name,
        htmlUrl: record.html_url,
        assets
    };
}

function readCachedRelease(): LatestRelease | null {
    try {
        const raw = sessionStorage.getItem(RELEASE_CACHE_KEY);
        if (!raw) {
            return null;
        }
        const parsed = JSON.parse(raw) as Partial<CachedRelease>;
        if (
            typeof parsed.timestamp !== 'number' ||
            Date.now() - parsed.timestamp > RELEASE_CACHE_TTL_MS ||
            !parsed.release
        ) {
            return null;
        }
        return parsed.release;
    } catch {
        return null;
    }
}

function writeCachedRelease(release: LatestRelease): void {
    try {
        const payload: CachedRelease = { timestamp: Date.now(), release };
        sessionStorage.setItem(RELEASE_CACHE_KEY, JSON.stringify(payload));
    } catch {
        // Ignore storage quota or privacy-mode errors.
    }
}

async function fetchReleaseJson(url: string): Promise<LatestRelease | null> {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 6000);
    try {
        const response = await fetch(url, {
            signal: controller.signal,
            headers: { Accept: 'application/vnd.github+json' }
        });
        if (!response.ok) {
            return null;
        }
        const json: unknown = await response.json();
        return parseLatestRelease(json);
    } catch {
        return null;
    } finally {
        clearTimeout(timer);
    }
}

export async function fetchLatestRelease(isMainlandChina: boolean): Promise<LatestRelease | null> {
    const cached = readCachedRelease();
    if (cached) {
        return cached;
    }

    let release = await fetchReleaseJson(GITHUB_LATEST_API_URL);
    if (!release && isMainlandChina) {
        release = await fetchReleaseJson(`${CN_GITHUB_PROXY}${GITHUB_LATEST_API_URL}`);
    }

    if (release) {
        writeCachedRelease(release);
    }
    return release;
}
