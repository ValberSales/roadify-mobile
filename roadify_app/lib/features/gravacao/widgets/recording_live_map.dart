import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';

/// Mapa Google exibido durante a gravação, mostrando em tempo real a posição
/// do usuário (marcador + círculo de precisão) e o trajeto já percorrido.
///
/// Recebe as posições via [position], que deve ser alimentado pelo mesmo
/// stream de GPS usado na coleta, evitando uma segunda assinatura de GPS.
class RecordingLiveMap extends StatefulWidget {
  final ValueListenable<Position?> position;
  final double height;

  const RecordingLiveMap({super.key, required this.position, this.height = 260});

  @override
  State<RecordingLiveMap> createState() => _RecordingLiveMapState();
}

class _RecordingLiveMapState extends State<RecordingLiveMap> {
  static const double _followZoom = 18;
  static const int _maxTrailPoints = 3000;
  static const double _minTrailStepMeters = 2;

  final Completer<GoogleMapController> _controller = Completer();
  final List<LatLng> _trail = [];
  Position? _current;
  bool _follow = true;

  @override
  void initState() {
    super.initState();
    _current = widget.position.value;
    if (_current != null) _trail.add(_toLatLng(_current!));
    widget.position.addListener(_onPositionChanged);
  }

  @override
  void didUpdateWidget(covariant RecordingLiveMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position != widget.position) {
      oldWidget.position.removeListener(_onPositionChanged);
      widget.position.addListener(_onPositionChanged);
    }
  }

  @override
  void dispose() {
    widget.position.removeListener(_onPositionChanged);
    if (_controller.isCompleted) {
      unawaited(_controller.future.then((c) => c.dispose()));
    }
    super.dispose();
  }

  LatLng _toLatLng(Position p) => LatLng(p.latitude, p.longitude);

  void _onPositionChanged() {
    final position = widget.position.value;
    if (position == null || !mounted) return;
    final point = _toLatLng(position);

    if (_trail.isEmpty ||
        Geolocator.distanceBetween(
              _trail.last.latitude,
              _trail.last.longitude,
              point.latitude,
              point.longitude,
            ) >=
            _minTrailStepMeters) {
      _trail.add(point);
      if (_trail.length > _maxTrailPoints) _trail.removeAt(0);
    }
    setState(() => _current = position);
    if (_follow) unawaited(_moveCameraTo(position));
  }

  Future<void> _moveCameraTo(Position position) async {
    if (!_controller.isCompleted) return;
    final controller = await _controller.future;
    if (!mounted) return;
    await controller.animateCamera(
      CameraUpdate.newCameraPosition(
        CameraPosition(
          target: _toLatLng(position),
          zoom: _followZoom,
          // Gira o mapa conforme o sentido de deslocamento, quando válido.
          bearing: position.heading.isFinite && position.speed > 1
              ? position.heading
              : 0,
        ),
      ),
    );
  }

  void _recenter() {
    setState(() => _follow = true);
    final position = _current;
    if (position != null) unawaited(_moveCameraTo(position));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final position = _current;
    final target = position == null ? null : _toLatLng(position);

    return Container(
      key: const ValueKey('recording-live-map'),
      height: widget.height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Stack(
        children: [
          // Toque do usuário no mapa pausa o "seguir" (movimentos
          // programáticos da câmera não geram eventos de ponteiro).
          Listener(
            onPointerDown: (_) {
              if (_follow) setState(() => _follow = false);
            },
            child: GoogleMap(
            initialCameraPosition: CameraPosition(
              // Centro aproximado do Brasil até o primeiro fix de GPS.
              target: target ?? const LatLng(-14.235, -51.925),
              zoom: target == null ? 3 : _followZoom,
            ),
            onMapCreated: (controller) {
              if (!_controller.isCompleted) _controller.complete(controller);
              final current = _current;
              if (current != null) unawaited(_moveCameraTo(current));
            },
            markers: {
              if (target != null)
                Marker(
                  markerId: const MarkerId('current-position'),
                  position: target,
                  anchor: const Offset(0.5, 0.5),
                  flat: true,
                  rotation: position!.heading.isFinite ? position.heading : 0,
                  icon: BitmapDescriptor.defaultMarkerWithHue(
                    BitmapDescriptor.hueAzure,
                  ),
                ),
            },
            circles: {
              if (target != null)
                Circle(
                  circleId: const CircleId('accuracy'),
                  center: target,
                  radius: position!.accuracy.isFinite ? position.accuracy : 0,
                  fillColor: colors.primary.withValues(alpha: 0.15),
                  strokeColor: colors.primary.withValues(alpha: 0.4),
                  strokeWidth: 1,
                ),
            },
            polylines: {
              if (_trail.length > 1)
                Polyline(
                  polylineId: const PolylineId('trail'),
                  points: List<LatLng>.unmodifiable(_trail),
                  color: colors.primary,
                  width: 5,
                  jointType: JointType.round,
                  startCap: Cap.roundCap,
                  endCap: Cap.roundCap,
                ),
            },
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            compassEnabled: true,
            rotateGesturesEnabled: true,
            tiltGesturesEnabled: false,
            // O mapa fica dentro de um SingleChildScrollView: sem isso os
            // gestos de arrastar/zoom seriam consumidos pelo scroll da tela.
            gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
              Factory<OneSequenceGestureRecognizer>(
                EagerGestureRecognizer.new,
              ),
            },
            ),
          ),
          if (position == null)
            Positioned.fill(
              child: ColoredBox(
                color: colors.surface.withValues(alpha: 0.7),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.text('waitingGps'),
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          Positioned(
            right: 8,
            bottom: 8,
            child: FloatingActionButton.small(
              key: const ValueKey('recording-map-recenter'),
              heroTag: null,
              tooltip: l10n.text('recenterOnMe'),
              onPressed: _recenter,
              child: Icon(
                _follow ? Icons.my_location_rounded : Icons.location_searching,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
