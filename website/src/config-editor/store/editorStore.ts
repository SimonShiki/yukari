import { createMemo, createSignal, createStore, type Accessor } from 'solid-js';
import { formatValidationError, type EditorStrings } from '../i18n';
import { deriveX25519PublicKey, generatePrivateKey, generateSecretKey } from '../model/crypto';
import { createDefaultEditorState, DEFAULT_WIREGUARD_LISTEN, nextUid } from '../model/defaults';
import { normalizeDnsName } from '../model/lineFormats';
import { OPTIMIZER_DEFINITIONS, PRESET_DEFINITIONS, type OptimizerId, type PresetId } from '../model/presets';
import { parseEasyTierToml, serializeEasyTierToml } from '../model/tomlCodec';
import type {
    BuiltinSharedNode,
    DnsRecord,
    DnsZoneInput,
    EditorState,
    ManagedCredential,
    PeerNode,
    ProxyNetwork,
    VpnPortalClient
} from '../model/types';
import {
    validateAclToml,
    validateDhcpIpv4Cidr,
    validateDhcpIpv6Cidr,
    validateDnsZone,
    validateDnsZones,
    validateHostname,
    validateIntRange,
    validateIp,
    validateIpv4Cidr,
    validateIpv4Network,
    validateIpv6Cidr,
    validateLines,
    validateNetworkName,
    validateOptionalIntRange,
    validateOptionalSocketAddress,
    validatePortForward,
    validatePortRange,
    validatePrivateKey,
    validateSocketAddress,
    validateSocks5Proxy,
    validateStunServer
} from '../model/validator';

export type EditorTabId = 'basic' | 'advanced' | 'toml';

export interface ValidationErrorEntry {
    id: string;
    tab: 'basic' | 'advanced';
    sectionId: string;
    label: string;
    message: string;
}

export function createConfigEditorController(strings: Accessor<EditorStrings>) {
    const [state, setState] = createStore<EditorState>(createDefaultEditorState());
    const [activeTab, setActiveTab] = createSignal<EditorTabId>('basic');
    const [preserveIdentity, setPreserveIdentity] = createSignal(true);
    const [activePresetId, setActivePresetId] = createSignal<PresetId | null>(null);
    const [showAllErrors, setShowAllErrors] = createSignal(false);
    const [snackbarMessage, setSnackbarMessage] = createSignal<string | null>(null);
    const [unknownKeyCount, setUnknownKeyCount] = createSignal(0);

    let snackbarTimer: ReturnType<typeof setTimeout> | undefined;
    const notify = (message: string) => {
        setSnackbarMessage(message);
        if (snackbarTimer !== undefined) {
            clearTimeout(snackbarTimer);
        }
        snackbarTimer = setTimeout(() => {
            setSnackbarMessage(null);
            snackbarTimer = undefined;
        }, 3200);
    };

    // Fine-grained per-field validation memos (each reads only its own leaf).
    const networkNameError = createMemo(() => formatValidationError(validateNetworkName(state.networkName), strings()));
    const hostnameError = createMemo(() => formatValidationError(validateHostname(state.hostname), strings()));
    const dhcpIpv4CidrError = createMemo(() =>
        state.dhcp ? formatValidationError(validateDhcpIpv4Cidr(state.dhcpIpv4Cidr), strings()) : null
    );
    const ipv4Error = createMemo(() =>
        state.dhcp ? null : formatValidationError(validateIpv4Cidr(state.ipv4), strings())
    );
    const dhcpIpv6CidrError = createMemo(() =>
        state.dhcpv6 ? formatValidationError(validateDhcpIpv6Cidr(state.dhcpIpv6Cidr), strings()) : null
    );
    const ipv6Error = createMemo(() =>
        state.dhcpv6 ? null : formatValidationError(validateIpv6Cidr(state.ipv6), strings())
    );
    const socks5ProxyError = createMemo(() => formatValidationError(validateSocks5Proxy(state.socks5Proxy), strings()));
    const routesError = createMemo(() =>
        formatValidationError(validateLines(state.routesText, validateIpv4Network), strings())
    );
    const exitNodesError = createMemo(() =>
        formatValidationError(validateLines(state.exitNodesText, validateIp), strings())
    );
    const portForwardsError = createMemo(() =>
        formatValidationError(validateLines(state.portForwardsText, validatePortForward), strings())
    );
    const dnsDomainError = createMemo(() =>
        state.flags.acceptDns ? formatValidationError(validateDnsZone(state.dns.domain), strings()) : null
    );
    const mtuError = createMemo(() =>
        formatValidationError(validateIntRange(state.flags.mtu, strings().advanced.mtu, 576, 65535), strings())
    );
    const dnsZonesError = createMemo(() => formatValidationError(validateDnsZones(state.dns.zones), strings()));
    const privateKeyError = createMemo(() =>
        state.secureMode.enabled
            ? formatValidationError(validatePrivateKey(state.secureMode.localPrivateKey), strings())
            : null
    );
    const foreignRelayLimitError = createMemo(() =>
        formatValidationError(
            validateOptionalIntRange(
                state.flags.foreignRelayBpsLimit,
                strings().advanced.foreignRelayLimit,
                1,
                2147483647
            ),
            strings()
        )
    );
    const tcpWhitelistError = createMemo(() =>
        formatValidationError(validateLines(state.tcpWhitelistText, validatePortRange), strings())
    );
    const udpWhitelistError = createMemo(() =>
        formatValidationError(validateLines(state.udpWhitelistText, validatePortRange), strings())
    );
    const aclTomlError = createMemo(() => formatValidationError(validateAclToml(state.aclTomlText), strings()));
    const stunServersError = createMemo(() =>
        formatValidationError(validateLines(state.stunServersText, validateStunServer), strings())
    );
    const tcpStunServersError = createMemo(() =>
        formatValidationError(validateLines(state.tcpStunServersText, validateStunServer), strings())
    );
    const stunServersV6Error = createMemo(() =>
        formatValidationError(validateLines(state.stunServersV6Text, validateStunServer), strings())
    );
    const ipv6PublicPrefixError = createMemo(() =>
        formatValidationError(validateIpv6Cidr(state.ipv6PublicAddressPrefix), strings())
    );
    const wireguardListenError = createMemo(() =>
        state.vpnPortal.enabled
            ? formatValidationError(validateSocketAddress(state.vpnPortal.wireguardListen), strings())
            : null
    );
    const wireguardPrivateKeyError = createMemo(() =>
        state.vpnPortal.enabled
            ? formatValidationError(validatePrivateKey(state.vpnPortal.wireguardPrivateKey), strings())
            : null
    );
    const threadCountError = createMemo(() =>
        formatValidationError(
            validateIntRange(state.flags.multiThreadCount, strings().advanced.threadCount, 1, 256),
            strings()
        )
    );
    const quicListenPortError = createMemo(() =>
        formatValidationError(
            validateOptionalIntRange(state.flags.quicListenPort, strings().advanced.quicListenPort, 1, 65535),
            strings()
        )
    );
    const receiveLimitError = createMemo(() =>
        formatValidationError(
            validateOptionalIntRange(
                state.flags.instanceReceiveBpsLimit,
                strings().advanced.receiveLimit,
                1,
                9007199254740991
            ),
            strings()
        )
    );
    const socketMarkError = createMemo(() =>
        formatValidationError(
            validateOptionalIntRange(state.flags.socketMark, strings().advanced.socketMark, 0, 4294967295),
            strings()
        )
    );
    const rpcPortalError = createMemo(() =>
        formatValidationError(validateOptionalSocketAddress(state.runtime.rpcPortal), strings())
    );

    const errors = {
        networkName: networkNameError,
        hostname: hostnameError,
        dhcpIpv4Cidr: dhcpIpv4CidrError,
        ipv4: ipv4Error,
        dhcpIpv6Cidr: dhcpIpv6CidrError,
        ipv6: ipv6Error,
        socks5Proxy: socks5ProxyError,
        routes: routesError,
        exitNodes: exitNodesError,
        portForwards: portForwardsError,
        dnsDomain: dnsDomainError,
        mtu: mtuError,
        dnsZones: dnsZonesError,
        privateKey: privateKeyError,
        foreignRelayLimit: foreignRelayLimitError,
        tcpWhitelist: tcpWhitelistError,
        udpWhitelist: udpWhitelistError,
        aclToml: aclTomlError,
        stunServers: stunServersError,
        tcpStunServers: tcpStunServersError,
        stunServersV6: stunServersV6Error,
        ipv6PublicPrefix: ipv6PublicPrefixError,
        wireguardListen: wireguardListenError,
        wireguardPrivateKey: wireguardPrivateKeyError,
        threadCount: threadCountError,
        quicListenPort: quicListenPortError,
        receiveLimit: receiveLimitError,
        socketMark: socketMarkError,
        rpcPortal: rpcPortalError
    };

    const errorEntries = createMemo<ValidationErrorEntry[]>(() => {
        const s = strings();
        const entries: ValidationErrorEntry[] = [];
        const push = (
            id: string,
            tab: 'basic' | 'advanced',
            sectionId: string,
            label: string,
            message: string | null
        ) => {
            if (message) {
                entries.push({ id, tab, sectionId, label, message });
            }
        };

        push('et-network-name', 'basic', 'sec-identity', s.basic.networkName, networkNameError());
        push('et-hostname', 'basic', 'sec-identity', s.basic.hostname, hostnameError());
        push('et-dhcp-ipv4-cidr', 'basic', 'sec-ip', s.basic.dhcpIpv4Cidr, dhcpIpv4CidrError());
        push('et-ipv4', 'basic', 'sec-ip', s.basic.ipv4, ipv4Error());
        push('et-dhcp-ipv6-cidr', 'basic', 'sec-ip', s.basic.dhcpIpv6Cidr, dhcpIpv6CidrError());
        push('et-ipv6', 'basic', 'sec-ip', s.basic.ipv6, ipv6Error());

        push('et-socks5-proxy', 'advanced', 'sec-services', s.advanced.socks5Proxy, socks5ProxyError());
        push('et-manual-routes', 'advanced', 'sec-routing', s.advanced.manualRoutes, routesError());
        push('et-exit-nodes', 'advanced', 'sec-routing', s.advanced.exitNodes, exitNodesError());
        push('et-port-forwards', 'advanced', 'sec-routing', s.advanced.portForwarding, portForwardsError());
        push('et-dns-domain', 'advanced', 'sec-flags', s.advanced.dnsSuffix, dnsDomainError());
        push('et-mtu', 'advanced', 'sec-flags', s.advanced.mtu, mtuError());
        push('et-dns-zones', 'advanced', 'sec-dns-zones', s.advanced.dnsZonesTitle, dnsZonesError());
        push('et-private-key', 'advanced', 'sec-security', s.advanced.privateKey, privateKeyError());
        push('et-foreign-relay-limit', 'advanced', 'sec-relay', s.advanced.foreignRelayLimit, foreignRelayLimitError());
        push('et-tcp-whitelist', 'advanced', 'sec-access', s.advanced.tcpWhitelist, tcpWhitelistError());
        push('et-udp-whitelist', 'advanced', 'sec-access', s.advanced.udpWhitelist, udpWhitelistError());
        push('et-acl-toml', 'advanced', 'sec-access', s.advanced.aclToml, aclTomlError());
        push('et-stun-servers', 'advanced', 'sec-stun', s.advanced.stunServers, stunServersError());
        push('et-tcp-stun-servers', 'advanced', 'sec-stun', s.advanced.tcpStunServers, tcpStunServersError());
        push('et-stun-servers-v6', 'advanced', 'sec-stun', s.advanced.ipv6StunServers, stunServersV6Error());
        push('et-ipv6-public-prefix', 'advanced', 'sec-public-ipv6', s.advanced.sharedSubnet, ipv6PublicPrefixError());
        push('et-wireguard-listen', 'advanced', 'sec-vpn-portal', s.advanced.wireguardListen, wireguardListenError());
        push(
            'et-wireguard-private-key',
            'advanced',
            'sec-vpn-portal',
            s.advanced.wireguardPrivateKey,
            wireguardPrivateKeyError()
        );
        push('et-thread-count', 'advanced', 'sec-tuning', s.advanced.threadCount, threadCountError());
        push('et-quic-listen-port', 'advanced', 'sec-tuning', s.advanced.quicListenPort, quicListenPortError());
        push('et-receive-limit', 'advanced', 'sec-tuning', s.advanced.receiveLimit, receiveLimitError());
        push('et-socket-mark', 'advanced', 'sec-tuning', s.advanced.socketMark, socketMarkError());
        push('et-rpc-portal', 'advanced', 'sec-runtime', s.advanced.rpcPortal, rpcPortalError());

        return entries;
    });

    const basicErrorCount = createMemo(() => errorEntries().filter(e => e.tab === 'basic').length);
    const advancedErrorCount = createMemo(() => errorEntries().filter(e => e.tab === 'advanced').length);
    const tomlOutput = createMemo(() => serializeEasyTierToml(state));

    let spotlightTimer: ReturnType<typeof setTimeout> | undefined;
    let spotlightEl: HTMLElement | null = null;

    const triggerSpotlight = (el: HTMLElement) => {
        if (spotlightTimer !== undefined) {
            clearTimeout(spotlightTimer);
        }
        if (spotlightEl) {
            spotlightEl.removeAttribute('data-spotlight');
        }
        const host = el.closest<HTMLElement>('label, [data-section-id]') ?? el.parentElement?.parentElement ?? el;
        host.removeAttribute('data-spotlight');
        host.getBoundingClientRect();
        host.setAttribute('data-spotlight', 'true');
        spotlightEl = host;
        spotlightTimer = setTimeout(() => {
            host.removeAttribute('data-spotlight');
            if (spotlightEl === host) {
                spotlightEl = null;
            }
            spotlightTimer = undefined;
        }, 1400);
    };

    const jumpToField = (fieldId: string, tab?: 'basic' | 'advanced', sectionId?: string) => {
        if (tab) {
            setActiveTab(tab);
        }
        queueMicrotask(() => {
            if (typeof document === 'undefined') {
                return;
            }
            let sectionEl: HTMLElement | null = null;
            if (sectionId) {
                sectionEl = document.querySelector<HTMLElement>(`[data-section-id="${sectionId}"]`);
                if (sectionEl instanceof HTMLDetailsElement && !sectionEl.open) {
                    sectionEl.open = true;
                }
            }
            const target = document.getElementById(fieldId) ?? sectionEl;
            if (!target) {
                return;
            }
            const reducedMotion =
                typeof window !== 'undefined' && window.matchMedia('(prefers-reduced-motion: reduce)').matches;
            target.scrollIntoView({ behavior: reducedMotion ? 'auto' : 'smooth', block: 'center' });
            if (target instanceof HTMLDetailsElement) {
                target.querySelector<HTMLElement>('summary')?.focus({ preventScroll: true });
            } else {
                if (!target.hasAttribute('tabindex') && target.tabIndex < 0) {
                    target.setAttribute('tabindex', '-1');
                }
                target.focus({ preventScroll: true });
            }
            triggerSpotlight(target);
        });
    };

    const focusFirstInvalidField = () => {
        setShowAllErrors(true);
        const first = errorEntries()[0];
        if (!first) {
            return;
        }
        notify(strings().page.fixErrorsFirst);
        jumpToField(first.id, first.tab, first.sectionId);
    };

    // Identity & Secret actions
    const generateSecret = () => {
        setState(draft => {
            draft.networkSecret = generateSecretKey(32);
        });
    };

    // Secure Mode & X25519 actions
    const setSecureMode = (enabled: boolean) => {
        setState(draft => {
            draft.secureMode.configured = true;
            draft.secureMode.enabled = enabled;
            if (!enabled) {
                return;
            }
            if (!draft.secureMode.localPrivateKey) {
                draft.secureMode.localPrivateKey = generatePrivateKey();
            }
            try {
                draft.secureMode.localPublicKey = deriveX25519PublicKey(draft.secureMode.localPrivateKey);
            } catch {
                draft.secureMode.localPublicKey = '';
            }
        });
    };

    const generateKeyPair = () => {
        const privateKey = generatePrivateKey();
        const publicKey = deriveX25519PublicKey(privateKey);
        setState(draft => {
            draft.secureMode.configured = true;
            draft.secureMode.enabled = true;
            draft.secureMode.localPrivateKey = privateKey;
            draft.secureMode.localPublicKey = publicKey;
        });
    };

    const setPrivateKey = (value: string) => {
        setState(draft => {
            draft.secureMode.configured = true;
            if (!value) {
                draft.secureMode.localPrivateKey = '';
                draft.secureMode.localPublicKey = '';
                draft.secureMode.enabled = false;
                return;
            }
            draft.secureMode.localPrivateKey = value;
            try {
                draft.secureMode.localPublicKey = deriveX25519PublicKey(value);
            } catch {
                draft.secureMode.localPublicKey = '';
            }
        });
    };

    // VPN Portal actions
    const setVpnPortalEnabled = (enabled: boolean) => {
        setState(draft => {
            draft.vpnPortal.configured = true;
            draft.vpnPortal.enabled = enabled;
            if (!enabled) {
                return;
            }
            if (!draft.vpnPortal.wireguardListen.trim()) {
                draft.vpnPortal.wireguardListen = DEFAULT_WIREGUARD_LISTEN;
            }
            if (!draft.vpnPortal.wireguardPrivateKey) {
                draft.vpnPortal.wireguardPrivateKey = generatePrivateKey();
            }
        });
    };

    const generateWireguardKey = () => {
        const key = generatePrivateKey();
        setState(draft => {
            draft.vpnPortal.configured = true;
            draft.vpnPortal.wireguardPrivateKey = key;
        });
    };

    const upsertVpnPortalClient = (client: Omit<VpnPortalClient, 'uid'>, uid?: string) => {
        setState(draft => {
            draft.vpnPortal.configured = true;
            if (uid) {
                const idx = draft.vpnPortal.clients.findIndex(c => c.uid === uid);
                if (idx >= 0) {
                    draft.vpnPortal.clients[idx] = { ...client, uid };
                    return;
                }
            }
            draft.vpnPortal.clients.push({ ...client, uid: nextUid('wgclient') });
        });
    };

    const removeVpnPortalClient = (uid: string) => {
        setState(draft => {
            draft.vpnPortal.clients = draft.vpnPortal.clients.filter(c => c.uid !== uid);
        });
    };

    // Peers & Shared Nodes
    const upsertPeer = (peer: Omit<PeerNode, 'uid'>, uid?: string) => {
        setState(draft => {
            if (uid) {
                const idx = draft.peers.findIndex(p => p.uid === uid);
                if (idx >= 0) {
                    draft.peers[idx] = { ...peer, uid };
                    return;
                }
            }
            draft.peers.push({ ...peer, uid: nextUid('peer') });
        });
    };

    const removePeer = (uid: string) => {
        setState(draft => {
            draft.peers = draft.peers.filter(p => p.uid !== uid);
        });
    };

    const addSharedNodes = (nodes: readonly BuiltinSharedNode[]) => {
        setState(draft => {
            const existingUrls = new Set(draft.peers.map(p => p.url));
            for (const node of nodes) {
                if (!existingUrls.has(node.url)) {
                    existingUrls.add(node.url);
                    draft.peers.push({
                        uid: nextUid('peer'),
                        name: node.name,
                        url: node.url,
                        publicKey: ''
                    });
                }
            }
        });
    };

    // Listeners & Mapped Listeners
    const upsertListener = (list: 'listeners' | 'mappedListeners', uri: string, uid?: string) => {
        setState(draft => {
            const target = draft[list];
            if (uid) {
                const idx = target.findIndex(item => item.uid === uid);
                if (idx >= 0) {
                    target[idx] = { uid, uri };
                    return;
                }
            }
            if (!target.some(item => item.uri === uri)) {
                target.push({ uid: nextUid(list === 'listeners' ? 'listener' : 'mapped'), uri });
            }
        });
    };

    const removeListener = (list: 'listeners' | 'mappedListeners', uid: string) => {
        setState(draft => {
            draft[list] = draft[list].filter(item => item.uid !== uid);
        });
    };

    // Proxy Networks
    const upsertProxyNetwork = (proxy: Omit<ProxyNetwork, 'uid'>, uid?: string) => {
        setState(draft => {
            if (uid) {
                const idx = draft.proxyNetworks.findIndex(p => p.uid === uid);
                if (idx >= 0) {
                    draft.proxyNetworks[idx] = { ...proxy, uid };
                    return;
                }
            }
            draft.proxyNetworks.push({ ...proxy, uid: nextUid('proxy') });
        });
    };

    const removeProxyNetwork = (uid: string) => {
        setState(draft => {
            draft.proxyNetworks = draft.proxyNetworks.filter(p => p.uid !== uid);
        });
    };

    // Magic DNS domain & static zones
    const setDnsDomain = (domain: string) => {
        setState(draft => {
            draft.dns.domain = domain;
            draft.flags.dnsZone = domain.trim();
        });
    };

    const upsertDnsZone = (zone: DnsZoneInput, uid?: string) => {
        setState(draft => {
            if (uid) {
                const idx = draft.dns.zones.findIndex(z => z.uid === uid);
                if (idx >= 0) {
                    draft.dns.zones[idx].origin = zone.origin;
                    draft.dns.zones[idx].ttl = zone.ttl;
                    return;
                }
            }
            draft.dns.zones.push({
                uid: nextUid('dnszone'),
                origin: zone.origin,
                ttl: zone.ttl,
                records: []
            });
        });
    };

    const removeDnsZone = (uid: string) => {
        setState(draft => {
            draft.dns.zones = draft.dns.zones.filter(z => z.uid !== uid);
        });
    };

    const upsertDnsRecord = (zoneUid: string, record: Omit<DnsRecord, 'uid'>, recordUid?: string) => {
        setState(draft => {
            const zone = draft.dns.zones.find(z => z.uid === zoneUid);
            if (!zone) {
                return;
            }
            if (recordUid) {
                const idx = zone.records.findIndex(r => r.uid === recordUid);
                if (idx >= 0) {
                    zone.records[idx] = { ...record, uid: recordUid };
                    return;
                }
            }
            zone.records.push({ ...record, uid: nextUid('dnsrec') });
        });
    };

    const removeDnsRecord = (zoneUid: string, recordUid: string) => {
        setState(draft => {
            const zone = draft.dns.zones.find(z => z.uid === zoneUid);
            if (!zone) {
                return;
            }
            zone.records = zone.records.filter(r => r.uid !== recordUid);
        });
    };

    // Managed Credentials
    const upsertCredential = (cred: Omit<ManagedCredential, 'uid'>, uid?: string) => {
        setState(draft => {
            if (uid) {
                const idx = draft.managedCredentials.findIndex(c => c.uid === uid);
                if (idx >= 0) {
                    draft.managedCredentials[idx] = { ...cred, uid };
                    return;
                }
            }
            draft.managedCredentials.push({ ...cred, uid: nextUid('cred') });
        });
    };

    const removeCredential = (uid: string) => {
        setState(draft => {
            draft.managedCredentials = draft.managedCredentials.filter(c => c.uid !== uid);
        });
    };

    // Presets, Optimizers, Import, Export, Reset
    const applyPreset = (id: PresetId) => {
        const preset = PRESET_DEFINITIONS.find(p => p.id === id);
        if (!preset) {
            return;
        }
        const keep = preserveIdentity();
        setState(draft => {
            preset.apply(draft, keep);
        });
        setActivePresetId(id);
        setUnknownKeyCount(0);
        notify(strings().presets.appliedMessage.replace('{name}', strings().presets.items[id].title));
    };

    const applyOptimizer = (id: OptimizerId) => {
        const opt = OPTIMIZER_DEFINITIONS.find(o => o.id === id);
        if (!opt) {
            return;
        }
        setState(draft => {
            opt.apply(draft);
        });
        notify(strings().presets.optimizedMessage.replace('{name}', strings().presets.optimizers[id].label));
    };

    const importToml = (tomlText: string) => {
        const { state: parsed, unknownKeyCount: extraCount } = parseEasyTierToml(tomlText);
        setState(draft => {
            Object.assign(draft, parsed);
        });
        setActivePresetId(null);
        setUnknownKeyCount(extraCount);
        setShowAllErrors(true);
        notify(strings().page.importedToml);
    };

    const resetConfig = () => {
        setState(draft => {
            Object.assign(draft, createDefaultEditorState());
        });
        setActivePresetId(null);
        setUnknownKeyCount(0);
        setShowAllErrors(false);
        notify(strings().page.resetDone);
    };

    const copyToml = (): boolean => {
        if (errorEntries().length > 0) {
            focusFirstInvalidField();
            return false;
        }
        if (typeof navigator === 'undefined' || !navigator.clipboard) {
            return false;
        }
        navigator.clipboard.writeText(tomlOutput()).then(
            () => {
                notify(strings().page.copiedToml);
            },
            () => {}
        );
        return true;
    };

    const downloadToml = (): boolean => {
        if (errorEntries().length > 0) {
            focusFirstInvalidField();
            return false;
        }
        if (typeof document === 'undefined') {
            return false;
        }
        const slug = (state.networkName.trim() || 'easytier')
            .toLowerCase()
            .replace(/[^a-z0-9._-]+/g, '-')
            .replace(/^-+|-+$/g, '');
        const filename = `${slug || 'easytier'}.toml`;
        const blob = new Blob([tomlOutput()], { type: 'application/toml;charset=utf-8' });
        const url = URL.createObjectURL(blob);
        const link = document.createElement('a');
        link.href = url;
        link.download = filename;
        document.body.appendChild(link);
        link.click();
        link.remove();
        URL.revokeObjectURL(url);
        notify(strings().page.downloadedToml.replace('{filename}', filename));
        return true;
    };

    const copyText = (text: string, message: string): void => {
        if (!text || typeof navigator === 'undefined' || !navigator.clipboard) {
            return;
        }
        navigator.clipboard.writeText(text).then(
            () => {
                notify(message);
            },
            () => {}
        );
    };

    const existingDnsOrigins = createMemo(() => state.dns.zones.map(z => normalizeDnsName(z.origin)));

    return {
        state,
        setState,
        activeTab,
        setActiveTab,
        preserveIdentity,
        setPreserveIdentity,
        activePresetId,
        showAllErrors,
        snackbarMessage,
        unknownKeyCount,
        notify,
        errors,
        errorEntries,
        basicErrorCount,
        advancedErrorCount,
        tomlOutput,
        existingDnsOrigins,
        jumpToField,
        focusFirstInvalidField,
        generateSecret,
        setSecureMode,
        generateKeyPair,
        setPrivateKey,
        setVpnPortalEnabled,
        generateWireguardKey,
        upsertVpnPortalClient,
        removeVpnPortalClient,
        upsertPeer,
        removePeer,
        addSharedNodes,
        upsertListener,
        removeListener,
        upsertProxyNetwork,
        removeProxyNetwork,
        setDnsDomain,
        upsertDnsZone,
        removeDnsZone,
        upsertDnsRecord,
        removeDnsRecord,
        upsertCredential,
        removeCredential,
        applyPreset,
        applyOptimizer,
        importToml,
        resetConfig,
        copyToml,
        downloadToml,
        copyText
    };
}

export type ConfigEditorController = ReturnType<typeof createConfigEditorController>;
