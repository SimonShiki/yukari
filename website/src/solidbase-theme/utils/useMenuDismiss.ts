import { onSettled, type Accessor } from 'solid-js';

/** Close an open dropdown menu on outside pointer press or Escape key. */
export function useMenuDismiss(
    open: Accessor<boolean>,
    setOpen: (next: boolean) => void,
    rootRef: Accessor<HTMLElement | undefined>
): void {
    onSettled(() => {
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
}
