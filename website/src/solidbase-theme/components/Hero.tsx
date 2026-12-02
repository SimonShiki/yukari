import { useDefaultThemeFrontmatter } from '@kobalte/solidbase/default-theme/frontmatter.js';
import { For, Show } from 'solid-js';
import yukariLogoUrl from '../../assets/yukari-logo.svg';
import Ripple from './Ripple';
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

function resolveHeroHref(link: string): string {
    if (link.startsWith('http://') || link.startsWith('https://')) {
        return link;
    }
    const base = import.meta.env.BASE_URL.replace(/\/$/, '');
    return link.startsWith('/') ? `${base}${link}` : link;
}

export default function Hero(props: { data: HeroData }) {
    const frontmatter = useDefaultThemeFrontmatter();

    return (
        <section class={styles.hero}>
            <div class={styles.emblem}>
                <img src={yukariLogoUrl} alt="" width={72} height={72} />
            </div>

            <h1 class={styles.title}>{props.data.name ?? frontmatter()?.title}</h1>

            <Show when={props.data.text}>{text => <p class={styles.headline}>{text()}</p>}</Show>

            <Show when={props.data.tagline}>{tagline => <p class={styles.tagline}>{tagline()}</p>}</Show>

            <Show when={props.data.actions}>
                {actions => (
                    <div class={styles.actions}>
                        <For each={actions()}>
                            {action => {
                                const href = () => resolveHeroHref(action.link ?? '#');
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
        </section>
    );
}
