import type { JSX } from '@solidjs/web';
import { Show } from 'solid-js';

import styles from './Switch.module.css';

export interface SwitchProps {
    id: string;
    icon: JSX.Element;
    title: string;
    subtitle: () => string;
    checked: () => boolean;
    disabled?: () => boolean;
    onChange: (checked: boolean) => void;
}

export function Switch(props: SwitchProps) {
    const isDisabled = () => Boolean(props.disabled?.());
    const hasSubtitle = () => props.subtitle().trim().length > 0;

    return (
        <label
            for={props.id}
            data-search-item={props.id}
            data-search-title={props.title}
            data-search-desc={props.subtitle()}
            class={{
                [styles.row]: true,
                [styles.rowDisabled]: isDisabled()
            }}
        >
            <span
                class={{
                    [styles.leading]: true,
                    [styles.leadingCentered]: !hasSubtitle()
                }}
            >
                <span class={styles.icon} aria-hidden="true">
                    {props.icon}
                </span>
                <span class={styles.text}>
                    <span class={styles.title}>{props.title}</span>
                    <Show when={hasSubtitle()}>
                        <span class={styles.subtitle}>{props.subtitle()}</span>
                    </Show>
                </span>
            </span>
            <input
                id={props.id}
                name={props.id}
                type="checkbox"
                role="switch"
                class={styles.switchInput}
                checked={props.checked()}
                disabled={isDisabled()}
                onChange={e => props.onChange(e.currentTarget.checked)}
            />
        </label>
    );
}
