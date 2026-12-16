import { useLocale } from '@kobalte/solidbase/client';
import { useDefaultThemeFrontmatter } from '@kobalte/solidbase/default-theme/frontmatter.js';
import { createMemo, createSignal, For, onCleanup, onSettled, Show } from 'solid-js';
import { updatesManifest } from 'virtual:yukari/updates';
import IconCheckLine from '~icons/ri/check-line';
import IconDownload2Line from '~icons/ri/download-2-line';
import IconFileCopyLine from '~icons/ri/file-copy-line';
import IconTerminalLine from '~icons/ri/terminal-line';
import {
    detectClientMainlandChina,
    detectClientPlatform,
    GITHUB_RELEASES_URL,
    resolveDownload,
    type DetectedPlatform,
    type LinuxPackageFormat
} from '../utils/download';
import { resolveAppHref } from '../utils/href';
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
    pacman: 'pacman'
};

function resolveHeroHref(link: string, applyPathPrefix: (path: string) => string): string {
    if (link === '#' || link.startsWith('http://') || link.startsWith('https://')) {
        return link;
    }
    return resolveAppHref(applyPathPrefix(link));
}

function formatPlatformMeta(platform: DetectedPlatform): string | null {
    if (platform.os === 'windows') {
        return `Windows (${platform.arch})`;
    }
    if (platform.os === 'android') {
        return `Android (${platform.arch})`;
    }
    if (platform.os === 'linux') {
        if (platform.linuxFormat) {
            return `Linux (${LINUX_FORMAT_LABELS[platform.linuxFormat]}, ${platform.arch})`;
        }
        return `Linux (${platform.arch})`;
    }
    return null;
}

const latestStableRelease = updatesManifest.channels.stable;
const LINUX_INSTALL_COMMAND = 'curl -fsSL https://yukari.simonshiki.top/install.sh | sh';

export default function Hero(props: HeroProps) {
    const frontmatter = useDefaultThemeFrontmatter();
    const locale = useLocale();
    const strings = useThemeStrings();

    const [platform, setPlatform] = createSignal<DetectedPlatform | null>(null);
    const [isChina, setIsChina] = createSignal(false);
    const [copiedCommand, setCopiedCommand] = createSignal(false);
    let copyTimer: ReturnType<typeof setTimeout> | undefined;

    onCleanup(() => {
        if (copyTimer) {
            clearTimeout(copyTimer);
        }
    });

    const copyLinuxCommand = async () => {
        try {
            await navigator.clipboard.writeText(LINUX_INSTALL_COMMAND);
            setCopiedCommand(true);
            if (copyTimer) {
                clearTimeout(copyTimer);
            }
            copyTimer = setTimeout(() => setCopiedCommand(false), 1800);
        } catch (error) {
            console.error('Failed to copy install command:', error);
        }
    };

    onSettled(() => {
        let cancelled = false;
        setIsChina(detectClientMainlandChina());

        const detect = async () => {
            const detected = await detectClientPlatform();
            if (!cancelled) {
                setPlatform(detected);
            }
        };
        detect().catch(error => {
            console.error('Failed to detect client platform:', error);
        });

        return () => {
            cancelled = true;
        };
    });

    const resolved = createMemo(() =>
        resolveDownload(latestStableRelease, platform() ?? { os: 'unsupported', arch: 'x64' }, isChina())
    );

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
                        href={GITHUB_RELEASES_URL}
                        target="_blank"
                        rel="noopener noreferrer"
                        class={styles.downloadHintLink}
                    >
                        {strings().download.otherVersionsLink}
                    </a>
                </p>

                <Show when={platform()?.os === 'linux'}>
                    <div class={styles.linuxCommandBlock}>
                        <div class={styles.linuxCommandBar}>
                            <IconTerminalLine class={styles.linuxCommandIcon} aria-hidden="true" />
                            <code class={styles.linuxCommandCode}>{LINUX_INSTALL_COMMAND}</code>
                            <button
                                type="button"
                                class={styles.linuxCopyButton}
                                onClick={copyLinuxCommand}
                                aria-label={
                                    copiedCommand()
                                        ? strings().download.copiedCommandLabel
                                        : strings().download.copyCommandLabel
                                }
                                title={
                                    copiedCommand()
                                        ? strings().download.copiedCommandLabel
                                        : strings().download.copyCommandLabel
                                }
                            >
                                <Show
                                    when={copiedCommand()}
                                    fallback={<IconFileCopyLine class={styles.linuxCopyIcon} aria-hidden="true" />}
                                >
                                    <IconCheckLine class={styles.linuxCopyIcon} aria-hidden="true" />
                                </Show>
                                <span class={styles.linuxCopyText}>
                                    {copiedCommand() ? strings().download.copiedCommandLabel : ''}
                                </span>
                            </button>
                        </div>
                    </div>
                </Show>
            </div>

            <AppShowcase />
        </section>
    );
}
