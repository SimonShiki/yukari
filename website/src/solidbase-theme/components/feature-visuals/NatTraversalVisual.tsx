import { createUniqueId } from 'solid-js';
import shared from '../FeatureVisual.module.css';
import styles from './NatTraversalVisual.module.css';

const RELAY_ARC = 'M 62 172 C 62 64 110 46 210 46 C 310 46 352 64 352 164';

export default function NatTraversalVisual() {
    const voidId = createUniqueId();

    return (
        <svg class={shared.svg} viewBox="0 0 420 280" fill="none">
            <defs>
                <radialGradient id={voidId} cx="50%" cy="50%" r="55%">
                    <stop offset="0%" stop-color="#0d0418" />
                    <stop offset="100%" stop-color="#3b1766" />
                </radialGradient>
            </defs>

            {/* Non-overlapping overhead relay path */}
            <path d={RELAY_ARC} class={styles.relayPath} />
            <circle r="4.5" class={styles.relayPacket} />

            {/* Top-center Relay Server Node */}
            <g>
                <circle cx="210" cy="46" r="21" class={shared.nodeBox} />
                <rect x="199" y="37" width="22" height="7" rx="2" class={styles.serverBar} />
                <circle cx="203" cy="40.5" r="1.3" class={styles.serverLed} />
                <rect x="199" y="47" width="22" height="7" rx="2" class={styles.serverBar} />
                <circle cx="203" cy="50.5" r="1.3" class={styles.serverLed} />
            </g>

            {/* Left Firewall (flush halves -> single unbroken wall until split) */}
            <path d="M 131 116 A 4 4 0 0 1 139 116 V 195.5 H 131 Z" class={`${styles.wallHalf} ${styles.wallTop}`} />
            <path d="M 131 194.5 H 139 V 244 A 4 4 0 0 1 131 244 Z" class={`${styles.wallHalf} ${styles.wallBottom}`} />

            {/* Right Firewall (flush halves -> single unbroken wall until split) */}
            <path d="M 281 116 A 4 4 0 0 1 289 116 V 195.5 H 281 Z" class={`${styles.wallHalf} ${styles.wallTop}`} />
            <path d="M 281 194.5 H 289 V 244 A 4 4 0 0 1 281 244 Z" class={`${styles.wallHalf} ${styles.wallBottom}`} />

            {/* Probe Pulses */}
            <path d="M 102 195 L 123 195" class={styles.probeLeft} />
            <path d="M 318 195 L 297 195" class={styles.probeRight} />

            {/* Direct P2P Beam */}
            <path d="M 96 195 L 326 195" class={styles.directPath} />

            {/* Sukima Gaps in both firewalls */}
            <g transform="translate(135 195)">
                <g class={styles.sukimaPortal}>
                    <path
                        d="M 0 -17 C 10 -6 10 6 0 17 C -10 6 -10 -6 0 -17 Z"
                        fill={`url(#${voidId})`}
                        stroke="#f8aecb"
                        stroke-width="1.25"
                    />
                    <path d="M -4 0 Q 0 -2.6 4 0 Q 0 2.6 -4 0 Z" fill="#f1e8fd" fill-opacity="0.9" />
                    <circle cx="0" cy="0" r="1.4" fill="#d81b4a" />
                </g>
            </g>

            <g transform="translate(285 195)">
                <g class={styles.sukimaPortal}>
                    <path
                        d="M 0 -17 C 10 -6 10 6 0 17 C -10 6 -10 -6 0 -17 Z"
                        fill={`url(#${voidId})`}
                        stroke="#f8aecb"
                        stroke-width="1.25"
                    />
                    <path d="M -4 0 Q 0 -2.6 4 0 Q 0 2.6 -4 0 Z" fill="#f1e8fd" fill-opacity="0.9" />
                    <circle cx="0" cy="0" r="1.4" fill="#d81b4a" />
                </g>
            </g>

            {/* Direct P2P Packets */}
            <circle r="4.5" class={styles.directPacket} />
            <circle r="4.5" class={`${styles.directPacket} ${styles.directPacketLate}`} />

            {/* Left Laptop */}
            <g>
                <rect x="28" y="172" width="68" height="48" rx="8" class={shared.surfaceBox} />
                <rect x="34" y="178" width="56" height="34" rx="4" class={shared.innerScreen} />
                <path d="M 20 224 L 104 224" class={shared.strokeMuted} />
            </g>

            {/* Right Phone */}
            <g>
                <rect x="326" y="164" width="52" height="70" rx="11" class={shared.surfaceBox} />
                <rect x="332" y="172" width="40" height="52" rx="6" class={shared.innerScreen} />
            </g>
        </svg>
    );
}
