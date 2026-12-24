import '../models/acl.dart';
import 'network_validator.dart';
import 'validation_rules.dart';

/// Validates an EasyTier [AclConfig] and returns structured field issues.
List<ValidationIssue> validateAclConfig(AclConfig acl) {
  final issues = <ValidationIssue>[];
  void add(String field, String message) {
    issues.add(
      ValidationIssue(category: 'field', field: field, message: message),
    );
  }

  if (acl.group case final group?) {
    final seenGroups = <String>{};
    for (final declare in group.declares) {
      final name = declare.groupName.trim();
      if (name.isEmpty) {
        add('acl.group.declares.groupName', 'ACL group name cannot be empty');
      } else if (!seenGroups.add(name)) {
        add(
          'acl.group.declares.groupName',
          'Duplicate ACL group declaration: ${declare.groupName}',
        );
      }
    }
    for (final member in group.members) {
      if (member.trim().isEmpty) {
        add('acl.group.members', 'ACL group member cannot be empty');
      }
    }
  }

  for (final chain in acl.chains) {
    if (chain.name.trim().isEmpty) {
      add('acl.chains.name', 'ACL chain name cannot be empty');
    }
    for (final rule in chain.rules) {
      if (rule.priority < 0 || rule.priority > 65535) {
        add(
          'acl.chains.rules.priority',
          'ACL rule priority must be between 0 and 65535: ${rule.priority}',
        );
      }
      for (final ip in rule.sourceIps) {
        if (!isValidIpOrCidr(ip)) {
          add('acl.chains.rules.sourceIps', 'Invalid source IP/CIDR: $ip');
        }
      }
      for (final ip in rule.destinationIps) {
        if (!isValidIpOrCidr(ip)) {
          add(
            'acl.chains.rules.destinationIps',
            'Invalid destination IP/CIDR: $ip',
          );
        }
      }
      for (final port in rule.ports) {
        if (!isValidPortRange(port)) {
          add(
            'acl.chains.rules.ports',
            'Invalid destination port range: $port',
          );
        }
      }
      for (final port in rule.sourcePorts) {
        if (!isValidPortRange(port)) {
          add(
            'acl.chains.rules.sourcePorts',
            'Invalid source port range: $port',
          );
        }
      }
      for (final groupName in rule.sourceGroups) {
        if (groupName.trim().isEmpty) {
          add(
            'acl.chains.rules.sourceGroups',
            'ACL source group name cannot be empty',
          );
        }
      }
      for (final groupName in rule.destinationGroups) {
        if (groupName.trim().isEmpty) {
          add(
            'acl.chains.rules.destinationGroups',
            'ACL destination group name cannot be empty',
          );
        }
      }
      if (rule.rateLimit < 0 || rule.rateLimit > 0xffffffff) {
        add(
          'acl.chains.rules.rateLimit',
          'ACL rate limit (PPS) must be between 0 and 4294967295',
        );
      }
      if (rule.burstLimit < 0 || rule.burstLimit > 0xffffffff) {
        add(
          'acl.chains.rules.burstLimit',
          'ACL burst limit must be between 0 and 4294967295',
        );
      }
      if (rule.rateLimit > 0 && rule.burstLimit < 1) {
        add(
          'acl.chains.rules.burstLimit',
          'ACL burst limit must be at least 1 when rate limit is enabled',
        );
      }
    }
  }

  return issues;
}
