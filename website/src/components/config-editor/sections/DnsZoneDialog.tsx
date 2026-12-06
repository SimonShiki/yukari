import { createEffect, createSignal } from 'solid-js';
import { formatValidationError } from '../../../config-editor/i18n/index';
import type { DnsZone, DnsZoneInput } from '../../../config-editor/model/types';
import { validateDnsOrigin, validateDnsTtl } from '../../../config-editor/model/validator';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Dialog } from '../../common/Dialog';
import { TextField } from '../../common/TextField';
import styles from './ListRow.module.css';

export interface DnsZoneDialogProps {
    open: () => boolean;
    editing: () => DnsZone | null;
    existingOrigins: () => string[];
    onClose: () => void;
    onSave: (zone: DnsZoneInput, uid?: string) => void;
}

export function DnsZoneDialog(props: DnsZoneDialogProps) {
    const { strings } = useConfigEditor();
    const [origin, setOrigin] = createSignal('');
    const [ttl, setTtl] = createSignal('');
    const [submitted, setSubmitted] = createSignal(false);

    createEffect(
        () => ({ isOpen: props.open(), target: props.editing() }),
        ({ isOpen, target }) => {
            if (!isOpen) {
                return;
            }
            setOrigin(target?.origin ?? '');
            setTtl(target?.ttl ?? '');
            setSubmitted(false);
        }
    );

    const originError = () => {
        const current = props.editing()?.origin;
        const filtered = props.existingOrigins().filter(o => o !== current);
        return formatValidationError(validateDnsOrigin(origin(), filtered), strings());
    };

    const ttlError = () => formatValidationError(validateDnsTtl(ttl(), strings().advanced.dnsTtl), strings());

    const handleSave = () => {
        setSubmitted(true);
        if (originError() || ttlError()) {
            return;
        }
        props.onSave({ origin: origin().trim(), ttl: ttl().trim() }, props.editing()?.uid);
        props.onClose();
    };

    return (
        <Dialog
            id="dns-zone-dialog"
            open={props.open}
            onClose={props.onClose}
            closeLabel={strings().page.close}
            title={props.editing() ? strings().advanced.editDnsZone : strings().advanced.addDnsZone}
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
                    id="dns-zone-dialog-origin"
                    label={strings().advanced.dnsZoneOrigin}
                    helper={strings().advanced.dnsZoneOriginHelper}
                    placeholder="example.test."
                    value={origin}
                    onInput={setOrigin}
                    error={originError}
                    showErrorAlways={submitted}
                    required
                    monospace
                />
                <TextField
                    id="dns-zone-dialog-ttl"
                    label={strings().advanced.dnsTtl}
                    helper={strings().advanced.dnsZoneTtlHelper}
                    placeholder="60"
                    inputMode="numeric"
                    value={ttl}
                    onInput={setTtl}
                    error={ttlError}
                    showErrorAlways={submitted}
                    monospace
                />
            </div>
        </Dialog>
    );
}
