import type { ChannelRelease, UpdateAsset } from '../../updates/types';

export const GITHUB_RELEASES_URL = 'https://github.com/SimonShiki/yukari/releases';
export const GITHUB_LATEST_RELEASE_URL = 'https://github.com/SimonShiki/yukari/releases/latest';
export const CN_GITHUB_PROXY = 'https://gh-proxy.org/';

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

export interface ResolvedDownload {
    url: string;
    version: string | null;
    assetName: string | null;
    accelerated: boolean;
}

interface NavigatorUAData {
    platform?: string;
    getHighEntropyValues?: (hints: string[]) => Promise<{ architecture?: string; platform?: string }>;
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

// Desktop/mobile app assets all start with `yukari-<version>` or `yukari_<version>`
// (see tool/package_linux.sh, windows/installer.iss and the android release job).
// Requiring a digit right after the separator keeps `yukari-cli-*` and
// `yukari-service-module*` out without maintaining a blocklist.
const APP_ASSET_PREFIX = /^yukari[-_]\d/i;

const LINUX_ARCH_TOKENS: Record<TargetArch, RegExp> = {
    x64: /[-_.](amd64|x86_64)(?=[-_.])/i,
    arm64: /[-_.](arm64|aarch64)(?=[-_.])/i
};

const LINUX_FORMAT_EXTENSIONS: Record<LinuxPackageFormat, RegExp> = {
    deb: /\.deb$/i,
    rpm: /\.rpm$/i,
    pacman: /\.pkg\.tar\.xz$/i,
    appimage: /\.appimage$/i
};

const WINDOWS_APP_ASSET = /-windows-x64-setup\.exe$/i;

const ANDROID_APP_ASSETS: Record<TargetArch, RegExp> = {
    x64: /-android-x86_64\.apk$/i,
    arm64: /-android-arm64-v8a\.apk$/i
};

export function selectReleaseAsset(assets: readonly UpdateAsset[], platform: DetectedPlatform): UpdateAsset | null {
    if (platform.os === 'unsupported') {
        return null;
    }

    const appAssets = assets.filter(asset => APP_ASSET_PREFIX.test(asset.name));
    const find = (...patterns: RegExp[]) =>
        appAssets.find(asset => patterns.every(pattern => pattern.test(asset.name))) ?? null;

    if (platform.os === 'windows') {
        return find(WINDOWS_APP_ASSET);
    }

    if (platform.os === 'android') {
        return find(ANDROID_APP_ASSETS[platform.arch]);
    }

    const arch = LINUX_ARCH_TOKENS[platform.arch];
    const format = platform.linuxFormat ?? 'appimage';
    return (
        find(arch, LINUX_FORMAT_EXTENSIONS[format]) ??
        (format === 'appimage' ? null : find(arch, LINUX_FORMAT_EXTENSIONS.appimage))
    );
}

export function applyDownloadProxy(url: string, isMainlandChina: boolean): string {
    if (isMainlandChina && url.startsWith('https://github.com/')) {
        return `${CN_GITHUB_PROXY}${url}`;
    }
    return url;
}

export function resolveDownload(
    release: ChannelRelease | null,
    platform: DetectedPlatform,
    isMainlandChina: boolean
): ResolvedDownload {
    const asset = release ? selectReleaseAsset(release.assets, platform) : null;
    if (asset) {
        return {
            url: applyDownloadProxy(asset.url, isMainlandChina),
            version: release?.tagName ?? null,
            assetName: asset.name,
            accelerated: isMainlandChina
        };
    }
    return {
        url: release?.htmlUrl ?? GITHUB_LATEST_RELEASE_URL,
        version: release?.tagName ?? null,
        assetName: null,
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
