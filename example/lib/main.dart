import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_ringtone_player_plus/flutter_ringtone_player_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

void main() => runApp(const ExampleApp());

const _ink = Color(0xFF101114);
const _card = Color(0xFF1C1D21);
const _control = Color(0xFF2C2E34);
const _signal = Color(0xFFB7F34A);

final _theme = ThemeData(
  colorScheme: const ColorScheme.dark(
    primary: _signal,
    onPrimary: _ink,
    secondaryContainer: _signal,
    onSecondaryContainer: _ink,
    surface: _ink,
    onSurface: Color(0xFFF2F2F0),
    onSurfaceVariant: Color(0xFFD5D6DA),
    surfaceContainerHighest: _control,
  ),
  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
  chipTheme: const ChipThemeData(
    showCheckmark: false,
    shape: StadiumBorder(),
    side: BorderSide.none,
    color: WidgetStateProperty.fromMap({
      WidgetState.selected: _signal,
      WidgetState.any: _control,
    }),
    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 7),
  ),
);

class ExampleApp extends StatelessWidget {
  const ExampleApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Ringtone Player Plus',
      debugShowCheckedModeBanner: false,
      theme: _theme,
      home: const PlayerPage(),
    );
  }
}

enum DemoSound {
  alarm('Alarm'),
  notification('Notification'),
  ringtone('Ringtone'),
  asset('Asset'),
  file('File'),
  device('Device sound');

  const DemoSound(this.label);

  final String label;

  /// Browsers have no system sounds and cannot open file paths.
  static const available = kIsWeb ? [asset] : values;
}

class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key, this.player = const RingtonePlayer()});

  final RingtonePlayer player;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends State<PlayerPage> {
  static const _chimeAsset = 'assets/sounds/chime.wav';
  static const _timeouts = [null, Duration(seconds: 5), Duration(seconds: 30)];

  late final StreamSubscription<PlaybackState> _states;
  DemoSound _sound = DemoSound.available.first;
  double _volume = 1;
  bool _looping = false;
  SoundUsage? _usage;
  Duration? _timeout;
  bool _fadeIn = false;
  List<SystemSoundInfo>? _deviceSounds;
  SystemSoundInfo? _deviceSound;
  PlaybackState? _state;
  String? _error;

  @override
  void initState() {
    super.initState();
    _states = widget.player.stateChanges.listen(
      (state) => setState(() {
        _state = state;
        _error = null;
      }),
      onError: (Object error) => setState(() => _error = '$error'),
    );
  }

  @override
  void dispose() {
    unawaited(_states.cancel());
    super.dispose();
  }

  Future<RingtoneSource> _source() async => switch (_sound) {
    DemoSound.alarm => const RingtoneSource.system(RingtoneType.alarm),
    DemoSound.notification => const RingtoneSource.system(
      RingtoneType.notification,
    ),
    DemoSound.ringtone => const RingtoneSource.system(RingtoneType.ringtone),
    DemoSound.asset => const RingtoneSource.asset(_chimeAsset),
    DemoSound.file => RingtoneSource.file(await _chimeFile()),
    DemoSound.device =>
      _deviceSound?.source ??
          const RingtoneSource.system(RingtoneType.ringtone),
  };

  Future<void> _selectSound(DemoSound sound) async {
    setState(() => _sound = sound);
    if (sound != DemoSound.device || _deviceSounds != null) return;
    await _run(() async {
      final sounds = await widget.player.systemSounds(RingtoneType.ringtone);
      if (!mounted) return;
      setState(() {
        _deviceSounds = sounds;
        _deviceSound = sounds.firstOrNull;
      });
    });
  }

  Future<String> _chimeFile() async {
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/chime.wav');
    if (!await file.exists()) {
      final data = await rootBundle.load(_chimeAsset);
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
    }
    return file.path;
  }

  Future<void> _play() => _run(() async {
    await widget.player.play(
      await _source(),
      options: PlaybackOptions(
        volume: _volume,
        looping: _looping,
        usage: _usage,
        timeout: _timeout,
        fadeIn: _fadeIn ? const Duration(seconds: 5) : null,
      ),
    );
  });

  Future<void> _stop() => _run(widget.player.stop);

  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } on RingtoneException catch (error) {
      if (mounted) setState(() => _error = '$error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: Text(
          'Ringtone Player Plus',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Text(
              'State: ${_state?.name ?? 'idle'}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _Group(
            title: 'Sound',
            children: [
              _Chips([
                for (final sound in DemoSound.available)
                  ChoiceChip(
                    key: ValueKey(sound),
                    label: Text(sound.label),
                    selected: _sound == sound,
                    onSelected: (_) => _selectSound(sound),
                  ),
              ]),
              if (_sound == DemoSound.device)
                if (_deviceSounds case final sounds?)
                  DropdownButton<SystemSoundInfo>(
                    key: const ValueKey('device-sound'),
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    value: _deviceSound,
                    hint: const Text('No sounds on this device'),
                    items: [
                      for (final sound in sounds)
                        DropdownMenuItem(
                          value: sound,
                          child: Text(sound.title),
                        ),
                    ],
                    onChanged: (sound) => setState(() => _deviceSound = sound),
                  ),
            ],
          ),
          _Group(
            title: 'Volume ${(_volume * 100).round()}%',
            children: [
              Slider.adaptive(
                value: _volume,
                onChanged: (value) => setState(() => _volume = value),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: _signal,
                activeThumbColor: _ink,
                title: const Text('Loop until stopped'),
                value: _looping,
                onChanged: (value) => setState(() => _looping = value),
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: _signal,
                activeThumbColor: _ink,
                title: const Text('Fade in for 5 s'),
                value: _fadeIn,
                onChanged: (value) => setState(() => _fadeIn = value),
              ),
            ],
          ),
          _Group(
            title: 'Usage',
            children: [
              _Chips([
                ChoiceChip(
                  label: const Text('Default'),
                  selected: _usage == null,
                  onSelected: (_) => setState(() => _usage = null),
                ),
                for (final usage in SoundUsage.values)
                  ChoiceChip(
                    key: ValueKey(usage),
                    label: Text(_capitalize(usage.name)),
                    selected: _usage == usage,
                    onSelected: (_) => setState(() => _usage = usage),
                  ),
              ]),
            ],
          ),
          _Group(
            title: 'Stop after',
            children: [
              _Chips([
                for (final timeout in _timeouts)
                  ChoiceChip(
                    label: Text(
                      timeout == null ? 'No limit' : '${timeout.inSeconds} s',
                    ),
                    selected: _timeout == timeout,
                    onSelected: (_) => setState(() => _timeout = timeout),
                  ),
              ]),
            ],
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_error case final error?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  error,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: _play,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Play'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      backgroundColor: _control,
                      foregroundColor: theme.colorScheme.onSurface,
                    ),
                    onPressed: _stop,
                    icon: const Icon(Icons.stop_rounded),
                    label: const Text('Stop'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: _card,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips(this.chips);

  final List<Widget> chips;

  @override
  Widget build(BuildContext context) =>
      Wrap(spacing: 8, runSpacing: 8, children: chips);
}

String _capitalize(String value) => value[0].toUpperCase() + value.substring(1);
