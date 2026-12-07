import 'dart:convert';
import 'dart:math' as math;

import 'package:roadify_app/core/database/app_database.dart';
import 'package:roadify_app/core/database/timestamp_extensions.dart';
import 'package:roadify_app/features/dados/services/run_details_loader.dart';
import 'package:roadify_app/features/dados/services/sensor_specs_serializer.dart';

class HtmlExportMediaItem {
  final CrossReferencedMediaItem crossRef;
  final String relativePathInZip;
  final String? thumbnailDataUri;

  const HtmlExportMediaItem({
    required this.crossRef,
    required this.relativePathInZip,
    this.thumbnailDataUri,
  });
}

class RunHtmlReportGenerator {
  const RunHtmlReportGenerator._();

  static String generate({
    required Run run,
    required List<GpsPoint> gpsPoints,
    required List<SensorReading> chartReadings,
    required List<HtmlExportMediaItem> mediaItems,
    required SensorSpecsSnapshot sensorSpecs,
    String? vehicleLabel,
    Map<String, String> bundledTilesDataUris = const {},
  }) {
    final title = (run.title?.trim().isNotEmpty ?? false)
        ? run.title!.trim()
        : 'Ensaio #${run.id}';
    final startedLocal = formatPreciseLocalDateTime(run.recordedAt);
    final endedLocal = run.endedAt != null
        ? formatPreciseLocalDateTime(run.endedAt!)
        : 'Não finalizada';
    final duration = _formatDuration(run.durationSeconds);
    final finalOdometer = run.odometer + run.distanceKm;
    final deviceLabel = [run.deviceManufacturer, run.deviceModel]
        .whereType<String>()
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .join(' ');

    final routeJson = gpsPoints
        .map(
          (p) => {
            'lat': p.latitude,
            'lon': p.longitude,
            'alt': p.altitudeMeters,
            'kmh': p.speedMetersPerSecond != null
                ? double.parse((p.speedMetersPerSecond! * 3.6).toStringAsFixed(1))
                : null,
            'acc': p.accuracyMeters,
            'dt': formatPreciseLocalDateTime(p.preciseRecordedAtUtc),
          },
        )
        .toList(growable: false);

    final mediaJson = mediaItems.map((m) {
      final c = m.crossRef;
      final s = c.nearestSensor;
      final g = c.nearestGps;
      return {
        'id': c.record.id,
        'type': c.mediaType,
        'path': m.relativePathInZip,
        'thumbDataUri': m.thumbnailDataUri,
        'dt': formatPreciseLocalDateTime(c.capturedAt),
        'utc': c.capturedAt.toUtc().toIso8601String(),
        'lat': c.latitude,
        'lon': c.longitude,
        'odometerKm': c.odometerKm,
        'kmh': (c.record.speedMetersPerSecond ?? g?.speedMetersPerSecond) != null
            ? ((c.record.speedMetersPerSecond ?? g?.speedMetersPerSecond)! * 3.6)
            : null,
        'alt': c.record.altitudeMeters ?? g?.altitudeMeters,
        'accuracy': c.record.accuracyMeters ?? g?.accuracyMeters,
        'accel': s != null
            ? {
                'x': s.accelerometerX,
                'y': s.accelerometerY,
                'z': s.accelerometerZ,
                'rms': c.localAccelRms,
                'peak': c.localAccelPeak,
                'dt': formatPreciseLocalDateTime(s.preciseRecordedAtUtc),
              }
            : null,
        'gyro': (s != null && s.gyroscopeX != null)
            ? {
                'x': s.gyroscopeX,
                'y': s.gyroscopeY,
                'z': s.gyroscopeZ,
                'dt': formatPreciseLocalDateTime(
                  s.preciseGyroRecordedAtUtc ?? s.preciseRecordedAtUtc,
                ),
              }
            : null,
      };
    }).toList(growable: false);

    final downsampled = _downsampleReadings(chartReadings, maxPoints: 800);
    final accelChartJson = downsampled
        .map(
          (r) => {
            'x': double.parse(r.accelerometerX.toStringAsFixed(3)),
            'y': double.parse(r.accelerometerY.toStringAsFixed(3)),
            'z': double.parse(r.accelerometerZ.toStringAsFixed(3)),
            't': formatPreciseLocalTime(r.preciseRecordedAtUtc),
          },
        )
        .toList(growable: false);

    final payloadJson = jsonEncode({
      'title': title,
      'route': routeJson,
      'media': mediaJson,
      'accel': accelChartJson,
      'tiles': bundledTilesDataUris,
    }).replaceAll('</', '<\\/');

    final specsRows = sensorSpecs.sensors
        .map(
          (s) => '''
<tr>
  <td><strong>${_esc(s.sensorName)}</strong><br><span class="muted">${_esc(s.sensorId)}</span></td>
  <td>${_esc(s.vendor)}<br><span class="muted">${_esc(s.hardwareName)}</span></td>
  <td>${_esc(s.configuredSetting)}</td>
  <td>${_esc(s.limits)}</td>
  <td>${s.minFrequency} – ${s.maxFrequency} ${_esc(s.frequencyUnit)}</td>
  <td><span class="pill">${s.recommendedFrequency} ${_esc(s.frequencyUnit)}</span></td>
  <td>${s.samplesCollected}</td>
</tr>''',
        )
        .join('\n');

    final photosCount = mediaItems.where((m) => m.crossRef.mediaType == 'photo').length;
    final videosCount = mediaItems.where((m) => m.crossRef.mediaType == 'video').length;
    final audiosCount = mediaItems.where((m) => m.crossRef.mediaType == 'audio').length;

    return '''<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1.0" />
<title>Roadify — ${_esc(title)}</title>
<style>
  :root {
    --bg: #f4f7f5;
    --surface: #ffffff;
    --surface-2: #eef3f0;
    --text: #102019;
    --muted: #52635a;
    --border: #d7e2dc;
    --primary: #0f4c3a;
    --primary-2: #1b5e45;
    --accent: #c6f432;
    --danger: #dc2626;
  }
  body.dark {
    --bg: #0c1411;
    --surface: #131f1a;
    --surface-2: #1a2a23;
    --text: #eef5f1;
    --muted: #9eb3a8;
    --border: #273c33;
    --primary: #34d399;
    --primary-2: #10b981;
  }
  * { box-sizing: border-box; }
  body {
    margin: 0;
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
    background: var(--bg);
    color: var(--text);
    line-height: 1.45;
  }
  .container { max-width: 1180px; margin: 0 auto; padding: 20px; }
  .hero {
    background: linear-gradient(135deg, #0f4c3a, #1b5e45);
    color: #fff;
    border-radius: 18px;
    padding: 22px 24px;
    display: flex;
    flex-wrap: wrap;
    justify-content: space-between;
    align-items: center;
    gap: 16px;
    box-shadow: 0 10px 26px rgba(15,76,58,0.22);
  }
  .hero h1 { margin: 0 0 4px; font-size: 1.55rem; }
  .hero .sub { opacity: .88; font-size: .92rem; }
  .hero-actions { display: flex; gap: 8px; flex-wrap: wrap; }
  .btn {
    border: 1px solid rgba(255,255,255,.28);
    background: rgba(255,255,255,.14);
    color: #fff;
    padding: 8px 14px;
    border-radius: 10px;
    font-weight: 700;
    cursor: pointer;
    font-size: .85rem;
  }
  .btn.accent { background: var(--accent); color: #102019; border-color: transparent; }
  .grid-4 {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(210px, 1fr));
    gap: 12px;
    margin-top: 16px;
  }
  .card {
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: 16px;
    padding: 16px;
    margin-top: 16px;
  }
  .metric-card {
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: 14px;
    padding: 14px 16px;
  }
  .metric-label { font-size: .78rem; color: var(--muted); font-weight: 700; text-transform: uppercase; letter-spacing: .04em; }
  .metric-value { font-size: 1.32rem; font-weight: 800; margin-top: 4px; color: var(--primary); }
  .metric-sub { font-size: .8rem; color: var(--muted); margin-top: 2px; }
  h2 { margin: 0 0 12px; font-size: 1.08rem; display: flex; align-items: center; gap: 8px; }
  .map-wrap {
    position: relative;
    height: 430px;
    border-radius: 14px;
    overflow: hidden;
    border: 1px solid var(--border);
    background: var(--surface-2);
    user-select: none;
  }
  canvas.full { width: 100%; height: 100%; display: block; cursor: grab; }
  canvas.full:active { cursor: grabbing; }
  .map-controls {
    position: absolute;
    right: 12px;
    top: 12px;
    display: flex;
    flex-direction: column;
    gap: 6px;
  }
  .map-btn {
    width: 34px;
    height: 34px;
    border-radius: 999px;
    border: 1px solid var(--border);
    background: var(--surface);
    color: var(--text);
    font-weight: 800;
    cursor: pointer;
    box-shadow: 0 2px 8px rgba(0,0,0,.15);
  }
  .map-legend {
    position: absolute;
    left: 12px;
    bottom: 12px;
    background: rgba(16, 32, 25, 0.82);
    color: #fff;
    padding: 6px 10px;
    border-radius: 8px;
    font-size: .75rem;
    display: flex;
    gap: 10px;
    flex-wrap: wrap;
  }
  .media-grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(220px, 1fr));
    gap: 12px;
    margin-top: 12px;
  }
  .media-card {
    background: var(--surface-2);
    border: 1px solid var(--border);
    border-radius: 12px;
    overflow: hidden;
    cursor: pointer;
    transition: transform .12s ease;
  }
  .media-card:hover { transform: translateY(-2px); }
  .media-thumb {
    height: 130px;
    background: #182721;
    display: flex;
    align-items: center;
    justify-content: center;
    color: #fff;
    font-weight: 800;
    font-size: .9rem;
  }
  .media-thumb img { width: 100%; height: 100%; object-fit: cover; display: block; }
  .media-body { padding: 10px 12px; font-size: .82rem; }
  table { width: 100%; border-collapse: collapse; font-size: .84rem; }
  th, td { text-align: left; padding: 10px 8px; border-bottom: 1px solid var(--border); vertical-align: top; }
  th { font-size: .76rem; text-transform: uppercase; color: var(--muted); }
  .muted { color: var(--muted); font-size: .78rem; }
  .pill {
    display: inline-block;
    padding: 2px 8px;
    border-radius: 999px;
    background: rgba(15, 76, 58, 0.12);
    color: var(--primary);
    font-weight: 700;
    font-size: .76rem;
  }
  .chart-box { height: 220px; border-radius: 12px; background: var(--surface-2); border: 1px solid var(--border); overflow: hidden; }
  .modal-backdrop {
    position: fixed; inset: 0; background: rgba(0,0,0,.62);
    display: none; align-items: center; justify-content: center; padding: 16px; z-index: 99;
  }
  .modal-backdrop.open { display: flex; }
  .modal {
    background: var(--surface); color: var(--text); border: 1px solid var(--border);
    border-radius: 16px; max-width: 720px; width: 100%; max-height: 90vh; overflow: auto; padding: 18px;
  }
  .modal img, .modal video { max-width: 100%; border-radius: 10px; max-height: 360px; display: block; margin: 0 auto 12px; }
  .modal audio { width: 100%; margin-bottom: 12px; }
  .kv-grid { display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 8px; }
  .kv-box { background: var(--surface-2); border-radius: 10px; padding: 10px; font-size: .82rem; }
  @media print {
    .hero-actions, .map-controls, .modal-backdrop { display: none !important; }
    body { background: #fff; color: #000; }
    .card, .metric-card { break-inside: avoid; }
  }
</style>
</head>
<body>
<div class="container">
  <header class="hero">
    <div>
      <div class="sub">ROADIFY • RELATÓRIO OFFLINE DO ENSAIO #${run.id}</div>
      <h1>${_esc(title)}</h1>
      <div class="sub">Início: ${_esc(startedLocal)} • Término: ${_esc(endedLocal)} • Duração: ${_esc(duration)}</div>
    </div>
    <div class="hero-actions">
      <button class="btn" onclick="document.body.classList.toggle('dark')">Alternar Tema</button>
      <button class="btn accent" onclick="window.print()">Imprimir / Salvar PDF</button>
    </div>
  </header>

  <section class="grid-4">
    <div class="metric-card">
      <div class="metric-label">Distância &amp; Odômetro</div>
      <div class="metric-value">${run.distanceKm.toStringAsFixed(2)} km</div>
      <div class="metric-sub">${run.odometer.toStringAsFixed(1)} km → ${finalOdometer.toStringAsFixed(1)} km</div>
    </div>
    <div class="metric-card">
      <div class="metric-label">Amostras Inerciais &amp; GPS</div>
      <div class="metric-value">${run.accelerometerSampleCount} / ${run.gpsPointCount}</div>
      <div class="metric-sub">Amostras acelerômetro / Pontos GPS</div>
    </div>
    <div class="metric-card">
      <div class="metric-label">Mídias Georreferenciadas</div>
      <div class="metric-value">${mediaItems.length}</div>
      <div class="metric-sub">$photosCount fotos • $videosCount vídeos • $audiosCount áudios</div>
    </div>
    <div class="metric-card">
      <div class="metric-label">Veículo &amp; Dispositivo</div>
      <div class="metric-value" style="font-size:1.05rem">${_esc(vehicleLabel ?? 'Não informado')}</div>
      <div class="metric-sub">${_esc(deviceLabel.isEmpty ? 'Dispositivo não registrado' : deviceLabel)}</div>
    </div>
  </section>

  <section class="card">
    <h2>Mapa do Percurso e Pins de Mídia (Modo Offline Integrado)</h2>
    <div class="map-wrap">
      <canvas id="routeMap" class="full"></canvas>
      <div class="map-controls">
        <button class="map-btn" title="Zoom +" onclick="zoomMap(1.35)">+</button>
        <button class="map-btn" title="Zoom -" onclick="zoomMap(0.74)">−</button>
        <button class="map-btn" title="Enquadrar rota" onclick="fitMap()">⌖</button>
      </div>
      <div class="map-legend">
        <span>● Verde: Início</span>
        <span>● Vermelho: Fim</span>
        <span>📷 Foto</span>
        <span>🎥 Vídeo</span>
        <span>🎙️ Áudio</span>
      </div>
    </div>
    <p class="muted" style="margin:8px 0 0">Arraste para mover, role para dar zoom e clique em qualquer pin de mídia no mapa ou na galeria abaixo para abrir a mídia com os dados cruzados do ponto.</p>
  </section>

  <section class="card">
    <h2>Galeria de Mídias e Dados Cruzados (${mediaItems.length})</h2>
    <div id="mediaGrid" class="media-grid"></div>
  </section>

  <section class="card">
    <h2>Perfil Temporal do Acelerômetro (X, Y, Z em m/s²)</h2>
    <div class="chart-box">
      <canvas id="accelChart" class="full" style="cursor:default"></canvas>
    </div>
  </section>

  <section class="card">
    <h2>Especificações Técnicas dos Sensores Utilizados</h2>
    <div style="overflow-x:auto">
      <table>
        <thead>
          <tr>
            <th>Sensor</th>
            <th>Hardware / Fabricante</th>
            <th>Configuração</th>
            <th>Limites Permitidos</th>
            <th>Faixa (Mín–Máx)</th>
            <th>Recomendada</th>
            <th>Amostras</th>
          </tr>
        </thead>
        <tbody>
          $specsRows
        </tbody>
      </table>
    </div>
  </section>
</div>

<div id="mediaModal" class="modal-backdrop" onclick="if(event.target===this) closeModal()">
  <div class="modal">
    <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px">
      <strong id="modalTitle" style="font-size:1.1rem"></strong>
      <button class="map-btn" onclick="closeModal()">✕</button>
    </div>
    <div id="modalPlayer"></div>
    <div id="modalDetails" class="kv-grid"></div>
  </div>
</div>

<script id="roadify-data" type="application/json">$payloadJson</script>
<script>
(function() {
  var DATA = JSON.parse(document.getElementById('roadify-data').textContent);
  var canvas = document.getElementById('routeMap');
  var ctx = canvas.getContext('2d');
  var route = DATA.route || [];
  var media = DATA.media || [];
  var bundledTiles = DATA.tiles || {};
  var pinHitboxes = [];
  var thumbCache = {};
  var tileCache = {};
  var view = { cx: -51.925, cy: -14.235, zoom: 15 };

  function lonToX(lon) { return (lon + 180) / 360; }
  function latToY(lat) {
    var rad = Math.max(-85, Math.min(85, lat)) * Math.PI / 180;
    return (1 - Math.log(Math.tan(rad) + 1 / Math.cos(rad)) / Math.PI) / 2;
  }
  function xToLon(nx) { return nx * 360 - 180; }
  function yToLat(ny) {
    var n = Math.PI - 2 * Math.PI * ny;
    return 180 / Math.PI * Math.atan(0.5 * (Math.exp(n) - Math.exp(-n)));
  }
  function project(lat, lon) {
    var scale = 256 * Math.pow(2, view.zoom);
    var px = (lonToX(lon) - lonToX(view.cx)) * scale + canvas.width / 2;
    var py = (latToY(lat) - latToY(view.cy)) * scale + canvas.height / 2;
    return [px, py];
  }

  window.fitMap = function() {
    var pts = route.length ? route : media.filter(function(m){ return m.lat != null && m.lon != null; });
    if (!pts.length) { drawMap(); return; }
    var minLat = pts[0].lat, maxLat = pts[0].lat, minLon = pts[0].lon, maxLon = pts[0].lon;
    pts.forEach(function(p) {
      if (p.lat < minLat) minLat = p.lat;
      if (p.lat > maxLat) maxLat = p.lat;
      if (p.lon < minLon) minLon = p.lon;
      if (p.lon > maxLon) maxLon = p.lon;
    });
    view.cx = (minLon + maxLon) / 2;
    view.cy = (minLat + maxLat) / 2;
    var spanLon = Math.abs(maxLon - minLon);
    var spanLat = Math.abs(maxLat - minLat);
    if (spanLon < 0.002 && spanLat < 0.002) {
      view.zoom = 16;
    } else {
      var dx = Math.max(1e-6, lonToX(maxLon) - lonToX(minLon));
      var dy = Math.max(1e-6, latToY(minLat) - latToY(maxLat));
      var zx = Math.log2((canvas.width * 0.72) / (256 * dx));
      var zy = Math.log2((canvas.height * 0.72) / (256 * dy));
      view.zoom = Math.max(3, Math.min(16, Math.floor(Math.min(zx, zy))));
    }
    drawMap();
  };

  window.zoomMap = function(factor) {
    view.zoom = Math.max(2, Math.min(19, view.zoom + Math.log2(factor)));
    drawMap();
  };

  function getCachedTileImage(key) {
    var src = bundledTiles[key];
    if (!src) return null;
    var img = tileCache[key];
    if (!img) {
      img = new Image();
      img.onload = function() { drawMap(); };
      img.src = src;
      tileCache[key] = img;
    }
    return img;
  }

  function drawOfflineTiles() {
    if (!bundledTiles || !Object.keys(bundledTiles).length) return false;
    var z = Math.max(2, Math.min(18, Math.round(view.zoom)));
    var n = Math.pow(2, z);
    var scale = 256 * Math.pow(2, view.zoom);
    var cxWorld = lonToX(view.cx) * scale;
    var cyWorld = latToY(view.cy) * scale;
    var tileSizeOnScreen = scale / n;
    var startX = Math.floor((cxWorld - canvas.width / 2) / tileSizeOnScreen);
    var endX = Math.floor((cxWorld + canvas.width / 2) / tileSizeOnScreen);
    var startY = Math.floor((cyWorld - canvas.height / 2) / tileSizeOnScreen);
    var endY = Math.floor((cyWorld + canvas.height / 2) / tileSizeOnScreen);
    if ((endX - startX + 1) * (endY - startY + 1) > 49) return false;

    var drewAny = false;
    for (var tx = startX; tx <= endX; tx++) {
      for (var ty = startY; ty <= endY; ty++) {
        if (ty < 0 || ty >= n) continue;
        var wrappedX = ((tx % n) + n) % n;
        var sx = tx * tileSizeOnScreen - cxWorld + canvas.width / 2;
        var sy = ty * tileSizeOnScreen - cyWorld + canvas.height / 2;
        var exactKey = z + '/' + wrappedX + '/' + ty;
        var exactImg = getCachedTileImage(exactKey);
        if (exactImg && exactImg.complete && exactImg.naturalWidth > 0) {
          ctx.drawImage(exactImg, sx, sy, tileSizeOnScreen + 0.5, tileSizeOnScreen + 0.5);
          drewAny = true;
          continue;
        }
        // Fallback em tiles ancestrais embutidos (sub-quadrante) quando usuário dá zoom in
        for (var dz = 1; dz <= 4; dz++) {
          var pz = z - dz;
          if (pz < 2) break;
          var factor = 1 << dz;
          var px = Math.floor(wrappedX / factor);
          var py = Math.floor(ty / factor);
          var parentImg = getCachedTileImage(pz + '/' + px + '/' + py);
          if (parentImg && parentImg.complete && parentImg.naturalWidth > 0) {
            var subX = wrappedX - px * factor;
            var subY = ty - py * factor;
            var sw = parentImg.naturalWidth / factor;
            var sh = parentImg.naturalHeight / factor;
            ctx.drawImage(
              parentImg,
              subX * sw,
              subY * sh,
              sw,
              sh,
              sx,
              sy,
              tileSizeOnScreen + 0.5,
              tileSizeOnScreen + 0.5
            );
            drewAny = true;
            break;
          }
        }
      }
    }
    return drewAny;
  }

  function drawOfflineVectorOverlay(hasTiles) {
    var scale = 256 * Math.pow(2, view.zoom);
    var cxWorld = lonToX(view.cx);
    var cyWorld = latToY(view.cy);
    var leftLon = xToLon(cxWorld - (canvas.width / 2) / scale);
    var rightLon = xToLon(cxWorld + (canvas.width / 2) / scale);
    var topLat = yToLat(cyWorld - (canvas.height / 2) / scale);
    var bottomLat = yToLat(cyWorld + (canvas.height / 2) / scale);

    var latSpan = Math.abs(topLat - bottomLat);
    var rawStep = Math.max(0.0005, latSpan / 4.5);
    var mag = Math.pow(10, Math.floor(Math.log10(rawStep)));
    var norm = rawStep / mag;
    var step = (norm < 1.5 ? 1 : norm < 3.5 ? 2 : norm < 7 ? 5 : 10) * mag;

    ctx.save();
    ctx.strokeStyle = hasTiles ? 'rgba(15, 76, 58, 0.14)' : 'rgba(15, 76, 58, 0.18)';
    ctx.fillStyle = hasTiles ? 'rgba(16, 32, 25, 0.65)' : 'rgba(82, 99, 90, 0.85)';
    ctx.font = '600 10px monospace';
    ctx.lineWidth = 1;

    var firstLon = Math.ceil(leftLon / step) * step;
    for (var lon = firstLon; lon <= rightLon; lon += step) {
      var px = (lonToX(lon) - cxWorld) * scale + canvas.width / 2;
      ctx.beginPath(); ctx.moveTo(px, 0); ctx.lineTo(px, canvas.height); ctx.stroke();
      ctx.fillText(lon.toFixed(4) + '°', px + 3, 12);
    }
    var firstLat = Math.ceil(bottomLat / step) * step;
    for (var lat = firstLat; lat <= topLat; lat += step) {
      var py = (latToY(lat) - cyWorld) * scale + canvas.height / 2;
      ctx.beginPath(); ctx.moveTo(0, py); ctx.lineTo(canvas.width, py); ctx.stroke();
      ctx.fillText(lat.toFixed(4) + '°', 6, py - 4);
    }

    // Bússola Norte (canto superior esquerdo)
    ctx.fillStyle = 'rgba(16, 32, 25, 0.78)';
    ctx.beginPath();
    ctx.roundRect(10, 22, 34, 24, 6);
    ctx.fill();
    ctx.fillStyle = '#fff';
    ctx.font = 'bold 11px sans-serif';
    ctx.textAlign = 'center';
    ctx.fillText('N ▲', 27, 38);

    // Barra de escala métrica (canto inferior direito)
    var metersPerPx = 156543.03392 * Math.cos(view.cy * Math.PI / 180) / Math.pow(2, view.zoom);
    var targetMeters = metersPerPx * 95;
    var scaleMag = Math.pow(10, Math.floor(Math.log10(Math.max(1, targetMeters))));
    var scaleNorm = targetMeters / scaleMag;
    var niceMeters = (scaleNorm < 1.5 ? 1 : scaleNorm < 3.5 ? 2 : scaleNorm < 7 ? 5 : 10) * scaleMag;
    var barPx = Math.max(36, Math.min(150, niceMeters / metersPerPx));
    var scaleLabel = niceMeters >= 1000 ? (niceMeters / 1000).toFixed(niceMeters % 1000 === 0 ? 0 : 1) + ' km' : Math.round(niceMeters) + ' m';
    var bx = canvas.width - barPx - 14;
    var by = canvas.height - 16;
    ctx.fillStyle = 'rgba(16, 32, 25, 0.78)';
    ctx.beginPath();
    ctx.roundRect(bx - 8, by - 18, barPx + 16, 26, 6);
    ctx.fill();
    ctx.strokeStyle = '#fff';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.moveTo(bx, by - 4); ctx.lineTo(bx, by); ctx.lineTo(bx + barPx, by); ctx.lineTo(bx + barPx, by - 4);
    ctx.stroke();
    ctx.fillStyle = '#fff';
    ctx.font = 'bold 10px sans-serif';
    ctx.textAlign = 'center';
    ctx.fillText(scaleLabel, bx + barPx / 2, by - 5);
    ctx.restore();
  }

  function drawMap() {
    var rect = canvas.parentElement.getBoundingClientRect();
    canvas.width = Math.max(300, Math.round(rect.width));
    canvas.height = Math.max(240, Math.round(rect.height));

    ctx.fillStyle = getComputedStyle(document.body).getPropertyValue('--surface-2');
    ctx.fillRect(0, 0, canvas.width, canvas.height);

    var hasTiles = drawOfflineTiles();
    drawOfflineVectorOverlay(hasTiles);

    if (!route.length && !media.length) {
      ctx.fillStyle = '#64748b';
      ctx.font = '600 14px sans-serif';
      ctx.textAlign = 'center';
      ctx.fillText('Nenhuma coordenada GPS registrada neste ensaio.', canvas.width / 2, canvas.height / 2);
      return;
    }

    if (route.length > 1) {
      ctx.save();
      ctx.lineCap = 'round';
      ctx.lineJoin = 'round';
      ctx.beginPath();
      route.forEach(function(p, idx) {
        var pt = project(p.lat, p.lon);
        if (idx === 0) ctx.moveTo(pt[0], pt[1]);
        else ctx.lineTo(pt[0], pt[1]);
      });
      ctx.strokeStyle = 'rgba(255,255,255,0.85)';
      ctx.lineWidth = 8;
      ctx.stroke();
      ctx.strokeStyle = '#0f4c3a';
      ctx.lineWidth = 4.5;
      ctx.stroke();

      // Setas direcionais ao longo da rota
      var stepArrow = Math.max(1, Math.floor(route.length / 8));
      ctx.fillStyle = '#0f4c3a';
      for (var i = 0; i < route.length - 1; i += stepArrow) {
        var a = project(route[i].lat, route[i].lon);
        var b = project(route[i + 1].lat, route[i + 1].lon);
        var distPx = Math.hypot(b[0] - a[0], b[1] - a[1]);
        if (distPx < 16) continue;
        var angle = Math.atan2(b[1] - a[1], b[0] - a[0]);
        var mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2;
        ctx.save();
        ctx.translate(mx, my);
        ctx.rotate(angle);
        ctx.beginPath();
        ctx.moveTo(6, 0); ctx.lineTo(-4, -4); ctx.lineTo(-4, 4); ctx.closePath();
        ctx.fill();
        ctx.restore();
      }
      ctx.restore();
    }

    if (route.length) {
      var sPt = project(route[0].lat, route[0].lon);
      drawCirclePin(sPt[0], sPt[1], '#10b981', 'I');
      if (route.length > 1) {
        var ePt = project(route[route.length - 1].lat, route[route.length - 1].lon);
        drawCirclePin(ePt[0], ePt[1], '#ef4444', 'F');
      }
    }

    pinHitboxes = [];
    var occupied = {};
    media.forEach(function(m) {
      if (m.lat == null || m.lon == null) return;
      var pt = project(m.lat, m.lon);
      var bucketKey = Math.round(pt[0] / 12) + ':' + Math.round(pt[1] / 12);
      var stackIdx = occupied[bucketKey] || 0;
      occupied[bucketKey] = stackIdx + 1;
      var offsetX = stackIdx === 0 ? 0 : ((stackIdx % 2 === 1 ? 1 : -1) * Math.ceil(stackIdx / 2) * 26);
      var offsetY = stackIdx === 0 ? 0 : -Math.floor(stackIdx / 2) * 14;
      var x = pt[0] + offsetX, y = pt[1] + offsetY;
      var color = m.type === 'video' ? '#8b5cf6' : m.type === 'audio' ? '#f59e0b' : '#0ea5e9';
      ctx.fillStyle = '#fff';
      ctx.strokeStyle = color;
      ctx.lineWidth = 2.5;
      ctx.beginPath();
      ctx.roundRect(x - 17, y - 38, 34, 34, 8);
      ctx.fill();
      ctx.stroke();

      var thumbSrc = m.thumbDataUri || m.path;
      if (m.type === 'photo' && thumbSrc) {
        var thumb = thumbCache[thumbSrc];
        if (!thumb) {
          thumb = new Image();
          thumb.onload = function() { drawMap(); };
          thumb.src = thumbSrc;
          thumbCache[thumbSrc] = thumb;
        }
        if (thumb.complete && thumb.naturalWidth > 0) {
          ctx.save();
          ctx.beginPath();
          ctx.roundRect(x - 14, y - 35, 28, 28, 6);
          ctx.clip();
          ctx.drawImage(thumb, x - 14, y - 35, 28, 28);
          ctx.restore();
        } else {
          drawIconLabel(x, y - 16, '📷');
        }
      } else {
        drawIconLabel(x, y - 16, m.type === 'video' ? '🎥' : '🎙️');
      }
      pinHitboxes.push({ x: x - 18, y: y - 40, w: 36, h: 38, item: m });
    });
  }

  function drawCirclePin(x, y, color, text) {
    ctx.beginPath(); ctx.arc(x, y, 10, 0, Math.PI * 2);
    ctx.fillStyle = color; ctx.fill();
    ctx.lineWidth = 2; ctx.strokeStyle = '#fff'; ctx.stroke();
    ctx.fillStyle = '#fff'; ctx.font = 'bold 10px sans-serif'; ctx.textAlign = 'center';
    ctx.fillText(text, x, y + 3.5);
  }
  function drawIconLabel(x, y, icon) {
    ctx.font = '15px sans-serif'; ctx.textAlign = 'center'; ctx.fillText(icon, x, y);
  }

  var dragging = false, lastX = 0, lastY = 0, moved = false;
  canvas.addEventListener('mousedown', function(e) {
    dragging = true; moved = false; lastX = e.clientX; lastY = e.clientY;
  });
  window.addEventListener('mousemove', function(e) {
    if (!dragging) return;
    var dx = e.clientX - lastX, dy = e.clientY - lastY;
    if (Math.abs(dx) > 2 || Math.abs(dy) > 2) moved = true;
    lastX = e.clientX; lastY = e.clientY;
    var scale = 256 * Math.pow(2, view.zoom);
    view.cx -= (dx / scale) * 360;
    var curMercY = latToY(view.cy) - dy / scale;
    var n = Math.PI - 2 * Math.PI * curMercY;
    view.cy = Math.max(-85, Math.min(85, 180 / Math.PI * Math.atan(0.5 * (Math.exp(n) - Math.exp(-n)))));
    drawMap();
  });
  window.addEventListener('mouseup', function() { dragging = false; });
  canvas.addEventListener('wheel', function(e) {
    e.preventDefault();
    zoomMap(e.deltaY < 0 ? 1.15 : 0.87);
  }, { passive: false });
  canvas.addEventListener('click', function(e) {
    if (moved) return;
    var rect = canvas.getBoundingClientRect();
    var mx = e.clientX - rect.left, my = e.clientY - rect.top;
    for (var i = pinHitboxes.length - 1; i >= 0; i--) {
      var b = pinHitboxes[i];
      if (mx >= b.x && mx <= b.x + b.w && my >= b.y && my <= b.y + b.h) {
        openMediaModal(b.item);
        return;
      }
    }
  });

  function renderGallery() {
    var grid = document.getElementById('mediaGrid');
    if (!media.length) {
      grid.innerHTML = '<div class="muted">Nenhuma foto, vídeo ou áudio registrado nesta coleta.</div>';
      return;
    }
    media.forEach(function(m) {
      var card = document.createElement('div');
      card.className = 'media-card';
      card.onclick = function() { openMediaModal(m); };
      var photoSrc = m.thumbDataUri || m.path;
      var thumbHtml = m.type === 'photo'
        ? '<img src="' + photoSrc + '" alt="Foto #' + m.id + '" />'
        : (m.type === 'video' ? '🎥 Vídeo #' + m.id : '🎙️ Áudio #' + m.id);
      var label = m.type === 'video' ? 'Vídeo' : (m.type === 'audio' ? 'Áudio' : 'Foto');
      card.innerHTML =
        '<div class="media-thumb">' + thumbHtml + '</div>' +
        '<div class="media-body">' +
        '<div><strong>' + label + ' #' + m.id + '</strong></div>' +
        '<div class="muted">' + m.dt + '</div>' +
        '<div class="muted">' + (m.lat != null ? m.lat.toFixed(5) + ', ' + m.lon.toFixed(5) : 'Sem GPS') + '</div>' +
        '</div>';
      grid.appendChild(card);
    });
  }

  window.openMediaModal = function(m) {
    var label = m.type === 'video' ? 'Vídeo' : (m.type === 'audio' ? 'Áudio' : 'Foto');
    document.getElementById('modalTitle').textContent = label + ' #' + m.id + ' • ' + m.dt;
    var player = document.getElementById('modalPlayer');
    var photoSrc = m.thumbDataUri || m.path;
    if (m.type === 'photo') {
      player.innerHTML = '<img src="' + photoSrc + '" alt="Foto #' + m.id + '" />';
    } else if (m.type === 'video') {
      player.innerHTML = '<video controls src="' + m.path + '"></video>';
    } else {
      player.innerHTML = '<audio controls src="' + m.path + '"></audio>';
    }
    var boxes = [];
    boxes.push('<div class="kv-box"><strong>Data/Hora exata</strong><br>Local: ' + m.dt + '<br><span class="muted">UTC: ' + m.utc + '</span></div>');
    boxes.push('<div class="kv-box"><strong>GPS no ponto</strong><br>' +
      (m.lat != null ? (m.lat.toFixed(6) + ', ' + m.lon.toFixed(6)) : 'Indisponível') +
      (m.kmh != null ? ('<br>Velocidade: ' + m.kmh.toFixed(1) + ' km/h') : '') +
      (m.alt != null ? ('<br>Altitude: ' + m.alt.toFixed(1) + ' m') : '') +
      (m.odometerKm != null ? ('<br>Odômetro: ' + m.odometerKm.toFixed(2) + ' km') : '') +
      '</div>');
    boxes.push('<div class="kv-box"><strong>Acelerômetro no ponto</strong><br>' +
      (m.accel ? ('X: ' + m.accel.x.toFixed(3) + ' | Y: ' + m.accel.y.toFixed(3) + ' | Z: ' + m.accel.z.toFixed(3) + ' m/s²<br>RMS ±1s: ' + (m.accel.rms ? m.accel.rms.toFixed(3) : '--') + ' | Pico: ' + (m.accel.peak ? m.accel.peak.toFixed(3) : '--')) : 'Sem amostra') +
      '</div>');
    boxes.push('<div class="kv-box"><strong>Giroscópio no ponto</strong><br>' +
      (m.gyro ? ('X: ' + m.gyro.x.toFixed(4) + ' | Y: ' + m.gyro.y.toFixed(4) + ' | Z: ' + m.gyro.z.toFixed(4) + ' rad/s') : 'Não gravado') +
      '</div>');
    document.getElementById('modalDetails').innerHTML = boxes.join('');
    document.getElementById('mediaModal').classList.add('open');
  };
  window.closeModal = function() {
    document.getElementById('mediaModal').classList.remove('open');
    document.getElementById('modalPlayer').innerHTML = '';
  };

  function drawAccelChart() {
    var c = document.getElementById('accelChart');
    var g = c.getContext('2d');
    var rect = c.parentElement.getBoundingClientRect();
    c.width = Math.max(300, Math.round(rect.width));
    c.height = Math.max(180, Math.round(rect.height));
    var pts = DATA.accel || [];
    if (pts.length < 2) {
      g.fillStyle = '#64748b'; g.font = '600 13px sans-serif'; g.textAlign = 'center';
      g.fillText('Sem leituras de acelerômetro suficientes para gráfico.', c.width / 2, c.height / 2);
      return;
    }
    var minV = -15, maxV = 15;
    pts.forEach(function(p) {
      minV = Math.min(minV, p.x, p.y, p.z);
      maxV = Math.max(maxV, p.x, p.y, p.z);
    });
    var span = Math.max(1, maxV - minV);
    function plot(key, color) {
      g.beginPath();
      pts.forEach(function(p, i) {
        var x = (i / (pts.length - 1)) * (c.width - 20) + 10;
        var y = (c.height - 16) - ((p[key] - minV) / span) * (c.height - 32);
        if (i === 0) g.moveTo(x, y); else g.lineTo(x, y);
      });
      g.strokeStyle = color; g.lineWidth = 1.6; g.stroke();
    }
    plot('x', '#ef4444');
    plot('y', '#10b981');
    plot('z', '#3b82f6');
    g.font = 'bold 11px sans-serif';
    g.fillStyle = '#ef4444'; g.fillText('Eixo X', 14, 16);
    g.fillStyle = '#10b981'; g.fillText('Eixo Y', 68, 16);
    g.fillStyle = '#3b82f6'; g.fillText('Eixo Z', 122, 16);
  }

  window.addEventListener('resize', function() { drawMap(); drawAccelChart(); });
  fitMap();
  renderGallery();
  drawAccelChart();
})();
</script>
</body>
</html>''';
  }

  static List<SensorReading> _downsampleReadings(
    List<SensorReading> source, {
    required int maxPoints,
  }) {
    if (source.length <= maxPoints) return source;
    final step = math.max(1, source.length ~/ maxPoints);
    return [
      for (var i = 0; i < source.length; i += step) source[i],
    ];
  }

  static String _formatDuration(int totalSeconds) {
    final h = (totalSeconds ~/ 3600).toString().padLeft(2, '0');
    final m = ((totalSeconds % 3600) ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  static String _esc(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      .replaceAll("'", '&#39;');
}
