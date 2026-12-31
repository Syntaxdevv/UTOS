import 'package:material_ui/material_ui.dart';

import '../../services/discovery/android_tv_discovery_service.dart';
import '../pairing/pairing_screen.dart';

const Color _background = Color(0xFF050505);
const Color _surface = Color(0xFF111111);
const Color _text = Color(0xFFF5F5F5);
const Color _muted = Color(0xFF929292);
const Color _border = Color(0xFF252525);

class DeviceDiscoveryScreen extends StatefulWidget {
  const DeviceDiscoveryScreen({super.key});

  @override
  State<DeviceDiscoveryScreen> createState() => _DeviceDiscoveryScreenState();
}

class _DeviceDiscoveryScreenState extends State<DeviceDiscoveryScreen> {
  final AndroidTvDiscoveryService _discoveryService =
      AndroidTvDiscoveryService();

  List<DiscoveredTv> devices = [];

  bool isScanning = false;
  bool hasScanned = false;
  String? errorMessage;

  Future<void> _scanForTvs() async {
    if (isScanning) return;

    setState(() {
      isScanning = true;
      errorMessage = null;
      hasScanned = true;
      devices = [];
    });

    try {
      final results = await _discoveryService.discover();

      if (!mounted) return;

      setState(() {
        devices = results;
      });
    } catch (_) {
      if (!mounted) return;

      setState(() {
        errorMessage = 'Unable to scan the network. Check your Wi-Fi connection and try again.';
      });
    } finally {
      if (mounted) {
        setState(() {
          isScanning = false;
        });
      }
    }
  }

  Future<void> _connectToDevice(DiscoveredTv device) async {
    final paired = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            PairingScreen(deviceName: device.name, host: device.host),
      ),
    );

    if (!mounted) return;

    if (paired == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('TV paired successfully.'),
          backgroundColor: Color(0xFF222222),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Find your TV',
                style: TextStyle(
                  color: _text,
                  fontSize: 29,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Connect your phone to a compatible Android TV or Google TV.',
                style: TextStyle(color: _muted, fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 24),
              _buildScanButton(),
              const SizedBox(height: 30),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Available devices',
                      style: TextStyle(
                        color: _text,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (devices.isNotEmpty)
                    Text(
                      '${devices.length} found',
                      style: const TextStyle(color: _muted, fontSize: 12),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(child: _buildDeviceResults()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScanButton() {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: isScanning ? null : _scanForTvs,
        style: ElevatedButton.styleFrom(
          backgroundColor: _text,
          foregroundColor: Colors.black,
          disabledBackgroundColor: _surface,
          disabledForegroundColor: _muted,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isScanning)
              const SizedBox(
                width: 19,
                height: 19,
                child: CircularProgressIndicator(strokeWidth: 2, color: _muted),
              )
            else
              const Icon(Icons.wifi_find_rounded, size: 20),
            const SizedBox(width: 10),
            Text(
              isScanning ? 'Searching for TVs...' : 'Scan for TVs',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDeviceResults() {
    if (isScanning) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: _text, strokeWidth: 2),
            SizedBox(height: 16),
            Text(
              'Looking for compatible TVs',
              style: TextStyle(color: _muted, fontSize: 13),
            ),
          ],
        ),
      );
    }

    if (errorMessage != null) {
      return _buildEmptyState(
        icon: Icons.wifi_off_rounded,
        title: 'Scan unsuccessful',
        message: errorMessage!,
        actionLabel: 'Try again',
        onAction: _scanForTvs,
      );
    }

    if (devices.isEmpty) {
      return _buildEmptyState(
        icon: hasScanned ? Icons.tv_off_rounded : Icons.tv_rounded,
        title: hasScanned ? 'No compatible TVs found' : 'No devices found yet',
        message: hasScanned
            ? 'Make sure your TV is turned on and connected to the same Wi-Fi network.'
            : 'Scan your network to find a compatible Android TV or Google TV.',
        actionLabel: hasScanned ? 'Scan again' : null,
        onAction: hasScanned ? _scanForTvs : null,
      );
    }

    return ListView.separated(
      physics: const BouncingScrollPhysics(),
      itemCount: devices.length,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final device = devices[index];

        return Material(
          color: _surface,
          borderRadius: BorderRadius.circular(15),
          child: InkWell(
            onTap: () => _connectToDevice(device),
            borderRadius: BorderRadius.circular(15),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: _border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: const Color(0xFF202020),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.tv_rounded, color: _text, size: 25),
                  ),
                  const SizedBox(width: 14),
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
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${device.host}:${device.port}',
                          style: const TextStyle(color: _muted, fontSize: 11),
                        ),
                        const SizedBox(height: 8),
                        const Row(
                          children: [
                            Icon(
                              Icons.circle,
                              color: Color(0xFF62D69B),
                              size: 7,
                            ),
                            SizedBox(width: 6),
                            Text(
                              'Available',
                              style: TextStyle(color: _muted, fontSize: 10),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: _muted,
                    size: 23,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 15),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 54, color: _muted),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _text,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 9),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _muted, fontSize: 12, height: 1.6),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 20),
              OutlinedButton(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                  foregroundColor: _text,
                  side: const BorderSide(color: _border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(11),
                  ),
                ),
                child: Text(actionLabel),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
