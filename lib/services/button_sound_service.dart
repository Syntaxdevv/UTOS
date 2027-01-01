import 'package:audioplayers/audioplayers.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ButtonSoundService {
  ButtonSoundService._();

  static final ButtonSoundService instance = ButtonSoundService._();

  static const String _soundKey = 'button_sound_enabled';

  final AudioPlayer _player = AudioPlayer();

  bool _isEnabled = true;
  bool _isInitialized = false;

  bool get isEnabled => _isEnabled;

  Future<void> init() async {
    if (_isInitialized) return;

    final prefs = await SharedPreferences.getInstance();

    _isEnabled = prefs.getBool(_soundKey) ?? true;

    await _player.setReleaseMode(ReleaseMode.stop);
    await _player.setVolume(0.35);

    _isInitialized = true;
  }

  Future<void> setEnabled(bool enabled) async {
    _isEnabled = enabled;

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_soundKey, enabled);

    if (!enabled) {
      await _player.stop();
    }
  }

  Future<void> play() async {
    if (!_isInitialized || !_isEnabled) return;

    try {
      await _player.stop();
      await _player.play(AssetSource('sounds/interface_14.mp3'), volume: 0.35);
    } catch (_) {
      // Ignore playback errors to keep remote controls responsive.
    }
  }

  Future<void> dispose() async {
    await _player.dispose();
    _isInitialized = false;
  }
}
