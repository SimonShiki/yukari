import 'package:test/test.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/network_config_patch.dart';
import 'package:yukari_core/utils/network_config_patch_codec.dart';

void main() {
  group('network_config_patch_codec', () {
    test(
      'encodes IPv4 CIDR, IP addresses, socket addresses, and port forwards',
      () {
        expect(encodeIpv4Inet('192.168.1.0/24'), {
          'address': {'addr': 0xc0a80100},
          'network_length': 24,
        });
        expect(encodeIpv4Inet('fd00::/64'), isNull);
        expect(encodeIpAddr('10.144.0.2'), {
          'ipv4': {'addr': 0x0a900002},
        });
        expect(encodeIpAddr('fd00::2'), {
          'ipv6': {'part1': 0xfd000000, 'part2': 0, 'part3': 0, 'part4': 2},
        });
        expect(encodeSocketAddr('[::1]:8080'), {
          'ipv6': {'part1': 0, 'part2': 0, 'part3': 0, 'part4': 1},
          'port': 8080,
        });
        expect(
          encodePortForwardPb(
            PortForward(
              protocol: 'tcp',
              bindAddress: '127.0.0.1:8080',
              destinationAddress: '10.144.0.2:80',
              comment: 'web',
            ),
          ),
          {
            'bind_addr': {
              'ipv4': {'addr': 0x7f000001},
              'port': 8080,
            },
            'dst_addr': {
              'ipv4': {'addr': 0x0a900002},
              'port': 80,
            },
            'socket_type': 'TCP',
            'comment': 'web',
          },
        );
        expect(
          encodePortForwardPb(
            PortForward(
              protocol: 'icmp',
              bindAddress: '127.0.0.1:8080',
              destinationAddress: '10.144.0.2:80',
            ),
          ),
          isNull,
        );
      },
    );
  });

  group('planNetworkConfigPatch', () {
    test('returns none when configs match', () {
      final base = Network()..networkName = 'alpha';
      expect(
        planNetworkConfigPatch(base, base.copy()).kind,
        NetworkApplyKind.none,
      );
    });

    test('classifies autoStart and Node.name changes as localOnly', () {
      final prev = Network()
        ..nodes = [Node(name: 'p1', url: Uri.parse('tcp://1.2.3.4:11010'))];
      final next = prev.copy()
        ..autoStart = true
        ..nodes[0].name = 'renamed-peer';
      final plan = planNetworkConfigPatch(prev, next);
      expect(plan.kind, NetworkApplyKind.localOnly);
      expect(plan.patch, isNull);
    });

    test('hot-patches hostname, clearing to empty string when removed', () {
      final prev = Network()..hostname = 'host-a';
      final changed = prev.copy()..hostname = 'host-b';
      final cleared = prev.copy()..hostname = null;

      expect(planNetworkConfigPatch(prev, changed).patch, {
        'hostname': 'host-b',
      });
      expect(planNetworkConfigPatch(prev, cleared).patch, {'hostname': ''});
    });

    test('diffs connectors incrementally and rejects publicKey changes', () {
      final prev = Network()
        ..nodes = [
          Node(
            name: 'pinned',
            url: Uri.parse('tcp://1.1.1.1:11010'),
            publicKey: 'pk1',
          ),
          Node(name: 'old', url: Uri.parse('tcp://2.2.2.2:11010')),
        ];
      final next = prev.copy()
        ..nodes = [
          Node(
            name: 'pinned-renamed',
            url: Uri.parse('tcp://1.1.1.1:11010'),
            publicKey: 'pk1',
          ),
          Node(name: 'new', url: Uri.parse('tcp://3.3.3.3:11010')),
        ];
      final plan = planNetworkConfigPatch(prev, next);
      expect(plan.kind, NetworkApplyKind.hotPatch);
      expect(plan.patch, {
        'connectors': [
          {
            'action': 'REMOVE',
            'url': {'url': 'tcp://2.2.2.2:11010'},
          },
          {
            'action': 'ADD',
            'url': {'url': 'tcp://3.3.3.3:11010'},
          },
        ],
      });

      final addPinned = prev.copy()
        ..nodes.add(
          Node(
            name: 'p3',
            url: Uri.parse('tcp://4.4.4.4:11010'),
            publicKey: 'pk3',
          ),
        );
      expect(
        planNetworkConfigPatch(prev, addPinned).kind,
        NetworkApplyKind.restartRequired,
      );

      final changedPin = prev.copy()..nodes[0].publicKey = 'pk-other';
      expect(
        planNetworkConfigPatch(prev, changedPin).kind,
        NetworkApplyKind.restartRequired,
      );
    });

    test('hot-patches proxy networks only when allow lists stay untouched', () {
      final prev = Network()
        ..proxyNetworks = [
          ProxyNetwork(cidr: '192.168.1.0/24', allow: const ['10.0.0.0/8']),
        ];
      final addPlain = prev.copy()
        ..proxyNetworks.add(ProxyNetwork(cidr: '192.168.2.0/24'));
      final plan = planNetworkConfigPatch(prev, addPlain);
      expect(plan.kind, NetworkApplyKind.hotPatch);
      expect(plan.patch!['proxy_networks'], [
        {
          'action': 'ADD',
          'cidr': {
            'address': {'addr': 0xc0a80200},
            'network_length': 24,
          },
        },
      ]);

      final changeAllow = prev.copy()
        ..proxyNetworks[0].allow = const ['10.1.0.0/16'];
      expect(
        planNetworkConfigPatch(prev, changeAllow).kind,
        NetworkApplyKind.restartRequired,
      );

      final addWithAllow = prev.copy()
        ..proxyNetworks.add(
          ProxyNetwork(cidr: '192.168.3.0/24', allow: const ['10.0.0.0/8']),
        );
      expect(
        planNetworkConfigPatch(prev, addWithAllow).kind,
        NetworkApplyKind.restartRequired,
      );
    });

    test('hot-patches routes, clearing manual routes when emptied', () {
      final prev = Network()..routes = ['10.0.0.0/24'];
      final added = prev.copy()..routes = ['10.0.0.0/24', '10.1.0.0/24'];
      expect(planNetworkConfigPatch(prev, added).patch, {
        'enable_manual_routes': true,
        'routes': [
          {
            'action': 'ADD',
            'cidr': {
              'address': {'addr': 0x0a010000},
              'network_length': 24,
            },
          },
        ],
      });

      final cleared = prev.copy()..routes = [];
      expect(planNetworkConfigPatch(prev, cleared).patch, {
        'enable_manual_routes': false,
        'routes': [
          {'action': 'CLEAR'},
        ],
      });
    });

    test('hot-patches mapped listeners, exit nodes, port forwards, whitelists, IPv6 public, relay flags, credentials', () {
      final prev = Network()
        ..mappedListeners = [Uri.parse('tcp://1.2.3.4:11010')]
        ..exitNodes = ['10.144.0.2']
        ..portForwards = [
          PortForward(
            protocol: 'tcp',
            bindAddress: '127.0.0.1:8080',
            destinationAddress: '10.144.0.2:80',
          ),
        ]
        ..tcpWhitelist = ['80']
        ..udpWhitelist = ['53']
        ..ipv6PublicAddressPrefix = '2001:db8::/48';
      final next = prev.copy()
        ..mappedListeners = [Uri.parse('tcp://5.6.7.8:11010')]
        ..exitNodes = ['fd00::2']
        ..portForwards = [
          PortForward(
            protocol: 'udp',
            bindAddress: '[::1]:9090',
            destinationAddress: '[fd00::2]:90',
          ),
        ]
        ..tcpWhitelist = ['80', '8000-8100']
        ..udpWhitelist = []
        ..ipv6PublicAddressProvider = true
        ..ipv6PublicAddressAuto = true
        ..ipv6PublicAddressPrefix = null
        ..flags.disableRelayData = true
        ..flags.preferPeerRelay = true
        ..managedCredentials = [
          ManagedCredential(id: 'c1', secret: 'secret', expiryUnix: 1900000000),
        ];

      final plan = planNetworkConfigPatch(prev, next);
      expect(plan.kind, NetworkApplyKind.hotPatch);
      final patch = plan.patch!;
      expect(patch.containsKey('mapped_listeners'), isTrue);
      expect(patch.containsKey('exit_nodes'), isTrue);
      expect(patch.containsKey('port_forwards'), isTrue);
      expect(patch['acl'], {
        'tcp_whitelist': [
          {'action': 'ADD', 'value': '8000-8100'},
        ],
        'udp_whitelist': [
          {'action': 'REMOVE', 'value': '53'},
        ],
      });
      expect(patch['ipv6_public_addr_provider'], isTrue);
      expect(patch['ipv6_public_addr_auto'], isTrue);
      expect(patch['ipv6_public_addr_prefix'], '');
      expect(patch['disable_relay_data'], isTrue);
      expect(patch['prefer_peer_relay'], isTrue);
      expect(patch.containsKey('managed_credentials'), isTrue);
    });

    test('syncs flags.dnsZone and dns.domain as one hot-patchable field', () {
      final prev = Network();
      final next = prev.copy()
        ..flags.dnsZone = 'mesh.local'
        ..dns = DnsConfig(
          domain: 'mesh.local',
          zones: [
            DnsZone(
              origin: 'mesh.local',
              ttl: 60,
              records: [
                DnsRecord(
                  name: 'web',
                  type: DnsRecordType.a,
                  value: '10.0.0.2',
                ),
              ],
            ),
          ],
        );
      final plan = planNetworkConfigPatch(prev, next);
      expect(plan.kind, NetworkApplyKind.hotPatch);
      expect(plan.patch, {
        'dns': {
          'domain': 'mesh.local',
          'zone': [
            {
              'origin': 'mesh.local',
              'ttl': 60,
              'records': [
                {'name': 'web', 'type': 'A', 'value': '10.0.0.2'},
              ],
            },
          ],
        },
      });
    });

    test('patches vpnPortal.clients only while portal remains enabled and unchanged', () {
      final prev = Network()
        ..vpnPortal = VpnPortal(
          enabled: true,
          wireguardListen: '0.0.0.0:22022',
          wireguardPrivateKey: 'key',
          clients: [VpnPortalClient(name: 'a', virtualIp: '10.1.0.2')],
        );
      final clientEdit = prev.copy()
        ..vpnPortal!.clients = [
          VpnPortalClient(name: 'a', virtualIp: '10.1.0.2'),
          VpnPortalClient(name: 'b', virtualIp: '10.1.0.3'),
        ];
      expect(
        planNetworkConfigPatch(prev, clientEdit).kind,
        NetworkApplyKind.hotPatch,
      );

      final disablePortal = prev.copy()..vpnPortal!.enabled = false;
      expect(
        planNetworkConfigPatch(prev, disablePortal).kind,
        NetworkApplyKind.restartRequired,
      );

      final changeListen = prev.copy()
        ..vpnPortal!.wireguardListen = '0.0.0.0:22023';
      expect(
        planNetworkConfigPatch(prev, changeListen).kind,
        NetworkApplyKind.restartRequired,
      );
    });

    test(
      'hot-patches adding, updating, clearing ACL, and merging with whitelists',
      () {
        final acl = AclConfig(
          group: AclGroupInfo(
            declares: [AclGroupIdentity(groupName: 'ops', groupSecret: 's1')],
            members: ['ops'],
          ),
          chains: [
            AclChain(
              name: 'in1',
              chainType: AclChainType.inbound,
              defaultAction: AclAction.drop,
              rules: [
                AclRule(
                  name: 'allow_ssh',
                  priority: 100,
                  protocol: AclProtocol.tcp,
                  ports: ['22'],
                  action: AclAction.allow,
                  stateful: true,
                ),
              ],
            ),
          ],
        );
        final prev = Network()..tcpWhitelist = ['80'];
        final withAclAndWhitelist = prev.copy()
          ..acl = acl
          ..tcpWhitelist = ['80', '443']
          ..udpWhitelist = ['53'];
        final merged = planNetworkConfigPatch(prev, withAclAndWhitelist);
        expect(merged.kind, NetworkApplyKind.hotPatch);
        expect(merged.patch!['acl'], {
          'acl': acl.toJson(),
          'tcp_whitelist': [
            {'action': 'ADD', 'value': '443'},
          ],
          'udp_whitelist': [
            {'action': 'ADD', 'value': '53'},
          ],
        });

        final updatedAcl = acl.copy()
          ..chains.single.rules.single.ports = ['2222'];
        final updated = withAclAndWhitelist.copy()..acl = updatedAcl;
        final updatePlan = planNetworkConfigPatch(withAclAndWhitelist, updated);
        expect(updatePlan.kind, NetworkApplyKind.hotPatch);
        expect(updatePlan.patch!['acl'], {'acl': updatedAcl.toJson()});

        final cleared = updated.copy()..acl = null;
        final clearPlan = planNetworkConfigPatch(updated, cleared);
        expect(clearPlan.kind, NetworkApplyKind.hotPatch);
        expect(clearPlan.patch!['acl'], {'acl': <String, Object?>{}});

        final invalidAcl = prev.copy()
          ..acl = AclConfig(
            chains: [AclChain(name: '', chainType: AclChainType.inbound)],
          );
        expect(
          planNetworkConfigPatch(prev, invalidAcl).kind,
          NetworkApplyKind.restartRequired,
        );

        final mixedRestart = prev.copy()
          ..acl = acl
          ..flags.mtu = 1400;
        expect(
          planNetworkConfigPatch(prev, mixedRestart).kind,
          NetworkApplyKind.restartRequired,
        );
      },
    );

    test('fails closed to restartRequired for ipv4, ipv6, dhcp, listeners, flags, and extensions', () {
      final base = Network()
        ..dhcp = false
        ..ipv4 = '10.144.0.1/24'
        ..ipv6 = 'fd00::1/64';

      final restartCases = <String, void Function(Network)>{
        'ipv4': (n) => n.ipv4 = '10.144.0.2/24',
        'ipv6': (n) => n.ipv6 = 'fd00::2/64',
        'dhcp': (n) => n.dhcp = true,
        'dhcpv6': (n) => n.dhcpv6 = true,
        'dhcpIpv4Cidr': (n) => n.dhcpIpv4Cidr = '10.0.0.0/24',
        'networkName': (n) => n.networkName = 'beta',
        'networkSecret': (n) => n.networkSecret = 'secret',
        'listeners': (n) => n.listeners = ['tcp://0.0.0.0:11010'],
        'socks5Proxy': (n) =>
            n.socks5Proxy = Uri.parse('socks5://127.0.0.1:1080'),
        'secureMode': (n) => n.secureMode = SecureMode(enabled: true),
        'stunServers': (n) => n.stunServers = ['stun.example.com'],
        'credentialFile': (n) => n.credentialFile = '/tmp/creds',
        'netNamespace': (n) => n.netNamespace = 'ns1',
        'mtu': (n) => n.flags.mtu = 1400,
        'latencyFirst': (n) => n.flags.latencyFirst = true,
        'acceptDns': (n) => n.flags.acceptDns = true,
        'additionalFlags': (n) => n.additionalFlags['custom'] = true,
        'additionalConfiguration': (n) =>
            n.additionalConfiguration['extra'] = 1,
      };

      for (final entry in restartCases.entries) {
        final next = base.copy();
        entry.value(next);
        expect(
          planNetworkConfigPatch(base, next).kind,
          NetworkApplyKind.restartRequired,
          reason: '${entry.key} must require a restart',
        );
      }

      // Reverting a restart-only field while keeping a hot field returns hotPatch.
      final mixed = base.copy()
        ..hostname = 'hot-host'
        ..flags.mtu = 1400;
      expect(
        planNetworkConfigPatch(base, mixed).kind,
        NetworkApplyKind.restartRequired,
      );
      mixed.flags.mtu = base.flags.mtu;
      expect(
        planNetworkConfigPatch(base, mixed).kind,
        NetworkApplyKind.hotPatch,
      );
    });
  });
}
