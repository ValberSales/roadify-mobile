import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:roadify_app/core/maps/osm_tile_layer.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';

/// Mapa OpenStreetMap com o percurso completo realizado durante a gravação.
///
/// Exibe a polilinha do trajeto, o marcador de início (verde) e o de fim
/// (vermelho), com a câmera enquadrando todo o percurso. É um mapa estático
/// (sem gestos) para não competir com a rolagem da tela de resumo.
class RecordingRouteSummaryMap extends StatefulWidget {
  final List<LatLng> route;
  final double height;

  const RecordingRouteSummaryMap({
    super.key,
    required this.route,
    this.height = 240,
  });

  @override
  State<RecordingRouteSummaryMap> createState() =>
      _RecordingRouteSummaryMapState();
}

class _RecordingRouteSummaryMapState extends State<RecordingRouteSummaryMap> {
  final MapController _mapController = MapController();

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  LatLngBounds _boundsOf(List<LatLng> points) {
    var minLat = points.first.latitude;
    var maxLat = points.first.latitude;
    var minLng = points.first.longitude;
    var maxLng = points.first.longitude;
    for (final p in points) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
    return LatLngBounds(LatLng(minLat, minLng), LatLng(maxLat, maxLng));
  }

  void _fitRoute() {
    if (widget.route.length < 2 || !mounted) return;
    final bounds = _boundsOf(widget.route);
    final degenerate =
        (bounds.northEast.latitude - bounds.southWest.latitude).abs() < 1e-5 &&
        (bounds.northEast.longitude - bounds.southWest.longitude).abs() < 1e-5;
    if (degenerate) {
      _mapController.move(widget.route.first, 17);
    } else {
      _mapController.fitCamera(
        CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(36)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context);
    final route = widget.route;

    final decoration = BoxDecoration(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: colors.outlineVariant),
    );

    if (route.isEmpty) {
      return Container(
        key: const ValueKey('recording-route-summary-map-empty'),
        height: 96,
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        decoration: decoration,
        child: Text(
          l10n.text('routeEmpty'),
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }

    final start = route.first;
    final end = route.last;

    return Container(
      key: const ValueKey('recording-route-summary-map'),
      height: widget.height,
      clipBehavior: Clip.antiAlias,
      decoration: decoration,
      child: FlutterMap(
        mapController: _mapController,
        options: MapOptions(
          initialCenter: start,
          initialZoom: 16,
          maxZoom: 19,
          interactionOptions: const InteractionOptions(
            flags: InteractiveFlag.none,
          ),
          onMapReady: _fitRoute,
        ),
        children: [
          buildOsmTileLayer(),
          if (route.length > 1)
            PolylineLayer(
              polylines: [
                Polyline(
                  points: route,
                  color: colors.primary,
                  strokeWidth: 5,
                  strokeCap: StrokeCap.round,
                  strokeJoin: StrokeJoin.round,
                ),
              ],
            ),
          MarkerLayer(
            markers: [
              Marker(
                point: start,
                width: 34,
                height: 34,
                child: Tooltip(
                  message: l10n.text('routeStart'),
                  child: const _RouteEndpointPin(
                    color: Color(0xFF10B981),
                    icon: Icons.play_arrow_rounded,
                  ),
                ),
              ),
              if (route.length > 1)
                Marker(
                  point: end,
                  width: 34,
                  height: 34,
                  child: Tooltip(
                    message: l10n.text('routeEnd'),
                    child: const _RouteEndpointPin(
                      color: Color(0xFFEF4444),
                      icon: Icons.flag_rounded,
                    ),
                  ),
                ),
            ],
          ),
          buildOsmAttribution(),
        ],
      ),
    );
  }
}

class _RouteEndpointPin extends StatelessWidget {
  final Color color;
  final IconData icon;

  const _RouteEndpointPin({required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.28),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(icon, size: 17, color: Colors.white),
    );
  }
}
