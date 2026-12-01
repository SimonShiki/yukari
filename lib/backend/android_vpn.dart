import 'dart:io';

import 'package:flutter/services.dart';

/// The Android VPN head of a backend drives: the method channel in the app, a
/// recorder in tests.
typedef AndroidVpn = ({
  Future<int> Function({
    required String networkName,
    required List<String> addresses,
    required int mtu,
    required List<String> routes,
    String? dns,
    String appProxyMode,
    List<String> appProxyPackages,
  })
  start,
  Future<void> Function() stop,
  Future<bool> Function() requestPermission,
});

/// The app's real VPN, through Android's VpnService.
final AndroidVpn systemAndroidVpn = (
  start: AndroidVpnService.startVpn,
  stop: AndroidVpnService.stopVpn,
  requestPermission: AndroidVpnService.requestVpnPermission,
);

class AndroidVpnService {
  static const _channel = MethodChannel('top.simonshiki.yukari/vpn');
  static Future<void> Function()? _revokeHandler;

  /// Registers a callback for OS-driven VPN revocations (`VpnService.onRevoke`).
  static void setRevokeHandler(Future<void> Function()? handler) {
    _revokeHandler = handler;
    if (!Platform.isAndroid) return;
    _channel.setMethodCallHandler(
      handler == null
          ? null
          : (call) async {
              if (call.method == 'onRevoked') {
                await _revokeHandler?.call();
              }
            },
    );
  }

  /// Asks the system for VPN permission and answers whether it was granted.
  static Future<bool> requestVpnPermission() =>
      _invokeBool('requestVpnPermission');

  /// Whether the system already lets this app create a TUN device, without
  /// asking the user: the check the background actions may run.
  static Future<bool> hasVpnPermission() => _invokeBool('hasVpnPermission');

  /// Starts or updates the VPN service and returns the TUN file descriptor.
  static Future<int> startVpn({
    required String networkName,
    required List<String> addresses,
    required int mtu,
    required List<String> routes,
    String? dns,
    String appProxyMode = 'all',
    List<String> appProxyPackages = const [],
  }) async {
    if (!Platform.isAndroid) {
      throw UnsupportedError('VPN service is only supported on Android');
    }

    final result = await _channel.invokeMethod<Map<Object?, Object?>>(
      'startVpn',
      {
        'networkName': networkName,
        'addresses': addresses,
        'mtu': mtu,
        'routes': routes,
        'dns': dns,
        'appProxyMode': appProxyMode,
        'appProxyPackages': appProxyPackages,
      },
    );

    if (result == null || result['fd'] == null) {
      throw Exception('Failed to start VPN: no TUN fd received');
    }

    return result['fd'] as int;
  }

  /// Stops the VPN service.
  static Future<void> stopVpn() async {
    if (!Platform.isAndroid) return;
    await _channel.invokeMethod('stopVpn');
  }

  /// Whether the VPN is active right now.
  static Future<bool> isVpnActive() => _invokeBool('isVpnActive');

  /// Calls [method] for a boolean answer: false where Android is absent, or
  /// when the platform has no answer.
  static Future<bool> _invokeBool(String method) async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>(method);
      return result ?? false;
    } catch (_) {
      return false;
    }
  }
}
