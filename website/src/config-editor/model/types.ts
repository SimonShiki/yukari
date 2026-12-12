export const NODE_PROTOCOLS = ['tcp', 'udp', 'ws', 'wss', 'quic', 'wg'] as const;
export type NodeProtocol = (typeof NODE_PROTOCOLS)[number];

export const COMPRESSION_ALGORITHMS = ['none', 'zstd', 'lzo'] as const;
export type CompressionAlgorithm = (typeof COMPRESSION_ALGORITHMS)[number];

export const ENCRYPTION_ALGORITHMS = ['aes-gcm', 'aes-256-gcm', 'chacha20', 'xor'] as const;
export type EncryptionAlgorithm = (typeof ENCRYPTION_ALGORITHMS)[number];

export const DNS_RECORD_TYPES = [
    'A',
    'AAAA',
    'ANAME',
    'CAA',
    'CERT',
    'CNAME',
    'CSYNC',
    'HINFO',
    'HTTPS',
    'MX',
    'NAPTR',
    'NS',
    'OPENPGPKEY',
    'PTR',
    'SOA',
    'SRV',
    'SSHFP',
    'SVCB',
    'TLSA',
    'TXT'
] as const;
export type DnsRecordType = (typeof DNS_RECORD_TYPES)[number];

export const LOG_LEVELS = ['', 'trace', 'debug', 'info', 'warn', 'error', 'off'] as const;
export type LogLevel = (typeof LOG_LEVELS)[number];

export interface PeerNode {
    uid: string;
    name: string;
    url: string;
    publicKey: string;
}

export interface ListenerEntry {
    uid: string;
    uri: string;
}

export interface ProxyNetwork {
    uid: string;
    cidr: string;
    mappedCidr: string;
    allow: string[];
}

export interface PortForward {
    protocol: 'tcp' | 'udp';
    bindAddress: string;
    destinationAddress: string;
    comment?: string;
}

export interface VpnPortalClient {
    uid: string;
    name: string;
    virtualIp: string;
    groups: string[];
}

export interface VpnPortal {
    configured: boolean;
    enabled: boolean;
    wireguardListen: string;
    wireguardPrivateKey: string;
    clients: VpnPortalClient[];
}

export interface SecureMode {
    configured: boolean;
    enabled: boolean;
    localPrivateKey: string;
    localPublicKey: string;
}

export interface ManagedCredential {
    uid: string;
    id: string;
    secret: string;
    expiryUnix: string;
    groups: string[];
    allowRelay: boolean;
    allowedProxyCidrs: string[];
    reusable: boolean;
}

export interface DnsRecord {
    uid: string;
    name: string;
    type: DnsRecordType;
    value: string;
    ttl: string;
}

export interface DnsZone {
    uid: string;
    origin: string;
    ttl: string;
    records: DnsRecord[];
}

export interface DnsZoneInput {
    origin: string;
    ttl: string;
}

export interface DnsConfig {
    domain: string;
    zones: DnsZone[];
}

export interface NetworkFlags {
    defaultProtocol: NodeProtocol;
    deviceName: string;
    enableEncryption: boolean;
    enableIpv6: boolean;
    mtu: string;
    latencyFirst: boolean;
    enableExitNode: boolean;
    proxyForwardBySystem: boolean;
    noTun: boolean;
    useSmoltcp: boolean;
    relayNetworkWhitelist: string;
    disableP2p: boolean;
    p2pOnly: boolean;
    lazyP2p: boolean;
    relayAllPeerRpc: boolean;
    disableTcpHolePunching: boolean;
    disableUdpHolePunching: boolean;
    multiThread: boolean;
    compressionAlgorithm: CompressionAlgorithm;
    bindDevice: boolean;
    enableKcpProxy: boolean;
    disableKcpInput: boolean;
    disableRelayKcp: boolean;
    enableRelayForeignNetworkKcp: boolean;
    acceptDns: boolean;
    privateMode: boolean;
    enableQuicProxy: boolean;
    disableQuicInput: boolean;
    disableRelayQuic: boolean;
    enableRelayForeignNetworkQuic: boolean;
    foreignRelayBpsLimit: string;
    multiThreadCount: string;
    encryptionAlgorithm: EncryptionAlgorithm;
    disableSymmetricHolePunching: boolean;
    dnsZone: string;
    quicListenPort: string;
    needP2p: boolean;
    instanceReceiveBpsLimit: string;
    disableUpnp: boolean;
    disableRelayData: boolean;
    preferPeerRelay: boolean;
    enableUdpBroadcastRelay: boolean;
    socketMark: string;
    enableUdpFec: boolean;
    enableUdpFecKcp: boolean;
    enableUdpFecQuic: boolean;
}

export interface RuntimeLoggingConfig {
    rpcPortal: string;
    consoleLogLevel: LogLevel;
    fileLogLevel: LogLevel;
    fileLogDir: string;
    fileLogFile: string;
}

export interface EditorState {
    networkName: string;
    networkSecret: string;
    hostname: string;
    netNamespace: string;
    dhcp: boolean;
    dhcpIpv4Cidr: string;
    ipv4: string;
    dhcpv6: boolean;
    dhcpIpv6Cidr: string;
    ipv6: string;
    ipv6PublicAddressAuto: boolean;
    ipv6PublicAddressProvider: boolean;
    ipv6PublicAddressPrefix: string;
    peers: PeerNode[];
    listeners: ListenerEntry[];
    mappedListeners: ListenerEntry[];
    proxyNetworks: ProxyNetwork[];
    routesText: string;
    exitNodesText: string;
    portForwardsText: string;
    portForwardComments: PortForward[];
    socks5Proxy: string;
    tcpWhitelistText: string;
    udpWhitelistText: string;
    stunServersText: string;
    tcpStunServersText: string;
    stunServersV6Text: string;
    credentialFile: string;
    managedCredentials: ManagedCredential[];
    vpnPortal: VpnPortal;
    secureMode: SecureMode;
    dns: DnsConfig;
    aclTomlText: string;
    flags: NetworkFlags;
    runtime: RuntimeLoggingConfig;
    additionalFlags: Record<string, unknown>;
    additionalConfiguration: Record<string, unknown>;
}

export interface BuiltinSharedNode {
    id: string;
    name: string;
    url: string;
    tags: readonly ('relay' | 'overseas')[];
}

export type ValidationMessageKey =
    | 'networkEmpty'
    | 'hostnameLength'
    | 'ipv4Cidr'
    | 'ipv6Cidr'
    | 'ipv4Network'
    | 'ipv6Network'
    | 'dhcpIpv4Cidr'
    | 'dhcpIpv6Cidr'
    | 'range'
    | 'hostEmpty'
    | 'host'
    | 'dns'
    | 'dnsOriginEmpty'
    | 'dnsOriginExists'
    | 'dnsZoneLimit'
    | 'dnsRecordNameEmpty'
    | 'dnsRecordName'
    | 'dnsRecordValueEmpty'
    | 'dnsRecordIpv4'
    | 'dnsRecordIpv6'
    | 'nodeUrl'
    | 'socks5'
    | 'stun'
    | 'ip'
    | 'mappedNetwork'
    | 'socket'
    | 'portForward'
    | 'portRange'
    | 'privateKey'
    | 'aclToml'
    | 'peerNameEmpty'
    | 'peerNameExists'
    | 'integer';

export interface ValidationError {
    key: ValidationMessageKey;
    params?: Record<string, string>;
}
