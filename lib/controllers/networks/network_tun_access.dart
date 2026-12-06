import 'package:yukari_core/backend/backend.dart';
import 'package:yukari_core/models/models.dart';

/// Checks whether [network] may open its TUN device, explaining missing
/// privileges through [onElevationRequired] when needed.
Future<bool> ensureTunAccess(
  NetworkBackend backend,
  Network network, {
  Future<void> Function(Network network)? onElevationRequired,
}) async {
  switch (await backend.tunAccess(network)) {
    case TunAccess.denied:
      return false;
    case TunAccess.elevationRequired:
      await onElevationRequired?.call(network);
      return false;
    case TunAccess.granted:
      return true;
  }
}
