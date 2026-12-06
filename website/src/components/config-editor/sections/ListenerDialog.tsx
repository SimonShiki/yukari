import { createEffect, createSignal } from 'solid-js';
import IconCodeLine from '~icons/ri/code-line';
import { formatValidationError } from '../../../config-editor/i18n/index';
import { NODE_PROTOCOLS, type ListenerEntry, type NodeProtocol } from '../../../config-editor/model/types';
import { validateHost, validatePort } from '../../../config-editor/model/validator';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Button } from '../../common/Button';
import { Dialog } from '../../common/Dialog';
import { Select } from '../../common/Select';
import { TextField } from '../../common/TextField';
import styles from './ListRow.module.css';

export interface ListenerDialogProps {
    open: () => boolean;
    editing: () => ListenerEntry | null;
    onClose: () => void;
    onSave: (uri: string, uid?: string) => void;
}

export interface ParsedListenerUri {
    protocol: NodeProtocol;
    host: string;
    port: string;
}

function parseListenerUri(uri: string): ParsedListenerUri {
    try {
        const parsed = new URL(uri);
        const scheme = parsed.protocol.slice(0, -1).toLowerCase();
        const protocol = (NODE_PROTOCOLS as readonly string[]).includes(scheme) ? (scheme as NodeProtocol) : 'tcp';
        const host =
            parsed.hostname.startsWith('[') && parsed.hostname.endsWith(']')
                ? parsed.hostname.slice(1, -1)
                : parsed.hostname;
        return {
            protocol,
            host: host || '0.0.0.0',
            port: parsed.port || '11010'
        };
    } catch {
        return { protocol: 'tcp', host: '0.0.0.0', port: '11010' };
    }
}

export function ListenerDialog(props: ListenerDialogProps) {
    const { strings } = useConfigEditor();
    const [protocol, setProtocol] = createSignal<NodeProtocol>('tcp');
    const [host, setHost] = createSignal('0.0.0.0');
    const [port, setPort] = createSignal('11010');
    const [submitted, setSubmitted] = createSignal(false);

    createEffect(
        () => ({ isOpen: props.open(), target: props.editing() }),
        ({ isOpen, target }) => {
            if (!isOpen) {
                return;
            }
            const parsed = target
                ? parseListenerUri(target.uri)
                : { protocol: 'tcp' as NodeProtocol, host: '0.0.0.0', port: '11010' };
            setProtocol(parsed.protocol);
            setHost(parsed.host);
            setPort(parsed.port);
            setSubmitted(false);
        }
    );

    const hostError = () => formatValidationError(validateHost(host()), strings());
    const portError = () => formatValidationError(validatePort(port(), strings().advanced.listenerPort), strings());

    const handleSave = () => {
        setSubmitted(true);
        if (hostError() || portError()) {
            return;
        }
        const trimmedHost = host().trim();
        const formattedHost =
            trimmedHost.includes(':') && !trimmedHost.startsWith('[') ? `[${trimmedHost}]` : trimmedHost;
        const uri = `${protocol()}://${formattedHost}:${Number.parseInt(port().trim(), 10)}`;
        props.onSave(uri, props.editing()?.uid);
        props.onClose();
    };

    return (
        <Dialog
            id="listener-dialog"
            open={props.open}
            onClose={props.onClose}
            closeLabel={strings().page.close}
            title={props.editing() ? strings().advanced.editListener : strings().advanced.addListener}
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
                <Select<NodeProtocol>
                    id="listener-dialog-protocol"
                    label={strings().advanced.listenerProtocol}
                    icon={<IconCodeLine />}
                    value={protocol}
                    options={NODE_PROTOCOLS.map(p => ({ value: p, label: p.toUpperCase() }))}
                    onChange={setProtocol}
                />
                <TextField
                    id="listener-dialog-host"
                    label={strings().advanced.listenerHost}
                    helper={strings().advanced.listenerHostHelper}
                    value={host}
                    onInput={setHost}
                    error={hostError}
                    showErrorAlways={submitted}
                    required
                    monospace
                />
                <TextField
                    id="listener-dialog-port"
                    label={strings().advanced.listenerPort}
                    helper={strings().advanced.listenerPortHelper}
                    inputMode="numeric"
                    value={port}
                    onInput={setPort}
                    error={portError}
                    showErrorAlways={submitted}
                    required
                    monospace
                />
            </div>
        </Dialog>
    );
}
