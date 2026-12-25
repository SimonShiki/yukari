import 'package:test/test.dart';
import 'package:yukari_core/models/models.dart';

void main() {
  group('RuntimeLogLevel', () {
    test('parses canonical names, aliases, and mixed casing', () {
      expect(RuntimeLogLevel.tryParse('off'), RuntimeLogLevel.off);
      expect(RuntimeLogLevel.tryParse('DISABLED'), RuntimeLogLevel.off);
      expect(RuntimeLogLevel.tryParse(' error '), RuntimeLogLevel.error);
      expect(RuntimeLogLevel.tryParse('warn'), RuntimeLogLevel.warn);
      expect(RuntimeLogLevel.tryParse('Warning'), RuntimeLogLevel.warn);
      expect(RuntimeLogLevel.tryParse('INFO'), RuntimeLogLevel.info);
      expect(RuntimeLogLevel.tryParse('debug'), RuntimeLogLevel.debug);
      expect(RuntimeLogLevel.tryParse('trace'), RuntimeLogLevel.trace);
      expect(RuntimeLogLevel.tryParse('verbose'), isNull);
      expect(() => RuntimeLogLevel.parse('verbose'), throwsFormatException);
    });
  });

  group('RuntimeLogEntry', () {
    test('round-trips JSON and derives UTC timestamp', () {
      final entry = RuntimeLogEntry.fromJson({
        'seq': 7,
        'timestamp_ms': 1700000000123,
        'level': 'WARNING',
        'target': 'CORE::peer',
        'message': 'reconnecting',
      });

      expect(entry.seq, 7);
      expect(entry.timestampMs, 1700000000123);
      expect(
        entry.time,
        DateTime.fromMillisecondsSinceEpoch(1700000000123, isUtc: true),
      );
      expect(entry.level, RuntimeLogLevel.warn);
      expect(entry.target, 'CORE::peer');
      expect(entry.message, 'reconnecting');
      expect(entry.toJson(), {
        'seq': 7,
        'timestamp_ms': 1700000000123,
        'level': 'warn',
        'target': 'CORE::peer',
        'message': 'reconnecting',
      });
      expect(
        entry,
        const RuntimeLogEntry(
          seq: 7,
          timestampMs: 1700000000123,
          level: RuntimeLogLevel.warn,
          target: 'CORE::peer',
          message: 'reconnecting',
        ),
      );
      expect(
        entry.hashCode,
        const RuntimeLogEntry(
          seq: 7,
          timestampMs: 1700000000123,
          level: RuntimeLogLevel.warn,
          target: 'CORE::peer',
          message: 'reconnecting',
        ).hashCode,
      );
    });

    test('rejects missing or invalid fields', () {
      final valid = <String, Object?>{
        'seq': 1,
        'timestamp_ms': 1000,
        'level': 'info',
        'target': 'CORE',
        'message': 'ready',
      };
      expect(
        () => RuntimeLogEntry.fromJson({...valid, 'seq': '1'}),
        throwsFormatException,
      );
      expect(
        () => RuntimeLogEntry.fromJson({...valid, 'timestamp_ms': 1.5}),
        throwsFormatException,
      );
      expect(
        () => RuntimeLogEntry.fromJson({...valid, 'level': 3}),
        throwsFormatException,
      );
      expect(
        () => RuntimeLogEntry.fromJson({...valid, 'level': 'nope'}),
        throwsFormatException,
      );
      expect(
        () => RuntimeLogEntry.fromJson({...valid, 'target': null}),
        throwsFormatException,
      );
      expect(
        () => RuntimeLogEntry.fromJson({...valid, 'message': true}),
        throwsFormatException,
      );
    });
  });

  group('RuntimeLogBatch', () {
    test('round-trips JSON and exposes empty constant', () {
      expect(RuntimeLogBatch.empty.latestSeq, 0);
      expect(RuntimeLogBatch.empty.dropped, isFalse);
      expect(RuntimeLogBatch.empty.entries, isEmpty);

      final batch = RuntimeLogBatch.fromJson({
        'latest_seq': 12,
        'dropped': true,
        'entries': [
          {
            'seq': 11,
            'timestamp_ms': 2000,
            'level': 'debug',
            'target': 'net',
            'message': 'ping',
          },
          {
            'seq': 12,
            'timestamp_ms': 2001,
            'level': 'error',
            'target': 'net',
            'message': 'timeout',
          },
        ],
      });

      expect(batch.latestSeq, 12);
      expect(batch.dropped, isTrue);
      expect(batch.entries, hasLength(2));
      expect(batch.entries.first.seq, 11);
      expect(batch.entries.last.level, RuntimeLogLevel.error);
      expect(batch.toJson(), {
        'latest_seq': 12,
        'dropped': true,
        'entries': [
          {
            'seq': 11,
            'timestamp_ms': 2000,
            'level': 'debug',
            'target': 'net',
            'message': 'ping',
          },
          {
            'seq': 12,
            'timestamp_ms': 2001,
            'level': 'error',
            'target': 'net',
            'message': 'timeout',
          },
        ],
      });
    });

    test('rejects malformed payloads', () {
      expect(
        () => RuntimeLogBatch.fromJson({
          'latest_seq': '0',
          'dropped': false,
          'entries': <Object?>[],
        }),
        throwsFormatException,
      );
      expect(
        () => RuntimeLogBatch.fromJson({
          'latest_seq': 0,
          'dropped': 'no',
          'entries': <Object?>[],
        }),
        throwsFormatException,
      );
      expect(
        () => RuntimeLogBatch.fromJson({
          'latest_seq': 0,
          'dropped': false,
          'entries': 'not-a-list',
        }),
        throwsFormatException,
      );
      expect(
        () => RuntimeLogBatch.fromJson({
          'latest_seq': 0,
          'dropped': false,
          'entries': ['not-a-map'],
        }),
        throwsFormatException,
      );
    });
  });
}
