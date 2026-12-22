#if os(iOS)
  import AVFoundation

  /// The audio session of the app. It selects how iOS treats a sound, and reports when another
  /// app or the system takes over audio playback.
  final class AudioSession: NSObject {
    private let session = AVAudioSession.sharedInstance()
    private let onInterrupted: () -> Void

    init(onInterrupted: @escaping () -> Void) {
      self.onInterrupted = onInterrupted
      super.init()

      let center = NotificationCenter.default
      center.addObserver(
        self, selector: #selector(handleInterruption(_:)),
        name: AVAudioSession.interruptionNotification, object: session)
      center.addObserver(
        self, selector: #selector(handleMediaServicesReset(_:)),
        name: AVAudioSession.mediaServicesWereResetNotification, object: session)
    }

    func activate(for usage: PlatformSoundUsage) throws {
      let configuration = Self.configuration(for: usage)
      try session.setCategory(configuration.category, mode: .default, options: configuration.options)
      try session.setActive(true)
    }

    func deactivate() {
      try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    @objc private func handleInterruption(_ notification: Notification) {
      guard let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
        AVAudioSession.InterruptionType(rawValue: rawType) == .began
      else { return }
      DispatchQueue.main.async { [weak self] in self?.onInterrupted() }
    }

    @objc private func handleMediaServicesReset(_ notification: Notification) {
      DispatchQueue.main.async { [weak self] in self?.onInterrupted() }
    }

    static func configuration(
      for usage: PlatformSoundUsage
    ) -> (category: AVAudioSession.Category, options: AVAudioSession.CategoryOptions) {
      switch usage {
      case .alarm, .media: return (.playback, [])
      case .ringtone: return (.soloAmbient, [])
      case .notification: return (.ambient, [])
      }
    }
  }
#elseif os(macOS)
  /// macOS has no audio session: apps play sounds at the same time, and the usage has no effect.
  final class AudioSession {
    init(onInterrupted: @escaping () -> Void) {}

    func activate(for usage: PlatformSoundUsage) throws {}

    func deactivate() {}
  }
#endif
