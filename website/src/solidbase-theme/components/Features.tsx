import { For, Show } from 'solid-js';
import styles from './Features.module.css';

interface FeatureItem {
    title?: string;
    details?: string;
    icon?: string;
}

export default function Features(props: { features: FeatureItem[] }) {
    return (
        <section class={styles.features} aria-label="Features">
            <For each={props.features}>
                {feature => (
                    <article class={styles.card}>
                        <Show when={feature.icon}>
                            {icon => (
                                <div class={styles.icon} role="presentation">
                                    {icon()}
                                </div>
                            )}
                        </Show>
                        <h2 class={styles.title}>{feature.title}</h2>
                        <p class={styles.details}>{feature.details}</p>
                    </article>
                )}
            </For>
        </section>
    );
}
