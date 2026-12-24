import 'package:flutter/foundation.dart' show listEquals;
import 'package:yukari_core/bindings/mobile_tun_config.dart';
import 'package:yukari_core/models/models.dart';

export 'package:yukari_core/bindings/mobile_tun_config.dart';

/// The aggregated VPN interface configuration for one or more Android TUN networks.
final class AndroidVpnConfig {
  const AndroidVpnConfig({
    required this.networkNames,
    required this.addresses,
    required this.mtu,
    required this.routes,
    this.dns,
    this.appProxyMode = AppProxyMode.all,
    this.appProxyPackages = const [],
  });

  final List<String> networkNames;
  final List<String> addresses;
  final int mtu;
  final List<String> routes;
  final String? dns;
  final AppProxyMode appProxyMode;
  final List<String> appProxyPackages;

  /// Whether [other] requires the same Android TUN interface configuration,
  /// ignoring display-only [networkNames].
  bool sameTunnelConfigAs(AndroidVpnConfig other) =>
      identical(this, other) ||
      (mtu == other.mtu &&
          dns == other.dns &&
          appProxyMode == other.appProxyMode &&
          listEquals(addresses, other.addresses) &&
          listEquals(routes, other.routes) &&
          listEquals(appProxyPackages, other.appProxyPackages));

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AndroidVpnConfig &&
          listEquals(networkNames, other.networkNames) &&
          sameTunnelConfigAs(other));

  @override
  int get hashCode => Object.hash(
    Object.hashAll(networkNames),
    mtu,
    dns,
    appProxyMode,
    Object.hashAll(addresses),
    Object.hashAll(routes),
    Object.hashAll(appProxyPackages),
  );
}

/// Combines EasyTier's live [MobileTunConfig] with Yukari's Android-only
/// VPN settings (display names, minimum MTU, and app proxy rules).
AndroidVpnConfig buildAndroidVpnConfig(
  MobileTunConfig tunConfig,
  Map<String, Network> members, {
  AppProxyConfig appProxy = const AppProxyConfig(),
}) {
  final names = <String>[];
  int? minMtu;

  for (final instanceName in tunConfig.instanceNames) {
    final network = members[instanceName];
    if (network == null) continue;
    names.add(network.networkName);
    final mtu = network.flags.mtu;
    if (minMtu == null || mtu < minMtu) minMtu = mtu;
  }

  return AndroidVpnConfig(
    networkNames: names,
    addresses: [...tunConfig.addresses]..sort(),
    mtu: minMtu ?? 1420,
    routes: [...tunConfig.routes]..sort(),
    dns: tunConfig.dns,
    appProxyMode: appProxy.mode,
    appProxyPackages: appProxy.activePackages,
  );
}
