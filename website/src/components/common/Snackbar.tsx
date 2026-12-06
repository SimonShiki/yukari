import { Show } from 'solid-js';
import styles from './Snackbar.module.css';

export interface SnackbarProps {
    message: () => string | null;
}

export function Snackbar(props: SnackbarProps) {
    return (
        <div class={styles.snackbarHost} role="status" aria-live="polite" aria-atomic="true">
            <Show when={props.message()}>{msg => <div class={styles.snackbar}>{msg()}</div>}</Show>
        </div>
    );
}
