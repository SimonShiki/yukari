import 'package:yukari_core/models/acl.dart';

import '../../utils/crypto_utils.dart';

/// Built-in starting scenarios for the ACL editor.
enum AclTemplateKind { allowPortsOnly, guestIsolation, subnetProxyWhitelist }

/// Builds a valid [AclConfig] for [kind].
AclConfig buildAclTemplate(
  AclTemplateKind kind, {
  String Function()? secretGenerator,
}) {
  final generateSecret = secretGenerator ?? generateSecretKey;
  return switch (kind) {
    AclTemplateKind.allowPortsOnly => AclConfig(
      chains: [
        AclChain(
          name: 'inbound_allow_ports',
          chainType: AclChainType.inbound,
          enabled: true,
          defaultAction: AclAction.drop,
          rules: [
            AclRule(
              name: 'allow_ports',
              priority: 1000,
              enabled: true,
              protocol: AclProtocol.tcp,
              ports: ['22', '80', '443'],
              action: AclAction.allow,
              stateful: true,
            ),
            AclRule(
              name: 'allow_icmp',
              priority: 900,
              enabled: true,
              protocol: AclProtocol.icmp,
              action: AclAction.allow,
              stateful: true,
            ),
          ],
        ),
      ],
    ),
    AclTemplateKind.guestIsolation => AclConfig(
      group: AclGroupInfo(
        declares: [
          AclGroupIdentity(
            groupName: 'guest',
            groupSecret: generateSecret(),
          ),
        ],
      ),
      chains: [
        AclChain(
          name: 'guest_isolation',
          chainType: AclChainType.inbound,
          enabled: true,
          defaultAction: AclAction.allow,
          rules: [
            AclRule(
              name: 'allow_guest_web',
              priority: 1000,
              enabled: true,
              protocol: AclProtocol.tcp,
              sourceGroups: ['guest'],
              ports: ['80', '443'],
              action: AclAction.allow,
              stateful: true,
            ),
            AclRule(
              name: 'drop_guest_other',
              priority: 900,
              enabled: true,
              protocol: AclProtocol.any,
              sourceGroups: ['guest'],
              action: AclAction.drop,
              stateful: false,
            ),
          ],
        ),
      ],
    ),
    AclTemplateKind.subnetProxyWhitelist => AclConfig(
      group: AclGroupInfo(
        declares: [
          AclGroupIdentity(
            groupName: 'proxy_allowed',
            groupSecret: generateSecret(),
          ),
        ],
      ),
      chains: [
        AclChain(
          name: 'subnet_proxy_whitelist',
          chainType: AclChainType.forward,
          enabled: true,
          defaultAction: AclAction.drop,
          rules: [
            AclRule(
              name: 'allow_proxy_group',
              priority: 1000,
              enabled: true,
              protocol: AclProtocol.any,
              sourceGroups: ['proxy_allowed'],
              destinationIps: ['192.168.1.0/24'],
              action: AclAction.allow,
              stateful: true,
            ),
          ],
        ),
      ],
    ),
  };
}
