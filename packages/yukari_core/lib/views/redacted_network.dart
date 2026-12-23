import '../models/network.dart';
import '../utils/redact_uri.dart';

/// Serializes [network] to JSON with all sensitive credentials redacted.
///
/// Redaction rules:
/// - `networkSecret` -> `hasSecret: bool`
/// - `vpnPortal.wireguardPrivateKey` -> `hasPrivateKey: bool`
/// - `secureMode.localPrivateKey` -> `hasPrivateKey: bool` (keeps `enabled`, `localPublicKey`)
/// - `managedCredentials[*].secret` -> removed (keeps remaining metadata)
/// - `acl.acl_v1.group.declares[*].group_secret` -> removed (keeps remaining ACL data)
/// - `socks5Proxy`, `nodes[*].url`, `listeners`, `mappedListeners` -> `userInfo` masked
Map<String, Object?> redactNetworkJson(Network network) {
  final json = network.toJson();

  final secret = json.remove('networkSecret') as String?;
  json['hasSecret'] = secret != null && secret.isNotEmpty;

  if (network.socks5Proxy case final proxy?) {
    json['socks5Proxy'] = redactUriCredentials(proxy).toString();
  }

  if (network.nodes.isNotEmpty) {
    json['nodes'] = [
      for (final node in network.nodes)
        <String, Object?>{
          'name': node.name,
          'url': redactUriCredentials(node.url).toString(),
          'publicKey': node.publicKey,
        },
    ];
  }

  if (network.listeners.isNotEmpty) {
    json['listeners'] = [
      for (final listener in network.listeners) redactUriString(listener),
    ];
  }

  if (network.mappedListeners.isNotEmpty) {
    json['mappedListeners'] = [
      for (final listener in network.mappedListeners)
        redactUriCredentials(listener).toString(),
    ];
  }

  if (network.vpnPortal case final portal?) {
    json['vpnPortal'] = <String, Object?>{
      'enabled': portal.enabled,
      'wireguardListen': portal.wireguardListen,
      'hasPrivateKey':
          portal.wireguardPrivateKey != null &&
          portal.wireguardPrivateKey!.isNotEmpty,
      'clients': [for (final client in portal.clients) client.toJson()],
    };
  }

  if (network.secureMode case final secure?) {
    json['secureMode'] = <String, Object?>{
      'enabled': secure.enabled,
      'hasPrivateKey':
          secure.localPrivateKey != null && secure.localPrivateKey!.isNotEmpty,
      'localPublicKey': secure.localPublicKey,
    };
  }

  if (network.acl case final acl?) {
    json['acl'] = acl.toJson(includeSecrets: false);
  }

  json['managedCredentials'] = [
    for (final cred in network.managedCredentials)
      <String, Object?>{
        'id': cred.id,
        'expiryUnix': cred.expiryUnix,
        'groups': List<String>.from(cred.groups),
        'allowRelay': cred.allowRelay,
        'allowedProxyCidrs': List<String>.from(cred.allowedProxyCidrs),
        'reusable': cred.reusable,
      },
  ];

  return json;
}
