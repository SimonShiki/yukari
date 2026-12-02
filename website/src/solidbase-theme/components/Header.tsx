import { getLocaleLink, useLocale, useSidebar } from '@kobalte/solidbase/client';
import { useDefaultThemeComponents, useDefaultThemeState } from '@kobalte/solidbase/default-theme/context.jsx';
import { useRouteConfig } from '@kobalte/solidbase/default-theme/utils.js';
import { useMatch, useResolvedPath } from '@solidjs/router';
import { createSignal, For, onSettled, Show } from 'solid-js';
import IconCloseFill from '~icons/ri/close-large-fill';
import IconGithubFill from '~icons/ri/github-fill';
import IconMenuLeftLine from '~icons/ri/menu-2-line';
import IconMenuFill from '~icons/ri/menu-fill';
import yukariLogoUrl from '../../assets/yukari-logo.svg';
import { useThemeStrings } from '../utils/i18n';
import Ripple from './Ripple';
import styles from './Header.module.css';

function resolveAppHref(path: string): string {
    if (path.startsWith('http://') || path.startsWith('https://')) {
        return path;
    }
    const base = import.meta.env.BASE_URL.replace(/\/$/, '');
    return path.startsWith('/') ? `${base}${path}` : path;
}

export default function Header() {
    const { ThemeSelector, LocaleSelector } = useDefaultThemeComponents();
    const { frontmatter, setSidebarOpen, navOpen, setNavOpen } = useDefaultThemeState();
    const config = useRouteConfig();
    const locale = useLocale();
    const strings = useThemeStrings();
    const sidebar = useSidebar();
    const logoHref = () => resolveAppHref(getLocaleLink(locale.currentLocale()));
    const [scrolled, setScrolled] = createSignal(false);

    onSettled(() => {
        const updateScrolled = () => {
            setScrolled(window.scrollY > 8);
        };
        updateScrolled();
        window.addEventListener('scroll', updateScrolled, { passive: true });
        return () => {
            window.removeEventListener('scroll', updateScrolled);
        };
    });

    const hasSidebar = () => {
        const s = sidebar();
        return frontmatter()?.sidebar !== false && Boolean(s && s.items.length > 0);
    };

    const githubLink = () => {
        const links = config().themeConfig?.socialLinks;
        if (!links || !('github' in links)) {
            return undefined;
        }
        return typeof links.github === 'string' ? links.github : undefined;
    };

    return (
        <header
            class={{
                [styles.header]: true,
                [styles.headerScrolled]: scrolled(),
                'header-has-docs-bar': hasSidebar()
            }}
        >
            <div class={styles.bar}>
                <a href={logoHref()} class={styles.brand}>
                    <Ripple />
                    <img src={yukariLogoUrl} alt="" class={styles.brandLogo} width={28} height={28} />
                    <span class={styles.brandTitle}>{config().title}</span>
                </a>

                <div class={styles.actions}>
                    <nav class={styles.navList} aria-label={strings().header.mainNavLabel}>
                        <Show when={config().themeConfig?.nav}>
                            {nav => (
                                <For each={nav()}>
                                    {item => {
                                        const pattern = useResolvedPath(() =>
                                            locale.applyPathPrefix(`${item.activeMatch ?? item.link}/*rest`)
                                        );
                                        const match = useMatch(() => pattern() ?? '');
                                        const href = () => resolveAppHref(locale.applyPathPrefix(item.link));

                                        return (
                                            <a
                                                href={href()}
                                                class={{
                                                    [styles.navLink]: true,
                                                    [styles.navLinkActive]: match() !== undefined
                                                }}
                                                aria-current={match() ? 'page' : undefined}
                                            >
                                                <Ripple />
                                                <span class={styles.navLinkText}>{item.text}</span>
                                            </a>
                                        );
                                    }}
                                </For>
                            )}
                        </Show>
                    </nav>

                    <Show when={githubLink()}>
                        {url => (
                            <a
                                href={url()}
                                target="_blank"
                                rel="noopener noreferrer"
                                class={styles.iconLink}
                                aria-label={strings().header.githubLabel}
                            >
                                <Ripple />
                                <IconGithubFill aria-hidden="true" />
                            </a>
                        )}
                    </Show>

                    <LocaleSelector />

                    <ThemeSelector />

                    <button
                        type="button"
                        class={styles.mobileMenuButton}
                        aria-label={navOpen() ? strings().header.closeNavLabel : strings().header.openNavLabel}
                        aria-expanded={navOpen() ? 'true' : 'false'}
                        onClick={() => setNavOpen(prev => !prev)}
                    >
                        <Ripple />
                        <Show when={navOpen()} fallback={<IconMenuFill aria-hidden="true" />}>
                            <IconCloseFill aria-hidden="true" />
                        </Show>
                    </button>
                </div>
            </div>

            <Show when={navOpen()}>
                <nav class={styles.mobileNavPanel} aria-label={strings().header.mobileNavLabel}>
                    <Show when={config().themeConfig?.nav}>
                        {nav => (
                            <For each={nav()}>
                                {item => {
                                    const pattern = useResolvedPath(() =>
                                        locale.applyPathPrefix(`${item.activeMatch ?? item.link}/*rest`)
                                    );
                                    const match = useMatch(() => pattern() ?? '');
                                    const href = () => resolveAppHref(locale.applyPathPrefix(item.link));

                                    return (
                                        <a
                                            href={href()}
                                            class={{
                                                [styles.navLink]: true,
                                                [styles.navLinkActive]: match() !== undefined
                                            }}
                                            onClick={() => setNavOpen(false)}
                                        >
                                            <Ripple />
                                            <span class={styles.navLinkText}>{item.text}</span>
                                        </a>
                                    );
                                }}
                            </For>
                        )}
                    </Show>
                </nav>
            </Show>

            <Show when={hasSidebar()}>
                <div class={styles.mobileBar}>
                    <button
                        type="button"
                        class={styles.mobileBarButton}
                        aria-label={strings().header.openMenuLabel}
                        onClick={() => setSidebarOpen(prev => !prev)}
                    >
                        <Ripple />
                        <IconMenuLeftLine aria-hidden="true" />
                        <span class={styles.mobileBarText}>{strings().header.menu}</span>
                    </button>
                </div>
            </Show>
        </header>
    );
}
