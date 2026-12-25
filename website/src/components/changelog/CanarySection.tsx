import { createMemo, For, Show } from 'solid-js';
import IconArrowDownSLine from '~icons/ri/arrow-down-s-line';
import IconErrorWarningLine from '~icons/ri/error-warning-line';
import IconExternalLinkLine from '~icons/ri/external-link-line';
import type { ChangelogLocale, RenderedCanaryRelease } from '../../updates/types';
import { Chip } from '../common/Chip';
import type { ChangelogStrings } from './i18n';
import { ReleaseAssets } from './ReleaseAssets';
import { formatReleaseDate } from './ReleaseCard';
import { ReleaseNotes } from './ReleaseNotes';
import cardStyles from './ReleaseCard.module.css';
import styles from './CanarySection.module.css';

export interface CanarySectionProps {
    releases: readonly RenderedCanaryRelease[];
    locale: () => ChangelogLocale;
    useMirror: () => boolean;
    strings: () => ChangelogStrings;
    onNotify: (message: string) => void;
}

function CanaryCard(props: {
    release: RenderedCanaryRelease;
    isLatest: boolean;
    locale: () => ChangelogLocale;
    useMirror: () => boolean;
    strings: () => ChangelogStrings;
    onNotify: (message: string) => void;
}) {
    const shortCommit = () => props.release.commit?.slice(0, 7) ?? null;

    return (
        <article id={props.release.tagName} class={cardStyles.card}>
            <header class={cardStyles.cardHeader}>
                <div class={cardStyles.headingRow}>
                    <h2 class={cardStyles.versionHeading}>{props.release.tagName}</h2>
                    <Show when={props.isLatest}>
                        <Chip tone="tonal">{props.strings().canaryLatestBadge}</Chip>
                    </Show>
                    <Show when={shortCommit()}>
                        {sha => (
                            <Chip tone="outlined">
                                <span class={styles.commitChip}>{`${props.strings().commitLabel}: ${sha()}`}</span>
                            </Chip>
                        )}
                    </Show>
                </div>
                <time class={cardStyles.date} datetime={props.release.publishedAt}>
                    {formatReleaseDate(props.release.publishedAt, props.locale())}
                </time>
            </header>

            <Show
                when={props.release.notesBlocks.length > 0}
                fallback={<p class={styles.mutedText}>{props.strings().canaryNoNotes}</p>}
            >
                <ReleaseNotes blocks={props.release.notesBlocks} />
            </Show>

            <ReleaseAssets
                assets={props.release.assets}
                defaultOpen={props.isLatest}
                useMirror={props.useMirror}
                strings={props.strings}
                onNotify={props.onNotify}
            />

            <footer class={cardStyles.footer}>
                <a href={props.release.htmlUrl} target="_blank" rel="noopener noreferrer" class={cardStyles.githubLink}>
                    <span>{props.strings().viewOnGithub}</span>
                    <IconExternalLinkLine aria-hidden="true" />
                </a>
            </footer>
        </article>
    );
}

export function CanarySection(props: CanarySectionProps) {
    const latest = createMemo(() => props.releases[0] ?? null);
    const older = createMemo(() => props.releases.slice(1));

    return (
        <div class={styles.section}>
            <div class={styles.warningBanner} role="note">
                <IconErrorWarningLine aria-hidden="true" />
                <div>
                    <p class={styles.warningTitle}>{props.strings().canaryWarningTitle}</p>
                    <p class={styles.warningBody}>{props.strings().canaryWarningBody}</p>
                </div>
            </div>

            <Show
                when={latest()}
                fallback={
                    <div class={styles.emptyState}>
                        <p class={styles.emptyTitle}>{props.strings().canaryEmptyTitle}</p>
                        <p class={styles.emptyHint}>{props.strings().canaryEmptyHint}</p>
                    </div>
                }
            >
                {item => (
                    <CanaryCard
                        release={item()}
                        isLatest
                        locale={props.locale}
                        useMirror={props.useMirror}
                        strings={props.strings}
                        onNotify={props.onNotify}
                    />
                )}
            </Show>

            <Show when={older().length > 0}>
                <details class={styles.historyDisclosure}>
                    <summary class={styles.historySummary}>
                        <IconArrowDownSLine class={styles.chevron} aria-hidden="true" />
                        <span>{props.strings().canaryHistorySummary(older().length)}</span>
                    </summary>
                    <div class={styles.historyList}>
                        <For each={older()}>
                            {release => (
                                <CanaryCard
                                    release={release}
                                    isLatest={false}
                                    locale={props.locale}
                                    useMirror={props.useMirror}
                                    strings={props.strings}
                                    onNotify={props.onNotify}
                                />
                            )}
                        </For>
                    </div>
                </details>
            </Show>
        </div>
    );
}
