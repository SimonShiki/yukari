import 'package:test/test.dart';
import 'package:toml/toml.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/easytier_acl_parser.dart';
import 'package:yukari_core/utils/toml_table_reader.dart';

void main() {
  group('AclConfig and sub-models', () {
    test('round-trips every field and enum through JSON and TOML', () {
      final config = AclConfig(
        group: AclGroupInfo(
          declares: [
            AclGroupIdentity(groupName: 'admin', groupSecret: 'sec-admin'),
            AclGroupIdentity(groupName: 'guest', groupSecret: 'sec-guest'),
          ],
          members: ['admin'],
        ),
        chains: [
          AclChain(
            name: 'inbound_chain',
            chainType: AclChainType.inbound,
            description: 'Inbound policy',
            enabled: true,
            defaultAction: AclAction.drop,
            rules: [
              AclRule(
                name: 'allow_web',
                description: 'HTTP/S',
                priority: 1000,
                enabled: true,
                protocol: AclProtocol.tcp,
                ports: ['80', '443', '8000-8100'],
                sourceIps: ['10.0.0.0/24', '10.0.0.5'],
                destinationIps: ['fd00::/64', 'fd00::2'],
                sourcePorts: ['1024-65535'],
                action: AclAction.allow,
                rateLimit: 100,
                burstLimit: 200,
                stateful: true,
                sourceGroups: ['admin'],
                destinationGroups: ['web'],
              ),
              AclRule(
                name: 'allow_udp',
                priority: 500,
                enabled: false,
                protocol: AclProtocol.udp,
                action: AclAction.allow,
              ),
              AclRule(
                name: 'noop_icmp',
                protocol: AclProtocol.icmp,
                action: AclAction.noop,
              ),
              AclRule(
                name: 'drop_icmpv6',
                protocol: AclProtocol.icmpv6,
                action: AclAction.drop,
              ),
              AclRule(
                name: 'any_rule',
                protocol: AclProtocol.any,
                action: AclAction.allow,
              ),
              AclRule(
                name: 'unspec_rule',
                protocol: AclProtocol.unspecified,
                action: AclAction.noop,
              ),
            ],
          ),
          AclChain(
            name: 'outbound_chain',
            chainType: AclChainType.outbound,
            enabled: true,
            defaultAction: AclAction.allow,
          ),
          AclChain(
            name: 'forward_chain',
            chainType: AclChainType.forward,
            enabled: false,
            defaultAction: AclAction.noop,
          ),
        ],
      );

      final json = config.toJson();
      final fromJson = AclConfig.fromJson(json);
      expect(fromJson.toJson(), json);

      final toml = TomlDocument.fromMap({'acl': json}).toString();
      final fromToml = parseEasyTierAcl(
        TomlDocument.parse(toml).toMap()['acl'] as Map<dynamic, dynamic>,
      );
      expect(fromToml.toJson(), json);

      final redacted = config.toJson(includeSecrets: false);
      final declares =
          ((redacted['acl_v1'] as Map)['group'] as Map)['declares'] as List;
      expect((declares.first as Map).containsKey('group_secret'), isFalse);
      expect((declares.first as Map)['group_name'], 'admin');
    });

    test('parses integer enums, camelCase JSON, empty table, and proto3 omitted enabled', () {
      final fromIntToml = parseEasyTierAcl({
        'acl_v1': {
          'chains': [
            {
              'name': 'in',
              'chain_type': 1,
              'default_action': 2,
              'rules': [
                {'name': 'r0', 'action': 1, 'protocol': 5},
              ],
            },
            {'name': 'out', 'chain_type': 2, 'default_action': 1},
            {'name': 'fwd', 'chain_type': 3, 'default_action': 0},
          ],
        },
      });
      expect(fromIntToml.chains[0].chainType, AclChainType.inbound);
      expect(fromIntToml.chains[0].defaultAction, AclAction.drop);
      expect(fromIntToml.chains[0].enabled, isFalse);
      expect(fromIntToml.chains[0].rules.single.enabled, isFalse);
      expect(fromIntToml.chains[0].rules.single.protocol, AclProtocol.any);
      expect(fromIntToml.chains[1].chainType, AclChainType.outbound);
      expect(fromIntToml.chains[2].chainType, AclChainType.forward);

      final fromCamel = AclConfig.fromJson({
        'aclV1': {
          'group': {
            'declares': [
              {'groupName': 'ops', 'groupSecret': 's'},
            ],
            'members': ['ops'],
          },
          'chains': [
            {
              'name': 'c1',
              'chainType': 'Outbound',
              'defaultAction': 'Allow',
              'rules': [
                {
                  'name': 'r1',
                  'sourceIps': ['10.0.0.1'],
                  'destinationIps': ['10.0.0.2'],
                  'sourcePorts': ['8080'],
                  'rateLimit': 10,
                  'burstLimit': 20,
                  'sourceGroups': ['ops'],
                  'destinationGroups': ['db'],
                },
              ],
            },
          ],
        },
      });
      expect(fromCamel.group!.declares.single.groupName, 'ops');
      expect(fromCamel.group!.declares.single.groupSecret, 's');
      expect(fromCamel.chains.single.enabled, isFalse);
      expect(fromCamel.chains.single.rules.single.enabled, isFalse);
      expect(fromCamel.chains.single.rules.single.rateLimit, 10);
      expect(fromCamel.chains.single.rules.single.burstLimit, 20);
      expect(fromCamel.chains.single.rules.single.sourceGroups, ['ops']);
      expect(fromCamel.chains.single.rules.single.destinationGroups, ['db']);

      expect(parseEasyTierAcl(const {}).chains, isEmpty);
      expect(parseEasyTierAcl(const {}).group, isNull);
      expect(AclConfig.fromJson(const {}).chains, isEmpty);
      expect(AclConfig.fromJson({'acl_v1': null}).chains, isEmpty);

      final unwrapped = AclConfig.fromJson({
        'chains': [
          {'name': 'c', 'chain_type': 'Forward', 'enabled': true},
        ],
      });
      expect(unwrapped.chains.single.chainType, AclChainType.forward);
    });

    test('copy isolates nested lists and objects in both directions', () {
      final original = AclConfig(
        group: AclGroupInfo(
          declares: [AclGroupIdentity(groupName: 'g1', groupSecret: 's1')],
          members: ['g1'],
        ),
        chains: [
          AclChain(
            name: 'c1',
            chainType: AclChainType.inbound,
            rules: [
              AclRule(
                name: 'r1',
                ports: ['80'],
                sourceIps: ['10.0.0.0/8'],
                sourceGroups: ['g1'],
              ),
            ],
          ),
        ],
      );
      final cloned = original.copy();
      cloned.group!.declares.single.groupSecret = 'changed';
      cloned.group!.members.add('g2');
      cloned.chains.single.rules.single.ports.add('443');
      cloned.chains.single.rules.single.sourceGroups.add('g2');

      expect(original.group!.declares.single.groupSecret, 's1');
      expect(original.group!.members, ['g1']);
      expect(original.chains.single.rules.single.ports, ['80']);
      expect(original.chains.single.rules.single.sourceGroups, ['g1']);
    });

    test('TOML parser rejects unknown keys, bad types, invalid enums, and missing chain_type', () {
      expect(
        () => parseEasyTierAcl({'unexpected': true}),
        throwsFormatException,
      );
      expect(
        () => parseEasyTierAcl({
          'acl_v1': {'extra': 1},
        }),
        throwsFormatException,
      );
      expect(
        () => parseEasyTierAcl({
          'acl_v1': {
            'group': {'extra': 1},
          },
        }),
        throwsFormatException,
      );
      expect(
        () => parseEasyTierAcl({
          'acl_v1': {
            'group': {
              'declares': [
                {'group_name': 'g', 'extra': 1},
              ],
            },
          },
        }),
        throwsFormatException,
      );
      expect(
        () => parseEasyTierAcl({
          'acl_v1': {
            'chains': [
              {'name': 'missing-type'},
            ],
          },
        }),
        throwsFormatException,
      );
      expect(
        () => parseEasyTierAcl({
          'acl_v1': {
            'chains': [
              {'name': 'bad-type', 'chain_type': 'Sideways'},
            ],
          },
        }),
        throwsFormatException,
      );
      expect(
        () => parseEasyTierAcl({
          'acl_v1': {
            'chains': [
              {'name': 'extra-key', 'chain_type': 'Inbound', 'foo': 1},
            ],
          },
        }),
        throwsFormatException,
      );
      expect(
        () => parseEasyTierAcl({
          'acl_v1': {
            'chains': [
              {
                'name': 'bad-rule',
                'chain_type': 'Inbound',
                'rules': [
                  {'name': 'r', 'protocol': 'SCTP'},
                ],
              },
            ],
          },
        }),
        throwsFormatException,
      );
      expect(
        () => parseEasyTierAcl({
          'acl_v1': {
            'chains': [
              {
                'name': 'bad-rule-key',
                'chain_type': 'Inbound',
                'rules': [
                  {'name': 'r', 'unknown': true},
                ],
              },
            ],
          },
        }),
        throwsFormatException,
      );
      expect(
        () => parseEasyTierAcl({
          'acl_v1': {
            'chains': [
              {
                'name': 'bad-rule-type',
                'chain_type': 'Inbound',
                'rules': [
                  {'name': 'r', 'priority': 'high'},
                ],
              },
            ],
          },
        }),
        throwsFormatException,
      );
      expect(
        () => AclConfig.fromJson({
          'acl_v1': {
            'chains': [
              {
                'name': 'c',
                'chain_type': 'Inbound',
                'rules': [
                  {'action': 'Explode'},
                ],
              },
            ],
          },
        }),
        throwsFormatException,
      );
    });

    test(
      'parseEasyTierAcl accepts string uint32s; fromJson and optInt are strict',
      () {
        final rule = parseEasyTierAcl({
          'acl_v1': {
            'chains': [
              {
                'name': 'c',
                'chain_type': 'Inbound',
                'rules': [
                  {
                    'name': 'r',
                    'priority': '42',
                    'rate_limit': '100',
                    'burst_limit': '250',
                  },
                ],
              },
            ],
          },
        }).chains.single.rules.single;
        expect(
          (rule.priority, rule.rateLimit, rule.burstLimit),
          (42, 100, 250),
        );
        expect(
          () => AclRule.fromJson({'name': 's', 'priority': '42'}),
          throwsFormatException,
        );
        expect(optInt('42', 'field', allowStringInt: true), 42);
        for (final (raw, allow) in [
          ('42', false),
          ('0x10', true),
          ('-1', true),
        ]) {
          expect(
            () => optInt(raw, 'field', allowStringInt: allow),
            throwsFormatException,
          );
        }
      },
    );
  });

  group('AclStats', () {
    test('parses EasyTier serde JSON with string uint64s, SocketAddr, and state enums', () {
      final raw = <String, Object?>{
        'acl_stats': {
          'global': {
            'CacheMaxSize': '1024',
            'CacheSize': 7,
            'PacketsAllowed': '42',
          },
          'rules': [
            {
              'rule': {
                'name': 'allow_ssh',
                'action': 'Allow',
                'protocol': 'TCP',
                'ports': ['22'],
                'enabled': true,
              },
              'stat': {'packet_count': '12', 'byte_count': '3456'},
            },
            {
              'rule': {'name': 'omitted_defaults'},
              'stat': <String, Object?>{},
            },
          ],
          'conn_track': [
            {
              'src_addr': {
                'ipv4': {'addr': 0x0a000001},
                'port': 54321,
              },
              'dst_addr': {
                'ipv4': {'addr': 0x0a000002},
                'port': 443,
              },
              'protocol': 'TCP',
              'state': 'Established',
              'created_at': '1710000000',
              'last_seen': 1710000010,
              'packet_count': '12',
              'byte_count': '3456',
            },
            {
              'src_addr': {
                'ipv6': {
                  'part1': 0xfd000000,
                  'part2': 0,
                  'part3': 0,
                  'part4': 1,
                },
                'port': 8080,
              },
              'dst_addr': {
                'ipv6': {
                  'part1': 0xfd000000,
                  'part2': 0,
                  'part3': 0,
                  'part4': 2,
                },
                'port': 0,
              },
              'protocol': 2,
              'state': 2,
            },
            {
              'src_addr': '10.1.0.3',
              'dst_addr': '10.1.0.4:53',
              'protocol': 'UDP',
              'state': 3,
            },
          ],
        },
      };

      final stats = AclStats.fromJson(raw);
      expect(stats.isEmpty, isFalse);
      expect(stats.global, {
        'CacheMaxSize': 1024,
        'CacheSize': 7,
        'PacketsAllowed': 42,
      });
      expect(stats.rules, hasLength(2));
      expect(stats.rules[0].rule.name, 'allow_ssh');
      expect(stats.rules[0].packetCount, 12);
      expect(stats.rules[0].byteCount, 3456);
      expect(stats.rules[1].rule.enabled, isFalse);
      expect(stats.rules[1].packetCount, 0);
      expect(stats.rules[1].byteCount, 0);

      expect(stats.connTrack, hasLength(3));
      expect(stats.connTrack[0].srcAddr, '10.0.0.1:54321');
      expect(stats.connTrack[0].dstAddr, '10.0.0.2:443');
      expect(stats.connTrack[0].state, 'Established');
      expect(stats.connTrack[0].createdAt, 1710000000);
      expect(stats.connTrack[0].lastSeen, 1710000010);
      expect(stats.connTrack[1].srcAddr, '[fd00::1]:8080');
      expect(stats.connTrack[1].dstAddr, 'fd00::2');
      expect(stats.connTrack[1].protocol, AclProtocol.udp);
      expect(stats.connTrack[1].state, 'Related');
      expect(stats.connTrack[2].srcAddr, '10.1.0.3');
      expect(stats.connTrack[2].dstAddr, '10.1.0.4:53');
      expect(stats.connTrack[2].state, 'Invalid');

      final roundTrip = AclStats.fromJson(stats.toJson());
      expect(roundTrip.toJson(), stats.toJson());
      expect(const AclStats().isEmpty, isTrue);
    });
  });
}
