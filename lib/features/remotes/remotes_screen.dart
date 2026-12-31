import 'package:basic_utils/basic_utils.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/discovery/android_tv_discovery_service.dart';
import '../../services/pairing/android_tv_certificate_service.dart';
import '../../services/pairing/android_tv_public_key_service.dart';
import '../../services/remote/android_tv_remote_service.dart';
import '../../services/storage/paired_device_storage.dart';
import '../pairing/pairing_screen.dart';
import 'remote_control_screen.dart';

const Color _background = Color(0xFF050505);
const Color _surface = Color(0xFF141414);
const Color _surfaceLight = Color(0xFF202020);
const Color _text = Color(0xFFF5F5F5);
const Color _muted = Color(0xFF929292);
const Color _border = Color(0xFF303030);
const Color _danger = Color(0xFFE0E0E0);

class RemotesScreen extends StatefulWidget {
  final int refreshSignal;

  const RemotesScreen({super.key, this.refreshSignal = 0});

  @override
  State<RemotesScreen> createState() => _RemotesScreenState();
}

class _RemotesScreenState extends State<RemotesScreen> {
  final PairedDeviceStorage _storage = PairedDeviceStorage();
  final AndroidTvPublicKeyService _publicKeyService =
      AndroidTvPublicKeyService();
  final AndroidTvDiscoveryService _discoveryService =
      AndroidTvDiscoveryService();

  List<Map<String, dynamic>> _devices = [];
  List<DiscoveredTv> _discoveredDevices = [];
  Set<String> _foundHosts = {};
  bool _isLoading = true;
  bool _isScanning = false;
  bool _hasScanned = false;
  String? _scanError;
  String? _connectingHost;

  @override
  void initState() {
    super.initState();
    _loadDevices();
  }

  @override
  void didUpdateWidget(covariant RemotesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.refreshSignal != widget.refreshSignal) {
      _loadDevices();
    }
  }

  Future<void> _loadDevices() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final devices = await _storage.getDevices();

      if (!mounted) return;

      setState(() {
        _devices = devices;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() => _isLoading = false);
      _showMessage('Unable to load paired devices.');
    }
  }

  Future<void> _scanForTvs() async {
    if (_isScanning || !mounted) return;

    setState(() {
      _isScanning = true;
      _hasScanned = false;
      _scanError = null;
      _discoveredDevices = [];
      _foundHosts = {};
    });

    try {
      final results = await _discoveryService.discover(
        timeout: const Duration(seconds: 5),
      );

      if (!mounted) return;

      final foundHosts = results.map((device) => device.host).toSet();

      setState(() {
        _discoveredDevices = results;
        _foundHosts = foundHosts;
        _hasScanned = true;
      });

      if (results.isEmpty) {
        _showMessage('No Android TVs found on this Wi-Fi network.');
      } else {
        _showMessage('${results.length} Android TV device(s) found.');
      }
    } catch (error) {
      debugPrint('UTOS TV FINDER ERROR: $error');

      if (!mounted) return;

      setState(() {
        _scanError = 'Unable to scan for TVs. Please try again.';
        _hasScanned = false;
      });
    } finally {
      if (mounted) {
        setState(() => _isScanning = false);
      }
    }
  }

  Future<void> _pairDiscoveredTv(DiscoveredTv device) async {
    if (_connectingHost != null || !mounted) return;

    Map<String, dynamic>? pairedDevice;
    for (final saved in _devices) {
      if (saved['host']?.toString() == device.host) {
        pairedDevice = saved;
        break;
      }
    }

    if (pairedDevice != null) {
      await _connectDevice(pairedDevice);
      return;
    }

    setState(() => _connectingHost = device.host);

    try {
      final paired = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) =>
              PairingScreen(deviceName: device.name, host: device.host),
        ),
      );

      if (!mounted) return;

      if (paired == true) {
        await _loadDevices();
        if (!mounted) return;
        _showMessage('${device.name} successfully paired.');
      }
    } catch (error) {
      debugPrint('UTOS TV PAIRING ERROR: $error');

      if (mounted) {
        _showMessage('Unable to start TV pairing.');
      }
    } finally {
      if (mounted && _connectingHost == device.host) {
        setState(() => _connectingHost = null);
      }
    }
  }

  bool _isDeviceFound(String host) {
    if (!_hasScanned) return false;
    return _foundHosts.contains(host);
  }

  Future<void> _connectDevice(Map<String, dynamic> device) async {
    final name = device['name']?.toString() ?? 'Android TV';
    final host = device['host']?.toString() ?? '';
    final certificate = device['certificate']?.toString() ?? '';
    final privateKey = device['privateKey']?.toString() ?? '';
    final serverCertificate = device['serverCertificate']?.toString() ?? '';

    if (_connectingHost != null) return;

    if (host.isEmpty ||
        certificate.isEmpty ||
        privateKey.isEmpty ||
        serverCertificate.isEmpty) {
      _showMessage(
        'Saved pairing credentials are incomplete. Pair this TV again.',
      );
      return;
    }

    setState(() => _connectingHost = host);

    final remoteService = AndroidTvRemoteService();

    try {
      final publicKey = _publicKeyService.extractRsaPublicKey(certificate);

      final identity = AndroidTvClientIdentity(
        certificatePem: certificate,
        privateKeyPem: privateKey,
        publicKeyPem: CryptoUtils.encodeRSAPublicKeyToPem(publicKey),
      );

      remoteService.configureAutoReconnect(() {
        return remoteService.connect(
          host: host,
          identity: identity,
          serverCertificatePem: serverCertificate,
        );
      });

      await remoteService.connect(
        host: host,
        identity: identity,
        serverCertificatePem: serverCertificate,
      );

      if (!mounted) {
        await remoteService.dispose();
        return;
      }

      setState(() => _connectingHost = null);

      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => RemoteControlScreen(
            deviceName: name,
            host: host,
            remoteService: remoteService,
          ),
        ),
      );
    } catch (error) {
      debugPrint('UTOS CONNECTION ERROR: $error');

      await remoteService.dispose();

      if (!mounted) return;

      _showMessage(
        'Unable to connect to $name. Check that the TV is on '
        'and connected to the same Wi-Fi network.',
      );
    } finally {
      if (mounted && _connectingHost == host) {
        setState(() => _connectingHost = null);
      }
    }
  }

  Future<void> _renameDevice(Map<String, dynamic> device) async {
    final host = device['host']?.toString() ?? '';
    final currentName = device['name']?.toString() ?? 'Android TV';

    if (host.isEmpty) return;

    final controller = TextEditingController(text: currentName);

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceLight,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: _border),
          ),
          title: const Text(
            'Rename TV',
            style: TextStyle(color: _text, fontWeight: FontWeight.w700),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            maxLength: 40,
            cursorColor: _text,
            style: const TextStyle(color: _text, fontSize: 14),
            decoration: InputDecoration(
              hintText: 'Enter device name',
              hintStyle: const TextStyle(color: _muted),
              counterStyle: const TextStyle(color: _muted),
              filled: true,
              fillColor: _background,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: _text),
              ),
            ),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _text),
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _text),
              onPressed: () {
                final value = controller.text.trim();
                if (value.isEmpty) return;
                Navigator.pop(dialogContext, value);
              },
              child: const Text(
                'Save',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (newName == null || !mounted) return;

    try {
      await _storage.updateDeviceName(host: host, name: newName);

      if (!mounted) return;

      await _loadDevices();

      if (!mounted) return;

      _showMessage('Device renamed to $newName.');
    } catch (error) {
      debugPrint('UTOS RENAME ERROR: $error');

      if (!mounted) return;

      _showMessage('Unable to rename device.');
    }
  }

  Future<void> _showDeviceMenu(Map<String, dynamic> device) async {
    if (_connectingHost != null) return;

    final action = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: _surfaceLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        side: BorderSide(color: _border),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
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
                const SizedBox(height: 18),
                ListTile(
                  leading: const Icon(Icons.edit_outlined, color: _text),
                  title: const Text(
                    'Rename device',
                    style: TextStyle(color: _text),
                  ),
                  onTap: () => Navigator.pop(sheetContext, 'rename'),
                ),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: _danger,
                  ),
                  title: const Text(
                    'Remove device',
                    style: TextStyle(color: _danger),
                  ),
                  onTap: () => Navigator.pop(sheetContext, 'remove'),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (!mounted) return;

    if (action == 'rename') {
      await _renameDevice(device);
    } else if (action == 'remove') {
      await _removeDevice(device);
    }
  }

  Future<void> _removeDevice(Map<String, dynamic> device) async {
    final name = device['name']?.toString() ?? 'Unknown TV';
    final host = device['host']?.toString() ?? '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surfaceLight,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: _border),
          ),
          title: const Text(
            'Remove TV?',
            style: TextStyle(color: _text, fontWeight: FontWeight.w700),
          ),
          content: Text(
            'Remove $name from your paired devices?',
            style: const TextStyle(color: _muted, fontSize: 14, height: 1.5),
          ),
          actions: [
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _text),
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: _danger),
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'Remove',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await _storage.removeDevice(host);

      if (!mounted) return;

      await _loadDevices();

      if (!mounted) return;

      _showMessage('$name removed.');
    } catch (_) {
      if (!mounted) return;
      _showMessage('Unable to remove $name.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: _surfaceLight,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        const Expanded(
          child: Text(
            'My TVs',
            style: TextStyle(
              color: _text,
              fontSize: 29,
              fontWeight: FontWeight.w800,
              letterSpacing: -1,
            ),
          ),
        ),
        _HeaderButton(
          icon: Icons.refresh_rounded,
          onTap: _isLoading ? null : _loadDevices,
        ),
      ],
    );
  }

  Widget _buildFinderButton() {
    return _RaisedButton(
      height: 52,
      radius: 15,
      onTap: _isScanning ? null : _scanForTvs,
      color: _surfaceLight,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (_isScanning)
            const SizedBox(
              width: 17,
              height: 17,
              child: CircularProgressIndicator(strokeWidth: 2, color: _text),
            )
          else
            const Icon(Icons.wifi_find_rounded, color: _text, size: 19),
          const SizedBox(width: 10),
          Text(
            _isScanning
                ? 'Searching for TVs...'
                : (_hasScanned ? 'Scan Again' : 'Find New TV'),
            style: const TextStyle(
              color: _text,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceCount() {
    return Row(
      children: [
        const Text(
          'PAIRED DEVICES',
          style: TextStyle(
            color: _muted,
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(width: 9),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: _surfaceLight,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _border),
          ),
          child: Text(
            '${_devices.length}',
            style: const TextStyle(
              color: _text,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildContent() {
    if (_isLoading) {
      return const Center(
        child: SizedBox(
          width: 25,
          height: 25,
          child: CircularProgressIndicator(
            color: _text,
            backgroundColor: _surfaceLight,
            strokeWidth: 2,
          ),
        ),
      );
    }

    if (_devices.isEmpty && _discoveredDevices.isEmpty) {
      return _buildEmptyState();
    }

    return RefreshIndicator(
      color: _text,
      backgroundColor: _surfaceLight,
      onRefresh: _loadDevices,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(top: 5, bottom: 24),
        children: [
          if (_discoveredDevices.isNotEmpty) ...[
            _buildSectionLabel('DISCOVERED TVs'),
            const SizedBox(height: 12),
            ..._discoveredDevices.map(_buildDiscoveredDeviceCard),
            const SizedBox(height: 24),
          ],
          _buildSectionLabel('PAIRED DEVICES'),
          const SizedBox(height: 12),
          if (_devices.isEmpty)
            _buildNoPairedDevicesMessage()
          else
            ..._devices.map(_buildDeviceCard),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        color: _muted,
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.5,
      ),
    );
  }

  Widget _buildNoPairedDevicesMessage() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _border),
      ),
      child: const Text(
        'No paired TVs yet. Scan for a TV above to get started.',
        style: TextStyle(color: _muted, fontSize: 12, height: 1.5),
      ),
    );
  }

  Widget _buildDiscoveredDeviceCard(DiscoveredTv device) {
    final alreadyPaired = _devices.any(
      (saved) => saved['host']?.toString() == device.host,
    );
    final isConnecting = _connectingHost == device.host;
    final anotherConnecting = _connectingHost != null && !isConnecting;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: _surfaceLight,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: _border),
            ),
            child: const Icon(Icons.tv_rounded, color: _text, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  device.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${device.host}:${device.port}',
                  style: const TextStyle(color: _muted, fontSize: 10),
                ),
                const SizedBox(height: 6),
                Text(
                  alreadyPaired ? 'Already paired' : 'New device found',
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            height: 36,
            child: TextButton(
              onPressed: anotherConnecting || isConnecting
                  ? null
                  : () => _pairDiscoveredTv(device),
              style: TextButton.styleFrom(
                foregroundColor: _background,
                backgroundColor: const Color(0xFFF0F0F0),
                disabledBackgroundColor: _surfaceLight,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: isConnecting
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: _text,
                      ),
                    )
                  : Text(
                      alreadyPaired ? 'Connect' : 'Pair',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              color: _surface,
              shape: BoxShape.circle,
              border: Border.all(color: _border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.6),
                  offset: const Offset(0, 7),
                  blurRadius: 14,
                ),
              ],
            ),
            child: const Icon(Icons.tv_off_rounded, color: _muted, size: 36),
          ),
          const SizedBox(height: 24),
          const Text(
            'No paired TVs yet',
            style: TextStyle(
              color: _text,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 9),
          const Text(
            'Your paired televisions will appear here.\n'
            'Use Find New TV above to discover a device.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _muted, fontSize: 12, height: 1.7),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceCard(Map<String, dynamic> device) {
    final name = device['name']?.toString() ?? 'Android TV';
    final host = device['host']?.toString() ?? 'Unknown address';

    final isConnecting = _connectingHost == host;
    final anotherConnecting = _connectingHost != null && !isConnecting;

    return Container(
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.65),
            offset: const Offset(0, 7),
            blurRadius: 14,
          ),
          BoxShadow(
            color: Colors.white.withValues(alpha: 0.025),
            offset: const Offset(0, -1),
            blurRadius: 2,
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: _surfaceLight,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _border),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.7),
                      offset: const Offset(0, 4),
                      blurRadius: 7,
                    ),
                  ],
                ),
                child: const Icon(Icons.tv_rounded, color: _text, size: 29),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _text,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      host,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Icon(
                          isConnecting
                              ? Icons.sync_rounded
                              : (_hasScanned
                                    ? (_isDeviceFound(host)
                                          ? Icons.check_circle_rounded
                                          : Icons.info_outline_rounded)
                                    : Icons.link_rounded),
                          color: _muted,
                          size: 13,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          isConnecting
                              ? 'Connecting...'
                              : (!_hasScanned
                                    ? 'Paired • Not checked'
                                    : (_isDeviceFound(host)
                                          ? 'Found on network'
                                          : 'Not found in scan')),
                          style: const TextStyle(
                            color: _muted,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: anotherConnecting || isConnecting
                    ? null
                    : () => _showDeviceMenu(device),
                tooltip: 'Device options',
                style: IconButton.styleFrom(
                  foregroundColor: _text,
                  disabledForegroundColor: _muted,
                ),
                icon: const Icon(Icons.more_vert_rounded, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _RaisedConnectButton(
            isConnecting: isConnecting,
            disabled: anotherConnecting,
            onTap: () => _connectDevice(device),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: _background,
        primaryColor: _text,
        colorScheme: const ColorScheme.dark(
          primary: _text,
          onPrimary: _background,
          secondary: _text,
          onSecondary: _background,
          surface: _surface,
          onSurface: _text,
          error: _danger,
          onError: _background,
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: _text,
          linearTrackColor: _surfaceLight,
          circularTrackColor: _surfaceLight,
        ),
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: _text,
          selectionColor: Color(0xFF555555),
          selectionHandleColor: _text,
        ),
      ),
      child: Scaffold(
        backgroundColor: _background,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(),
                const SizedBox(height: 7),
                const Text(
                  'Manage and connect to your televisions.',
                  style: TextStyle(color: _muted, fontSize: 12),
                ),
                const SizedBox(height: 20),
                _buildFinderButton(),
                if (_scanError != null) ...[
                  const SizedBox(height: 9),
                  Text(
                    _scanError!,
                    style: const TextStyle(color: _muted, fontSize: 11),
                  ),
                ],
                const SizedBox(height: 24),
                _buildDeviceCount(),
                const SizedBox(height: 15),
                Expanded(child: _buildContent()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HeaderButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;

  const _HeaderButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _RaisedButton(
      width: 44,
      height: 44,
      radius: 14,
      onTap: onTap,
      child: Icon(icon, color: onTap == null ? _muted : _text, size: 21),
    );
  }
}

class _RaisedConnectButton extends StatelessWidget {
  final bool isConnecting;
  final bool disabled;
  final VoidCallback onTap;

  const _RaisedConnectButton({
    required this.isConnecting,
    required this.disabled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _RaisedButton(
      height: 49,
      radius: 14,
      onTap: disabled || isConnecting ? null : onTap,
      color: const Color(0xFFF0F0F0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (isConnecting) ...[
            const SizedBox(
              width: 17,
              height: 17,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.black,
                backgroundColor: Color(0xFFBBBBBB),
              ),
            ),
            const SizedBox(width: 9),
          ] else ...[
            const Icon(
              Icons.settings_remote_rounded,
              color: Colors.black,
              size: 18,
            ),
            const SizedBox(width: 9),
          ],
          Text(
            isConnecting ? 'Connecting...' : 'Connect to TV',
            style: const TextStyle(
              color: Colors.black,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _RaisedButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final double? width;
  final double height;
  final double radius;
  final Color color;

  const _RaisedButton({
    required this.child,
    required this.onTap,
    this.width,
    this.height = 50,
    this.radius = 16,
    this.color = _surfaceLight,
  });

  @override
  State<_RaisedButton> createState() => _RaisedButtonState();
}

class _RaisedButtonState extends State<_RaisedButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;

    return GestureDetector(
      onTap: widget.onTap,
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        width: widget.width,
        height: widget.height,
        transform: Matrix4.translationValues(0, _pressed ? 4 : 0, 0),
        decoration: BoxDecoration(
          color: enabled ? widget.color : const Color(0xFF292929),
          borderRadius: BorderRadius.circular(widget.radius),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.85),
              blurRadius: _pressed ? 2 : 0,
              offset: Offset(0, _pressed ? 1 : 6),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.35),
              blurRadius: _pressed ? 3 : 9,
              offset: Offset(0, _pressed ? 2 : 10),
            ),
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.05),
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
