import { onSettled } from 'solid-js';
import styles from './Ripple.module.css';

interface ActiveWave {
    element: HTMLSpanElement;
    startedAt: number;
    released: boolean;
}

const INITIAL_ORIGIN_SCALE = 0.2;
const PADDING = 10;
const SOFT_EDGE_MINIMUM_SIZE = 75;
const SOFT_EDGE_CONTAINER_RATIO = 0.35;
const PRESS_GROW_MS = 450;
const MINIMUM_PRESS_MS = 225;
const FADE_IN_MS = 105;
const FADE_OUT_MS = 375;
const PRESSED_OPACITY = 0.12;
const REDUCED_DURATION_MS = 180;

export default function Ripple() {
    let surfaceEl: HTMLSpanElement | undefined;

    onSettled(() => {
        const host = surfaceEl?.parentElement;
        if (!host) {
            return;
        }

        const activeWaves = new Set<ActiveWave>();
        let activePointerId: number | null = null;
        let keyDownActive = false;

        const prefersReducedMotion = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches;

        const fadeOutWave = (wave: ActiveWave) => {
            if (wave.released) {
                return;
            }
            wave.released = true;

            const elapsed = performance.now() - wave.startedAt;
            const delay = Math.max(0, MINIMUM_PRESS_MS - elapsed);

            const anim = wave.element.animate([{ opacity: PRESSED_OPACITY }, { opacity: 0 }], {
                duration: FADE_OUT_MS,
                delay,
                easing: 'linear',
                fill: 'forwards'
            });

            anim.finished
                .catch(() => {})
                .finally(() => {
                    activeWaves.delete(wave);
                    wave.element.remove();
                });
        };

        const releaseAll = () => {
            activePointerId = null;
            keyDownActive = false;
            for (const wave of activeWaves) {
                fadeOutWave(wave);
            }
        };

        const spawnWave = (clientX?: number, clientY?: number) => {
            if (!surfaceEl) {
                return;
            }

            if (prefersReducedMotion()) {
                const reducedEl = document.createElement('span');
                reducedEl.className = styles.reducedWave;
                surfaceEl.appendChild(reducedEl);
                const anim = reducedEl.animate(
                    [{ opacity: 0 }, { opacity: PRESSED_OPACITY, offset: 0.35 }, { opacity: 0 }],
                    {
                        duration: REDUCED_DURATION_MS,
                        easing: 'ease-out'
                    }
                );
                anim.finished
                    .catch(() => {})
                    .finally(() => {
                        reducedEl.remove();
                    });
                return;
            }

            const rect = host.getBoundingClientRect();
            const originX = clientX === undefined ? rect.width / 2 : clientX - rect.left;
            const originY = clientY === undefined ? rect.height / 2 : clientY - rect.top;

            const maxDim = Math.max(rect.width, rect.height);
            const softEdgeSize = Math.max(SOFT_EDGE_CONTAINER_RATIO * maxDim, SOFT_EDGE_MINIMUM_SIZE);
            const initialSize = Math.max(1, Math.floor(maxDim * INITIAL_ORIGIN_SCALE));
            const maxRadius = Math.hypot(rect.width, rect.height) + PADDING;
            const rippleScale = (maxRadius + softEdgeSize) / initialSize;
            const rippleSize = initialSize * rippleScale;

            const startX = originX - rippleSize / 2;
            const startY = originY - rippleSize / 2;
            const endX = rect.width / 2 - rippleSize / 2;
            const endY = rect.height / 2 - rippleSize / 2;
            const startScale = Math.max(INITIAL_ORIGIN_SCALE, initialSize / rippleSize);

            const waveEl = document.createElement('span');
            waveEl.className = styles.wave;
            waveEl.style.width = `${rippleSize}px`;
            waveEl.style.height = `${rippleSize}px`;

            surfaceEl.appendChild(waveEl);

            const wave: ActiveWave = {
                element: waveEl,
                startedAt: performance.now(),
                released: false
            };
            activeWaves.add(wave);

            waveEl.animate(
                [
                    { transform: `translate(${startX}px, ${startY}px) scale(${startScale})` },
                    { transform: `translate(${endX}px, ${endY}px) scale(1)` }
                ],
                {
                    duration: PRESS_GROW_MS,
                    easing: 'cubic-bezier(0.2, 0, 0, 1)',
                    fill: 'forwards'
                }
            );

            waveEl.animate([{ opacity: 0 }, { opacity: PRESSED_OPACITY }], {
                duration: FADE_IN_MS,
                easing: 'linear',
                fill: 'forwards'
            });
        };

        const onPointerDown = (event: PointerEvent) => {
            if (event.button !== 0 || activePointerId !== null) {
                return;
            }
            activePointerId = event.pointerId;
            spawnWave(event.clientX, event.clientY);
        };

        const onPointerRelease = (event: PointerEvent) => {
            if (activePointerId === null || event.pointerId !== activePointerId) {
                return;
            }
            releaseAll();
        };

        const onKeyDown = (event: KeyboardEvent) => {
            if (keyDownActive || event.repeat) {
                return;
            }
            if (event.key === 'Enter' || event.key === ' ') {
                keyDownActive = true;
                spawnWave();
            }
        };

        const onKeyUp = (event: KeyboardEvent) => {
            if (keyDownActive && (event.key === 'Enter' || event.key === ' ')) {
                releaseAll();
            }
        };

        host.addEventListener('pointerdown', onPointerDown);
        host.addEventListener('pointerup', onPointerRelease);
        host.addEventListener('pointercancel', onPointerRelease);
        host.addEventListener('pointerleave', onPointerRelease);
        host.addEventListener('keydown', onKeyDown);
        host.addEventListener('keyup', onKeyUp);
        host.addEventListener('blur', releaseAll);

        return () => {
            host.removeEventListener('pointerdown', onPointerDown);
            host.removeEventListener('pointerup', onPointerRelease);
            host.removeEventListener('pointercancel', onPointerRelease);
            host.removeEventListener('pointerleave', onPointerRelease);
            host.removeEventListener('keydown', onKeyDown);
            host.removeEventListener('keyup', onKeyUp);
            host.removeEventListener('blur', releaseAll);
            for (const wave of activeWaves) {
                wave.element.remove();
            }
            activeWaves.clear();
        };
    });

    return <span ref={surfaceEl} class={styles.surface} aria-hidden="true" />;
}
