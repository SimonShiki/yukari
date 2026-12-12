import 'package:flutter_test/flutter_test.dart';
import 'package:yukari_core/models/network_components.dart';
import 'package:yukari_core/utils/line_formats.dart';

void main() {
  test('parsePortForwards preserves comments on matching rules in order', () {
    final previous = [
      PortForward(
        protocol: 'TCP',
        bindAddress: '0.0.0.0:80',
        destinationAddress: '10.0.0.1:80',
        comment: 'first',
      ),
      PortForward(
        protocol: 'tcp',
        bindAddress: '0.0.0.0:80',
        destinationAddress: '10.0.0.1:80',
        comment: 'second',
      ),
    ];

    final parsed = parsePortForwards([
      'tcp://0.0.0.0:80/10.0.0.1:80',
      'TCP://0.0.0.0:80/10.0.0.1:80',
      'udp://0.0.0.0:53/10.0.0.1:53',
    ], previous: previous);

    expect(parsed.map((forward) => forward.comment), ['first', 'second', null]);
  });
}
