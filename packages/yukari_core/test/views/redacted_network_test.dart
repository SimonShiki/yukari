import 'dart:convert';

import 'package:test/test.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/easytier_config_serializer.dart';
import 'package:yukari_core/views/redacted_network.dart';

void main() {
  final privateKey32 = base64Encode(List<int>.filled(32, 7));

  Network sampleWithSecrets() => Network()
    ..networkName = 'secret-net'
    ..networkSecret = 'SENTINEL_NETWORK_SECRET'
    ..vpnPortal = VpnPortal(
      wireguardListen: '0.0.0.0:22022',
      wireguardPrivateKey: 'SENTINEL_WG_PRIVATE_KEY',
      clients: [VpnPortalClient(name: 'phone', virtualIp: '10.14.14.2/24')],
    )
    ..secureMode = SecureMode(
      enabled: true,
      localPrivateKey: privateKey32,
      localPublicKey: 'PUBLIC_KEY_OK',
    )
    ..managedCredentials = [
      ManagedCredential(
        id: 'cred-1',
        secret: 'SENTINEL_CRED_SECRET',
        expiryUnix: 1900000000,
        groups: const ['ops'],
        allowRelay: true,
        allowedProxyCidrs: const ['10.0.0.0/24'],
        reusable: false,
      ),
    ];

  test('redactNetworkJson removes all 4 secret types and keeps metadata', () {
    final json = redactNetworkJson(sampleWithSecrets());
    final encoded = jsonEncode(json);

    expect(encoded, isNot(contains('SENTINEL_NETWORK_SECRET')));
    expect(encoded, isNot(contains('SENTINEL_WG_PRIVATE_KEY')));
    expect(encoded, isNot(contains(privateKey32)));
    expect(encoded, isNot(contains('SENTINEL_CRED_SECRET')));

    expect(json['hasSecret'], isTrue);
    expect(json.containsKey('networkSecret'), isFalse);

    final portal = json['vpnPortal'] as Map<String, Object?>;
    expect(portal['hasPrivateKey'], isTrue);
    expect(portal.containsKey('wireguardPrivateKey'), isFalse);

    final secure = json['secureMode'] as Map<String, Object?>;
    expect(secure, {'enabled': true, 'localPublicKey': 'PUBLIC_KEY_OK'});

    final creds = json['managedCredentials'] as List<Object?>;
    expect(creds, [
      {
        'id': 'cred-1',
        'expiryUnix': 1900000000,
        'groups': ['ops'],
        'allowRelay': true,
        'allowedProxyCidrs': ['10.0.0.0/24'],
        'reusable': false,
      },
    ]);
  });

  test('toEasyTierToml omits secrets when includeSecrets is false', () {
    final net = sampleWithSecrets();
    final redactedToml = net.toEasyTierToml(includeSecrets: false);
    final fullToml = net.toEasyTierToml(includeSecrets: true);

    expect(redactedToml, isNot(contains('SENTINEL_NETWORK_SECRET')));
    expect(redactedToml, isNot(contains('SENTINEL_WG_PRIVATE_KEY')));
    expect(redactedToml, isNot(contains(privateKey32)));
    expect(redactedToml, isNot(contains('SENTINEL_CRED_SECRET')));
    expect(redactedToml, contains('PUBLIC_KEY_OK'));
    expect(redactedToml, contains('cred-1'));

    expect(fullToml, contains('SENTINEL_NETWORK_SECRET'));
    expect(fullToml, contains('SENTINEL_WG_PRIVATE_KEY'));
    expect(fullToml, contains(privateKey32));
    expect(fullToml, contains('SENTINEL_CRED_SECRET'));
  });
}
