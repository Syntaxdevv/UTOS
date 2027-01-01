import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/remote/android_tv_remote_service.dart';
import '../../services/protocol/messages/remotemessage.pb.dart';
import '../../services/storage/remote_history_storage.dart';
import '../../services/button_sound_service.dart';
import '../../services/haptic_service.dart';
import 'keyboard_screen.dart';
import 'apps_screen.dart';
import 'saved_controls_screen.dart';
import 'connection_doctor_screen.dart';
import 'remote_history_screen.dart';

const Color _background = Color(0xFF050505);
const Color _surface = Color(0xFF151515);
const Color _surfaceLight = Color(0xFF222222);
const Color _text = Color(0xFFF5F5F5);
const Color _muted = Color(0xFF929292);
const Color _border = Color(0xFF303030);

const Color _okRed = Color(0xFFE32636);
const Color _okRedDark = Color(0xFFB00020);

const Color _dpadOuter = Color(0xFF303030);
const Color _dpadOuterDark = Color(0xFF171717);
const Color _dpadBorder = Color(0xFF484848);

class RemoteControlScreen extends StatefulWidget {
  final String deviceName;
  final String host;
  final AndroidTvRemoteService remoteService;

  const RemoteControlScreen({
    super.key,
    required this.deviceName,
    required this.host,
    required this.remoteService,
  });

  @override
  State<RemoteControlScreen> createState() => _RemoteControlScreenState();
}

class _RemoteControlScreenState extends State<RemoteControlScreen> {
  static const String _favoritesKey = 'utos_favorite_apps_v1';

  static const Map<String, String> _favoriteAppLinks = {
    'Netflix': 'https://www.netflix.com/title',
    'YouTube': 'https://www.youtube.com',
    'Apple TV': 'https://tv.apple.com',
    'Prime Video': 'https://app.primevideo.com',
    'Disney+': 'https://www.disneyplus.com',
  };

  late RemoteConnectionState _connectionState;
  StreamSubscription<RemoteConnectionState>? _connectionSubscription;
  final RemoteHistoryStorage _historyStorage = RemoteHistoryStorage();

  List<String> _favoriteApps = [];
  bool _isTouchpadMode = false;
  bool _isRetrying = false;
  bool _hapticEnabled = true;
  bool _isLongPressActive = false;
  Offset _swipeOffset = Offset.zero;

  bool get _isConnected =>
      _connectionState == RemoteConnectionState.connected &&
      widget.remoteService.isReady;

  bool get _isConnecting =>
      _connectionState == RemoteConnectionState.connecting;

  bool get _isReconnecting =>
      _connectionState == RemoteConnectionState.reconnecting;

  bool get _canRetry =>
      _connectionState == RemoteConnectionState.disconnected && !_isRetrying;

  String get _connectionLabel {
    if (_isConnected) return 'Connected';
    if (_isReconnecting) return 'Reconnecting...';
    if (_isConnecting) return 'Connecting...';
    return 'Disconnected';
  }

  Color get _connectionColor {
    if (_isConnected) return const Color(0xFF55C99A);
    if (_isReconnecting || _isConnecting) {
      return const Color(0xFFE5B85C);
    }
    return _muted;
  }

  @override
  void initState() {
    super.initState();
    _connectionState = widget.remoteService.connectionState;
    _hapticEnabled = HapticService.instance.isEnabled;

    _connectionSubscription = widget.remoteService.connectionStates.listen((
      state,
    ) {
      if (!mounted) return;
      setState(() {
        _connectionState = state;
        if (state != RemoteConnectionState.disconnected) {
          _isRetrying = false;
        }
      });
    });

    _loadFavoriteApps();
  }

  Future<void> _loadFavoriteApps() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getStringList(_favoritesKey) ?? [];
      if (!mounted) return;
      setState(() {
        _favoriteApps = saved
            .where((name) => _favoriteAppLinks.containsKey(name))
            .toList();
      });
    } catch (error) {
      debugPrint('UTOS FAVORITES LOAD ERROR: $error');
    }
  }

  void _launchFavoriteApp(String name) {
    if (!_isConnected) return;
    unawaited(ButtonSoundService.instance.play());
    unawaited(HapticService.instance.light());

    final appLink = _favoriteAppLinks[name];
    if (appLink == null) return;

    try {
      widget.remoteService.launchAppLink(appLink);
      unawaited(_recordHistory(action: 'Open $name', category: 'Apps'));
    } catch (error) {
      debugPrint('UTOS FAVORITE APP ERROR: $error');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to open $name.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  IconData _favoriteIcon(String name) {
    switch (name) {
      case 'Netflix':
        return Icons.movie_outlined;
      case 'YouTube':
        return Icons.smart_display_outlined;
      case 'Apple TV':
        return Icons.tv_outlined;
      case 'Prime Video':
        return Icons.play_circle_outline_rounded;
      case 'Disney+':
        return Icons.castle_outlined;
      default:
        return Icons.apps_rounded;
    }
  }

  Widget _buildFavoriteApps() {
    if (_favoriteApps.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(Icons.star_rounded, color: _text, size: 17),
            SizedBox(width: 8),
            Text(
              'FAVORITE APPS',
              style: TextStyle(
                color: _text,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        SizedBox(
          height: 78,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _favoriteApps.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final name = _favoriteApps[index];
              return Material(
                color: _surface,
                borderRadius: BorderRadius.circular(15),
                child: InkWell(
                  onTap: () => _launchFavoriteApp(name),
                  borderRadius: BorderRadius.circular(15),
                  child: Container(
                    width: 105,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: _border),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(_favoriteIcon(name), color: _text, size: 23),
                        const SizedBox(height: 7),
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _text,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _send(VoidCallback action, {bool strongHaptic = false}) {
    if (!_isConnected) return;
    unawaited(ButtonSoundService.instance.play());
    if (strongHaptic) {
      unawaited(HapticService.instance.medium());
    } else {
      unawaited(HapticService.instance.light());
    }

    try {
      action();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to send command. Check your TV connection.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _sendTracked(
    VoidCallback action, {
    required String historyAction,
    required String category,
    bool strongHaptic = false,
  }) {
    if (!_isConnected) return;
    _send(action, strongHaptic: strongHaptic);
    unawaited(_recordHistory(action: historyAction, category: category));
  }

  Future<void> _recordHistory({
    required String action,
    required String category,
  }) async {
    try {
      await _historyStorage.addHistory(
        deviceName: widget.deviceName,
        action: action,
        category: category,
      );
    } catch (_) {
      // History errors should not interrupt remote control.
    }
  }

  Future<void> _retryConnection() async {
    if (!_canRetry) return;
    setState(() => _isRetrying = true);
    try {
      await widget.remoteService.retryConnection();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to reconnect to your TV.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isRetrying = false);
    }
  }

  void _sendKey(
    RemoteKeyCode key, {
    required String label,
    String category = 'Navigation',
  }) {
    _sendTracked(
      () => widget.remoteService.sendKey(key),
      historyAction: label,
      category: category,
    );
  }

  void _openConnectionDoctor() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ConnectionDoctorScreen(
          deviceName: widget.deviceName,
          host: widget.host,
          remoteService: widget.remoteService,
        ),
      ),
    );
  }

  void _openRemoteHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RemoteHistoryScreen()),
    );
  }

  void _showNumberPad() {
    if (!_isConnected) return;
    final keys = <String, RemoteKeyCode>{
      '0': RemoteKeyCode.KEYCODE_0,
      '1': RemoteKeyCode.KEYCODE_1,
      '2': RemoteKeyCode.KEYCODE_2,
      '3': RemoteKeyCode.KEYCODE_3,
      '4': RemoteKeyCode.KEYCODE_4,
      '5': RemoteKeyCode.KEYCODE_5,
      '6': RemoteKeyCode.KEYCODE_6,
      '7': RemoteKeyCode.KEYCODE_7,
      '8': RemoteKeyCode.KEYCODE_8,
      '9': RemoteKeyCode.KEYCODE_9,
    };

    showDialog(
      context: context,
      builder: (context) => _NumberPadDialog(
        numberKeys: keys,
        send: _send,
        remoteService: widget.remoteService,
      ),
    );
  }

  void _openKeyboard() {
    if (!_isConnected) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => KeyboardScreen(remoteService: widget.remoteService),
      ),
    );
  }

  Future<void> _openApps() async {
    if (!_isConnected) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AppsScreen(
          remoteService: widget.remoteService,
          deviceName: widget.deviceName,
        ),
      ),
    );
    if (mounted) await _loadFavoriteApps();
  }

  void _openSavedControls() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SavedControlsScreen(
          remoteService: widget.remoteService,
          isConnected: _isConnected,
        ),
      ),
    );
  }

  void _handleTouchpadSwipe(DragUpdateDetails details) {
    if (!_isConnected || _isLongPressActive) return;
    _swipeOffset += details.delta;
    if (_swipeOffset.distance < 38) return;

    final dx = _swipeOffset.dx;
    final dy = _swipeOffset.dy;

    if (dx.abs() > dy.abs()) {
      _sendTracked(
        () {
          if (dx > 0) {
            widget.remoteService.right();
          } else {
            widget.remoteService.left();
          }
        },
        historyAction: dx > 0 ? 'Navigate Right' : 'Navigate Left',
        category: 'Navigation',
      );
    } else {
      _sendTracked(
        () {
          if (dy > 0) {
            widget.remoteService.down();
          } else {
            widget.remoteService.up();
          }
        },
        historyAction: dy > 0 ? 'Navigate Down' : 'Navigate Up',
        category: 'Navigation',
      );
    }
    _swipeOffset = Offset.zero;
  }

  void _handleLongPressStart(LongPressStartDetails details) {
    if (!_isConnected) return;
    _isLongPressActive = true;
    _send(
      () => widget.remoteService.startLongPress(
        RemoteKeyCode.KEYCODE_DPAD_CENTER,
      ),
      strongHaptic: true,
    );
  }

  void _handleLongPressEnd(LongPressEndDetails details) {
    _endLongPress();
  }

  void _handleLongPressCancel() {
    _endLongPress();
  }

  void _endLongPress() {
    if (!_isLongPressActive) return;
    _send(
      () =>
          widget.remoteService.endLongPress(RemoteKeyCode.KEYCODE_DPAD_CENTER),
    );
    _isLongPressActive = false;
  }

  void _handleTouchpadTap() {
    _sendTracked(
      () => widget.remoteService.select(),
      historyAction: 'Select',
      category: 'Navigation',
      strongHaptic: true,
    );
  }

  @override
  void dispose() {
    _endLongPress();
    _connectionSubscription?.cancel();
    unawaited(widget.remoteService.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: _isTouchpadMode
                    ? _buildTouchpadOnly()
                    : _buildRemoteControls(),
              ),
            ),
            _buildBottomNavigation(),
          ],
        ),
      ),
    );
  }

  Widget _buildRemoteControls() {
    return SingleChildScrollView(
      key: const ValueKey('remote-controls'),
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(22, 16, 22, 26),
      child: Column(
        children: [
          _buildQuickControls(),
          const SizedBox(height: 22),
          _buildFavoriteApps(),
          const SizedBox(height: 30),
          _buildSectionHeader(),
          const SizedBox(height: 18),
          _buildDPad(),
          const SizedBox(height: 30),
          _buildNavigationControls(),
          const SizedBox(height: 26),
          _buildMediaControls(),
          const SizedBox(height: 24),
          _buildMoreControlsButton(),
        ],
      ),
    );
  }

  Widget _buildTouchpadOnly() {
    return Padding(
      key: const ValueKey('touchpad-only'),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TOUCHPAD',
                      style: TextStyle(
                        color: _text,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.5,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Navigate your TV using gestures',
                      style: TextStyle(color: _muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: _hapticEnabled
                    ? 'Disable haptic feedback'
                    : 'Enable haptic feedback',
                onPressed: () async {
                  final enabled = !_hapticEnabled;
                  setState(() => _hapticEnabled = enabled);
                  await HapticService.instance.setEnabled(enabled);
                  if (enabled) {
                    await HapticService.instance.selection();
                  }
                },
                icon: Icon(
                  _hapticEnabled
                      ? Icons.vibration_rounded
                      : Icons.phone_android_rounded,
                  color: _hapticEnabled ? _text : _muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: _border),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: _handleTouchpadSwipe,
                onPanEnd: (_) => _swipeOffset = Offset.zero,
                onPanCancel: () => _swipeOffset = Offset.zero,
                onTap: _handleTouchpadTap,
                onLongPressStart: _handleLongPressStart,
                onLongPressEnd: _handleLongPressEnd,
                onLongPressCancel: _handleLongPressCancel,
                child: const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.touch_app_rounded, color: _text, size: 54),
                      SizedBox(height: 22),
                      Text(
                        'Touchpad',
                        style: TextStyle(
                          color: _text,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 14),
                      Text(
                        'Swipe to navigate',
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Tap to select',
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Press and hold for OK',
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 14, 22, 8),
      child: Row(
        children: [
          _IconButton(
            icon: Icons.power_settings_new_rounded,
            onTap: () => _sendTracked(
              () => widget.remoteService.power(),
              historyAction: 'Power',
              category: 'System',
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              children: [
                Text(
                  widget.deviceName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                InkWell(
                  onTap: _canRetry ? _retryConnection : null,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_isRetrying)
                          const SizedBox(
                            width: 9,
                            height: 9,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: _muted,
                            ),
                          )
                        else
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: _connectionColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                        const SizedBox(width: 7),
                        Text(
                          _isRetrying ? 'Connecting...' : _connectionLabel,
                          style: TextStyle(
                            color: _canRetry ? _text : _muted,
                            fontSize: 11,
                            fontWeight: _canRetry
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                        if (_canRetry) ...[
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.refresh_rounded,
                            color: _muted,
                            size: 13,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          if (!_isTouchpadMode)
            _IconButton(
              icon: Icons.health_and_safety_outlined,
              onTap: _openConnectionDoctor,
            )
          else
            const SizedBox(width: 48),
        ],
      ),
    );
  }

  Widget _buildQuickControls() {
    return Row(
      children: [
        Expanded(
          child: _QuickControl(
            icon: Icons.keyboard_alt_outlined,
            label: 'Keyboard',
            onTap: _openKeyboard,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickControl(
            icon: Icons.volume_off_rounded,
            label: 'Mute',
            onTap: () => _sendTracked(
              () => widget.remoteService.mute(),
              historyAction: 'Mute',
              category: 'Volume',
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          flex: 2,
          child: _VolumeControl(
            onDecrease: () => _sendTracked(
              () => widget.remoteService.volumeDown(),
              historyAction: 'Volume Down',
              category: 'Volume',
            ),
            onIncrease: () => _sendTracked(
              () => widget.remoteService.volumeUp(),
              historyAction: 'Volume Up',
              category: 'Volume',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader() {
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NAVIGATION',
                style: TextStyle(
                  color: _text,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.5,
                ),
              ),
              SizedBox(height: 5),
              Text(
                'Control your television',
                style: TextStyle(color: _muted, fontSize: 11),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _border),
          ),
          child: const Text(
            'D-Pad',
            style: TextStyle(
              color: _text,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDPad() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = constraints.maxWidth.clamp(200.0, 230.0).toDouble();
        return Center(
          child: SizedBox(
            width: size,
            height: size,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [_dpadOuter, _dpadOuterDark],
                ),
                border: Border.all(color: _dpadBorder, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.8),
                    blurRadius: 0,
                    offset: const Offset(0, 9),
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.4),
                    blurRadius: 18,
                    offset: const Offset(0, 12),
                  ),
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.04),
                    blurRadius: 2,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    top: 5,
                    child: _DPadButton(
                      icon: Icons.keyboard_arrow_up_rounded,
                      onTap: () => _sendTracked(
                        () => widget.remoteService.up(),
                        historyAction: 'Navigate Up',
                        category: 'Navigation',
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 5,
                    child: _DPadButton(
                      icon: Icons.keyboard_arrow_down_rounded,
                      onTap: () => _sendTracked(
                        () => widget.remoteService.down(),
                        historyAction: 'Navigate Down',
                        category: 'Navigation',
                      ),
                    ),
                  ),
                  Positioned(
                    left: 5,
                    child: _DPadButton(
                      icon: Icons.keyboard_arrow_left_rounded,
                      onTap: () => _sendTracked(
                        () => widget.remoteService.left(),
                        historyAction: 'Navigate Left',
                        category: 'Navigation',
                      ),
                    ),
                  ),
                  Positioned(
                    right: 5,
                    child: _DPadButton(
                      icon: Icons.keyboard_arrow_right_rounded,
                      onTap: () => _sendTracked(
                        () => widget.remoteService.right(),
                        historyAction: 'Navigate Right',
                        category: 'Navigation',
                      ),
                    ),
                  ),
                  _RaisedCircleButton(
                    size: size * 0.36,
                    color: _okRed,
                    darkColor: _okRedDark,
                    onTap: () => _sendTracked(
                      () => widget.remoteService.select(),
                      historyAction: 'Select',
                      category: 'Navigation',
                      strongHaptic: true,
                    ),
                    child: const Text(
                      'OK',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildNavigationControls() {
    return Row(
      children: [
        Expanded(
          child: _FunctionButton(
            icon: Icons.arrow_back_rounded,
            label: 'BACK',
            onTap: () => _sendTracked(
              () => widget.remoteService.back(),
              historyAction: 'Back',
              category: 'Navigation',
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _FunctionButton(
            icon: Icons.home_rounded,
            label: 'HOME',
            onTap: () => _sendTracked(
              () => widget.remoteService.home(),
              historyAction: 'Home',
              category: 'Navigation',
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _FunctionButton(
            icon: Icons.menu_rounded,
            label: 'MENU',
            onTap: () => _sendTracked(
              () => widget.remoteService.menu(),
              historyAction: 'Menu',
              category: 'Navigation',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMediaControls() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'MEDIA CONTROL',
          style: TextStyle(
            color: _muted,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.4,
          ),
        ),
        const SizedBox(height: 13),
        Row(
          children: [
            Expanded(
              child: _MediaButton(
                icon: Icons.skip_previous_rounded,
                label: 'Previous',
                onTap: () => _sendTracked(
                  () => widget.remoteService.previous(),
                  historyAction: 'Previous',
                  category: 'Media',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MediaButton(
                icon: Icons.play_arrow_rounded,
                label: 'Play / Pause',
                onTap: () => _sendTracked(
                  () => widget.remoteService.playPause(),
                  historyAction: 'Play / Pause',
                  category: 'Media',
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _MediaButton(
                icon: Icons.skip_next_rounded,
                label: 'Next',
                onTap: () => _sendTracked(
                  () => widget.remoteService.next(),
                  historyAction: 'Next',
                  category: 'Media',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMoreControlsButton() {
    return _RemoteButton(
      height: 54,
      radius: 18,
      onTap: _showMoreControls,
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.tune_rounded, color: _text, size: 19),
          SizedBox(width: 10),
          Text(
            'More Controls',
            style: TextStyle(
              color: _text,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  void _showMoreControls() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Container(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 30),
          decoration: const BoxDecoration(
            color: _background,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(top: BorderSide(color: _border)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: _border,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                const SizedBox(height: 23),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'More Controls',
                    style: TextStyle(
                      color: _text,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                GridView.count(
                  crossAxisCount: 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.12,
                  children: [
                    _MoreControl(
                      icon: Icons.info_outline_rounded,
                      label: 'Info',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _sendKey(
                          RemoteKeyCode.KEYCODE_INFO,
                          label: 'Info',
                          category: 'System',
                        );
                      },
                    ),
                    _MoreControl(
                      icon: Icons.tv_rounded,
                      label: 'TV',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _sendKey(
                          RemoteKeyCode.KEYCODE_TV,
                          label: 'TV',
                          category: 'System',
                        );
                      },
                    ),
                    _MoreControl(
                      icon: Icons.input_rounded,
                      label: 'Input',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _sendKey(
                          RemoteKeyCode.KEYCODE_TV_INPUT,
                          label: 'Input',
                          category: 'System',
                        );
                      },
                    ),
                    _MoreControl(
                      icon: Icons.list_alt_rounded,
                      label: 'Guide',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _sendKey(
                          RemoteKeyCode.KEYCODE_GUIDE,
                          label: 'Guide',
                          category: 'Navigation',
                        );
                      },
                    ),
                    _MoreControl(
                      icon: Icons.add_rounded,
                      label: 'Channel +',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _sendKey(
                          RemoteKeyCode.KEYCODE_CHANNEL_UP,
                          label: 'Channel Up',
                          category: 'Channel',
                        );
                      },
                    ),
                    _MoreControl(
                      icon: Icons.remove_rounded,
                      label: 'Channel -',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _sendKey(
                          RemoteKeyCode.KEYCODE_CHANNEL_DOWN,
                          label: 'Channel Down',
                          category: 'Channel',
                        );
                      },
                    ),
                    _MoreControl(
                      icon: Icons.dialpad_rounded,
                      label: 'Number Pad',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _showNumberPad();
                        });
                      },
                    ),
                    _MoreControl(
                      icon: Icons.settings_outlined,
                      label: 'TV Settings',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _sendKey(
                          RemoteKeyCode.KEYCODE_SETTINGS,
                          label: 'TV Settings',
                          category: 'System',
                        );
                      },
                    ),
                    _MoreControl(
                      icon: Icons.history_rounded,
                      label: 'Remote History',
                      onTap: () {
                        Navigator.pop(sheetContext);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _openRemoteHistory();
                        });
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBottomNavigation() {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      decoration: BoxDecoration(
        color: _background,
        border: Border(top: BorderSide(color: _border.withValues(alpha: 0.7))),
      ),
      child: Row(
        children: [
          Expanded(
            child: _NavItem(
              icon: Icons.settings_remote_rounded,
              label: 'Remote',
              selected: !_isTouchpadMode,
              onTap: () => setState(() {
                _isTouchpadMode = false;
                _swipeOffset = Offset.zero;
              }),
            ),
          ),
          Expanded(
            child: _NavItem(
              icon: Icons.touch_app_rounded,
              label: 'Touchpad',
              selected: _isTouchpadMode,
              onTap: () {
                setState(() {
                  _isTouchpadMode = true;
                  _swipeOffset = Offset.zero;
                });
              },
            ),
          ),
          Expanded(
            child: _NavItem(
              icon: Icons.grid_view_rounded,
              label: 'Apps',
              onTap: _openApps,
            ),
          ),
          Expanded(
            child: _NavItem(
              icon: Icons.bookmark_border_rounded,
              label: 'Saved',
              onTap: _openSavedControls,
            ),
          ),
        ],
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _IconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _RemoteButton(
      width: 48,
      height: 48,
      radius: 16,
      onTap: onTap,
      child: Icon(icon, color: _text, size: 21),
    );
  }
}

class _QuickControl extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickControl({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _RemoteButton(
      height: 65,
      radius: 17,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: _text, size: 21),
          const SizedBox(height: 5),
          Text(
            label,
            style: const TextStyle(
              color: _muted,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _VolumeControl extends StatelessWidget {
  final VoidCallback onDecrease;
  final VoidCallback onIncrease;

  const _VolumeControl({required this.onDecrease, required this.onIncrease});

  @override
  Widget build(BuildContext context) {
    return _RemoteButton(
      height: 65,
      radius: 17,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _VolumeAction(icon: Icons.remove_rounded, onTap: onDecrease),
          const Text(
            'VOL',
            style: TextStyle(
              color: _text,
              fontSize: 10,
              fontWeight: FontWeight.w800,
            ),
          ),
          _VolumeAction(icon: Icons.add_rounded, onTap: onIncrease),
        ],
      ),
    );
  }
}

class _VolumeAction extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _VolumeAction({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: SizedBox(
        width: 30,
        height: 38,
        child: Icon(icon, color: _text, size: 20),
      ),
    );
  }
}

class _DPadButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _DPadButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _RaisedCircleButton(
      size: 54,
      color: const Color(0xFF383838),
      darkColor: const Color(0xFF202020),
      onTap: onTap,
      child: Icon(icon, color: Colors.white, size: 29),
    );
  }
}

class _RaisedCircleButton extends StatefulWidget {
  final double size;
  final Color color;
  final Color darkColor;
  final Widget child;
  final VoidCallback onTap;

  const _RaisedCircleButton({
    required this.size,
    required this.color,
    required this.darkColor,
    required this.child,
    required this.onTap,
  });

  @override
  State<_RaisedCircleButton> createState() => _RaisedCircleButtonState();
}

class _RaisedCircleButtonState extends State<_RaisedCircleButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        width: widget.size,
        height: widget.size,
        transform: Matrix4.translationValues(0, _pressed ? 4 : 0, 0),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [widget.color, widget.darkColor],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.18),
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.8),
              blurRadius: _pressed ? 2 : 0,
              offset: Offset(0, _pressed ? 1 : 6),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.4),
              blurRadius: _pressed ? 3 : 8,
              offset: Offset(0, _pressed ? 2 : 8),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.08),
              blurRadius: 2,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Center(child: widget.child),
      ),
    );
  }
}

class _FunctionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _FunctionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _RemoteButton(
      height: 70,
      radius: 18,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: _text, size: 23),
          const SizedBox(height: 7),
          Text(
            label,
            style: const TextStyle(
              color: _muted,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _MediaButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MediaButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _RemoteButton(
      height: 72,
      radius: 18,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: _text, size: 25),
          const SizedBox(height: 5),
          Text(
            label,
            style: const TextStyle(
              color: _muted,
              fontSize: 9,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _MoreControl extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _MoreControl({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _RemoteButton(
      radius: 17,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: _text, size: 23),
          const SizedBox(height: 9),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: _text,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: selected ? _text : _muted, size: 21),
            const SizedBox(height: 5),
            Text(
              label,
              style: TextStyle(
                color: selected ? _text : _muted,
                fontSize: 10,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RemoteButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double? width;
  final double height;
  final double radius;

  const _RemoteButton({
    required this.child,
    this.onTap,
    this.width,
    this.height = 60,
    this.radius = 18,
  });

  @override
  State<_RemoteButton> createState() => _RemoteButtonState();
}

class _RemoteButtonState extends State<_RemoteButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: widget.onTap == null
          ? null
          : (_) => setState(() => _pressed = true),
      onTapUp: widget.onTap == null
          ? null
          : (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        width: widget.width,
        height: widget.height,
        transform: Matrix4.translationValues(0, _pressed ? 4 : 0, 0),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.10),
            width: 1,
          ),
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF202020), Color(0xFF121212)],
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.9),
              blurRadius: _pressed ? 2 : 0,
              offset: Offset(0, _pressed ? 1 : 6),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: _pressed ? 3 : 9,
              offset: Offset(0, _pressed ? 2 : 10),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.035),
              blurRadius: 2,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Center(child: widget.child),
      ),
    );
  }
}

class _NumberPadDialog extends StatefulWidget {
  final Map<String, RemoteKeyCode> numberKeys;
  final void Function(VoidCallback action) send;
  final AndroidTvRemoteService remoteService;

  const _NumberPadDialog({
    required this.numberKeys,
    required this.send,
    required this.remoteService,
  });

  @override
  State<_NumberPadDialog> createState() => _NumberPadDialogState();
}

class _NumberPadDialogState extends State<_NumberPadDialog> {
  String _enteredNumbers = '';

  void _pressNumber(String number) {
    final key = widget.numberKeys[number];
    if (key == null) return;
    widget.send(() => widget.remoteService.sendKey(key));
    setState(() => _enteredNumbers += number);
  }

  void _deleteNumber() {
    if (_enteredNumbers.isEmpty) return;
    widget.send(() => widget.remoteService.deleteCharacter());
    setState(() {
      _enteredNumbers = _enteredNumbers.substring(
        0,
        _enteredNumbers.length - 1,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: _surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: const BorderSide(color: _border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Number Pad',
                    style: TextStyle(
                      color: _text,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded, color: _text),
                ),
              ],
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: _background,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _border),
              ),
              child: Text(
                _enteredNumbers.isEmpty ? 'Enter a number' : _enteredNumbers,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: _text,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 3,
                ),
              ),
            ),
            const SizedBox(height: 16),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.45,
              children: [
                for (final number in [
                  '1',
                  '2',
                  '3',
                  '4',
                  '5',
                  '6',
                  '7',
                  '8',
                  '9',
                ])
                  _RemoteButton(
                    height: 55,
                    radius: 14,
                    onTap: () => _pressNumber(number),
                    child: Text(
                      number,
                      style: const TextStyle(
                        color: _text,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                _RemoteButton(
                  height: 55,
                  radius: 14,
                  onTap: () => setState(() => _enteredNumbers = ''),
                  child: const Text(
                    'Clear',
                    style: TextStyle(color: _text, fontSize: 12),
                  ),
                ),
                _RemoteButton(
                  height: 55,
                  radius: 14,
                  onTap: () => _pressNumber('0'),
                  child: const Text(
                    '0',
                    style: TextStyle(
                      color: _text,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                _RemoteButton(
                  height: 55,
                  radius: 14,
                  onTap: _deleteNumber,
                  child: const Icon(Icons.backspace_outlined, color: _text),
                ),
              ],
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                onPressed: () {
                  widget.send(() => widget.remoteService.enter());
                  Navigator.pop(context);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _surfaceLight,
                  foregroundColor: _text,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text(
                  'ENTER',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
