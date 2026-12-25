import 'dart:async';
import 'dart:math';

import 'package:signals/signals.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:yukari_core/backend/backend.dart';

import 'package:yukari_core/backend/ipc/ipc_client.dart';

import 'package:yukari_core/backend/ipc/ipc_endpoint.dart';
import 'package:yukari_core/backend/service_version.dart' as service_meta;
import 'package:yukari_core/models/models.dart';

import '../../models/available_update.dart';
import '../../signals/backend.dart' as active;
import '../../signals/instances.dart' as running;
import '../../signals/networks.dart';
import '../../signals/runtime_logger.dart';
import '../../signals/updates.dart' as updates;
import '../../updates/update_checker.dart';

import 'package:yukari_core/system/magic_dns.dart';

import '../../utils/traffic_sample.dart';

import '../signal_scope.dart';

part 'home_actions.dart';
part 'home_address.dart';

/// The Home dashboard's state: every signal the page reads, as a small
/// primitive, so a change rebuilds the one label that shows it (AGENTS.md
/// § Architecture).
///
/// The actions the page invokes live in `home_actions.dart`, the address
/// card's derivations in `home_address.dart`.
class HomeController with SignalScope {
  HomeController({
    NetworkBackend? backend,
    this._probe,
    Future<int?> Function()? probeServiceVersion,
    Future<bool> Function(Uri url)? launchUrl,
    this.refreshInterval = const Duration(seconds: 2),
  }) : _injected = backend,
       _probeServiceVersion = probeServiceVersion ?? _runningServiceVersion,
       _launchUrl = launchUrl ?? _launchUpdateExternally;

  final Duration refreshInterval;

  final NetworkBackend? _injected;
  final Future<NatProbe> Function()? _probe;
  final Future<int?> Function() _probeServiceVersion;
  final Future<bool> Function(Uri url) _launchUrl;

  EffectCleanup? _effect;
  EffectCleanup? _timerEffect;
  Timer? _timer;
  bool _started = false;
  bool _active = false;
  Future<void>? _refreshFuture;
  bool _disposed = false;

  /// The last traffic sample, see [measureTraffic].
  TrafficSample? _traffic;

  /// The backend instances run in, or the injected one in tests.
  late final Computed<NetworkBackend> _activeBackend = derive(
    () => _injected ?? active.backend.value,
  );

  // -- Backend header -------------------------------------------------------

  /// The active backend's status: the app-wide signal, or the injected
  /// backend's, which this controller then owns.
  late final ReadonlySignal<BackendStatus> status = _injected == null
      ? active.backendStatus
      : derive(() => _activeBackend.value.status.value);
  late final ReadonlySignal<BackendKind> backendKind = _injected == null
      ? active.backendKind
      : derive(() => _activeBackend.value.kind);
  late final Signal<int?> serviceVersion = own<int?>(null);
  late final Computed<bool> showSettings = derive(
    () => status.value == BackendStatus.unavailable,
  );

  /// Whether the Home page shows the Runtime logs link above About.
  ReadonlySignal<bool> get showRuntimeLogs => runtimeLogsEnabled;

  /// The newer stable release awaiting acknowledgement on Home, if any.
  ReadonlySignal<AvailableUpdate?> get pendingUpdate =>
      updates.pendingUpdateBanner;

  /// The service version bundled with this build of the app.
  int get latestServiceVersion => service_meta.serviceVersion;

  /// Whether the active service backend runs an older version than this app
  /// ships, so it can and should be upgraded in Settings.
  late final Computed<bool> serviceUpgradable = derive(
    () =>
        backendKind.value == BackendKind.service &&
        status.value != BackendStatus.unavailable &&
        (serviceVersion.value ?? service_meta.serviceVersion) <
            service_meta.serviceVersion,
  );
  late final Computed<String?> easyTierVersion = derive(() {
    for (final instance in _running.value) {
      if (instance.version case final String version?) return version;
    }
    return null;
  });

  // -- Networks card --------------------------------------------------------

  late final Signal<bool> refreshed = own(false);
  late final Computed<List<Instance>> _running = derive(
    () => [
      for (final instance in running.instances.value.values)
        if (instance.status == InstanceStatus.running) instance,
    ],
  );
  late final Computed<int> savedCount = derive(() => networks.value.length);
  late final Computed<int> runningCount = derive(() => _running.value.length);
  late final Computed<String> runningNames = derive(() => _names(', '));
  late final Computed<String> runningNamesMultiline = derive(
    () => _names('\n'),
  );

  String _names(String separator) => _running.value
      .map((instance) => instance.network.networkName)
      .join(separator);

  // -- Address card ---------------------------------------------------------

  late final Signal<NatProbe?> _probeResult = own<NatProbe?>(null);
  late final Computed<List<HomeAddressEntry>> _addresses = derive(
    () => homeAddressesOf(_running.value),
  );
  late final Computed<AddressKind> addressKind = derive(
    () => addressKindOf(refreshed.value, _addresses.value, _probeResult.value),
  );
  late final Computed<String?> address = derive(
    () => addressOf(_addresses.value, _probeResult.value),
  );
  late final Computed<String> addressSupporting = derive(
    () => addressSupportingOf(_addresses.value),
  );
  late final Computed<int> addressMoreCount = derive(
    () => addressMoreCountOf(_addresses.value),
  );
  late final Computed<String?> addressTooltip = derive(
    () => addressTooltipOf(_addresses.value),
  );

  // -- NAT card -------------------------------------------------------------

  late final Signal<bool> probing = own(false);
  late final Computed<NatType?> natType = derive(
    () => _probeResult.value?.natType,
  );

  NatProbe? _cachedStunInfo() {
    for (final instance in _running.value) {
      final stun = instance.stunInfo;
      if (stun != null && stun.natType != NatType.unknown) return stun;
    }
    return null;
  }

  // -- Traffic card ---------------------------------------------------------

  late final Signal<double> receiveRate = own(0.0);
  late final Signal<double> sendRate = own(0.0);
  late final Signal<int> totalReceived = own(0);
  late final Signal<int> totalSent = own(0);
  late final Computed<bool> trafficIdle = derive(() => runningCount.value == 0);

  /// Where the networks card leads: the list, or the creator when none saved.
  String get networksRoute =>
      savedCount.value == 0 ? '/networks/create' : '/networks';

  /// Re-measures [instances] against the previous sample.
  void _measure(Map<String, Instance> instances) {
    final sample = measureTraffic(instances, _traffic);
    _traffic = sample;
    receiveRate.value = sample.receiveRate;
    sendRate.value = sample.sendRate;
    totalReceived.value = sample.received;
    totalSent.value = sample.sent;
  }
}

/// The version the background service at the app's data directory runs.
Future<int?> _runningServiceVersion() async => runningServiceVersion(
  await IpcEndpoint.locate(active.serviceControl.dataDir),
);

Future<bool> _launchUpdateExternally(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);
