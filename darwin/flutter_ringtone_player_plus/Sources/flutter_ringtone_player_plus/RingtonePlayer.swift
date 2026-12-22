import AVFoundation

final class RingtonePlayer: NSObject, RingtonePlayerHostApi {
  private static let fadeInStep: TimeInterval = 0.05

  private let assetPath: (String, String?) -> String?
  private let listener: PlaybackListener
  private lazy var session = AudioSession { [weak self] in self?.release(notifyStopped: true) }
  private(set) var player: AVAudioPlayer?
  private var timeout: DispatchWorkItem?
  private var fadeIn: Timer?

  init(assetPath: @escaping (String, String?) -> String?, listener: PlaybackListener) {
    self.assetPath = assetPath
    self.listener = listener
    super.init()
  }

  // Without @MainActor, Swift runs this method on a background thread. The method then races with
  // stop() and the delegate callbacks, and sends events to Flutter from the wrong thread.
  @MainActor
  func play(request: PlatformPlayRequest) async throws {
    let url = try resolve(request)
    release(notifyStopped: true, deactivateSession: false)

    let player: AVAudioPlayer
    do {
      player = try AVAudioPlayer(contentsOf: url)
    } catch {
      session.deactivate()
      throw PigeonError(code: errorUnsupportedFormat, message: error.localizedDescription, details: nil)
    }
    player.numberOfLoops = request.looping ? -1 : 0
    player.volume = request.fadeInMillis == nil ? Float(request.gain) : 0
    player.delegate = self

    do {
      try session.activate(for: request.usage)
    } catch {
      session.deactivate()
      throw PigeonError(code: errorPlaybackFailed, message: error.localizedDescription, details: nil)
    }

    guard player.play() else {
      session.deactivate()
      throw PigeonError(code: errorPlaybackFailed, message: "AVAudioPlayer could not start playback", details: nil)
    }
    self.player = player
    if let millis = request.fadeInMillis {
      startFadeIn(player, gain: request.gain, duration: TimeInterval(millis) / 1000)
    }
    if let millis = request.timeoutMillis {
      let timeout = DispatchWorkItem { [weak self] in self?.release(notifyStopped: true) }
      self.timeout = timeout
      DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(Int(millis)), execute: timeout)
    }
    listener.onStateChanged(.playing)
  }

  func stop() throws {
    release(notifyStopped: true)
  }

  func isPlaying() throws -> Bool {
    player != nil
  }

  func systemSounds(type: PlatformRingtoneType) async throws -> [PlatformSystemSound] {
    SystemSounds.all()
  }

  func dispose() {
    release(notifyStopped: false)
  }

  private func release(notifyStopped: Bool, deactivateSession shouldDeactivate: Bool = true) {
    guard let player else { return }
    self.player = nil
    cancelTimers()
    player.delegate = nil
    player.stop()
    if shouldDeactivate { session.deactivate() }
    if notifyStopped { listener.onStateChanged(.stopped) }
  }

  private func startFadeIn(_ player: AVAudioPlayer, gain: Double, duration: TimeInterval) {
    let start = ProcessInfo.processInfo.systemUptime
    let timer = Timer(timeInterval: Self.fadeInStep, repeats: true) { timer in
      let elapsed = ProcessInfo.processInfo.systemUptime - start
      player.volume = Float(Self.fadeInGain(gain, elapsed: elapsed, duration: duration))
      if elapsed >= duration { timer.invalidate() }
    }
    fadeIn = timer
    // The common modes keep the timer active while the user scrolls.
    RunLoop.main.add(timer, forMode: .common)
  }

  // The square makes the loudness rise evenly, as for PlaybackOptions.volume.
  static func fadeInGain(_ gain: Double, elapsed: TimeInterval, duration: TimeInterval) -> Double {
    guard elapsed < duration else { return gain }
    let progress = elapsed / duration
    return gain * progress * progress
  }

  private func cancelTimers() {
    timeout?.cancel()
    timeout = nil
    fadeIn?.invalidate()
    fadeIn = nil
  }

  private func resolve(_ request: PlatformPlayRequest) throws -> URL {
    switch request.sourceType {
    case .system:
      guard let type = request.ringtoneType else {
        throw PigeonError(code: errorPlaybackFailed, message: "Missing ringtone type", details: nil)
      }
      let url = SystemSounds.url(for: type, iosSound: request.iosSound)
      return try readableFile(url.path, notFound: "System sound \(url.lastPathComponent) is not available")
    case .asset:
      guard let name = request.path, let path = assetPath(name, request.packageName) else {
        throw PigeonError(code: errorSourceNotFound, message: "Asset not found: \(request.path ?? "")", details: nil)
      }
      return try readableFile(path, notFound: "Asset not found: \(name)")
    case .file:
      let path = request.path ?? ""
      return try readableFile(path, notFound: "Cannot read file \(path)")
    case .uri:
      let uri = request.path ?? ""
      guard let url = URL(string: uri), url.isFileURL else {
        throw PigeonError(
          code: errorUnavailable, message: "Only file:// URIs can play on this platform, not \(uri)", details: nil)
      }
      return try readableFile(url.path, notFound: "Cannot read file \(url.path)")
    }
  }

  private func readableFile(_ path: String, notFound message: String) throws -> URL {
    guard FileManager.default.isReadableFile(atPath: path) else {
      throw PigeonError(code: errorSourceNotFound, message: message, details: nil)
    }
    return URL(fileURLWithPath: path)
  }
}

extension RingtonePlayer: AVAudioPlayerDelegate {
  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    DispatchQueue.main.async { [weak self] in
      guard let self, player === self.player else { return }
      self.player = nil
      self.cancelTimers()
      self.session.deactivate()
      if flag {
        self.listener.onStateChanged(.completed)
      } else {
        self.listener.onError(
          PigeonError(code: errorUnsupportedFormat, message: "The audio could not be decoded", details: nil))
      }
    }
  }

  func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
    DispatchQueue.main.async { [weak self] in
      guard let self, player === self.player else { return }
      self.player = nil
      self.cancelTimers()
      self.session.deactivate()
      self.listener.onError(
        PigeonError(code: errorUnsupportedFormat, message: error?.localizedDescription, details: nil))
    }
  }
}
