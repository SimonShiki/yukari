import { SidebarProvider, usePreferredLanguage, useSidebar, useThemeListener } from '@kobalte/solidbase/client';
import {
    DefaultThemeComponentsProvider,
    DefaultThemeStateProvider,
    useDefaultThemeComponents,
    useDefaultThemeState
} from '@kobalte/solidbase/default-theme/context.jsx';
import { defaultThemeComponents } from '@kobalte/solidbase/default-theme/default-components.js';
import { mobileLayout } from '@kobalte/solidbase/default-theme/globals.js';
import defaultLayoutStyles from '@kobalte/solidbase/default-theme/Layout.module.css';
import { usePace } from '@kobalte/solidbase/default-theme/pace.js';
import { type DefaultThemeSidebarItemOptions } from '@kobalte/solidbase/default-theme/sidebar.js';
import { useRouteConfig } from '@kobalte/solidbase/default-theme/utils.js';
import '@kobalte/solidbase/default-theme/index.css';
import 'virtual:solidbase/default-theme/fonts.css';
import { createEffect, onSettled, Show, type ParentProps } from 'solid-js';
import Article from './components/Article';
import Features from './components/Features';
import Footer from './components/Footer';
import Header from './components/Header';
import Hero from './components/Hero';
import LastUpdated from './components/LastUpdated';
import LocaleSelector from './components/LocaleSelector';
import MobileNavDrawer from './components/MobileNavDrawer';
import { SidebarNavList } from './components/SidebarNav';
import TableOfContents from './components/TableOfContents';
import ThemeSelector from './components/ThemeSelector';
import './styles/colors.css';
import './styles/tokens.css';
import './styles/theme.css';

function LayoutShell(props: ParentProps) {
    const { Header: ThemeHeader, Article: ThemeArticle, Link, ProjectSelector } = useDefaultThemeComponents();
    const { sidebarOpen, setSidebarOpen, frontmatter } = useDefaultThemeState();
    const sidebar = useSidebar<DefaultThemeSidebarItemOptions>();
    useThemeListener();
    usePace();
    const [preferredLanguage, setPreferredLanguage] = usePreferredLanguage();

    onSettled(() => {
        const toggles = document.querySelectorAll<HTMLInputElement>('input[type="checkbox"].sb-ts-js-toggle');
        const cleanups: (() => void)[] = [];
        for (const toggle of Array.from(toggles)) {
            toggle.checked = preferredLanguage() === 'ts';
            const handleToggle = () => setPreferredLanguage(toggle.checked ? 'ts' : 'js');
            toggle.addEventListener('click', handleToggle);
            cleanups.push(() => toggle.removeEventListener('click', handleToggle));
        }
        return () => {
            for (const cleanup of cleanups) {
                cleanup();
            }
        };
    });

    createEffect(
        () => preferredLanguage(),
        lang => {
            const toggles = document.querySelectorAll<HTMLInputElement>('input[type="checkbox"].sb-ts-js-toggle');
            for (const toggle of Array.from(toggles)) {
                toggle.checked = lang === 'ts';
            }
        }
    );

    createEffect(
        () => mobileLayout(),
        isMobile => {
            if (!isMobile) {
                setSidebarOpen(false);
            }
        }
    );

    const activeSidebar = () => {
        const s = sidebar();
        if (!s || s.items.length <= 0 || frontmatter()?.sidebar === false) {
            return undefined;
        }
        return s;
    };

    return (
        <>
            <div class={defaultLayoutStyles.skipnav}>
                <Link
                    href="#main-content"
                    onClick={() => {
                        document
                            .getElementById('main-content')
                            ?.querySelector<HTMLElement>(
                                "button, [href], input, select, textarea, [tabindex]:not([tabindex='-1'])"
                            )
                            ?.focus();
                    }}
                >
                    Skip to main content
                </Link>
            </div>

            <div class={defaultLayoutStyles.layout}>
                <ThemeHeader />

                <Show when={activeSidebar()} fallback={<div class="_e" />}>
                    {active => (
                        <Show
                            when={mobileLayout()}
                            fallback={
                                <aside class={defaultLayoutStyles.sidenav} data-desktop-sidenav="">
                                    <div class={defaultLayoutStyles['sidenav-content']}>
                                        <ProjectSelector />
                                        <nav class={defaultLayoutStyles['sidenav-links']}>
                                            <ul>
                                                <SidebarNavList
                                                    items={active().items}
                                                    prefix={active().prefix}
                                                    classes={{
                                                        sectionTrigger: defaultLayoutStyles['section-trigger'],
                                                        sectionContent: defaultLayoutStyles['section-content'],
                                                        link: defaultLayoutStyles['sidenav-link'],
                                                        linkActive: defaultLayoutStyles.active
                                                    }}
                                                />
                                            </ul>
                                        </nav>
                                    </div>
                                </aside>
                            }
                        >
                            <MobileNavDrawer open={sidebarOpen()} onOpenChange={setSidebarOpen} sidebar={active()} />
                        </Show>
                    )}
                </Show>

                <main id="main-content">
                    <ThemeArticle>{props.children}</ThemeArticle>
                </main>
            </div>
        </>
    );
}

export default function Layout(props: ParentProps) {
    const config = useRouteConfig();

    return (
        <DefaultThemeStateProvider>
            <DefaultThemeComponentsProvider
                components={{
                    ...defaultThemeComponents,
                    Article,
                    Header,
                    Hero,
                    Features,
                    Footer,
                    LastUpdated,
                    LocaleSelector,
                    TableOfContents,
                    ThemeSelector
                }}
                force
            >
                <SidebarProvider config={config().themeConfig?.sidebar}>
                    <LayoutShell>{props.children}</LayoutShell>
                </SidebarProvider>
            </DefaultThemeComponentsProvider>
        </DefaultThemeStateProvider>
    );
}
