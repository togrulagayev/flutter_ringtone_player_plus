import 'playback_options.dart';
import 'playback_state.dart';
import 'ringtone_exception.dart';
import 'ringtone_player_platform.dart';
import 'ringtone_source.dart';
import 'system_sound_info.dart';

/// Plays system sounds, Flutter assets and audio files.
///
/// One sound plays at a time: starting a new sound stops the current one.
/// Every instance controls the same underlying player, also in other isolates
/// and Flutter engines of the app. For example, the UI can stop a sound that a
/// background isolate started.
///
/// While a sound plays, audio from other apps pauses, except for
/// notification sounds, which play over it. If another app takes over audio
/// playback for good, the sound stops. On macOS and web, a sound plays together
/// with the audio from other apps.
///
/// Browsers block sounds until the user interacts with the page. Until then,
/// [play] throws a [RingtoneException] with
/// [RingtoneErrorCode.playbackFailed].
class RingtonePlayer {
  /// Creates a player.
  const RingtonePlayer();

  static RingtonePlayerPlatform get _platform =>
      RingtonePlayerPlatform.instance;

  /// Plays [source] with the given [options].
  ///
  /// Completes once playback has started. Throws a [RingtoneException] if the
  /// sound cannot be played, a [RangeError] if [PlaybackOptions.volume] is
  /// outside 0.0 to 1.0, and an [ArgumentError] if [PlaybackOptions.timeout]
  /// or [PlaybackOptions.fadeIn] is not positive.
  Future<void> play(
    RingtoneSource source, {
    PlaybackOptions options = const PlaybackOptions(),
  }) async {
    final volume = options.volume;
    if (!(volume >= 0 && volume <= 1)) {
      throw RangeError.range(volume, 0, 1, 'volume');
    }
    _checkPositive(options.timeout, 'timeout');
    _checkPositive(options.fadeIn, 'fadeIn');
    await _platform.play(source, options);
  }

  static void _checkPositive(Duration? duration, String name) {
    if (duration != null && duration <= Duration.zero) {
      throw ArgumentError.value(duration, name, 'Must be positive');
    }
  }

  /// Plays the default alarm sound, repeating until [stop] is called unless
  /// [looping] is false.
  Future<void> playAlarm({double volume = 1.0, bool looping = true}) => play(
    const RingtoneSource.system(RingtoneType.alarm),
    options: PlaybackOptions(volume: volume, looping: looping),
  );

  /// Plays the default notification sound once.
  Future<void> playNotification({double volume = 1.0}) => play(
    const RingtoneSource.system(RingtoneType.notification),
    options: PlaybackOptions(volume: volume),
  );

  /// Plays the default ringtone, repeating until [stop] is called unless
  /// [looping] is false.
  Future<void> playRingtone({double volume = 1.0, bool looping = true}) => play(
    const RingtoneSource.system(RingtoneType.ringtone),
    options: PlaybackOptions(volume: volume, looping: looping),
  );

  /// Stops the sound that is playing. Does nothing if nothing is playing.
  Future<void> stop() => _platform.stop();

  /// Whether a sound is playing, including a sound that another isolate
  /// started.
  Future<bool> isPlaying() => _platform.isPlaying();

  /// The sounds that the device offers for [type], in the order that the
  /// device lists them.
  ///
  /// On Android, these are the alarm, notification or ringtone sounds that
  /// the user can pick in Settings. iOS does not expose those sounds, so the
  /// list holds the built-in sounds of [IosSystemSound] for every [type]. On
  /// macOS, the list holds the system alert sounds for every [type]. On web, the
  /// list is empty.
  Future<List<SystemSoundInfo>> systemSounds(RingtoneType type) =>
      _platform.systemSounds(type);

  /// Events for sounds started by any [RingtonePlayer].
  ///
  /// Errors that happen after playback started arrive as
  /// [RingtoneException]s on this stream.
  Stream<PlaybackState> get stateChanges => _platform.stateChanges;
}
