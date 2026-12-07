import AVFoundation
import CoreLocation
import CoreMotion
import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let hardwareChannelName = "br.edu.utfpr.roadify/device_hardware"
  private let bgChannelName = "br.edu.utfpr.roadify/background_recording"
  private let liveNotificationId = "roadify_live_recording"
  private let liveCategoryId = "ROADIFY_RECORDING_CATEGORY"
  private var bgChannel: FlutterMethodChannel?
  private var pendingStopRequest = false

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    registerNotificationCategory()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  private func registerNotificationCategory(
    returnLabel: String = "Retornar ao app",
    stopLabel: String = "Parar coleta"
  ) {
    let returnAction = UNNotificationAction(
      identifier: "RETURN_TO_APP",
      title: returnLabel,
      options: [.foreground]
    )
    let stopAction = UNNotificationAction(
      identifier: "STOP_RECORDING",
      title: stopLabel,
      options: [.destructive, .foreground]
    )
    let category = UNNotificationCategory(
      identifier: liveCategoryId,
      actions: [returnAction, stopAction],
      intentIdentifiers: [],
      options: [.customDismissAction]
    )
    UNUserNotificationCenter.current().setNotificationCategories([category])
  }

  override func userNotificationCenter(
    _ center: UNUserNotificationCenter,
    didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    if response.actionIdentifier == "STOP_RECORDING" {
      pendingStopRequest = true
      DispatchQueue.main.async { [weak self] in
        self?.bgChannel?.invokeMethod("onStopRequestedFromNotification", arguments: nil)
      }
    }
    completionHandler()
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DeviceHardwarePlugin") {
      let channel = FlutterMethodChannel(
        name: hardwareChannelName,
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else { return }
        switch call.method {
        case "getStorageInfo":
          result(self.readStorageInfo())
        case "getSensorsCatalog":
          result(self.readSensorsCatalog())
        default:
          result(FlutterMethodNotImplemented)
        }
      }

      let recordingChannel = FlutterMethodChannel(
        name: bgChannelName,
        binaryMessenger: registrar.messenger()
      )
      self.bgChannel = recordingChannel
      recordingChannel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else { return }
        let args = call.arguments as? [String: Any]
        switch call.method {
        case "startForegroundRecording", "updateForegroundRecording":
          let title = args?["title"] as? String ?? "Coleta"
          let elapsedSeconds = (args?["elapsedSeconds"] as? NSNumber)?.intValue ?? 0
          let distanceKm = (args?["distanceKm"] as? NSNumber)?.doubleValue ?? 0.0
          let activePrefix = args?["activePrefix"] as? String ?? "Coleta ativa"
          let elapsedPrefix = args?["elapsedPrefix"] as? String ?? "Tempo decorrido"
          if let returnLabel = args?["returnLabel"] as? String,
             let stopLabel = args?["stopLabel"] as? String {
            self.registerNotificationCategory(returnLabel: returnLabel, stopLabel: stopLabel)
          }
          self.postOrUpdateLiveNotification(
            title: title,
            elapsedSeconds: elapsedSeconds,
            distanceKm: distanceKm,
            activePrefix: activePrefix,
            elapsedPrefix: elapsedPrefix
          )
          result(true)
        case "stopForegroundRecording":
          UNUserNotificationCenter.current().removeDeliveredNotifications(
            withIdentifiers: [self.liveNotificationId]
          )
          UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [self.liveNotificationId]
          )
          self.pendingStopRequest = false
          result(true)
        case "consumePendingStopRequest":
          let pending = self.pendingStopRequest
          self.pendingStopRequest = false
          result(pending)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  private func postOrUpdateLiveNotification(
    title: String,
    elapsedSeconds: Int,
    distanceKm: Double,
    activePrefix: String = "Coleta ativa",
    elapsedPrefix: String = "Tempo decorrido"
  ) {
    let h = elapsedSeconds / 3600
    let m = (elapsedSeconds % 3600) / 60
    let s = elapsedSeconds % 60
    let formattedTime = String(format: "%02d:%02d:%02d", h, m, s)
    let formattedKm = String(format: "%.2f", distanceKm).replacingOccurrences(of: ".", with: ",")

    let content = UNMutableNotificationContent()
    content.title = "\(activePrefix) • \(title)"
    content.body = "\(elapsedPrefix): \(formattedTime) • \(formattedKm) km"
    content.categoryIdentifier = liveCategoryId

    let request = UNNotificationRequest(
      identifier: liveNotificationId,
      content: content,
      trigger: nil
    )
    UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
  }

  private func readStorageInfo() -> [String: Int64] {
    let homeUrl = URL(fileURLWithPath: NSHomeDirectory())
    do {
      let values = try homeUrl.resourceValues(forKeys: [
        .volumeTotalCapacityKey,
        .volumeAvailableCapacityForImportantUsageKey,
        .volumeAvailableCapacityKey
      ])
      let total = Int64(values.volumeTotalCapacity ?? 0)
      let available = Int64(
        values.volumeAvailableCapacityForImportantUsage ??
          Int64(values.volumeAvailableCapacity ?? 0)
      )
      let used = max(0, total - available)
      return [
        "totalBytes": total,
        "availableBytes": available,
        "usedBytes": used
      ]
    } catch {
      return [
        "totalBytes": 0,
        "availableBytes": 0,
        "usedBytes": 0
      ]
    }
  }

  private func readSensorsCatalog() -> [[String: Any?]] {
    let motion = CMMotionManager()
    let hasBackCamera = !AVCaptureDevice.DiscoverySession(
      deviceTypes: [.builtInWideAngleCamera],
      mediaType: .video,
      position: .back
    ).devices.isEmpty
    let hasFrontCamera = !AVCaptureDevice.DiscoverySession(
      deviceTypes: [.builtInWideAngleCamera],
      mediaType: .video,
      position: .front
    ).devices.isEmpty
    let hasMic = !AVCaptureDevice.DiscoverySession(
      deviceTypes: [.builtInMicrophone],
      mediaType: .audio,
      position: .unspecified
    ).devices.isEmpty
    let gpsAvailable = CLLocationManager.locationServicesEnabled()

    return [
      [
        "sensorId": "acelerometro",
        "isAvailable": motion.isAccelerometerAvailable,
        "hardwareName": "Apple CoreMotion Accelerometer",
        "vendor": "Apple",
        "version": 1,
        "minFrequencyHz": 1,
        "maxFrequencyHz": 100,
        "maxRange": 78.48,
        "resolution": 0.001,
        "powerMa": nil,
        "fifoMaxEvents": nil
      ],
      [
        "sensorId": "gps",
        "isAvailable": true,
        "hardwareName": "CoreLocation GNSS",
        "vendor": "Apple",
        "version": 1,
        "minFrequencyHz": 1,
        "maxFrequencyHz": 10,
        "maxRange": nil,
        "resolution": nil,
        "powerMa": nil,
        "fifoMaxEvents": nil,
        "providerEnabled": gpsAvailable
      ],
      [
        "sensorId": "giroscopio",
        "isAvailable": motion.isGyroAvailable,
        "hardwareName": "Apple CoreMotion Gyroscope",
        "vendor": "Apple",
        "version": 1,
        "minFrequencyHz": 1,
        "maxFrequencyHz": 100,
        "maxRange": 34.9,
        "resolution": 0.001,
        "powerMa": nil,
        "fifoMaxEvents": nil
      ],
      [
        "sensorId": "camera",
        "isAvailable": hasBackCamera || hasFrontCamera,
        "hardwareName": "AVFoundation Camera",
        "vendor": "Apple",
        "version": 1,
        "minFrequencyHz": 15,
        "maxFrequencyHz": 60,
        "maxRange": 12.0,
        "resolution": 12.0,
        "powerMa": nil,
        "fifoMaxEvents": nil,
        "hasFrontCamera": hasFrontCamera,
        "hasRearCamera": hasBackCamera
      ],
      [
        "sensorId": "audio",
        "isAvailable": hasMic,
        "hardwareName": "AVFoundation Microphone",
        "vendor": "Apple",
        "version": 1,
        "minFrequencyHz": 8000,
        "maxFrequencyHz": 48000,
        "maxRange": 120.0,
        "resolution": 16.0,
        "powerMa": nil,
        "fifoMaxEvents": nil,
        "sampleRateHz": 48000
      ]
    ]
  }
}
