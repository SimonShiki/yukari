import { createUniqueId } from 'solid-js';
import shared from '../FeatureVisual.module.css';
import styles from './AiAssistantVisual.module.css';

export default function AiAssistantVisual() {
    const voidId = createUniqueId();

    return (
        <svg class={shared.svg} viewBox="0 0 420 280" fill="none">
            <defs>
                <radialGradient id={voidId} cx="50%" cy="50%" r="55%">
                    <stop offset="0%" stop-color="#0d0418" />
                    <stop offset="100%" stop-color="#3b1766" />
                </radialGradient>
            </defs>

            <circle cx="332" cy="140" r="70" class={shared.softAura} />

            {/* Conduit between CLI and Mesh */}
            <path d="M 150 140 H 276" class={styles.conduit} />

            {/* Mesh Edges */}
            <path d="M 276 140 L 368 84" class={styles.meshHealthy} />
            <path d="M 276 140 L 368 196" class={styles.meshHealthy} />

            {/* Broken Edge (Act 1-2) */}
            <g class={styles.brokenEdgeGroup}>
                <path d="M 368 96 V 121" class={styles.brokenStub} />
                <path d="M 368 159 V 184" class={styles.brokenStub} />
                <circle cx="368" cy="140" r="11" class={styles.alertBadge} />
                <path d="M 368 135 V 141" class={styles.alertMark} />
                <circle cx="368" cy="144.8" r="1.15" class={styles.alertDot} />
            </g>

            {/* Repaired Edge (Act 3-4) */}
            <path d="M 368 84 V 196" class={styles.repairedEdge} />

            {/* Steady Mesh Traffic after Repair */}
            <circle r="4" class={styles.meshPacket} />

            {/* Mesh Nodes */}
            <g>
                <circle cx="276" cy="140" r="15" class={shared.nodeBox} />
                <rect x="269" y="135" width="14" height="10" rx="2.5" class={styles.nodeGlyph} />
                <path d="M 269 138.5 H 283" class={styles.nodeGlyph} />
            </g>

            <g>
                <circle cx="368" cy="84" r="15" class={shared.nodeBox} />
                <rect x="361" y="78.5" width="14" height="4.5" rx="1.5" class={styles.nodeGlyph} />
                <rect x="361" y="85" width="14" height="4.5" rx="1.5" class={styles.nodeGlyph} />
            </g>

            <g>
                <circle cx="368" cy="196" r="15" class={shared.nodeBox} />
                <rect x="363" y="188.5" width="10" height="15" rx="2.5" class={styles.nodeGlyph} />
                <circle cx="368" cy="200.5" r="1" class={styles.nodeDot} />
            </g>

            {/* Healthy Confirmation Ring & Check */}
            <g class={styles.healthyBadge}>
                <circle cx="332" cy="140" r="14" class={`${shared.pulseRing} ${styles.healthyPulse}`} />
                <circle cx="332" cy="140" r="10.5" class={shared.coreNode} />
                <path d="M 328 140 L 330.8 142.8 L 336.5 137" class={styles.checkStroke} />
            </g>

            {/* Traveling MCP Packets through the Sukima Gap */}
            <circle r="4.5" class={styles.inspectPacket} />
            <g class={styles.redactPacket}>
                <rect x="-11" y="-6.5" width="22" height="13" rx="6.5" class={styles.redactPill} />
                <circle cx="-5" cy="0" r="1.4" class={styles.redactDot} />
                <circle cx="0" cy="0" r="1.4" class={styles.redactDot} />
                <circle cx="5" cy="0" r="1.4" class={styles.redactDot} />
            </g>
            <circle r="4.5" class={styles.patchPacket} />

            {/* Center Sukima Gap (Optional MCP Boundary) */}
            <g transform="translate(206 140)">
                <g class={styles.sukimaGap}>
                    <path
                        d="M 0 -30 C 14 -12 14 12 0 30 C -14 12 -14 -12 0 -30 Z"
                        fill={`url(#${voidId})`}
                        stroke="#f8aecb"
                        stroke-width="1.5"
                    />
                    <path d="M -6.5 0 Q 0 -4.2 6.5 0 Q 0 4.2 -6.5 0 Z" fill="#f1e8fd" fill-opacity="0.92" />
                    <circle cx="0" cy="0" r="2.2" fill="#d81b4a" />
                </g>
            </g>

            {/* Left: Optional CLI Terminal */}
            <g>
                <rect x="24" y="88" width="126" height="104" rx="14" class={shared.surfaceBox} />
                <circle cx="39" cy="99" r="2.4" class={shared.dotMuted} />
                <circle cx="48" cy="99" r="2.4" class={shared.dotMuted} />
                <circle cx="57" cy="99" r="2.4" class={shared.dotMuted} />
                <rect x="33" y="109" width="108" height="74" rx="8" class={shared.innerScreen} />

                {/* Prompt Line */}
                <path d="M 42 121 L 47 125 L 42 129 M 50 129 H 56" class={styles.promptGlyph} />
                <rect x="61" y="122" width="58" height="6" rx="3" class={styles.cmdBar} />
                <rect x="122" y="120" width="2.5" height="10" rx="1" class={styles.cursor} />

                {/* Redacted Secret Response Row */}
                <g class={styles.redactedRow}>
                    <rect x="41" y="139" width="92" height="18" rx="6" class={styles.outputChip} />
                    <rect x="48" y="146" width="7" height="6" rx="1.5" class={styles.lockBody} />
                    <path d="M 49.5 146 V 144.2 A 2 2 0 0 1 53.5 144.2 V 146" class={styles.lockShackle} />
                    <circle cx="65" cy="148" r="1.8" class={styles.maskDot} />
                    <circle cx="72" cy="148" r="1.8" class={styles.maskDot} />
                    <circle cx="79" cy="148" r="1.8" class={styles.maskDot} />
                    <circle cx="86" cy="148" r="1.8" class={styles.maskDot} />
                    <rect x="97" y="145.5" width="28" height="5" rx="2.5" class={styles.outputBar} />
                </g>

                {/* Apply / Fix Confirmation Row */}
                <g class={styles.appliedRow}>
                    <rect x="41" y="162" width="66" height="11" rx="5.5" class={styles.patchChip} />
                    <path d="M 48 167.5 L 50.5 170 L 55 165" class={styles.miniCheck} />
                    <rect x="61" y="165" width="38" height="5" rx="2.5" class={styles.patchBar} />
                </g>
            </g>

            {/* Floating Shikigami Skill Talisman (Ofuda) */}
            <g transform="translate(132 58)">
                <g class={styles.talisman}>
                    <rect x="-14" y="-23" width="28" height="46" rx="4" class={styles.talismanPaper} />
                    <rect x="-10" y="-19" width="20" height="38" rx="2" class={styles.talismanFrame} />
                    <path d="M -5 -10 H 5 M 0 -13 V -4 M -5 -4 H 5" class={styles.talismanInk} />
                    <path d="M -4 3 L 4 3 M -5 9 H 5 M 0 3 V 13" class={styles.talismanInk} />
                </g>
            </g>
        </svg>
    );
}
