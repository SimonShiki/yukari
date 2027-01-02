import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yukari_core/backend/ffi_backend.dart';
import 'package:yukari_core/bindings/easytier_ffi_exception.dart';
import 'package:yukari_core/bindings/easytier_ffi_native.dart';
import 'package:yukari_core/bindings/generated/easytier.g.dart' as native;
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/network_config_patch.dart';

import '../async_support.dart';

native.YukariResult _makeResult(
  Arena arena, {
  required int status,
  required Uint8List bytes,
}) {
  final result = arena<native.YukariResult>();
  if (bytes.isEmpty) {
    result.ref
      ..status = status
      ..data.ptr = nullptr
      ..data.len = 0;
  } else {
    final ptr = arena<Uint8>(bytes.length);
    ptr.asTypedList(bytes.length).setAll(0, bytes);
    result.ref
      ..status = status
      ..data.ptr = ptr
      ..data.len = bytes.length;
  }
  return result.ref;
}

/// Waits until the background-started instance [name] reaches EasyTier's
/// `Running` state, where `PatchConfig` is accepted.
///
/// EasyTier reports `running = true` while `Starting`, and only populates
/// `my_node_info` once `is_ready()` holds.
Future<void> _waitForInstanceReady(String name) => waitFor(() async {
  final info = collectInstanceInfo(name);
  if (info != null) {
    final error = info['error_msg'];
    if (error is String && error.isNotEmpty) {
      throw StateError('Instance "$name" failed to start: $error');
    }
    if (info['running'] == true && info['my_node_info'] != null) {
      return true;
    }
  }
  await Future<void>.delayed(const Duration(milliseconds: 20));
  return false;
});

void main() {
  group('consumeNativeResult', () {
    test('decodes empty OK buffer and calls release', () {
      var freed = 0;
      using((arena) {
        final result = _makeResult(
          arena,
          status: native.YUKARI_OK,
          bytes: Uint8List(0),
        );
        final value = consumeNativeResult<String>(
          result,
          'op',
          (bytes) => bytes.isEmpty ? 'empty' : 'non-empty',
          release: (_) => freed++,
        );
        expect(value, 'empty');
      });
      expect(freed, 1);
    });

    test('passes an unmodifiable zero-copy view and frees on success', () {
      var freed = 0;
      using((arena) {
        final payload = utf8.encode('{"ok":true}');
        final result = _makeResult(
          arena,
          status: native.YUKARI_OK,
          bytes: payload,
        );
        final decoded = consumeNativeResult<Object?>(result, 'op', (bytes) {
          expect(() => bytes[0] = 0, throwsUnsupportedError);
          return jsonDecode(utf8.decode(bytes));
        }, release: (_) => freed++);
        expect(decoded, {'ok': true});
      });
      expect(freed, 1);
    });

    test('throws EasyTierFfiException with status code and frees buffer', () {
      var freed = 0;
      using((arena) {
        final result = _makeResult(
          arena,
          status: native.YUKARI_ERR_CONFIG,
          bytes: utf8.encode('bad toml'),
        );
        expect(
          () => consumeNativeResult<void>(
            result,
            'yukari_parse_config',
            (_) {},
            release: (_) => freed++,
          ),
          throwsA(
            isA<EasyTierFfiException>()
                .having((e) => e.operation, 'operation', 'yukari_parse_config')
                .having((e) => e.code, 'code', native.YUKARI_ERR_CONFIG)
                .having((e) => e.message, 'message', 'bad toml'),
          ),
        );
      });
      expect(freed, 1);
    });

    test('frees buffer when decode throws', () {
      var freed = 0;
      using((arena) {
        final result = _makeResult(
          arena,
          status: native.YUKARI_OK,
          bytes: utf8.encode('payload'),
        );
        expect(
          () => consumeNativeResult<void>(
            result,
            'op',
            (_) => throw const FormatException('bad'),
            release: (_) => freed++,
          ),
          throwsFormatException,
        );
      });
      expect(freed, 1);
    });

    test('fails closed on null pointer with non-zero length', () {
      var freed = 0;
      using((arena) {
        final result = arena<native.YukariResult>();
        result.ref
          ..status = native.YUKARI_OK
          ..data.ptr = nullptr
          ..data.len = 12;
        expect(
          () => consumeNativeResult<void>(
            result.ref,
            'op',
            (_) {},
            release: (_) => freed++,
          ),
          throwsStateError,
        );
      });
      expect(freed, 1);
    });
  });

  group('yukari_ffi native calls', () {
    test('parseConfig validates TOML and reports YUKARI_ERR_CONFIG', () {
      expect(() => parseConfig('instance_name = "ok"\n'), returnsNormally);
      expect(
        () => parseConfig('invalid = ['),
        throwsA(
          isA<EasyTierFfiException>().having(
            (e) => e.code,
            'code',
            native.YUKARI_ERR_CONFIG,
          ),
        ),
      );
      for (final invalid in [
        '[flags]\nenable_udp_fec = true\nmtu = 32\n',
        '[network_identity]\nnetwork_name = "mesh"\n\n'
            '[secure_mode]\nenabled = true\n\n'
            '[[managed_credentials]]\ncredential_id = "c1"\n'
            'credential_secret = "secret"\nexpiry_unix = 2000000000\n',
        '[dns]\ndomain = "mesh.test."\n\n[[dns.zone]]\n'
            'origin = "example.test."\n\n[[dns.zone.records]]\n'
            'name = "a"\ntype = "A"\nvalue = "not-an-ip"\n',
        'tcp_whitelist = ["9000-8000"]\n',
      ]) {
        expect(
          () => parseConfig(invalid),
          throwsA(
            isA<EasyTierFfiException>().having(
              (e) => e.code,
              'code',
              native.YUKARI_ERR_CONFIG,
            ),
          ),
          reason: 'Expected YUKARI_ERR_CONFIG for:\n$invalid',
        );
      }
    });

    test(
      'callJsonRpc returns logger config and rejects unexposed services',
      () {
        addTearDown(() => setLogLevel(RuntimeLogLevel.off));
        setLogLevel(RuntimeLogLevel.info);
        final response = callJsonRpc(
          serviceName: 'api.logger.LoggerRpcService',
          methodName: 'get_logger_config',
        );
        expect(response, isA<Map<String, Object?>>());
        expect((response as Map<String, Object?>)['level'], 'INFO');

        expect(
          () => callJsonRpc(
            serviceName: 'api.manage.WebClientService',
            methodName: 'list_network_instance',
          ),
          throwsA(
            isA<EasyTierFfiException>().having(
              (e) => e.code,
              'code',
              native.YUKARI_ERR_RUNTIME,
            ),
          ),
        );
      },
    );

    test(
      'MobileTunConfig.fromJson parses valid and rejects malformed JSON',
      () {
        final parsed = MobileTunConfig.fromJson({
          'instance_names': ['alpha', 'beta'],
          'addresses': ['10.1.0.1/24'],
          'routes': ['10.1.0.0/24', '100.100.100.101/32'],
          'dns': '100.100.100.101',
          'rejected': [
            {'instance_name': 'gamma', 'error': 'route conflict'},
          ],
        });
        expect(parsed.instanceNames, ['alpha', 'beta']);
        expect(parsed.addresses, ['10.1.0.1/24']);
        expect(parsed.routes, ['10.1.0.0/24', '100.100.100.101/32']);
        expect(parsed.dns, '100.100.100.101');
        expect(parsed.rejectedErrorFor('gamma'), 'route conflict');
        expect(parsed.rejectedErrorFor('alpha'), isNull);

        final empty = MobileTunConfig.fromJson({
          'instance_names': <Object?>[],
          'addresses': <Object?>[],
          'routes': <Object?>[],
          'dns': null,
          'rejected': <Object?>[],
        });
        expect(empty, const MobileTunConfig());

        expect(
          () => MobileTunConfig.fromJson({'instance_names': 'not-a-list'}),
          throwsFormatException,
        );
        expect(
          () => MobileTunConfig.fromJson({
            'instance_names': <Object?>[],
            'addresses': <Object?>[],
            'routes': <Object?>[],
            'dns': 123,
            'rejected': <Object?>[],
          }),
          throwsFormatException,
        );
      },
    );

    test(
      'mobile TUN FFI functions report YUKARI_ERR_RUNTIME on non-mobile',
      () {
        expect(
          () => getMobileTunConfig(['alpha']),
          throwsA(
            isA<EasyTierFfiException>()
                .having((e) => e.code, 'code', native.YUKARI_ERR_RUNTIME)
                .having((e) => e.message, 'message', isNotEmpty),
          ),
        );
        expect(
          () => attachMobileTunFd(7, ['alpha']),
          throwsA(
            isA<EasyTierFfiException>()
                .having((e) => e.code, 'code', native.YUKARI_ERR_RUNTIME)
                .having((e) => e.message, 'message', isNotEmpty),
          ),
        );
      },
    );

    test('start, collectNetworkInfos, and stopAllNetworkInstances', () {
      final name = 'ffi-native-test-${DateTime.now().microsecondsSinceEpoch}';
      addTearDown(stopAllNetworkInstances);

      runNetworkInstance('instance_name = "$name"\nflags.no_tun = true\n');
      final infos = collectNetworkInfos();
      expect(infos.containsKey(name), isTrue);

      stopAllNetworkInstances();
      expect(collectNetworkInfos().containsKey(name), isFalse);
    });

    test(
      'patchNetworkConfig updates running instance without restarting',
      () async {
        final name = 'ffi-patch-test-${DateTime.now().microsecondsSinceEpoch}';
        addTearDown(stopAllNetworkInstances);

        runNetworkInstance(
          'instance_name = "$name"\n'
          'hostname = "before-patch"\n'
          '[network_identity]\n'
          'network_name = "patch-net"\n'
          '[flags]\n'
          'no_tun = true\n',
        );
        await _waitForInstanceReady(name);

        patchNetworkConfig(name, {
          'hostname': 'after-patch',
          'connectors': [
            {
              'action': 'ADD',
              'url': {'url': 'tcp://127.0.0.1:19992'},
            },
          ],
          'enable_manual_routes': true,
          'routes': [
            {
              'action': 'ADD',
              'cidr': {
                'address': {'addr': 0x0a000000},
                'network_length': 24,
              },
            },
          ],
          'dns': {'domain': 'patch.local', 'zone': <Object?>[]},
          'disable_relay_data': true,
        });

        Map<String, Object?>? info;
        await waitFor(() async {
          info = collectNetworkInfos()[name];
          final events = (info?['events'] as List<Object?>?)?.cast<String>();
          if (events != null &&
              events.any((e) => e.contains('ConfigPatched'))) {
            return true;
          }
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return false;
        });
        expect(info, isNotNull);
        final myNode = info!['my_node_info'] as Map<String, Object?>;
        expect(myNode['hostname'], 'after-patch');
        final events = (info!['events'] as List<Object?>).cast<String>();
        expect(events.any((e) => e.contains('ConfigPatched')), isTrue);
      },
    );

    test(
      'patches ACL + whitelist and reads getAclStats across multiple instances',
      () async {
        final stamp = DateTime.now().microsecondsSinceEpoch;
        final nameA = 'ffi-acl-a-$stamp';
        final nameB = 'ffi-acl-b-$stamp';
        addTearDown(stopAllNetworkInstances);

        runNetworkInstance(
          'instance_name = "$nameA"\n'
          '[network_identity]\n'
          'network_name = "acl-net-a"\n'
          '[flags]\n'
          'no_tun = true\n',
        );
        runNetworkInstance(
          'instance_name = "$nameB"\n'
          '[network_identity]\n'
          'network_name = "acl-net-b"\n'
          '[flags]\n'
          'no_tun = true\n',
        );
        await _waitForInstanceReady(nameA);
        await _waitForInstanceReady(nameB);

        final base = Network()..networkName = 'acl-net-a';
        final withAcl = base.copy()
          ..tcpWhitelist = ['443']
          ..acl = AclConfig(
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

        final setPlan = planNetworkConfigPatch(base, withAcl);
        expect(setPlan.kind, NetworkApplyKind.hotPatch);
        patchNetworkConfig(nameA, setPlan.patch!);

        final rawA = getAclStats(nameA);
        expect(rawA, isNotNull);
        final statsA = AclStats.fromJson(rawA!);
        final ruleNames = statsA.rules.map((r) => r.rule.name).toList();
        expect(ruleNames, containsAll(['allow_ssh', 'tcp_whitelist']));

        final statsB = AclStats.fromJson(getAclStats(nameB)!);
        expect(statsB.rules, isEmpty);

        final cleared = withAcl.copy()..acl = null;
        final clearPlan = planNetworkConfigPatch(withAcl, cleared);
        expect(clearPlan.kind, NetworkApplyKind.hotPatch);
        patchNetworkConfig(nameA, clearPlan.patch!);

        final clearedStats = AclStats.fromJson(getAclStats(nameA)!);
        expect(
          clearedStats.rules.map((r) => r.rule.name),
          isNot(contains('allow_ssh')),
        );

        final ffiBackend = FfiBackend();
        addTearDown(ffiBackend.dispose);
        expect(await ffiBackend.getAclStats('does-not-exist-$stamp'), isNull);
      },
    );

    test(
      'collectInstanceInfo, drainInstanceEvents, and instanceChanges',
      () async {
        final name = 'ffi-events-test-${DateTime.now().microsecondsSinceEpoch}';
        addTearDown(stopAllNetworkInstances);

        expect(collectInstanceInfo(name), isNull);
        expect(drainInstanceEvents(name), isNull);

        final backend = FfiBackend();
        addTearDown(backend.dispose);
        final notified = Completer<void>();
        final sub = backend.instanceChanges.listen((_) {
          if (!notified.isCompleted) notified.complete();
        });
        addTearDown(sub.cancel);

        runNetworkInstance(
          'instance_name = "$name"\n'
          'hostname = "before"\n'
          '[flags]\n'
          'no_tun = true\n',
        );
        await notified.future.timeout(const Duration(seconds: 5));
        await _waitForInstanceReady(name);

        final info = collectInstanceInfo(name);
        expect(info, isNotNull);
        expect(
          info!['running'],
          isTrue,
          reason: 'Unexpected instance info: $info',
        );

        patchNetworkConfig(name, {'hostname': 'after'});
        final drained = drainInstanceEvents(name, afterSeq: 0, limit: 200);
        expect(drained, isNotNull);
        expect(drained!.events.any((e) => e.seq >= 1), isTrue);

        final caughtUp = drainInstanceEvents(name, afterSeq: drained.latestSeq);
        expect(caughtUp, isNotNull);
        expect(
          caughtUp!.events.every((e) => e.seq > drained.latestSeq),
          isTrue,
        );

        stopAllNetworkInstances();
        expect(collectInstanceInfo(name), isNull);
        expect(drainInstanceEvents(name), isNull);
      },
    );

    test('initLogger, setLogLevel, drainRuntimeLogs, and LoggerRpcService stay in sync', () async {
      addTearDown(() {
        stopAllNetworkInstances();
        setLogLevel(RuntimeLogLevel.info);
      });

      initLogger(level: RuntimeLogLevel.info, emitPlatformSink: false);
      initLogger(level: RuntimeLogLevel.warn, emitPlatformSink: false);

      final warnCfg = callJsonRpc(
        serviceName: 'api.logger.LoggerRpcService',
        methodName: 'get_logger_config',
      ) as Map<String, Object?>;
      expect(warnCfg['level'], 'WARNING');

      setLogLevel(RuntimeLogLevel.debug);
      final debugCfg = callJsonRpc(
        serviceName: 'api.logger.LoggerRpcService',
        methodName: 'get_logger_config',
      ) as Map<String, Object?>;
      expect(debugCfg['level'], 'DEBUG');

      final startSeq = drainRuntimeLogs(afterSeq: 0, limit: 0).latestSeq;
      final name = 'ffi-logger-test-${DateTime.now().microsecondsSinceEpoch}';
      runNetworkInstance('instance_name = "$name"\nflags.no_tun = true\n');

      RuntimeLogBatch captured = RuntimeLogBatch.empty;
      final deadline = DateTime.now().add(const Duration(seconds: 2));
      while (DateTime.now().isBefore(deadline)) {
        captured = drainRuntimeLogs(afterSeq: startSeq, limit: 200);
        if (captured.entries.isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(captured.entries, isNotEmpty);
      expect(
        captured.entries.every(
          (e) =>
              e.seq > startSeq &&
              e.timestampMs > 0 &&
              e.target.isNotEmpty &&
              e.message.isNotEmpty,
        ),
        isTrue,
      );

      callJsonRpc(
        serviceName: 'api.logger.LoggerRpcService',
        methodName: 'set_logger_config',
        payload: const {'level': 'TRACE'},
      );
      final traceCfg = callJsonRpc(
        serviceName: 'api.logger.LoggerRpcService',
        methodName: 'get_logger_config',
      ) as Map<String, Object?>;
      expect(traceCfg['level'], 'TRACE');

      expect(() => drainRuntimeLogs(afterSeq: -1), throwsArgumentError);
      expect(() => drainRuntimeLogs(limit: -1), throwsArgumentError);
    });
  });
}
