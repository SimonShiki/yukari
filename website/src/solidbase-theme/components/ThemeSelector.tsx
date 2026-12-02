import { getThemeVariant, setTheme, type ThemeType } from '@kobalte/solidbase/client';
import { createSignal, For, onSettled, Show } from 'solid-js';
import IconComputerLine from '~icons/ri/computer-line';
import IconMoonFill from '~icons/ri/moon-fill';
import IconMoonLine from '~icons/ri/moon-line';
import IconSunFill from '~icons/ri/sun-fill';
import IconSunLine from '~icons/ri/sun-line';
import Ripple from './Ripple';
import styles from './ThemeSelector.module.css';

type ThemeOptionValue = ThemeType | 'system';

interface ThemeOption {
    value: ThemeOptionValue;
    label: string;
    icon: () => ReturnType<typeof IconSunFill>;
}

const THEME_OPTIONS: ThemeOption[] = [
    {
        value: 'light',
        label: 'Light',
        icon: () => <IconSunFill aria-hidden="true" />
    },
    {
        value: 'dark',
        label: 'Dark',
        icon: () => <IconMoonFill aria-hidden="true" />
    },
    {
        value: 'system',
        label: 'System',
        icon: () => <IconComputerLine aria-hidden="true" />
    }
];

export default function ThemeSelector() {
    const [open, setOpen] = createSignal(false);
    const [rootRef, setRootRef] = createSignal<HTMLDivElement>();
    const [hydrated, setHydrated] = createSignal(false);

    onSettled(() => {
        setHydrated(true);

        const onPointerDown = (event: PointerEvent) => {
            const root = rootRef();
            if (open() && root && event.target instanceof Node && !root.contains(event.target)) {
                setOpen(false);
            }
        };

        const onKeyDown = (event: KeyboardEvent) => {
            if (open() && event.key === 'Escape') {
                setOpen(false);
            }
        };

        document.addEventListener('pointerdown', onPointerDown);
        document.addEventListener('keydown', onKeyDown);

        return () => {
            document.removeEventListener('pointerdown', onPointerDown);
            document.removeEventListener('keydown', onKeyDown);
        };
    });

    const isSelected = (value: ThemeOptionValue) => hydrated() && getThemeVariant() === value;

    return (
        <div ref={setRootRef} class={styles.root}>
            <button
                type="button"
                class={styles.trigger}
                aria-label="Change theme mode"
                aria-expanded={open() ? 'true' : 'false'}
                aria-haspopup="menu"
                onClick={() => setOpen(prev => !prev)}
            >
                <Ripple />
                <IconSunLine class={styles.systemLight} aria-hidden="true" />
                <IconMoonLine class={styles.systemDark} aria-hidden="true" />
                <IconSunFill class={styles.forceLight} aria-hidden="true" />
                <IconMoonFill class={styles.forceDark} aria-hidden="true" />
            </button>

            <Show when={open()}>
                <div class={styles.menu} role="menu" aria-label="Theme mode">
                    <For each={THEME_OPTIONS}>
                        {option => (
                            <button
                                type="button"
                                role="menuitemradio"
                                aria-checked={isSelected(option.value) ? 'true' : 'false'}
                                class={{
                                    [styles.item]: true,
                                    [styles.itemActive]: isSelected(option.value)
                                }}
                                onClick={() => {
                                    setTheme(option.value);
                                    setOpen(false);
                                }}
                            >
                                <Ripple />
                                {option.icon()}
                                <span class={styles.itemLabel}>{option.label}</span>
                            </button>
                        )}
                    </For>
                </div>
            </Show>
        </div>
    );
}
