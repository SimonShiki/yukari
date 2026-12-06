import { createEffect, createSignal, onSettled, Show, type Element as SolidElement } from 'solid-js';
import IconCloseLine from '~icons/ri/close-line';
import { IconButton } from './IconButton';
import styles from './Dialog.module.css';

export interface DialogProps {
    id: string;
    open: () => boolean;
    onClose: () => void;
    title: string;
    description?: string;
    closeLabel: string;
    showCloseButton?: boolean;
    dividers?: boolean;
    actions?: SolidElement;
    children?: SolidElement;
}

export function Dialog(props: DialogProps) {
    let dialogRef: HTMLDialogElement | undefined;
    const [rendered, setRendered] = createSignal(false);

    createEffect(
        () => props.open(),
        isOpen => {
            const dialog = dialogRef;
            if (isOpen) {
                setRendered(true);
                if (dialog && !dialog.open) {
                    dialog.showModal();
                }
                return;
            }
            if (!dialog) {
                setRendered(false);
                return;
            }
            if (dialog.open) {
                dialog.close();
            }
            const animations = typeof dialog.getAnimations === 'function' ? dialog.getAnimations() : [];
            if (animations.length === 0) {
                setRendered(false);
                return;
            }
            Promise.allSettled(animations.map(a => a.finished)).then(
                () => {
                    if (!props.open()) {
                        setRendered(false);
                    }
                },
                () => {}
            );
        }
    );

    onSettled(() => {
        const dialog = dialogRef;
        if (!dialog) {
            return;
        }
        dialog.setAttribute('closedby', 'any');
        if (typeof HTMLDialogElement === 'undefined' || 'closedBy' in HTMLDialogElement.prototype) {
            return;
        }
        const isOutside = (event: PointerEvent) => {
            const rect = dialog.getBoundingClientRect();
            return (
                event.clientX < rect.left ||
                event.clientX > rect.right ||
                event.clientY < rect.top ||
                event.clientY > rect.bottom
            );
        };
        let pressedOutside = false;
        const onPointerDown = (event: PointerEvent) => {
            pressedOutside = isOutside(event);
        };
        const onPointerUp = (event: PointerEvent) => {
            if (pressedOutside && isOutside(event)) {
                dialog.close();
            }
        };
        dialog.addEventListener('pointerdown', onPointerDown);
        dialog.addEventListener('pointerup', onPointerUp);
        return () => {
            dialog.removeEventListener('pointerdown', onPointerDown);
            dialog.removeEventListener('pointerup', onPointerUp);
        };
    });

    return (
        <dialog
            ref={dialogRef}
            class={{
                [styles.dialog]: true,
                [styles.dialogDividers]: Boolean(props.dividers)
            }}
            aria-labelledby={`${props.id}-title`}
            onClose={() => {
                if (dialogRef) {
                    dialogRef.returnValue = '';
                }
                if (props.open()) {
                    props.onClose();
                }
            }}
        >
            <Show when={rendered()}>
                <div class={styles.header}>
                    <div class={styles.titleGroup}>
                        <h2 id={`${props.id}-title`} class={styles.title}>
                            {props.title}
                        </h2>
                        <Show when={props.description}>
                            <p class={styles.description}>{props.description}</p>
                        </Show>
                    </div>
                    <Show when={props.showCloseButton ?? !('actions' in props)}>
                        <div class={styles.closeWrap}>
                            <IconButton label={props.closeLabel} onClick={() => props.onClose()}>
                                <IconCloseLine />
                            </IconButton>
                        </div>
                    </Show>
                </div>

                <Show when={'children' in props}>
                    <div class={styles.body}>{props.children}</div>
                </Show>

                <Show when={'actions' in props}>
                    <div class={styles.actions}>{props.actions}</div>
                </Show>
            </Show>
        </dialog>
    );
}
