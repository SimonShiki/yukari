import { createMemo, Show } from 'solid-js';
import IconDownload2Line from '~icons/ri/download-2-line';
import IconErrorWarningLine from '~icons/ri/error-warning-line';
import IconExternalLinkLine from '~icons/ri/external-link-line';
import IconLink from '~icons/ri/link';
import Ripple from '../../solidbase-theme/components/Ripple';
import { applyDownloadProxy, selectReleaseAsset, type DetectedPlatform } from '../../solidbase-theme/utils/download';
import type { ChangelogLocale, RenderedStableRelease } from '../../updates/types';
import { Chip } from '../common/Chip';
import { formatAssetSize } from './assets';
import type { ChangelogStrings } from './i18n';
import { ReleaseAssets } from './ReleaseAssets';
import { ReleaseNotes } from './ReleaseNotes';
import styles from './ReleaseCard.module.css';

export interface ReleaseCardProps {
    release: RenderedStableRelease;
    isLatest: boolean;
    locale: () => ChangelogLocale;
    platform: () => DetectedPlatform | null;
    useMirror: () => boolean;
    strings: () => ChangelogStrings;
    onNotify: (message: string) => void;
}

export function formatReleaseDate(iso: string, locale: ChangelogLocale): string {
    const time = Date.parse(iso);
    if (Number.isNaN(time)) {
        return iso;
    }
    try {
        return new Intl.DateTimeFormat(locale === 'zh' ? 'zh-CN' : 'en-US', {
            dateStyle: 'medium'
        }).format(new Date(time));
    } catch {
        return iso.slice(0, 10);
    }
}

export function ReleaseCard(props: ReleaseCardProps) {
    const content = createMemo(() => props.release.content[props.locale()]);
    const dateLabel = createMemo(() => formatReleaseDate(props.release.publishedAt, props.locale()));
    const recommended = createMemo(() => {
        if (!props.isLatest) {
            return null;
        }
        const detected = props.platform();
        if (!detected) {
            return null;
        }
        return selectReleaseAsset(props.release.assets, detected);
    });

    const copyPermalink = async () => {
        try {
            const url = new URL(window.location.href);
            url.hash = props.release.version;
            await navigator.clipboard.writeText(url.toString());
            props.onNotify(url.toString());
        } catch (error) {
            console.error('Failed to copy release permalink:', error);
        }
    };

    return (
        <article id={props.release.version} class={styles.card}>
            <header class={styles.cardHeader}>
                <div class={styles.headingRow}>
                    <h2 class={styles.versionHeading}>
                        <span>v{props.release.version}</span>
                        <a
                            href={`#${encodeURIComponent(props.release.version)}`}
                            class={styles.anchorLink}
                            aria-label={props.strings().permalinkLabel(props.release.version)}
                            onClick={event => {
                                event.preventDefault();
                                window.history.replaceState(null, '', `#${encodeURIComponent(props.release.version)}`);
                                void copyPermalink();
                            }}
                        >
                            <IconLink aria-hidden="true" />
                        </a>
                    </h2>

                    <Show when={props.isLatest}>
                        <Chip tone="primary">{props.strings().latestBadge}</Chip>
                    </Show>

                    <Show when={props.release.breaking}>
                        <Chip tone="error" icon={<IconErrorWarningLine aria-hidden="true" />}>
                            {props.strings().breakingBadge}
                        </Chip>
                    </Show>
                </div>

                <time class={styles.date} datetime={props.release.publishedAt}>
                    {dateLabel()}
                </time>
            </header>

            <Show when={content().isFallback}>
                <div class={styles.notice} role="note">
                    <span>{props.strings().fallbackNotice}</span>
                </div>
            </Show>

            <Show when={recommended()}>
                {asset => (
                    <div class={styles.recommendedBar}>
                        <div class={styles.recommendedMeta}>
                            <span class={styles.recommendedLabel}>
                                {props.strings().recommendedTitle}
                                <Show when={props.useMirror()}>{` · ${props.strings().acceleratedTag}`}</Show>
                            </span>
                            <span class={styles.recommendedFile}>
                                {asset().name} · {formatAssetSize(asset().size)}
                            </span>
                        </div>
                        <a
                            href={applyDownloadProxy(asset().url, props.useMirror())}
                            target="_blank"
                            rel="noopener noreferrer"
                            class={styles.recommendedButton}
                        >
                            <Ripple />
                            <IconDownload2Line aria-hidden="true" />
                            <span>{props.strings().recommendedAction}</span>
                        </a>
                    </div>
                )}
            </Show>

            <ReleaseNotes blocks={content().blocks} />

            <ReleaseAssets
                assets={props.release.assets}
                defaultOpen={props.isLatest}
                useMirror={props.useMirror}
                strings={props.strings}
                onNotify={props.onNotify}
            />

            <footer class={styles.footer}>
                <a href={props.release.htmlUrl} target="_blank" rel="noopener noreferrer" class={styles.githubLink}>
                    <span>{props.strings().viewOnGithub}</span>
                    <IconExternalLinkLine aria-hidden="true" />
                </a>
            </footer>
        </article>
    );
}
