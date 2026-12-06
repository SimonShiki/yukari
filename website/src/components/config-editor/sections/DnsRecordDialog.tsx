import { createEffect, createSignal } from 'solid-js';
import IconPriceTag3Line from '~icons/ri/price-tag-3-line';
import { formatValidationError } from '../../../config-editor/i18n/index';
import { DNS_RECORD_TYPES, type DnsRecord, type DnsRecordType } from '../../../config-editor/model/types';
import {
    validateDnsRecordName,
    validateDnsRecordValue,
    validateDnsTtl
} from '../../../config-editor/model/validator';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Dialog } from '../../common/Dialog';
import { Select } from '../../common/Select';
import { TextField } from '../../common/TextField';
import styles from './ListRow.module.css';

export interface DnsRecordDialogProps {
    open: () => boolean;
    editing: () => DnsRecord | null;
    onClose: () => void;
    onSave: (record: Omit<DnsRecord, 'uid'>, uid?: string) => void;
}

function recordValueHint(type: DnsRecordType): string {
    switch (type) {
        case 'A':
            return '10.0.0.8';
        case 'AAAA':
            return 'fd00::8';
        case 'CNAME':
        case 'ANAME':
        case 'NS':
        case 'PTR':
            return 'host.example.test.';
        case 'MX':
            return '10 mail.example.test.';
        case 'SRV':
            return '10 5 5060 sip.example.test.';
        case 'TXT':
            return '"local records"';
        case 'CAA':
            return '0 issue "letsencrypt.org"';
        case 'HTTPS':
        case 'SVCB':
            return '1 . alpn="h2"';
        default:
            return 'value';
    }
}

export function DnsRecordDialog(props: DnsRecordDialogProps) {
    const { strings } = useConfigEditor();
    const [type, setType] = createSignal<DnsRecordType>('A');
    const [name, setName] = createSignal('');
    const [value, setValue] = createSignal('');
    const [ttl, setTtl] = createSignal('');
    const [submitted, setSubmitted] = createSignal(false);

    createEffect(
        () => ({ isOpen: props.open(), target: props.editing() }),
        ({ isOpen, target }) => {
            if (!isOpen) {
                return;
            }
            setType(target?.type ?? 'A');
            setName(target?.name ?? '');
            setValue(target?.value ?? '');
            setTtl(target?.ttl ?? '');
            setSubmitted(false);
        }
    );

    const nameError = () => formatValidationError(validateDnsRecordName(name()), strings());
    const valueError = () => formatValidationError(validateDnsRecordValue(value(), type()), strings());
    const ttlError = () => formatValidationError(validateDnsTtl(ttl(), strings().advanced.dnsTtl), strings());

    const handleSave = () => {
        setSubmitted(true);
        if (nameError() || valueError() || ttlError()) {
            return;
        }
        props.onSave(
            {
                type: type(),
                name: name().trim(),
                value: value().trim(),
                ttl: ttl().trim()
            },
            props.editing()?.uid
        );
        props.onClose();
    };

    return (
        <Dialog
            id="dns-record-dialog"
            open={props.open}
            onClose={props.onClose}
            closeLabel={strings().page.close}
            title={props.editing() ? strings().advanced.editDnsRecord : strings().advanced.addDnsRecord}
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
                <Select<DnsRecordType>
                    id="dns-record-dialog-type"
                    label={strings().advanced.dnsRecordType}
                    icon={<IconPriceTag3Line />}
                    value={type}
                    options={DNS_RECORD_TYPES.map(t => ({ value: t, label: t }))}
                    onChange={setType}
                />
                <TextField
                    id="dns-record-dialog-name"
                    label={strings().advanced.dnsRecordName}
                    helper={strings().advanced.dnsRecordNameHelper}
                    placeholder="nas"
                    value={name}
                    onInput={setName}
                    error={nameError}
                    showErrorAlways={submitted}
                    required
                    monospace
                />
                <TextField
                    id="dns-record-dialog-value"
                    label={strings().advanced.dnsRecordValue}
                    helper={strings().advanced.dnsRecordValueHelper}
                    placeholder={recordValueHint(type())}
                    value={value}
                    onInput={setValue}
                    error={valueError}
                    showErrorAlways={submitted}
                    required
                    monospace
                />
                <TextField
                    id="dns-record-dialog-ttl"
                    label={strings().advanced.dnsTtl}
                    helper={strings().advanced.dnsRecordTtlHelper}
                    placeholder="120"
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
