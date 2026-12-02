import { useLocale } from '@kobalte/solidbase/client';
import { useNavigate } from '@solidjs/router';
import { Portal } from '@solidjs/web';
import { createEffect, createMemo, createSignal, For, onSettled, Show } from 'solid-js';
import IconArrowRightSLine from '~icons/ri/arrow-right-s-line';
import IconCloseLine from '~icons/ri/close-line';
import IconCornerDownLeftLine from '~icons/ri/corner-down-left-line';
import IconFileTextLine from '~icons/ri/file-text-line';
import IconHashtag from '~icons/ri/hashtag';
import IconSearchLine from '~icons/ri/search-line';
import { searchSections, type SearchHit, type TextSegment } from '../../search/queryIndex';
import type { SearchDocumentSection } from '../../search/types';
import { useThemeStrings } from '../utils/i18n';
import Ripple from './Ripple';
import styles from './SearchModal.module.css';

interface SearchModalProps {
    open: boolean;
    onClose: () => void;
}

function resolveAppHref(path: string): string {
    const base = import.meta.env.BASE_URL.replace(/\/$/, '');
    return path.startsWith('/') ? `${base}${path}` : path;
}

function HighlightedText(props: { segments: TextSegment[] }) {
    return (
        <For each={props.segments}>
            {segment => (
                <Show when={segment.matched} fallback={segment.text}>
                    <mark class={styles.highlight}>{segment.text}</mark>
                </Show>
            )}
        </For>
    );
}

export default function SearchModal(props: SearchModalProps) {
    const locale = useLocale();
    const strings = useThemeStrings();
    const navigate = useNavigate();

    const [query, setQuery] = createSignal('');
    const [activeIndex, setActiveIndex] = createSignal(0);
    const [sections, setSections] = createSignal<SearchDocumentSection[]>([]);
    let inputRef: HTMLInputElement | undefined;
    let indexLoaded = false;

    const currentLocale = (): 'en' | 'zh' => (locale.currentLocale().code.toLowerCase().startsWith('zh') ? 'zh' : 'en');

    const defaultPageHits = createMemo<SearchHit[]>(() => {
        const seenRoutes = new Set<string>();
        const targetLocale = currentLocale();
        const items: SearchHit[] = [];

        for (const section of sections()) {
            if (section.locale !== targetLocale || seenRoutes.has(section.routePath)) {
                continue;
            }
            seenRoutes.add(section.routePath);
            items.push({
                section: {
                    ...section,
                    anchor: undefined,
                    sectionTitle: section.pageTitle
                },
                score: 1,
                titleSegments: [{ text: section.pageTitle, matched: false }],
                snippetSegments: section.content ? [{ text: section.content, matched: false }] : []
            });
        }

        return items;
    });

    const hits = createMemo<SearchHit[]>(() => {
        const trimmed = query().trim();
        if (!trimmed) {
            return defaultPageHits();
        }
        return searchSections(sections(), trimmed, currentLocale());
    });

    createEffect(
        () => props.open,
        open => {
            if (!open) {
                return;
            }

            setActiveIndex(0);

            if (!indexLoaded) {
                indexLoaded = true;
                void import('virtual:yukari/search-index').then(mod => {
                    setSections(mod.searchIndex);
                });
            }

            queueMicrotask(() => {
                inputRef?.focus();
                inputRef?.select();
            });
        }
    );

    createEffect(
        () => hits().length,
        length => {
            if (activeIndex() >= length) {
                setActiveIndex(Math.max(0, length - 1));
            }
        }
    );

    onSettled(() => {
        const onKeyDown = (event: KeyboardEvent) => {
            if (props.open && event.key === 'Escape') {
                event.preventDefault();
                props.onClose();
            }
        };
        document.addEventListener('keydown', onKeyDown);
        return () => document.removeEventListener('keydown', onKeyDown);
    });

    const buildHref = (section: SearchDocumentSection) => resolveAppHref(`${section.routePath}${section.anchor ?? ''}`);

    const openHit = (hit: SearchHit | undefined) => {
        if (!hit) {
            return;
        }
        const href = buildHref(hit.section);
        props.onClose();
        navigate(href);
    };

    const handleInputKeyDown = (event: KeyboardEvent) => {
        const results = hits();
        if (results.length === 0) {
            return;
        }

        if (event.key === 'ArrowDown') {
            event.preventDefault();
            setActiveIndex(prev => (prev + 1) % results.length);
        } else if (event.key === 'ArrowUp') {
            event.preventDefault();
            setActiveIndex(prev => (prev - 1 + results.length) % results.length);
        } else if (event.key === 'Enter') {
            event.preventDefault();
            openHit(results[activeIndex()]);
        }
    };

    return (
        <Show when={props.open}>
            <Portal>
                <div
                    class={styles.backdrop}
                    onPointerDown={event => {
                        if (event.target === event.currentTarget) {
                            props.onClose();
                        }
                    }}
                >
                    <div
                        class={styles.dialog}
                        role="dialog"
                        aria-modal="true"
                        aria-label={strings().search.dialogLabel}
                    >
                        <div class={styles.searchBar}>
                            <IconSearchLine class={styles.searchIcon} aria-hidden="true" />
                            <input
                                ref={inputRef}
                                type="search"
                                class={styles.input}
                                value={query()}
                                placeholder={strings().search.inputPlaceholder}
                                aria-label={strings().search.dialogLabel}
                                onInput={event => {
                                    setQuery(event.currentTarget.value);
                                    setActiveIndex(0);
                                }}
                                onKeyDown={handleInputKeyDown}
                            />
                            <Show when={query().length > 0}>
                                <button
                                    type="button"
                                    class={styles.iconButton}
                                    aria-label={strings().search.clearLabel}
                                    onClick={() => {
                                        setQuery('');
                                        setActiveIndex(0);
                                        inputRef?.focus();
                                    }}
                                >
                                    <Ripple />
                                    <IconCloseLine aria-hidden="true" />
                                </button>
                            </Show>
                        </div>

                        <div class={styles.results} role="listbox" aria-label={strings().search.dialogLabel}>
                            <Show when={!query().trim() && hits().length > 0}>
                                <div class={styles.groupLabel}>{strings().search.emptyPrompt}</div>
                            </Show>

                            <Show
                                when={hits().length > 0}
                                fallback={
                                    <Show when={query().trim().length > 0}>
                                        <div class={styles.emptyState}>
                                            {strings().search.noResults}{' '}
                                            <span class={styles.emptyQuery}>“{query().trim()}”</span>
                                        </div>
                                    </Show>
                                }
                            >
                                <For each={hits()}>
                                    {(hit, index) => {
                                        const isActive = () => index() === activeIndex();
                                        const isHeading = () =>
                                            Boolean(hit.section.anchor) &&
                                            hit.section.sectionTitle !== hit.section.pageTitle;

                                        return (
                                            <a
                                                href={buildHref(hit.section)}
                                                role="option"
                                                aria-selected={isActive() ? 'true' : 'false'}
                                                class={{
                                                    [styles.resultItem]: true,
                                                    [styles.resultItemActive]: isActive()
                                                }}
                                                onPointerEnter={() => setActiveIndex(index())}
                                                onClick={() => props.onClose()}
                                            >
                                                <Ripple />
                                                <Show
                                                    when={isHeading()}
                                                    fallback={
                                                        <IconFileTextLine
                                                            class={styles.resultIcon}
                                                            aria-hidden="true"
                                                        />
                                                    }
                                                >
                                                    <IconHashtag class={styles.resultIcon} aria-hidden="true" />
                                                </Show>
                                                <div class={styles.resultBody}>
                                                    <div class={styles.resultHeader}>
                                                        <Show when={isHeading()}>
                                                            <span class={styles.resultPage}>
                                                                {hit.section.pageTitle}
                                                            </span>
                                                            <IconArrowRightSLine
                                                                class={styles.resultSeparator}
                                                                aria-hidden="true"
                                                            />
                                                        </Show>
                                                        <span class={styles.resultTitle}>
                                                            <HighlightedText segments={hit.titleSegments} />
                                                        </span>
                                                    </div>
                                                    <Show when={hit.snippetSegments.length > 0}>
                                                        <p class={styles.resultSnippet}>
                                                            <HighlightedText segments={hit.snippetSegments} />
                                                        </p>
                                                    </Show>
                                                </div>
                                                <IconCornerDownLeftLine
                                                    class={styles.resultAction}
                                                    aria-hidden="true"
                                                />
                                            </a>
                                        );
                                    }}
                                </For>
                            </Show>
                        </div>

                        <div class={styles.footer}>
                            <span class={styles.hintItem}>
                                <kbd class={styles.kbd}>↑</kbd>
                                <kbd class={styles.kbd}>↓</kbd>
                                {strings().search.navigateHint}
                            </span>
                            <span class={styles.hintItem}>
                                <kbd class={styles.kbd}>↵</kbd>
                                {strings().search.selectHint}
                            </span>
                            <span class={styles.hintItem}>
                                <kbd class={styles.kbd}>Esc</kbd>
                                {strings().search.closeHint}
                            </span>
                        </div>
                    </div>
                </div>
            </Portal>
        </Show>
    );
}
