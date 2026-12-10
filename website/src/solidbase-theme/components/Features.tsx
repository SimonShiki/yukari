import { createSignal, For, Show } from 'solid-js';
import { useThemeStrings } from '../utils/i18n';
import FeatureVisual, { type FeatureKind } from './FeatureVisual';
import styles from './Features.module.css';

interface FeatureItem {
    kind?: FeatureKind;
    eyebrow?: string;
    title?: string;
    details?: string;
    highlights?: string[];
}

interface FeaturesProps {
    features: FeatureItem[];
}

const FALLBACK_KINDS: FeatureKind[] = ['cross-platform', 'nat-traversal', 'features', 'qr-share', 'ai-assistant'];

export default function Features(props: FeaturesProps) {
    const [paused, setPaused] = createSignal(false);
    const strings = useThemeStrings();

    return (
        <section
            class={styles.features}
            aria-label={strings().features.sectionLabel}
            data-paused={paused() ? 'true' : 'false'}
        >
            <div class={styles.controls}>
                <button type="button" class={styles.pauseButton} onClick={() => setPaused(prev => !prev)}>
                    {paused() ? strings().features.playAnimations : strings().features.pauseAnimations}
                </button>
            </div>

            <div class={styles.rows}>
                <For each={props.features}>
                    {(feature, index) => {
                        const kind = () => feature.kind ?? FALLBACK_KINDS[index() % FALLBACK_KINDS.length];
                        const isReversed = () => index() % 2 === 1;

                        return (
                            <article
                                class={{
                                    [styles.row]: true,
                                    [styles.rowReversed]: isReversed()
                                }}
                            >
                                <div class={styles.visualCol}>
                                    <FeatureVisual kind={kind()} />
                                </div>

                                <div class={styles.copyCol}>
                                    <Show when={feature.eyebrow}>
                                        {eyebrow => <p class={styles.eyebrow}>{eyebrow()}</p>}
                                    </Show>
                                    <h2 class={styles.title}>{feature.title}</h2>
                                    <p class={styles.details}>{feature.details}</p>

                                    <Show when={feature.highlights && feature.highlights.length > 0}>
                                        <ul class={styles.highlights}>
                                            <For each={feature.highlights}>
                                                {item => <li class={styles.highlightItem}>{item}</li>}
                                            </For>
                                        </ul>
                                    </Show>
                                </div>
                            </article>
                        );
                    }}
                </For>
            </div>
        </section>
    );
}
