import { createSignal, For, onCleanup, onSettled, Show } from 'solid-js';
import { changelogData } from 'virtual:yukari/changelog';
import IconGlobalLine from '~icons/ri/global-line';
import {
    detectClientMainlandChina,
    detectClientPlatform,
    type DetectedPlatform
} from '../../solidbase-theme/utils/download';
import { AssistChip } from '../common/Chip';
import { Snackbar } from '../common/Snackbar';
import { Tabs, type TabItem } from '../common/Tabs';
import { CanarySection } from './CanarySection';
import styles from './ChangelogPage.module.css';
import { useChangelogLocale, useChangelogStrings } from './i18n';
import { ReleaseCard } from './ReleaseCard';

type ChannelTab = 'stable' | 'canary';

function hiddenAttr(isHidden: boolean): boolean | 'until-found' | undefined {
    return isHidden ? 'until-found' : undefined;
}

export function ChangelogPage() {
    const locale = useChangelogLocale();
    const strings = useChangelogStrings();

    const [activeTab, setActiveTab] = createSignal<ChannelTab>('stable');
    const [platform, setPlatform] = createSignal<DetectedPlatform | null>(null);
    const [useMirror, setUseMirror] = createSignal(false);
    const [snackbar, setSnackbar] = createSignal<string | null>(null);

    let stablePanelEl: HTMLDivElement | undefined;
    let canaryPanelEl: HTMLDivElement | undefined;
    let snackbarTimer: ReturnType<typeof setTimeout> | undefined;

    const notify = (message: string) => {
        setSnackbar(message);
        if (snackbarTimer) {
            clearTimeout(snackbarTimer);
        }
        snackbarTimer = setTimeout(() => setSnackbar(null), 2400);
    };

    onCleanup(() => {
        if (snackbarTimer) {
            clearTimeout(snackbarTimer);
        }
    });

    onSettled(() => {
        let cancelled = false;
        setUseMirror(detectClientMainlandChina());

        detectClientPlatform()
            .then(detected => {
                if (!cancelled) {
                    setPlatform(detected);
                }
            })
            .catch(error => {
                console.error('Failed to detect client platform:', error);
            });

        const hash = decodeURIComponent(window.location.hash.replace(/^#/, ''));
        if (hash) {
            const isCanaryHash = changelogData.canary.some(release => release.tagName === hash);
            if (isCanaryHash) {
                setActiveTab('canary');
            }
            requestAnimationFrame(() => {
                document.getElementById(hash)?.scrollIntoView({ block: 'start' });
            });
        }

        const onStableMatch = () => setActiveTab('stable');
        const onCanaryMatch = () => setActiveTab('canary');
        stablePanelEl?.addEventListener('beforematch', onStableMatch);
        canaryPanelEl?.addEventListener('beforematch', onCanaryMatch);

        return () => {
            cancelled = true;
            stablePanelEl?.removeEventListener('beforematch', onStableMatch);
            canaryPanelEl?.removeEventListener('beforematch', onCanaryMatch);
        };
    });

    const tabs = (): readonly TabItem<ChannelTab>[] => [
        { id: 'stable', label: strings().tabStable },
        { id: 'canary', label: strings().tabCanary }
    ];

    return (
        <div class={styles.root}>
            <header class={styles.header}>
                <div class={styles.titleGroup}>
                    <h1 class={styles.title}>{strings().title}</h1>
                    <p class={styles.subtitle}>{strings().subtitle}</p>
                </div>
                <div class={styles.controls}>
                    <AssistChip
                        tone={useMirror() ? 'tonal' : 'outlined'}
                        icon={<IconGlobalLine aria-hidden="true" />}
                        title={strings().mirrorToggleTitle}
                        onClick={() => setUseMirror(prev => !prev)}
                    >
                        {useMirror() ? strings().mirrorOn : strings().mirrorOff}
                    </AssistChip>
                </div>
            </header>

            <Tabs label={strings().tabsLabel} tabs={tabs()} activeTab={activeTab} onSelect={setActiveTab} />

            <div
                ref={stablePanelEl}
                role="tabpanel"
                aria-labelledby="tab-stable"
                hidden={hiddenAttr(activeTab() !== 'stable') as boolean | undefined}
            >
                <div class={styles.panelInner}>
                    <Show
                        when={changelogData.stable.length > 0}
                        fallback={
                            <div class={styles.emptyState}>
                                <p class={styles.emptyTitle}>{strings().emptyStableTitle}</p>
                                <p class={styles.emptyHint}>{strings().emptyStableHint}</p>
                            </div>
                        }
                    >
                        <For each={changelogData.stable}>
                            {(release, index) => (
                                <ReleaseCard
                                    release={release}
                                    isLatest={index() === 0}
                                    locale={locale}
                                    platform={platform}
                                    useMirror={useMirror}
                                    strings={strings}
                                    onNotify={notify}
                                />
                            )}
                        </For>
                    </Show>
                </div>
            </div>

            <div
                ref={canaryPanelEl}
                role="tabpanel"
                aria-labelledby="tab-canary"
                hidden={hiddenAttr(activeTab() !== 'canary') as boolean | undefined}
            >
                <div class={styles.panelInner}>
                    <CanarySection
                        releases={changelogData.canary}
                        locale={locale}
                        useMirror={useMirror}
                        strings={strings}
                        onNotify={notify}
                    />
                </div>
            </div>

            <Snackbar message={snackbar} />
        </div>
    );
}
