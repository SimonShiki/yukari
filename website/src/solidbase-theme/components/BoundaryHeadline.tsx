import { createSignal, For, Show } from 'solid-js';
import Sukima from './Sukima';
import styles from './BoundaryHeadline.module.css';

interface HeadlineSegment {
    text: string;
    isBoundary: boolean;
}

const BOUNDARY_SEGMENT_REGEX = /(\bboundaries\b|境界)/i;
const BOUNDARY_EXACT_REGEX = /^(\bboundaries\b|境界)$/i;

function splitBoundarySegments(text: string): HeadlineSegment[] {
    const parts = text.split(BOUNDARY_SEGMENT_REGEX);
    return parts
        .filter(part => part.length > 0)
        .map(part => ({
            text: part,
            isBoundary: BOUNDARY_EXACT_REGEX.test(part)
        }));
}

interface BoundaryHeadlineProps {
    text: string;
}

export default function BoundaryHeadline(props: BoundaryHeadlineProps) {
    const segments = () => splitBoundarySegments(props.text);
    const [showEyes, setShowEyes] = createSignal(false);
    const [hasInteracted, setHasInteracted] = createSignal(false);

    const markInteracted = () => setHasInteracted(true);

    return (
        <p class={styles.headline}>
            <For each={segments()}>
                {segment => (
                    <Show when={segment.isBoundary} fallback={<span>{segment.text}</span>}>
                        <button
                            type="button"
                            class={`${styles.boundaryWord} boundary-word`}
                            aria-pressed={showEyes() ? 'true' : 'false'}
                            onPointerEnter={markInteracted}
                            onFocus={markInteracted}
                            onClick={() => {
                                setHasInteracted(true);
                                setShowEyes(prev => !prev);
                            }}
                        >
                            <span class={styles.base}>{segment.text}</span>
                            <span class={styles.halfTop} aria-hidden="true">
                                {segment.text}
                            </span>
                            <span class={styles.halfBottom} aria-hidden="true">
                                {segment.text}
                            </span>
                            <Show when={hasInteracted()}>
                                <Sukima showEyes={showEyes()} />
                            </Show>
                        </button>
                    </Show>
                )}
            </For>
        </p>
    );
}
