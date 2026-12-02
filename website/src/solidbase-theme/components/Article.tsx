import { useCurrentPageData, useLocale, useSidebar } from '@kobalte/solidbase/client';
import defaultStyles from '@kobalte/solidbase/default-theme/components/Article.module.css';
import { useDefaultThemeComponents, useDefaultThemeState } from '@kobalte/solidbase/default-theme/context.jsx';
import { mobileLayout } from '@kobalte/solidbase/default-theme/globals.js';
import { useSolidBaseContext, useThemeText } from '@kobalte/solidbase/default-theme/utils.js';
import { useLocation } from '@solidjs/router';
import { createEffect, onCleanup, Show, type ParentProps } from 'solid-js';
import { useThemeStrings } from '../utils/i18n';
import {
    flattenSidebarLinks,
    getTransitionKeyframes,
    normalizePath,
    PAGE_TRANSITION_DURATION_MS,
    PAGE_TRANSITION_EASING,
    resolvePageDirection,
    resolvePrevNextLinks
} from '../utils/pageTransition';
import styles from './Article.module.css';

function readHistoryDepth(): number | null {
    if (typeof window === 'undefined') {
        return null;
    }
    const state = window.history.state as { _depth?: unknown } | null;
    return typeof state?._depth === 'number' && Number.isFinite(state._depth) ? state._depth : null;
}

function resolveAppHref(path: string, base: string): string {
    if (path.startsWith('http://') || path.startsWith('https://')) {
        return path;
    }
    const cleanBase = base.replace(/\/$/, '');
    return path.startsWith('/') ? `${cleanBase}${path}` : path;
}

export default function Article(props: ParentProps) {
    const location = useLocation();
    const locale = useLocale();
    const sidebar = useSidebar();
    const strings = useThemeStrings();
    const { config } = useSolidBaseContext();
    const text = useThemeText();
    const { frontmatter } = useDefaultThemeState();
    const { TableOfContents, Link, LastUpdated, Footer, Hero, Features } = useDefaultThemeComponents();
    const pageData = useCurrentPageData();
    const base = import.meta.env.BASE_URL;
    let hostEl: HTMLDivElement | undefined;
    let activeAnimation: Animation | undefined;
    let prevDepth: number | null = readHistoryDepth();

    const prefersReducedMotion = () =>
        typeof window !== 'undefined' && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    createEffect(
        () => normalizePath(location.pathname, base),
        (nextPath, prevPath) => {
            const nextDepth = readHistoryDepth();

            if (prevPath === undefined || prevPath === nextPath) {
                prevDepth = nextDepth;
                return;
            }

            const fromDepth = prevDepth;
            // Synchronize depth after Solid Router's settled pushState/replaceState runs.
            queueMicrotask(() => {
                prevDepth = readHistoryDepth();
            });

            if (!hostEl || typeof hostEl.animate !== 'function' || prefersReducedMotion()) {
                return;
            }

            const direction = resolvePageDirection({
                fromPath: prevPath,
                toPath: nextPath,
                sidebarPaths: flattenSidebarLinks(sidebar(), base).map(path =>
                    normalizePath(locale.applyPathPrefix(path), base)
                ),
                fromDepth,
                toDepth: nextDepth
            });

            activeAnimation?.cancel();
            const animation = hostEl.animate(getTransitionKeyframes(direction), {
                duration: PAGE_TRANSITION_DURATION_MS,
                easing: PAGE_TRANSITION_EASING,
                fill: 'none'
            });
            activeAnimation = animation;

            animation.finished
                .catch(() => {})
                .finally(() => {
                    if (activeAnimation === animation) {
                        activeAnimation = undefined;
                    }
                });
        }
    );

    onCleanup(() => {
        activeAnimation?.cancel();
        activeAnimation = undefined;
    });

    const prevNext = () => resolvePrevNextLinks(sidebar(), locale.routePath());
    const customTitle = (r: unknown) =>
        typeof r === 'string' ? r : typeof r === 'object' && r !== null && 'text' in r ? String(r.text) : undefined;
    const customLink = (r: unknown) =>
        typeof r === 'object' && r !== null && 'link' in r && typeof r.link === 'string' ? r.link : undefined;

    const prevEntry = () => {
        const fm = frontmatter()?.prev;
        if (fm === false) {
            return undefined;
        }
        const link = customLink(fm) ?? prevNext().prev?.link;
        const title = customTitle(fm) ?? prevNext().prev?.title;
        if (!link || !title) {
            return undefined;
        }
        return { title, href: resolveAppHref(locale.applyPathPrefix(link), base) };
    };

    const nextEntry = () => {
        const fm = frontmatter()?.next;
        if (fm === false) {
            return undefined;
        }
        const link = customLink(fm) ?? prevNext().next?.link;
        const title = customTitle(fm) ?? prevNext().next?.title;
        if (!link || !title) {
            return undefined;
        }
        return { title, href: resolveAppHref(locale.applyPathPrefix(link), base) };
    };

    return (
        <div ref={hostEl} class={styles.host}>
            <article class={defaultStyles.article}>
                <div class={defaultStyles.content}>
                    <Show when={frontmatter()?.hero}>{data => <Hero data={data()!} />}</Show>
                    <Show when={frontmatter()?.features}>{data => <Features features={data()!} />}</Show>

                    {props.children}

                    <div class={defaultStyles.info}>
                        <Show when={frontmatter()?.lastUpdated} fallback={<div />}>
                            <LastUpdated />
                        </Show>

                        <div class={defaultStyles.actions}>
                            <Show when={pageData()?.editLink && frontmatter()?.editLink}>
                                <Link href={pageData()!.editLink!}>{text.editPage}</Link>
                            </Show>
                        </div>
                    </div>

                    <Show when={prevEntry() || nextEntry()}>
                        <nav class={defaultStyles.related}>
                            <div>
                                <Show when={prevEntry()}>
                                    {entry => (
                                        <a class={defaultStyles.prev} href={entry().href}>
                                            <span>{strings().article.previous}</span>
                                            {entry().title}
                                        </a>
                                    )}
                                </Show>
                            </div>
                            <div>
                                <Show when={nextEntry()}>
                                    {entry => (
                                        <a class={defaultStyles.next} href={entry().href}>
                                            <span>{strings().article.next}</span>
                                            {entry().title}
                                        </a>
                                    )}
                                </Show>
                            </div>
                        </nav>
                    </Show>

                    <Show when={config().themeConfig?.footer !== false && frontmatter()?.footer !== false}>
                        <Footer />
                    </Show>
                </div>

                <Show when={!mobileLayout() && (frontmatter()?.toc ?? frontmatter()?.layout !== 'home')}>
                    <aside class={defaultStyles.aside}>
                        <TableOfContents />
                    </aside>
                </Show>
            </article>
        </div>
    );
}
