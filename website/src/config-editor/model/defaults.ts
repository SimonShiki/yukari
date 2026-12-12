import type { BuiltinSharedNode, EditorState, NetworkFlags, RuntimeLoggingConfig } from './types';

export const DEFAULT_DNS_DOMAIN = 'et.net.';
export const MAX_STATIC_DNS_ZONES = 16;
export const DEFAULT_WIREGUARD_LISTEN = '0.0.0.0:22022';

let uidCounter = 0;

export function nextUid(prefix = 'item') {
    uidCounter += 1;
    return `${prefix}-${uidCounter}`;
}

export const BUILTIN_SHARED_NODES: readonly BuiltinSharedNode[] = [
    {
        id: '225284.xyz',
        name: '海波 · Shanghai Telecom',
        url: 'tcp://225284.xyz:11010',
        tags: ['relay']
    },
    {
        id: '183.230.36.171',
        name: 'Just the Two of Us · Chongqing Mobile',
        url: 'tcp://183.230.36.171:11010',
        tags: ['relay']
    },
    {
        id: 'easytier.weiai.org.cn',
        name: '为爱唯爱 · Xiamen Telecom',
        url: 'tcp://easytier.weiai.org.cn:11010',
        tags: ['relay']
    },
    {
        id: 'et.chinokou.cn',
        name: 'ChinoKou · EdgeOne CDN',
        url: 'wss://et.chinokou.cn:443',
        tags: ['relay']
    },
    {
        id: 'et.basd1.de',
        name: '宇智波希 · Zaozhuang BGP',
        url: 'udp://et.basd1.de:11010',
        tags: ['relay']
    },
    {
        id: 'us01.225284.xyz',
        name: '海波 · US',
        url: 'udp://us01.225284.xyz:11010',
        tags: ['relay', 'overseas']
    }
];

export function createDefaultFlags(): NetworkFlags {
    return {
        defaultProtocol: 'tcp',
        deviceName: '',
        enableEncryption: true,
        enableIpv6: true,
        mtu: '1380',
        latencyFirst: false,
        enableExitNode: false,
        proxyForwardBySystem: false,
        noTun: false,
        useSmoltcp: false,
        relayNetworkWhitelist: '*',
        disableP2p: false,
        p2pOnly: false,
        lazyP2p: false,
        relayAllPeerRpc: false,
        disableTcpHolePunching: false,
        disableUdpHolePunching: false,
        multiThread: true,
        compressionAlgorithm: 'none',
        bindDevice: true,
        enableKcpProxy: false,
        disableKcpInput: false,
        disableRelayKcp: false,
        enableRelayForeignNetworkKcp: false,
        acceptDns: false,
        privateMode: false,
        enableQuicProxy: false,
        disableQuicInput: false,
        disableRelayQuic: false,
        enableRelayForeignNetworkQuic: false,
        foreignRelayBpsLimit: '',
        multiThreadCount: '2',
        encryptionAlgorithm: 'aes-gcm',
        disableSymmetricHolePunching: false,
        dnsZone: DEFAULT_DNS_DOMAIN,
        quicListenPort: '',
        needP2p: false,
        instanceReceiveBpsLimit: '',
        disableUpnp: false,
        disableRelayData: false,
        preferPeerRelay: false,
        enableUdpBroadcastRelay: false,
        socketMark: '',
        enableUdpFec: false,
        enableUdpFecKcp: false,
        enableUdpFecQuic: false
    };
}

export function createDefaultRuntime(): RuntimeLoggingConfig {
    return {
        rpcPortal: '',
        consoleLogLevel: '',
        fileLogLevel: '',
        fileLogDir: '',
        fileLogFile: ''
    };
}

export function createDefaultEditorState(): EditorState {
    return {
        networkName: 'youkai-boundaries',
        networkSecret: '',
        hostname: '',
        netNamespace: '',
        dhcp: true,
        dhcpIpv4Cidr: '',
        ipv4: '',
        dhcpv6: false,
        dhcpIpv6Cidr: '',
        ipv6: '',
        ipv6PublicAddressAuto: false,
        ipv6PublicAddressProvider: false,
        ipv6PublicAddressPrefix: '',
        peers: [],
        listeners: [],
        mappedListeners: [],
        proxyNetworks: [],
        routesText: '',
        exitNodesText: '',
        portForwardsText: '',
        portForwardComments: [],
        socks5Proxy: '',
        tcpWhitelistText: '',
        udpWhitelistText: '',
        stunServersText: '',
        tcpStunServersText: '',
        stunServersV6Text: '',
        credentialFile: '',
        managedCredentials: [],
        vpnPortal: {
            configured: false,
            enabled: false,
            wireguardListen: '',
            wireguardPrivateKey: '',
            clients: []
        },
        secureMode: {
            configured: false,
            enabled: false,
            localPrivateKey: '',
            localPublicKey: ''
        },
        dns: {
            domain: DEFAULT_DNS_DOMAIN,
            zones: []
        },
        aclTomlText: '',
        flags: createDefaultFlags(),
        runtime: createDefaultRuntime(),
        additionalFlags: {},
        additionalConfiguration: {}
    };
}
