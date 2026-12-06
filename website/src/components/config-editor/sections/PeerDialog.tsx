import { createEffect, createSignal } from 'solid-js';
import { formatValidationError } from '../../../config-editor/i18n/index';
import type { PeerNode } from '../../../config-editor/model/types';
import { validateNodeUrl } from '../../../config-editor/model/validator';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Dialog } from '../../common/Dialog';
import { TextField } from '../../common/TextField';
import styles from './ListRow.module.css';

export interface PeerDialogProps {
    open: () => boolean;
    editing: () => PeerNode | null;
    existingNames: () => string[];
    onClose: () => void;
    onSave: (peer: Omit<PeerNode, 'uid'>, uid?: string) => void;
}

export function PeerDialog(props: PeerDialogProps) {
    const { strings } = useConfigEditor();
    const [name, setName] = createSignal('');
    const [url, setUrl] = createSignal('');
    const [publicKey, setPublicKey] = createSignal('');
    const [submitted, setSubmitted] = createSignal(false);

    createEffect(
        () => ({ isOpen: props.open(), target: props.editing() }),
        ({ isOpen, target }) => {
            if (!isOpen) {
                return;
            }
            setName(target?.name ?? '');
            setUrl(target?.url ?? '');
            setPublicKey(target?.publicKey ?? '');
            setSubmitted(false);
        }
    );

    const nameError = () => {
        const trimmed = name().trim();
        if (!trimmed) {
            return strings().validation.peerNameEmpty;
        }
        const currentName = props.editing()?.name;
        if (trimmed !== currentName && props.existingNames().includes(trimmed)) {
            return strings().validation.peerNameExists;
        }
        return null;
    };

    const urlError = () => formatValidationError(validateNodeUrl(url()), strings());

    const handleSave = () => {
        setSubmitted(true);
        if (nameError() || urlError()) {
            return;
        }
        props.onSave(
            {
                name: name().trim(),
                url: url().trim(),
                publicKey: publicKey().trim()
            },
            props.editing()?.uid
        );
        props.onClose();
    };

    return (
        <Dialog
            id="peer-dialog"
            open={props.open}
            onClose={props.onClose}
            closeLabel={strings().page.close}
            title={props.editing() ? strings().basic.editPeer : strings().basic.addPeer}
            actions={
                <>
                    <Button variant="text" onClick={props.onClose}>
                        {strings().page.cancel}
                    </Button>
                    <Button variant="filled" onClick={handleSave}>
                        {strings().page.save}
                    </Button>
                </>
            }
        >
            <div class={styles.dialogForm}>
                <TextField
                    id="peer-dialog-name"
                    label={strings().basic.peerName}
                    helper={strings().basic.peerNameHelper}
                    value={name}
                    onInput={setName}
                    error={nameError}
                    showErrorAlways={submitted}
                    required
                    technical={false}
                />
                <TextField
                    id="peer-dialog-url"
                    label={strings().basic.peerUrl}
                    helper={strings().basic.peerUrlHelper}
                    placeholder="tcp://example.com:11010"
                    value={url}
                    onInput={setUrl}
                    error={urlError}
                    showErrorAlways={submitted}
                    required
                    monospace
                />
                <TextField
                    id="peer-dialog-pubkey"
                    label={strings().basic.peerPublicKey}
                    helper={strings().basic.peerPublicKeyHelper}
                    value={publicKey}
                    onInput={setPublicKey}
                    multiline
                    rows={2}
                    monospace
                />
            </div>
        </Dialog>
    );
}
