import type { JSX } from '@solidjs/web';
import { createMemo, createSignal, For, onSettled, Show } from 'solid-js';
import IconCheckLine from '~icons/ri/check-line';
import styles from './Select.module.css';

export interface SelectOption<T extends string> {
    value: T;
    label: string;
}

export interface MenuPoint {
    x: number;
    y: number;
}

export interface SelectProps<T extends string> {
    id: string;
    label: string;
    helper?: string;
    icon?: JSX.Element;
    value: () => T;
    options: readonly SelectOption<T>[];
    disabled?: () => boolean;
    onChange: (value: T) => void;
}

export function Select<T extends string>(props: SelectProps<T>) {
    const [open, setOpen] = createSignal(false);
    let triggerRef: HTMLButtonElement | undefined;
    let menuRef: HTMLDivElement | undefined;
    let tapPosition: MenuPoint | null = null;

    const isDisabled = () => Boolean(props.disabled?.());
    const selectedLabel = createMemo(() => {
        const current = props.value();
        return props.options.find(opt => opt.value === current)?.label ?? current;
    });

    const positionMenu = (tap: MenuPoint | null) => {
        if (!triggerRef || !menuRef) {
            return;
        }
        const rect = triggerRef.getBoundingClientRect();
        const menuRect = menuRef.getBoundingClientRect();
        const margin = 8;

        let x: number;
        let y: number;
        let flipped = false;

        if (tap === null) {
            x = rect.right - menuRect.width;
            y = rect.bottom;
            if (y + menuRect.height > window.innerHeight - margin && rect.top - menuRect.height >= margin) {
                y = rect.top - menuRect.height;
                flipped = true;
            }
        } else {
            x = tap.x;
            y = tap.y;
            if (y + menuRect.height > window.innerHeight - margin && tap.y - menuRect.height >= margin) {
                y = tap.y - menuRect.height;
                flipped = true;
            }
        }

        const maxLeft = Math.max(margin, window.innerWidth - menuRect.width - margin);
        const maxTop = Math.max(margin, window.innerHeight - menuRect.height - margin);
        x = Math.min(Math.max(margin, x), maxLeft);
        y = Math.min(Math.max(margin, y), maxTop);

        menuRef.style.left = `${Math.round(x)}px`;
        menuRef.style.top = `${Math.round(y)}px`;
        menuRef.style.transformOrigin = flipped ? 'bottom left' : 'top left';
    };

    const openMenu = () => {
        if (isDisabled() || !menuRef) {
            return;
        }
        const tap = tapPosition;
        tapPosition = null;
        if (!menuRef.matches(':popover-open')) {
            menuRef.showPopover();
        }
        positionMenu(tap);
        const selectedOption =
            menuRef.querySelector<HTMLButtonElement>('[role="option"][aria-selected="true"]') ??
            menuRef.querySelector<HTMLButtonElement>('[role="option"]');
        selectedOption?.focus({ preventScroll: true });
    };

    const toggleMenu = () => {
        if (!menuRef) {
            return;
        }
        if (menuRef.matches(':popover-open')) {
            tapPosition = null;
            menuRef.hidePopover();
        } else {
            openMenu();
        }
    };

    const selectOption = (value: T) => {
        props.onChange(value);
        if (menuRef?.matches(':popover-open')) {
            menuRef.hidePopover();
        }
        triggerRef?.focus();
    };

    onSettled(() => {
        const menu = menuRef;
        if (!menu) {
            return;
        }
        const onToggle = () => {
            const isNowOpen = menu.matches(':popover-open');
            setOpen(isNowOpen);
            if (!isNowOpen && menu.contains(document.activeElement)) {
                triggerRef?.focus();
            }
        };
        menu.addEventListener('toggle', onToggle);
        return () => {
            menu.removeEventListener('toggle', onToggle);
        };
    });

    const handleTriggerKeyDown = (event: KeyboardEvent) => {
        if (event.key === 'ArrowDown' || event.key === 'ArrowUp' || event.key === 'Enter' || event.key === ' ') {
            event.preventDefault();
            tapPosition = null;
            openMenu();
        }
    };

    const handleMenuKeyDown = (event: KeyboardEvent) => {
        if (!menuRef) {
            return;
        }
        if (event.key === 'Tab') {
            menuRef.hidePopover();
            return;
        }
        const items = Array.from(menuRef.querySelectorAll<HTMLButtonElement>('[role="option"]'));
        if (items.length === 0) {
            return;
        }
        const currentIndex = items.indexOf(document.activeElement as HTMLButtonElement);
        if (event.key === 'ArrowDown') {
            event.preventDefault();
            items[(currentIndex + 1 + items.length) % items.length]?.focus();
        } else if (event.key === 'ArrowUp') {
            event.preventDefault();
            items[(currentIndex - 1 + items.length) % items.length]?.focus();
        } else if (event.key === 'Home') {
            event.preventDefault();
            items[0]?.focus();
        } else if (event.key === 'End') {
            event.preventDefault();
            items[items.length - 1]?.focus();
        }
    };

    return (
        <div
            class={styles.field}
            data-search-item={props.id}
            data-search-title={props.label}
            data-search-desc={props.helper}
        >
            <button
                id={props.id}
                ref={triggerRef}
                type="button"
                class={styles.trigger}
                disabled={isDisabled()}
                aria-haspopup="listbox"
                aria-expanded={open() ? 'true' : 'false'}
                aria-controls={`${props.id}-menu`}
                aria-describedby={props.helper ? `${props.id}-helper` : undefined}
                onPointerDown={e => {
                    tapPosition = { x: e.clientX, y: e.clientY };
                }}
                onPointerCancel={() => {
                    tapPosition = null;
                }}
                onClick={toggleMenu}
                onKeyDown={handleTriggerKeyDown}
            >
                <span class={styles.leading}>
                    <Show when={'icon' in props}>
                        <span class={styles.leadingIcon} aria-hidden="true">
                            {props.icon}
                        </span>
                    </Show>
                    <span class={styles.labelGroup}>
                        <span id={`${props.id}-label`} class={styles.label}>
                            {props.label}
                        </span>
                        <Show when={props.helper}>
                            <span id={`${props.id}-helper`} class={styles.helper}>
                                {props.helper}
                            </span>
                        </Show>
                    </span>
                </span>
                <span class={styles.valueText}>{selectedLabel()}</span>
            </button>

            <div
                ref={menuRef}
                id={`${props.id}-menu`}
                popover="auto"
                role="listbox"
                aria-labelledby={`${props.id}-label`}
                class={styles.menu}
                onKeyDown={handleMenuKeyDown}
            >
                <For each={props.options}>
                    {opt => {
                        const isSelected = () => props.value() === opt.value;
                        return (
                            <button
                                type="button"
                                role="option"
                                aria-selected={isSelected() ? 'true' : 'false'}
                                class={{
                                    [styles.option]: true,
                                    [styles.optionSelected]: isSelected()
                                }}
                                onClick={() => selectOption(opt.value)}
                            >
                                <Show when={isSelected()}>
                                    <span class={styles.checkmark} aria-hidden="true">
                                        <IconCheckLine />
                                    </span>
                                </Show>
                                <span>{opt.label}</span>
                            </button>
                        );
                    }}
                </For>
            </div>
        </div>
    );
}
