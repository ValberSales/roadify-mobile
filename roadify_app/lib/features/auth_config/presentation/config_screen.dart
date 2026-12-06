import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/database/app_database.dart';
import '../../../core/device/device_hardware_service.dart';
import '../../../core/l10n/locale_controller.dart';
import '../../../core/theme/app_dimensions.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/di/setup_locator.dart';
import '../../../features/veiculos/viewmodels/vehicle_viewmodel.dart';
import 'package:roadify_app/l10n/app_localizations_catalog.dart';
import '../../veiculos/presentation/vehicles_management_screen.dart';

/// Tela de Configurações do Aplicativo Standalone (Feature Config — SP2-08).
///
/// Funcionalidades:
/// 1. Opções de tema (Claro / Escuro / Sistema) funcionando em tempo real.
/// 2. Link para a tela de Gestão de Veículos (`VehiclesManagementScreen`).
/// 3. Taxa padrão do acelerômetro e seletor de idioma (`AppLocalizations` + `LocaleController`).
class ConfigScreen extends StatefulWidget {
  final ThemeController themeController;
  final LocaleController? localeController;

  const ConfigScreen({
    super.key,
    required this.themeController,
    this.localeController,
  });

  @override
  State<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends State<ConfigScreen> {
  static const String _prefDefaultAccelHzKey = 'roadify_default_accel_hz';

  late final LocaleController _localeController;
  late final bool _ownsLocaleController;
  Stream<Vehicle?>? _defaultVehicleStream;

  int _defaultAccelerometerHz = 200;

  @override
  void initState() {
    super.initState();
    _ownsLocaleController = widget.localeController == null;
    _localeController = widget.localeController ?? LocaleController();
    if (getIt.isRegistered<VehicleViewModel>()) {
      _defaultVehicleStream = getIt<VehicleViewModel>().defaultVehicleStream;
    }
    unawaited(_loadPreferences());
  }

  @override
  void dispose() {
    if (_ownsLocaleController) {
      _localeController.dispose();
    }
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedHz = prefs.getInt(_prefDefaultAccelHzKey);
      if (!mounted) return;
      setState(() {
        if (savedHz != null) {
          _defaultAccelerometerHz = savedHz;
        }
      });
    } catch (error) {
      debugPrint('Falha ao carregar as preferências: $error');
    }
  }

  Future<void> _openVehiclesManagement() async {
    await Navigator.of(context).push<Vehicle>(
      MaterialPageRoute(builder: (_) => const VehiclesManagementScreen()),
    );
  }

  Future<void> _selectAccelerometerRate() async {
    final catalog = getIt.isRegistered<DeviceHardwareService>()
        ? await getIt<DeviceHardwareService>().getSensorsCatalog()
        : DeviceSensorsCatalog.fallback();
    if (!mounted) return;
    final accelSpec = catalog.specFor(SensorColeta.acelerometro);
    final options = [50, 100, 200, 500]
        .where(
          (hz) =>
              hz >= accelSpec.minFrequencyHz && hz <= accelSpec.maxFrequencyHz,
        )
        .toList();
    if (options.isEmpty) {
      options.add(accelSpec.recommendedFrequencyHz);
    }
    final chosen = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.space20,
                  vertical: AppDimensions.space8,
                ),
                child: Text(
                  AppLocalizations.of(context).text('defaultAccelRate'),
                  style: context.typography.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final hz in options)
                ListTile(
                  leading: const Icon(Icons.speed_rounded),
                  title: Text(
                    hz == accelSpec.recommendedFrequencyHz
                        ? '$hz Hz (${AppLocalizations.of(context).text('recommended')})'
                        : '$hz Hz',
                  ),
                  trailing: _defaultAccelerometerHz == hz
                      ? Icon(Icons.check_rounded, color: context.colors.primary)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(hz),
                ),
              const SizedBox(height: AppDimensions.space12),
            ],
          ),
        );
      },
    );

    if (chosen != null && mounted) {
      unawaited(HapticFeedback.selectionClick());
      setState(() => _defaultAccelerometerHz = chosen);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setInt(_prefDefaultAccelHzKey, chosen);
        final rawConfig = prefs.getString('last_collection_configuration');
        if (rawConfig != null) {
          final decoded = jsonDecode(rawConfig);
          if (decoded is Map<String, dynamic>) {
            decoded['accelerometerFrequencyHz'] = chosen;
            await prefs.setString(
              'last_collection_configuration',
              jsonEncode(decoded),
            );
          }
        }
      } catch (_) {}
    }
  }

  Future<void> _selectLanguage() async {
    final chosen = await showModalBottomSheet<Locale>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimensions.space20,
                  vertical: AppDimensions.space8,
                ),
                child: Text(
                  AppLocalizations.of(context).text('selectLanguage'),
                  style: context.typography.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final locale in LocaleController.supportedLocales)
                ListTile(
                  key: ValueKey('language-option-${locale.languageCode}'),
                  leading: const Icon(Icons.language_rounded),
                  title: Text(LocaleController.labelForLocale(locale)),
                  trailing:
                      _localeController.locale.languageCode ==
                          locale.languageCode
                      ? Icon(Icons.check_rounded, color: context.colors.primary)
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(locale),
                ),
              const SizedBox(height: AppDimensions.space12),
            ],
          ),
        );
      },
    );

    if (chosen != null && mounted) {
      _localeController.setLocale(chosen);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final typography = context.typography;
    final l10n = AppLocalizations.of(context);

    return ListenableBuilder(
      listenable: _localeController,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: Text(l10n?.settingsTitle ?? 'Configurações')),
          body: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppDimensions.space20,
                AppDimensions.space12,
                AppDimensions.space20,
                AppDimensions.pillDockHeight +
                    AppDimensions.pillDockMarginBottom +
                    40,
              ),
              children: [
                // --- Seção: Aparência e Temas Globais ---
                Text(
                  l10n?.appearanceAndThemeTitle ?? 'Aparência e Tema',
                  style: typography.titleMedium,
                ),
                const SizedBox(height: AppDimensions.space8),
                Container(
                  padding: const EdgeInsets.all(AppDimensions.space16),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: AppDimensions.borderRadiusCard,
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n?.appearanceDescription ??
                            'Selecione o modo de exibição preferido. O Modo Claro é o mais recomendado para visibilidade em para-brisas.',
                        style: typography.bodySmall,
                      ),
                      const SizedBox(height: AppDimensions.space16),
                      Center(
                        child: SizedBox(
                          width: double.infinity,
                          child: ListenableBuilder(
                            listenable: widget.themeController,
                            builder: (context, _) {
                              return SegmentedButton<ThemeMode>(
                                showSelectedIcon: false,
                                segments: [
                                  ButtonSegment(
                                    value: ThemeMode.light,
                                    label: Text(l10n?.themeLight ?? 'Claro'),
                                    icon: const Icon(Icons.light_mode_rounded),
                                  ),
                                  ButtonSegment(
                                    value: ThemeMode.dark,
                                    label: Text(l10n?.themeDark ?? 'Escuro'),
                                    icon: const Icon(Icons.dark_mode_rounded),
                                  ),
                                  ButtonSegment(
                                    value: ThemeMode.system,
                                    label: Text(l10n?.themeSystem ?? 'Sistema'),
                                    icon: const Icon(
                                      Icons.brightness_auto_rounded,
                                    ),
                                  ),
                                ],
                                selected: {widget.themeController.themeMode},
                                onSelectionChanged: (newSelection) {
                                  widget.themeController.setThemeMode(
                                    newSelection.first,
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: AppDimensions.space24),

                // --- Seção: Preferências Padrão de Coleta & Gestão de Veículos (SP2-08) ---
                Text(
                  l10n?.vehicleDefaultsTitle ?? 'Padrões do Veículo',
                  style: typography.titleMedium,
                ),
                const SizedBox(height: AppDimensions.space8),
                Material(
                  color: colors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: AppDimensions.borderRadiusCard,
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      ListTile(
                        key: const ValueKey('config-manage-vehicles-tile'),
                        leading: const Icon(Icons.directions_car_rounded),
                        title: Text(
                          l10n?.defaultVehicleLabel ?? 'Veículo Padrão',
                        ),
                        subtitle: _buildDefaultVehicleSubtitle(),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _openVehiclesManagement,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        key: const ValueKey('config-accelerometer-rate-tile'),
                        leading: const Icon(Icons.speed_rounded),
                        title: Text(
                          l10n?.accelerometerRateLabel ??
                              'Taxa do Acelerômetro',
                        ),
                        subtitle: Text(
                          _defaultAccelerometerHz == 200
                              ? '200 Hz (${AppLocalizations.of(context).text('recommended')})'
                              : '$_defaultAccelerometerHz Hz',
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _selectAccelerometerRate,
                      ),
                      const Divider(height: 1),
                      ListTile(
                        key: const ValueKey('config-system-language-tile'),
                        leading: const Icon(Icons.language_rounded),
                        title: Text(
                          l10n?.systemLanguageLabel ?? 'Idioma do Sistema',
                        ),
                        subtitle: Text(_localeController.currentLanguageLabel),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _selectLanguage,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildDefaultVehicleSubtitle() {
    final l10n = AppLocalizations.of(context);
    if (!getIt.isRegistered<VehicleViewModel>()) {
      return Text(l10n.text('noVehicles'));
    }
    return StreamBuilder<Vehicle?>(
      stream:
          _defaultVehicleStream ??
          getIt<VehicleViewModel>().defaultVehicleStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Text(l10n.text('defaultVehicleLoadError'));
        }
        if (snapshot.connectionState == ConnectionState.waiting &&
            !snapshot.hasData) {
          return Text(l10n.text('loadingVehicle'));
        }
        final vehicle = snapshot.data;
        if (vehicle == null) {
          return Text(l10n.text('noVehicles'));
        }
        return Text('${vehicle.name} (${vehicle.licensePlate})');
      },
    );
  }
}
