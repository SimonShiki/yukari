import type { JSX } from '@solidjs/web';
import Ripple from '../../solidbase-theme/components/Ripple';
import styles from './Button.module.css';

export type ButtonVariant = 'filled' | 'tonal' | 'outlined' | 'text';

export interface ButtonProps {
    variant?: ButtonVariant;
    size?: 'default' | 'compact';
    danger?: boolean;
    type?: 'button' | 'submit' | 'reset';
    disabled?: boolean;
    icon?: JSX.Element;
    title?: string;
    onClick?: () => void;
    children: JSX.Element;
}

export function Button(props: ButtonProps) {
    return (
        <button
            type={props.type ?? 'button'}
            disabled={props.disabled}
            title={props.title}
            class={[
                styles.button,
                styles[props.variant ?? 'tonal'],
                {
                    [styles.compact]: props.size === 'compact',
                    [styles.danger]: Boolean(props.danger)
                }
            ]}
            onClick={() => props.onClick?.()}
        >
            <Ripple />
            <span class={styles.content}>
                {props.icon}
                <span>{props.children}</span>
            </span>
        </button>
    );
}
