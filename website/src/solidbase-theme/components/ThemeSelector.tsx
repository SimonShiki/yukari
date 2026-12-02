import { getThemeVariant, setTheme, type ThemeType } from '@kobalte/solidbase/client';
import { createSignal, For, onSettled, Show } from 'solid-js';
import IconComputerLine from '~icons/ri/computer-line';
import IconMoonFill from '~icons/ri/moon-fill';
import IconMoonLine from '~icons/ri/moon-line';
import IconSunFill from '~icons/ri/sun-fill';
import IconSunLine from '~icons/ri/sun-line';
import { useThemeStrings, type ThemeStrings } from '../utils/i18n';
import { useMenuDismiss } from '../utils/useMenuDismiss';
import Ripple from './Ripple';
import styles from './ThemeSelector.module.css';

type ThemeOptionValue = ThemeType | 'system';

interface ThemeOption {
    value: ThemeOptionValue;
    labelKey: keyof Pick<ThemeStrings['themeSelector'], 'light' | 'dark' | 'system'>;
    icon: () => ReturnType<typeof IconSunFill>;
}

const THEME_OPTIONS: ThemeOption[] = [
    {
        value: 'light',
        labelKey: 'light',
        icon: () => <IconSunFill aria-hidden="true" />
    },
    {
        value: 'dark',
        labelKey: 'dark',
        icon: () => <IconMoonFill aria-hidden="true" />
    },
    {
        value: 'system',
        labelKey: 'system',
        icon: () => <IconComputerLine aria-hidden="true" />
    }
];

export default function ThemeSelector() {
    const strings = useThemeStrings();
    const [open, setOpen] = createSignal(false);
    const [rootRef, setRootRef] = createSignal<HTMLDivElement>();
    const [hydrated, setHydrated] = createSignal(false);

    onSettled(() => {
        setHydrated(true);
    });

    useMenuDismiss(open, setOpen, rootRef);

    const isSelected = (value: ThemeOptionValue) => hydrated() && getThemeVariant() === value;

    return (
        <div ref={setRootRef} class={styles.root}>
            <button
                type="button"
                class={styles.trigger}
                aria-label={strings().themeSelector.triggerLabel}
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
                <div class={styles.menu} role="menu" aria-label={strings().themeSelector.menuLabel}>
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
                                <span class={styles.itemLabel}>{strings().themeSelector[option.labelKey]}</span>
                            </button>
                        )}
                    </For>
                </div>
            </Show>
        </div>
    );
}
