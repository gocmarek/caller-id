import CallKit
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let channel = FlutterMethodChannel(
      name: "pl.marek.caller_id/calls",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { call, result in
      Self.handle(call, result: result)
    }
  }

  private static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "loadDirectory":
      do {
        result(try DirectoryStore.load())
      } catch {
        result(channelError("directory_read_failed", error: error))
      }
    case "saveDirectory":
      guard let entries = call.arguments as? [String: String] else {
        result(FlutterError(code: "invalid_directory", message: "Nieprawidłowa lista numerów.", details: nil))
        return
      }
      do {
        try DirectoryStore.save(entries)
        result(nil)
      } catch {
        result(channelError("directory_write_failed", error: error))
      }
    case "openSettings":
      CXCallDirectoryManager.sharedInstance.openSettings { error in
        DispatchQueue.main.async {
          result(error.map { channelError("callkit_settings_failed", error: $0) })
        }
      }
    case "isEnabled", "reloadIfEnabled":
      withExtensionStatus(result: result) { manager, identifier, enabled in
        guard call.method == "reloadIfEnabled", enabled else {
          result(enabled)
          return
        }
        manager.reloadExtension(withIdentifier: identifier) { error in
          DispatchQueue.main.async {
            if let error {
              result(channelError("callkit_reload_failed", error: error))
            } else {
              result(true)
            }
          }
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func withExtensionStatus(
    result: @escaping FlutterResult,
    action: @escaping (CXCallDirectoryManager, String, Bool) -> Void
  ) {
    guard let bundleID = Bundle.main.bundleIdentifier else {
      result(FlutterError(code: "missing_bundle_identifier", message: nil, details: nil))
      return
    }
    let identifier = bundleID + ".CallDirectory"
    let manager = CXCallDirectoryManager.sharedInstance
    manager.getEnabledStatusForExtension(withIdentifier: identifier) { status, error in
      DispatchQueue.main.async {
        if let error {
          result(channelError("callkit_status_failed", error: error))
        } else if status == .enabled || status == .disabled {
          action(manager, identifier, status == .enabled)
        } else {
          result(FlutterError(code: "unknown_extension_status", message: nil, details: nil))
        }
      }
    }
  }

  private static func channelError(_ code: String, error: Error) -> FlutterError {
    FlutterError(code: code, message: error.localizedDescription, details: nil)
  }
}
