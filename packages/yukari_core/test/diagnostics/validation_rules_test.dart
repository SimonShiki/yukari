import 'dart:io';

import 'package:test/test.dart';
import 'package:yukari_core/diagnostics/validation_rules.dart';

void main() {
  group('parseListenerUri and isValidListenerUri', () {
    test('accepts standard protocols, IPv6, and dynamic port 0', () {
      final tcp = parseListenerUri('tcp://0.0.0.0:11010');
      expect(tcp, isNotNull);
      expect(tcp!.scheme, 'tcp');
      expect(tcp.host, '0.0.0.0');
      expect(tcp.port, 11010);

      final dynamicV6 = parseListenerUri('udp://[::]:0');
      expect(dynamicV6, isNotNull);
      expect(dynamicV6!.port, 0);
      expect(isValidListenerString('udp://[::]:0'), isTrue);
      expect(
        isValidListenerString('udp://[::]:0', allowDynamicPort: false),
        isFalse,
      );

      expect(isValidListenerUri(Uri.parse('tcp://0.0.0.0:11010')), isTrue);
      // dart:core's Uri drops port 0 (hasPort == false), so non-ws/wss URIs
      // with port 0 are rejected by isValidListenerUri; use parseListenerUri
      // / isValidListenerString when dynamic port 0 must be preserved.
      final droppedZero = Uri(scheme: 'udp', host: '::', port: 0);
      expect(droppedZero.hasPort, isFalse);
      expect(isValidListenerUri(droppedZero), isFalse);
      expect(
        isValidListenerUri(
          Uri.parse('tcp://0.0.0.0:11010'),
          allowDynamicPort: false,
        ),
        isTrue,
      );
    });

    test('allows path, query, and implicit port only for ws and wss', () {
      expect(parseListenerUri('ws://example.com/path?a=1')?.port, isNull);
      expect(parseListenerUri('wss://example.com/socket'), isNotNull);
      expect(
        isValidListenerUri(Uri.parse('ws://example.com/path?a=1')),
        isTrue,
      );
      expect(isValidListenerUri(Uri.parse('wss://example.com')), isTrue);

      expect(parseListenerUri('tcp://0.0.0.0:11010/path'), isNull);
      expect(parseListenerUri('tcp://0.0.0.0:11010?a=1'), isNull);
      expect(parseListenerUri('tcp://0.0.0.0'), isNull);
      expect(
        isValidListenerUri(Uri.parse('tcp://0.0.0.0:11010/path')),
        isFalse,
      );
      expect(isValidListenerUri(Uri.parse('tcp://0.0.0.0:11010?a=1')), isFalse);
      expect(isValidListenerUri(Uri.parse('tcp://0.0.0.0')), isFalse);
    });

    test('rejects invalid structure across both string and Uri validators', () {
      const invalid = [
        'http://0.0.0.0:11010',
        'tcp://user:pass@0.0.0.0:11010',
        'tcp://0.0.0.0:11010#frag',
        'tcp://bad_host:11010',
        'tcp://:11010',
      ];
      for (final raw in invalid) {
        expect(parseListenerUri(raw), isNull, reason: 'parseListenerUri($raw)');
        expect(
          isValidListenerUri(Uri.parse(raw)),
          isFalse,
          reason: 'isValidListenerUri($raw)',
        );
      }

      expect(parseListenerUri('tcp://0.0.0.0:'), isNull);
      expect(parseListenerUri('tcp://0.0.0.0:70000'), isNull);
      expect(parseListenerUri('   '), isNull);
    });
  });

  test('shared IP helpers handle brackets, wildcards, and mapped IPv4', () {
    expect(stripIpBrackets(' [::1] '), '::1');
    expect(stripIpBrackets('127.0.0.1'), '127.0.0.1');
    expect(isAllZeroIp(InternetAddress('0.0.0.0')), isTrue);
    expect(isAllZeroIp(InternetAddress('::')), isTrue);
    expect(isAllZeroIp(InternetAddress('10.0.0.1')), isFalse);
    final mapped = unwrapIpv4Mapped(InternetAddress('::ffff:127.0.0.1'));
    expect(
      (mapped.type, mapped.address),
      (InternetAddressType.IPv4, '127.0.0.1'),
    );
    expect(
      unwrapIpv4Mapped(InternetAddress('2001:db8::1')).address,
      '2001:db8::1',
    );
    for (final ip in [
      '::ffff:0.0.0.0',
      '::ffff:127.0.0.1',
      '169.254.1.2',
      '224.0.0.1',
    ]) {
      expect(isUndialableIp(InternetAddress(ip)), isTrue, reason: ip);
    }
    for (final ip in ['198.51.100.10', '2001:db8::1']) {
      expect(isUndialableIp(InternetAddress(ip)), isFalse, reason: ip);
    }
  });
}
