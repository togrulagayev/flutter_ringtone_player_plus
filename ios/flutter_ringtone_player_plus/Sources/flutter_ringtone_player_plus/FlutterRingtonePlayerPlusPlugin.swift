import Flutter

public class FlutterRingtonePlayerPlusPlugin: NSObject, FlutterPlugin {
  // Every engine of the process calls the plugin on the main thread, so the shared player needs
  // no lock.
  private static let sharedPlayer = SharedPlayer()

  private let events: PlaybackEvents

  private init(events: PlaybackEvents) {
    self.events = events
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let events = PlaybackEvents()
    PlaybackStatesStreamHandler.register(with: registrar.messenger(), streamHandler: events)

    let player = sharedPlayer.attach(listener: events) { name, package in
      let key = package.map { registrar.lookupKey(forAsset: name, fromPackage: $0) }
        ?? registrar.lookupKey(forAsset: name)
      return Bundle.main.path(forResource: key, ofType: nil)
    }
    RingtonePlayerHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: player)
    registrar.publish(FlutterRingtonePlayerPlusPlugin(events: events))
  }

  public func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    RingtonePlayerHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: nil)
    Self.sharedPlayer.detach(listener: events)
  }
}
