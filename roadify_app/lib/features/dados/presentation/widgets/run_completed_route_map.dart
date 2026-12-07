import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:roadify_app/core/database/timestamp_extensions.dart';
import 'package:roadify_app/core/maps/osm_tile_layer.dart';
import 'package:roadify_app/core/theme/app_dimensions.dart';
import 'package:roadify_app/core/theme/theme_extensions.dart';
import 'package:roadify_app/features/dados/presentation/widgets/run_media_cross_reference_dialog.dart';
import 'package:roadify_app/features/dados/services/run_details_loader.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';

/// Mapa OpenStreetMap interativo para ensaios finalizados, exibindo a rota
/// percorrida e pins com miniaturas/ícones das mídias (fotos, vídeos, áudios).
class RunCompletedRouteMap extends StatefulWidget {
  final RunInspectionData inspection;
  final double height;

  const RunCompletedRouteMap({
    super.key,
    required this.inspection,
    this.height = 260,
  });

  @override
  State<RunCompletedRouteMap> createState() => _RunCompletedRouteMapState();
}

class _RunCompletedRouteMapState extends State<RunCompletedRouteMap> {
  final MapController _mapController = MapController();

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  List<LatLng> get _routePoints {
    final gps = widget.inspection.gpsPoints
        .map((p) => LatLng(p.latitude, p.longitude))
        .toList();
    if (gps.isNotEmpty) return gps;
    return [
      for (final m in widget.inspection.mediaItems)
        if (m.hasCoordinates) LatLng(m.latitude!, m.longitude!),
    ];
  }

  void _fitRoute() {
    final points = _routePoints;
    if (points.isEmpty || !mounted) return;
    if (points.length == 1) {
      _mapController.move(points.first, 16.5);
      return;
    }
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
    final degenerate =
        (maxLat - minLat).abs() < 1e-5 && (maxLng - minLng).abs() < 1e-5;
    if (degenerate) {
      _mapController.move(points.first, 16.5);
    } else {
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: LatLngBounds(
            LatLng(minLat, minLng),
            LatLng(maxLat, maxLng),
          ),
          padding: const EdgeInsets.all(42),
        ),
      );
    }
  }

  void _openMedia(CrossReferencedMediaItem item) {
    unawaitedOrIgnore(
      RunMediaCrossReferenceDialog.show(context, item: item),
    );
  }

  void unawaitedOrIgnore(Future<void> future) {
    future.ignore();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final l10n = AppLocalizations.of(context);
    final route = _routePoints;
    final mediaWithPins = widget.inspection.mediaItems
        .where((m) => m.hasCoordinates)
        .toList(growable: false);
    final allMedia = widget.inspection.mediaItems;

    if (route.isEmpty && allMedia.isEmpty) {
      return Container(
        key: const ValueKey('completed-run-route-map-empty'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          l10n.text('routeEmpty'),
          style: context.typography.bodySmall,
          textAlign: TextAlign.center,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (route.isNotEmpty)
          Container(
            key: const ValueKey('completed-run-route-map'),
            height: widget.height,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Stack(
              children: [
                RawGestureDetector(
                  gestures: <Type, GestureRecognizerFactory>{
                    EagerGestureRecognizer:
                        GestureRecognizerFactoryWithHandlers<
                          EagerGestureRecognizer
                        >(EagerGestureRecognizer.new, (_) {}),
                  },
                  child: FlutterMap(
                    mapController: _mapController,
                    options: MapOptions(
                      initialCenter: route.first,
                      initialZoom: 15,
                      maxZoom: 19,
                      minZoom: 2,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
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
                              strokeWidth: 4.5,
                              strokeCap: StrokeCap.round,
                              strokeJoin: StrokeJoin.round,
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: [
                          Marker(
                            point: route.first,
                            width: 28,
                            height: 28,
                            child: Tooltip(
                              message: l10n.text('routeStart'),
                              child: const _RoutePinBadge(
                                color: Color(0xFF10B981),
                                icon: Icons.play_arrow_rounded,
                              ),
                            ),
                          ),
                          if (route.length > 1)
                            Marker(
                              point: route.last,
                              width: 28,
                              height: 28,
                              child: Tooltip(
                                message: l10n.text('routeEnd'),
                                child: const _RoutePinBadge(
                                  color: Color(0xFFEF4444),
                                  icon: Icons.flag_rounded,
                                ),
                              ),
                            ),
                          for (final media in mediaWithPins)
                            Marker(
                              point: LatLng(media.latitude!, media.longitude!),
                              width: 46,
                              height: 54,
                              alignment: Alignment.topCenter,
                              child: GestureDetector(
                                key: ValueKey(
                                  'map-media-pin-${media.record.id}',
                                ),
                                onTap: () => _openMedia(media),
                                child: _MediaMapPin(item: media),
                              ),
                            ),
                        ],
                      ),
                      buildOsmAttribution(),
                    ],
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _MapControlButton(
                        icon: Icons.fit_screen_rounded,
                        tooltip: 'Enquadrar rota',
                        onPressed: _fitRoute,
                      ),
                      const SizedBox(height: 4),
                      _MapControlButton(
                        icon: Icons.add_rounded,
                        tooltip: 'Zoom +',
                        onPressed: () {
                          final cam = _mapController.camera;
                          _mapController.move(
                            cam.center,
                            math.min(19, cam.zoom + 1),
                          );
                        },
                      ),
                      const SizedBox(height: 4),
                      _MapControlButton(
                        icon: Icons.remove_rounded,
                        tooltip: 'Zoom -',
                        onPressed: () {
                          final cam = _mapController.camera;
                          _mapController.move(
                            cam.center,
                            math.max(2, cam.zoom - 1),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        if (allMedia.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            l10n.text('tapPinToInspectHint'),
            style: context.typography.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 76,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: allMedia.length,
              separatorBuilder: (_, _) =>
                  const SizedBox(width: AppDimensions.space8),
              itemBuilder: (context, index) {
                final item = allMedia[index];
                final time = formatPreciseLocalTime(
                  item.capturedAt,
                  includeMillis: false,
                );
                return InkWell(
                  key: ValueKey('media-strip-item-${item.record.id}'),
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _openMedia(item),
                  child: Container(
                    width: 152,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: colors.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        _MediaThumbnailSquare(item: item, size: 52),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                item.mediaType == 'video'
                                    ? l10n
                                        .text('videoItemNumber')
                                        .replaceAll('{id}', '${item.record.id}')
                                    : item.mediaType == 'audio'
                                    ? l10n
                                        .text('audioItemNumber')
                                        .replaceAll('{id}', '${item.record.id}')
                                    : l10n
                                        .text('photoItemNumber')
                                        .replaceAll('{id}', '${item.record.id}'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                time,
                                style: TextStyle(
                                  fontSize: 10,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              Text(
                                item.hasCoordinates
                                    ? l10n.text('gpsOkShort')
                                    : l10n.text('noGpsShort'),
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                  color: item.hasCoordinates
                                      ? const Color(0xFF10B981)
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _MediaMapPin extends StatelessWidget {
  final CrossReferencedMediaItem item;

  const _MediaMapPin({required this.item});

  @override
  Widget build(BuildContext context) {
    final badgeColor = switch (item.mediaType) {
      'video' => const Color(0xFF8B5CF6),
      'audio' => const Color(0xFFF59E0B),
      _ => const Color(0xFF0EA5E9),
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 38,
          height: 38,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: badgeColor, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.28),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: _MediaThumbnailSquare(item: item, size: 32),
          ),
        ),
        Icon(Icons.arrow_drop_down_rounded, size: 14, color: badgeColor),
      ],
    );
  }
}

class _MediaThumbnailSquare extends StatelessWidget {
  final CrossReferencedMediaItem item;
  final double size;

  const _MediaThumbnailSquare({required this.item, required this.size});

  @override
  Widget build(BuildContext context) {
    final type = item.mediaType;
    if (type == 'photo') {
      final file = File(item.record.filePath);
      if (file.existsSync()) {
        return ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: Image.file(
            file,
            width: size,
            height: size,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => _iconFallback(
              const Color(0xFF0EA5E9),
              Icons.photo_camera_rounded,
            ),
          ),
        );
      }
      return _iconFallback(
        const Color(0xFF0EA5E9),
        Icons.photo_camera_rounded,
      );
    }
    if (type == 'video') {
      return _iconFallback(const Color(0xFF8B5CF6), Icons.videocam_rounded);
    }
    return _iconFallback(const Color(0xFFF59E0B), Icons.mic_rounded);
  }

  Widget _iconFallback(Color color, IconData icon) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Icon(icon, size: size * 0.55, color: color),
    );
  }
}

class _RoutePinBadge extends StatelessWidget {
  final Color color;
  final IconData icon;

  const _RoutePinBadge({required this.color, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 4,
          ),
        ],
      ),
      child: Icon(icon, size: 15, color: Colors.white),
    );
  }
}

class _MapControlButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _MapControlButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surface.withValues(alpha: 0.92),
      shape: const CircleBorder(),
      elevation: 2,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 32,
            height: 32,
            child: Icon(icon, size: 18, color: colors.onSurface),
          ),
        ),
      ),
    );
  }
}
