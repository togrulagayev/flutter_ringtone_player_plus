@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_ringtone_player_plus/flutter_ringtone_player_plus.dart';
import 'package:flutter_ringtone_player_plus/flutter_ringtone_player_plus_web.dart';
import 'package:flutter_ringtone_player_plus/platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:web/web.dart' as web;

/// A silent WAV file as a data URI.
RingtoneSource wav({required int milliseconds}) {
  const sampleRate = 8000;
  final dataLength = sampleRate * milliseconds ~/ 1000 * 2;
  final bytes = BytesBuilder()
    ..add(ascii.encode('RIFF'))
    ..add(_uint32(36 + dataLength))
    ..add(ascii.encode('WAVEfmt '))
    ..add(_uint32(16))
    ..add(_uint16(1))
    ..add(_uint16(1))
    ..add(_uint32(sampleRate))
    ..add(_uint32(sampleRate * 2))
    ..add(_uint16(2))
    ..add(_uint16(16))
    ..add(ascii.encode('data'))
    ..add(_uint32(dataLength))
    ..add(Uint8List(dataLength));
  return RingtoneSource.uri(
    Uri.dataFromBytes(bytes.takeBytes(), mimeType: 'audio/wav'),
  );
}

Uint8List _uint32(int value) =>
    Uint8List(4)..buffer.asByteData().setUint32(0, value, Endian.little);

Uint8List _uint16(int value) =>
    Uint8List(2)..buffer.asByteData().setUint16(0, value, Endian.little);

Matcher throwsRingtoneException(RingtoneErrorCode code) => throwsA(
  isA<RingtoneException>().having((error) => error.code, 'code', code),
);

void main() {
  const player = RingtonePlayer();
  late List<web.HTMLMediaElement> elements;
  late List<Object> events;
  late StreamSubscription<PlaybackState> subscription;

  setUp(() {
    elements = [];
    events = [];
    // Without a user action, Chrome plays only muted video elements. A video
    // element plays audio files in the same way as an audio element.
    RingtonePlayerPlatform.instance = RingtonePlayerWeb(
      createAudio: () {
        final audio = web.HTMLVideoElement()..muted = true;
        elements.add(audio);
        return audio;
      },
    );
    subscription = player.stateChanges.listen(
      events.add,
      onError: (Object error) => events.add(error),
    );
  });

  tearDown(() async {
    await player.stop();
    await subscription.cancel();
  });

  Future<void> waitForEvents(List<Object> expected) async {
    final clock = Stopwatch()..start();
    while (events.length < expected.length && clock.elapsed.inSeconds < 5) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(events, expected);
  }

  test('registerWith sets the platform implementation', () {
    RingtonePlayerWeb.registerWith(webPluginRegistrar);

    expect(RingtonePlayerPlatform.instance, isA<RingtonePlayerWeb>());
  });

  test('plays a sound to the end', () async {
    expect(await player.isPlaying(), isFalse);

    await player.play(wav(milliseconds: 200));
    expect(await player.isPlaying(), isTrue);

    await waitForEvents([PlaybackState.playing, PlaybackState.completed]);
    expect(await player.isPlaying(), isFalse);
  });

  test('loops a sound until stop', () async {
    await player.play(
      wav(milliseconds: 100),
      options: const PlaybackOptions(looping: true),
    );
    await Future<void>.delayed(const Duration(milliseconds: 500));
    expect(await player.isPlaying(), isTrue);

    await player.stop();

    await waitForEvents([PlaybackState.playing, PlaybackState.stopped]);
    expect(await player.isPlaying(), isFalse);
    expect(elements.single.paused, isTrue);
  });

  test('a new sound replaces the current one', () async {
    await player.play(wav(milliseconds: 5000));
    await player.play(wav(milliseconds: 5000));

    await waitForEvents([
      PlaybackState.playing,
      PlaybackState.stopped,
      PlaybackState.playing,
    ]);
    expect(elements.first.paused, isTrue);
  });

  test('stop before the start sends no events', () async {
    final playing = player.play(wav(milliseconds: 5000));
    await player.stop();
    await playing;
    await Future<void>.delayed(const Duration(milliseconds: 100));

    expect(events, isEmpty);
    expect(await player.isPlaying(), isFalse);
  });

  test('uses the perceptual volume scale', () async {
    await player.play(
      wav(milliseconds: 5000),
      options: const PlaybackOptions(volume: 0.5),
    );

    expect(elements.single.volume, 0.25);
  });

  test('a fade-in raises the volume from silence', () async {
    await player.play(
      wav(milliseconds: 5000),
      options: const PlaybackOptions(
        volume: 0.5,
        fadeIn: Duration(milliseconds: 300),
      ),
    );
    expect(elements.single.volume, 0);

    await Future<void>.delayed(const Duration(milliseconds: 600));

    expect(elements.single.volume, 0.25);
  });

  test('stops at the end of the timeout', () async {
    await player.play(
      wav(milliseconds: 5000),
      options: const PlaybackOptions(timeout: Duration(milliseconds: 100)),
    );

    await waitForEvents([PlaybackState.playing, PlaybackState.stopped]);
  });

  test('the timeout of a stopped sound does not stop the next one', () async {
    await player.play(
      wav(milliseconds: 5000),
      options: const PlaybackOptions(timeout: Duration(milliseconds: 100)),
    );
    await player.play(wav(milliseconds: 5000));
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(await player.isPlaying(), isTrue);
  });

  test('stops when the browser pauses the sound', () async {
    await player.play(wav(milliseconds: 5000));

    elements.single.pause();

    await waitForEvents([PlaybackState.playing, PlaybackState.stopped]);
    expect(await player.isPlaying(), isFalse);
  });

  test('a file that is not audio is an unsupported format', () async {
    await expectLater(
      player.play(
        RingtoneSource.uri(
          Uri.dataFromString('not audio', mimeType: 'audio/wav'),
        ),
      ),
      throwsRingtoneException(RingtoneErrorCode.unsupportedFormat),
    );
    expect(events, isEmpty);
    expect(await player.isPlaying(), isFalse);
  });

  test('a missing asset or URI is not found', () async {
    for (final source in [
      const RingtoneSource.asset('assets/missing.wav'),
      RingtoneSource.uri(Uri.base.resolve('/missing/sound.wav')),
    ]) {
      await expectLater(
        player.play(source),
        throwsRingtoneException(RingtoneErrorCode.sourceNotFound),
      );
    }
  });

  test('loads assets from the asset folder of the web app', () async {
    for (final (source, path) in [
      (const RingtoneSource.asset('sounds/a.wav'), 'assets/sounds/a.wav'),
      (
        const RingtoneSource.asset('sounds/a.wav', package: 'bells'),
        'assets/packages/bells/sounds/a.wav',
      ),
    ]) {
      final playing = player.play(source);
      expect(elements.last.src, endsWith('/$path'));
      await player.stop();
      await playing;
    }
  });

  test('sources that browsers cannot play are unavailable', () async {
    await player.play(wav(milliseconds: 5000));

    for (final source in [
      const RingtoneSource.system(RingtoneType.alarm),
      RingtoneSource.file('/sounds/bell.mp3'),
      RingtoneSource.uri(Uri.parse('content://media/internal/audio/1')),
      RingtoneSource.uri(Uri.parse('file:///sounds/bell.mp3')),
    ]) {
      await expectLater(
        player.play(source),
        throwsRingtoneException(RingtoneErrorCode.unavailable),
      );
    }
    expect(await player.isPlaying(), isTrue);
  });

  test('has no system sounds', () async {
    for (final type in RingtoneType.values) {
      expect(await player.systemSounds(type), isEmpty);
    }
  });

  test('reports a sound that the browser blocks', () async {
    RingtonePlayerPlatform.instance = RingtonePlayerWeb();

    await expectLater(
      player.play(wav(milliseconds: 200)),
      throwsA(
        isA<RingtoneException>()
            .having(
              (error) => error.code,
              'code',
              RingtoneErrorCode.playbackFailed,
            )
            .having((error) => error.message, 'message', contains('user')),
      ),
    );
  });
}
