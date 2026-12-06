import type { JSX } from '@solidjs/web';

import Ripple from '../../solidbase-theme/components/Ripple';
import styles from './IconButton.module.css';

export interface IconButtonProps {
    label: string;
    variant?: 'standard' | 'tonal' | 'outlined';
    danger?: boolean;
    disabled?: boolean;
    pressed?: boolean;
    onClick?: () => void;
    children: JSX.Element;
}

export function IconButton(props: IconButtonProps) {
    return (
        <button
            type="button"
            class={{
                [styles.iconButton]: true,
                [styles.tonal]: props.variant === 'tonal',
                [styles.outlined]: props.variant === 'outlined',
                [styles.danger]: Boolean(props.danger)
            }}
            aria-label={props.label}
            title={props.label}
            aria-pressed={props.pressed === undefined ? undefined : props.pressed ? 'true' : 'false'}
            disabled={props.disabled}
            onClick={() => props.onClick?.()}
        >
            <Ripple />
            <span class={styles.icon} aria-hidden="true">
                {props.children}
            </span>
        </button>
    );
}
