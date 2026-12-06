import { createEffect, createSignal } from 'solid-js';
import { formatValidationError } from '../../../config-editor/i18n/index';
import type { ProxyNetwork } from '../../../config-editor/model/types';
import { validateProxyNetwork } from '../../../config-editor/model/validator';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Dialog } from '../../common/Dialog';
import { TextField } from '../../common/TextField';
import styles from './ListRow.module.css';

export interface ProxyNetworkDialogProps {
    open: () => boolean;
    editing: () => ProxyNetwork | null;
    onClose: () => void;
    onSave: (proxy: Omit<ProxyNetwork, 'uid'>, uid?: string) => void;
}

export function ProxyNetworkDialog(props: ProxyNetworkDialogProps) {
    const { strings } = useConfigEditor();
    const [cidr, setCidr] = createSignal('');
    const [mappedCidr, setMappedCidr] = createSignal('');
    const [allowText, setAllowText] = createSignal('');
    const [submitted, setSubmitted] = createSignal(false);

    createEffect(
        () => ({ isOpen: props.open(), target: props.editing() }),
        ({ isOpen, target }) => {
            if (!isOpen) {
                return;
            }
            setCidr(target?.cidr ?? '');
            setMappedCidr(target?.mappedCidr ?? '');
            setAllowText(target?.allow.join(', ') ?? '');
            setSubmitted(false);
        }
    );

    const combinedError = () => {
        const c = cidr().trim();
        const m = mappedCidr().trim();
        const line = m ? `${c}->${m}` : c;
        return formatValidationError(validateProxyNetwork(line), strings());
    };

    const handleSave = () => {
        setSubmitted(true);
        if (combinedError()) {
            return;
        }
        const allow = allowText()
            .split(/[,\r\n]+/)
            .map(s => s.trim())
            .filter(Boolean);
        props.onSave(
            {
                cidr: cidr().trim(),
                mappedCidr: mappedCidr().trim(),
                allow
            },
            props.editing()?.uid
        );
        props.onClose();
    };

    return (
        <Dialog
            id="proxy-network-dialog"
            open={props.open}
            onClose={props.onClose}
            closeLabel={strings().page.close}
            title={props.editing() ? strings().advanced.editSubnetProxy : strings().advanced.addSubnetProxy}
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
                    id="proxy-dialog-cidr"
                    label={strings().advanced.proxyCidr}
                    placeholder="192.168.1.0/24"
                    value={cidr}
                    onInput={setCidr}
                    error={combinedError}
                    showErrorAlways={submitted}
                    required
                    monospace
                />
                <TextField
                    id="proxy-dialog-mapped"
                    label={strings().advanced.proxyMappedCidr}
                    placeholder="10.1.1.0/24"
                    value={mappedCidr}
                    onInput={setMappedCidr}
                    monospace
                />
                <TextField
                    id="proxy-dialog-allow"
                    label={strings().advanced.proxyAllowGroups}
                    helper={strings().advanced.proxyAllowGroupsHelper}
                    value={allowText}
                    onInput={setAllowText}
                />
            </div>
        </Dialog>
    );
}
