import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals, visibleForTesting;
import 'package:qrs_dart/qrs_dart.dart';
import 'package:signals/signals.dart';

import '../../share/share_bundle.dart';
import '../../share/share_document.dart';
import '../../share/share_host_candidates.dart';
import '../../share/share_options.dart';
import '../../share/share_self_peer.dart';
import '../../share/share_targets.dart';

import '../signal_scope.dart';

part 'send_gif.dart';
part 'send_options.dart';
part 'send_settings.dart';

/// Drives the sender half of "Share via QR": the fountain-coded stream of masked
/// [ShareDocument]s, its playback, customizations, and GIF export.
class QrShareSendController with SignalScope {
  QrShareSendController({
    required List<ShareDocument> documents,
    required double refreshRate,
    this.random,
    this.resolve,
    this.extras = noShareExtras,
    Future<List<HostCandidate>> Function()? loadLocalHosts,
    Future<HostCandidate?> Function()? probePublicHost,
    this.resolvePublicKey,
    this.resolvePublicKeys,
  }) : _loadLocalHosts = loadLocalHosts ?? detectLocalHostCandidates,
       _probePublicHost = probePublicHost ?? detectPublicHostCandidate {
    this.documents = own(documents);
    fps = own(defaultShareFps(refreshRate));
    _rebuild();
    if (extras.selfPeerRequired || extras.selfPublicKeyAvailable) {
      unawaited(_prepareSelfPeerResources());
    }
  }

  /// The masked documents being streamed; may be empty only while waiting for
  /// a reachable host on a 0-peer network with wildcard listeners.
  late final Signal<List<ShareDocument>> documents;
  late final Signal<ShareDocument?> preview = own(extras.preview);

  final Random? random;
  final ShareExtras extras;
  final ShareResolver? resolve;
  final Future<List<HostCandidate>> Function() _loadLocalHosts;
  final Future<HostCandidate?> Function() _probePublicHost;
  final Future<String?> Function()? resolvePublicKey;
  final Future<Map<String, String>> Function()? resolvePublicKeys;

  late final Signal<SelfPeerMode> selfPeerMode = own(
    extras.selfPeerRequired ? SelfPeerMode.directOnly : SelfPeerMode.off,
  );
  late final Signal<String> selfHost = own('');
  late final Signal<bool> selfHostInvalid = own(false);
  late final Signal<bool> includeSelfPublicKey = own(true);
  late final Signal<Set<int>> excludedPeerIndices = own(const <int>{});
  late final Signal<bool> includeDns = own(false);
  late final Signal<bool> includeTransport = own(false);
  late final Signal<bool> includeStun = own(false);
  late final Signal<List<HostCandidate>> hostCandidates = own(const []);
  late final Signal<bool> probingPublicHost = own(false);

  late final Computed<List<ShareDocument>> summaryDocuments = derive(
    () => documents.value.isNotEmpty ? documents.value : [?preview.value],
  );
  late final Computed<bool> needsHost = derive(
    () =>
        documents.value.isEmpty &&
        extras.selfPeerNeedsHost &&
        (extras.selfPeerRequired ||
            selfPeerMode.value == SelfPeerMode.directOnly),
  );

  late final Signal<SendFrame?> frame = own(null);
  late final Signal<bool> playing = own(false);
  late final Signal<int> fps;
  late final Signal<QrShareDensity> density = own(QrShareDensity.easy);
  late final Signal<int> framesSent = own(0);
  late final Signal<int> blockCount = own(0);
  late final Signal<int> payloadBytes = own(0);
  late final Signal<bool> exporting = own(false);
  late final Signal<int> exported = own(0);

  late Uint8List _payload;
  late int _compressedBytes;
  late final _staticShare = own(false);
  bool get staticShare => _staticShare.value;

  int get _sliceSize => staticShare
      ? _compressedBytes
      : density.value.sliceSizeFor(_compressedBytes);

  SendSession? _session;
  Timer? _timer;
  Timer? _preRenderTimer;
  SendFrame? _preRendered;
  bool _disposed = false;
  bool _exportCancelled = false;
  bool _loadedLocalHosts = false;
  bool _resolvedKeyAttempted = false;
  String? _resolvedPublicKey;
  Map<String, String> _resolvedPublicKeys = const {};

  @visibleForTesting
  SendSession get session => _session!;

  Duration get _frameInterval => Duration(
    microseconds: (Duration.microsecondsPerSecond / fps.value).round(),
  );

  void _rebuild() {
    _cancelPreRender();
    if (documents.value.isEmpty) {
      _session = null;
      _staticShare.value = true;
      frame.value = null;
      framesSent.value = 0;
      blockCount.value = 0;
      payloadBytes.value = 0;
      return;
    }
    _payload = Uint8List.fromList(
      utf8.encode(encodeShareItems(documents.value)),
    );
    _compressedBytes = _compressedTransferBytes(_payload);
    _staticShare.value = fitsOneShareCode(_compressedBytes);
    final session = SendSession.forFile(
      _payload,
      filename: _shareFileName,
      contentType: shareContentType,
      sliceSize: _sliceSize,
      compress: true,
      random: random,
      prefix: '',
    );
    _session = session;
    framesSent.value = 0;
    blockCount.value = session.blockCount;
    payloadBytes.value = session.payloadBytes;
    _publish();
  }

  void _publish() {
    if (_disposed || _session == null) return;
    frame.value = _preRendered ?? _session!.next();
    _preRendered = null;
    framesSent.value = framesSent.value + 1;
    if (playing.value) _preRender();
  }

  void _preRender() {
    if (_session == null) return;
    _preRenderTimer?.cancel();
    _preRenderTimer = Timer(Duration.zero, () {
      _preRenderTimer = null;
      if (_disposed || _session == null) return;
      _preRendered = _session!.next();
    });
  }

  void _cancelPreRender() {
    _preRenderTimer?.cancel();
    _preRenderTimer = null;
    _preRendered = null;
  }

  void play() {
    if (_disposed || exporting.value || _session == null || staticShare || playing.value) {
      return;
    }
    playing.value = true;
    if (_preRendered == null) _preRender();
    _armTimer(_frameInterval);
  }

  void pause() {
    if (_disposed || !playing.value) return;
    playing.value = false;
    _timer?.cancel();
    _timer = null;
    _preRenderTimer?.cancel();
    _preRenderTimer = null;
  }

  void toggle() {
    if (_disposed || exporting.value) return;
    playing.value ? pause() : play();
  }

  void updateFps(int value) {
    if (_disposed || exporting.value || staticShare) return;
    final clamped = value.clamp(minShareFps, maxShareFps).toInt();
    if (clamped == fps.value) return;
    fps.value = clamped;
    if (playing.value) _armTimer(_frameInterval);
  }

  void updateDensity(QrShareDensity value) {
    if (_disposed || exporting.value || staticShare || value == density.value) {
      return;
    }
    density.value = value;
    _restart();
  }

  void _restart() {
    _rebuild();
    if (staticShare) {
      pause();
      return;
    }
    if (playing.value) _armTimer(_frameInterval);
  }

  void _armTimer(Duration delay) {
    _timer?.cancel();
    _timer = Timer(delay, _onTick);
  }

  void _onTick() {
    if (_disposed) return;
    final stopwatch = Stopwatch()..start();
    _publish();
    final remaining = _frameInterval - stopwatch.elapsed;
    _timer = Timer(remaining.isNegative ? Duration.zero : remaining, _onTick);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _timer?.cancel();
    _timer = null;
    _cancelPreRender();
    disposeSignals();
  }
}
