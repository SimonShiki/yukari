import { createMemo, createSignal, For, onSettled, Show } from 'solid-js';
import IconCloseLine from '~icons/ri/close-line';
import IconSearchLine from '~icons/ri/search-line';
import {
    collectSearchEntries,
    searchConfigCatalog,
    type ConfigSearchEntry
} from '../../config-editor/model/searchCatalog';
import { useConfigEditor } from '../../config-editor/store/context';
import { IconButton } from '../common/IconButton';
import styles from './ConfigSearchBar.module.css';

export function ConfigSearchBar() {
    const { controller, strings } = useConfigEditor();
    const [query, setQuery] = createSignal('');
    const [open, setOpen] = createSignal(false);
    const [activeIndex, setActiveIndex] = createSignal(0);

    let rootRef: HTMLElement | undefined;
    let inputRef: HTMLInputElement | undefined;

    const results = createMemo(() => {
        const q = query().trim();
        if (!q || !strings().search.label || typeof document === 'undefined') {
            return [];
        }
        const form = document.querySelector('[data-editor-form]');
        return form ? searchConfigCatalog(collectSearchEntries(form), q) : [];
    });
    const hasQuery = () => query().trim().length > 0;
    const isDropdownOpen = () => open() && hasQuery();

    const selectEntry = (entry: ConfigSearchEntry) => {
        controller.jumpToField(entry.id, entry.tab, entry.sectionId);
        setOpen(false);
    };

    const tabLabel = (tab: 'basic' | 'advanced') =>
        tab === 'basic' ? strings().page.tabBasic : strings().page.tabAdvanced;

    onSettled(() => {
        const onPointerDown = (event: PointerEvent) => {
            if (rootRef && !rootRef.contains(event.target as Node)) {
                setOpen(false);
            }
        };
        const onGlobalKeyDown = (event: KeyboardEvent) => {
            if (event.key !== '/' || event.ctrlKey || event.metaKey || event.altKey) {
                return;
            }
            const target = event.target;
            if (
                target instanceof HTMLInputElement ||
                target instanceof HTMLTextAreaElement ||
                target instanceof HTMLSelectElement ||
                (target instanceof HTMLElement && target.isContentEditable)
            ) {
                return;
            }
            event.preventDefault();
            inputRef?.focus();
            setOpen(true);
        };
        document.addEventListener('pointerdown', onPointerDown);
        document.addEventListener('keydown', onGlobalKeyDown);
        return () => {
            document.removeEventListener('pointerdown', onPointerDown);
            document.removeEventListener('keydown', onGlobalKeyDown);
        };
    });

    const handleKeyDown = (event: KeyboardEvent) => {
        const hits = results();
        if (event.key === 'Escape') {
            if (open()) {
                setOpen(false);
            } else if (hasQuery()) {
                setQuery('');
            }
            return;
        }
        if (hits.length === 0) {
            return;
        }
        if (event.key === 'ArrowDown') {
            event.preventDefault();
            setOpen(true);
            setActiveIndex(prev => (prev + 1) % hits.length);
            return;
        }
        if (event.key === 'ArrowUp') {
            event.preventDefault();
            setOpen(true);
            setActiveIndex(prev => (prev - 1 + hits.length) % hits.length);
            return;
        }
        if (event.key === 'Enter' && isDropdownOpen()) {
            event.preventDefault();
            const chosen = hits[activeIndex()] ?? hits[0];
            if (chosen) {
                selectEntry(chosen);
            }
        }
    };

    return (
        <search ref={rootRef} class={styles.searchRoot} aria-label={strings().search.label}>
            <div class={styles.searchBar}>
                <span class={styles.leadingIcon} aria-hidden="true">
                    <IconSearchLine />
                </span>
                <input
                    ref={inputRef}
                    type="search"
                    role="combobox"
                    class={styles.input}
                    value={query()}
                    placeholder={strings().search.placeholder}
                    aria-label={strings().search.label}
                    aria-expanded={isDropdownOpen() ? 'true' : 'false'}
                    aria-controls="config-search-results"
                    aria-activedescendant={
                        isDropdownOpen() && results().length > 0 ? `config-search-opt-${activeIndex()}` : undefined
                    }
                    autocomplete="off"
                    data-lpignore="true"
                    data-1p-ignore="true"
                    data-bwignore="true"
                    data-form-type="other"
                    autocorrect="off"
                    autocapitalize="none"
                    spellcheck="false"
                    onFocus={() => {
                        if (hasQuery()) {
                            setOpen(true);
                        }
                    }}
                    onInput={e => {
                        setQuery(e.currentTarget.value);
                        setActiveIndex(0);
                        setOpen(true);
                    }}
                    onKeyDown={handleKeyDown}
                />
                <Show
                    when={hasQuery()}
                    fallback={
                        <kbd class={styles.shortcut} aria-hidden="true">
                            {strings().search.shortcutHint}
                        </kbd>
                    }
                >
                    <IconButton
                        label={strings().search.clear}
                        onClick={() => {
                            setQuery('');
                            setActiveIndex(0);
                            setOpen(false);
                            inputRef?.focus();
                        }}
                    >
                        <IconCloseLine />
                    </IconButton>
                </Show>
            </div>

            <Show when={isDropdownOpen()}>
                <div id="config-search-results" role="listbox" class={styles.dropdown}>
                    <Show
                        when={results().length > 0}
                        fallback={<div class={styles.empty}>{strings().search.empty}</div>}
                    >
                        <For each={results()}>
                            {(entry, idx) => (
                                <button
                                    id={`config-search-opt-${idx()}`}
                                    type="button"
                                    role="option"
                                    aria-selected={activeIndex() === idx() ? 'true' : 'false'}
                                    class={{
                                        [styles.resultItem]: true,
                                        [styles.resultItemActive]: activeIndex() === idx()
                                    }}
                                    onMouseEnter={() => setActiveIndex(idx())}
                                    onClick={() => selectEntry(entry)}
                                >
                                    <div class={styles.resultTop}>
                                        <span class={styles.resultTitle}>{entry.title}</span>
                                        <code class={styles.resultKey}>{entry.key}</code>
                                    </div>
                                    <span class={styles.resultMeta}>
                                        {tabLabel(entry.tab)} · {entry.sectionTitle} — {entry.description}
                                    </span>
                                </button>
                            )}
                        </For>
                    </Show>
                </div>
            </Show>
        </search>
    );
}
