import 'package:flutter_test/flutter_test.dart';
import 'package:yukari_core/models/models.dart';
import 'package:yukari_core/utils/deep_equals.dart';

void main() {
  test('deepEquals handles scalars, lists, and nested maps', () {
    final sameMap = {'a': 1};
    expect(deepEquals(sameMap, sameMap), isTrue);
    expect(deepEquals(1, 1), isTrue);
    expect(deepEquals(1, 2), isFalse);
    expect(deepEquals([1, 2], [1, 2]), isTrue);
    expect(deepEquals([1, 2], [1, 3]), isFalse);
    expect(deepEquals([1, 2], [1]), isFalse);
    expect(
      deepEquals(
        {
          'a': [
            1,
            {'b': 'x'},
          ],
          'c': null,
        },
        {
          'a': [
            1,
            {'b': 'x'},
          ],
          'c': null,
        },
      ),
      isTrue,
    );
    expect(
      deepEquals(
        {
          'a': {'b': 1},
        },
        {
          'a': {'b': 2},
        },
      ),
      isFalse,
    );
    expect(deepEquals({'a': 1}, {'b': 1}), isFalse);
    expect(deepEquals({'a': 1}, [1]), isFalse);
  });

  test(
    'Network.sameConfigAs ignores timestamps and detects nested changes',
    () {
      final a = Network(
        networkName: 'alpha',
        createdAt: DateTime.utc(2025, 1, 1),
        updatedAt: DateTime.utc(2025, 1, 1),
        additionalConfiguration: {
          'nested': {'k': 'v'},
        },
      );
      final b = a.copy()
        ..createdAt = DateTime.utc(2026, 1, 1)
        ..updatedAt = DateTime.utc(2026, 2, 1);

      expect(a.sameConfigAs(b), isTrue);

      (b.additionalConfiguration['nested'] as Map)['k'] = 'changed';
      expect(a.sameConfigAs(b), isFalse);

      final c = a.copy()..hostname = 'new-host';
      expect(a.sameConfigAs(c), isFalse);
    },
  );
}
