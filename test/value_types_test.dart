import 'package:flutter_ringtone_player_plus/flutter_ringtone_player_plus.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sources describe themselves', () {
    expect(
      const RingtoneSource.system(RingtoneType.alarm).toString(),
      'RingtoneSource.system(alarm)',
    );
    expect(
      const RingtoneSource.system(
        RingtoneType.notification,
        iosSound: IosSystemSound.glass,
      ).toString(),
      'RingtoneSource.system(notification, iosSound: glass)',
    );
    expect(
      const RingtoneSource.asset('assets/bell.mp3').toString(),
      'RingtoneSource.asset(assets/bell.mp3)',
    );
    expect(
      const RingtoneSource.asset(
        'assets/bell.mp3',
        package: 'sounds',
      ).toString(),
      'RingtoneSource.asset(assets/bell.mp3, package: sounds)',
    );
    expect(
      RingtoneSource.file('/tmp/bell.wav').toString(),
      'RingtoneSource.file(/tmp/bell.wav)',
    );
    expect(
      RingtoneSource.uri(Uri.parse('content://media/1')).toString(),
      'RingtoneSource.uri(content://media/1)',
    );
  });

  test('equal sources have equal hash codes', () {
    expect(
      const RingtoneSource.system(RingtoneType.ringtone).hashCode,
      const RingtoneSource.system(RingtoneType.ringtone).hashCode,
    );
    expect(
      const RingtoneSource.asset('a.mp3', package: 'p').hashCode,
      const RingtoneSource.asset('a.mp3', package: 'p').hashCode,
    );
    expect(
      RingtoneSource.file('/a.mp3').hashCode,
      RingtoneSource.file('file:///a.mp3').hashCode,
    );
    expect(
      RingtoneSource.uri(Uri.parse('content://media/1')).hashCode,
      RingtoneSource.uri(Uri.parse('content://media/1')).hashCode,
    );
  });

  test('playback options compare by value', () {
    const options = PlaybackOptions(
      volume: 0.5,
      looping: true,
      usage: SoundUsage.media,
    );

    expect(
      options,
      const PlaybackOptions(
        volume: 0.5,
        looping: true,
        usage: SoundUsage.media,
      ),
    );
    expect(
      options.hashCode,
      const PlaybackOptions(
        volume: 0.5,
        looping: true,
        usage: SoundUsage.media,
      ).hashCode,
    );
    expect(options, isNot(const PlaybackOptions(volume: 0.5, looping: true)));
    expect(
      options.toString(),
      'PlaybackOptions(volume: 0.5, looping: true, usage: media)',
    );
  });

  test('playback options include the timeout', () {
    const options = PlaybackOptions(timeout: Duration(seconds: 30));

    expect(options, const PlaybackOptions(timeout: Duration(seconds: 30)));
    expect(
      options.hashCode,
      const PlaybackOptions(timeout: Duration(seconds: 30)).hashCode,
    );
    expect(options, isNot(const PlaybackOptions()));
    expect(
      options.toString(),
      'PlaybackOptions(volume: ${1.0}, looping: false, usage: null, '
      'timeout: 0:00:30.000000)',
    );
  });

  test('playback options include the fade-in', () {
    const options = PlaybackOptions(fadeIn: Duration(seconds: 3));

    expect(options, const PlaybackOptions(fadeIn: Duration(seconds: 3)));
    expect(
      options.hashCode,
      const PlaybackOptions(fadeIn: Duration(seconds: 3)).hashCode,
    );
    expect(options, isNot(const PlaybackOptions()));
    expect(
      options.toString(),
      'PlaybackOptions(volume: ${1.0}, looping: false, usage: null, '
      'fadeIn: 0:00:03.000000)',
    );
  });

  test('system sound info compares by value', () {
    final info = SystemSoundInfo(
      title: 'Argon',
      source: RingtoneSource.uri(Uri.parse('content://media/1')),
    );

    expect(
      info,
      SystemSoundInfo(
        title: 'Argon',
        source: RingtoneSource.uri(Uri.parse('content://media/1')),
      ),
    );
    expect(
      info.hashCode,
      SystemSoundInfo(
        title: 'Argon',
        source: RingtoneSource.uri(Uri.parse('content://media/1')),
      ).hashCode,
    );
    expect(info, isNot(SystemSoundInfo(title: 'Neon', source: info.source)));
    expect(
      info.toString(),
      'SystemSoundInfo(Argon, RingtoneSource.uri(content://media/1))',
    );
  });

  test('exceptions include the code and the platform message', () {
    expect(
      const RingtoneException(RingtoneErrorCode.unavailable).toString(),
      'RingtoneException(unavailable)',
    );
    expect(
      const RingtoneException(
        RingtoneErrorCode.sourceNotFound,
        'Asset not found: assets/bell.mp3',
      ).toString(),
      'RingtoneException(sourceNotFound): Asset not found: assets/bell.mp3',
    );
  });
}
