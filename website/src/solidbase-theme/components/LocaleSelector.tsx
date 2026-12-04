import { useLocale, type ResolvedLocale } from '@kobalte/solidbase/client';
import type { DefaultThemeConfig } from '@kobalte/solidbase/default-theme';
import { createSignal, For, Show } from 'solid-js';
import IconCheckLine from '~icons/ri/check-line';
import IconTranslate2 from '~icons/ri/translate-2';
import { useThemeStrings } from '../utils/i18n';
import { useMenuDismiss } from '../utils/useMenuDismiss';
import Ripple from './Ripple';
import styles from './LocaleSelector.module.css';

export default function LocaleSelector() {
    const locale = useLocale();
    const strings = useThemeStrings();
    const [open, setOpen] = createSignal(false);
    const [rootRef, setRootRef] = createSignal<HTMLDivElement>();

    useMenuDismiss(open, setOpen, rootRef);

    const isSelected = (option: ResolvedLocale<DefaultThemeConfig>) => option.code === locale.currentLocale().code;

    const handleSelect = (option: ResolvedLocale<DefaultThemeConfig>) => {
        if (!isSelected(option)) {
            document.cookie = `yukari-locale=${option.code}; Path=/; Max-Age=31536000; SameSite=Lax`;
            locale.setLocale(option);
        }
        setOpen(false);
    };

    return (
        <Show when={locale.locales.length > 1}>
            <div ref={setRootRef} class={styles.root}>
                <button
                    type="button"
                    class={styles.trigger}
                    aria-label={strings().localeSelector.triggerLabel}
                    aria-expanded={open() ? 'true' : 'false'}
                    aria-haspopup="menu"
                    onClick={() => setOpen(prev => !prev)}
                >
                    <Ripple />
                    <IconTranslate2 aria-hidden="true" />
                    <span class={styles.triggerLabel}>{locale.currentLocale().config.label}</span>
                </button>

                <Show when={open()}>
                    <div class={styles.menu} role="menu" aria-label={strings().localeSelector.menuLabel}>
                        <For each={locale.locales}>
                            {option => (
                                <button
                                    type="button"
                                    role="menuitemradio"
                                    aria-checked={isSelected(option) ? 'true' : 'false'}
                                    class={{
                                        [styles.item]: true,
                                        [styles.itemActive]: isSelected(option)
                                    }}
                                    onClick={() => handleSelect(option)}
                                >
                                    <Ripple />
                                    <span class={styles.itemIcon}>
                                        <Show when={isSelected(option)}>
                                            <IconCheckLine aria-hidden="true" />
                                        </Show>
                                    </span>
                                    <span class={styles.itemLabel}>{option.config.label}</span>
                                </button>
                            )}
                        </For>
                    </div>
                </Show>
            </div>
        </Show>
    );
}
