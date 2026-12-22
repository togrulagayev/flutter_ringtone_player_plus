import 'dart:async';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter_web_plugins/flutter_web_plugins.dart';
import 'package:meta/meta.dart';
import 'package:web/web.dart' as web;

import '../playback_options.dart';
import '../playback_state.dart';
import '../ringtone_exception.dart';
import '../ringtone_player_platform.dart';
import '../ringtone_source.dart';
import '../system_sound_info.dart';

/// The web implementation, which plays sounds with an HTML audio element.
class RingtonePlayerWeb extends RingtonePlayerPlatform {
  /// Creates the implementation.
  ///
  /// [createAudio] replaces the audio element in tests.
  RingtonePlayerWeb({
    @visibleForTesting web.HTMLMediaElement Function()? createAudio,
  }) : _createAudio = createAudio ?? web.HTMLAudioElement.new;

  /// Makes this class the [RingtonePlayerPlatform] of a web app.
  static void registerWith(Registrar registrar) =>
      RingtonePlayerPlatform.instance = RingtonePlayerWeb();

  static const _fadeInStep = Duration(milliseconds: 50);
  static const _playableSchemes = {'https', 'http', 'blob', 'data'};

  final web.HTMLMediaElement Function() _createAudio;
  final _states = StreamController<PlaybackState>.broadcast();
  _Playback? _current;

  @override
  Stream<PlaybackState> get stateChanges => _states.stream;

  @override
  Future<bool> isPlaying() async => _current?.started ?? false;

  @override
  Future<List<SystemSoundInfo>> systemSounds(RingtoneType type) async =>
      const [];

  @override
  Future<void> play(RingtoneSource source, PlaybackOptions options) async {
    final url = _urlOf(source);
    _release();

    final gain = options.volume * options.volume;
    final audio = _createAudio()
      ..src = url
      ..loop = options.looping
      ..volume = options.fadeIn == null ? gain : 0;
    final playback = _current = _Playback(audio);
    audio
      ..onended = ((web.Event _) => _complete(playback)).toJS
      ..onpause = ((web.Event _) => _handlePause(playback)).toJS
      ..onerror = ((web.Event _) => _handleError(playback)).toJS;

    try {
      await audio.play().toDart;
    } catch (error) {
      // stop() or the next sound ended this one before it started.
      if (!identical(playback, _current)) return;
      _current = null;
      playback.dispose();
      throw await _toRingtoneException(error, url);
    }
    if (!identical(playback, _current)) return;

    playback.started = true;
    if (options.fadeIn case final duration?) {
      playback.startFadeIn(gain, duration, step: _fadeInStep);
    }
    if (options.timeout case final timeout?) {
      playback.timeout = Timer(timeout, _release);
    }
    _states.add(PlaybackState.playing);
  }

  @override
  Future<void> stop() async => _release();

  void _release() {
    final playback = _current;
    if (playback == null) return;
    _current = null;
    playback.dispose();
    if (playback.started) _states.add(PlaybackState.stopped);
  }

  void _complete(_Playback playback) {
    if (!identical(playback, _current)) return;
    _current = null;
    playback.dispose();
    _states.add(PlaybackState.completed);
  }

  /// Stops the sound when the browser pauses it, for example after the user
  /// presses a media key. The browser also sends this event at the end.
  void _handlePause(_Playback playback) {
    if (!identical(playback, _current)) return;
    if (playback.started && !playback.audio.ended) _release();
  }

  /// Reports an error after the start. Before the start, play() reports it.
  void _handleError(_Playback playback) {
    if (!identical(playback, _current) || !playback.started) return;
    final message = playback.audio.error?.message;
    _current = null;
    playback.dispose();
    _states.addError(
      RingtoneException(RingtoneErrorCode.playbackFailed, message),
    );
  }

  static String _urlOf(RingtoneSource source) => switch (source) {
    SystemRingtoneSource() => throw const RingtoneException(
      RingtoneErrorCode.unavailable,
      'Browsers have no system sounds. Play an asset or a URI.',
    ),
    FileRingtoneSource() => throw const RingtoneException(
      RingtoneErrorCode.unavailable,
      'Browsers cannot open a file path. Play an asset or a URI.',
    ),
    // Flutter stores web assets under URL-encoded names, and getAssetUrl
    // encodes the name again for the request.
    AssetRingtoneSource(:final name, :final package) =>
      ui_web.assetManager.getAssetUrl(
        Uri.encodeFull(package == null ? name : 'packages/$package/$name'),
      ),
    UriRingtoneSource(:final uri) when _playableSchemes.contains(uri.scheme) =>
      uri.toString(),
    UriRingtoneSource(:final uri) => throw RingtoneException(
      RingtoneErrorCode.unavailable,
      'Browsers cannot play ${uri.scheme}: URIs',
    ),
  };

  static Future<RingtoneException> _toRingtoneException(
    Object error,
    String url,
  ) async {
    final (name, message) = _describe(error);
    return switch (name) {
      'NotSupportedError' => RingtoneException(
        await _exists(url)
            ? RingtoneErrorCode.unsupportedFormat
            : RingtoneErrorCode.sourceNotFound,
        message,
      ),
      'NotAllowedError' => RingtoneException(
        RingtoneErrorCode.playbackFailed,
        'The browser blocked the sound. Play the first sound after a user '
        'action, such as a tap. $message',
      ),
      _ => RingtoneException(RingtoneErrorCode.playbackFailed, message),
    };
  }

  static (String?, String) _describe(Object error) {
    final jsError = error as JSAny;
    if (!jsError.isA<web.DOMException>()) return (null, '$error');
    final exception = jsError as web.DOMException;
    return (exception.name, exception.message);
  }

  /// Whether [url] has a file. The audio element reports the same error for a
  /// missing file and for a file that it cannot decode.
  static Future<bool> _exists(String url) async {
    try {
      final response = await web.window.fetch(url.toJS).toDart;
      final type = response.headers.get('content-type') ?? '';
      await response.body?.cancel().toDart;
      // Many hosts of single-page apps send index.html for a missing file.
      return response.ok && !type.startsWith('text/html');
    } catch (_) {
      return false;
    }
  }
}

class _Playback {
  _Playback(this.audio);

  final web.HTMLMediaElement audio;
  bool started = false;
  Timer? timeout;
  Timer? _fadeIn;

  void startFadeIn(double gain, Duration duration, {required Duration step}) {
    final clock = Stopwatch()..start();
    _fadeIn = Timer.periodic(step, (timer) {
      final progress = clock.elapsedMicroseconds / duration.inMicroseconds;
      if (progress >= 1) {
        audio.volume = gain;
        timer.cancel();
      } else {
        // The square makes the loudness rise evenly, as for
        // PlaybackOptions.volume.
        audio.volume = gain * progress * progress;
      }
    });
  }

  void dispose() {
    timeout?.cancel();
    _fadeIn?.cancel();
    audio
      ..onended = null
      ..onpause = null
      ..onerror = null
      ..pause()
      // Without a source, the browser stops the download of the sound.
      ..removeAttribute('src')
      ..load();
  }
}
