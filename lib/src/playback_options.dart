import 'package:meta/meta.dart';

import 'ringtone_player.dart';
import 'ringtone_source.dart';

/// How the system treats a sound: which volume applies to it and whether it
/// is heard in silent mode.
///
/// On macOS and web, the usage has no effect.
enum SoundUsage {
  /// An alarm. It is heard even when the device is in silent mode.
  alarm,

  /// A notification. It is silenced in silent mode.
  notification,

  /// An incoming call. It is silenced in silent mode.
  ringtone,

  /// Media playback, controlled by the media volume.
  media,
}

/// Settings for a single [RingtonePlayer.play] call.
@immutable
class PlaybackOptions {
  /// Creates playback options.
  const PlaybackOptions({
    this.volume = 1.0,
    this.looping = false,
    this.usage,
    this.timeout,
    this.fadeIn,
  });

  /// Loudness from 0.0 (silent) to 1.0 (full), relative to the device volume
  /// for [usage].
  ///
  /// The scale is perceptual rather than linear, so 0.5 sounds noticeably
  /// quieter than 1.0 instead of almost the same.
  final double volume;

  /// Whether the sound repeats until [RingtonePlayer.stop] is called.
  final bool looping;

  /// How the system treats the sound.
  ///
  /// Defaults to [SoundUsage.alarm] for [RingtoneType.alarm],
  /// [SoundUsage.ringtone] for [RingtoneType.ringtone] and
  /// [SoundUsage.notification] for everything else.
  final SoundUsage? usage;

  /// How long the sound can play before it stops, or null for no limit.
  ///
  /// When the time is over, the sound stops as if [RingtonePlayer.stop] was
  /// called. Use it to limit how long an alarm or a ringtone loops.
  final Duration? timeout;

  /// How long the volume rises from silence to [volume] after the sound
  /// starts, or null to start at [volume].
  ///
  /// If the sound is [looping], the volume rises only once, also when
  /// [fadeIn] is longer than the sound. The [timeout] includes this time.
  final Duration? fadeIn;

  /// The [SoundUsage] that applies when playing [source]: [usage] if set,
  /// otherwise the default for that source.
  SoundUsage usageFor(RingtoneSource source) =>
      usage ??
      switch (source) {
        SystemRingtoneSource(type: RingtoneType.alarm) => SoundUsage.alarm,
        SystemRingtoneSource(type: RingtoneType.ringtone) =>
          SoundUsage.ringtone,
        _ => SoundUsage.notification,
      };

  @override
  bool operator ==(Object other) =>
      other is PlaybackOptions &&
      other.volume == volume &&
      other.looping == looping &&
      other.usage == usage &&
      other.timeout == timeout &&
      other.fadeIn == fadeIn;

  @override
  int get hashCode => Object.hash(volume, looping, usage, timeout, fadeIn);

  @override
  String toString() =>
      'PlaybackOptions(volume: $volume, looping: $looping, '
      'usage: ${usage?.name}${timeout == null ? '' : ', timeout: $timeout'}'
      '${fadeIn == null ? '' : ', fadeIn: $fadeIn'})';
}
