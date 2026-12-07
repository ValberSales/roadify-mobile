import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// Seleciona e baixa tiles cartográficos para embutir no relatório HTML offline,
/// evitando requisições a partir de `file://` (onde o servidor OSM retorna HTTP 403).
class OfflineMapTileBundler {
  const OfflineMapTileBundler._();

  static const _pngSignature = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

  /// Retorna um mapa `"{z}/{x}/{y}" -> bytes PNG` para a rota informada.
  static Future<Map<String, Uint8List>> bundleTiles({
    required List<({double lat, double lon})> points,
    Future<Uint8List?> Function(int z, int x, int y)? tileFetcher,
    int maxTiles = 32,
  }) async {
    if (points.isEmpty || maxTiles <= 0) return const {};

    if (tileFetcher == null) {
      var isWidgetTest = false;
      try {
        isWidgetTest = WidgetsBinding.instance.runtimeType
            .toString()
            .contains('Test');
      } catch (_) {}
      if (isWidgetTest) {
        return const {};
      }
    }

    final coords = computeTileCoordinates(points: points, maxTiles: maxTiles);
    if (coords.isEmpty) return const {};

    final fetcher = tileFetcher ?? _fetchTileOverHttp;
    final result = <String, Uint8List>{};
    final deadline = DateTime.now().add(const Duration(seconds: 8));
    var cursor = 0;

    Future<void> worker() async {
      while (cursor < coords.length) {
        if (tileFetcher == null && DateTime.now().isAfter(deadline)) {
          return;
        }
        final idx = cursor++;
        final tile = coords[idx];
        try {
          final bytes = await fetcher(tile.z, tile.x, tile.y);
          if (bytes != null && _isValidPng(bytes)) {
            result['${tile.z}/${tile.x}/${tile.y}'] = bytes;
          }
        } catch (_) {}
      }
    }

    final workerCount = math.min(2, coords.length);
    await Future.wait([for (var i = 0; i < workerCount; i++) worker()]);
    return result;
  }

  /// Seleciona coordenadas `(z, x, y)` deduplicadas que cobrem a rota e arredores.
  static List<({int z, int x, int y})> computeTileCoordinates({
    required List<({double lat, double lon})> points,
    int maxTiles = 32,
  }) {
    if (points.isEmpty || maxTiles <= 0) return const [];

    var minLat = points.first.lat;
    var maxLat = points.first.lat;
    var minLon = points.first.lon;
    var maxLon = points.first.lon;
    for (final pt in points) {
      if (pt.lat < minLat) minLat = pt.lat;
      if (pt.lat > maxLat) maxLat = pt.lat;
      if (pt.lon < minLon) minLon = pt.lon;
      if (pt.lon > maxLon) maxLon = pt.lon;
    }

    final spanLon = (maxLon - minLon).abs();
    final spanLat = (maxLat - minLat).abs();
    final int fitZoom;
    if (spanLon < 0.002 && spanLat < 0.002) {
      fitZoom = 16;
    } else {
      final dx = math.max(1e-6, _lonToX(maxLon) - _lonToX(minLon));
      final dy = math.max(1e-6, _latToY(minLat) - _latToY(maxLat));
      final zx = math.log((900 * 0.72) / (256 * dx)) / math.ln2;
      final zy = math.log((430 * 0.72) / (256 * dy)) / math.ln2;
      fitZoom = math.min(zx, zy).floor().clamp(3, 16);
    }

    final ordered = <({int z, int x, int y})>[];
    final seen = <String>{};

    void addTile(int z, int x, int y) {
      if (ordered.length >= maxTiles) return;
      final n = 1 << z;
      if (y < 0 || y >= n) return;
      final wrappedX = ((x % n) + n) % n;
      final key = '$z/$wrappedX/$y';
      if (seen.add(key)) {
        ordered.add((z: z, x: wrappedX, y: y));
      }
    }

    // 1. Grade do viewport no fitZoom (com margem mínima de 1 tile ao redor do centro)
    final cLat = (minLat + maxLat) / 2;
    final cLon = (minLon + maxLon) / 2;
    final nFit = 1 << fitZoom;
    var txMin = (_lonToX(minLon) * nFit).floor();
    var txMax = (_lonToX(maxLon) * nFit).floor();
    var tyMin = (_latToY(maxLat) * nFit).floor();
    var tyMax = (_latToY(minLat) * nFit).floor();
    final cxTile = (_lonToX(cLon) * nFit).floor();
    final cyTile = (_latToY(cLat) * nFit).floor();

    txMin = math.min(txMin, cxTile - 1);
    txMax = math.max(txMax, cxTile + 1);
    tyMin = math.min(tyMin, cyTile - 1);
    tyMax = math.max(tyMax, cyTile + 1);

    for (var tx = txMin; tx <= txMax && ordered.length < maxTiles; tx++) {
      for (var ty = tyMin; ty <= tyMax && ordered.length < maxTiles; ty++) {
        addTile(fitZoom, tx, ty);
      }
    }

    // 2. Visão panorâmica (2x2 no zoom - 1)
    final overviewZoom = (fitZoom - 1).clamp(2, 16);
    if (overviewZoom != fitZoom && ordered.length < maxTiles) {
      final nOver = 1 << overviewZoom;
      final ox = (_lonToX(cLon) * nOver).floor();
      final oy = (_latToY(cLat) * nOver).floor();
      for (var dx = 0; dx <= 1; dx++) {
        for (var dy = 0; dy <= 1; dy++) {
          addTile(overviewZoom, ox + dx - 1 >= 0 ? ox + dx : ox, oy + dy);
        }
      }
    }

    // 3. Corredor detalhado (zoom + 1) ao longo da rota até atingir maxTiles
    final detailZoom = (fitZoom + 1).clamp(3, 17);
    if (detailZoom != fitZoom && ordered.length < maxTiles) {
      final nDetail = 1 << detailZoom;
      final step = math.max(1, points.length ~/ 24);
      for (var i = 0; i < points.length && ordered.length < maxTiles; i += step) {
        final pt = points[i];
        final dx = (_lonToX(pt.lon) * nDetail).floor();
        final dy = (_latToY(pt.lat) * nDetail).floor();
        addTile(detailZoom, dx, dy);
      }
      final last = points.last;
      addTile(
        detailZoom,
        (_lonToX(last.lon) * nDetail).floor(),
        (_latToY(last.lat) * nDetail).floor(),
      );
    }

    return ordered;
  }

  static Future<Uint8List?> _fetchTileOverHttp(int z, int x, int y) async {
    final primary = await _downloadPng(
      Uri.parse('https://tile.openstreetmap.org/$z/$x/$y.png'),
    );
    if (primary != null) return primary;

    return _downloadPng(
      Uri.parse('https://a.basemaps.cartocdn.com/rastertiles/voyager/$z/$x/$y.png'),
    );
  }

  static Future<Uint8List?> _downloadPng(Uri uri) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(milliseconds: 2000)
      ..userAgent = 'RoadifyExport/1.0 (br.edu.utfpr.roadify.roadify_app)';
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(milliseconds: 2500));
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'RoadifyExport/1.0 (br.edu.utfpr.roadify.roadify_app)',
      );
      request.headers.set(HttpHeaders.acceptHeader, 'image/png,image/*;q=0.8');
      final response = await request
          .close()
          .timeout(const Duration(milliseconds: 2500));
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(milliseconds: 2500))) {
        builder.add(chunk);
        if (builder.length > 512 * 1024) break;
      }
      final bytes = builder.takeBytes();
      if (!_isValidPng(bytes)) return null;
      return bytes;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static bool _isValidPng(Uint8List bytes) {
    if (bytes.length <= 100) return false;
    for (var i = 0; i < _pngSignature.length; i++) {
      if (bytes[i] != _pngSignature[i]) return false;
    }
    return true;
  }

  static double _lonToX(double lon) => (lon + 180.0) / 360.0;

  static double _latToY(double lat) {
    final rad = lat.clamp(-85.0, 85.0) * math.pi / 180.0;
    return (1.0 - math.log(math.tan(rad) + 1.0 / math.cos(rad)) / math.pi) / 2.0;
  }
}
