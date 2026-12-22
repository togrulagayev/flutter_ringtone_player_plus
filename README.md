# flutter_ringtone_player_plus

[![pub package](https://img.shields.io/pub/v/flutter_ringtone_player_plus.svg)](https://pub.dev/packages/flutter_ringtone_player_plus)
[![pub points](https://img.shields.io/pub/points/flutter_ringtone_player_plus)](https://pub.dev/packages/flutter_ringtone_player_plus/score)
[![CI](https://github.com/togrulagayev/flutter_ringtone_player_plus/actions/workflows/ci.yml/badge.svg)](https://github.com/togrulagayev/flutter_ringtone_player_plus/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Play system ringtones, alarms, notification sounds and custom audio on Android,
iOS, macOS and web, with looping, volume and playback state.

![Ringtones, alarms and your own sounds in Flutter apps for Android, iOS, macOS and web](doc/cover.png)

## Features

- The device's default alarm, notification and ringtone sounds
- A list of the sounds on the device, for a sound picker in your app
- Flutter assets, audio files and URIs, such as a `content://` URI from the
  Android ringtone picker
- Looping, a time limit, a fade-in, a volume scale that matches how loud sounds
  are perceived, and alarm, notification, ringtone or media audio
- One player for all isolates and Flutter engines of the app, so the UI can
  stop a sound that a background task started
- Playback events, `isPlaying()` and typed errors
- Audio focus on Android, audio session and interruption handling on iOS
- The API of `flutter_ringtone_player`, so migrating takes one import change

## Platform support

|  | Android | iOS | macOS | Web |
| --- | --- | --- | --- | --- |
| Minimum version | 7.0 (API 24) | 15.0 | 10.15 | – |
| Default sounds | The user's chosen sounds | Built-in sounds | The user's alert sound, built-in sounds | – |
| Sound list | Alarms, notifications and ringtones of the device | Built-in sounds | Alert sounds | Empty |
| Assets | ✓ | ✓ | ✓ | ✓ |
| Files | ✓ | ✓ | ✓ | – |
| URIs | `content://`, `android.resource://`, `file://` | `file://` | `file://` | `https://`, `http://`, `blob:`, `data:` |
| Looping, volume, fade-in, time limit and stop | ✓ | ✓ | ✓ | ✓ |
| Playback events and `isPlaying()` | ✓ | ✓ | ✓ | ✓ |
| `SoundUsage` | ✓ | ✓ | No effect | No effect |
| Swift Package Manager | – | ✓ | ✓ | – |

The package needs Flutter 3.44 or later. Web apps can use WebAssembly.

## Usage

```dart
import 'package:flutter_ringtone_player_plus/flutter_ringtone_player_plus.dart';

const player = RingtonePlayer();

await player.playAlarm();
await player.playNotification(volume: 0.5);
await player.stop();
```

Play your own sound from an asset or a file, with the same options:

```dart
await player.play(
  const RingtoneSource.asset('assets/sounds/bell.mp3'),
  options: const PlaybackOptions(
    volume: 0.6,
    looping: true,
    usage: SoundUsage.alarm,
  ),
);
```

Let the user pick a sound of the device. Raise its volume for 5 seconds, and
stop it after 30 seconds:

```dart
final sounds = await player.systemSounds(RingtoneType.alarm);
// Show sounds[i].title in your picker, then play the chosen one.
await player.play(
  sounds.first.source,
  options: const PlaybackOptions(
    looping: true,
    fadeIn: Duration(seconds: 5),
    timeout: Duration(seconds: 30),
  ),
);
```

Listen for playback events, and catch errors when a sound cannot be played:

```dart
player.stateChanges.listen((state) {
  // PlaybackState.playing, completed or stopped
});

try {
  await player.play(RingtoneSource.file(path));
} on RingtoneException catch (error) {
  // error.code is a RingtoneErrorCode, such as sourceNotFound
}
```

All `RingtonePlayer` instances control the same sound, also in other isolates
and Flutter engines of the app. For example, a background message handler can
start a ringtone, and the UI can stop it:

```dart
if (await player.isPlaying()) {
  await player.stop();
}
```

Every isolate that listens to `stateChanges` gets the events of that sound.

## Platform notes

**Android.** Default sounds are the ones the user picked in Settings. If one is
not set, another sound available on the device is played. While a sound plays,
the player holds audio focus: other apps lower their volume for notification
sounds and pause for everything else.

**iOS.** Apps cannot access the user's ringtone or alarm, so default sounds are
built-in system sounds, and `systemSounds()` lists these built-in sounds. A
`RingtoneSource.uri` must be a `file://` URI; other URIs throw a
`RingtoneException` with `RingtoneErrorCode.unavailable`. Pick another
built-in sound with `iosSound`:

```dart
await player.play(
  const RingtoneSource.system(
    RingtoneType.notification,
    iosSound: IosSystemSound.glass,
  ),
);
```

Alarm and media sounds play even when the device is set to silent;
notification sounds and ringtones follow the silent switch. A phone call or
another audio interruption stops the sound. To keep a sound playing while your
app is in the background, add `audio` to `UIBackgroundModes` in `Info.plist`.

**macOS.** The default notification sound is the alert sound that the user
picked in System Settings. macOS has no default alarm or ringtone, so these
types play the built-in alert sounds Sosumi and Submarine. `iosSound` and
`SoundUsage` have no effect, and other apps continue to play their audio. A
sandboxed app can play only the files that it has permission to read.

**Web.** Browsers have no system sounds, so `RingtoneSource.system`,
`playAlarm()`, `playNotification()` and `playRingtone()` throw a
`RingtoneException` with `RingtoneErrorCode.unavailable`. Play an asset or a URI
instead:

```dart
await player.play(
  kIsWeb
      ? const RingtoneSource.asset('assets/sounds/alarm.mp3')
      : const RingtoneSource.system(RingtoneType.alarm),
);
```

Browsers block sounds until the user interacts with the page. Play the first
sound after a user action, such as a tap. Before that, `play` throws a
`RingtoneException` with `RingtoneErrorCode.playbackFailed`. Some browsers, such
as Safari on iOS, do not let a page change the volume, so `volume` and `fadeIn`
can have no effect there.

## Testing

Replace the player with a fake in your widget tests through the platform
interface:

```dart
import 'package:flutter_ringtone_player_plus/flutter_ringtone_player_plus.dart';
import 'package:flutter_ringtone_player_plus/platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class FakeRingtonePlayer extends RingtonePlayerPlatform
    with MockPlatformInterfaceMixin {
  final played = <RingtoneSource>[];

  @override
  Future<void> play(RingtoneSource source, PlaybackOptions options) async =>
      played.add(source);

  @override
  Future<void> stop() async {}

  @override
  Stream<PlaybackState> get stateChanges => const Stream.empty();
}

void main() {
  setUp(() => RingtonePlayerPlatform.instance = FakeRingtonePlayer());
}
```

## Migrating from flutter_ringtone_player

Replace the dependency and the import. The rest of your code keeps working:

```yaml
dependencies:
  flutter_ringtone_player_plus: ^1.0.0
```

```dart
// Before
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';

// After
import 'package:flutter_ringtone_player_plus/flutter_ringtone_player.dart';
```

What changes in behavior:

- Failures throw a `RingtoneException` instead of being silently ignored.
- `stop()`, looping and volume also work on iOS.
- `fromFile` needs an absolute path or a `file://` URI.
- `IosSounds.voicemail` and custom `IosSound` IDs play the default iOS sound
  for the call, because current iOS versions no longer ship those sounds.

For new code, the main API maps like this:

| flutter_ringtone_player | flutter_ringtone_player_plus |
| --- | --- |
| `FlutterRingtonePlayer().playAlarm()` | `RingtonePlayer().playAlarm()` |
| `play(fromAsset: 'a.mp3')` | `play(RingtoneSource.asset('a.mp3'))` |
| `play(fromFile: path)` | `play(RingtoneSource.file(path))` |
| `play(android: AndroidSounds.notification, ios: IosSounds.glass)` | `play(RingtoneSource.system(RingtoneType.notification, iosSound: IosSystemSound.glass))` |
| `volume: 0.5` (linear) | `PlaybackOptions(volume: 0.5)` (perceptual) |
| `asAlarm: true` | `PlaybackOptions(usage: SoundUsage.alarm)` |

## Why this package

[`flutter_ringtone_player`](https://pub.dev/packages/flutter_ringtone_player)
is a popular package for playing system sounds, but its last release was in
February 2025. Fixes merged after that were never published, and issues such as
Android API 36 support are still open.

`flutter_ringtone_player_plus` is a maintained rewrite: Kotlin and Swift
instead of Java and Objective-C, a type-safe platform channel, tests on every
layer, and a migration path from the original API.

## What's fixed

Problems in `flutter_ringtone_player` 4.0.0+4 that this package fixes:

| Problem in the original | Upstream issue |
| --- | --- |
| `play(fromFile: ...)` on its own throws *"Please specify the sound source"* | [#70](https://github.com/inway/flutter_ringtone_player/issues/70) |
| Platform calls are not awaited, so native errors are silently lost | – |
| Plain strings are thrown instead of typed exceptions | – |
| No way to know whether a sound is playing or has finished | [#74](https://github.com/inway/flutter_ringtone_player/issues/74) |
| A sound that a background isolate or engine started cannot be stopped from the UI | [#71](https://github.com/inway/flutter_ringtone_player/issues/71) |
| Volume uses a linear scale, so most values sound the same | [#93](https://github.com/inway/flutter_ringtone_player/issues/93) |
| **Android:** outdated build configuration, no API 36 support | [#98](https://github.com/inway/flutter_ringtone_player/issues/98) |
| **Android:** the player can become `null` after an activity change (e.g. NFC reading) | [#100](https://github.com/inway/flutter_ringtone_player/issues/100) |
| **Android:** an unknown sound type replies twice to the channel and can crash the app | – |
| **Android:** `file://` URIs never resolve | – |
| **Android:** looping and volume are ignored below Android 9 | – |
| **Android:** playback is not released when the engine detaches | – |
| **iOS:** looping is not supported | [#89](https://github.com/inway/flutter_ringtone_player/issues/89) |
| **iOS:** `stop()` does not stop system sounds, and sounds are capped at 30 seconds | – |
| **iOS:** `fromFile` paths are looked up as Flutter assets | – |
| **iOS:** no Swift Package Manager support | – |

## Author

Toghrul Aghayev, digital product engineer:
[togrulagayev.com](https://togrulagayev.com)

## Credits

Based on the ideas and API of
[flutter_ringtone_player](https://github.com/inway/flutter_ringtone_player)
by InWay.pro, released under the MIT license.

## License

[MIT](LICENSE)
