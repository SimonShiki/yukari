import 'dart:async';

import 'package:signals/signals.dart';

import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/storage/network_store.dart';

import '../utils/optimistic_store.dart';
import 'network_sync.dart';

part 'network_edits.dart';

/// Private backing signal for the global network collection.
/// Use [networks] for readonly access.
final Signal<Map<String, Network>> _networks = signal(
  const <String, Network>{},
);

/// Every saved network, keyed by id, in an unmodifiable map.
///
/// [init] loads the persisted networks once at startup. [addNetwork],
/// [updateNetwork], [deleteNetwork] and [reorderNetworks] change them; read
/// through [networks.value] or subscribe in an effect.
///
/// Each mutation applies optimistically and rolls back when the write fails,
/// and the mutations run one at a time, so two of them cannot interleave. They
/// persist through the [NetworkStore] that the background service reads.
ReadonlySignal<Map<String, Network>> get networks => _networks;

NetworkStore? _store;
NetworkSync? _sync;

/// Runs every network mutation one at a time.
final _mutations = MutationQueue();

/// Loads the persisted networks out of [store].
///
/// Call once at app startup, before any network operation.
Future<void> init(NetworkStore store) async {
  await dispose();
  _store = store;
  _networks.value = Map.unmodifiable(await store.load());
}

/// Starts watching for external `networks.json` changes (e.g. from
/// `yukari-cli`). Kept separate from [init] so widget tests stay isolated.
void startExternalSync() {
  final store = _store;
  if (store == null || _sync != null) return;
  _sync = NetworkSync(store: store, onExternalChange: reload)..start();
}

/// Reloads networks from disk when changed externally, preserving any active
/// debounced editor drafts in `_pendingNetworkEdits`.
Future<void> reload() => _mutations.enqueue(() async {
  final store = _store;
  if (store == null) return;
  final disk = await store.load();
  _sync?.recordKnownFileState();
  if (_mapsMatch(_networks.peek(), disk)) return;
  _networks.value = Map<String, Network>.unmodifiable(disk);
});

bool _mapsMatch(Map<String, Network> a, Map<String, Network> b) {
  if (a.length != b.length) return false;
  final aKeys = a.keys.toList(growable: false);
  final bKeys = b.keys.toList(growable: false);
  for (var i = 0; i < aKeys.length; i++) {
    final key = aKeys[i];
    if (key != bKeys[i]) return false;
    if (!a[key]!.sameConfigAs(b[key]!)) return false;
  }
  return true;
}

Future<void> _mutateOptimistically(
  Map<String, Network> optimisticNext,
  void Function(Map<String, Network> disk) transform,
) async {
  final previous = _networks.peek();
  _networks.value = Map<String, Network>.unmodifiable(optimisticNext);
  try {
    final result = await _store!.mutate(transform);
    _sync?.recordKnownFileState();
    if (!_mapsMatch(optimisticNext, result.networks)) {
      _networks.value = Map<String, Network>.unmodifiable(result.networks);
    }
  } catch (_) {
    _networks.value = previous;
    rethrow;
  }
}

/// Reserved names, including pending renames, excluding [exceptId].
Iterable<String> networkNames({String? exceptId}) => {
  for (final entry in _networks.peek().entries)
    if (entry.key != exceptId) ...[
      entry.value.networkName,
      latestNetwork(entry.key)!.networkName,
    ],
};

/// Every saved network (with pending edits applied), excluding [exceptId].
Iterable<Network> latestNetworks({String? exceptId}) => [
  for (final entry in _networks.peek().entries)
    if (entry.key != exceptId) latestNetwork(entry.key)!,
];

/// Adds the network as [key].
///
/// Throws [StateError] when [key] is already taken.
Future<void> addNetwork(String key, Network network) =>
    _mutations.enqueue(() async {
      final saved = _networks.peek();
      if (saved.containsKey(key)) {
        throw StateError('Network already exists: $key');
      }
      await _mutateOptimistically(Map.of(saved)..[key] = network, (disk) {
        if (disk.containsKey(key)) {
          throw StateError('Network already exists: $key');
        }
        disk[key] = network;
      });
    });

/// Replaces the network saved as [key].
///
/// Throws [StateError] when no network has that key.
Future<void> updateNetwork(String key, Network network) =>
    _mutations.enqueue(() async {
      final saved = _networks.peek();
      if (!saved.containsKey(key)) {
        throw StateError('Network does not exist: $key');
      }
      await _mutateOptimistically(Map.of(saved)..[key] = network, (disk) {
        disk[key] = network;
      });
    });

/// Removes the network saved as [key], and any deferred edit to it.
///
/// Succeeds silently when no network has that key.
Future<void> deleteNetwork(String key) => _mutations.enqueue(() async {
  _discardNetworkEdit(key);
  final saved = _networks.peek();
  if (!saved.containsKey(key)) return;
  await _mutateOptimistically(Map.of(saved)..remove(key), (disk) {
    disk.remove(key);
  });
});

/// Moves the network at [oldIndex] to [newIndex], which is where it ends up
/// after the move rather than the index it lands in front of.
///
/// Succeeds silently when either index is out of bounds, or when the move
/// leaves the order unchanged.
Future<void> reorderNetworks(int oldIndex, int newIndex) =>
    _mutations.enqueue(() async {
      final saved = _networks.peek();
      final keys = saved.keys.toList();

      if (oldIndex < 0 ||
          oldIndex >= keys.length ||
          newIndex < 0 ||
          newIndex > keys.length) {
        return;
      }

      if (newIndex > oldIndex) newIndex--;
      if (oldIndex == newIndex) return;

      keys.insert(newIndex, keys.removeAt(oldIndex));
      final optimistic = <String, Network>{
        for (final key in keys) key: saved[key]!,
      };

      await _mutateOptimistically(optimistic, (disk) {
        final ordered = <String, Network>{};
        for (final key in keys) {
          if (disk.remove(key) case final net?) {
            ordered[key] = net;
          }
        }
        ordered.addAll(disk);
        disk
          ..clear()
          ..addAll(ordered);
      });
    });

/// Flushes deferred editor saves and waits for every queued mutation.
Future<void> settled() async {
  await flushNetworkEdits();
  await _mutations.settled();
}

/// Drops the store and every deferred edit, once the queued mutations finish.
Future<void> dispose() async {
  _sync?.dispose();
  _sync = null;
  await settled();
  for (final id in _pendingNetworkEdits.keys.toList()) {
    _discardNetworkEdit(id);
  }
  _store = null;
}
