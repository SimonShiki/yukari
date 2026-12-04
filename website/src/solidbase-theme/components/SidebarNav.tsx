import { useLocale, type SidebarItem } from '@kobalte/solidbase/client';
import { type DefaultThemeSidebarItemOptions } from '@kobalte/solidbase/default-theme/sidebar.js';
import { useLinkState } from '@solidjs/router';
import { For, Match, Switch } from 'solid-js';
import { dynamic } from '@solidjs/web';
import IconArrowDownLine from '~icons/ri/arrow-down-s-line';
import { resolveAppHref } from '../utils/href';
import Ripple from './Ripple';

export interface SidebarNavClasses {
    section?: string;
    sectionTrigger: string;
    sectionContent?: string;
    link: string;
    linkActive: string;
}

export function SidebarNavList(props: {
    items: SidebarItem<DefaultThemeSidebarItemOptions>[];
    prefix: string;
    classes: SidebarNavClasses;
    depth?: number;
    onNavigate?: () => void;
}) {
    const locale = useLocale();
    const Heading = dynamic(() => `h${(props.depth ?? 0) + 2}`);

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
                                        <Ripple />
                                        <span>{linkItem().title}</span>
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
                                        <Heading>{section().title}</Heading>
                                        <IconArrowDownLine aria-hidden="true" />
                                    </summary>

                                    <ul class={props.classes.sectionContent}>
                                        <SidebarNavList
                                            items={section().items}
                                            prefix={props.prefix + (section().base ?? '')}
                                            classes={props.classes}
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
