import { getLocaleLink, useLocale, type SidebarItem } from '@kobalte/solidbase/client';
import { useDefaultThemeComponents } from '@kobalte/solidbase/default-theme/context.jsx';
import { type DefaultThemeSidebarItemOptions } from '@kobalte/solidbase/default-theme/sidebar.js';
import { useRouteConfig } from '@kobalte/solidbase/default-theme/utils.js';
import { createEffect, onSettled } from 'solid-js';
import IconCloseLine from '~icons/ri/close-line';
import yukariLogoUrl from '../../assets/yukari-logo.svg';
import { resolveAppHref } from '../utils/href';
import { useThemeStrings } from '../utils/i18n';
import Ripple from './Ripple';
import { SidebarNavList } from './SidebarNav';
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
    let sheetRef: HTMLElement | undefined;

    const openDrawer = () => {
        const dialog = dialogRef;
        if (!dialog) {
            return;
        }
        dialog.removeAttribute('data-closing');
        if (!dialog.open) {
            dialog.showModal();
        }
    };

    const closeDrawer = () => {
        const dialog = dialogRef;
        if (!dialog?.open) {
            props.onOpenChange(false);
            return;
        }
        if (dialog.hasAttribute('data-closing')) {
            return;
        }
        dialog.setAttribute('data-closing', '');
        const animations = dialog.getAnimations({ subtree: true });
        const finishClose = () => {
            if (!dialog.hasAttribute('data-closing')) {
                return;
            }
            dialog.removeAttribute('data-closing');
            if (dialog.open) {
                dialog.close();
            }
        };
        if (animations.length === 0) {
            finishClose();
            return;
        }
        void Promise.race([
            Promise.allSettled(animations.map(a => a.finished)),
            new Promise<void>(resolve => setTimeout(resolve, 300))
        ]).then(finishClose);
    };

    onSettled(() => () => {
        if (dialogRef?.open) {
            dialogRef.close();
        }
    });

    createEffect(
        () => props.open,
        isOpen => {
            if (isOpen) {
                openDrawer();
            } else if (dialogRef?.open) {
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
                dialogRef?.removeAttribute('data-closing');
                props.onOpenChange(false);
            }}
        >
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
                                linkActive: styles.drawerLinkActive
                            }}
                            onNavigate={closeDrawer}
                        />
                    </ul>
                </div>
            </nav>
        </dialog>
    );
}
