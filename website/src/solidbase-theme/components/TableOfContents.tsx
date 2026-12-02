import { useCurrentPageData, type TableOfContentsItemData } from '@kobalte/solidbase/client';
import { createEffect, createSignal, For, onSettled, Show } from 'solid-js';
import { useThemeStrings } from '../utils/i18n';
import Ripple from './Ripple';
import styles from './TableOfContents.module.css';

interface HeadingPosition {
    url: string;
    top?: number;
}

function flattenTocHrefs(item?: TableOfContentsItemData): string[] {
    if (!item) {
        return [];
    }
    return [item.href, ...(item.children ?? []).flatMap(flattenTocHrefs)].filter(Boolean);
}

export default function TableOfContents() {
    const toc = () => {
        const items = useCurrentPageData()()?.toc;
        return items && items.length > 0 ? items : undefined;
    };
    const strings = useThemeStrings();
    const [currentSection, setCurrentSection] = createSignal<string>();
    const [headingPositions, setHeadingPositions] = createSignal<HeadingPosition[]>([]);
    const [scrollY, setScrollY] = createSignal(0);
    const [nativeScrollSpy, setNativeScrollSpy] = createSignal(false);
    let navRef: HTMLElement | undefined;

    const syncAriaCurrent = () => {
        const activeLink = navRef?.querySelector('a:target-current');
        setCurrentSection(activeLink?.getAttribute('href') ?? undefined);
    };

    const computePositions = (items?: TableOfContentsItemData[]) => {
        if (!items) {
            setHeadingPositions([]);
            return;
        }
        setHeadingPositions(
            items.flatMap(flattenTocHrefs).map(href => {
                const el = document.getElementById(href.slice(1));
                if (!el) {
                    return { url: href };
                }
                const style = window.getComputedStyle(el);
                const scrollMt = Number.parseFloat(style.scrollMarginTop) + 1;
                const top = window.scrollY + el.getBoundingClientRect().top - scrollMt - 50;
                return { url: href, top };
            })
        );
    };

    onSettled(() => {
        if (CSS.supports('scroll-target-group: auto')) {
            setNativeScrollSpy(true);
            syncAriaCurrent();
            document.addEventListener('scrollend', syncAriaCurrent, { passive: true });
            return () => document.removeEventListener('scrollend', syncAriaCurrent);
        }

        const onScroll = () => setScrollY(window.scrollY);
        const onResize = () => computePositions(toc());
        onScroll();
        window.addEventListener('scroll', onScroll, { passive: true });
        window.addEventListener('resize', onResize, { passive: true });
        return () => {
            window.removeEventListener('scroll', onScroll);
            window.removeEventListener('resize', onResize);
        };
    });

    createEffect(
        () => [toc(), nativeScrollSpy()] as const,
        ([items, isNative]) => {
            if (!items) {
                setCurrentSection(undefined);
                return;
            }
            if (isNative) {
                requestAnimationFrame(syncAriaCurrent);
                return;
            }
            computePositions(items);
        }
    );

    createEffect(
        () => [scrollY(), headingPositions(), nativeScrollSpy()] as const,
        ([top, positions, isNative]) => {
            if (isNative) {
                return;
            }
            let current = positions[0]?.url;
            for (const heading of positions) {
                if (heading.top === undefined) {
                    continue;
                }
                if (top >= heading.top) {
                    current = heading.url;
                } else {
                    break;
                }
            }
            setCurrentSection(current);
        }
    );

    return (
        <Show when={toc()}>
            {items => (
                <nav ref={navRef} class={styles.toc} aria-label={strings().toc.heading}>
                    <span class={styles.heading}>{strings().toc.heading}</span>
                    <ol class={styles.list}>
                        <For each={items()}>
                            {item => (
                                <TableOfContentsItem
                                    data={item}
                                    current={currentSection()}
                                    nativeSpy={nativeScrollSpy()}
                                    onNavigate={syncAriaCurrent}
                                />
                            )}
                        </For>
                    </ol>
                </nav>
            )}
        </Show>
    );
}

function TableOfContentsItem(props: {
    data: TableOfContentsItemData;
    current?: string;
    nativeSpy: boolean;
    onNavigate: () => void;
}) {
    const isCurrent = () => props.data.href === props.current;

    const handleClick = (event: MouseEvent) => {
        const target = document.getElementById(props.data.href.slice(1));
        if (!target) {
            return;
        }
        event.preventDefault();
        const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
        target.scrollIntoView({ behavior: reduced ? 'auto' : 'smooth' });
        history.replaceState(history.state, '', props.data.href);
        if (props.nativeSpy) {
            requestAnimationFrame(props.onNavigate);
        }
    };

    return (
        <li class={styles.item}>
            <a
                onClick={handleClick}
                href={props.data.href}
                class={{
                    [styles.link]: true,
                    [styles.linkActive]: !props.nativeSpy && isCurrent()
                }}
                aria-current={isCurrent() ? 'location' : 'false'}
            >
                <Ripple />
                <span class={styles.linkLabel}>{props.data.title}</span>
            </a>
            <Show when={props.data.children.length > 0}>
                <ol>
                    <For each={props.data.children}>
                        {nested => (
                            <TableOfContentsItem
                                data={nested}
                                current={props.current}
                                nativeSpy={props.nativeSpy}
                                onNavigate={props.onNavigate}
                            />
                        )}
                    </For>
                </ol>
            </Show>
        </li>
    );
}
