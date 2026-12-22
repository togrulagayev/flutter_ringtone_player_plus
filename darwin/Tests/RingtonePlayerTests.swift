import AVFoundation
import XCTest

#if os(macOS)
  import FlutterMacOS
#endif

@testable import flutter_ringtone_player_plus

@MainActor
final class RingtonePlayerTests: XCTestCase {
  private var listener: RecordingListener!
  private var assets: [String: String] = [:]
  private var player: RingtonePlayer!

  override func setUp() async throws {
    listener = RecordingListener()
    assets = [:]
    player = RingtonePlayer(assetPath: { [unowned self] name, _ in self.assets[name] }, listener: listener)
  }

  override func tearDown() async throws {
    player.dispose()
  }

  func testPlaysAFileAndReportsCompletion() async throws {
    let completed = expectation(description: "completed")
    listener.onCompleted = { completed.fulfill() }

    try await player.play(request: fileRequest(makeWav(seconds: 0.2)))
    XCTAssertEqual(listener.states, [.playing])

    await fulfillment(of: [completed], timeout: 3)
    XCTAssertEqual(listener.states, [.playing, .completed])
  }

  func testPlayReportsEventsOnTheMainThread() async throws {
    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true))
    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true))

    XCTAssertEqual(listener.states, [.playing, .stopped, .playing])
    XCTAssertEqual(listener.statesOffMainThread, [])
  }

  func testStopReportsStopped() async throws {
    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true))
    try player.stop()

    XCTAssertEqual(listener.states, [.playing, .stopped])
  }

  func testANewSoundReplacesTheCurrentOne() async throws {
    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true))
    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true))

    XCTAssertEqual(listener.states, [.playing, .stopped, .playing])
  }

  func testPlaysAnAsset() async throws {
    assets["assets/bell.wav"] = makeWav(seconds: 1).path

    try await player.play(request: PlatformPlayRequest(
      sourceType: .asset, path: "assets/bell.wav", gain: 1, looping: false, usage: .notification))

    XCTAssertEqual(listener.states, [.playing])
  }

  func testPlaysEachSystemSound() async throws {
    for type in [PlatformRingtoneType.alarm, .notification, .ringtone] {
      try await player.play(request: PlatformPlayRequest(
        sourceType: .system, ringtoneType: type, gain: 0.1, looping: false, usage: .notification))
    }

    XCTAssertEqual(listener.states, [.playing, .stopped, .playing, .stopped, .playing])
  }

  func testMissingFileIsSourceNotFound() async {
    await assertPigeonError(errorSourceNotFound) {
      try await self.player.play(request: self.fileRequest(URL(fileURLWithPath: "/missing/sound.wav")))
    }
  }

  func testMissingAssetIsSourceNotFound() async {
    await assertPigeonError(errorSourceNotFound) {
      try await self.player.play(request: PlatformPlayRequest(
        sourceType: .asset, path: "assets/missing.wav", gain: 1, looping: false, usage: .notification))
    }
  }

  func testUndecodableFileIsUnsupportedFormat() async throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).wav")
    try Data("not audio".utf8).write(to: url)

    await assertPigeonError(errorUnsupportedFormat) {
      try await self.player.play(request: self.fileRequest(url))
    }
  }

  func testATimeoutStopsTheSound() async throws {
    let stopped = expectation(description: "stopped")
    listener.onStopped = { stopped.fulfill() }

    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true, timeoutMillis: 100))

    await fulfillment(of: [stopped], timeout: 3)
    XCTAssertEqual(listener.states, [.playing, .stopped])
    XCTAssertFalse(try player.isPlaying())
  }

  func testTheTimeoutOfAStoppedSoundDoesNotStopTheNextOne() async throws {
    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true, timeoutMillis: 100))
    try player.stop()
    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true))

    try await Task.sleep(nanoseconds: 300_000_000)

    XCTAssertEqual(listener.states, [.playing, .stopped, .playing])
    XCTAssertTrue(try player.isPlaying())
  }

  func testAFadeInRaisesTheVolumeFromSilence() async throws {
    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true, fadeInMillis: 400))
    let audioPlayer = try XCTUnwrap(player.player)
    XCTAssertEqual(audioPlayer.volume, 0)

    try await Task.sleep(nanoseconds: 1_000_000_000)

    XCTAssertEqual(audioPlayer.volume, 1)
  }

  func testAStoppedSoundDoesNotChangeItsVolume() async throws {
    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true, fadeInMillis: 200))
    let audioPlayer = try XCTUnwrap(player.player)
    try player.stop()
    let volume = audioPlayer.volume

    try await Task.sleep(nanoseconds: 400_000_000)

    XCTAssertEqual(audioPlayer.volume, volume)
  }

  func testTheFadeInGainRisesToTheGain() {
    XCTAssertEqual(RingtonePlayer.fadeInGain(0.8, elapsed: 0, duration: 2), 0)
    XCTAssertEqual(RingtonePlayer.fadeInGain(0.8, elapsed: 1, duration: 2), 0.2, accuracy: 0.0001)
    XCTAssertEqual(RingtonePlayer.fadeInGain(0.8, elapsed: 2, duration: 2), 0.8)
    XCTAssertEqual(RingtonePlayer.fadeInGain(0.8, elapsed: 3, duration: 2), 0.8)
  }

  func testIsPlayingFollowsThePlayback() async throws {
    let completed = expectation(description: "completed")
    listener.onCompleted = { completed.fulfill() }
    XCTAssertFalse(try player.isPlaying())

    try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true))
    XCTAssertTrue(try player.isPlaying())

    try player.stop()
    XCTAssertFalse(try player.isPlaying())

    try await player.play(request: fileRequest(makeWav(seconds: 0.2)))
    await fulfillment(of: [completed], timeout: 3)
    XCTAssertFalse(try player.isPlaying())
  }

  func testPlaysAFileURI() async throws {
    let url = makeWav(seconds: 1)

    try await player.play(request: PlatformPlayRequest(
      sourceType: .uri, path: url.absoluteString, gain: 1, looping: false, usage: .notification))

    XCTAssertEqual(listener.states, [.playing])
  }

  func testAMissingFileURIIsSourceNotFound() async {
    await assertPigeonError(errorSourceNotFound) {
      try await self.player.play(request: PlatformPlayRequest(
        sourceType: .uri, path: "file:///missing/sound.wav", gain: 1, looping: false, usage: .notification))
    }
  }

  func testAURIThatIsNotAFileIsUnavailable() async {
    for uri in ["content://media/internal/audio/media/7", "https://example.com/bell.mp3"] {
      await assertPigeonError(errorUnavailable) {
        try await self.player.play(request: PlatformPlayRequest(
          sourceType: .uri, path: uri, gain: 1, looping: false, usage: .notification))
      }
    }
  }

  #if os(iOS)
    func testEveryIosSystemSoundFileExists() {
      for sound in PlatformIosSound.allCases {
        let url = SystemSounds.url(for: sound)
        XCTAssertTrue(FileManager.default.isReadableFile(atPath: url.path), "\(sound) is missing at \(url.path)")
      }
    }

    func testPlaysAChosenIosSound() async throws {
      try await player.play(request: PlatformPlayRequest(
        sourceType: .system, ringtoneType: .notification, iosSound: .glass, gain: 0.1, looping: false,
        usage: .notification))

      XCTAssertEqual(listener.states, [.playing])
    }

    func testSystemSoundsListsEveryBuiltInSound() async throws {
      let sounds = try await player.systemSounds(type: .alarm)

      XCTAssertEqual(sounds.map(\.iosSound), PlatformIosSound.allCases.map { Optional($0) })
      XCTAssertEqual(sounds.first?.title, "New Mail")
      XCTAssertEqual(sounds.first(where: { $0.iosSound == .triTone })?.title, "Tri-tone")
      XCTAssertTrue(sounds.allSatisfy { $0.uri == nil })
    }

    func testAnInterruptionStopsTheSound() async throws {
      try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true))

      postSessionNotification(
        AVAudioSession.interruptionNotification,
        userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.began.rawValue])
      await drainMainQueue()

      XCTAssertEqual(listener.states, [.playing, .stopped])
    }

    func testTheEndOfAnInterruptionChangesNothing() async throws {
      try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true))

      postSessionNotification(
        AVAudioSession.interruptionNotification,
        userInfo: [AVAudioSessionInterruptionTypeKey: AVAudioSession.InterruptionType.ended.rawValue])
      await drainMainQueue()

      XCTAssertEqual(listener.states, [.playing])
    }

    func testAMediaServicesResetStopsTheSound() async throws {
      try await player.play(request: fileRequest(makeWav(seconds: 1), looping: true))

      postSessionNotification(AVAudioSession.mediaServicesWereResetNotification)
      await drainMainQueue()

      XCTAssertEqual(listener.states, [.playing, .stopped])
    }

    func testSessionConfigurationForEachUsage() {
      XCTAssertEqual(AudioSession.configuration(for: .alarm).category, .playback)
      XCTAssertEqual(AudioSession.configuration(for: .media).category, .playback)
      XCTAssertEqual(AudioSession.configuration(for: .ringtone).category, .soloAmbient)
      XCTAssertEqual(AudioSession.configuration(for: .notification).category, .ambient)
    }

    private func postSessionNotification(_ name: Notification.Name, userInfo: [AnyHashable: Any]? = nil) {
      NotificationCenter.default.post(name: name, object: AVAudioSession.sharedInstance(), userInfo: userInfo)
    }

    private func drainMainQueue() async {
      await withCheckedContinuation { continuation in
        DispatchQueue.main.async { continuation.resume() }
      }
    }
  #elseif os(macOS)
    func testEveryDefaultSoundExists() {
      for type in [PlatformRingtoneType.alarm, .notification, .ringtone] {
        let url = SystemSounds.url(for: type, iosSound: nil)
        XCTAssertTrue(FileManager.default.isReadableFile(atPath: url.path), "\(type) is missing at \(url.path)")
      }
    }

    func testTheNotificationSoundIsTheAlertSoundOfTheUser() throws {
      let suite = "RingtonePlayerTests"
      let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
      defer { defaults.removePersistentDomain(forName: suite) }

      defaults.set("/System/Library/Sounds/Ping.aiff", forKey: "com.apple.sound.beep.sound")
      XCTAssertEqual(SystemSounds.alertSound(in: defaults)?.path, "/System/Library/Sounds/Ping.aiff")

      defaults.set("/missing/sound.aiff", forKey: "com.apple.sound.beep.sound")
      XCTAssertNil(SystemSounds.alertSound(in: defaults))
    }

    func testSystemSoundsListsTheAlertSoundsAsFileURIs() async throws {
      let sounds = try await player.systemSounds(type: .alarm)

      XCTAssertEqual(sounds.map(\.title), sounds.map(\.title).sorted())
      XCTAssertTrue(sounds.allSatisfy { $0.iosSound == nil })
      let glass = try XCTUnwrap(sounds.first { $0.title == "Glass" })
      XCTAssertEqual(glass.uri, "file:///System/Library/Sounds/Glass.aiff")

      try await player.play(request: PlatformPlayRequest(
        sourceType: .uri, path: glass.uri, gain: 0.1, looping: false, usage: .notification))
      XCTAssertEqual(listener.states, [.playing])
    }

    func testTheEngineReleasesThePluginWhenItEnds() {
      let name = "FlutterRingtonePlayerPlusPlugin"
      weak var plugin: NSObject?
      autoreleasepool {
        let engine = FlutterEngine(name: "test", project: nil, allowHeadlessExecution: true)
        FlutterRingtonePlayerPlusPlugin.register(with: engine.registrar(forPlugin: name))
        plugin = engine.valuePublished(byPlugin: name)
        XCTAssertTrue(plugin is FlutterRingtonePlayerPlusPlugin)
      }

      XCTAssertNil(plugin)
    }
  #endif

  private func fileRequest(
    _ url: URL, looping: Bool = false, timeoutMillis: Int64? = nil, fadeInMillis: Int64? = nil
  ) -> PlatformPlayRequest {
    PlatformPlayRequest(
      sourceType: .file, path: url.path, gain: 1, looping: looping, usage: .notification,
      timeoutMillis: timeoutMillis, fadeInMillis: fadeInMillis)
  }

  private func assertPigeonError(
    _ code: String, file: StaticString = #filePath, line: UInt = #line,
    _ block: () async throws -> Void
  ) async {
    do {
      try await block()
      XCTFail("Expected a PigeonError with code \(code)", file: file, line: line)
    } catch let error as PigeonError {
      XCTAssertEqual(error.code, code, file: file, line: line)
    } catch {
      XCTFail("Unexpected error \(error)", file: file, line: line)
    }
  }
}

@MainActor
final class SharedPlayerTests: XCTestCase {
  private let shared = SharedPlayer()
  private let ui = RecordingListener()
  private let background = RecordingListener()

  override func tearDown() async throws {
    shared.detach(listener: ui)
    shared.detach(listener: background)
  }

  func testEnginesShareOnePlayer() {
    let first = shared.attach(listener: ui) { _, _ in nil }
    let second = shared.attach(listener: background) { _, _ in nil }

    XCTAssertTrue(first === second)
  }

  func testEveryEngineGetsTheEvents() async throws {
    let player = shared.attach(listener: ui) { _, _ in nil }
    _ = shared.attach(listener: background) { _, _ in nil }

    try await player.play(request: loopingRequest())
    try player.stop()

    XCTAssertEqual(ui.states, [.playing, .stopped])
    XCTAssertEqual(background.states, [.playing, .stopped])
  }

  func testTheSoundPlaysUntilTheLastEngineDetaches() async throws {
    let player = shared.attach(listener: background) { _, _ in nil }
    _ = shared.attach(listener: ui) { _, _ in nil }
    try await player.play(request: loopingRequest())

    shared.detach(listener: background)
    XCTAssertTrue(try player.isPlaying())
    XCTAssertEqual(ui.states, [.playing])

    shared.detach(listener: ui)
    XCTAssertFalse(try player.isPlaying())
    XCTAssertEqual(ui.states, [.playing])
  }

  func testAssetsResolveThroughAnEngineThatIsStillAttached() async throws {
    let asset = makeWav(seconds: 1).path
    let player = shared.attach(listener: background) { _, _ in nil }
    _ = shared.attach(listener: ui) { name, _ in name == "assets/bell.wav" ? asset : nil }
    shared.detach(listener: background)

    try await player.play(request: PlatformPlayRequest(
      sourceType: .asset, path: "assets/bell.wav", gain: 1, looping: false, usage: .notification))

    XCTAssertEqual(ui.states, [.playing])
  }

  func testAnEngineAfterTheLastOneDetachedGetsANewPlayer() {
    let first = shared.attach(listener: ui) { _, _ in nil }
    shared.detach(listener: ui)

    let second = shared.attach(listener: ui) { _, _ in nil }

    XCTAssertFalse(first === second)
  }

  private func loopingRequest() -> PlatformPlayRequest {
    PlatformPlayRequest(
      sourceType: .file, path: makeWav(seconds: 1).path, gain: 1, looping: true, usage: .notification)
  }
}

private final class RecordingListener: PlaybackListener {
  var states: [PlatformPlaybackState] = []
  var statesOffMainThread: [PlatformPlaybackState] = []
  var errors: [PigeonError] = []
  var onCompleted: (() -> Void)?
  var onStopped: (() -> Void)?

  func onStateChanged(_ state: PlatformPlaybackState) {
    states.append(state)
    if !Thread.isMainThread { statesOffMainThread.append(state) }
    if state == .completed { onCompleted?() }
    if state == .stopped { onStopped?() }
  }

  func onError(_ error: PigeonError) {
    errors.append(error)
  }
}

private func makeWav(seconds: Double, sampleRate: UInt32 = 8_000) -> URL {
  let sampleCount = UInt32(Double(sampleRate) * seconds)
  var data = Data()
  func append<T: FixedWidthInteger>(_ value: T) {
    withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
  }
  data.append(contentsOf: Array("RIFF".utf8))
  append(UInt32(36 + sampleCount * 2))
  data.append(contentsOf: Array("WAVEfmt ".utf8))
  append(UInt32(16))
  append(UInt16(1))
  append(UInt16(1))
  append(sampleRate)
  append(sampleRate * 2)
  append(UInt16(2))
  append(UInt16(16))
  data.append(contentsOf: Array("data".utf8))
  append(sampleCount * 2)
  data.append(Data(count: Int(sampleCount) * 2))

  let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).wav")
  try! data.write(to: url)
  return url
}
