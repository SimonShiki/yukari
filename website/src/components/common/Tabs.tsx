import { For, Show } from 'solid-js';
import Ripple from '../../solidbase-theme/components/Ripple';
import styles from './Tabs.module.css';

export interface TabItem<T extends string> {
    id: T;
    label: string;
    badgeCount?: () => number;
    hiddenOnDesktop?: boolean;
}

export interface TabsProps<T extends string> {
    label: string;
    tabs: readonly TabItem<T>[];
    activeTab: () => T;
    onSelect: (id: T) => void;
    mobileOnlyClass?: string;
}

export function Tabs<T extends string>(props: TabsProps<T>) {
    let tablistEl: HTMLDivElement | undefined;

    const handleKeyDown = (event: KeyboardEvent) => {
        const buttons = Array.from(tablistEl?.querySelectorAll<HTMLButtonElement>('[role="tab"]') ?? []).filter(
            btn => btn.offsetParent !== null
        );
        const currentVisibleIdx = buttons.indexOf(event.currentTarget as HTMLButtonElement);
        if (currentVisibleIdx < 0 || buttons.length === 0) {
            return;
        }

        let targetIdx = currentVisibleIdx;
        if (event.key === 'ArrowRight') {
            targetIdx = (currentVisibleIdx + 1) % buttons.length;
        } else if (event.key === 'ArrowLeft') {
            targetIdx = (currentVisibleIdx - 1 + buttons.length) % buttons.length;
        } else if (event.key === 'Home') {
            targetIdx = 0;
        } else if (event.key === 'End') {
            targetIdx = buttons.length - 1;
        } else {
            return;
        }

        event.preventDefault();
        const nextBtn = buttons[targetIdx];
        nextBtn.focus();
        const nextId = nextBtn.dataset.tabId as T | undefined;
        if (nextId) {
            props.onSelect(nextId);
        }
    };

    return (
        <div ref={tablistEl} class={styles.tablist} role="tablist" aria-label={props.label}>
            <For each={props.tabs}>
                {tab => {
                    const selected = () => props.activeTab() === tab.id;
                    const count = () => tab.badgeCount?.() ?? 0;
                    return (
                        <button
                            type="button"
                            role="tab"
                            id={`tab-${tab.id}`}
                            data-tab-id={tab.id}
                            aria-selected={selected() ? 'true' : 'false'}
                            tabindex={selected() ? 0 : -1}
                            class={{
                                [styles.tab]: true,
                                [props.mobileOnlyClass ?? '']: Boolean(tab.hiddenOnDesktop && props.mobileOnlyClass)
                            }}
                            onClick={() => props.onSelect(tab.id)}
                            onKeyDown={e => handleKeyDown(e)}
                        >
                            <Ripple />
                            <span class={styles.tabContent}>
                                <span>{tab.label}</span>
                                <Show when={count() > 0}>
                                    <span class={styles.badge}>{count()}</span>
                                </Show>
                            </span>
                        </button>
                    );
                }}
            </For>
        </div>
    );
}
