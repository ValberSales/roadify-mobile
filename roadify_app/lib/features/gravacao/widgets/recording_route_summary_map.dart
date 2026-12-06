import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';

/// Mapa Google com o percurso completo realizado durante a gravação.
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
  GoogleMapController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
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
    return LatLngBounds(
      southwest: LatLng(minLat, minLng),
      northeast: LatLng(maxLat, maxLng),
    );
  }

  Future<void> _fitRoute() async {
    final controller = _controller;
    if (controller == null || widget.route.length < 2) return;
    final bounds = _boundsOf(widget.route);
    // Percurso (quase) pontual: newLatLngBounds falharia com área nula.
    final degenerate =
        (bounds.northeast.latitude - bounds.southwest.latitude).abs() < 1e-5 &&
        (bounds.northeast.longitude - bounds.southwest.longitude).abs() < 1e-5;
    try {
      if (degenerate) {
        await controller.moveCamera(
          CameraUpdate.newLatLngZoom(widget.route.first, 17),
        );
      } else {
        await controller.moveCamera(CameraUpdate.newLatLngBounds(bounds, 40));
      }
    } catch (_) {
      // O mapa pode ainda não ter dimensões; tenta de novo após o layout.
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!mounted) return;
      try {
        await _controller?.moveCamera(
          CameraUpdate.newLatLngBounds(bounds, 40),
        );
      } catch (_) {}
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
      child: GoogleMap(
        initialCameraPosition: CameraPosition(target: start, zoom: 16),
        onMapCreated: (controller) {
          _controller = controller;
          unawaited(_fitRoute());
        },
        markers: {
          Marker(
            markerId: const MarkerId('route-start'),
            position: start,
            infoWindow: InfoWindow(title: l10n.text('routeStart')),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              BitmapDescriptor.hueGreen,
            ),
          ),
          if (route.length > 1)
            Marker(
              markerId: const MarkerId('route-end'),
              position: end,
              infoWindow: InfoWindow(title: l10n.text('routeEnd')),
              icon: BitmapDescriptor.defaultMarkerWithHue(
                BitmapDescriptor.hueRed,
              ),
            ),
        },
        polylines: {
          if (route.length > 1)
            Polyline(
              polylineId: const PolylineId('route'),
              points: route,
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
        compassEnabled: false,
        scrollGesturesEnabled: false,
        zoomGesturesEnabled: false,
        rotateGesturesEnabled: false,
        tiltGesturesEnabled: false,
      ),
    );
  }
}
