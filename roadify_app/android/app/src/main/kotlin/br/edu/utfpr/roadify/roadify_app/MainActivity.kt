package br.edu.utfpr.roadify.roadify_app

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.Sensor
import android.hardware.SensorManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.location.LocationManager
import android.media.AudioManager
import android.os.Build
import android.os.Environment
import android.os.StatFs
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    companion object {
        private const val HARDWARE_CHANNEL = "br.edu.utfpr.roadify/device_hardware"
        private const val BACKGROUND_RECORDING_CHANNEL = "br.edu.utfpr.roadify/background_recording"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            HARDWARE_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getStorageInfo" -> {
                    try {
                        result.success(readStorageInfo())
                    } catch (e: Exception) {
                        result.error("STORAGE_ERROR", e.message, null)
                    }
                }
                "getSensorsCatalog" -> {
                    try {
                        result.success(readSensorsCatalog())
                    } catch (e: Exception) {
                        result.error("SENSORS_ERROR", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        val bgChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            BACKGROUND_RECORDING_CHANNEL
        )
        RecordingForegroundService.methodChannel = bgChannel
        bgChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "startForegroundRecording" -> {
                    try {
                        val title = call.argument<String>("title") ?: "Coleta"
                        val startedAtMs = call.argument<Number>("startedAtEpochMs")?.toLong()
                            ?: System.currentTimeMillis()
                        val distanceKm = call.argument<Number>("distanceKm")?.toDouble() ?: 0.0
                        val intent = Intent(this, RecordingForegroundService::class.java).apply {
                            action = RecordingForegroundService.ACTION_START
                            putExtra(RecordingForegroundService.EXTRA_TITLE, title)
                            putExtra(RecordingForegroundService.EXTRA_STARTED_AT_MS, startedAtMs)
                            putExtra(RecordingForegroundService.EXTRA_DISTANCE_KM, distanceKm)
                            call.argument<String>("activePrefix")?.let {
                                putExtra(RecordingForegroundService.EXTRA_ACTIVE_PREFIX, it)
                            }
                            call.argument<String>("elapsedPrefix")?.let {
                                putExtra(RecordingForegroundService.EXTRA_ELAPSED_PREFIX, it)
                            }
                            call.argument<String>("returnLabel")?.let {
                                putExtra(RecordingForegroundService.EXTRA_RETURN_LABEL, it)
                            }
                            call.argument<String>("stopLabel")?.let {
                                putExtra(RecordingForegroundService.EXTRA_STOP_LABEL, it)
                            }
                            call.argument<String>("stoppingMessage")?.let {
                                putExtra(RecordingForegroundService.EXTRA_STOPPING_MESSAGE, it)
                            }
                        }
                        ContextCompat.startForegroundService(this, intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("FG_START_ERROR", e.message, null)
                    }
                }
                "updateForegroundRecording" -> {
                    try {
                        val title = call.argument<String>("title")
                        val startedAtMs = call.argument<Number>("startedAtEpochMs")?.toLong()
                        val distanceKm = call.argument<Number>("distanceKm")?.toDouble()
                        val intent = Intent(this, RecordingForegroundService::class.java).apply {
                            action = RecordingForegroundService.ACTION_UPDATE
                            if (title != null) putExtra(RecordingForegroundService.EXTRA_TITLE, title)
                            if (startedAtMs != null) {
                                putExtra(RecordingForegroundService.EXTRA_STARTED_AT_MS, startedAtMs)
                            }
                            if (distanceKm != null) {
                                putExtra(RecordingForegroundService.EXTRA_DISTANCE_KM, distanceKm)
                            }
                            call.argument<String>("activePrefix")?.let {
                                putExtra(RecordingForegroundService.EXTRA_ACTIVE_PREFIX, it)
                            }
                            call.argument<String>("elapsedPrefix")?.let {
                                putExtra(RecordingForegroundService.EXTRA_ELAPSED_PREFIX, it)
                            }
                            call.argument<String>("returnLabel")?.let {
                                putExtra(RecordingForegroundService.EXTRA_RETURN_LABEL, it)
                            }
                            call.argument<String>("stopLabel")?.let {
                                putExtra(RecordingForegroundService.EXTRA_STOP_LABEL, it)
                            }
                            call.argument<String>("stoppingMessage")?.let {
                                putExtra(RecordingForegroundService.EXTRA_STOPPING_MESSAGE, it)
                            }
                        }
                        startService(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "stopForegroundRecording" -> {
                    try {
                        val intent = Intent(this, RecordingForegroundService::class.java).apply {
                            action = RecordingForegroundService.ACTION_STOP_SERVICE
                        }
                        startService(intent)
                        result.success(true)
                    } catch (_: Exception) {
                        result.success(false)
                    }
                }
                "consumePendingStopRequest" -> {
                    val pending = RecordingForegroundService.pendingStopRequest
                    RecordingForegroundService.pendingStopRequest = false
                    result.success(pending)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        RecordingForegroundService.methodChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun readStorageInfo(): Map<String, Long> {
        val stat = StatFs(Environment.getDataDirectory().path)
        val totalBytes = stat.totalBytes
        val availableBytes = stat.availableBytes
        val usedBytes = (totalBytes - availableBytes).coerceAtLeast(0L)
        return mapOf(
            "totalBytes" to totalBytes,
            "availableBytes" to availableBytes,
            "usedBytes" to usedBytes
        )
    }

    private fun readSensorsCatalog(): List<Map<String, Any?>> {
        val sensorManager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
        val locationManager = getSystemService(Context.LOCATION_SERVICE) as? LocationManager
        val cameraManager = getSystemService(Context.CAMERA_SERVICE) as? CameraManager
        val audioManager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        val pm = packageManager

        val catalog = mutableListOf<Map<String, Any?>>()

        // 1. Acelerômetro
        val accel = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
        catalog.add(buildMotionSensorEntry("acelerometro", accel, defaultMaxHz = 500))

        // 2. GPS / GNSS
        val hasGpsFeature = pm.hasSystemFeature(PackageManager.FEATURE_LOCATION_GPS)
        val gpsProviderEnabled = try {
            locationManager?.isProviderEnabled(LocationManager.GPS_PROVIDER) ?: false
        } catch (_: Exception) {
            false
        }
        val gnssModel = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                locationManager?.gnssHardwareModelName
            } catch (_: Exception) {
                null
            }
        } else {
            null
        }
        val gnssYear = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            try {
                locationManager?.gnssYearOfHardware
            } catch (_: Exception) {
                null
            }
        } else {
            null
        }
        catalog.add(
            mapOf(
                "sensorId" to "gps",
                "isAvailable" to hasGpsFeature,
                "hardwareName" to (gnssModel?.takeIf { it.isNotBlank() } ?: "Receptor GNSS / GPS"),
                "vendor" to Build.MANUFACTURER,
                "version" to (gnssYear ?: 1),
                "minFrequencyHz" to 1,
                "maxFrequencyHz" to if (hasGpsFeature) 10 else 1,
                "maxRange" to null,
                "resolution" to null,
                "powerMa" to null,
                "fifoMaxEvents" to null,
                "providerEnabled" to gpsProviderEnabled,
                "gnssYear" to gnssYear
            )
        )

        // 3. Giroscópio
        val gyro = sensorManager?.getDefaultSensor(Sensor.TYPE_GYROSCOPE)
        catalog.add(buildMotionSensorEntry("giroscopio", gyro, defaultMaxHz = 500))

        // 4. Câmera
        var hasRearCamera = false
        var hasFrontCamera = false
        var maxMegapixels = 0.0
        var maxCameraFps = 30
        var minCameraFps = 15
        val cameraNames = mutableListOf<String>()

        if (cameraManager != null) {
            try {
                for (cameraId in cameraManager.cameraIdList) {
                    val chars = cameraManager.getCameraCharacteristics(cameraId)
                    val facing = chars.get(CameraCharacteristics.LENS_FACING)
                    if (facing == CameraCharacteristics.LENS_FACING_BACK) {
                        hasRearCamera = true
                    } else if (facing == CameraCharacteristics.LENS_FACING_FRONT) {
                        hasFrontCamera = true
                    }
                    val streamMap = chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)
                    val jpegSizes = streamMap?.getOutputSizes(android.graphics.ImageFormat.JPEG)
                    if (jpegSizes != null) {
                        for (size in jpegSizes) {
                            val mp = (size.width.toDouble() * size.height.toDouble()) / 1_000_000.0
                            if (mp > maxMegapixels) {
                                maxMegapixels = mp
                            }
                        }
                    }
                    val fpsRanges = chars.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES)
                    if (fpsRanges != null) {
                        for (range in fpsRanges) {
                            if (range.upper > maxCameraFps) maxCameraFps = range.upper
                            if (range.lower > 0 && range.lower < minCameraFps) minCameraFps = range.lower
                        }
                    }
                    val facingStr = when (facing) {
                        CameraCharacteristics.LENS_FACING_BACK -> "Traseira"
                        CameraCharacteristics.LENS_FACING_FRONT -> "Frontal"
                        else -> "Externa"
                    }
                    cameraNames.add("$facingStr (#$cameraId)")
                }
            } catch (_: Exception) {
            }
        }
        val hasAnyCamera = pm.hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY) &&
            (hasRearCamera || hasFrontCamera)
        catalog.add(
            mapOf(
                "sensorId" to "camera",
                "isAvailable" to hasAnyCamera,
                "hardwareName" to if (cameraNames.isNotEmpty()) {
                    "Camera2 (${cameraNames.joinToString(", ")})"
                } else {
                    "Câmera do dispositivo"
                },
                "vendor" to Build.MANUFACTURER,
                "version" to 2,
                "minFrequencyHz" to minCameraFps.coerceIn(1, 30),
                "maxFrequencyHz" to maxCameraFps.coerceIn(15, 240),
                "maxRange" to if (maxMegapixels > 0) maxMegapixels else null,
                "resolution" to if (maxMegapixels > 0) maxMegapixels else null,
                "powerMa" to null,
                "fifoMaxEvents" to null,
                "hasFrontCamera" to hasFrontCamera,
                "hasRearCamera" to hasRearCamera,
                "maxMegapixels" to if (maxMegapixels > 0) maxMegapixels else null
            )
        )

        // 5. Áudio / Microfone
        val hasMic = pm.hasSystemFeature(PackageManager.FEATURE_MICROPHONE)
        val sampleRateStr = audioManager?.getProperty(AudioManager.PROPERTY_OUTPUT_SAMPLE_RATE)
        val sampleRateHz = sampleRateStr?.toIntOrNull() ?: 44100
        catalog.add(
            mapOf(
                "sensorId" to "audio",
                "isAvailable" to hasMic,
                "hardwareName" to "Microfone (${Build.MODEL})",
                "vendor" to Build.MANUFACTURER,
                "version" to 1,
                "minFrequencyHz" to 8000,
                "maxFrequencyHz" to sampleRateHz.coerceAtLeast(16000),
                "maxRange" to 120.0,
                "resolution" to 16.0,
                "powerMa" to null,
                "fifoMaxEvents" to null,
                "sampleRateHz" to sampleRateHz
            )
        )

        return catalog
    }

    private fun buildMotionSensorEntry(
        sensorId: String,
        sensor: Sensor?,
        defaultMaxHz: Int
    ): Map<String, Any?> {
        if (sensor == null) {
            return mapOf(
                "sensorId" to sensorId,
                "isAvailable" to false,
                "hardwareName" to "Indisponível",
                "vendor" to Build.MANUFACTURER,
                "version" to 0,
                "minFrequencyHz" to 1,
                "maxFrequencyHz" to defaultMaxHz,
                "maxRange" to null,
                "resolution" to null,
                "powerMa" to null,
                "fifoMaxEvents" to null
            )
        }
        // Android informa minDelay/maxDelay em microssegundos; convertemos para Hz clampados.
        val minDelayUs = sensor.minDelay
        val maxDelayUs = sensor.maxDelay
        val maxHz = if (minDelayUs > 0) {
            (1_000_000.0 / minDelayUs).roundToInt().coerceIn(10, 2000)
        } else {
            defaultMaxHz
        }
        val minHz = if (maxDelayUs > 0) {
            (1_000_000.0 / maxDelayUs).roundToInt().coerceIn(1, maxHz)
        } else {
            1
        }
        return mapOf(
            "sensorId" to sensorId,
            "isAvailable" to true,
            "hardwareName" to sensor.name,
            "vendor" to sensor.vendor,
            "version" to sensor.version,
            "minFrequencyHz" to minHz,
            "maxFrequencyHz" to maxHz,
            "maxRange" to sensor.maximumRange.toDouble(),
            "resolution" to sensor.resolution.toDouble(),
            "powerMa" to sensor.power.toDouble(),
            "fifoMaxEvents" to sensor.fifoMaxEventCount
        )
    }
}
