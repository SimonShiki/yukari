import IconComputerLine from '~icons/ri/computer-line';
import IconEqualizerLine from '~icons/ri/equalizer-line';
import IconLockLine from '~icons/ri/lock-line';
import IconSettings3Line from '~icons/ri/settings-3-line';
import {
    COMPRESSION_ALGORITHMS,
    ENCRYPTION_ALGORITHMS,
    NODE_PROTOCOLS,
    type CompressionAlgorithm,
    type EncryptionAlgorithm,
    type NodeProtocol
} from '../../../config-editor/model/types';
import { useConfigEditor } from '../../../config-editor/store/context';
import { Section } from '../../common/Section';
import { Select } from '../../common/Select';
import { Switch } from '../../common/Switch';
import { TextField } from '../../common/TextField';

export function TuningSection() {
    const { controller, strings } = useConfigEditor();
    const { state, setState, errors, showAllErrors } = controller;

    const encryptionLabel = (algo: EncryptionAlgorithm) => {
        switch (algo) {
            case 'xor':
                return strings().advanced.xorInsecure;
            case 'aes-gcm':
                return 'AES-128-GCM';
            case 'aes-256-gcm':
                return 'AES-256-GCM';
            case 'chacha20':
                return 'ChaCha20-Poly1305';
        }
    };

    const compressionLabel = (algo: CompressionAlgorithm) => {
        switch (algo) {
            case 'none':
                return strings().advanced.compressionNone;
            case 'zstd':
                return 'Zstandard';
            case 'lzo':
                return 'LZO';
        }
    };

    return (
        <Section
            sectionId="sec-tuning"
            title={strings().advanced.tuningTitle}
            description={strings().advanced.tuningDescription}
            icon={<IconEqualizerLine />}
            collapsible
        >
            <Select<NodeProtocol>
                id="et-default-protocol"
                label={strings().advanced.defaultProtocol}
                helper={strings().advanced.defaultProtocolHelper}
                icon={<IconSettings3Line />}
                value={() => state.flags.defaultProtocol}
                options={NODE_PROTOCOLS.map(p => ({ value: p, label: p.toUpperCase() }))}
                onChange={val =>
                    setState(draft => {
                        draft.flags.defaultProtocol = val;
                    })
                }
            />
            <Select<EncryptionAlgorithm>
                id="et-encryption-algorithm"
                label={strings().advanced.encryptionAlgorithm}
                helper={strings().advanced.encryptionAlgorithmHelper}
                icon={<IconLockLine />}
                value={() => state.flags.encryptionAlgorithm}
                options={ENCRYPTION_ALGORITHMS.map(a => ({ value: a, label: encryptionLabel(a) }))}
                onChange={val =>
                    setState(draft => {
                        draft.flags.encryptionAlgorithm = val;
                    })
                }
            />
            <Select<CompressionAlgorithm>
                id="et-compression-algorithm"
                label={strings().advanced.compression}
                helper={strings().advanced.compressionHelper}
                icon={<IconSettings3Line />}
                value={() => state.flags.compressionAlgorithm}
                options={COMPRESSION_ALGORITHMS.map(a => ({ value: a, label: compressionLabel(a) }))}
                onChange={val =>
                    setState(draft => {
                        draft.flags.compressionAlgorithm = val;
                    })
                }
            />
            <TextField
                id="et-thread-count"
                label={strings().advanced.threadCount}
                helper={strings().advanced.threadCountHelper}
                inputMode="numeric"
                value={() => state.flags.multiThreadCount}
                onInput={val =>
                    setState(draft => {
                        draft.flags.multiThreadCount = val;
                    })
                }
                error={errors.threadCount}
                showErrorAlways={showAllErrors}
                monospace
            />
            <TextField
                id="et-quic-listen-port"
                label={strings().advanced.quicListenPort}
                helper={strings().advanced.quicListenPortHelper}
                inputMode="numeric"
                value={() => state.flags.quicListenPort}
                onInput={val =>
                    setState(draft => {
                        draft.flags.quicListenPort = val;
                    })
                }
                error={errors.quicListenPort}
                showErrorAlways={showAllErrors}
                monospace
            />
            <TextField
                id="et-receive-limit"
                label={strings().advanced.receiveLimit}
                helper={strings().advanced.receiveLimitHelper}
                inputMode="numeric"
                value={() => state.flags.instanceReceiveBpsLimit}
                onInput={val =>
                    setState(draft => {
                        draft.flags.instanceReceiveBpsLimit = val;
                    })
                }
                error={errors.receiveLimit}
                showErrorAlways={showAllErrors}
                monospace
            />
            <Switch
                id="et-use-smoltcp"
                icon={<IconComputerLine />}
                title={strings().advanced.useSmoltcp}
                subtitle={() => strings().advanced.useSmoltcpSubtitle}
                checked={() => state.flags.useSmoltcp}
                onChange={checked =>
                    setState(draft => {
                        draft.flags.useSmoltcp = checked;
                    })
                }
            />
            <TextField
                id="et-socket-mark"
                label={strings().advanced.socketMark}
                helper={strings().advanced.socketMarkHelper}
                inputMode="numeric"
                value={() => state.flags.socketMark}
                onInput={val =>
                    setState(draft => {
                        draft.flags.socketMark = val;
                    })
                }
                error={errors.socketMark}
                showErrorAlways={showAllErrors}
                monospace
            />
        </Section>
    );
}
