import { useLocale, type SidebarItem } from '@kobalte/solidbase/client';
import { type DefaultThemeSidebarItemOptions } from '@kobalte/solidbase/default-theme/sidebar.js';
import { useLinkState } from '@solidjs/router';
import { For, Match, Show, Switch } from 'solid-js';
import { Dynamic } from '@solidjs/web';
import IconArrowDownLine from '~icons/ri/arrow-down-s-line';
import Ripple from './Ripple';

export interface SidebarNavClasses {
    section?: string;
    sectionTrigger: string;
    sectionContent: string;
    link: string;
    linkActive: string;
    linkText?: string;
}

export function resolveAppHref(path: string): string {
    if (path.startsWith('http://') || path.startsWith('https://')) {
        return path;
    }
    const base = import.meta.env.BASE_URL.replace(/\/$/, '');
    return path.startsWith('/') ? `${base}${path}` : path;
}

export function SidebarNavList(props: {
    items: SidebarItem<DefaultThemeSidebarItemOptions>[];
    prefix: string;
    classes: SidebarNavClasses;
    ripple?: boolean;
    depth?: number;
    onNavigate?: () => void;
}) {
    const locale = useLocale();

    return (
        <For each={props.items}>
            {item => (
                <Switch>
                    <Match when={'link' in item && item}>
                        {linkItem => {
                            const href = () =>
                                locale.applyPathPrefix(
                                    `${props.prefix === '/' ? '' : props.prefix}${linkItem().link === '/' ? '' : linkItem().link}`
                                );
                            const linkState = useLinkState(href, { end: true });
                            const isActive = () => linkState.active();

                            return (
                                <li>
                                    <a
                                        href={resolveAppHref(href())}
                                        class={{
                                            [props.classes.link]: true,
                                            [props.classes.linkActive]: isActive()
                                        }}
                                        aria-current={isActive() ? 'page' : undefined}
                                        onClick={() => props.onNavigate?.()}
                                    >
                                        <Show when={props.ripple}>
                                            <Ripple />
                                        </Show>
                                        <span class={props.classes.linkText}>{linkItem().title}</span>
                                    </a>
                                </li>
                            );
                        }}
                    </Match>

                    <Match when={'items' in item && item}>
                        {section => (
                            <li>
                                <details class={props.classes.section} open={!section().collapsed}>
                                    <summary class={props.classes.sectionTrigger}>
                                        <Dynamic component={`h${(props.depth ?? 0) + 2}`}>{section().title}</Dynamic>
                                        <IconArrowDownLine aria-hidden="true" />
                                    </summary>

                                    <ul class={props.classes.sectionContent}>
                                        <SidebarNavList
                                            items={section().items}
                                            prefix={props.prefix + (section().base ?? '')}
                                            classes={props.classes}
                                            ripple={props.ripple}
                                            depth={(props.depth ?? 0) + 1}
                                            onNavigate={props.onNavigate}
                                        />
                                    </ul>
                                </details>
                            </li>
                        )}
                    </Match>
                </Switch>
            )}
        </For>
    );
}
