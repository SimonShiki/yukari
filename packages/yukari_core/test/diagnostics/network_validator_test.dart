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

  test('validates tuning bounds, managed credentials, reserved optional keys, and redacts URIs', () {
    final base = Network()
      ..flags = (NetworkFlags()
        ..foreignRelayBpsLimit = 0
        ..instanceReceiveBpsLimit = 0
        ..socketMark = -1)
      ..socks5Proxy = Uri.parse('socks5://alice:s3cr3t@bad_host:1080/path')
      ..nodes = [
        Node(
          name: 'p1',
          url: Uri.parse('tcp://alice:p33r@127.0.0.1:0'),
        ),
      ]
      ..listeners = ['tcp://alice:l1st3n@:11010']
      ..mappedListeners = [Uri.parse('tcp://alice:m4p@1.2.3.4:0')]
      ..managedCredentials = [
        ManagedCredential(
          id: ' ',
          secret: '',
          expiryUnix: -5,
          allowedProxyCidrs: ['', 'bad-cidr'],
        ),
      ]
      ..additionalConfiguration = {'ipv4': '10.0.0.1/24'}
      ..additionalFlags = {'socket_mark': 1};

    final issues = validateNetworkFields(base);
    final fields = issues.map((e) => e.field).toSet();
    final joined = issues.map((e) => e.message).join('\n');

    expect(fields, containsAll([
      'socks5Proxy',
      'flags.foreignRelayBpsLimit',
      'flags.instanceReceiveBpsLimit',
      'flags.socketMark',
      'nodes',
      'listeners',
      'mappedListeners',
      'managedCredentials.id',
      'managedCredentials.secret',
      'managedCredentials.expiryUnix',
      'managedCredentials.allowedProxyCidrs',
      'additionalConfiguration',
    ]));
    expect(joined, isNot(contains('s3cr3t')));
    expect(joined, isNot(contains('p33r')));
    expect(joined, isNot(contains('l1st3n')));
    expect(joined, isNot(contains('m4p')));
  });
}
