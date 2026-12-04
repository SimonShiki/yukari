import { getLocaleLink, useLocale, type SidebarItem } from '@kobalte/solidbase/client';
import { useDefaultThemeComponents } from '@kobalte/solidbase/default-theme/context.jsx';
import { type DefaultThemeSidebarItemOptions } from '@kobalte/solidbase/default-theme/sidebar.js';
import { useRouteConfig } from '@kobalte/solidbase/default-theme/utils.js';
import { createEffect, onSettled } from 'solid-js';
import IconCloseLine from '~icons/ri/close-line';
import yukariLogoUrl from '../../assets/yukari-logo.svg';
import { useThemeStrings } from '../utils/i18n';
import Ripple from './Ripple';
import { resolveAppHref, SidebarNavList } from './SidebarNav';
import styles from './MobileNavDrawer.module.css';

interface MobileNavDrawerProps {
    open: boolean;
    onOpenChange: (open: boolean) => void;
    sidebar: {
        prefix: string;
        items: SidebarItem<DefaultThemeSidebarItemOptions>[];
    };
}

export default function MobileNavDrawer(props: MobileNavDrawerProps) {
    const { ProjectSelector } = useDefaultThemeComponents();
    const config = useRouteConfig();
    const locale = useLocale();
    const strings = useThemeStrings();
    const homeHref = () => resolveAppHref(getLocaleLink(locale.currentLocale()));

    let dialogRef: HTMLDialogElement | undefined;
    let scrollerRef: HTMLDivElement | undefined;
    let sheetRef: HTMLElement | undefined;
    let hasOpened = false;

    const prefersReducedMotion = () =>
        typeof window !== 'undefined' && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    const openDrawer = async () => {
        const dialog = dialogRef;
        const scroller = scrollerRef;
        const sheet = sheetRef;
        if (!dialog || !scroller || !sheet) {
            return;
        }
        hasOpened = false;
        if (!dialog.open) {
            dialog.showModal();
        }
        scroller.style.scrollSnapType = 'none';
        if (!CSS.supports('scroll-initial-target', 'nearest') || scroller.scrollLeft < sheet.offsetWidth * 0.5) {
            scroller.scrollTo({ left: sheet.offsetWidth, behavior: 'instant' });
            await new Promise<void>(resolve => requestAnimationFrame(() => requestAnimationFrame(() => resolve())));
        }
        scroller.scrollTo({ left: 0, behavior: prefersReducedMotion() ? 'instant' : 'smooth' });
    };

    const closeDrawer = () => {
        const scroller = scrollerRef;
        const sheet = sheetRef;
        if (!dialogRef?.open || !scroller || !sheet) {
            props.onOpenChange(false);
            return;
        }
        scroller.style.scrollSnapType = 'none';
        scroller.scrollTo({ left: sheet.offsetWidth, behavior: prefersReducedMotion() ? 'instant' : 'smooth' });
    };

    onSettled(() => {
        const dialog = dialogRef;
        const scroller = scrollerRef;
        const sheet = sheetRef;
        if (!dialog || !scroller || !sheet) {
            return;
        }

        const cleanups: (() => void)[] = [];

        if (!CSS.supports('animation-timeline: scroll()')) {
            const onScroll = () => {
                if (sheet.offsetWidth > 0) {
                    const ratio = Math.max(0, Math.min(1, 1 - scroller.scrollLeft / sheet.offsetWidth));
                    dialog.style.setProperty('--drawer-backdrop', String(ratio));
                }
            };
            scroller.addEventListener('scroll', onScroll, { passive: true });
            cleanups.push(() => scroller.removeEventListener('scroll', onScroll));
        }

        const onScrollEnd = () => {
            scroller.style.scrollSnapType = '';
        };
        scroller.addEventListener('scrollend', onScrollEnd, { passive: true });
        cleanups.push(() => scroller.removeEventListener('scrollend', onScrollEnd));

        const visibleThreshold = 1 / Math.max(window.innerWidth, 1);
        const observer = new IntersectionObserver(
            entries => {
                const entry = entries.at(-1);
                if (!entry) {
                    return;
                }
                if (entry.intersectionRatio >= visibleThreshold) {
                    hasOpened = true;
                } else if (hasOpened && dialog.open) {
                    hasOpened = false;
                    scroller.style.scrollSnapType = '';
                    dialog.close();
                    props.onOpenChange(false);
                }
            },
            { root: dialog, threshold: [visibleThreshold, 1] }
        );
        observer.observe(sheet);
        cleanups.push(() => {
            observer.disconnect();
            if (dialog.open) {
                dialog.close();
            }
        });

        return () => {
            for (const cleanup of cleanups) {
                cleanup();
            }
        };
    });

    createEffect(
        () => props.open,
        isOpen => {
            if (isOpen && !dialogRef?.open) {
                void openDrawer();
            } else if (!isOpen && dialogRef?.open) {
                closeDrawer();
            }
        }
    );

    return (
        <dialog
            ref={dialogRef}
            id="mobile-nav-drawer"
            class={styles.drawer}
            aria-label={strings().header.drawerLabel}
            onClick={event => {
                if (sheetRef && !sheetRef.contains(event.target as Node)) {
                    closeDrawer();
                }
            }}
            onCancel={event => {
                if (event.cancelable) {
                    event.preventDefault();
                    closeDrawer();
                } else {
                    props.onOpenChange(false);
                }
            }}
            onClose={() => {
                hasOpened = false;
                props.onOpenChange(false);
            }}
        >
            <div ref={scrollerRef} class={styles.scroller}>
                <nav ref={sheetRef} class={styles.sheet} aria-label={strings().header.drawerLabel}>
                    <div class={styles.sheetHeader}>
                        <a href={homeHref()} class={styles.brandLink} onClick={closeDrawer}>
                            <img src={yukariLogoUrl} alt="" class={styles.brandLogo} width={24} height={24} />
                            <span>{config().title}</span>
                        </a>
                        <button
                            type="button"
                            class={styles.closeButton}
                            aria-label={strings().header.closeMenuLabel}
                            autofocus
                            onClick={closeDrawer}
                        >
                            <Ripple />
                            <IconCloseLine aria-hidden="true" />
                        </button>
                    </div>

                    <div class={styles.nav}>
                        <ProjectSelector />
                        <ul>
                            <SidebarNavList
                                items={props.sidebar.items}
                                prefix={props.sidebar.prefix}
                                classes={{
                                    section: styles.section,
                                    sectionTrigger: styles.sectionTrigger,
                                    sectionContent: styles.sectionContent,
                                    link: styles.drawerLink,
                                    linkActive: styles.drawerLinkActive,
                                    linkText: styles.drawerLinkText
                                }}
                                ripple
                                onNavigate={closeDrawer}
                            />
                        </ul>
                    </div>
                </nav>
            </div>
        </dialog>
    );
}
