import 'package:flutter_test/flutter_test.dart';
import 'package:signals/signals.dart';
import 'package:yukari/controllers/multi_selection.dart';
import 'package:yukari/controllers/share_selection.dart';
import 'package:yukari/share/share_document.dart';
import 'package:yukari_core/models/network.dart';

import '../networks_fixture.dart';

void main() {
  test('shareSelection accepts a single 0-peer wildcard network', () async {
    await seedWith({
      'n1': Network()
        ..networkName = 'host-only'
        ..listeners = ['tcp://0.0.0.0:11010'],
    });
    final selectable = signal(['n1']);
    final selection = MultiSelection(selectable: selectable)
      ..enter()
      ..select(['n1']);
    addTearDown(() {
      selection.dispose();
      selectable.dispose();
    });
    final messages = <String>[];

    final route = shareSelection(
      kind: ShareKind.network,
      selection: selection,
      showMessage: messages.add,
    );

    expect(route, '/share/send/network/n1');
    expect(messages, isEmpty);
    expect(selection.selecting.value, isFalse);
  });
}
