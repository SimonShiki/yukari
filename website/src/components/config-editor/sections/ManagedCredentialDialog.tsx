import { createEffect, createSignal } from 'solid-js';
import { generateSecretKey } from '../../../config-editor/model/crypto';
import type { ManagedCredential } from '../../../config-editor/model/types';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Dialog } from '../../common/Dialog';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';
import IconShareForwardLine from '~icons/ri/share-forward-line';
import IconRefreshLine from '~icons/ri/refresh-line';
import styles from './ListRow.module.css';

export interface ManagedCredentialDialogProps {
    open: () => boolean;
    editing: () => ManagedCredential | null;
    onClose: () => void;
    onSave: (cred: Omit<ManagedCredential, 'uid'>, uid?: string) => void;
}

export function ManagedCredentialDialog(props: ManagedCredentialDialogProps) {
    const { strings } = useConfigEditor();
    const [id, setId] = createSignal('');
    const [secret, setSecret] = createSignal('');
    const [expiryUnix, setExpiryUnix] = createSignal('0');
    const [groupsText, setGroupsText] = createSignal('');
    const [allowedCidrsText, setAllowedCidrsText] = createSignal('');
    const [allowRelay, setAllowRelay] = createSignal(false);
    const [reusable, setReusable] = createSignal(true);
    const [submitted, setSubmitted] = createSignal(false);

    createEffect(
        () => ({ isOpen: props.open(), target: props.editing() }),
        ({ isOpen, target }) => {
            if (!isOpen) {
                return;
            }
            setId(target?.id ?? '');
            setSecret(target?.secret ?? '');
            setExpiryUnix(target?.expiryUnix ?? '0');
            setGroupsText(target?.groups.join(', ') ?? '');
            setAllowedCidrsText(target?.allowedProxyCidrs.join(', ') ?? '');
            setAllowRelay(target?.allowRelay ?? false);
            setReusable(target?.reusable ?? true);
            setSubmitted(false);
        }
    );

    const idError = () => (id().trim() ? null : strings().validation.peerNameEmpty);
    const expiryError = () => (/^\d+$/.test(expiryUnix().trim()) ? null : strings().validation.integer);

    const handleSave = () => {
        setSubmitted(true);
        if (idError() || expiryError()) {
            return;
        }
        const splitCsv = (text: string) =>
            text
                .split(/[,\r\n]+/)
                .map(s => s.trim())
                .filter(Boolean);
        props.onSave(
            {
                id: id().trim(),
                secret: secret(),
                expiryUnix: expiryUnix().trim(),
                groups: splitCsv(groupsText()),
                allowedProxyCidrs: splitCsv(allowedCidrsText()),
                allowRelay: allowRelay(),
                reusable: reusable()
            },
            props.editing()?.uid
        );
        props.onClose();
    };

    return (
        <Dialog
            id="credential-dialog"
            open={props.open}
            onClose={props.onClose}
            closeLabel={strings().page.close}
            title={props.editing() ? strings().advanced.editCredential : strings().advanced.addCredential}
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
                    id="cred-dialog-id"
                    label={strings().advanced.credentialId}
                    value={id}
                    onInput={setId}
                    error={idError}
                    showErrorAlways={submitted}
                    required
                    monospace
                />
                <TextField
                    id="cred-dialog-secret"
                    label={strings().advanced.credentialSecret}
                    value={secret}
                    onInput={setSecret}
                    obfuscated
                    showLabel={strings().basic.showSecret}
                    hideLabel={strings().basic.hideSecret}
                    generateLabel={strings().basic.generateSecret}
                    onGenerate={() => setSecret(generateSecretKey(32))}
                    monospace
                />
                <TextField
                    id="cred-dialog-expiry"
                    label={strings().advanced.credentialExpiry}
                    inputMode="numeric"
                    value={expiryUnix}
                    onInput={setExpiryUnix}
                    error={expiryError}
                    showErrorAlways={submitted}
                    monospace
                />
                <TextField
                    id="cred-dialog-groups"
                    label={strings().advanced.credentialGroups}
                    value={groupsText}
                    onInput={setGroupsText}
                />
                <TextField
                    id="cred-dialog-cidrs"
                    label={strings().advanced.credentialAllowedCidrs}
                    value={allowedCidrsText}
                    onInput={setAllowedCidrsText}
                    monospace
                />
                <Switch
                    id="cred-dialog-relay"
                    icon={<IconShareForwardLine />}
                    title={strings().advanced.credentialAllowRelay}
                    subtitle={() => ''}
                    checked={allowRelay}
                    onChange={setAllowRelay}
                />
                <Switch
                    id="cred-dialog-reusable"
                    icon={<IconRefreshLine />}
                    title={strings().advanced.credentialReusable}
                    subtitle={() => ''}
                    checked={reusable}
                    onChange={setReusable}
                />
            </div>
        </Dialog>
    );
}
