import { parse as parseToml, stringify as stringifyToml } from 'smol-toml';
import { deriveX25519PublicKey } from './crypto';
import { createDefaultEditorState, DEFAULT_DNS_DOMAIN, nextUid } from './defaults';
import { formatPortForward, isDefaultDnsDomain, isValidNodeUrl, parsePortForward, splitLines } from './lineFormats';
import {
    DNS_RECORD_TYPES,
    LOG_LEVELS,
    NODE_PROTOCOLS,
    type PortForward,
    type CompressionAlgorithm,
    type DnsConfig,
    type DnsRecord,
    type DnsRecordType,
    type DnsZone,
    type EditorState,
    type EncryptionAlgorithm,
    type LogLevel,
    type ManagedCredential,
    type NetworkFlags,
    type NodeProtocol,
    type PeerNode,
    type ProxyNetwork,
    type VpnPortalClient
} from './types';

class TrackingMap {
    readonly #source: Record<string, unknown>;
    readonly #read = new Set<string>();

    constructor(source: Record<string, unknown>) {
        this.#source = source;
    }

    get(key: string): unknown {
        this.#read.add(key);
        return this.#source[key];
    }

    unread(): Record<string, unknown> {
        const out: Record<string, unknown> = {};
        for (const [key, value] of Object.entries(this.#source)) {
            if (!this.#read.has(key)) {
                out[key] = value;
            }
        }
        return out;
    }
}

function isPlainObject(value: unknown): value is Record<string, unknown> {
    return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function asString(value: unknown): string {
    if (typeof value === 'string') {
        return value;
    }
    if (typeof value === 'number' || typeof value === 'boolean') {
        return String(value);
    }
    return '';
}

function asStringArray(value: unknown): string[] {
    return Array.isArray(value) ? value.map(item => asString(item)) : [];
}

function asOptionalIntString(value: unknown): string {
    if (typeof value === 'number' && Number.isFinite(value)) {
        return String(Math.trunc(value));
    }
    if (typeof value === 'string' && /^-?\d+$/.test(value.trim())) {
        return value.trim();
    }
    return '';
}

function parseNodeProtocol(value: unknown): NodeProtocol {
    if (typeof value === 'string') {
        const lower = value.toLowerCase();
        if ((NODE_PROTOCOLS as readonly string[]).includes(lower)) {
            return lower as NodeProtocol;
        }
    }
    return 'tcp';
}

function parseCompressionAlgorithm(value: unknown): CompressionAlgorithm {
    if (typeof value !== 'string') {
        return 'none';
    }
    switch (value.toLowerCase()) {
        case 'zstd':
            return 'zstd';
        case 'lzo':
            return 'lzo';
        default:
            return 'none';
    }
}

function parseEncryptionAlgorithm(value: unknown): EncryptionAlgorithm {
    if (value === undefined || value === null) {
        return 'aes-gcm';
    }
    if (typeof value !== 'string') {
        throw new Error('encryption_algorithm must be a string');
    }
    switch (value.toLowerCase()) {
        case 'aes-gcm':
        case 'openssl-aes-gcm':
            return 'aes-gcm';
        case 'aes-256-gcm':
        case 'openssl-aes-256-gcm':
            return 'aes-256-gcm';
        case 'chacha20':
        case 'chacha20-poly1305':
        case 'openssl-chacha20':
            return 'chacha20';
        case 'xor':
            return 'xor';
        default:
            throw new Error(`Unsupported encryption_algorithm: ${value}`);
    }
}

function parseDnsRecordType(value: string): DnsRecordType | null {
    const upper = value.trim().toUpperCase();
    return (DNS_RECORD_TYPES as readonly string[]).includes(upper) ? (upper as DnsRecordType) : null;
}

function parseDnsTtl(value: unknown): string {
    if (value === undefined || value === null) {
        return '';
    }
    if (typeof value !== 'number' || !Number.isInteger(value) || value < 0 || value > 2147483647) {
        throw new Error('DNS TTL must be an integer from 0 to 2147483647');
    }
    return String(value);
}

function parseDns(rawDns: unknown): DnsConfig {
    if (!isPlainObject(rawDns)) {
        throw new Error('dns must be a table');
    }
    const data = new TrackingMap(rawDns);
    const rawDomain = data.get('domain');
    if (rawDomain !== undefined && typeof rawDomain !== 'string') {
        throw new Error('dns.domain must be a string');
    }
    const domain = typeof rawDomain === 'string' && rawDomain.trim() ? rawDomain.trim() : DEFAULT_DNS_DOMAIN;

    const rawZones = data.get('zone');
    if (rawZones !== undefined && !Array.isArray(rawZones)) {
        throw new Error('dns.zone must be an array of tables');
    }

    const zones: DnsZone[] = [];
    if (Array.isArray(rawZones)) {
        for (const entry of rawZones) {
            if (!isPlainObject(entry)) {
                throw new Error('DNS zone entry must be a table');
            }
            const zone = new TrackingMap(entry);
            const origin = typeof zone.get('origin') === 'string' ? (zone.get('origin') as string).trim() : '';
            if (!origin) {
                throw new Error('DNS zone origin cannot be empty');
            }
            const ttl = parseDnsTtl(zone.get('ttl'));
            const rawRecords = zone.get('records');
            if (rawRecords !== undefined && !Array.isArray(rawRecords)) {
                throw new Error('DNS records must be an array');
            }
            const records: DnsRecord[] = [];
            if (Array.isArray(rawRecords)) {
                for (const rawRecord of rawRecords) {
                    if (!isPlainObject(rawRecord)) {
                        throw new Error('DNS record entry must be a table');
                    }
                    const record = new TrackingMap(rawRecord);
                    const name = typeof record.get('name') === 'string' ? (record.get('name') as string).trim() : '';
                    const value = asString(record.get('value'));
                    const typeText = asString(record.get('type'));
                    const type = parseDnsRecordType(typeText);
                    if (!name || !value.trim() || !type) {
                        throw new Error('Invalid DNS record entry');
                    }
                    const recordTtl = parseDnsTtl(record.get('ttl'));
                    const unreadRecord = Object.keys(record.unread());
                    if (unreadRecord.length > 0) {
                        throw new Error(`Unknown DNS record keys: ${unreadRecord.join(', ')}`);
                    }
                    records.push({ uid: nextUid('dnsrec'), name, type, value, ttl: recordTtl });
                }
            }
            const unreadZone = Object.keys(zone.unread());
            if (unreadZone.length > 0) {
                throw new Error(`Unknown DNS zone keys: ${unreadZone.join(', ')}`);
            }
            zones.push({ uid: nextUid('dnszone'), origin, ttl, records });
        }
    }

    const unreadDns = Object.keys(data.unread());
    if (unreadDns.length > 0) {
        throw new Error(`Unknown DNS keys: ${unreadDns.join(', ')}`);
    }

    return { domain, zones };
}

export interface ParsedFlagsResult {
    flags: NetworkFlags;
    additionalFlags: Record<string, unknown>;
}

export interface ParsedTomlResult {
    state: EditorState;
    unknownKeyCount: number;
}

function parseFlags(rawFlags: Record<string, unknown>): ParsedFlagsResult {
    const data = new TrackingMap(rawFlags);
    const defaults = createDefaultEditorState().flags;

    const flags: NetworkFlags = {
        defaultProtocol: parseNodeProtocol(data.get('default_protocol')),
        deviceName: typeof data.get('dev_name') === 'string' ? (data.get('dev_name') as string) : defaults.deviceName,
        enableEncryption:
            typeof data.get('enable_encryption') === 'boolean'
                ? (data.get('enable_encryption') as boolean)
                : defaults.enableEncryption,
        enableIpv6:
            typeof data.get('enable_ipv6') === 'boolean' ? (data.get('enable_ipv6') as boolean) : defaults.enableIpv6,
        mtu: asOptionalIntString(data.get('mtu')) || defaults.mtu,
        latencyFirst:
            typeof data.get('latency_first') === 'boolean'
                ? (data.get('latency_first') as boolean)
                : defaults.latencyFirst,
        enableExitNode:
            typeof data.get('enable_exit_node') === 'boolean'
                ? (data.get('enable_exit_node') as boolean)
                : defaults.enableExitNode,
        proxyForwardBySystem:
            typeof data.get('proxy_forward_by_system') === 'boolean'
                ? (data.get('proxy_forward_by_system') as boolean)
                : defaults.proxyForwardBySystem,
        noTun: typeof data.get('no_tun') === 'boolean' ? (data.get('no_tun') as boolean) : defaults.noTun,
        useSmoltcp:
            typeof data.get('use_smoltcp') === 'boolean' ? (data.get('use_smoltcp') as boolean) : defaults.useSmoltcp,
        relayNetworkWhitelist:
            data.get('relay_network_whitelist') === undefined
                ? defaults.relayNetworkWhitelist
                : asString(data.get('relay_network_whitelist')),
        disableP2p:
            typeof data.get('disable_p2p') === 'boolean' ? (data.get('disable_p2p') as boolean) : defaults.disableP2p,
        p2pOnly: typeof data.get('p2p_only') === 'boolean' ? (data.get('p2p_only') as boolean) : defaults.p2pOnly,
        lazyP2p: typeof data.get('lazy_p2p') === 'boolean' ? (data.get('lazy_p2p') as boolean) : defaults.lazyP2p,
        relayAllPeerRpc:
            typeof data.get('relay_all_peer_rpc') === 'boolean'
                ? (data.get('relay_all_peer_rpc') as boolean)
                : defaults.relayAllPeerRpc,
        disableTcpHolePunching:
            typeof data.get('disable_tcp_hole_punching') === 'boolean'
                ? (data.get('disable_tcp_hole_punching') as boolean)
                : defaults.disableTcpHolePunching,
        disableUdpHolePunching:
            typeof data.get('disable_udp_hole_punching') === 'boolean'
                ? (data.get('disable_udp_hole_punching') as boolean)
                : defaults.disableUdpHolePunching,
        multiThread:
            typeof data.get('multi_thread') === 'boolean'
                ? (data.get('multi_thread') as boolean)
                : defaults.multiThread,
        compressionAlgorithm: parseCompressionAlgorithm(data.get('data_compress_algo')),
        bindDevice:
            typeof data.get('bind_device') === 'boolean' ? (data.get('bind_device') as boolean) : defaults.bindDevice,
        enableKcpProxy:
            typeof data.get('enable_kcp_proxy') === 'boolean'
                ? (data.get('enable_kcp_proxy') as boolean)
                : defaults.enableKcpProxy,
        disableKcpInput:
            typeof data.get('disable_kcp_input') === 'boolean'
                ? (data.get('disable_kcp_input') as boolean)
                : defaults.disableKcpInput,
        disableRelayKcp:
            typeof data.get('disable_relay_kcp') === 'boolean'
                ? (data.get('disable_relay_kcp') as boolean)
                : defaults.disableRelayKcp,
        enableRelayForeignNetworkKcp:
            typeof data.get('enable_relay_foreign_network_kcp') === 'boolean'
                ? (data.get('enable_relay_foreign_network_kcp') as boolean)
                : defaults.enableRelayForeignNetworkKcp,
        acceptDns:
            typeof data.get('accept_dns') === 'boolean' ? (data.get('accept_dns') as boolean) : defaults.acceptDns,
        privateMode:
            typeof data.get('private_mode') === 'boolean'
                ? (data.get('private_mode') as boolean)
                : defaults.privateMode,
        enableQuicProxy:
            typeof data.get('enable_quic_proxy') === 'boolean'
                ? (data.get('enable_quic_proxy') as boolean)
                : defaults.enableQuicProxy,
        disableQuicInput:
            typeof data.get('disable_quic_input') === 'boolean'
                ? (data.get('disable_quic_input') as boolean)
                : defaults.disableQuicInput,
        disableRelayQuic:
            typeof data.get('disable_relay_quic') === 'boolean'
                ? (data.get('disable_relay_quic') as boolean)
                : defaults.disableRelayQuic,
        enableRelayForeignNetworkQuic:
            typeof data.get('enable_relay_foreign_network_quic') === 'boolean'
                ? (data.get('enable_relay_foreign_network_quic') as boolean)
                : defaults.enableRelayForeignNetworkQuic,
        foreignRelayBpsLimit: asOptionalIntString(data.get('foreign_relay_bps_limit')),
        multiThreadCount: asOptionalIntString(data.get('multi_thread_count')) || defaults.multiThreadCount,
        encryptionAlgorithm: parseEncryptionAlgorithm(data.get('encryption_algorithm')),
        disableSymmetricHolePunching:
            typeof data.get('disable_sym_hole_punching') === 'boolean'
                ? (data.get('disable_sym_hole_punching') as boolean)
                : defaults.disableSymmetricHolePunching,
        dnsZone: typeof data.get('tld_dns_zone') === 'string' ? (data.get('tld_dns_zone') as string) : defaults.dnsZone,
        quicListenPort: asOptionalIntString(data.get('quic_listen_port')),
        needP2p: typeof data.get('need_p2p') === 'boolean' ? (data.get('need_p2p') as boolean) : defaults.needP2p,
        instanceReceiveBpsLimit: asOptionalIntString(data.get('instance_recv_bps_limit')),
        disableUpnp:
            typeof data.get('disable_upnp') === 'boolean'
                ? (data.get('disable_upnp') as boolean)
                : defaults.disableUpnp,
        disableRelayData:
            typeof data.get('disable_relay_data') === 'boolean'
                ? (data.get('disable_relay_data') as boolean)
                : defaults.disableRelayData,
        preferPeerRelay:
            typeof data.get('prefer_peer_relay') === 'boolean'
                ? (data.get('prefer_peer_relay') as boolean)
                : defaults.preferPeerRelay,
        enableUdpBroadcastRelay:
            typeof data.get('enable_udp_broadcast_relay') === 'boolean'
                ? (data.get('enable_udp_broadcast_relay') as boolean)
                : defaults.enableUdpBroadcastRelay,
        socketMark: asOptionalIntString(data.get('socket_mark')),
        enableUdpFec:
            typeof data.get('enable_udp_fec') === 'boolean'
                ? (data.get('enable_udp_fec') as boolean)
                : defaults.enableUdpFec,
        enableUdpFecKcp:
            typeof data.get('enable_udp_fec_kcp') === 'boolean'
                ? (data.get('enable_udp_fec_kcp') as boolean)
                : defaults.enableUdpFecKcp,
        enableUdpFecQuic:
            typeof data.get('enable_udp_fec_quic') === 'boolean'
                ? (data.get('enable_udp_fec_quic') as boolean)
                : defaults.enableUdpFecQuic
    };

    return { flags, additionalFlags: data.unread() };
}

function parseLogLevel(value: unknown): LogLevel {
    if (typeof value === 'string') {
        const lower = value.trim().toLowerCase();
        if ((LOG_LEVELS as readonly string[]).includes(lower)) {
            return lower as LogLevel;
        }
    }
    return '';
}

export function parseEasyTierToml(tomlContent: string): ParsedTomlResult {
    const raw = parseToml(tomlContent) as Record<string, unknown>;
    const config = new TrackingMap(raw);
    const state = createDefaultEditorState();

    const hostname = config.get('hostname');
    if (typeof hostname === 'string') {
        state.hostname = hostname;
    }

    const identity = config.get('network_identity');
    if (isPlainObject(identity)) {
        if (typeof identity.network_name === 'string') {
            state.networkName = identity.network_name;
        }
        if (typeof identity.network_secret === 'string') {
            state.networkSecret = identity.network_secret;
        }
    }

    const netns = config.get('netns');
    if (typeof netns === 'string') {
        state.netNamespace = netns;
    }

    const ipv4 = config.get('ipv4');
    if (typeof ipv4 === 'string') {
        state.ipv4 = ipv4;
    }

    const ipv6 = config.get('ipv6');
    if (typeof ipv6 === 'string') {
        state.ipv6 = ipv6;
    }

    const v6Provider = config.get('ipv6_public_addr_provider');
    if (typeof v6Provider === 'boolean') {
        state.ipv6PublicAddressProvider = v6Provider;
    }

    const v6Auto = config.get('ipv6_public_addr_auto');
    if (typeof v6Auto === 'boolean') {
        state.ipv6PublicAddressAuto = v6Auto;
    }

    const v6Prefix = config.get('ipv6_public_addr_prefix');
    if (typeof v6Prefix === 'string') {
        state.ipv6PublicAddressPrefix = v6Prefix;
    }

    const dhcp = config.get('dhcp');
    if (typeof dhcp === 'boolean') {
        state.dhcp = dhcp;
    } else if (typeof dhcp === 'string') {
        if (!dhcp.trim()) {
            throw new Error('dhcp CIDR cannot be empty');
        }
        state.dhcp = true;
        state.dhcpIpv4Cidr = dhcp;
    }

    const dhcpv6 = config.get('dhcpv6');
    if (typeof dhcpv6 === 'boolean') {
        state.dhcpv6 = dhcpv6;
    } else if (typeof dhcpv6 === 'string') {
        if (!dhcpv6.trim()) {
            throw new Error('dhcpv6 CIDR cannot be empty');
        }
        state.dhcpv6 = true;
        state.dhcpIpv6Cidr = dhcpv6;
    }

    const rawDns = config.get('dns');
    if (rawDns !== undefined) {
        state.dns = parseDns(rawDns);
    }

    const listeners = config.get('listeners');
    if (Array.isArray(listeners)) {
        state.listeners = listeners.map(item => ({ uid: nextUid('listener'), uri: String(item) }));
    }

    const mappedListeners = config.get('mapped_listeners');
    if (Array.isArray(mappedListeners)) {
        state.mappedListeners = mappedListeners.map(item => ({ uid: nextUid('mapped'), uri: String(item) }));
    }

    const exitNodes = config.get('exit_nodes');
    if (Array.isArray(exitNodes)) {
        state.exitNodesText = asStringArray(exitNodes).join('\n');
    }

    const peers = config.get('peer');
    if (Array.isArray(peers)) {
        const parsedPeers: PeerNode[] = [];
        for (const item of peers) {
            if (isPlainObject(item) && typeof item.uri === 'string' && isValidNodeUrl(item.uri)) {
                parsedPeers.push({
                    uid: nextUid('peer'),
                    name: item.uri,
                    url: item.uri,
                    publicKey: asString(item.peer_public_key)
                });
            }
        }
        state.peers = parsedPeers;
    }

    const proxies = config.get('proxy_network');
    if (Array.isArray(proxies)) {
        const parsedProxies: ProxyNetwork[] = [];
        for (const item of proxies) {
            if (isPlainObject(item)) {
                parsedProxies.push({
                    uid: nextUid('proxy'),
                    cidr: asString(item.cidr),
                    mappedCidr: asString(item.mapped_cidr),
                    allow: asStringArray(item.allow)
                });
            }
        }
        state.proxyNetworks = parsedProxies;
    }

    const routes = config.get('routes');
    if (Array.isArray(routes)) {
        state.routesText = asStringArray(routes).join('\n');
    }

    const socks5 = config.get('socks5_proxy');
    if (typeof socks5 === 'string') {
        state.socks5Proxy = socks5;
    }

    const forwards = config.get('port_forward');
    if (Array.isArray(forwards)) {
        const lines: string[] = [];
        state.portForwardComments = [];
        for (const item of forwards) {
            if (isPlainObject(item)) {
                const proto = item.proto === 'udp' ? 'udp' : 'tcp';
                const forward = {
                    protocol: proto,
                    bindAddress: asString(item.bind_addr),
                    destinationAddress: asString(item.dst_addr),
                    ...(typeof item.comment === 'string' ? { comment: item.comment } : {})
                } as PortForward;
                lines.push(formatPortForward(forward));
                if (forward.comment) state.portForwardComments.push(forward);
            }
        }
        state.portForwardsText = lines.join('\n');
    }

    const portal = config.get('vpn_portal_config');
    if (isPlainObject(portal)) {
        const clients: VpnPortalClient[] = [];
        if (Array.isArray(portal.clients)) {
            for (const c of portal.clients) {
                if (isPlainObject(c)) {
                    clients.push({
                        uid: nextUid('wgclient'),
                        name: asString(c.name),
                        virtualIp: asString(c.virtual_ip),
                        groups: asStringArray(c.groups)
                    });
                }
            }
        }
        state.vpnPortal = {
            configured: true,
            enabled: typeof portal.enabled === 'boolean' ? portal.enabled : true,
            wireguardListen: asString(portal.wireguard_listen),
            wireguardPrivateKey: asString(portal.wireguard_private_key),
            clients
        };
    }

    const secureMode = config.get('secure_mode');
    if (isPlainObject(secureMode)) {
        const priv = asString(secureMode.local_private_key);
        let pub = asString(secureMode.local_public_key);
        if (priv && !pub) {
            try {
                pub = deriveX25519PublicKey(priv);
            } catch {
                pub = '';
            }
        }
        state.secureMode = {
            configured: true,
            enabled: typeof secureMode.enabled === 'boolean' ? secureMode.enabled : true,
            localPrivateKey: priv,
            localPublicKey: pub
        };
    }

    const acl = config.get('acl');
    if (isPlainObject(acl)) {
        state.aclTomlText = stringifyToml(acl).trim();
    }

    const tcpWhitelist = config.get('tcp_whitelist');
    if (Array.isArray(tcpWhitelist)) {
        state.tcpWhitelistText = asStringArray(tcpWhitelist).join('\n');
    }

    const udpWhitelist = config.get('udp_whitelist');
    if (Array.isArray(udpWhitelist)) {
        state.udpWhitelistText = asStringArray(udpWhitelist).join('\n');
    }

    const stunServers = config.get('stun_servers');
    if (Array.isArray(stunServers)) {
        state.stunServersText = asStringArray(stunServers).join('\n');
    }

    const tcpStunServers = config.get('tcp_stun_servers');
    if (Array.isArray(tcpStunServers)) {
        state.tcpStunServersText = asStringArray(tcpStunServers).join('\n');
    }

    const stunServersV6 = config.get('stun_servers_v6');
    if (Array.isArray(stunServersV6)) {
        state.stunServersV6Text = asStringArray(stunServersV6).join('\n');
    }

    const credFile = config.get('credential_file');
    if (typeof credFile === 'string') {
        state.credentialFile = credFile;
    }

    const managedCreds = config.get('managed_credentials');
    if (Array.isArray(managedCreds)) {
        const creds: ManagedCredential[] = [];
        for (const item of managedCreds) {
            if (isPlainObject(item)) {
                creds.push({
                    uid: nextUid('cred'),
                    id: asString(item.credential_id),
                    secret: asString(item.credential_secret),
                    expiryUnix: asOptionalIntString(item.expiry_unix),
                    groups: asStringArray(item.groups),
                    allowRelay: typeof item.allow_relay === 'boolean' ? item.allow_relay : false,
                    allowedProxyCidrs: asStringArray(item.allowed_proxy_cidrs),
                    reusable: typeof item.reusable === 'boolean' ? item.reusable : true
                });
            }
        }
        state.managedCredentials = creds;
    }

    const rpcPortal = config.get('rpc_portal');
    if (typeof rpcPortal === 'string') {
        state.runtime.rpcPortal = rpcPortal;
    }

    const consoleLogger = config.get('console_logger');
    if (isPlainObject(consoleLogger)) {
        state.runtime.consoleLogLevel = parseLogLevel(consoleLogger.level);
    }

    const fileLogger = config.get('file_logger');
    if (isPlainObject(fileLogger)) {
        state.runtime.fileLogLevel = parseLogLevel(fileLogger.level);
        if (typeof fileLogger.dir === 'string') {
            state.runtime.fileLogDir = fileLogger.dir;
        }
        if (typeof fileLogger.file === 'string') {
            state.runtime.fileLogFile = fileLogger.file;
        }
    }

    const rawFlags = config.get('flags');
    if (isPlainObject(rawFlags)) {
        const parsedFlags = parseFlags(rawFlags);
        state.flags = parsedFlags.flags;
        state.additionalFlags = parsedFlags.additionalFlags;
    }

    if (rawDns !== undefined && state.dns.domain && !isDefaultDnsDomain(state.dns.domain)) {
        state.flags.dnsZone = state.dns.domain;
    } else if (state.flags.dnsZone && !isDefaultDnsDomain(state.flags.dnsZone)) {
        state.dns.domain = state.flags.dnsZone;
    }

    state.additionalConfiguration = config.unread();
    const unknownKeyCount =
        Object.keys(state.additionalConfiguration).length + Object.keys(state.additionalFlags).length;

    return { state, unknownKeyCount };
}

function effectiveDnsDomain(state: EditorState): string {
    const configured = state.dns.domain.trim();
    if (configured) {
        return configured;
    }
    const legacy = state.flags.dnsZone.trim();
    return legacy || DEFAULT_DNS_DOMAIN;
}

function buildDnsTable(state: EditorState): Record<string, unknown> | undefined {
    const domain = effectiveDnsDomain(state);
    const hasCustomDomain = !isDefaultDnsDomain(domain) || state.dns.domain.trim().length > 0;
    const explicitDomain = hasCustomDomain && !isDefaultDnsDomain(domain) ? domain : undefined;
    const zones = state.dns.zones;
    if (!explicitDomain && zones.length === 0) {
        return undefined;
    }
    const out: Record<string, unknown> = {};
    if (explicitDomain) {
        out.domain = explicitDomain;
    }
    if (zones.length > 0) {
        out.zone = zones.map(zone => {
            const z: Record<string, unknown> = {
                origin: zone.origin
            };
            if (zone.ttl.trim() && /^\d+$/.test(zone.ttl.trim())) {
                z.ttl = Number(zone.ttl.trim());
            }
            z.records = zone.records.map(rec => {
                const r: Record<string, unknown> = {
                    name: rec.name,
                    type: rec.type,
                    value: rec.value
                };
                if (rec.ttl.trim() && /^\d+$/.test(rec.ttl.trim())) {
                    r.ttl = Number(rec.ttl.trim());
                }
                return r;
            });
            return z;
        });
    }
    return out;
}

function serializeCompression(algo: CompressionAlgorithm): string {
    switch (algo) {
        case 'zstd':
            return 'Zstd';
        case 'lzo':
            return 'Lzo';
        default:
            return 'None';
    }
}

function buildFlagsTable(state: EditorState, omitTldDnsZone: boolean): Record<string, unknown> {
    const f = state.flags;
    const mtuNum = Number.parseInt(f.mtu.trim(), 10);
    const threadCountNum = Number.parseInt(f.multiThreadCount.trim(), 10);

    const values: Record<string, unknown> = {
        default_protocol: f.defaultProtocol,
        dev_name: f.deviceName.trim(),
        enable_encryption: f.enableEncryption,
        enable_ipv6: f.enableIpv6,
        mtu: Number.isFinite(mtuNum) ? mtuNum : 1380,
        latency_first: f.latencyFirst,
        enable_exit_node: f.enableExitNode,
        proxy_forward_by_system: f.proxyForwardBySystem,
        no_tun: f.noTun,
        use_smoltcp: f.useSmoltcp,
        relay_network_whitelist: f.relayNetworkWhitelist.trim(),
        disable_p2p: f.disableP2p,
        p2p_only: f.p2pOnly,
        lazy_p2p: f.lazyP2p,
        relay_all_peer_rpc: f.relayAllPeerRpc,
        disable_tcp_hole_punching: f.disableTcpHolePunching,
        disable_udp_hole_punching: f.disableUdpHolePunching,
        multi_thread: f.multiThread,
        data_compress_algo: serializeCompression(f.compressionAlgorithm),
        bind_device: f.bindDevice,
        enable_kcp_proxy: f.enableKcpProxy,
        disable_kcp_input: f.disableKcpInput,
        disable_relay_kcp: f.disableRelayKcp,
        enable_relay_foreign_network_kcp: f.enableRelayForeignNetworkKcp,
        accept_dns: f.acceptDns,
        private_mode: f.privateMode,
        enable_quic_proxy: f.enableQuicProxy,
        disable_quic_input: f.disableQuicInput,
        disable_relay_quic: f.disableRelayQuic,
        enable_relay_foreign_network_quic: f.enableRelayForeignNetworkQuic,
        multi_thread_count: Number.isFinite(threadCountNum) ? threadCountNum : 2,
        encryption_algorithm: f.encryptionAlgorithm,
        disable_sym_hole_punching: f.disableSymmetricHolePunching,
        need_p2p: f.needP2p,
        disable_upnp: f.disableUpnp,
        disable_relay_data: f.disableRelayData,
        prefer_peer_relay: f.preferPeerRelay,
        enable_udp_broadcast_relay: f.enableUdpBroadcastRelay,
        enable_udp_fec: f.enableUdpFec,
        enable_udp_fec_kcp: f.enableUdpFecKcp,
        enable_udp_fec_quic: f.enableUdpFecQuic
    };

    if (!omitTldDnsZone) {
        values.tld_dns_zone = f.dnsZone.trim() || DEFAULT_DNS_DOMAIN;
    }
    if (f.foreignRelayBpsLimit.trim() && /^\d+$/.test(f.foreignRelayBpsLimit.trim())) {
        values.foreign_relay_bps_limit = f.foreignRelayBpsLimit.trim();
    }
    if (f.quicListenPort.trim() && /^\d+$/.test(f.quicListenPort.trim())) {
        values.quic_listen_port = Number(f.quicListenPort.trim());
    }
    if (f.instanceReceiveBpsLimit.trim() && /^\d+$/.test(f.instanceReceiveBpsLimit.trim())) {
        values.instance_recv_bps_limit = f.instanceReceiveBpsLimit.trim();
    }
    if (f.socketMark.trim() && /^\d+$/.test(f.socketMark.trim())) {
        values.socket_mark = Number(f.socketMark.trim());
    }

    for (const [key, value] of Object.entries(state.additionalFlags)) {
        if (!(key in values)) {
            values[key] = value;
        }
    }

    return values;
}

export function serializeEasyTierToml(state: EditorState): string {
    const dns = buildDnsTable(state);
    const omitTldDnsZone = dns !== undefined && 'domain' in dns;

    const routes = splitLines(state.routesText);
    const stunServers = splitLines(state.stunServersText);
    const tcpStunServers = splitLines(state.tcpStunServersText);
    const stunServersV6 = splitLines(state.stunServersV6Text);
    const portForwards = splitLines(state.portForwardsText)
        .map(parsePortForward)
        .filter((f): f is NonNullable<typeof f> => f !== null);

    const oldForwards = [...state.portForwardComments];
    const configuration: Record<string, unknown> = {
        dhcp: state.dhcp && state.dhcpIpv4Cidr.trim() ? state.dhcpIpv4Cidr.trim() : state.dhcp,
        dhcpv6: state.dhcpv6 && state.dhcpIpv6Cidr.trim() ? state.dhcpIpv6Cidr.trim() : state.dhcpv6,
        ipv6_public_addr_provider: state.ipv6PublicAddressProvider,
        ipv6_public_addr_auto: state.ipv6PublicAddressAuto,
        network_identity: {
            network_name: state.networkName.trim(),
            ...(state.networkSecret ? { network_secret: state.networkSecret } : {})
        },
        listeners: state.listeners.map(l => l.uri.trim()).filter(Boolean),
        mapped_listeners: state.mappedListeners.map(l => l.uri.trim()).filter(Boolean),
        exit_nodes: splitLines(state.exitNodesText),
        peer: state.peers.map(p => ({
            uri: p.url.trim(),
            ...(p.publicKey.trim() ? { peer_public_key: p.publicKey.trim() } : {})
        })),
        proxy_network: state.proxyNetworks.map(proxy => ({
            cidr: proxy.cidr.trim(),
            ...(proxy.mappedCidr.trim() ? { mapped_cidr: proxy.mappedCidr.trim() } : {}),
            ...(proxy.allow.length > 0 ? { allow: proxy.allow } : {})
        })),
        port_forward: portForwards.map(f => ({
            proto: f.protocol,
            bind_addr: f.bindAddress,
            dst_addr: f.destinationAddress,
            ...(oldForwards.splice(
                oldForwards.findIndex(
                    old =>
                        old.protocol.toLowerCase() === f.protocol.toLowerCase() &&
                        old.bindAddress === f.bindAddress &&
                        old.destinationAddress === f.destinationAddress
                ),
                1
            )[0]?.comment
                ? {
                      comment: state.portForwardComments.find(
                          old =>
                              old.protocol.toLowerCase() === f.protocol.toLowerCase() &&
                              old.bindAddress === f.bindAddress &&
                              old.destinationAddress === f.destinationAddress
                      )?.comment
                  }
                : {})
        })),
        tcp_whitelist: splitLines(state.tcpWhitelistText),
        udp_whitelist: splitLines(state.udpWhitelistText),
        managed_credentials: state.managedCredentials.map(c => ({
            credential_id: c.id.trim(),
            credential_secret: c.secret,
            groups: c.groups,
            allow_relay: c.allowRelay,
            allowed_proxy_cidrs: c.allowedProxyCidrs,
            expiry_unix: /^\d+$/.test(c.expiryUnix.trim()) ? Number(c.expiryUnix.trim()) : 0,
            reusable: c.reusable
        })),
        flags: buildFlagsTable(state, omitTldDnsZone)
    };

    if (routes.length > 0) {
        configuration.routes = routes;
    }
    if (stunServers.length > 0) {
        configuration.stun_servers = stunServers;
    }
    if (tcpStunServers.length > 0) {
        configuration.tcp_stun_servers = tcpStunServers;
    }
    if (stunServersV6.length > 0) {
        configuration.stun_servers_v6 = stunServersV6;
    }
    if (dns) {
        configuration.dns = dns;
    }
    if (state.hostname.trim()) {
        configuration.hostname = state.hostname.trim();
    }
    if (state.netNamespace.trim()) {
        configuration.netns = state.netNamespace.trim();
    }
    if (state.ipv4.trim()) {
        configuration.ipv4 = state.ipv4.trim();
    }
    if (state.ipv6.trim()) {
        configuration.ipv6 = state.ipv6.trim();
    }
    if (state.ipv6PublicAddressPrefix.trim()) {
        configuration.ipv6_public_addr_prefix = state.ipv6PublicAddressPrefix.trim();
    }
    if (state.socks5Proxy.trim()) {
        configuration.socks5_proxy = state.socks5Proxy.trim();
    }
    if (state.credentialFile.trim()) {
        configuration.credential_file = state.credentialFile.trim();
    }

    if (state.vpnPortal.configured || state.vpnPortal.enabled || state.vpnPortal.wireguardListen.trim()) {
        configuration.vpn_portal_config = {
            enabled: state.vpnPortal.enabled,
            wireguard_listen: state.vpnPortal.wireguardListen.trim(),
            ...(state.vpnPortal.wireguardPrivateKey.trim()
                ? { wireguard_private_key: state.vpnPortal.wireguardPrivateKey.trim() }
                : {}),
            clients: state.vpnPortal.clients.map(client => ({
                name: client.name.trim(),
                virtual_ip: client.virtualIp.trim(),
                groups: client.groups
            }))
        };
    }

    if (
        state.secureMode.configured ||
        state.secureMode.enabled ||
        state.secureMode.localPrivateKey.trim() ||
        state.secureMode.localPublicKey.trim()
    ) {
        configuration.secure_mode = {
            enabled: state.secureMode.enabled,
            ...(state.secureMode.localPrivateKey.trim()
                ? { local_private_key: state.secureMode.localPrivateKey.trim() }
                : {}),
            ...(state.secureMode.localPublicKey.trim()
                ? { local_public_key: state.secureMode.localPublicKey.trim() }
                : {})
        };
    }

    if (state.aclTomlText.trim()) {
        try {
            const parsedAcl = parseToml(state.aclTomlText);
            if (isPlainObject(parsedAcl)) {
                configuration.acl = parsedAcl;
            }
        } catch {
            // Invalid ACL text is surfaced by field validation; omit broken table during live preview.
        }
    }

    if (state.runtime.rpcPortal.trim()) {
        configuration.rpc_portal = state.runtime.rpcPortal.trim();
    }
    if (state.runtime.consoleLogLevel) {
        configuration.console_logger = { level: state.runtime.consoleLogLevel };
    }
    if (state.runtime.fileLogLevel || state.runtime.fileLogDir.trim() || state.runtime.fileLogFile.trim()) {
        const fileLogger: Record<string, unknown> = {};
        if (state.runtime.fileLogLevel) {
            fileLogger.level = state.runtime.fileLogLevel;
        }
        if (state.runtime.fileLogDir.trim()) {
            fileLogger.dir = state.runtime.fileLogDir.trim();
        }
        if (state.runtime.fileLogFile.trim()) {
            fileLogger.file = state.runtime.fileLogFile.trim();
        }
        configuration.file_logger = fileLogger;
    }

    for (const [key, value] of Object.entries(state.additionalConfiguration)) {
        if (key === 'instance_id' || key === 'instance_name') {
            continue;
        }
        if (!(key in configuration)) {
            configuration[key] = value;
        }
    }

    return stringifyToml(configuration);
}
