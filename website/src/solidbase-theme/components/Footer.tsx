import { useRouteConfig } from '@kobalte/solidbase/default-theme/utils.js';
import type { ParentProps } from 'solid-js';
import { Show } from 'solid-js';
import IconGithubFill from '~icons/ri/github-fill';
import yukariLogoUrl from '../../assets/yukari-logo.svg';
import { useThemeStrings } from '../utils/i18n';
import Ripple from './Ripple';
import styles from './Footer.module.css';

export default function Footer(props: ParentProps) {
    const config = useRouteConfig();
    const strings = useThemeStrings();

    const githubLink = () => {
        const links = config().themeConfig?.socialLinks;
        if (!links || !('github' in links)) {
            return undefined;
        }
        return typeof links.github === 'string' ? links.github : undefined;
    };

    return (
        <footer class={styles.footer}>
            <div class={styles.info}>
                <div class={styles.brand}>
                    <img src={yukariLogoUrl} alt="" class={styles.logo} width={20} height={20} />
                    <span>{config().title}</span>
                </div>
                <Show when={config().description}>
                    {description => <p class={styles.description}>{description()}</p>}
                </Show>
            </div>

            <div class={styles.socials}>
                <Show when={githubLink()}>
                    {url => (
                        <a
                            href={url()}
                            target="_blank"
                            rel="noopener noreferrer"
                            class={styles.socialButton}
                            aria-label={strings().footer.githubLabel}
                        >
                            <Ripple />
                            <IconGithubFill aria-hidden="true" />
                        </a>
                    )}
                </Show>
            </div>

            {props.children}
        </footer>
    );
}
