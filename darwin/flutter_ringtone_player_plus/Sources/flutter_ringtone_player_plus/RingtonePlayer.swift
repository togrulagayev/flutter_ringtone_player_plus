import AVFoundation

final class RingtonePlayer: NSObject, RingtonePlayerHostApi {
  static let systemSoundsDirectory: URL = {
    var root = ""
    #if targetEnvironment(simulator)
      // The simulator sees the Mac's file system; iOS system files live under SIMULATOR_ROOT.
      root = ProcessInfo.processInfo.environment["SIMULATOR_ROOT"] ?? ""
    #endif
    return URL(fileURLWithPath: root + "/System/Library/Audio/UISounds")
  }()

  private static let fadeInStep: TimeInterval = 0.05

  private let assetPath: (String, String?) -> String?
  private let listener: PlaybackListener
  private let session: AVAudioSession
  private(set) var player: AVAudioPlayer?
  private var timeout: DispatchWorkItem?
  private var fadeIn: Timer?

  init(
    assetPath: @escaping (String, String?) -> String?,
    listener: PlaybackListener,
    session: AVAudioSession = .sharedInstance()
  ) {
    self.assetPath = assetPath
    self.listener = listener
    self.session = session
    super.init()

    let center = NotificationCenter.default
    center.addObserver(
      self, selector: #selector(handleInterruption(_:)),
      name: AVAudioSession.interruptionNotification, object: session)
    center.addObserver(
      self, selector: #selector(handleMediaServicesReset(_:)),
      name: AVAudioSession.mediaServicesWereResetNotification, object: session)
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
      deactivateSession()
      throw PigeonError(code: errorUnsupportedFormat, message: error.localizedDescription, details: nil)
    }
    player.numberOfLoops = request.looping ? -1 : 0
    player.volume = request.fadeInMillis == nil ? Float(request.gain) : 0
    player.delegate = self

    do {
      let configuration = Self.sessionConfiguration(for: request.usage)
      try session.setCategory(configuration.category, mode: .default, options: configuration.options)
      try session.setActive(true)
    } catch {
      deactivateSession()
      throw PigeonError(code: errorPlaybackFailed, message: error.localizedDescription, details: nil)
    }

    guard player.play() else {
      deactivateSession()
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
    PlatformIosSound.allCases
      .filter { FileManager.default.isReadableFile(atPath: Self.url(for: $0).path) }
      .map { PlatformSystemSound(title: Self.title(for: $0), iosSound: $0) }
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
    if shouldDeactivate { deactivateSession() }
    if notifyStopped { listener.onStateChanged(.stopped) }
  }

  @objc private func handleInterruption(_ notification: Notification) {
    guard let rawType = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
      AVAudioSession.InterruptionType(rawValue: rawType) == .began
    else { return }
    DispatchQueue.main.async { [weak self] in self?.release(notifyStopped: true) }
  }

  @objc private func handleMediaServicesReset(_ notification: Notification) {
    DispatchQueue.main.async { [weak self] in self?.release(notifyStopped: true) }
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

  private func deactivateSession() {
    try? session.setActive(false, options: .notifyOthersOnDeactivation)
  }

  private func resolve(_ request: PlatformPlayRequest) throws -> URL {
    switch request.sourceType {
    case .system:
      guard let type = request.ringtoneType else {
        throw PigeonError(code: errorPlaybackFailed, message: "Missing ringtone type", details: nil)
      }
      let url = Self.url(for: request.iosSound ?? Self.defaultIosSound(for: type))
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
        throw PigeonError(code: errorUnavailable, message: "iOS plays only file:// URIs, not \(uri)", details: nil)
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

  static func defaultIosSound(for type: PlatformRingtoneType) -> PlatformIosSound {
    switch type {
    case .alarm: return .alarm
    case .notification: return .triTone
    case .ringtone: return .electronic
    }
  }

  static func url(for sound: PlatformIosSound) -> URL {
    systemSoundsDirectory.appendingPathComponent(soundFile(for: sound))
  }

  static func title(for sound: PlatformIosSound) -> String {
    switch sound {
    case .newMail: return "New Mail"
    case .mailSent: return "Mail Sent"
    case .receivedMessage: return "Received Message"
    case .sentMessage: return "Sent Message"
    case .alarm: return "Alarm"
    case .lowPower: return "Low Power"
    case .triTone: return "Tri-tone"
    case .chime: return "Chime"
    case .glass: return "Glass"
    case .horn: return "Horn"
    case .bell: return "Bell"
    case .electronic: return "Electronic"
    }
  }

  static func soundFile(for sound: PlatformIosSound) -> String {
    switch sound {
    case .newMail: return "new-mail.caf"
    case .mailSent: return "mail-sent.caf"
    case .receivedMessage: return "ReceivedMessage.caf"
    case .sentMessage: return "SentMessage.caf"
    case .alarm: return "alarm.caf"
    case .lowPower: return "low_power.caf"
    case .triTone: return "sms-received1.caf"
    case .chime: return "sms-received2.caf"
    case .glass: return "sms-received3.caf"
    case .horn: return "sms-received4.caf"
    case .bell: return "sms-received5.caf"
    case .electronic: return "sms-received6.caf"
    }
  }

  static func sessionConfiguration(
    for usage: PlatformSoundUsage
  ) -> (category: AVAudioSession.Category, options: AVAudioSession.CategoryOptions) {
    switch usage {
    case .alarm, .media: return (.playback, [])
    case .ringtone: return (.soloAmbient, [])
    case .notification: return (.ambient, [])
    }
  }
}

extension RingtonePlayer: AVAudioPlayerDelegate {
  func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
    DispatchQueue.main.async { [weak self] in
      guard let self, player === self.player else { return }
      self.player = nil
      self.cancelTimers()
      self.deactivateSession()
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
      self.deactivateSession()
      self.listener.onError(
        PigeonError(code: errorUnsupportedFormat, message: error?.localizedDescription, details: nil))
    }
  }
}
