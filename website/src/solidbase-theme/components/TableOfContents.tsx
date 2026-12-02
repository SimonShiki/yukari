import { useCurrentPageData, type TableOfContentsItemData } from '@kobalte/solidbase/client';
import styles from '@kobalte/solidbase/default-theme/components/TableOfContents.module.css';
import { useLocation } from '@solidjs/router';
import { createEffect, createSignal, For, onSettled, Show } from 'solid-js';
import { useThemeStrings } from '../utils/i18n';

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
    const toc = () => useCurrentPageData()()?.toc;
    const strings = useThemeStrings();
    const [currentSection, setCurrentSection] = createSignal<string>();
    const [headingPositions, setHeadingPositions] = createSignal<HeadingPosition[]>([]);
    const [scrollY, setScrollY] = createSignal(0);

    onSettled(() => {
        const onScroll = () => setScrollY(window.scrollY);
        onScroll();
        window.addEventListener('scroll', onScroll, { passive: true });
        return () => window.removeEventListener('scroll', onScroll);
    });

    createEffect(
        () => toc(),
        items => {
            if (!items) {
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
        }
    );

    createEffect(
        () => [scrollY(), headingPositions()] as const,
        ([top, positions]) => {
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
                <nav class={styles.toc}>
                    <span>{strings().toc.heading}</span>
                    <ol>
                        <For each={items()}>
                            {item => <TableOfContentsItem data={item} current={currentSection()} />}
                        </For>
                    </ol>
                </nav>
            )}
        </Show>
    );
}

function TableOfContentsItem(props: { data: TableOfContentsItemData; current?: string }) {
    const location = useLocation();

    const handleClick = () => {
        const header = document.querySelector('header');
        header?.setAttribute('data-scrolling-to-header', '');
        document.getElementById(props.data.href.slice(1))?.scrollIntoView(true);
        setTimeout(() => header?.removeAttribute('data-scrolling-to-header'));
    };

    return (
        <li class={styles.item}>
            <a
                onClick={handleClick}
                href={props.data.href}
                class={props.data.href === props.current ? styles.active : undefined}
                aria-current={location.hash === props.data.href ? 'location' : 'false'}
            >
                {props.data.title}
            </a>
            <Show when={props.data.children && props.data.children.length > 0}>
                <ol>
                    <For each={props.data.children}>
                        {nested => <TableOfContentsItem data={nested} current={props.current} />}
                    </For>
                </ol>
            </Show>
        </li>
    );
}
