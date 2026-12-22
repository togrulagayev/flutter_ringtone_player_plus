import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/messages.g.dart',
    dartPackageName: 'flutter_ringtone_player_plus',
    kotlinOut:
        'android/src/main/kotlin/com/togrulagayev/flutter_ringtone_player_plus/Messages.g.kt',
    kotlinOptions: KotlinOptions(
      package: 'com.togrulagayev.flutter_ringtone_player_plus',
    ),
    swiftOut:
        'darwin/flutter_ringtone_player_plus/Sources/flutter_ringtone_player_plus/Messages.g.swift',
  ),
)
const String errorSourceNotFound = 'source-not-found';
const String errorUnsupportedFormat = 'unsupported-format';
const String errorPlaybackFailed = 'playback-failed';
const String errorUnavailable = 'unavailable';

enum PlatformSourceType { system, asset, file, uri }

enum PlatformRingtoneType { alarm, notification, ringtone }

enum PlatformIosSound {
  newMail,
  mailSent,
  receivedMessage,
  sentMessage,
  alarm,
  lowPower,
  triTone,
  chime,
  glass,
  horn,
  bell,
  electronic,
}

enum PlatformSoundUsage { alarm, notification, ringtone, media }

enum PlatformPlaybackState { playing, completed, stopped }

class PlatformPlayRequest {
  PlatformPlayRequest({
    required this.sourceType,
    required this.gain,
    required this.looping,
    required this.usage,
  });

  PlatformSourceType sourceType;
  PlatformRingtoneType? ringtoneType;

  /// Built-in iOS sound to play instead of the default for [ringtoneType].
  PlatformIosSound? iosSound;

  /// Asset name for [PlatformSourceType.asset], absolute file path for
  /// [PlatformSourceType.file], URI for [PlatformSourceType.uri].
  String? path;

  /// Package that owns the asset, if it is not the app itself.
  String? packageName;

  /// Linear amplitude between 0.0 and 1.0.
  double gain;
  bool looping;
  PlatformSoundUsage usage;

  /// Stops the sound after this many milliseconds. Null means no limit.
  int? timeoutMillis;

  /// Raises the volume from silence to [gain] in this many milliseconds. Null
  /// means that the sound starts at [gain].
  int? fadeInMillis;
}

class PlatformSystemSound {
  PlatformSystemSound({required this.title});

  String title;

  /// The URI of the sound on Android and macOS.
  String? uri;

  /// The built-in sound on iOS.
  PlatformIosSound? iosSound;
}

@HostApi()
abstract class RingtonePlayerHostApi {
  @async
  void play(PlatformPlayRequest request);

  void stop();

  bool isPlaying();

  @async
  List<PlatformSystemSound> systemSounds(PlatformRingtoneType type);
}

@EventChannelApi()
abstract class RingtonePlayerEventApi {
  PlatformPlaybackState playbackStates();
}
