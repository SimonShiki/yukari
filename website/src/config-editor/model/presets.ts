import { deriveX25519PublicKey, generatePrivateKey, generateSecretKey } from './crypto';
import { BUILTIN_SHARED_NODES, createDefaultEditorState, nextUid } from './defaults';
import type { EditorState } from './types';

export type PresetId =
    | 'home-device'
    | 'shared-node'
    | 'lan-gateway'
    | 'low-latency'
    | 'high-bandwidth'
    | 'high-security';

export type OptimizerId = 'opt-latency' | 'opt-bandwidth' | 'opt-security' | 'opt-private-relay';

export interface PresetDefinition {
    id: PresetId;
    apply: (draft: EditorState, preserveIdentity: boolean) => void;
}

export interface OptimizerDefinition {
    id: OptimizerId;
    apply: (draft: EditorState) => void;
}

function resetNonIdentityFields(draft: EditorState, preserveIdentity: boolean) {
    const fresh = createDefaultEditorState();
    const keptName = draft.networkName;
    const keptSecret = draft.networkSecret;
    const keptHostname = draft.hostname;
    const keptPeers = draft.peers;

    Object.assign(draft, fresh);

    if (preserveIdentity) {
        draft.networkName = keptName;
        draft.networkSecret = keptSecret;
        draft.hostname = keptHostname;
        draft.peers = keptPeers;
    }
}

export const PRESET_DEFINITIONS: readonly PresetDefinition[] = [
    {
        id: 'home-device',
        apply: (draft, preserveIdentity) => {
            resetNonIdentityFields(draft, preserveIdentity);
            draft.dhcp = true;
            draft.flags.enableEncryption = true;
            draft.flags.encryptionAlgorithm = 'aes-gcm';
            draft.flags.multiThread = true;
            draft.flags.multiThreadCount = '2';
            draft.flags.bindDevice = true;
            if (!preserveIdentity || draft.peers.length === 0) {
                draft.peers = [
                    {
                        uid: nextUid('peer'),
                        name: BUILTIN_SHARED_NODES[0].name,
                        url: BUILTIN_SHARED_NODES[0].url,
                        publicKey: ''
                    },
                    {
                        uid: nextUid('peer'),
                        name: BUILTIN_SHARED_NODES[3].name,
                        url: BUILTIN_SHARED_NODES[3].url,
                        publicKey: ''
                    }
                ];
            }
        }
    },
    {
        id: 'shared-node',
        apply: (draft, preserveIdentity) => {
            resetNonIdentityFields(draft, preserveIdentity);
            draft.listeners = [
                { uid: nextUid('listener'), uri: 'tcp://0.0.0.0:11010' },
                { uid: nextUid('listener'), uri: 'udp://0.0.0.0:11010' }
            ];
            draft.flags.multiThread = true;
            draft.flags.multiThreadCount = '4';
            draft.flags.relayNetworkWhitelist = '*';
            draft.flags.relayAllPeerRpc = true;
            draft.flags.foreignRelayBpsLimit = '10485760';
            draft.flags.disableRelayKcp = true;
            draft.flags.disableRelayQuic = true;

            const priv = generatePrivateKey();
            draft.secureMode = {
                configured: true,
                enabled: true,
                localPrivateKey: priv,
                localPublicKey: deriveX25519PublicKey(priv)
            };
        }
    },
    {
        id: 'lan-gateway',
        apply: (draft, preserveIdentity) => {
            resetNonIdentityFields(draft, preserveIdentity);
            draft.dhcp = false;
            draft.ipv4 = '10.144.144.1/24';
            draft.listeners = [
                { uid: nextUid('listener'), uri: 'tcp://0.0.0.0:11010' },
                { uid: nextUid('listener'), uri: 'udp://0.0.0.0:11010' }
            ];
            draft.proxyNetworks = [
                {
                    uid: nextUid('proxy'),
                    cidr: '192.168.1.0/24',
                    mappedCidr: '',
                    allow: []
                }
            ];
            draft.flags.enableExitNode = true;
            draft.flags.acceptDns = true;
            draft.flags.enableUdpBroadcastRelay = true;
            draft.flags.multiThread = true;
        }
    },
    {
        id: 'low-latency',
        apply: (draft, preserveIdentity) => {
            resetNonIdentityFields(draft, preserveIdentity);
            draft.dhcp = true;
            draft.flags.latencyFirst = true;
            draft.flags.defaultProtocol = 'udp';
            draft.flags.enableKcpProxy = true;
            draft.flags.enableUdpFec = true;
            draft.flags.enableUdpFecKcp = true;
            draft.flags.compressionAlgorithm = 'none';
            draft.flags.multiThread = true;
            draft.flags.enableUdpBroadcastRelay = true;
        }
    },
    {
        id: 'high-bandwidth',
        apply: (draft, preserveIdentity) => {
            resetNonIdentityFields(draft, preserveIdentity);
            draft.dhcp = true;
            draft.flags.defaultProtocol = 'tcp';
            draft.flags.multiThread = true;
            draft.flags.multiThreadCount = '4';
            draft.flags.compressionAlgorithm = 'zstd';
            draft.flags.mtu = '1420';
            draft.flags.enableQuicProxy = true;
            draft.flags.latencyFirst = false;
        }
    },
    {
        id: 'high-security',
        apply: (draft, preserveIdentity) => {
            resetNonIdentityFields(draft, preserveIdentity);
            if (!preserveIdentity || !draft.networkSecret) {
                draft.networkSecret = generateSecretKey(32);
            }
            if (!preserveIdentity) {
                draft.peers = [];
            }
            draft.flags.enableEncryption = true;
            draft.flags.encryptionAlgorithm = 'aes-256-gcm';
            draft.flags.privateMode = true;
            draft.flags.relayNetworkWhitelist = '';
            draft.flags.disableRelayData = true;

            const priv = generatePrivateKey();
            draft.secureMode = {
                configured: true,
                enabled: true,
                localPrivateKey: priv,
                localPublicKey: deriveX25519PublicKey(priv)
            };
        }
    }
];

export const OPTIMIZER_DEFINITIONS: readonly OptimizerDefinition[] = [
    {
        id: 'opt-latency',
        apply: draft => {
            draft.flags.latencyFirst = true;
            draft.flags.defaultProtocol = 'udp';
            draft.flags.enableKcpProxy = true;
            draft.flags.enableUdpFec = true;
            draft.flags.enableUdpFecKcp = true;
            draft.flags.compressionAlgorithm = 'none';
        }
    },
    {
        id: 'opt-bandwidth',
        apply: draft => {
            draft.flags.multiThread = true;
            draft.flags.multiThreadCount = '4';
            draft.flags.compressionAlgorithm = 'zstd';
            draft.flags.mtu = '1420';
            draft.flags.enableQuicProxy = true;
        }
    },
    {
        id: 'opt-security',
        apply: draft => {
            draft.flags.enableEncryption = true;
            draft.flags.encryptionAlgorithm = 'aes-256-gcm';
            draft.flags.privateMode = true;
            if (!draft.networkSecret) {
                draft.networkSecret = generateSecretKey(32);
            }
            if (draft.secureMode.localPrivateKey) {
                try {
                    draft.secureMode.localPublicKey = deriveX25519PublicKey(draft.secureMode.localPrivateKey);
                } catch {
                    const priv = generatePrivateKey();
                    draft.secureMode.localPrivateKey = priv;
                    draft.secureMode.localPublicKey = deriveX25519PublicKey(priv);
                }
            } else {
                const priv = generatePrivateKey();
                draft.secureMode.localPrivateKey = priv;
                draft.secureMode.localPublicKey = deriveX25519PublicKey(priv);
            }
            draft.secureMode.configured = true;
            draft.secureMode.enabled = true;
        }
    },
    {
        id: 'opt-private-relay',
        apply: draft => {
            draft.flags.privateMode = true;
            draft.flags.relayNetworkWhitelist = '';
            draft.flags.disableRelayData = true;
        }
    }
];
