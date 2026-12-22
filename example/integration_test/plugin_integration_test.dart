import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ringtone_player_plus/flutter_ringtone_player_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

Future<void> playInBackground(RootIsolateToken token) async {
  BackgroundIsolateBinaryMessenger.ensureInitialized(token);
  await const RingtonePlayer().play(
    const RingtoneSource.asset('assets/sounds/chime.wav'),
    options: const PlaybackOptions(looping: true),
  );
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  // On a simulator, the iOS engine turns on semantics when the view appears.
  // If this occurs during a test, the test fails with an active
  // SemanticsHandle. These tests do not use semantics.
  binding.platformDispatcher.semanticsEnabledTestValue = false;

  const player = RingtonePlayer();
  const chime = RingtoneSource.asset('assets/sounds/chime.wav');
  late List<PlaybackState> states;
  late StreamSubscription<PlaybackState> subscription;

  setUp(() {
    states = [];
    subscription = player.stateChanges.listen(states.add);
  });

  tearDown(() async {
    await player.stop();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await subscription.cancel();
  });

  Future<void> waitForStates(List<PlaybackState> expected) async {
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (states.length < expected.length) {
      if (DateTime.now().isAfter(deadline)) break;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    expect(states, expected);
  }

  testWidgets('plays each default system sound', (_) async {
    for (final type in RingtoneType.values) {
      await player.play(
        RingtoneSource.system(type),
        options: const PlaybackOptions(volume: 0.2, looping: true),
      );
    }

    await waitForStates([
      PlaybackState.playing,
      PlaybackState.stopped,
      PlaybackState.playing,
      PlaybackState.stopped,
      PlaybackState.playing,
    ]);
  });

  testWidgets('plays an asset to the end', (_) async {
    await player.play(chime);

    await waitForStates([PlaybackState.playing, PlaybackState.completed]);
  });

  testWidgets('plays a FLAC asset', (_) async {
    await player.play(const RingtoneSource.asset('assets/sounds/chime.flac'));

    await waitForStates([PlaybackState.playing, PlaybackState.completed]);
  });

  testWidgets('plays a file from the device', (_) async {
    final directory = await getTemporaryDirectory();
    // On macOS, this directory does not exist before the first use.
    await directory.create(recursive: true);
    final file = File('${directory.path}/chime.wav');
    final data = await rootBundle.load('assets/sounds/chime.wav');
    await file.writeAsBytes(data.buffer.asUint8List(), flush: true);

    await player.play(RingtoneSource.file(file.uri.toString()));

    await waitForStates([PlaybackState.playing, PlaybackState.completed]);
  });

  testWidgets('plays a file URI', (_) async {
    final directory = await getTemporaryDirectory();
    await directory.create(recursive: true);
    final file = File('${directory.path}/chime-uri.wav');
    final data = await rootBundle.load('assets/sounds/chime.wav');
    await file.writeAsBytes(data.buffer.asUint8List(), flush: true);

    await player.play(RingtoneSource.uri(file.uri));

    await waitForStates([PlaybackState.playing, PlaybackState.completed]);
  });

  testWidgets('plays a sound from the system sound list', (_) async {
    final sounds = await player.systemSounds(RingtoneType.notification);
    expect(sounds, isNotEmpty);
    expect(sounds.map((sound) => sound.title), everyElement(isNotEmpty));

    await player.play(
      sounds.first.source,
      options: const PlaybackOptions(volume: 0.2, looping: true),
    );

    await waitForStates([PlaybackState.playing]);
  });

  testWidgets('stops at the end of the timeout', (_) async {
    await player.play(
      chime,
      options: const PlaybackOptions(
        looping: true,
        timeout: Duration(milliseconds: 1500),
      ),
    );
    expect(await player.isPlaying(), isTrue);

    await waitForStates([PlaybackState.playing, PlaybackState.stopped]);
    expect(await player.isPlaying(), isFalse);
  });

  testWidgets('plays a sound with a fade-in', (_) async {
    await player.play(
      chime,
      options: const PlaybackOptions(
        looping: true,
        fadeIn: Duration(milliseconds: 500),
        timeout: Duration(milliseconds: 1500),
      ),
    );

    await waitForStates([PlaybackState.playing, PlaybackState.stopped]);
  });

  testWidgets('isPlaying follows the playback', (_) async {
    expect(await player.isPlaying(), isFalse);

    await player.play(chime, options: const PlaybackOptions(looping: true));
    expect(await player.isPlaying(), isTrue);

    await player.stop();
    expect(await player.isPlaying(), isFalse);
  });

  testWidgets('stops a sound that a background isolate started', (_) async {
    await compute(playInBackground, RootIsolateToken.instance!);
    expect(await player.isPlaying(), isTrue);

    await player.stop();

    await waitForStates([PlaybackState.playing, PlaybackState.stopped]);
  });

  testWidgets('loops until stopped', (_) async {
    await player.play(chime, options: const PlaybackOptions(looping: true));
    await Future<void>.delayed(const Duration(milliseconds: 2500));
    expect(states, [PlaybackState.playing]);

    await player.stop();

    await waitForStates([PlaybackState.playing, PlaybackState.stopped]);
  });

  testWidgets('a new sound replaces the current one', (_) async {
    await player.play(chime, options: const PlaybackOptions(looping: true));
    await player.play(chime);

    await waitForStates([
      PlaybackState.playing,
      PlaybackState.stopped,
      PlaybackState.playing,
      PlaybackState.completed,
    ]);
  });

  testWidgets('reports a missing asset', (_) async {
    await expectLater(
      player.play(const RingtoneSource.asset('assets/sounds/missing.wav')),
      throwsA(
        isA<RingtoneException>().having(
          (error) => error.code,
          'code',
          RingtoneErrorCode.sourceNotFound,
        ),
      ),
    );
  });

  testWidgets('reports a URI that iOS and macOS cannot play as unavailable', (
    _,
  ) async {
    await expectLater(
      player.play(
        RingtoneSource.uri(Uri.parse('content://media/internal/audio/1')),
      ),
      throwsA(
        isA<RingtoneException>().having(
          (error) => error.code,
          'code',
          RingtoneErrorCode.unavailable,
        ),
      ),
    );
  }, skip: Platform.isAndroid);

  testWidgets('reports a missing file', (_) async {
    await expectLater(
      player.play(RingtoneSource.file('/no/such/sound.wav')),
      throwsA(
        isA<RingtoneException>().having(
          (error) => error.code,
          'code',
          RingtoneErrorCode.sourceNotFound,
        ),
      ),
    );
  });
}
