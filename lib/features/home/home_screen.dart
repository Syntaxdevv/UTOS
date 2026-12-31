import 'package:material_ui/material_ui.dart';

import '../../services/discovery/android_tv_discovery_service.dart';
import '../pairing/pairing_screen.dart';
import '../remotes/remotes_screen.dart';
import '../settings/settings_screen.dart';

const Color _background = Color(0xFF080808);
const Color _surface = Color(0xFF151515);
const Color _surfaceLight = Color(0xFF202020);
const Color _text = Color(0xFFF5F5F5);
const Color _muted = Color(0xFF929292);
const Color _border = Color(0xFF292929);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final AndroidTvDiscoveryService _discoveryService =
      AndroidTvDiscoveryService();

  List<DiscoveredTv> discoveredDevices = [];

  bool isScanning = false;
  bool isOpeningPairing = false;

  String? errorMessage;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scanForTvs();
      }
    });
  }

  Future<void> _scanForTvs() async {
    if (isScanning || isOpeningPairing || !mounted) return;

    setState(() {
      isScanning = true;
      errorMessage = null;
      discoveredDevices = [];
    });

    try {
      final results = await _discoveryService.discover(
        timeout: const Duration(seconds: 5),
      );

      if (!mounted) return;

      setState(() {
        discoveredDevices = results;
      });
    } catch (error) {
      debugPrint('UTOS DISCOVERY ERROR: $error');

      if (!mounted) return;

      setState(() {
        errorMessage = 'Unable to search for nearby TVs.';
      });
    } finally {
      if (mounted) {
        setState(() {
          isScanning = false;
        });
      }
    }
  }

  Future<void> _showManualConnectionDialog() async {
    if (isScanning || isOpeningPairing) return;

    final controller = TextEditingController();

    final host = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: _border),
          ),
          title: const Text(
            'Connect Manually',
            style: TextStyle(
              color: _text,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Enter your Android TV or Google TV IP address.',
                style: TextStyle(color: _muted, fontSize: 12, height: 1.5),
              ),
              const SizedBox(height: 17),
              TextField(
                controller: controller,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: _text, fontSize: 14),
                decoration: InputDecoration(
                  hintText: '192.168.1.100',
                  hintStyle: const TextStyle(color: _muted),
                  prefixIcon: const Icon(Icons.router_outlined, color: _muted),
                  filled: true,
                  fillColor: _background,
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
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel', style: TextStyle(color: _muted)),
            ),
            ElevatedButton(
              onPressed: () {
                final value = controller.text.trim();

                if (!_isValidIpv4(value)) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('Enter a valid IPv4 address.'),
                    ),
                  );
                  return;
                }

                Navigator.pop(dialogContext, value);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _text,
                foregroundColor: Colors.black,
                elevation: 0,
              ),
              child: const Text('Continue'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (!mounted || host == null) return;

    await _connectToDevice(
      DiscoveredTv(name: 'Android TV', host: host, port: 6467),
    );
  }

  bool _isValidIpv4(String value) {
    final parts = value.split('.');

    if (parts.length != 4) return false;

    for (final part in parts) {
      final number = int.tryParse(part);

      if (number == null || number < 0 || number > 255 || part.isEmpty) {
        return false;
      }
    }

    return true;
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  Future<void> _connectToDevice(DiscoveredTv device) async {
    if (isOpeningPairing || !mounted) return;

    setState(() {
      isOpeningPairing = true;
      errorMessage = null;
    });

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
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(
            builder: (_) => const RemotesScreen(refreshSignal: 1),
          ),
        );
      }
    } catch (error) {
      debugPrint('UTOS PAIRING NAVIGATION ERROR: $error');

      if (mounted) {
        setState(() {
          errorMessage = 'Unable to start pairing. Please try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          isOpeningPairing = false;
        });
      }
    }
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
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(25, 20, 25, 25),
                child: Column(
                  children: [
                    const SizedBox(height: 55),
                    _buildHero(),
                    const SizedBox(height: 55),
                    _buildConnectionGuide(),
                    const SizedBox(height: 35),
                    _buildDeviceSection(),
                    const SizedBox(height: 22),
                    _buildFindButton(),
                    const SizedBox(height: 12),
                    _buildManualButton(),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 10, 16, 8),
      child: Row(
        children: [
          const Spacer(),
          IconButton(
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined, color: _text, size: 23),
          ),
        ],
      ),
    );
  }

  Widget _buildHero() {
    return Column(
      children: [
        Container(
          width: 112,
          height: 112,
          decoration: BoxDecoration(
            color: _surface,
            shape: BoxShape.circle,
            border: Border.all(color: _border),
          ),
          child: const Icon(
            Icons.settings_remote_rounded,
            color: _text,
            size: 53,
          ),
        ),
        const SizedBox(height: 30),
        const Text(
          'Bring Your\nScreen Closer.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: _text,
            fontSize: 35,
            height: 1.13,
            fontWeight: FontWeight.w700,
            letterSpacing: -1.5,
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'A simpler way to connect and control\nyour Android TV or Google TV.',
          textAlign: TextAlign.center,
          style: TextStyle(color: _muted, fontSize: 14, height: 1.7),
        ),
      ],
    );
  }

  Widget _buildConnectionGuide() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'BEFORE YOU CONNECT',
          style: TextStyle(
            color: _muted,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 17),
        _buildGuideItem(
          icon: Icons.power_settings_new_rounded,
          title: 'Turn on your TV',
          subtitle: 'Make sure your television is powered on.',
        ),
        const SizedBox(height: 17),
        _buildGuideItem(
          icon: Icons.wifi_rounded,
          title: 'Connect to the same Wi-Fi',
          subtitle: 'Your phone and TV must use the same network.',
        ),
      ],
    );
  }

  Widget _buildGuideItem({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Row(
      children: [
        Container(
          width: 43,
          height: 43,
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _border),
          ),
          child: Icon(icon, color: _text, size: 20),
        ),
        const SizedBox(width: 13),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  color: _text,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: const TextStyle(
                  color: _muted,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDeviceSection() {
    if (isScanning) {
      return _buildStatusContainer(
        icon: Icons.search_rounded,
        title: 'Searching for your TV',
        subtitle: 'Looking for compatible devices nearby.',
      );
    }

    if (isOpeningPairing) {
      return _buildStatusContainer(
        icon: Icons.tv_rounded,
        title: 'Opening pairing',
        subtitle: 'Preparing your TV connection.',
      );
    }

    if (errorMessage != null) {
      return _buildStatusContainer(
        icon: Icons.wifi_off_rounded,
        title: 'Connection unavailable',
        subtitle: errorMessage!,
      );
    }

    if (discoveredDevices.isEmpty) {
      return _buildStatusContainer(
        icon: Icons.tv_off_rounded,
        title: 'No TV detected',
        subtitle: 'Make sure your TV is on and connected to Wi-Fi.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'AVAILABLE DEVICES',
              style: TextStyle(
                color: _muted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.4,
              ),
            ),
            const Spacer(),
            Text(
              '${discoveredDevices.length} FOUND',
              style: const TextStyle(
                color: _text,
                fontSize: 10,
                fontWeight: FontWeight.w600,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
        const SizedBox(height: 13),
        ...discoveredDevices.map(_buildDeviceCard),
      ],
    );
  }

  Widget _buildStatusContainer({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(17),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Icon(icon, color: _text, size: 23),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _text,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: const TextStyle(color: _muted, fontSize: 11),
                ),
              ],
            ),
          ),
          if (isScanning || isOpeningPairing)
            const SizedBox(
              width: 17,
              height: 17,
              child: CircularProgressIndicator(strokeWidth: 1.7, color: _text),
            ),
        ],
      ),
    );
  }

  Widget _buildDeviceCard(DiscoveredTv device) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: _surface,
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: () => _connectToDevice(device),
          borderRadius: BorderRadius.circular(15),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: _border),
            ),
            child: Row(
              children: [
                Container(
                  width: 45,
                  height: 45,
                  decoration: BoxDecoration(
                    color: _surfaceLight,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.tv_rounded, color: _text, size: 23),
                ),
                const SizedBox(width: 13),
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
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        '${device.host}:${device.port}',
                        style: const TextStyle(color: _muted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: _muted,
                  size: 15,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFindButton() {
    final isBusy = isScanning || isOpeningPairing;

    return SizedBox(
      width: double.infinity,
      height: 58,
      child: ElevatedButton(
        onPressed: isBusy ? null : _scanForTvs,
        style: ElevatedButton.styleFrom(
          backgroundColor: _text,
          foregroundColor: Colors.black,
          disabledBackgroundColor: _surfaceLight,
          disabledForegroundColor: _muted,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isBusy ? Icons.hourglass_top_rounded : Icons.search_rounded,
              size: 20,
            ),
            const SizedBox(width: 10),
            Text(
              isScanning
                  ? 'Searching...'
                  : isOpeningPairing
                  ? 'Opening pairing...'
                  : 'Scan for TVs',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildManualButton() {
    final isBusy = isScanning || isOpeningPairing;

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: OutlinedButton.icon(
        onPressed: isBusy ? null : _showManualConnectionDialog,
        icon: const Icon(Icons.add_link_rounded, size: 19),
        label: const Text(
          'Connect Manually',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: _text,
          disabledForegroundColor: _muted,
          side: const BorderSide(color: _border),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(30),
          ),
        ),
      ),
    );
  }
}
