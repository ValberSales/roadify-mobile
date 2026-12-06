import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Provedor silencioso de tiles transparentes em memória para ambientes de teste
/// de widgets, evitando requisições HTTP reais durante os testes automatizados.
class _MemoryTransparentTileProvider extends TileProvider {
  _MemoryTransparentTileProvider();

  static final Uint8List _transparentPng1x1 = Uint8List.fromList(const <int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
    0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
    0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
    0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
    0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
    0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
    0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
    0x42, 0x60, 0x82,
  ]);

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    return MemoryImage(_transparentPng1x1);
  }
}

/// Constrói a camada padrão do OpenStreetMap para o Roadify.
Widget buildOsmTileLayer({TileProvider? tileProvider}) {
  final isWidgetTest = WidgetsBinding.instance.runtimeType
      .toString()
      .contains('Test');
  return TileLayer(
    urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    userAgentPackageName: 'br.edu.utfpr.roadify.roadify_app',
    maxZoom: 19,
    tileProvider: tileProvider ??
        (isWidgetTest ? _MemoryTransparentTileProvider() : null),
  );
}

/// Selo compacto de atribuição OpenStreetMap.
Widget buildOsmAttribution({EdgeInsetsGeometry margin = const EdgeInsets.all(6)}) {
  return Align(
    alignment: Alignment.bottomLeft,
    child: Container(
      margin: margin,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(4),
      ),
      child: const Text(
        '© OpenStreetMap',
        style: TextStyle(
          color: Colors.white,
          fontSize: 9.5,
          fontWeight: FontWeight.w500,
        ),
      ),
    ),
  );
}
