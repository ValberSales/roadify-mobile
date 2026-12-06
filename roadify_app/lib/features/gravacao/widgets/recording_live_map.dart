import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:roadify_app/core/maps/osm_tile_layer.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';

/// Mapa OpenStreetMap exibido durante a gravação, mostrando em tempo real a
/// posição do usuário (marcador + círculo de precisão) e o trajeto já percorrido.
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
  static const double _followZoom = 17.5;
  static const int _maxTrailPoints = 3000;
  static const double _minTrailStepMeters = 2;

  final MapController _mapController = MapController();
  final List<LatLng> _trail = [];
  Position? _current;
  bool _follow = true;
  bool _mapReady = false;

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
    _mapController.dispose();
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
    if (_follow) _moveCameraTo(position);
  }

  void _moveCameraTo(Position position) {
    if (!_mapReady || !mounted) return;
    _mapController.move(_toLatLng(position), _followZoom);
  }

  void _recenter() {
    setState(() => _follow = true);
    final position = _current;
    if (position != null) _moveCameraTo(position);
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
          RawGestureDetector(
            gestures: <Type, GestureRecognizerFactory>{
              EagerGestureRecognizer:
                  GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                    EagerGestureRecognizer.new,
                    (instance) {},
                  ),
            },
            child: Listener(
              onPointerDown: (_) {
                if (_follow) setState(() => _follow = false);
              },
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: target ?? const LatLng(-14.235, -51.925),
                  initialZoom: target == null ? 3 : _followZoom,
                  maxZoom: 19,
                  minZoom: 2,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                  onMapReady: () {
                    _mapReady = true;
                    final current = _current;
                    if (current != null && _follow) {
                      _moveCameraTo(current);
                    }
                  },
                ),
                children: [
                  buildOsmTileLayer(),
                  if (_trail.length > 1)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: List<LatLng>.unmodifiable(_trail),
                          color: colors.primary,
                          strokeWidth: 5,
                          strokeCap: StrokeCap.round,
                          strokeJoin: StrokeJoin.round,
                        ),
                      ],
                    ),
                  if (target != null &&
                      position != null &&
                      position.accuracy.isFinite &&
                      position.accuracy > 0)
                    CircleLayer(
                      circles: [
                        CircleMarker(
                          point: target,
                          radius: position.accuracy,
                          useRadiusInMeter: true,
                          color: colors.primary.withValues(alpha: 0.15),
                          borderColor: colors.primary.withValues(alpha: 0.45),
                          borderStrokeWidth: 1.5,
                        ),
                      ],
                    ),
                  if (target != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: target,
                          width: 36,
                          height: 36,
                          child: Transform.rotate(
                            angle: position != null && position.heading.isFinite
                                ? position.heading * (3.1415926535 / 180)
                                : 0,
                            child: Container(
                              decoration: BoxDecoration(
                                color: colors.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2.5,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.25),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.navigation_rounded,
                                size: 18,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  buildOsmAttribution(),
                ],
              ),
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
