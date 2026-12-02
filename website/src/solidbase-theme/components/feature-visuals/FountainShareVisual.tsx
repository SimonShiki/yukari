import { For } from 'solid-js';
import shared from '../FeatureVisual.module.css';
import styles from './FountainShareVisual.module.css';

interface QrDot {
    x: number;
    y: number;
}

function mulberry32(seed: number): () => number {
    let a = seed;
    return () => {
        a |= 0;
        a = (a + 0x6d2b79f5) | 0;
        let t = Math.imul(a ^ (a >>> 15), 1 | a);
        t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

function buildQrFrame(seed: number): QrDot[] {
    const rand = mulberry32(seed);
    const dots: QrDot[] = [];
    for (let row = 0; row < 10; row++) {
        for (let col = 0; col < 10; col++) {
            const inTopLeft = row < 4 && col < 4;
            const inTopRight = row < 4 && col > 5;
            const inBottomLeft = row > 5 && col < 4;
            if (inTopLeft || inTopRight || inBottomLeft) {
                continue;
            }
            if (rand() < 0.48) {
                dots.push({ x: 56 + col * 11, y: 84 + row * 11 });
            }
        }
    }
    return dots;
}

const QR_FRAMES = [buildQrFrame(11), buildQrFrame(27), buildQrFrame(43), buildQrFrame(69)];
const FILL_ORDER = [3, 7, 0, 10, 5, 1, 8, 11, 2, 6, 9, 4];

const BLOCK_CELLS = Array.from({ length: 12 }, (_, idx) => {
    const col = idx % 4;
    const row = Math.floor(idx / 4);
    const rank = FILL_ORDER.indexOf(idx);
    return {
        x: 302 + col * 18,
        y: 102 + row * 18,
        wave: Math.floor(rank / 2)
    };
});

export default function FountainShareVisual() {
    return (
        <svg class={shared.svg} viewBox="0 0 420 280" fill="none">
            {/* Sender QR Screen */}
            <rect x="36" y="64" width="148" height="148" rx="16" class={shared.surfaceBox} />

            {/* Constant Finder Squares */}
            <rect x="54" y="82" width="32" height="32" rx="6" class={styles.qrFinder} />
            <rect x="62" y="90" width="16" height="16" rx="3" class={shared.dotAccent} />

            <rect x="134" y="82" width="32" height="32" rx="6" class={styles.qrFinder} />
            <rect x="142" y="90" width="16" height="16" rx="3" class={shared.dotAccent} />

            <rect x="54" y="162" width="32" height="32" rx="6" class={styles.qrFinder} />
            <rect x="62" y="170" width="16" height="16" rx="3" class={shared.dotAccent} />

            {/* 4 Cycling Fountain QR Frames */}
            <For each={QR_FRAMES}>
                {(dots, frameIdx) => (
                    <g class={`${styles.qrFrame} ${styles[`frame${frameIdx()}`]}`}>
                        <For each={dots}>
                            {dot => <rect x={dot.x} y={dot.y} width="7" height="7" rx="1.5" class={styles.qrModule} />}
                        </For>
                    </g>
                )}
            </For>

            {/* Droplet Stream */}
            <path d="M 188 138 Q 236 108 284 138" class={styles.streamTrack} />
            <rect x="-3.5" y="-3.5" width="7" height="7" rx="2" class={`${styles.droplet} ${styles.drop1}`} />
            <rect x="-3.5" y="-3.5" width="7" height="7" rx="2" class={`${styles.droplet} ${styles.drop2}`} />
            <rect x="-3.5" y="-3.5" width="7" height="7" rx="2" class={`${styles.droplet} ${styles.dropLost}`} />
            <rect x="-3.5" y="-3.5" width="7" height="7" rx="2" class={`${styles.droplet} ${styles.drop3}`} />
            <rect x="-3.5" y="-3.5" width="7" height="7" rx="2" class={`${styles.droplet} ${styles.drop4}`} />
            <rect x="-3.5" y="-3.5" width="7" height="7" rx="2" class={`${styles.droplet} ${styles.drop5}`} />

            {/* Receiver Phone */}
            <rect x="286" y="60" width="100" height="160" rx="16" class={shared.surfaceBox} />
            <rect x="294" y="72" width="84" height="136" rx="10" class={shared.innerScreen} />

            {/* Viewfinder Corner Brackets */}
            <path
                d="M302 88 V80 H310 M362 80 H370 V88 M302 158 V166 H310 M362 166 H370 V158"
                class={styles.viewfinder}
            />

            {/* 4x3 Block Grid */}
            <For each={BLOCK_CELLS}>
                {cell => (
                    <rect
                        x={cell.x}
                        y={cell.y}
                        width="14"
                        height="14"
                        rx="3"
                        class={`${styles.blockCell} ${styles[`wave${cell.wave}`]}`}
                    />
                )}
            </For>

            {/* Progress Bar */}
            <rect x="302" y="174" width="68" height="5" rx="2.5" class={styles.progressTrack} />
            <rect x="302" y="174" width="68" height="5" rx="2.5" class={styles.progressFill} />

            {/* Completion Badge */}
            <g class={styles.checkBadge}>
                <circle cx="336" cy="193" r="9.5" class={styles.checkPill} />
                <path d="M 331.5 193 L 334.5 196 L 340.5 190" pathLength="1" class={styles.checkMark} />
            </g>
        </svg>
    );
}
