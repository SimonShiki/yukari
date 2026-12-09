import 'package:test/test.dart';
import 'package:yukari_core/models/network.dart';
import 'package:yukari_core/views/network_resolver.dart';

void main() {
  final networks = {
    'id-1': Network()..networkName = 'alpha',
    'id-2': Network()..networkName = 'dup',
    'id-3': Network()..networkName = 'dup',
    'id-4': Network()..networkName = 'id-1',
  };

  test('prefers exact ID match over networkName match', () {
    final resolved = resolveNetwork(networks, 'id-1');
    expect(resolved.id, 'id-1');
    expect(resolved.network.networkName, 'alpha');
  });

  test('matches unique networkName', () {
    final resolved = resolveNetwork(networks, 'alpha');
    expect(resolved.id, 'id-1');
  });

  test('throws ambiguous error with candidate IDs for duplicate names', () {
    expect(
      () => resolveNetwork(networks, 'dup'),
      throwsA(
        isA<NetworkResolutionException>()
            .having((e) => e.kind, 'kind', NetworkResolutionErrorKind.ambiguous)
            .having((e) => e.candidateIds, 'candidateIds', ['id-2', 'id-3']),
      ),
    );
  });

  test('throws notFound error when no network matches', () {
    expect(
      () => resolveNetwork(networks, 'missing'),
      throwsA(
        isA<NetworkResolutionException>().having(
          (e) => e.kind,
          'kind',
          NetworkResolutionErrorKind.notFound,
        ),
      ),
    );
  });
}
