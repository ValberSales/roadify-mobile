import AVFoundation
import CoreLocation
import CoreMotion
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let hardwareChannelName = "br.edu.utfpr.roadify/device_hardware"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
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
    }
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
