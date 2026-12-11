import 'dart:convert';

import 'package:test/test.dart';
import 'package:yukari_core/diagnostics/network_validator.dart';
import 'package:yukari_core/models/models.dart';

void main() {
  test('accepts a valid default network', () {
    expect(validateNetworkFields(Network()), isEmpty);
  });

  test('accepts port 0 on listeners but rejects port 0 on mappedListeners', () {
    final withDynamicListener = Network()
      ..listeners = ['tcp://0.0.0.0:0', 'udp://[::]:0'];
    expect(validateNetworkFields(withDynamicListener), isEmpty);

    final withDynamicMapped = Network()
      ..mappedListeners = [Uri.parse('tcp://1.2.3.4:0')];
    final issues = validateNetworkFields(withDynamicMapped);
    expect(issues.map((e) => e.field), contains('mappedListeners'));
  });

  test('reports invalid CIDR, MTU, DNS zone, private key and reserved keys', () {
    final invalid = Network()
      ..networkName = '  '
      ..hostname = 'a' * 33
      ..ipv4 = 'not-a-cidr'
      ..dhcpIpv4Cidr = '10.0.0.0/31'
      ..flags = (NetworkFlags()
        ..mtu = 100
        ..multiThreadCount = 0
        ..quicListenPort = 70000)
      ..dns = DnsConfig(
        domain: '-bad.zone',
        zones: [
          DnsZone(
            origin: 'bad..zone',
            records: [
              DnsRecord(name: '', type: DnsRecordType.a, value: 'not-ip'),
            ],
          ),
        ],
      )
      ..secureMode = SecureMode(localPrivateKey: base64Encode([1, 2, 3]))
      ..additionalConfiguration = {'hostname': 'conflict'};

    final issues = validateNetworkFields(invalid);
    final fields = issues.map((e) => e.field).toSet();

    expect(fields, containsAll([
      'networkName',
      'hostname',
      'ipv4',
      'dhcpIpv4Cidr',
      'flags.mtu',
      'flags.multiThreadCount',
      'flags.quicListenPort',
      'dns.domain',
      'dns.zones.origin',
      'dns.zones.records.name',
      'dns.zones.records.value',
      'secureMode.localPrivateKey',
      'additionalConfiguration',
    ]));
  });
}
