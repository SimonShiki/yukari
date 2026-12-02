import shared from '../FeatureVisual.module.css';
import styles from './CrossPlatformVisual.module.css';

const WINDOWS_PATH =
    'm3.001 5.479l7.377-1.016v7.127H3zm0 13.042l7.377 1.017v-7.04H3zm8.188 1.125L21.001 21v-8.502h-9.812zm0-15.292v7.236h9.812V3z';
const TERMINAL_PATH =
    'M3 3h18a1 1 0 0 1 1 1v16a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1m9 12v2h6v-2zm-3.586-3l-2.828 2.828L7 16.243L11.243 12L7 7.757L5.586 9.172z';
const ANDROID_PATH =
    'M6.382 3.968A8.96 8.96 0 0 1 12 2c2.125 0 4.078.736 5.618 1.968l1.453-1.453l1.414 1.414l-1.453 1.453A8.96 8.96 0 0 1 21 11v1H3v-1c0-2.125.736-4.078 1.968-5.618L3.515 3.93l1.414-1.414zM3 14h18v7a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1zm6-5a1 1 0 1 0 0-2a1 1 0 0 0 0 2m6 0a1 1 0 1 0 0-2a1 1 0 0 0 0 2';
const APPLE_PATH =
    'M11.673 7.222c-.876 0-2.232-.996-3.66-.96c-1.884.024-3.612 1.092-4.584 2.784c-1.956 3.396-.504 8.412 1.404 11.172c.936 1.344 2.04 2.856 3.504 2.808c1.404-.06 1.932-.912 3.636-.912c1.692 0 2.172.912 3.66.876c1.512-.024 2.472-1.368 3.396-2.724c1.068-1.56 1.512-3.072 1.536-3.156c-.036-.012-2.94-1.128-2.976-4.488c-.024-2.808 2.292-4.152 2.4-4.212c-1.32-1.932-3.348-2.148-4.056-2.196c-1.848-.144-3.396 1.008-4.26 1.008m3.12-2.832c.78-.936 1.296-2.244 1.152-3.54c-1.116.048-2.46.744-3.264 1.68c-.72.828-1.344 2.16-1.176 3.432c1.236.096 2.508-.636 3.288-1.572';

interface MiniYukariCardProps {
    x: number;
    y: number;
    width: number;
    pillClass: string;
}

function MiniYukariCard(props: MiniYukariCardProps) {
    return (
        <g transform={`translate(${props.x} ${props.y})`}>
            <rect width={props.width} height="38" rx="6" class={shared.innerScreen} />
            <rect x="8" y="10" width={props.width * 0.48} height="6" rx="3" class={styles.uiBarPrimary} />
            <rect x="8" y="22" width={props.width * 0.34} height="5" rx="2.5" class={styles.uiBarMuted} />
            <rect x={props.width - 22} y="9" width="14" height="8" rx="4" class={`${styles.pill} ${props.pillClass}`} />
        </g>
    );
}

export default function CrossPlatformVisual() {
    return (
        <svg class={shared.svg} viewBox="0 0 420 280" fill="none">
            {/* Triangle Mesh between active devices */}
            <path d="M168 62 L252 62" class={styles.meshPath} pathLength="1" />
            <path d="M96 112 L96 144" class={styles.meshPath} pathLength="1" />
            <path d="M272 108 L152 164" class={styles.meshPath} pathLength="1" />

            {/* Dashed preview link to Apple ghost */}
            <path d="M152 198 L272 198" class={styles.ghostLink} />

            {/* Traveling packets along the active triangle */}
            <circle r="4" class={`${styles.packet} ${styles.packetWinLinux}`} />
            <circle r="4" class={`${styles.packet} ${styles.packetWinAndroid}`} />
            <circle r="4" class={`${styles.packet} ${styles.packetLinuxAndroid}`} />

            {/* Top-left: Windows Laptop */}
            <g>
                <rect x="24" y="20" width="144" height="84" rx="10" class={shared.surfaceBox} />
                <path d="M14 108 L178 108" class={shared.strokeMuted} />
                <MiniYukariCard x={32} y={28} width={128} pillClass={styles.pillOne} />
                <g transform="translate(86 73) scale(0.88)" class={styles.osGlyph}>
                    <path d={WINDOWS_PATH} />
                </g>
            </g>

            {/* Top-right: Linux Monitor */}
            <g>
                <rect x="252" y="20" width="144" height="84" rx="10" class={shared.surfaceBox} />
                <path d="M324 104 L324 112 M298 112 L350 112" class={shared.strokeMuted} />
                <MiniYukariCard x={260} y={28} width={128} pillClass={styles.pillTwo} />
                <g transform="translate(314 73) scale(0.88)" class={styles.osGlyph}>
                    <path d={TERMINAL_PATH} />
                </g>
            </g>

            {/* Bottom-left: Android Phone */}
            <g>
                <rect x="42" y="144" width="108" height="114" rx="14" class={shared.surfaceBox} />
                <MiniYukariCard x={50} y={154} width={92} pillClass={styles.pillThree} />
                <g transform="translate(85 212) scale(0.92)" class={styles.osGlyph}>
                    <path d={ANDROID_PATH} />
                </g>
            </g>

            {/* Bottom-right: Apple Ghost */}
            <g class={styles.ghostDevice}>
                <rect x="274" y="144" width="100" height="114" rx="14" class={styles.ghostBox} />
                <g transform="translate(310 185) scale(1.18)" class={styles.osGlyph}>
                    <path d={APPLE_PATH} />
                </g>
            </g>
        </svg>
    );
}
