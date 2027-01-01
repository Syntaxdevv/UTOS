import 'package:material_ui/material_ui.dart';
import '../../core/constants/app_colors.dart';
import '../../services/button_sound_service.dart';
import '../../services/haptic_service.dart';

class SettingsScreen extends StatefulWidget {
  final VoidCallback? onOpenDevices;
  final VoidCallback? onOpenConnection;

  const SettingsScreen({super.key, this.onOpenDevices, this.onOpenConnection});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _hapticFeedback = true;
  bool _buttonSound = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  void _loadSettings() {
    setState(() {
      _hapticFeedback = HapticService.instance.isEnabled;
      _buttonSound = ButtonSoundService.instance.isEnabled;
    });
  }

  Future<void> _setHapticFeedback(bool value) async {
    setState(() {
      _hapticFeedback = value;
    });

    await HapticService.instance.setEnabled(value);
  }

  Future<void> _setButtonSound(bool value) async {
    setState(() {
      _buttonSound = value;
    });

    await ButtonSoundService.instance.setEnabled(value);
  }

  Future<void> _resetSettings() async {
    await HapticService.instance.setEnabled(true);
    await ButtonSoundService.instance.setEnabled(true);

    if (!mounted) return;

    setState(() {
      _hapticFeedback = true;
      _buttonSound = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        titleSpacing: 20,
        title: const Text(
          'Settings',
          style: TextStyle(
            color: AppColors.white,
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          _sectionLabel('DEVICE MANAGEMENT'),
          _settingsGroup([
            _SettingsItem(
              icon: Icons.devices_rounded,
              title: 'Connected Devices',
              subtitle: 'Manage your paired TVs',
              onTap: widget.onOpenDevices,
            ),
            _SettingsItem(
              icon: Icons.wifi_rounded,
              title: 'Connection',
              subtitle: 'Connection information and status',
              onTap: widget.onOpenConnection,
              showDivider: false,
            ),
          ]),

          const SizedBox(height: 26),

          _sectionLabel('REMOTE EXPERIENCE'),
          _settingsGroup([
            _SettingsItem(
              icon: Icons.vibration_rounded,
              title: 'Haptic Feedback',
              subtitle: 'Vibrate when pressing remote buttons',
              trailing: Switch(
                value: _hapticFeedback,
                activeThumbColor: AppColors.primary,
                onChanged: _setHapticFeedback,
              ),
            ),
            _SettingsItem(
              icon: Icons.volume_up_rounded,
              title: 'Button Sound',
              subtitle: 'Play sound when pressing buttons',
              trailing: Switch(
                value: _buttonSound,
                activeThumbColor: AppColors.primary,
                onChanged: _setButtonSound,
              ),
              showDivider: false,
            ),
          ]),

          const SizedBox(height: 26),

          _sectionLabel('APPLICATION'),
          _settingsGroup([
            _SettingsItem(
              icon: Icons.restart_alt_rounded,
              title: 'Reset Settings',
              subtitle: 'Restore default preferences',
              onTap: _confirmReset,
              showDivider: false,
              iconColor: AppColors.muted,
            ),
          ]),

          const SizedBox(height: 26),

          _sectionLabel('ABOUT'),
          _settingsGroup([
            _SettingsItem(
              icon: Icons.info_outline_rounded,
              title: 'About UTOS',
              subtitle: 'Learn more about the application',
              onTap: _showAbout,
            ),
            _SettingsItem(
              icon: Icons.app_settings_alt_rounded,
              title: 'App Version',
              subtitle: 'Current application version',
              showDivider: false,
              trailing: const Text(
                '1.0.0',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ]),

          const SizedBox(height: 38),

          Center(
            child: Column(
              children: [
                const Text(
                  'UTOS',
                  style: TextStyle(
                    color: AppColors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Your TV, under control.',
                  style: TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                const SizedBox(height: 8),
                Text(
                  'VERSION 1.0.0',
                  style: TextStyle(
                    color: AppColors.muted.withValues(alpha: 0.65),
                    fontSize: 10,
                    letterSpacing: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 3, bottom: 11),
      child: Text(
        title,
        style: const TextStyle(
          color: AppColors.muted,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
    );
  }

  Widget _settingsGroup(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border, width: 0.8),
      ),
      child: Column(children: children),
    );
  }

  void _showAbout() {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'About UTOS',
            style: TextStyle(
              color: AppColors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: const Text(
            'UTOS is a remote control application '
            'designed for compatible Android TV '
            'and Google TV devices.\n\n'
            'Control your television directly from '
            'your mobile device.',
            style: TextStyle(color: AppColors.muted, height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  void _confirmReset() {
    showDialog(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Reset Settings?',
            style: TextStyle(color: AppColors.white),
          ),
          content: const Text(
            'Your preferences will return to their default values.',
            style: TextStyle(color: AppColors.muted, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.pop(dialogContext);
                await _resetSettings();
              },
              child: const Text(
                'Reset',
                style: TextStyle(color: AppColors.primary),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SettingsItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool showDivider;
  final Color? iconColor;

  const _SettingsItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.trailing,
    this.showDivider = true,
    this.iconColor,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 15),
            child: Row(
              children: [
                Container(
                  width: 39,
                  height: 39,
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon,
                    color: iconColor ?? AppColors.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: AppColors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: AppColors.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing ??
                    (onTap != null
                        ? const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.muted,
                            size: 21,
                          )
                        : const SizedBox.shrink()),
              ],
            ),
          ),
        ),
        if (showDivider)
          Padding(
            padding: const EdgeInsets.only(left: 67),
            child: Divider(
              height: 0.5,
              thickness: 0.5,
              color: AppColors.border,
            ),
          ),
      ],
    );
  }
}
