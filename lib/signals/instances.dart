import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:signals/signals.dart';
import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/instance.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/models/peer.dart';

import 'instance_logs.dart';
import 'networks.dart' as saved;

part 'instance_equality.dart';

/// Default coalescing window for backend `instanceChanges` notifications.
const instanceChangesDebounce = Duration(milliseconds: 150);

final Signal<Map<String, Instance>> _instances = signal({});
final Signal<bool> _loaded = signal(false);
final Signal<int> _revision = signal(0);
final Map<String, Map<String, Network>> _collectedNetworks = {};

/// The running instances, keyed by network id, as of the last collection.
ReadonlySignal<Map<String, Instance>> get instances => _instances;

/// Whether the backend answered at least once.
ReadonlySignal<bool> get instancesLoaded => _loaded;

/// Successful collection sequence, for consumers that recheck external state
/// even when the instance data is unchanged.
ReadonlySignal<int> get instancesRevision => _revision;

Future<Map<String, Instance>>? _inFlight;
NetworkBackend? _refreshingBackend;
final Map<(String, NetworkBackend), Future<Instance?>> _inFlightById = {};
StreamSubscription<void>? _changesSub;
Timer? _debounceTimer;
int _generation = 0;
int _publishEpoch = 0;

/// Subscribes to [backend.instanceChanges] and triggers debounced refreshes so
/// lifecycle, peer, DHCP, TUN, and error updates propagate without polling.
void bindInstanceChanges(
  NetworkBackend backend, {
  Duration debounce = instanceChangesDebounce,
}) {
  unbindInstanceChanges();
  final boundGeneration = _generation;
  var dirty = false;
  late final StreamSubscription<void> sub;

  bool isActive() =>
      boundGeneration == _generation && identical(_changesSub, sub);

  void schedule() {
    if (_debounceTimer != null || !isActive()) return;
    _debounceTimer = Timer(debounce, () {
      _debounceTimer = null;
      if (!isActive()) return;
      unawaited(refreshInstances(backend).catchError((_) => _instances.peek()));
    });
  }

  sub = backend.instanceChanges.listen((_) {
    if (!isActive()) return;
    if (_inFlight case final inFlight?
        when identical(_refreshingBackend, backend)) {
      if (!dirty) {
        dirty = true;
        unawaited(
          inFlight
              .catchError((_) => _instances.peek())
              .whenComplete(() {
                if (dirty && isActive()) {
                  dirty = false;
                  schedule();
                }
              }),
        );
      }
      return;
    }
    schedule();
  });
  _changesSub = sub;
}

/// Cancels any active `instanceChanges` subscription and pending debounce.
void unbindInstanceChanges() {
  _debounceTimer?.cancel();
  _debounceTimer = null;
  unawaited(_changesSub?.cancel());
  _changesSub = null;
}

/// Collects every running instance once for concurrent callers of [backend],
/// drains monotonic event logs, and publishes changed entries.
Future<Map<String, Instance>> refreshInstances(NetworkBackend backend) {
  final inFlight = _inFlight;
  if (inFlight != null && identical(_refreshingBackend, backend)) {
    return inFlight;
  }
  final started = _collect(backend, _generation);
  _inFlight = started;
  _refreshingBackend = backend;
  return started.whenComplete(() {
    if (identical(_inFlight, started)) {
      _inFlight = null;
      _refreshingBackend = null;
    }
  });
}

/// Collects one running instance [id] without polling every instance, drains
/// its event log cursor, and updates only [id] in [instances].
Future<Instance?> refreshInstance(String id, NetworkBackend backend) {
  final fullInFlight = _inFlight;
  if (fullInFlight != null && identical(_refreshingBackend, backend)) {
    return fullInFlight.then((_) => _instances.peek()[id]);
  }
  final key = (id, backend);
  final existing = _inFlightById[key];
  if (existing != null) return existing;
  final started = _collectOne(id, backend, _generation);
  _inFlightById[key] = started;
  return started.whenComplete(() {
    if (identical(_inFlightById[key], started)) {
      _inFlightById.remove(key);
    }
  });
}

Future<Map<String, Instance>> _collect(
  NetworkBackend backend,
  int generation,
) async {
  final networks = saved.networks.peek();
  final collected = await backend.collect(networks);
  if (generation != _generation) return collected;
  await Future.wait([
    for (final id in collected.keys) _drainLogsSafely(id, backend),
  ]);
  if (generation != _generation) return collected;
  batch(() {
    _publishInstances(collected, networks);
    _loaded.value = true;
    _revision.value = _revision.peek() + 1;
  });
  return collected;
}

Future<Instance?> _collectOne(
  String id,
  NetworkBackend backend,
  int generation,
) async {
  final epoch = _publishEpoch;
  final networks = saved.networks.peek();
  final info = await backend.collectInstanceInfo(id);
  if (generation != _generation || epoch != _publishEpoch) return null;
  final network = networks[id];
  final hydrated = info != null && network != null
      ? Instance.fromJsonAndNetwork(info, network)
      : null;
  if (hydrated != null) {
    await _drainLogsSafely(id, backend);
    if (generation != _generation || epoch != _publishEpoch) return null;
  }
  batch(() {
    _publishSingleInstance(id, hydrated, networks);
    _loaded.value = true;
    _revision.value = _revision.peek() + 1;
  });
  return hydrated;
}

Future<void> _drainLogsSafely(String id, NetworkBackend backend) async {
  try {
    await drainInstanceLogs(id, backend);
  } catch (_) {
    // Log drain failures must not discard fresh instance state.
  }
}

/// Forgets [ids], such as after they are deleted or stopped.
void forgetInstances(Iterable<String> ids) {
  final forgotten = ids.toSet();
  if (forgotten.isEmpty) return;
  _publishEpoch++;
  for (final id in forgotten) {
    _collectedNetworks.remove(id);
  }
  if (!forgotten.any(_instances.peek().containsKey)) return;
  _instances.value = Map.unmodifiable({
    for (final MapEntry(:key, :value) in _instances.peek().entries)
      if (!forgotten.contains(key)) key: value,
  });
}

/// Resets the store and unbinds any event listener (used between tests).
void initInstances() {
  _generation++;
  _publishEpoch = 0;
  unbindInstanceChanges();
  _inFlight = null;
  _refreshingBackend = null;
  _inFlightById.clear();
  _collectedNetworks.clear();
  batch(() {
    if (_instances.peek().isNotEmpty) _instances.value = const {};
    _loaded.value = false;
    _revision.value = 0;
  });
}

void _publishInstances(
  Map<String, Instance> collected,
  Map<String, Network> networks,
) {
  _publishEpoch++;
  final current = _instances.peek();
  final next = <String, Instance>{};
  var allReused = current.length == collected.length;
  final currentKeys = current.keys.iterator;
  for (final MapEntry(:key, :value) in collected.entries) {
    final previous = current[key];
    final sameNetworks = identical(networks, _collectedNetworks[key]);
    _collectedNetworks[key] = networks;
    final reused =
        sameNetworks && previous != null && _sameInstance(previous, value);
    next[key] = reused ? previous : value;
    if (allReused) {
      allReused =
          reused && currentKeys.moveNext() && currentKeys.current == key;
    }
  }
  _collectedNetworks.removeWhere((key, _) => !collected.containsKey(key));
  if (allReused) return;
  _instances.value = Map.unmodifiable(next);
}

void _publishSingleInstance(
  String id,
  Instance? value,
  Map<String, Network> networks,
) {
  final current = _instances.peek();
  final previous = current[id];
  if (value == null) {
    _collectedNetworks.remove(id);
    if (previous == null) return;
    _instances.value = Map.unmodifiable({
      for (final entry in current.entries)
        if (entry.key != id) entry.key: entry.value,
    });
    return;
  }
  final sameNetworks = identical(networks, _collectedNetworks[id]);
  _collectedNetworks[id] = networks;
  if (sameNetworks && previous != null && _sameInstance(previous, value)) {
    return;
  }
  if (current.containsKey(id)) {
    _instances.value = Map.unmodifiable({
      for (final entry in current.entries)
        entry.key: entry.key == id ? value : entry.value,
    });
    return;
  }
  final ordered = <String, Instance>{};
  for (final key in networks.keys) {
    if (key == id) {
      ordered[id] = value;
    } else if (current[key] case final existing?) {
      ordered[key] = existing;
    }
  }
  for (final entry in current.entries) {
    ordered.putIfAbsent(entry.key, () => entry.value);
  }
  ordered.putIfAbsent(id, () => value);
  _instances.value = Map.unmodifiable(ordered);
}
