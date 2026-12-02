import { useLocale } from '@kobalte/solidbase/client';
import { useDefaultThemeFrontmatter } from '@kobalte/solidbase/default-theme/frontmatter.js';
import { createMemo, createSignal, For, onSettled, Show } from 'solid-js';
import IconDownload2Line from '~icons/ri/download-2-line';
import {
    detectClientMainlandChina,
    detectClientPlatform,
    fetchLatestRelease,
    GITHUB_LATEST_RELEASE_URL,
    GITHUB_RELEASES_URL,
    resolveDownload,
    type DetectedPlatform,
    type LatestRelease,
    type LinuxPackageFormat
} from '../utils/download';
import { useThemeStrings } from '../utils/i18n';
import AppShowcase from './AppShowcase';
import BoundaryHeadline from './BoundaryHeadline';
import Ripple from './Ripple';
import YukariLogoAnimated from './YukariLogoAnimated';
import styles from './Hero.module.css';

interface HeroAction {
    theme?: string;
    text?: string;
    link?: string;
}

interface HeroData {
    name?: string;
    text?: string;
    tagline?: string;
    actions?: HeroAction[];
}

interface HeroProps {
    data: HeroData;
}

const LINUX_FORMAT_LABELS: Record<LinuxPackageFormat, string> = {
    deb: '.deb',
    rpm: '.rpm',
    pacman: 'pacman',
    appimage: 'AppImage'
};

function resolveHeroHref(link: string, applyPathPrefix: (path: string) => string): string {
    if (link === '#' || link.startsWith('http://') || link.startsWith('https://')) {
        return link;
    }
    const prefixed = applyPathPrefix(link);
    const base = import.meta.env.BASE_URL.replace(/\/$/, '');
    return prefixed.startsWith('/') ? `${base}${prefixed}` : prefixed;
}

function formatPlatformMeta(platform: DetectedPlatform): string | null {
    if (platform.os === 'windows') {
        return `Windows (${platform.arch})`;
    }
    if (platform.os === 'android') {
        return `Android (${platform.arch})`;
    }
    if (platform.os === 'linux') {
        const format = LINUX_FORMAT_LABELS[platform.linuxFormat ?? 'appimage'];
        return `Linux (${format}, ${platform.arch})`;
    }
    return null;
}

export default function Hero(props: HeroProps) {
    const frontmatter = useDefaultThemeFrontmatter();
    const locale = useLocale();
    const strings = useThemeStrings();

    const [platform, setPlatform] = createSignal<DetectedPlatform | null>(null);
    const [isChina, setIsChina] = createSignal(false);
    const [release, setRelease] = createSignal<LatestRelease | null>(null);

    onSettled(() => {
        let cancelled = false;
        const china = detectClientMainlandChina();
        setIsChina(china);

        void Promise.all([detectClientPlatform(), fetchLatestRelease(china)]).then(([detected, latest]) => {
            if (cancelled) {
                return;
            }
            setPlatform(detected);
            setRelease(latest);
        });

        return () => {
            cancelled = true;
        };
    });

    const resolved = createMemo(() => {
        const currentPlatform = platform();
        if (!currentPlatform) {
            return {
                url: GITHUB_LATEST_RELEASE_URL,
                releasesUrl: GITHUB_RELEASES_URL,
                version: null,
                assetName: null,
                platform: { os: 'unsupported' as const, arch: 'x64' as const },
                accelerated: false
            };
        }
        return resolveDownload(release(), currentPlatform, isChina());
    });

    const downloadLabel = createMemo(() => {
        const dl = strings().download;
        const os = platform()?.os;
        if (os === 'windows') {
            return dl.buttonWindows;
        }
        if (os === 'linux') {
            return dl.buttonLinux;
        }
        if (os === 'android') {
            return dl.buttonAndroid;
        }
        return dl.buttonDefault;
    });

    const downloadMeta = createMemo(() => {
        const current = resolved();
        const parts: string[] = [];
        if (current.version) {
            parts.push(current.version);
        }
        const currentPlatform = platform();
        if (currentPlatform) {
            const platMeta = formatPlatformMeta(currentPlatform);
            if (platMeta) {
                parts.push(platMeta);
            }
        }
        if (current.accelerated) {
            parts.push(strings().download.acceleratedNote);
        }
        return parts.join(' · ');
    });

    return (
        <section class={styles.hero}>
            <YukariLogoAnimated />

            <h1 class={styles.title}>{props.data.name ?? frontmatter()?.title}</h1>

            <Show when={props.data.text}>{text => <BoundaryHeadline text={text()} />}</Show>

            <Show when={props.data.tagline}>{tagline => <p class={styles.tagline}>{tagline()}</p>}</Show>

            <div class={styles.actionsGroup}>
                <div class={styles.actions}>
                    <a
                        href={resolved().url}
                        target="_blank"
                        rel="noopener noreferrer"
                        class={`${styles.action} ${styles.actionFilled}`}
                    >
                        <Ripple />
                        <IconDownload2Line class={styles.actionIcon} aria-hidden="true" />
                        <span class={styles.actionLabel}>{downloadLabel()}</span>
                    </a>

                    <Show when={props.data.actions}>
                        {actions => (
                            <For each={actions()}>
                                {action => {
                                    const href = () => resolveHeroHref(action.link ?? '#', locale.applyPathPrefix);
                                    const isExternal = () => Boolean(action.link?.startsWith('http'));
                                    const isOutlined = () => action.theme === 'alt';
                                    const isTonal = () => action.theme === 'tonal';

                                    return (
                                        <a
                                            href={href()}
                                            target={isExternal() ? '_blank' : undefined}
                                            rel={isExternal() ? 'noopener noreferrer' : undefined}
                                            class={{
                                                [styles.action]: true,
                                                [styles.actionFilled]: !isOutlined() && !isTonal(),
                                                [styles.actionTonal]: isTonal(),
                                                [styles.actionOutlined]: isOutlined()
                                            }}
                                        >
                                            <Ripple />
                                            <span class={styles.actionLabel}>{action.text}</span>
                                        </a>
                                    );
                                }}
                            </For>
                        )}
                    </Show>
                </div>

                <p class={styles.downloadHint}>
                    <Show when={downloadMeta()}>
                        {meta => (
                            <>
                                <span>{meta()}</span>
                                {' · '}
                            </>
                        )}
                    </Show>
                    {strings().download.otherVersionsPrefix}{' '}
                    <a
                        href={resolved().releasesUrl}
                        target="_blank"
                        rel="noopener noreferrer"
                        class={styles.downloadHintLink}
                    >
                        {strings().download.otherVersionsLink}
                    </a>
                </p>
            </div>

            <AppShowcase />
        </section>
    );
}
