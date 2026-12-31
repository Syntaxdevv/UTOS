import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../services/remote/android_tv_remote_service.dart';

const Color _background = Color(0xFF050505);
const Color _surface = Color(0xFF141414);
const Color _surfaceLight = Color(0xFF202020);
const Color _text = Color(0xFFF5F5F5);
const Color _muted = Color(0xFF929292);
const Color _border = Color(0xFF303030);

class ConnectionDoctorScreen extends StatefulWidget {
  final String deviceName;
  final String host;
  final AndroidTvRemoteService remoteService;

  const ConnectionDoctorScreen({
    super.key,
    required this.deviceName,
    required this.host,
    required this.remoteService,
  });

  @override
  State<ConnectionDoctorScreen> createState() => _ConnectionDoctorScreenState();
}

class _ConnectionDoctorScreenState extends State<ConnectionDoctorScreen> {
  StreamSubscription<RemoteConnectionState>? _subscription;

  RemoteConnectionState _connectionState = RemoteConnectionState.disconnected;

  bool _isRetrying = false;

  @override
  void initState() {
    super.initState();

    _connectionState = widget.remoteService.connectionState;

    _subscription = widget.remoteService.connectionStates.listen((state) {
      if (!mounted) return;

      setState(() {
        _connectionState = state;
        if (state == RemoteConnectionState.connected) {
          _isRetrying = false;
        }
      });
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  bool get _isConnected => _connectionState == RemoteConnectionState.connected;

  Color get _statusColor {
    if (_isConnected) return const Color(0xFF8BC9A0);
    if (_connectionState == RemoteConnectionState.reconnecting) {
      return const Color(0xFFE5C47B);
    }
    return const Color(0xFFE08B8B);
  }

  String get _statusText {
    switch (_connectionState) {
      case RemoteConnectionState.connected:
        return 'Connected';
      case RemoteConnectionState.connecting:
        return 'Connecting';
      case RemoteConnectionState.reconnecting:
        return 'Reconnecting';
      case RemoteConnectionState.disconnected:
        return 'Disconnected';
    }
  }

  String get _sessionText {
    if (!_isConnected) return 'Not connected';
    return widget.remoteService.isReady ? 'Ready' : 'Initializing';
  }

  String get _suggestion {
    switch (_connectionState) {
      case RemoteConnectionState.connected:
        if (!widget.remoteService.isReady) {
          return 'The TV connection is active, but the remote session '
              'is still initializing.';
        }
        return 'Your TV connection is working. You can use the remote '
            'control normally.';

      case RemoteConnectionState.connecting:
        return 'Wait while UTOS establishes a connection with your TV.';

      case RemoteConnectionState.reconnecting:
        return 'UTOS is attempting to restore the connection. '
            'Keep your TV powered on and connected to Wi-Fi.';

      case RemoteConnectionState.disconnected:
        return 'Make sure your TV is powered on and both devices '
            'are connected to the same Wi-Fi network. You can retry '
            'the connection below.';
    }
  }

  Future<void> _retryConnection() async {
    if (_isRetrying) return;

    setState(() => _isRetrying = true);

    try {
      await widget.remoteService.retryConnection();
    } catch (_) {
      // Connection state is handled by the remote service.
    }

    if (!mounted) return;

    setState(() {
      _isRetrying = false;
    });
  }

  Widget _buildHeader() {
    return Row(
      children: [
        IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: _text),
        ),
        const SizedBox(width: 8),
        const Expanded(
          child: Text(
            'Connection Doctor',
            style: TextStyle(
              color: _text,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _surfaceLight,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Icon(
                  Icons.monitor_rounded,
                  color: _text,
                  size: 23,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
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
                    const SizedBox(height: 4),
                    Text(
                      widget.host,
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: _statusColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _statusColor.withValues(alpha: 0.25)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _statusText,
                  style: TextStyle(
                    color: _statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: _muted,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.4,
        ),
      ),
    );
  }

  Widget _buildInfoTile({
    required IconData icon,
    required String title,
    required String value,
    String? subtitle,
    bool good = true,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Icon(icon, color: _muted, size: 19),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _text,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(color: _muted, fontSize: 10),
                  ),
                ],
              ],
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: good ? const Color(0xFFBDBDBD) : _muted,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTroubleshooting() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.lightbulb_outline_rounded, color: _text, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Suggested action',
                  style: TextStyle(
                    color: _text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  _suggestion,
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 11,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRetryButton() {
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton.icon(
        onPressed: _isRetrying || _isConnected ? null : _retryConnection,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFFF0F0F0),
          foregroundColor: Colors.black,
          disabledBackgroundColor: _surfaceLight,
          disabledForegroundColor: _muted,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: _isRetrying
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.black,
                ),
              )
            : const Icon(Icons.refresh_rounded, size: 19),
        label: Text(
          _isRetrying ? 'Checking connection...' : 'Retry connection',
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _background,
        colorScheme: const ColorScheme.dark(
          primary: _text,
          surface: _surface,
          onSurface: _text,
        ),
      ),
      child: Scaffold(
        backgroundColor: _background,
        body: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                  children: [
                    _buildStatusCard(),
                    const SizedBox(height: 26),
                    _buildSectionTitle('Connection details'),
                    _buildInfoTile(
                      icon: Icons.wifi_rounded,
                      title: 'TV address',
                      value: widget.host,
                    ),
                    _buildInfoTile(
                      icon: Icons.link_rounded,
                      title: 'Connection',
                      value: _statusText,
                      good: _isConnected,
                    ),
                    _buildInfoTile(
                      icon: Icons.verified_outlined,
                      title: 'Remote session',
                      value: _sessionText,
                      good: widget.remoteService.isReady,
                    ),
                    _buildInfoTile(
                      icon: Icons.refresh_rounded,
                      title: 'Reconnect attempts',
                      value: '${widget.remoteService.reconnectAttempts}',
                    ),
                    const SizedBox(height: 17),
                    _buildSectionTitle('Supported features'),
                    _buildInfoTile(
                      icon: Icons.keyboard_alt_outlined,
                      title: 'Keyboard / IME',
                      value: widget.remoteService.isImeSupported
                          ? 'Supported'
                          : 'Unavailable',
                      good: widget.remoteService.isImeSupported,
                    ),
                    _buildInfoTile(
                      icon: Icons.apps_rounded,
                      title: 'App links',
                      value: widget.remoteService.isAppLinkSupported
                          ? 'Supported'
                          : 'Unavailable',
                      good: widget.remoteService.isAppLinkSupported,
                    ),
                    _buildInfoTile(
                      icon: Icons.volume_up_outlined,
                      title: 'Volume protocol',
                      value: widget.remoteService.isVolumeProtocolSupported
                          ? 'Supported'
                          : 'Unavailable',
                      good: widget.remoteService.isVolumeProtocolSupported,
                    ),
                    const SizedBox(height: 17),
                    _buildSectionTitle('Troubleshooting'),
                    _buildTroubleshooting(),
                    const SizedBox(height: 20),
                    _buildRetryButton(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
