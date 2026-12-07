import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Textos localizados enviados pelo Flutter para a Live Notification nativa.
class BackgroundNotificationLabels {
  final String activePrefix;
  final String elapsedPrefix;
  final String returnLabel;
  final String stopLabel;
  final String stoppingMessage;

  const BackgroundNotificationLabels({
    this.activePrefix = 'Coleta ativa',
    this.elapsedPrefix = 'Tempo decorrido',
    this.returnLabel = 'Retornar ao app',
    this.stopLabel = 'Parar coleta',
    this.stoppingMessage = 'Finalizando e salvando coleta...',
  });

  Map<String, String> toMap() => {
    'activePrefix': activePrefix,
    'elapsedPrefix': elapsedPrefix,
    'returnLabel': returnLabel,
    'stopLabel': stopLabel,
    'stoppingMessage': stoppingMessage,
  };
}

/// Serviço responsável por manter a coleta ativa em segundo plano com wakelock
/// de CPU (Android `PARTIAL_WAKE_LOCK` + `ForegroundService`) e notificação
/// persistente (Live Notification) contendo tempo decorrido e botões de ação.
class BackgroundRecordingService {
  static const MethodChannel _channel = MethodChannel(
    'br.edu.utfpr.roadify/background_recording',
  );

  final Future<void> Function(
    String title,
    DateTime startedAt,
    double distanceKm,
  )? _onStartOverride;
  final Future<void> Function(
    String title,
    DateTime startedAt,
    Duration elapsed,
    double distanceKm,
  )? _onUpdateOverride;
  final Future<void> Function()? _onStopOverride;

  final StreamController<void> _stopRequestsController =
      StreamController<void>.broadcast();
  bool _handlerRegistered = false;
  bool _pendingStopFlag = false;

  BackgroundRecordingService({
    Future<void> Function(
      String title,
      DateTime startedAt,
      double distanceKm,
    )? onStart,
    Future<void> Function(
      String title,
      DateTime startedAt,
      Duration elapsed,
      double distanceKm,
    )? onUpdate,
    Future<void> Function()? onStop,
  }) : _onStartOverride = onStart,
       _onUpdateOverride = onUpdate,
       _onStopOverride = onStop {
    _ensureChannelHandler();
  }

  Stream<void> get onStopRequested => _stopRequestsController.stream;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  void _ensureChannelHandler() {
    if (_handlerRegistered || _onStartOverride != null || _isWidgetTest) {
      return;
    }
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onStopRequestedFromNotification') {
        _pendingStopFlag = true;
        if (!_stopRequestsController.isClosed) {
          _stopRequestsController.add(null);
        }
      }
    });
  }

  /// Dispara programaticamente o pedido de parada vindo da notificação (usado em testes).
  void simulateStopFromNotification() {
    _pendingStopFlag = true;
    if (!_stopRequestsController.isClosed) {
      _stopRequestsController.add(null);
    }
  }

  Future<void> start({
    required String title,
    required DateTime startedAt,
    double distanceKm = 0.0,
    BackgroundNotificationLabels labels = const BackgroundNotificationLabels(),
  }) async {
    _pendingStopFlag = false;
    _ensureChannelHandler();
    if (_onStartOverride != null) {
      await _onStartOverride(title, startedAt, distanceKm);
      return;
    }
    if (_isWidgetTest || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      await _channel.invokeMethod<void>('startForegroundRecording', {
        'title': title,
        'startedAtEpochMs': startedAt.millisecondsSinceEpoch,
        'elapsedSeconds': 0,
        'distanceKm': distanceKm,
        ...labels.toMap(),
      });
    } catch (_) {}
  }

  Future<void> update({
    required String title,
    required DateTime startedAt,
    required Duration elapsed,
    required double distanceKm,
    BackgroundNotificationLabels? labels,
  }) async {
    if (_onUpdateOverride != null) {
      await _onUpdateOverride(title, startedAt, elapsed, distanceKm);
      return;
    }
    if (_isWidgetTest || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      await _channel.invokeMethod<void>('updateForegroundRecording', {
        'title': title,
        'startedAtEpochMs': startedAt.millisecondsSinceEpoch,
        'elapsedSeconds': elapsed.inSeconds,
        'distanceKm': distanceKm,
        if (labels != null) ...labels.toMap(),
      });
    } catch (_) {}
  }

  Future<void> stop() async {
    _pendingStopFlag = false;
    if (_onStopOverride != null) {
      await _onStopOverride();
      return;
    }
    if (_isWidgetTest || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      await _channel.invokeMethod<void>('stopForegroundRecording');
    } catch (_) {}
  }

  Future<bool> consumePendingStopRequest() async {
    if (_pendingStopFlag) {
      _pendingStopFlag = false;
      return true;
    }
    if (_onStartOverride != null ||
        _isWidgetTest ||
        !(Platform.isAndroid || Platform.isIOS)) {
      return false;
    }
    try {
      final pending = await _channel.invokeMethod<bool>(
        'consumePendingStopRequest',
      );
      return pending == true;
    } catch (_) {
      return false;
    }
  }

  void dispose() {
    unawaited(_stopRequestsController.close());
  }
}
