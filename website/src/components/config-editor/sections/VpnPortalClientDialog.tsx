import { createEffect, createSignal } from 'solid-js';
import { formatValidationError } from '../../../config-editor/i18n/index';
import type { VpnPortalClient } from '../../../config-editor/model/types';
import { validateIp, validateIpv4Cidr } from '../../../config-editor/model/validator';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Dialog } from '../../common/Dialog';
import { TextField } from '../../common/TextField';
import styles from './ListRow.module.css';

export interface VpnPortalClientDialogProps {
    open: () => boolean;
    editing: () => VpnPortalClient | null;
    onClose: () => void;
    onSave: (client: Omit<VpnPortalClient, 'uid'>, uid?: string) => void;
}

export function VpnPortalClientDialog(props: VpnPortalClientDialogProps) {
    const { strings } = useConfigEditor();
    const [name, setName] = createSignal('');
    const [virtualIp, setVirtualIp] = createSignal('');
    const [groupsText, setGroupsText] = createSignal('');
    const [submitted, setSubmitted] = createSignal(false);

    createEffect(
        () => ({ isOpen: props.open(), target: props.editing() }),
        ({ isOpen, target }) => {
            if (!isOpen) {
                return;
            }
            setName(target?.name ?? '');
            setVirtualIp(target?.virtualIp ?? '');
            setGroupsText(target?.groups.join(', ') ?? '');
            setSubmitted(false);
        }
    );

    const nameError = () => (name().trim() ? null : strings().validation.peerNameEmpty);
    const ipError = () => {
        const trimmed = virtualIp().trim();
        if (!trimmed) {
            return strings().validation.hostEmpty;
        }
        const err = trimmed.includes('/') ? validateIpv4Cidr(trimmed) : validateIp(trimmed);
        return formatValidationError(err, strings());
    };

    const handleSave = () => {
        setSubmitted(true);
        if (nameError() || ipError()) {
            return;
        }
        const groups = groupsText()
            .split(/[,\r\n]+/)
            .map(s => s.trim())
            .filter(Boolean);
        props.onSave(
            {
                name: name().trim(),
                virtualIp: virtualIp().trim(),
                groups
            },
            props.editing()?.uid
        );
        props.onClose();
    };

    return (
        <Dialog
            id="vpn-client-dialog"
            open={props.open}
            onClose={props.onClose}
            closeLabel={strings().page.close}
            title={props.editing() ? strings().advanced.editVpnClient : strings().advanced.addVpnClient}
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
                    id="vpn-client-name"
                    label={strings().advanced.vpnClientName}
                    value={name}
                    onInput={setName}
                    error={nameError}
                    showErrorAlways={submitted}
                    required
                    technical={false}
                />
                <TextField
                    id="vpn-client-ip"
                    label={strings().advanced.vpnClientVirtualIp}
                    placeholder="10.144.144.10/24"
                    value={virtualIp}
                    onInput={setVirtualIp}
                    error={ipError}
                    showErrorAlways={submitted}
                    required
                    monospace
                />
                <TextField
                    id="vpn-client-groups"
                    label={strings().advanced.vpnClientGroups}
                    value={groupsText}
                    onInput={setGroupsText}
                />
            </div>
        </Dialog>
    );
}
