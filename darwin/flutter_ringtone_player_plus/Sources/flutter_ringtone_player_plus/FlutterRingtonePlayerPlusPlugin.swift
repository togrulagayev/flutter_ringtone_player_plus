import Foundation

#if os(iOS)
  import Flutter
#elseif os(macOS)
  import FlutterMacOS
#endif

public class FlutterRingtonePlayerPlusPlugin: NSObject, FlutterPlugin {
  // Every engine of the process calls the plugin on the main thread, so the shared player needs
  // no lock.
  private static let sharedPlayer = SharedPlayer()

  private let events: PlaybackEvents

  private init(events: PlaybackEvents) {
    self.events = events
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    #if os(iOS)
      let messenger = registrar.messenger()
    #elseif os(macOS)
      let messenger = registrar.messenger
    #endif
    let events = PlaybackEvents()
    PlaybackStatesStreamHandler.register(with: messenger, streamHandler: events)

    let player = sharedPlayer.attach(listener: events) { name, package in
      let key = package.map { registrar.lookupKey(forAsset: name, fromPackage: $0) }
        ?? registrar.lookupKey(forAsset: name)
      #if os(iOS)
        return Bundle.main.path(forResource: key, ofType: nil)
      #elseif os(macOS)
        // On macOS, the key is a path relative to the app bundle, not to its resources.
        return Bundle.main.bundleURL.appendingPathComponent(key).path
      #endif
    }
    RingtonePlayerHostApiSetup.setUp(binaryMessenger: messenger, api: player)
    registrar.publish(FlutterRingtonePlayerPlusPlugin(events: events))
  }

  #if os(iOS)
    public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
      RingtonePlayerHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: nil)
      Self.sharedPlayer.detach(listener: events)
    }
  #elseif os(macOS)
    // macOS does not call detachFromEngine. The engine releases the published plugin when it ends.
    deinit {
      Self.sharedPlayer.detach(listener: events)
    }
  #endif
}
