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

  test(
    'reports invalid CIDR, MTU, DNS zone, private key and reserved keys',
    () {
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

      expect(
        fields,
        containsAll([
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
        ]),
      );
    },
  );

  test('validates tuning bounds, managed credentials, reserved optional keys, and redacts URIs', () {
    final base = Network()
      ..flags = (NetworkFlags()
        ..foreignRelayBpsLimit = 0
        ..instanceReceiveBpsLimit = 0
        ..socketMark = -1)
      ..socks5Proxy = Uri.parse('socks5://alice:s3cr3t@bad_host:1080/path')
      ..nodes = [
        Node(name: 'p1', url: Uri.parse('tcp://alice:p33r@127.0.0.1:0')),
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
      ..additionalConfiguration = {'ipv4': '10.0.0.1/24'};

    final issues = validateNetworkFields(base);
    final fields = issues.map((e) => e.field).toSet();
    final joined = issues.map((e) => e.message).join('\n');

    expect(
      fields,
      containsAll([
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
      ]),
    );
    expect(joined, isNot(contains('s3cr3t')));
    expect(joined, isNot(contains('p33r')));
    expect(joined, isNot(contains('l1st3n')));
    expect(joined, isNot(contains('m4p')));
  });

  test('validates ACL config and accepts valid full ACL', () {
    final valid = Network()
      ..acl = AclConfig(
        group: AclGroupInfo(
          declares: [AclGroupIdentity(groupName: 'ops', groupSecret: 'secret')],
          members: ['ops'],
        ),
        chains: [
          AclChain(
            name: 'in_chain',
            chainType: AclChainType.inbound,
            defaultAction: AclAction.drop,
            rules: [
              AclRule(
                name: 'allow_web',
                priority: 65535,
                protocol: AclProtocol.tcp,
                action: AclAction.allow,
                sourceIps: ['10.0.0.0/24', '10.0.0.5', 'fd00::1'],
                destinationIps: ['fd00::/64'],
                ports: ['80', '443', '8000-8100'],
                sourcePorts: ['1024-65535'],
                sourceGroups: ['ops'],
                destinationGroups: ['web'],
                rateLimit: 100,
                burstLimit: 10,
                stateful: true,
              ),
            ],
          ),
        ],
      );
    expect(validateNetworkFields(valid), isEmpty);

    final invalid = Network()
      ..acl = AclConfig(
        group: AclGroupInfo(
          declares: [
            AclGroupIdentity(groupName: ' '),
            AclGroupIdentity(groupName: 'dup'),
            AclGroupIdentity(groupName: 'dup'),
          ],
          members: [''],
        ),
        chains: [
          AclChain(
            name: '  ',
            chainType: AclChainType.inbound,
            rules: [
              AclRule(
                priority: -1,
                sourceIps: ['', 'bad-ip'],
                destinationIps: ['10.0.0.0/99'],
                ports: ['0', '9000-8000', 'http'],
                sourcePorts: ['70000'],
                sourceGroups: [''],
                destinationGroups: ['  '],
                rateLimit: 10,
                burstLimit: 0,
              ),
              AclRule(priority: 65536, rateLimit: -5, burstLimit: -1),
            ],
          ),
        ],
      );

    final fields = validateNetworkFields(invalid).map((e) => e.field).toSet();
    expect(
      fields,
      containsAll([
        'acl.group.declares.groupName',
        'acl.group.members',
        'acl.chains.name',
        'acl.chains.rules.priority',
        'acl.chains.rules.sourceIps',
        'acl.chains.rules.destinationIps',
        'acl.chains.rules.ports',
        'acl.chains.rules.sourcePorts',
        'acl.chains.rules.sourceGroups',
        'acl.chains.rules.destinationGroups',
        'acl.chains.rules.rateLimit',
        'acl.chains.rules.burstLimit',
      ]),
    );
  });

  test('validates DHCPv6 CIDR prefix ranges matching EasyTier', () {
    expect(
      validateNetworkFields(
        Network()
          ..dhcpv6 = true
          ..dhcpIpv6Cidr = 'fe80::/64',
      ).map((e) => e.field),
      contains('dhcpIpv6Cidr'),
    );
    expect(
      validateNetworkFields(
        Network()
          ..dhcpv6 = true
          ..dhcpIpv6Cidr = '2001:db8::/64',
      ),
      isEmpty,
    );
    expect(
      validateNetworkFields(
        Network()
          ..dhcpv6 = true
          ..dhcpIpv6Cidr = 'fd6b:8c2d:91e4::/64',
      ),
      isEmpty,
    );
  });
}
