import shared from '../FeatureVisual.module.css';
import styles from './EasyTierMeshVisual.module.css';

export default function EasyTierMeshVisual() {
    return (
        <svg class={shared.svg} viewBox="0 0 420 280" fill="none">
            <circle cx="210" cy="140" r="96" class={shared.softAura} />

            {/* Mesh Edges */}
            <path d="M108 82 L308 74 L334 192 L126 206 Z" class={styles.meshEdge} />
            <path d="M108 82 L334 192" class={`${shared.linkLine} ${styles.dashFlow}`} />
            <path d="M308 74 L126 206" class={`${shared.linkLine} ${styles.dashFlow}`} />
            <path d="M210 140 L108 82 M210 140 L308 74 M210 140 L334 192 M210 140 L126 206" class={styles.meshEdge} />

            {/* Moving Peer Packets */}
            <circle cx="159" cy="111" r="4.5" class={styles.packetA} />
            <circle cx="268" cy="166" r="4.5" class={styles.packetB} />
            <circle cx="259" cy="107" r="4.5" class={styles.packetC} />

            {/* Top-left Peer: App Window Glyph */}
            <g transform="translate(108 82)">
                <circle r="18" class={shared.nodeBox} />
                <rect x="-8" y="-6" width="16" height="12" rx="2.5" class={styles.nodeGlyphStroke} />
                <path d="M-8 -2 H8" class={styles.nodeGlyphStroke} />
            </g>

            {/* Top-right Peer: Terminal >_ Glyph */}
            <g transform="translate(308 74)">
                <circle r="18" class={shared.nodeBox} />
                <path d="M-7 -4 L-2 0 L-7 4 M1 4 H7" class={styles.nodeGlyphStroke} />
            </g>

            {/* Bottom-right Peer: Server Stack Glyph */}
            <g transform="translate(334 192)">
                <circle r="18" class={shared.nodeBox} />
                <rect x="-8" y="-6" width="16" height="5" rx="1.5" class={styles.nodeGlyphStroke} />
                <rect x="-8" y="1" width="16" height="5" rx="1.5" class={styles.nodeGlyphStroke} />
            </g>

            {/* Bottom-left Peer: Phone Glyph */}
            <g transform="translate(126 206)">
                <circle r="18" class={shared.nodeBox} />
                <rect x="-5.5" y="-8.5" width="11" height="17" rx="2.5" class={styles.nodeGlyphStroke} />
                <circle cx="0" cy="5.5" r="1" class={styles.nodeGlyphFill} />
            </g>

            {/* Center Core Node: 4-point Hub Star */}
            <circle cx="210" cy="140" r="28" class={`${shared.pulseRing} ${styles.ringBeat}`} />
            <circle cx="210" cy="140" r="20" class={shared.coreNode} />
            <path
                d="M210 129 L213 137 L221 140 L213 143 L210 151 L207 143 L199 140 L207 137 Z"
                class={styles.coreStar}
            />
        </svg>
    );
}
