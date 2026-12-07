package br.edu.utfpr.roadify.roadify_app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import androidx.core.app.NotificationCompat
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class RecordingForegroundService : Service() {
    companion object {
        const val CHANNEL_ID = "roadify_live_recording"
        const val NOTIFICATION_ID = 4201
        const val ACTION_START = "br.edu.utfpr.roadify.ACTION_START_RECORDING"
        const val ACTION_UPDATE = "br.edu.utfpr.roadify.ACTION_UPDATE_RECORDING"
        const val ACTION_STOP_SERVICE = "br.edu.utfpr.roadify.ACTION_STOP_SERVICE"
        const val ACTION_STOP_FROM_NOTIFICATION = "br.edu.utfpr.roadify.ACTION_STOP_FROM_NOTIFICATION"

        const val EXTRA_TITLE = "title"
        const val EXTRA_STARTED_AT_MS = "startedAtEpochMs"
        const val EXTRA_DISTANCE_KM = "distanceKm"
        const val EXTRA_ACTIVE_PREFIX = "activePrefix"
        const val EXTRA_ELAPSED_PREFIX = "elapsedPrefix"
        const val EXTRA_RETURN_LABEL = "returnLabel"
        const val EXTRA_STOP_LABEL = "stopLabel"
        const val EXTRA_STOPPING_MESSAGE = "stoppingMessage"

        @Volatile
        var methodChannel: MethodChannel? = null

        @Volatile
        var pendingStopRequest: Boolean = false
    }

    private var wakeLock: PowerManager.WakeLock? = null
    private var recordingTitle: String = "Coleta"
    private var startedAtEpochMs: Long = System.currentTimeMillis()
    private var distanceKm: Double = 0.0
    private var activePrefix: String = "Coleta ativa"
    private var elapsedPrefix: String = "Tempo decorrido"
    private var returnLabel: String = "Retornar ao app"
    private var stopLabel: String = "Parar coleta"
    private var stoppingMessage: String = "Finalizando e salvando coleta..."
    private var isStoppingFromNotification: Boolean = false

    private val handler = Handler(Looper.getMainLooper())
    private val tickerRunnable = object : Runnable {
        override fun run() {
            if (!isStoppingFromNotification) {
                refreshNotification()
                handler.postDelayed(this, 1000L)
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        ensureChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP_SERVICE -> {
                stopForegroundAndRelease()
                return START_NOT_STICKY
            }
            ACTION_STOP_FROM_NOTIFICATION -> {
                isStoppingFromNotification = true
                pendingStopRequest = true
                handler.removeCallbacks(tickerRunnable)
                val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
                manager.notify(NOTIFICATION_ID, buildStoppingNotification())
                handler.post {
                    try {
                        methodChannel?.invokeMethod("onStopRequestedFromNotification", null)
                    } catch (_: Exception) {
                    }
                }
                handler.postDelayed({
                    if (isStoppingFromNotification) {
                        stopForegroundAndRelease()
                    }
                }, 6000L)
                return START_NOT_STICKY
            }
            ACTION_UPDATE -> {
                applyLabelsFromIntent(intent)
                intent.getStringExtra(EXTRA_TITLE)?.takeIf { it.isNotBlank() }?.let {
                    recordingTitle = it
                }
                if (intent.hasExtra(EXTRA_STARTED_AT_MS)) {
                    val v = intent.getLongExtra(EXTRA_STARTED_AT_MS, startedAtEpochMs)
                    if (v > 0L) startedAtEpochMs = v
                }
                if (intent.hasExtra(EXTRA_DISTANCE_KM)) {
                    distanceKm = intent.getDoubleExtra(EXTRA_DISTANCE_KM, distanceKm)
                }
                refreshNotification()
                return START_STICKY
            }
            else -> {
                isStoppingFromNotification = false
                pendingStopRequest = false
                applyLabelsFromIntent(intent)
                recordingTitle = intent?.getStringExtra(EXTRA_TITLE)?.takeIf { it.isNotBlank() }
                    ?: "Coleta"
                val extraStart = intent?.getLongExtra(EXTRA_STARTED_AT_MS, System.currentTimeMillis())
                    ?: System.currentTimeMillis()
                startedAtEpochMs = if (extraStart > 0L) extraStart else System.currentTimeMillis()
                distanceKm = intent?.getDoubleExtra(EXTRA_DISTANCE_KM, 0.0) ?: 0.0

                acquirePartialWakeLock()
                startForegroundCompat(buildLiveNotification())
                handler.removeCallbacks(tickerRunnable)
                handler.postDelayed(tickerRunnable, 1000L)
                return START_STICKY
            }
        }
    }

    private fun applyLabelsFromIntent(intent: Intent?) {
        intent?.getStringExtra(EXTRA_ACTIVE_PREFIX)?.takeIf { it.isNotBlank() }?.let {
            activePrefix = it
        }
        intent?.getStringExtra(EXTRA_ELAPSED_PREFIX)?.takeIf { it.isNotBlank() }?.let {
            elapsedPrefix = it
        }
        intent?.getStringExtra(EXTRA_RETURN_LABEL)?.takeIf { it.isNotBlank() }?.let {
            returnLabel = it
        }
        intent?.getStringExtra(EXTRA_STOP_LABEL)?.takeIf { it.isNotBlank() }?.let {
            stopLabel = it
        }
        intent?.getStringExtra(EXTRA_STOPPING_MESSAGE)?.takeIf { it.isNotBlank() }?.let {
            stoppingMessage = it
        }
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        releaseWakeLock()
        super.onDestroy()
    }

    private fun stopForegroundAndRelease() {
        handler.removeCallbacksAndMessages(null)
        pendingStopRequest = false
        isStoppingFromNotification = false
        releaseWakeLock()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun acquirePartialWakeLock() {
        val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return
        if (wakeLock == null) {
            wakeLock = pm.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "Roadify::BackgroundRecordingWakeLock"
            ).apply {
                setReferenceCounted(false)
            }
        }
        if (wakeLock?.isHeld == false) {
            wakeLock?.acquire(12 * 60 * 60 * 1000L)
        }
    }

    private fun releaseWakeLock() {
        try {
            if (wakeLock?.isHeld == true) {
                wakeLock?.release()
            }
        } catch (_: Exception) {
        }
    }

    private fun ensureChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val existing = manager.getNotificationChannel(CHANNEL_ID)
            if (existing == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "Coleta em Andamento",
                    NotificationManager.IMPORTANCE_LOW
                ).apply {
                    description = "Mantém sensores e GPS ativos em segundo plano durante a coleta."
                    setShowBadge(false)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                }
                manager.createNotificationChannel(channel)
            }
        }
    }

    private fun startForegroundCompat(notification: Notification) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_LOCATION
                )
                return
            } catch (_: Exception) {
            }
        }
        startForeground(NOTIFICATION_ID, notification)
    }

    private fun refreshNotification() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(NOTIFICATION_ID, buildLiveNotification())
    }

    private fun returnToAppPendingIntent(requestCode: Int): PendingIntent {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        return PendingIntent.getActivity(
            this,
            requestCode,
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    /** PendingIntent direto para o Service evita bloqueio de trampoline em segundo plano (Android 12+). */
    private fun stopCollectionPendingIntent(): PendingIntent {
        val stopIntent = Intent(this, RecordingForegroundService::class.java).apply {
            action = ACTION_STOP_FROM_NOTIFICATION
        }
        return PendingIntent.getService(
            this,
            102,
            stopIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    private fun buildLiveNotification(): Notification {
        val elapsedSeconds = ((System.currentTimeMillis() - startedAtEpochMs).coerceAtLeast(0L)) / 1000L
        val elapsedFormatted = formatHms(elapsedSeconds)
        val distanceFormatted = String.format(Locale.US, "%.2f", distanceKm).replace('.', ',')

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_roadify)
            .setContentTitle("$activePrefix • $recordingTitle")
            .setContentText("$elapsedPrefix: $elapsedFormatted • $distanceFormatted km")
            .setOngoing(true)
            .setAutoCancel(false)
            .setOnlyAlertOnce(true)
            .setUsesChronometer(true)
            .setWhen(startedAtEpochMs)
            .setShowWhen(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(returnToAppPendingIntent(100))
            .addAction(0, returnLabel, returnToAppPendingIntent(101))
            .addAction(0, stopLabel, stopCollectionPendingIntent())
            .build()
    }

    private fun buildStoppingNotification(): Notification {
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_roadify)
            .setContentTitle("$activePrefix • $recordingTitle")
            .setContentText(stoppingMessage)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(returnToAppPendingIntent(100))
            .build()
    }

    private fun formatHms(totalSeconds: Long): String {
        val h = totalSeconds / 3600L
        val m = (totalSeconds % 3600L) / 60L
        val s = totalSeconds % 60L
        return String.format(Locale.US, "%02d:%02d:%02d", h, m, s)
    }
}
