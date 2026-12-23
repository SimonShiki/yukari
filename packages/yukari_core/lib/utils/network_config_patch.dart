import '../diagnostics/acl_validator.dart';
import '../diagnostics/validation_rules.dart';
import '../models/models.dart';
import 'deep_equals.dart';
import 'network_config_patch_codec.dart';

/// How an edit to a running [Network] can be applied.
enum NetworkApplyKind { none, localOnly, hotPatch, restartRequired }

/// Result of planning how to apply a transition from one [Network] to another.
final class NetworkConfigPatchPlan {
  const NetworkConfigPatchPlan._(this.kind, [this.patch]);

  const NetworkConfigPatchPlan.none() : this._(NetworkApplyKind.none);
  const NetworkConfigPatchPlan.localOnly() : this._(NetworkApplyKind.localOnly);
  const NetworkConfigPatchPlan.restartRequired()
    : this._(NetworkApplyKind.restartRequired);
  const NetworkConfigPatchPlan.hotPatch(Map<String, Object?> patch)
    : this._(NetworkApplyKind.hotPatch, patch);

  final NetworkApplyKind kind;
  final Map<String, Object?>? patch;
}

/// Computes a fail-closed hot-patch plan from [previous] to [next].
///
/// Only fields explicitly projected onto a copy of [previous] are accepted as
/// local-only or hot-patchable; if `projected.sameConfigAs(next)` does not hold
/// at the end, the plan falls back to [NetworkApplyKind.restartRequired].
NetworkConfigPatchPlan planNetworkConfigPatch(Network previous, Network next) {
  if (previous.sameConfigAs(next)) return const NetworkConfigPatchPlan.none();

  final projected = previous.copy();
  final patch = <String, Object?>{};

  // Local-only setting persisted in networks.json without calling EasyTier.
  projected.autoStart = next.autoStart;

  if (previous.hostname != next.hostname) {
    patch['hostname'] = next.hostname ?? '';
    projected.hostname = next.hostname;
  }

  if (!_planNodes(previous, next, projected, patch)) {
    return const NetworkConfigPatchPlan.restartRequired();
  }

  if (!deepEquals(previous.mappedListeners, next.mappedListeners)) {
    final ops = diffPatchItems<Uri, String>(
      previous: previous.mappedListeners,
      next: next.mappedListeners,
      keyOf: (u) => u.toString(),
      build: (action, u) => {
        'action': action,
        'url': {'url': u.toString()},
      },
    );
    if (ops.isNotEmpty) patch['mapped_listeners'] = ops;
    projected.mappedListeners = [...next.mappedListeners];
  }

  if (!_planExitNodes(previous, next, projected, patch)) {
    return const NetworkConfigPatchPlan.restartRequired();
  }
  if (!_planProxyNetworks(previous, next, projected, patch)) {
    return const NetworkConfigPatchPlan.restartRequired();
  }
  if (!_planRoutes(previous, next, projected, patch)) {
    return const NetworkConfigPatchPlan.restartRequired();
  }
  if (!_planPortForwards(previous, next, projected, patch)) {
    return const NetworkConfigPatchPlan.restartRequired();
  }
  if (!_planAcl(previous, next, projected, patch)) {
    return const NetworkConfigPatchPlan.restartRequired();
  }

  if (previous.ipv6PublicAddressProvider != next.ipv6PublicAddressProvider) {
    patch['ipv6_public_addr_provider'] = next.ipv6PublicAddressProvider;
    projected.ipv6PublicAddressProvider = next.ipv6PublicAddressProvider;
  }
  if (previous.ipv6PublicAddressAuto != next.ipv6PublicAddressAuto) {
    patch['ipv6_public_addr_auto'] = next.ipv6PublicAddressAuto;
    projected.ipv6PublicAddressAuto = next.ipv6PublicAddressAuto;
  }
  if (previous.ipv6PublicAddressPrefix != next.ipv6PublicAddressPrefix) {
    patch['ipv6_public_addr_prefix'] = next.ipv6PublicAddressPrefix ?? '';
    projected.ipv6PublicAddressPrefix = next.ipv6PublicAddressPrefix;
  }

  if (previous.flags.disableRelayData != next.flags.disableRelayData) {
    patch['disable_relay_data'] = next.flags.disableRelayData;
    projected.flags.disableRelayData = next.flags.disableRelayData;
  }
  if (previous.flags.preferPeerRelay != next.flags.preferPeerRelay) {
    patch['prefer_peer_relay'] = next.flags.preferPeerRelay;
    projected.flags.preferPeerRelay = next.flags.preferPeerRelay;
  }

  _planDns(previous, next, projected, patch);
  _planVpnPortalClients(previous, next, projected, patch);

  if (!deepEquals(
    [for (final c in previous.managedCredentials) c.toJson()],
    [for (final c in next.managedCredentials) c.toJson()],
  )) {
    patch['managed_credentials'] = encodeManagedCredentials(
      next.managedCredentials,
    );
    projected.managedCredentials = [
      for (final c in next.managedCredentials)
        ManagedCredential.fromJson(c.toJson()),
    ];
  }

  // Fail-closed gate: ipv4, ipv6, dhcp*, listeners, networkName, networkSecret,
  // socks5Proxy, secureMode, stunServers*, credentialFile, netNamespace,
  // other flags, additional*, and any future field force a restart.
  if (!projected.sameConfigAs(next)) {
    return const NetworkConfigPatchPlan.restartRequired();
  }
  if (patch.isEmpty) return const NetworkConfigPatchPlan.localOnly();
  return NetworkConfigPatchPlan.hotPatch(patch);
}

bool _planNodes(
  Network previous,
  Network next,
  Network projected,
  Map<String, Object?> patch,
) {
  final prevKeys = <String, String?>{};
  for (final node in previous.nodes) {
    final url = node.url.toString();
    if (prevKeys.containsKey(url) && prevKeys[url] != node.publicKey) {
      return false;
    }
    prevKeys[url] = node.publicKey;
  }
  final nextKeys = <String, String?>{};
  for (final node in next.nodes) {
    final url = node.url.toString();
    if (nextKeys.containsKey(url) && nextKeys[url] != node.publicKey) {
      return false;
    }
    nextKeys[url] = node.publicKey;
  }

  for (final MapEntry(:key, :value) in nextKeys.entries) {
    if (!prevKeys.containsKey(key)) {
      if (value != null) return false;
    } else if (prevKeys[key] != value) {
      return false;
    }
  }

  final ops = diffPatchItems<Node, String>(
    previous: previous.nodes,
    next: next.nodes,
    keyOf: (n) => n.url.toString(),
    build: (action, n) => {
      'action': action,
      'url': {'url': n.url.toString()},
    },
  );
  if (ops.isNotEmpty) {
    for (final op in ops) {
      final url = (op['url'] as Map<String, Object?>)['url'] as String;
      if (!isValidNodeUrl(url)) return false;
    }
    patch['connectors'] = ops;
  }
  projected.nodes = [for (final n in next.nodes) n.copy()];
  return true;
}

bool _planExitNodes(
  Network previous,
  Network next,
  Network projected,
  Map<String, Object?> patch,
) {
  if (deepEquals(previous.exitNodes, next.exitNodes)) return true;
  for (final ip in [...previous.exitNodes, ...next.exitNodes]) {
    if (encodeIpAddr(ip) == null) return false;
  }
  final ops = diffPatchItems<String, String>(
    previous: previous.exitNodes,
    next: next.exitNodes,
    keyOf: (ip) => ip,
    build: (action, ip) => {'action': action, 'node': encodeIpAddr(ip)!},
  );
  if (ops.isNotEmpty) patch['exit_nodes'] = ops;
  projected.exitNodes = [...next.exitNodes];
  return true;
}

bool _planProxyNetworks(
  Network previous,
  Network next,
  Network projected,
  Map<String, Object?> patch,
) {
  if (deepEquals(
    [for (final p in previous.proxyNetworks) p.toJson()],
    [for (final p in next.proxyNetworks) p.toJson()],
  )) {
    return true;
  }
  String keyOf(ProxyNetwork p) => '${p.cidr}->${p.mappedCidr ?? ''}';
  final prevByKey = <String, List<ProxyNetwork>>{};
  for (final p in previous.proxyNetworks) {
    (prevByKey[keyOf(p)] ??= []).add(p);
  }
  final consumed = <String, Set<int>>{};
  for (final p in next.proxyNetworks) {
    final k = keyOf(p);
    final candidates = prevByKey[k] ?? const [];
    var matchedIndex = -1;
    for (var i = 0; i < candidates.length; i++) {
      if ((consumed[k]?.contains(i) ?? false)) continue;
      if (deepEquals(candidates[i].allow, p.allow)) {
        matchedIndex = i;
        break;
      }
    }
    if (matchedIndex >= 0) {
      (consumed[k] ??= {}).add(matchedIndex);
    } else if (p.allow.isNotEmpty || candidates.any((c) => c.allow.isNotEmpty)) {
      return false;
    }
  }
  for (final p in [...previous.proxyNetworks, ...next.proxyNetworks]) {
    if (ipv4NetworkPrefix(p.cidr) == null || encodeIpv4Inet(p.cidr) == null) {
      return false;
    }
    if (p.mappedCidr != null &&
        (ipv4NetworkPrefix(p.mappedCidr!) == null ||
            encodeIpv4Inet(p.mappedCidr!) == null)) {
      return false;
    }
  }
  final ops = diffPatchItems<ProxyNetwork, String>(
    previous: previous.proxyNetworks,
    next: next.proxyNetworks,
    keyOf: keyOf,
    build: (action, p) => {
      'action': action,
      'cidr': encodeIpv4Inet(p.cidr)!,
      if (p.mappedCidr != null) 'mapped_cidr': encodeIpv4Inet(p.mappedCidr!)!,
    },
  );
  if (ops.isNotEmpty) patch['proxy_networks'] = ops;
  projected.proxyNetworks = [
    for (final p in next.proxyNetworks) ProxyNetwork.fromJson(p.toJson()),
  ];
  return true;
}

bool _planRoutes(
  Network previous,
  Network next,
  Network projected,
  Map<String, Object?> patch,
) {
  if (deepEquals(previous.routes, next.routes)) return true;
  for (final r in [...previous.routes, ...next.routes]) {
    if (ipv4NetworkPrefix(r) == null || encodeIpv4Inet(r) == null) return false;
  }
  if (next.routes.isEmpty) {
    patch['enable_manual_routes'] = false;
    patch['routes'] = [
      {'action': 'CLEAR'},
    ];
  } else {
    patch['enable_manual_routes'] = true;
    final ops = diffPatchItems<String, String>(
      previous: previous.routes,
      next: next.routes,
      keyOf: (r) => r,
      build: (action, r) => {'action': action, 'cidr': encodeIpv4Inet(r)!},
    );
    if (ops.isNotEmpty) patch['routes'] = ops;
  }
  projected.routes = [...next.routes];
  return true;
}

bool _planPortForwards(
  Network previous,
  Network next,
  Network projected,
  Map<String, Object?> patch,
) {
  if (deepEquals(
    [for (final f in previous.portForwards) f.toJson()],
    [for (final f in next.portForwards) f.toJson()],
  )) {
    return true;
  }
  for (final f in [...previous.portForwards, ...next.portForwards]) {
    if (encodePortForwardPb(f) == null) return false;
  }
  final ops = diffPatchItems<PortForward, String>(
    previous: previous.portForwards,
    next: next.portForwards,
    keyOf: (f) =>
        '${f.protocol.toUpperCase()}|${f.bindAddress}|${f.destinationAddress}|${f.comment ?? ''}',
    build: (action, f) => {'action': action, 'cfg': encodePortForwardPb(f)!},
  );
  if (ops.isNotEmpty) patch['port_forwards'] = ops;
  projected.portForwards = [
    for (final f in next.portForwards) PortForward.fromJson(f.toJson()),
  ];
  return true;
}

bool _planAcl(
  Network previous,
  Network next,
  Network projected,
  Map<String, Object?> patch,
) {
  final aclPatch = <String, Object?>{};
  if (!deepEquals(previous.acl?.toJson(), next.acl?.toJson())) {
    if (next.acl case final nextAcl?) {
      if (validateAclConfig(nextAcl).isNotEmpty) return false;
      aclPatch['acl'] = encodeAclConfig(nextAcl);
      projected.acl = nextAcl.copy();
    } else {
      aclPatch['acl'] = const <String, Object?>{};
      projected.acl = null;
    }
  }
  if (!deepEquals(previous.tcpWhitelist, next.tcpWhitelist)) {
    for (final port in [...previous.tcpWhitelist, ...next.tcpWhitelist]) {
      if (!isValidPortRange(port)) return false;
    }
    final ops = diffPatchItems<String, String>(
      previous: previous.tcpWhitelist,
      next: next.tcpWhitelist,
      keyOf: (p) => p,
      build: (action, p) => {'action': action, 'value': p},
    );
    if (ops.isNotEmpty) aclPatch['tcp_whitelist'] = ops;
    projected.tcpWhitelist = [...next.tcpWhitelist];
  }
  if (!deepEquals(previous.udpWhitelist, next.udpWhitelist)) {
    for (final port in [...previous.udpWhitelist, ...next.udpWhitelist]) {
      if (!isValidPortRange(port)) return false;
    }
    final ops = diffPatchItems<String, String>(
      previous: previous.udpWhitelist,
      next: next.udpWhitelist,
      keyOf: (p) => p,
      build: (action, p) => {'action': action, 'value': p},
    );
    if (ops.isNotEmpty) aclPatch['udp_whitelist'] = ops;
    projected.udpWhitelist = [...next.udpWhitelist];
  }
  if (aclPatch.isNotEmpty) patch['acl'] = aclPatch;
  return true;
}

void _planDns(
  Network previous,
  Network next,
  Network projected,
  Map<String, Object?> patch,
) {
  final domainChanged = previous.effectiveDnsDomain != next.effectiveDnsDomain;
  final zonesChanged = !deepEquals(
    [for (final z in previous.dns?.zones ?? const <DnsZone>[]) z.toJson()],
    [for (final z in next.dns?.zones ?? const <DnsZone>[]) z.toJson()],
  );
  if (domainChanged || zonesChanged) {
    patch['dns'] = encodeDnsConfigRaw(next);
  }
  projected.dns = next.dns == null ? null : DnsConfig.fromJson(next.dns!.toJson());
  projected.flags.dnsZone = next.flags.dnsZone;
}

void _planVpnPortalClients(
  Network previous,
  Network next,
  Network projected,
  Map<String, Object?> patch,
) {
  final prev = previous.vpnPortal;
  final curr = next.vpnPortal;
  if (prev == null ||
      curr == null ||
      !prev.enabled ||
      !curr.enabled ||
      prev.wireguardListen != curr.wireguardListen ||
      prev.wireguardPrivateKey != curr.wireguardPrivateKey) {
    return;
  }
  if (deepEquals(
    [for (final c in prev.clients) c.toJson()],
    [for (final c in curr.clients) c.toJson()],
  )) {
    return;
  }
  final ops = diffPatchItems<VpnPortalClient, String>(
    previous: prev.clients,
    next: curr.clients,
    keyOf: (c) => '${c.name}|${c.virtualIp}|${c.groups.join(',')}',
    build: (action, c) => {
      'action': action,
      'client': {
        'name': c.name,
        'virtual_ip': c.virtualIp,
        'groups': c.groups,
      },
    },
  );
  if (ops.isNotEmpty) patch['vpn_portal_clients'] = ops;
  projected.vpnPortal!.clients = [
    for (final c in curr.clients) VpnPortalClient.fromJson(c.toJson()),
  ];
}
