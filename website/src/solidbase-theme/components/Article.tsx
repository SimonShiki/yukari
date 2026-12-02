import { useSidebar } from '@kobalte/solidbase/client';
import DefaultArticle from '@kobalte/solidbase/default-theme/components/Article.jsx';
import { useLocation } from '@solidjs/router';
import { createEffect, onCleanup, type ParentProps } from 'solid-js';
import {
    flattenSidebarLinks,
    getTransitionKeyframes,
    normalizePath,
    PAGE_TRANSITION_DURATION_MS,
    PAGE_TRANSITION_EASING,
    resolvePageDirection
} from '../utils/pageTransition';
import styles from './Article.module.css';

function readHistoryDepth(): number | null {
    if (typeof window === 'undefined') {
        return null;
    }
    const state = window.history.state as { _depth?: unknown } | null;
    return typeof state?._depth === 'number' && Number.isFinite(state._depth) ? state._depth : null;
}

export default function Article(props: ParentProps) {
    const location = useLocation();
    const sidebar = useSidebar();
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
                sidebarPaths: flattenSidebarLinks(sidebar(), base),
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

    return (
        <div ref={hostEl} class={styles.host}>
            <DefaultArticle>{props.children}</DefaultArticle>
        </div>
    );
}
