import { createUniqueId, Show } from 'solid-js';
import styles from './Sukima.module.css';

interface SukimaProps {
    showEyes?: boolean;
}

export default function Sukima(props: SukimaProps) {
    const gradientId = createUniqueId();

    return (
        <svg
            class={styles.sukima}
            viewBox="-14 -8 228 56"
            preserveAspectRatio="none"
            aria-hidden="true"
            overflow="visible"
        >
            <defs>
                <radialGradient id={gradientId} cx="50%" cy="50%" r="55%">
                    <stop offset="0%" stop-color="#0b0316" />
                    <stop offset="68%" stop-color="#230b42" />
                    <stop offset="100%" stop-color="#451b75" />
                </radialGradient>
            </defs>

            <path
                class={styles.gap}
                d="M 6 20 C 62 1, 138 1, 194 20 C 138 39, 62 39, 6 20 Z"
                fill={`url(#${gradientId})`}
                stroke="#f8aecb"
                stroke-width="1.35"
            />

            <Show when={props.showEyes}>
                <g transform="translate(60 20)">
                    <g class={styles.eye}>
                        <path d="M-8 0 Q0 -5 8 0 Q0 5 -8 0 Z" fill="#f1e8fd" fill-opacity="0.92" />
                        <circle cx="0" cy="0" r="2.6" fill="#d81b4a" />
                    </g>
                </g>

                <g transform="translate(100 19)">
                    <g class={`${styles.eye} ${styles.eyeMid}`}>
                        <path d="M-8 0 Q0 -5 8 0 Q0 5 -8 0 Z" fill="#f1e8fd" fill-opacity="0.92" />
                        <circle cx="0" cy="0" r="2.6" fill="#d81b4a" />
                    </g>
                </g>

                <g transform="translate(140 21)">
                    <g class={`${styles.eye} ${styles.eyeLate}`}>
                        <path d="M-8 0 Q0 -5 8 0 Q0 5 -8 0 Z" fill="#f1e8fd" fill-opacity="0.92" />
                        <circle cx="0" cy="0" r="2.6" fill="#d81b4a" />
                    </g>
                </g>
            </Show>

            <g class={styles.bowLeft}>
                <path d="M6 20 l-9 -7 v14 Z" fill="#e0245e" />
                <path d="M6 20 l5 -9 v18 Z" fill="#e0245e" />
                <circle cx="6" cy="20" r="2.6" fill="#e0245e" />
            </g>

            <g class={styles.bowRight}>
                <path d="M194 20 l9 -7 v14 Z" fill="#e0245e" />
                <path d="M194 20 l-5 -9 v18 Z" fill="#e0245e" />
                <circle cx="194" cy="20" r="2.6" fill="#e0245e" />
            </g>
        </svg>
    );
}
