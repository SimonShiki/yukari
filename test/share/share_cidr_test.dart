import 'package:flutter_test/flutter_test.dart';
import 'package:yukari/share/share_cidr.dart';
import 'package:yukari_core/models/network.dart';

void main() {
  group('deriveIpv4SubnetCidr', () {
    test('masks host bits off valid IPv4 CIDRs', () {
      expect(deriveIpv4SubnetCidr('10.144.144.1/24'), '10.144.144.0/24');
      expect(deriveIpv4SubnetCidr('192.168.45.99/16'), '192.168.0.0/16');
      expect(deriveIpv4SubnetCidr('172.16.5.2/30'), '172.16.5.0/30');
      expect(deriveIpv4SubnetCidr('10.0.0.5/0'), '0.0.0.0/0');
    });

    test('rejects /31, /32, IPv6, and malformed values', () {
      expect(deriveIpv4SubnetCidr('10.0.0.1/31'), isNull);
      expect(deriveIpv4SubnetCidr('10.0.0.1/32'), isNull);
      expect(deriveIpv4SubnetCidr('fd00::1/64'), isNull);
      expect(deriveIpv4SubnetCidr('10.0.0.1/0x18'), isNull);
      expect(deriveIpv4SubnetCidr('10.0.0.1/+24'), isNull);
      expect(deriveIpv4SubnetCidr('not-a-cidr'), isNull);
      expect(deriveIpv4SubnetCidr(null), isNull);
    });
  });

  group('deriveIpv6SubnetCidr', () {
    test('masks host bits off valid IPv6 CIDRs', () {
      expect(deriveIpv6SubnetCidr('fd00::1/64'), 'fd00::/64');
      expect(
        deriveIpv6SubnetCidr('fd6b:8c2d:91e4:1234::5/48'),
        'fd6b:8c2d:91e4::/48',
      );
      expect(deriveIpv6SubnetCidr('fd00::5/126'), 'fd00::4/126');
      expect(deriveIpv6SubnetCidr('fd00::1/0'), '::/0');
    });

    test('rejects /127, /128, IPv4, and malformed values', () {
      expect(deriveIpv6SubnetCidr('fd00::1/127'), isNull);
      expect(deriveIpv6SubnetCidr('fd00::1/128'), isNull);
      expect(deriveIpv6SubnetCidr('10.0.0.1/24'), isNull);
      expect(deriveIpv6SubnetCidr('fd00::1/0x40'), isNull);
      expect(deriveIpv6SubnetCidr('fd00::1/+64'), isNull);
      expect(deriveIpv6SubnetCidr(''), isNull);
    });
  });

  group('effectiveAddressFamilyOf', () {
    test('derives DHCP pool CIDR from static IPv4 and IPv6', () {
      final network = Network()
        ..dhcp = false
        ..ipv4 = '10.144.144.7/24'
        ..dhcpv6 = false
        ..ipv6 = 'fd00:abcd::9/64';

      final family = effectiveAddressFamilyOf(network);

      expect(family.dhcp, isTrue);
      expect(family.dhcpIpv4Cidr, '10.144.144.0/24');
      expect(family.dhcpv6, isTrue);
      expect(family.dhcpIpv6Cidr, 'fd00:abcd::/64');
    });

    test('preserves IP-less mode when neither DHCP nor static IPv4 is set', () {
      final network = Network()..dhcp = false;

      final family = effectiveAddressFamilyOf(network);

      expect(family.dhcp, isFalse);
      expect(family.dhcpIpv4Cidr, isNull);
      expect(family.dhcpv6, isFalse);
      expect(family.dhcpIpv6Cidr, isNull);
    });
  });
}
