/// Keeps one player for all Flutter engines in the process. A sound that one engine starts can
/// then be stopped from another engine, for example from a background isolate.
final class SharedPlayer: PlaybackListener {
  private struct Attachment {
    let listener: PlaybackListener
    let assetPath: (String, String?) -> String?
  }

  private var attachments: [Attachment] = []
  private var player: RingtonePlayer?

  /// Adds `listener` for the events of the shared player. Creates the player if no engine uses it
  /// at this time. Assets resolve through `assetPath` of the oldest engine that is still attached.
  func attach(
    listener: PlaybackListener,
    assetPath: @escaping (String, String?) -> String?
  ) -> RingtonePlayer {
    attachments.append(Attachment(listener: listener, assetPath: assetPath))
    if let player { return player }
    let player = RingtonePlayer(
      assetPath: { [unowned self] name, package in self.attachments.first?.assetPath(name, package) },
      listener: self)
    self.player = player
    return player
  }

  /// Removes `listener`. Disposes the player when no listener remains.
  func detach(listener: PlaybackListener) {
    attachments.removeAll { $0.listener === listener }
    guard attachments.isEmpty else { return }
    player?.dispose()
    player = nil
  }

  func onStateChanged(_ state: PlatformPlaybackState) {
    for attachment in attachments { attachment.listener.onStateChanged(state) }
  }

  func onError(_ error: PigeonError) {
    for attachment in attachments { attachment.listener.onError(error) }
  }
}
