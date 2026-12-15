import 'package:meta/meta.dart';

import 'ringtone_player.dart';
import 'ringtone_source.dart';

/// A sound that the device offers for a [RingtoneType], as listed by
/// [RingtonePlayer.systemSounds].
@immutable
final class SystemSoundInfo {
  /// Creates a sound with a [title] and the [source] that plays it.
  const SystemSoundInfo({required this.title, required this.source});

  /// The name of the sound, as the device shows it to the user.
  final String title;

  /// The source that plays the sound with [RingtonePlayer.play].
  final RingtoneSource source;

  @override
  bool operator ==(Object other) =>
      other is SystemSoundInfo &&
      other.title == title &&
      other.source == source;

  @override
  int get hashCode => Object.hash(title, source);

  @override
  String toString() => 'SystemSoundInfo($title, $source)';
}
