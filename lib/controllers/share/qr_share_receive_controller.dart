import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:qrs_dart/qrs_dart.dart';

import '../../share/image_qr_scan.dart';
import '../../share/share_bundle.dart';
import '../../share/share_document.dart';
import '../../share/share_import.dart';
import '../../share/share_receive_session.dart';
import '../../signals/locale.dart';
import '../../utils/transfer_rate.dart';

import '../signal_scope.dart';

part 'receive_actions.dart';

/// The receive page's state: feeds payloads into a [ReceiveSession], follows
/// its progress and turns a completed transfer into the [ShareDocument]s it
/// carries, one for a single share, several for a bundle.
///
/// Every dependency is injected, so tests drive camera frames, a worker-free
/// scanner, the importer and the clock without a plugin or an isolate.
class QrShareReceiveController with SignalScope {
  /// Creates a controller; [cameraAvailable] defaults to [platformHasCamera].
  QrShareReceiveController({
    bool? cameraAvailable,
    ShareImporter? importer,
    this.showMessage,
    ImageScanner? imageScanner,
    int Function()? nowMicros,
  }) : cameraAvailable = cameraAvailable ?? platformHasCamera(),
       _importer = importer ?? ShareImporter.defaults,
       _imageScanner = imageScanner ?? scanImageForQrPayloads,
       _rate = TransferRateMeter(nowMicros: nowMicros);

  /// Whether `mobile_scanner` has a camera backend on this platform.
  final bool cameraAvailable;

  /// Reports a user-visible outcome; the page shows it in a snackbar.
  final void Function(String message)? showMessage;

  /// The receiving session that owns the fountain decoder; it bounds every
  /// size a hostile frame names.
  final ShareReceiveSession _session = ShareReceiveSession();

  // The transfer: blocks needed and decoded, accepted frames, the per-block
  // status (`1` decoded, the pending degree, `0` unknown), and the shares once
  // the transfer completes.
  late final k = own<int>(0);
  late final decoded = own<int>(0);
  late final frames = own<int>(0);
  late final status = own<List<int>>(const <int>[]);
  late final shares = own<List<ShareDocument>>(const <ShareDocument>[]);

  // The page's feedback and controls: a localized error, the measured speed,
  // the camera pace, the image scan's progress, the save flags.
  late final error = own<String?>(null);
  late final speed = own<double>(0);
  late final pace = own<ScanPace>(ScanPace.balanced);
  late final imageProgress = own<({int done, int total})?>(null);
  late final saving = own<bool>(false);
  late final saved = own<bool>(false);
  late final scannerRestart = own<int>(0);
  late final hasStarted = derive<bool>(
    () => shares.value.isNotEmpty || frames.value > 0,
  )..peek();
  late final scanningImage = derive<bool>(() => imageProgress.value != null)
    ..peek();

  final ShareImporter _importer;
  final ImageScanner _imageScanner;
  final TransferRateMeter _rate;

  int _acceptedFrames = 0;
  int _checksum = 0;

  /// Bumped by [reset] and by [scanImage], so a stale image scan cannot feed a
  /// session the user already forgot.
  int _imageScan = 0;

  double? _summarySpeed;
  bool _disposed = false;

  /// Feeds one raw QR payload into the session.
  ///
  /// Transient outcomes (empty, invalid, duplicate) are silent: a camera sees
  /// non-Yukari QR codes constantly, and each one must not raise an error.
  ScanOutcome addPayload(String? raw) {
    if (_disposed || raw == null || raw.isEmpty) return ScanOutcome.empty;

    final transferInProgress =
        frames.value > 0 && shares.value.isEmpty && !_session.isComplete;
    final ScanOutcome result;
    try {
      result = _session.addScan(raw);
    } on Object {
      return ScanOutcome.invalid;
    }

    // A frame whose checksum differs belongs to another transfer. Detecting it
    // from the checksum instead of [ScanOutcome.started] also covers a
    // one-block share, whose first frame starts *and* completes the transfer.
    if (_session.checksum != _checksum) {
      _checksum = _session.checksum;
      _forgetRate();
      shares.value = const <ShareDocument>[];
      error.value = null;
      if (transferInProgress) {
        showMessage?.call(l10n.value.shareReceiveDifferentShare);
      }
    }
    if (result == ScanOutcome.complete) _complete();
    _sync();
    return result;
  }

  /// Updates the camera scanner pace requested by the UI.
  void setPace(ScanPace next) {
    if (_disposed || pace.value == next) return;
    pace.value = next;
  }

  /// Forgets the current transfer, e.g. to scan another share.
  void reset() {
    if (_disposed) return;
    final hadAttempt =
        frames.peek() > 0 || error.peek() != null || shares.peek().isNotEmpty;
    _session.reset();
    _checksum = 0;
    _imageScan++; // cancels an image scan still feeding the session
    _forgetRate();
    shares.value = const <ShareDocument>[];
    error.value = null;
    imageProgress.value = null;
    saved.value = false;
    _sync();
    if (hadAttempt) {
      scannerRestart.value = scannerRestart.peek() + 1;
    }
  }

  /// Reads the shares a completed transfer carries.
  void _complete() {
    final result = _session.result;
    if (result == null) return;

    final documents = _documentsOf(result);
    error.value = documents == null ? l10n.value.shareReceiveInvalid : null;
    shares.value = documents ?? const <ShareDocument>[];
    unawaited(HapticFeedback.mediumImpact());
  }

  /// The shares [result] carries, or null when it is not a Yukari share.
  List<ShareDocument>? _documentsOf(ReceiveResult result) {
    // The metadata is written by the sender, so the content type is the only
    // thing that says "this transfer is a Yukari share" before the JSON is
    // trusted; decodeShareItems then validates every field.
    if (result.meta.contentType != shareContentType) return null;
    // A share is already rejected for this by the decode; checking before the
    // decode keeps a hostile multi-MB transfer from being decoded first.
    if (result.data.length > shareMaxBytes) return null;
    try {
      return decodeShareItems(utf8.decode(result.data));
    } on Object {
      return null;
    }
  }

  /// Mirrors the session into the signals, touching each only when it changed.
  void _sync() {
    final blocks = _session.blockStatus;
    if (k.value != _session.k) k.value = _session.k;
    if (decoded.value != _session.decodedCount) {
      decoded.value = _session.decodedCount;
    }
    if (frames.value != _session.encodedCount) {
      frames.value = _session.encodedCount;
    }
    if (!listEquals(status.value, blocks)) status.value = blocks;

    // Accepted frames only: a repeated frame carries no new payload, and the
    // reading then ages out of the window while the camera keeps showing it.
    final accepted = _session.encodedCount - _acceptedFrames;
    _acceptedFrames = _session.encodedCount;
    if (accepted > 0) {
      // A frame header carries the payload size and the block count, so
      // `bytes / k` is the mean original block size.
      final perFrame = _session.k == 0
          ? 0
          : (_session.bytes / _session.k).round();
      _rate.record(accepted * perFrame);
    }

    // A finished transfer has no "current" rate; the meter turns its payload
    // and duration into the average that stays true.
    if (_summarySpeed == null && _session.isComplete) {
      _summarySpeed = _rate.averageBytesPerSecond(_session.bytes);
    }
    final nextSpeed = _summarySpeed ?? _rate.bytesPerSecond;
    if (speed.value != nextSpeed) speed.value = nextSpeed;
  }

  /// Drops the rate history of the transfer that just ended.
  void _forgetRate() {
    _rate.clear();
    _acceptedFrames = 0;
    _summarySpeed = null;
  }

  /// Frees the signals this controller owns.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    disposeSignals();
  }
}

/// How hard the camera card pushes the scanner.
///
/// Power against throughput: relaxed leaves 250 ms between attempts (the camera
/// keeps its exposure, the battery lasts), turbo removes the throttle.
enum ScanPace { relaxed, balanced, turbo }

/// Whether `mobile_scanner` ships a camera backend for this platform.
bool platformHasCamera() => Platform.isAndroid;
