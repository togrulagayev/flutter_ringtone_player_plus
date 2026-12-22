import Foundation

#if os(iOS)
  /// The built-in sounds of iOS. Apps cannot read the sounds that the user picked in Settings.
  enum SystemSounds {
    static let directory: URL = {
      var root = ""
      #if targetEnvironment(simulator)
        // The simulator sees the Mac's file system; iOS system files live under SIMULATOR_ROOT.
        root = ProcessInfo.processInfo.environment["SIMULATOR_ROOT"] ?? ""
      #endif
      return URL(fileURLWithPath: root + "/System/Library/Audio/UISounds")
    }()

    static func url(for type: PlatformRingtoneType, iosSound: PlatformIosSound?) -> URL {
      url(for: iosSound ?? defaultSound(for: type))
    }

    static func all() -> [PlatformSystemSound] {
      PlatformIosSound.allCases
        .filter { FileManager.default.isReadableFile(atPath: url(for: $0).path) }
        .map { PlatformSystemSound(title: title(for: $0), iosSound: $0) }
    }

    static func url(for sound: PlatformIosSound) -> URL {
      directory.appendingPathComponent(file(for: sound))
    }

    private static func defaultSound(for type: PlatformRingtoneType) -> PlatformIosSound {
      switch type {
      case .alarm: return .alarm
      case .notification: return .triTone
      case .ringtone: return .electronic
      }
    }

    private static func title(for sound: PlatformIosSound) -> String {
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

    private static func file(for sound: PlatformIosSound) -> String {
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
  }
#elseif os(macOS)
  /// The alert sounds of macOS. macOS has no public alarm sounds or ringtones.
  enum SystemSounds {
    static let directory = URL(fileURLWithPath: "/System/Library/Sounds")

    static func url(for type: PlatformRingtoneType, iosSound: PlatformIosSound?) -> URL {
      switch type {
      case .alarm: return url(for: "Sosumi")
      case .notification: return alertSound() ?? url(for: "Glass")
      case .ringtone: return url(for: "Submarine")
      }
    }

    static func all() -> [PlatformSystemSound] {
      let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
      return (files ?? [])
        .map { PlatformSystemSound(title: $0.deletingPathExtension().lastPathComponent, uri: $0.absoluteString) }
        .sorted { $0.title < $1.title }
    }

    /// The alert sound that the user picked in System Settings. Returns nil if the user did not
    /// pick one, or if the app cannot read the file, for example a custom sound outside the sandbox.
    static func alertSound(in defaults: UserDefaults = .standard) -> URL? {
      guard let path = defaults.string(forKey: "com.apple.sound.beep.sound"),
        FileManager.default.isReadableFile(atPath: path)
      else { return nil }
      return URL(fileURLWithPath: path)
    }

    private static func url(for name: String) -> URL {
      directory.appendingPathComponent("\(name).aiff")
    }
  }
#endif
