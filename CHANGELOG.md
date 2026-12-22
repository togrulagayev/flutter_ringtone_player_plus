## Unreleased

- Web support, also for WebAssembly builds. Web plays assets and `https://`,
  `http://`, `blob:` and `data:` URIs. Browsers have no system sounds.
- macOS support, for macOS 10.15 or later. A notification plays the alert sound
  that the user picked in System Settings, and `systemSounds` lists the system
  alert sounds.
- `PlaybackOptions.fadeIn` raises the volume from silence to `volume` in the
  given time.

## 1.1.0

- `RingtoneSource.uri` plays a sound from a URI, such as a `content://` URI
  from the Android ringtone picker. iOS plays only `file://` URIs.
- `RingtonePlayer.systemSounds` lists the sounds of the device for a
  `RingtoneType`. Each `SystemSoundInfo` has a title and a source to play.
- `PlaybackOptions.timeout` stops a sound after the given time.
- `RingtonePlayer.isPlaying` returns `true` while a sound plays.
- All Flutter engines of an app now use one player. The UI can stop a sound
  that a background isolate or a background engine started. Before, each
  engine had its own player.
- The package needs Flutter 3.44 and Dart 3.12 or later.
- Platform channels are generated with Pigeon 30.

## 1.0.1

- iOS: `play()` now runs on the main thread. Before, it changed the player
  state and sent playback events to Flutter from a background thread.
- Android: the plugin manifest no longer sets `package`. Gradle sets the
  namespace.

## 1.0.0

First release: a maintained rewrite of `flutter_ringtone_player`.

- `RingtonePlayer` plays the device's default alarm, notification and ringtone
  sounds, Flutter assets and audio files, with looping, a perceptual volume
  scale and a `SoundUsage` for each sound.
- `stateChanges` reports when a sound starts, completes or is stopped, and
  failures throw a `RingtoneException` with a `RingtoneErrorCode`.
- Android: built on `MediaPlayer`, with looping and volume from API 24 and
  audio focus while a sound plays.
- iOS: built on `AVAudioPlayer`, with an audio session for each `SoundUsage`,
  interruption handling, a choice of built-in sounds through `IosSystemSound`,
  Swift Package Manager support and a privacy manifest.
- `package:flutter_ringtone_player_plus/flutter_ringtone_player.dart` provides
  the API of `flutter_ringtone_player`, so migrating takes one import change.
- Requires Dart 3.11 and Flutter 3.41 or newer.
