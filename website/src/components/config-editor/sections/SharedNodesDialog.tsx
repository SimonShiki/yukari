import { createEffect, createSignal, For } from 'solid-js';
import { BUILTIN_SHARED_NODES } from '../../../config-editor/model/defaults';
import type { BuiltinSharedNode } from '../../../config-editor/model/types';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Chip } from '../../common/Chip';
import { Dialog } from '../../common/Dialog';
import styles from './ListRow.module.css';

export interface SharedNodesDialogProps {
    open: () => boolean;
    existingUrls: () => Set<string>;
    onClose: () => void;
    onAdd: (nodes: readonly BuiltinSharedNode[]) => void;
}

export function SharedNodesDialog(props: SharedNodesDialogProps) {
    const { strings } = useConfigEditor();
    const [selectedIds, setSelectedIds] = createSignal<string[]>([]);

    createEffect(
        () => props.open(),
        isOpen => {
            if (isOpen) {
                setSelectedIds([]);
            }
        }
    );

    const toggle = (id: string) => {
        setSelectedIds(prev => (prev.includes(id) ? prev.filter(item => item !== id) : [...prev, id]));
    };

    const handleAdd = () => {
        const picked = BUILTIN_SHARED_NODES.filter(n => selectedIds().includes(n.id));
        if (picked.length > 0) {
            props.onAdd(picked);
        }
        props.onClose();
    };

    return (
        <Dialog
            id="shared-nodes-dialog"
            open={props.open}
            onClose={props.onClose}
            closeLabel={strings().page.close}
            title={strings().basic.sharedNodesTitle}
            description={strings().basic.sharedNodesDescription}
            actions={
                <>
                    <Button variant="text" onClick={props.onClose}>
                        {strings().page.cancel}
                    </Button>
                    <Button variant="filled" disabled={selectedIds().length === 0} onClick={handleAdd}>
                        {strings().basic.sharedNodesAddSelected}
                    </Button>
                </>
            }
        >
            <For each={BUILTIN_SHARED_NODES}>
                {node => {
                    const alreadyAdded = () => props.existingUrls().has(node.url);
                    const checked = () => alreadyAdded() || selectedIds().includes(node.id);
                    return (
                        <label class={styles.checkRow}>
                            <input
                                type="checkbox"
                                checked={checked()}
                                disabled={alreadyAdded()}
                                onChange={() => toggle(node.id)}
                            />
                            <span class={styles.checkMeta}>
                                <span class={styles.entryTitle}>{node.name}</span>
                                <span class={styles.entrySub}>{node.url}</span>
                            </span>
                            <span class={styles.checkTags}>
                                <For each={node.tags}>
                                    {tag => (
                                        <Chip tone="outlined">
                                            {tag === 'overseas'
                                                ? strings().basic.sharedNodeOverseas
                                                : strings().basic.sharedNodeRelay}
                                        </Chip>
                                    )}
                                </For>
                            </span>
                        </label>
                    );
                }}
            </For>
        </Dialog>
    );
}
