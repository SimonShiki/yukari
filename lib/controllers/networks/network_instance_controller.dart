import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:signals/signals.dart';

import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/diagnostics/validation_rules.dart';
import 'package:yukari_core/models/log_entry.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/deep_equals.dart';

import '../../models/peer_card_data.dart';
import '../../signals/backend.dart' as backends;
import '../../signals/instance_logs.dart';
import '../../signals/instances.dart' as running;
import '../../signals/locale.dart';
import '../../signals/networks.dart' as saved;
import '../../utils/acl_groups.dart';
import '../../utils/crypto_utils.dart';
import '../network_persist.dart';
import '../signal_scope.dart';

part 'instance_credentials.dart';
part 'instance_logs.dart';

/// The tabs of the instance page, and the tab a route asks for.
enum InstanceTab { peers, logs }

/// The log categories the instance page can filter by.
enum LogFilter { all, errors, peers, connections, listeners }

/// Top-level visual state of [InstancePeersTab] so 2s polls never rebuild the
/// scroll view while [ready].
enum InstancePeersViewState { loading, notRunning, error, empty, ready }

/// One network's instance page: its peers, credentials, and recorded events.
class NetworkInstanceController with SignalScope {
  NetworkInstanceController({
    required this.id,
    this.initialTab = InstanceTab.peers,
    Signal<InstanceTab>? tab,
    NetworkBackend? backend,
    this.refreshInterval = const Duration(seconds: 2),
    this.showMessage,
    DateTime Function()? clock,
  }) : _tab = tab,
       _injected = backend,
       _clock = clock ?? DateTime.now {
    // The route's tab, or the list page's, drives the page's own selection.
    if (tab != null) {
      addCleanup(
        effect(() {
          final requested = tab.value;
          if (selectedTab.peek() != requested) selectedTab.value = requested;
        }),
      );
    }
    addCleanup(
      effect(() {
        final creds =
            network.value?.managedCredentials ?? const <ManagedCredential>[];
        _syncCredentials(creds);
      }),
    );
    // Keep derived view signals current so lazy evaluation inside a
    // SignalBuilder cannot leak upstream sources into that builder.
    addCleanup(
      effect(() {
        peerCards.value;
        unmatchedCredentials.value;
        hasPeers.value;
        hasUnmatchedCredentials.value;
        peersViewState.value;
      }),
    );
    addCleanup(
      effect(() {
        final current = expanded.value;
        for (final MapEntry(:key, :value) in _expandedEntries.entries) {
          final isOpen = current.contains(key);
          if (value.peek() != isOpen) value.value = isOpen;
        }
      }),
    );
  }

  /// Key of the network in the saved network collection.
  final String id;

  /// The tab the route asks for.
  final InstanceTab initialTab;
  final Signal<InstanceTab>? _tab;
  final Duration refreshInterval;
  final NetworkBackend? _injected;
  final void Function(String message)? showMessage;
  final DateTime Function() _clock;

  /// The tab the page shows. The page syncs its `TabController` with this, and
  /// calls [selectTab] when the user switches tabs.
  late final Signal<InstanceTab> selectedTab = own(initialTab);

  /// The saved network, or null once it is deleted.
  late final ReadonlySignal<Network?> network = derive(
    () => saved.networks.value[id],
  );

  /// Whether the saved network is gone, which replaces the whole page.
  ///
  /// Evaluated untracked when first read, so the page builder that reads it
  /// watches this flag alone rather than the whole collection.
  late final ReadonlySignal<bool> missing = derive(
    () => saved.networks.value[id] == null,
  )..peek();

  /// The network's name, for the app bar.
  late final ReadonlySignal<String> name = derive(
    () => saved.networks.value[id]?.networkName ?? '',
  );

  /// The instance as of the last collection, or null while it is not running.
  late final ReadonlySignal<Instance?> instance = derive(
    () => running.instances.value[id],
  );

  /// Whether the backend answered at least once: the instance pane keeps its
  /// loading indicator up until the first successful collection.
  ReadonlySignal<bool> get loaded => running.instancesLoaded;

  /// Whether an instance of this network is running.
  late final ReadonlySignal<bool> isRunning = derive(
    () => instance.value != null,
  );

  /// Whether to show the runtime ACL status entry in the AppBar.
  late final ReadonlySignal<bool> showAclStatsAction = derive(
    () => isRunning.value && network.value?.acl != null,
  );

  /// The error message EasyTier reported when the instance failed, or null.
  late final ReadonlySignal<String?> errorMessage = derive(
    () => instance.value?.errorMessage,
  );

  /// The log category the logs tab shows.
  late final Signal<LogFilter> filter = own(LogFilter.all);

  /// The raw lines of the expanded log entries.
  late final Signal<Set<String>> expanded = own(const {});

  /// Every recorded event of this network, newest first.
  ReadonlySignal<List<LogEntry>> get logs => instanceLogs(id);

  /// The events the selected filter shows, newest first.
  late final ReadonlySignal<List<LogEntry>> visibleLogs = derive(
    () => _matching(filter.value),
  );

  late final Signal<Map<String, ManagedCredential>> _credentialsByPublicKey =
      own(const {});
  late final Signal<DateTime> _clockNow = own(_clock());
  late final Signal<bool> _updatingCredentials = own(false);

  /// Declared ACL group names on this network, for credential edit suggestions.
  List<String> get declaredAclGroups =>
      declaredAclGroupsOf(network.peek()?.acl);

  /// Whether a credential mutation is currently persisting or hot-patching.
  ReadonlySignal<bool> get updatingCredentials => _updatingCredentials;

  /// This device first, then the peers in EasyTier order.
  late final ReadonlySignal<List<PeerCardData>> peerCards = derive(() {
    final current = instance.value;
    if (current == null) return const [];
    final strings = l10n.value;
    final credentialsByKey = _credentialsByPublicKey.value;
    // Only subscribe to the wall-clock signal when lease tags need it, so
    // ordinary networks keep peer cards stable across ticks.
    final now = credentialsByKey.isNotEmpty ? _clockNow.value : null;
    return [
      if (current.myself case final self?) PeerCardData.fromSelf(self, strings),
      for (final peer in current.peers)
        PeerCardData.fromPeer(
          peer,
          strings,
          credential: _matchCredential(peer, credentialsByKey),
          now: now,
        ),
    ];
  });

  /// Managed credentials not currently matched to any online peer.
  late final ReadonlySignal<List<ManagedCredential>> unmatchedCredentials =
      derive(() {
        final creds = network.value?.managedCredentials;
        if (creds == null || creds.isEmpty) {
          return _lastUnmatchedCredentials = const [];
        }
        final byKey = _credentialsByPublicKey.value;
        final matchedIds = <String>{};
        if (instance.value case final current?) {
          for (final peer in current.peers) {
            if (_matchCredential(peer, byKey) case final cred?) {
              matchedIds.add(cred.id);
            }
          }
        }
        final next = List<ManagedCredential>.unmodifiable([
          for (final cred in creds)
            if (!matchedIds.contains(cred.id)) cred,
        ]);
        if (_sameCredentialList(_lastUnmatchedCredentials, next)) {
          return _lastUnmatchedCredentials;
        }
        return _lastUnmatchedCredentials = next;
      });

  /// Whether there is at least one peer card to display.
  late final ReadonlySignal<bool> hasPeers = derive(
    () => peerCards.value.isNotEmpty,
  );

  /// Whether there is at least one unmatched managed credential.
  late final ReadonlySignal<bool> hasUnmatchedCredentials = derive(
    () => unmatchedCredentials.value.isNotEmpty,
  );

  /// Top-level visual state of [InstancePeersTab].
  late final ReadonlySignal<InstancePeersViewState> peersViewState = derive(() {
    if (!loaded.value) return InstancePeersViewState.loading;
    if (!isRunning.value) return InstancePeersViewState.notRunning;
    if (errorMessage.value != null) return InstancePeersViewState.error;
    if (!hasPeers.value && !hasUnmatchedCredentials.value) {
      return InstancePeersViewState.empty;
    }
    return InstancePeersViewState.ready;
  });

  final _counts = <LogFilter, Computed<int>>{};
  final _expandedEntries = <String, Signal<bool>>{};
  final _publicKeyCache = <String, String?>{};
  List<ManagedCredential> _lastUnmatchedCredentials = const [];
  List<Map<String, dynamic>>? _lastCredentialsSnapshot;
  int _credentialDerivationGen = 0;
  bool _refreshing = false;
  bool _disposed = false;
  bool _active = false;
  EffectCleanup? _timerEffect;
  Timer? _timer;

  NetworkBackend get _backend => _injected ?? backends.backend.value;

  /// Active backend used by this controller (passed to runtime ACL status).
  NetworkBackend get activeBackend => _backend;

  /// Selects [tab], which the route's tab signal follows when it has one.
  void selectTab(InstanceTab tab) {
    if (selectedTab.value == tab && _tab?.value == tab) return;
    selectedTab.value = tab;
    if (_tab != null && _tab.value != tab) _tab.value = tab;
  }

  /// Runs lightweight single-instance sampling only while visible and running.
  void setActive(bool active) {
    if (active == _active || _disposed) return;
    _active = active;
    _timerEffect?.call();
    _timerEffect = null;
    _timer?.cancel();
    _timer = null;
    if (!active) return;
    _tickClockIfNeeded();
    unawaited(refresh());
    _timerEffect = effect(() {
      final shouldTick = _active && isRunning.value;
      untracked(() => _syncTimer(shouldTick));
    });
  }

  void _syncTimer(bool shouldTick) {
    if (!shouldTick) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(refreshInterval, (_) {
      _tickClockIfNeeded();
      unawaited(refresh());
    });
  }

  /// Collects only this network's instance info and drains its event log
  /// cursor, swallowing failures so the last known state stays on screen.
  Future<void> refresh() async {
    if (_disposed || _refreshing) return;
    _refreshing = true;
    try {
      if (network.value != null) await running.refreshInstance(id, _backend);
    } catch (_) {
      // Keep what is on screen; the next tick retries.
    } finally {
      _refreshing = false;
    }
  }

  void dispose() {
    _disposed = true;
    _active = false;
    _timerEffect?.call();
    _timerEffect = null;
    _timer?.cancel();
    _timer = null;
    _credentialDerivationGen++;
    _publicKeyCache.clear();
    _lastCredentialsSnapshot = null;
    _lastUnmatchedCredentials = const [];
    _expandedEntries.clear();
    _counts.clear();
    // [loaded] lives in the shared store, which outlives this controller.
    disposeSignals();
  }
}
