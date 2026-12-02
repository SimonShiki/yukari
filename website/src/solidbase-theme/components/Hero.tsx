import { useLocale } from '@kobalte/solidbase/client';
import { useDefaultThemeFrontmatter } from '@kobalte/solidbase/default-theme/frontmatter.js';
import { For, Show } from 'solid-js';
import AppShowcase from './AppShowcase';
import BoundaryHeadline from './BoundaryHeadline';
import Ripple from './Ripple';
import YukariLogoAnimated from './YukariLogoAnimated';
import styles from './Hero.module.css';

interface HeroAction {
    theme?: string;
    text?: string;
    link?: string;
}

interface HeroData {
    name?: string;
    text?: string;
    tagline?: string;
    actions?: HeroAction[];
}

interface HeroProps {
    data: HeroData;
}

function resolveHeroHref(link: string, applyPathPrefix: (path: string) => string): string {
    if (link === '#' || link.startsWith('http://') || link.startsWith('https://')) {
        return link;
    }
    const prefixed = applyPathPrefix(link);
    const base = import.meta.env.BASE_URL.replace(/\/$/, '');
    return prefixed.startsWith('/') ? `${base}${prefixed}` : prefixed;
}

export default function Hero(props: HeroProps) {
    const frontmatter = useDefaultThemeFrontmatter();
    const locale = useLocale();

    return (
        <section class={styles.hero}>
            <YukariLogoAnimated />

            <h1 class={styles.title}>{props.data.name ?? frontmatter()?.title}</h1>

            <Show when={props.data.text}>{text => <BoundaryHeadline text={text()} />}</Show>

            <Show when={props.data.tagline}>{tagline => <p class={styles.tagline}>{tagline()}</p>}</Show>

            <Show when={props.data.actions}>
                {actions => (
                    <div class={styles.actions}>
                        <For each={actions()}>
                            {action => {
                                const href = () => resolveHeroHref(action.link ?? '#', locale.applyPathPrefix);
                                const isExternal = () => Boolean(action.link?.startsWith('http'));
                                const isOutlined = () => action.theme === 'alt';

                                return (
                                    <a
                                        href={href()}
                                        target={isExternal() ? '_blank' : undefined}
                                        rel={isExternal() ? 'noopener noreferrer' : undefined}
                                        class={{
                                            [styles.action]: true,
                                            [styles.actionFilled]: !isOutlined(),
                                            [styles.actionOutlined]: isOutlined()
                                        }}
                                    >
                                        <Ripple />
                                        <span class={styles.actionLabel}>{action.text}</span>
                                    </a>
                                );
                            }}
                        </For>
                    </div>
                )}
            </Show>

            <AppShowcase />
        </section>
    );
}
