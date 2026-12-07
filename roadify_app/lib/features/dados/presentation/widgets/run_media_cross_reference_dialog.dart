import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:roadify_app/core/database/timestamp_extensions.dart';
import 'package:roadify_app/core/theme/app_dimensions.dart';
import 'package:roadify_app/core/theme/theme_extensions.dart';
import 'package:roadify_app/features/dados/services/run_details_loader.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';
import 'package:video_player/video_player.dart';

/// Modal que exibe a mídia selecionada (foto/vídeo/áudio) junto aos dados
/// cruzados do ponto (data/hora exata, GPS, acelerômetro e giroscópio).
class RunMediaCrossReferenceDialog extends StatelessWidget {
  final CrossReferencedMediaItem item;

  const RunMediaCrossReferenceDialog({super.key, required this.item});

  static Future<void> show(
    BuildContext context, {
    required CrossReferencedMediaItem item,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => RunMediaCrossReferenceDialog(item: item),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    final typography = context.typography;
    final media = item.record;
    final type = item.mediaType;

    final typeLabel = switch (type) {
      'video' => l10n.text('videos'),
      'audio' => l10n.text('audio'),
      _ => l10n.text('photos'),
    };
    final dateTimeLabel = formatPreciseLocalDateTime(item.capturedAt);
    final gps = item.nearestGps;
    final sensor = item.nearestSensor;

    return AlertDialog(
      key: ValueKey('media-cross-reference-dialog-${media.id}'),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
      title: Row(
        children: [
          Icon(
            type == 'video'
                ? Icons.videocam_rounded
                : type == 'audio'
                ? Icons.mic_rounded
                : Icons.photo_camera_rounded,
            color: colors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$typeLabel #${media.id}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Mídia (Foto / Vídeo / Áudio) inline
              if (type == 'photo')
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    constraints: const BoxConstraints(maxHeight: 240),
                    color: colors.surfaceContainerHighest,
                    child: InteractiveViewer(
                      child: Image.file(
                        File(media.filePath),
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox(
                          height: 150,
                          child: Center(
                            child: Icon(
                              Icons.photo_library_outlined,
                              size: 42,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              else
                _InlineMediaPlayer(
                  mediaType: type,
                  filePath: media.filePath,
                ),

              const SizedBox(height: 6),
              Text(
                p.basename(media.filePath),
                style: typography.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),

              const SizedBox(height: AppDimensions.space12),

              Text(
                l10n.text('crossReferencedDataTitle'),
                style: typography.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 8),

              _CrossRefCard(
                icon: Icons.schedule_rounded,
                title: l10n.text('captureDatetimeLabel'),
                lines: [
                  l10n.text('localDatetimeLine').replaceAll('{dt}', dateTimeLabel),
                  'UTC: ${item.capturedAt.toUtc().toIso8601String()}',
                ],
              ),
              const SizedBox(height: 8),

              _CrossRefCard(
                icon: Icons.gps_fixed_rounded,
                title: l10n.text('gpsAtPointLabel'),
                lines: [
                  if (item.hasCoordinates)
                    l10n.text('coordinatesLine').replaceAll(
                          '{coords}',
                          '${item.latitude!.toStringAsFixed(6)}, ${item.longitude!.toStringAsFixed(6)}',
                        )
                  else
                    l10n.text('gpsUnavailable'),
                  if (gps?.speedMetersPerSecond != null ||
                      media.speedMetersPerSecond != null)
                    l10n.text('speedLine').replaceAll(
                          '{speed}',
                          (((media.speedMetersPerSecond ?? gps?.speedMetersPerSecond) ?? 0) * 3.6)
                              .toStringAsFixed(1),
                        ),
                  if (gps?.altitudeMeters != null ||
                      media.altitudeMeters != null)
                    l10n
                        .text('altitudeAccuracyLine')
                        .replaceAll(
                          '{alt}',
                          (media.altitudeMeters ?? gps?.altitudeMeters ?? 0)
                              .toStringAsFixed(1),
                        )
                        .replaceAll(
                          '{acc}',
                          (media.accuracyMeters ?? gps?.accuracyMeters ?? 0)
                              .toStringAsFixed(1),
                        ),
                  if (item.odometerKm != null)
                    l10n
                        .text('estimatedOdometerLine')
                        .replaceAll('{km}', item.odometerKm!.toStringAsFixed(2)),
                  if (gps != null)
                    l10n.text('gpsTimestampLine').replaceAll(
                          '{dt}',
                          formatPreciseLocalDateTime(gps.preciseRecordedAtUtc),
                        ),
                ],
              ),
              const SizedBox(height: 8),

              _CrossRefCard(
                icon: Icons.speed_rounded,
                title: l10n.text('accelAtPointLabel'),
                lines: sensor != null
                    ? [
                        'X: ${sensor.accelerometerX.toStringAsFixed(3)} m/s² • '
                            'Y: ${sensor.accelerometerY.toStringAsFixed(3)} m/s² • '
                            'Z: ${sensor.accelerometerZ.toStringAsFixed(3)} m/s²',
                        if (item.localAccelRms != null &&
                            item.localAccelPeak != null)
                          l10n
                              .text('accelWindowLine')
                              .replaceAll(
                                '{rms}',
                                item.localAccelRms!.toStringAsFixed(3),
                              )
                              .replaceAll(
                                '{peak}',
                                item.localAccelPeak!.toStringAsFixed(3),
                              ),
                        l10n.text('sampleTimestampLine').replaceAll(
                              '{dt}',
                              formatPreciseLocalDateTime(
                                sensor.preciseRecordedAtUtc,
                              ),
                            ),
                      ]
                    : [l10n.text('noAccelAtInstant')],
              ),
              const SizedBox(height: 8),

              _CrossRefCard(
                icon: Icons.screen_rotation_alt_rounded,
                title: l10n.text('gyroAtPointLabel'),
                lines: (sensor != null && sensor.gyroscopeX != null)
                    ? [
                        'X: ${sensor.gyroscopeX!.toStringAsFixed(4)} rad/s • '
                            'Y: ${sensor.gyroscopeY!.toStringAsFixed(4)} rad/s • '
                            'Z: ${sensor.gyroscopeZ!.toStringAsFixed(4)} rad/s',
                        l10n.text('gyroTimestampLine').replaceAll(
                              '{dt}',
                              formatPreciseLocalDateTime(
                                sensor.preciseGyroRecordedAtUtc ??
                                    sensor.preciseRecordedAtUtc,
                              ),
                            ),
                      ]
                    : [l10n.text('noGyroAtInstant')],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.text('close')),
        ),
      ],
    );
  }
}

class _InlineMediaPlayer extends StatefulWidget {
  final String mediaType;
  final String filePath;

  const _InlineMediaPlayer({
    required this.mediaType,
    required this.filePath,
  });

  @override
  State<_InlineMediaPlayer> createState() => _InlineMediaPlayerState();
}

class _InlineMediaPlayerState extends State<_InlineMediaPlayer> {
  VideoPlayerController? _videoController;
  AudioPlayer? _audioPlayer;
  Future<void>? _initialization;
  Object? _error;

  @override
  void initState() {
    super.initState();
    final file = File(widget.filePath);
    if (!file.existsSync()) {
      _error = const _MissingMediaFileError();
      return;
    }
    try {
      if (widget.mediaType == 'video') {
        final controller = VideoPlayerController.file(file);
        _videoController = controller;
        _initialization = controller
            .initialize()
            .then((_) {
              if (mounted) setState(() {});
            })
            .catchError((Object err) {
              _error = err;
              if (mounted) setState(() {});
            });
      } else if (widget.mediaType == 'audio') {
        final player = AudioPlayer();
        _audioPlayer = player;
        _initialization = player
            .setFilePath(widget.filePath)
            .then((_) {
              if (mounted) setState(() {});
            })
            .catchError((Object err) {
              _error = err;
              if (mounted) setState(() {});
            });
      }
    } catch (err) {
      _error = err;
    }
  }

  @override
  void dispose() {
    final video = _videoController;
    if (video != null) unawaited(video.dispose());
    final audio = _audioPlayer;
    if (audio != null) unawaited(audio.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = context.colors;
    if (_error != null) {
      final errorMsg = _error is _MissingMediaFileError
          ? l10n.text('mediaFileNotFound')
          : '$_error';
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(
              widget.mediaType == 'video'
                  ? Icons.videocam_off_outlined
                  : Icons.audio_file_outlined,
              color: colors.onSurfaceVariant,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                errorMsg,
                style: context.typography.bodySmall,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: FutureBuilder<void>(
        future: _initialization,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text('${snapshot.error}');
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const SizedBox(
              height: 100,
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final video = _videoController;
          if (video != null) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AspectRatio(
                  aspectRatio: video.value.aspectRatio > 0
                      ? video.value.aspectRatio
                      : 16 / 9,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: VideoPlayer(video),
                  ),
                ),
                const SizedBox(height: 6),
                IconButton.filled(
                  onPressed: () {
                    if (video.value.isPlaying) {
                      video.pause();
                    } else {
                      video.play();
                    }
                    setState(() {});
                  },
                  icon: Icon(
                    video.value.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                  ),
                ),
              ],
            );
          }

          final player = _audioPlayer!;
          return StreamBuilder<PlayerState>(
            stream: player.playerStateStream,
            builder: (context, snapshot) {
              final isPlaying = snapshot.data?.playing ?? false;
              return Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.filled(
                    onPressed: () =>
                        isPlaying ? player.pause() : player.play(),
                    icon: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isPlaying
                        ? AppLocalizations.of(context).text('playingAudio')
                        : AppLocalizations.of(context).text('playAudio'),
                    style: context.typography.labelLarge,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _MissingMediaFileError {
  const _MissingMediaFileError();
}

class _CrossRefCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final List<String> lines;

  const _CrossRefCard({
    required this.icon,
    required this.title,
    required this.lines,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: colors.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: context.typography.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                line,
                style: context.typography.bodySmall,
              ),
            ),
        ],
      ),
    );
  }
}
