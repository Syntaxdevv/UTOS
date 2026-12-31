import 'package:material_ui/material_ui.dart';

import '../../services/remote/android_tv_remote_service.dart';
import 'saved_controls_service.dart';

class SavedControlsScreen extends StatefulWidget {
  final AndroidTvRemoteService remoteService;
  final bool isConnected;

  const SavedControlsScreen({
    super.key,
    required this.remoteService,
    required this.isConnected,
  });

  @override
  State<SavedControlsScreen> createState() => _SavedControlsScreenState();
}

class _SavedControlsScreenState extends State<SavedControlsScreen> {
  static const Color _background = Color(0xFF050505);
  static const Color _surface = Color(0xFF111111);
  static const Color _surfaceLight = Color(0xFF202020);
  static const Color _text = Color(0xFFFFFFFF);
  static const Color _muted = Color(0xFF929292);
  static const Color _border = Color(0xFF252525);

  final SavedControlsService _storage = SavedControlsService();

  List<SavedControl> _controls = [];
  bool _isLoading = true;

  static const Map<String, _ActionInfo> _actions = {
    'home': _ActionInfo('Home', Icons.home_rounded),
    'back': _ActionInfo('Back', Icons.arrow_back_rounded),
    'menu': _ActionInfo('Menu', Icons.menu_rounded),
    'select': _ActionInfo('Select', Icons.radio_button_checked_rounded),
    'up': _ActionInfo('Navigate Up', Icons.keyboard_arrow_up_rounded),
    'down': _ActionInfo('Navigate Down', Icons.keyboard_arrow_down_rounded),
    'left': _ActionInfo('Navigate Left', Icons.keyboard_arrow_left_rounded),
    'right': _ActionInfo('Navigate Right', Icons.keyboard_arrow_right_rounded),
    'volume_up': _ActionInfo('Volume Up', Icons.volume_up_rounded),
    'volume_down': _ActionInfo('Volume Down', Icons.volume_down_rounded),
    'mute': _ActionInfo('Mute', Icons.volume_off_rounded),
    'power': _ActionInfo('Power', Icons.power_settings_new_rounded),
    'play_pause': _ActionInfo('Play / Pause', Icons.play_arrow_rounded),
    'previous': _ActionInfo('Previous', Icons.skip_previous_rounded),
    'next': _ActionInfo('Next', Icons.skip_next_rounded),
    'stop': _ActionInfo('Stop', Icons.stop_rounded),
  };

  @override
  void initState() {
    super.initState();
    _loadControls();
  }

  Future<void> _loadControls() async {
    final controls = await _storage.getControls();

    if (!mounted) return;

    setState(() {
      _controls = controls;
      _isLoading = false;
    });
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: _surfaceLight,
      ),
    );
  }

  void _executeControl(SavedControl control) {
    if (!widget.isConnected) {
      _showMessage('Reconnect to your TV first.');
      return;
    }

    try {
      switch (control.actionId) {
        case 'home':
          widget.remoteService.home();
          break;
        case 'back':
          widget.remoteService.back();
          break;
        case 'menu':
          widget.remoteService.menu();
          break;
        case 'select':
          widget.remoteService.select();
          break;
        case 'up':
          widget.remoteService.up();
          break;
        case 'down':
          widget.remoteService.down();
          break;
        case 'left':
          widget.remoteService.left();
          break;
        case 'right':
          widget.remoteService.right();
          break;
        case 'volume_up':
          widget.remoteService.volumeUp();
          break;
        case 'volume_down':
          widget.remoteService.volumeDown();
          break;
        case 'mute':
          widget.remoteService.mute();
          break;
        case 'power':
          widget.remoteService.power();
          break;
        case 'play_pause':
          widget.remoteService.playPause();
          break;
        case 'previous':
          widget.remoteService.previous();
          break;
        case 'next':
          widget.remoteService.next();
          break;
        case 'stop':
          widget.remoteService.stop();
          break;
        default:
          _showMessage('This saved command is unavailable.');
          return;
      }

      _showMessage('${control.name} command sent.');
    } catch (_) {
      _showMessage('Unable to send command. Check your connection.');
    }
  }

  Future<void> _showAddDialog() async {
    String selectedAction = 'home';
    final nameController = TextEditingController();

    final result = await showDialog<_SavedControlInput>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: _surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: const BorderSide(color: _border),
              ),
              title: const Text(
                'Add Saved Control',
                style: TextStyle(
                  color: _text,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Control name',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: nameController,
                    style: const TextStyle(color: _text),
                    decoration: _inputDecoration('e.g. Open Home'),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'Remote command',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedAction,
                    dropdownColor: _surfaceLight,
                    style: const TextStyle(color: _text, fontSize: 13),
                    decoration: _inputDecoration('Select command'),
                    items: _actions.entries.map((entry) {
                      return DropdownMenuItem<String>(
                        value: entry.key,
                        child: Text(entry.value.name),
                      );
                    }).toList(),
                    onChanged: (value) {
                      if (value == null) return;
                      setDialogState(() {
                        selectedAction = value;
                      });
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Cancel', style: TextStyle(color: _muted)),
                ),
                FilledButton(
                  onPressed: () {
                    final name = nameController.text.trim();
                    if (name.isEmpty) return;

                    Navigator.pop(
                      dialogContext,
                      _SavedControlInput(name: name, actionId: selectedAction),
                    );
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: _text,
                    foregroundColor: _background,
                  ),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    nameController.dispose();

    if (result == null) return;

    final control = SavedControl(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: result.name,
      actionId: result.actionId,
    );

    await _storage.addControl(control);

    if (!mounted) return;

    setState(() {
      _controls.add(control);
    });

    _showMessage('${control.name} saved.');
  }

  Future<void> _renameControl(SavedControl control) async {
    final controller = TextEditingController(text: control.name);

    final newName = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: _border),
          ),
          title: const Text('Rename Control', style: TextStyle(color: _text)),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(color: _text),
            decoration: _inputDecoration('Control name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel', style: TextStyle(color: _muted)),
            ),
            FilledButton(
              onPressed: () {
                final value = controller.text.trim();
                if (value.isEmpty) return;
                Navigator.pop(dialogContext, value);
              },
              style: FilledButton.styleFrom(
                backgroundColor: _text,
                foregroundColor: _background,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (newName == null || newName.isEmpty) return;

    final updated = SavedControl(
      id: control.id,
      name: newName,
      actionId: control.actionId,
    );

    await _storage.updateControl(updated);

    if (!mounted) return;

    setState(() {
      final index = _controls.indexWhere((item) => item.id == control.id);

      if (index != -1) {
        _controls[index] = updated;
      }
    });

    _showMessage('Control renamed.');
  }

  Future<void> _deleteControl(SavedControl control) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: _border),
          ),
          title: const Text('Delete Control?', style: TextStyle(color: _text)),
          content: Text(
            'Remove "${control.name}" from your saved controls?',
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel', style: TextStyle(color: _muted)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete', style: TextStyle(color: _text)),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    await _storage.deleteControl(control.id);

    if (!mounted) return;

    setState(() {
      _controls.removeWhere((item) => item.id == control.id);
    });

    _showMessage('Control deleted.');
  }

  InputDecoration _inputDecoration(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: _muted),
      filled: true,
      fillColor: _background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(11),
        borderSide: const BorderSide(color: _text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: _text),
        ),
        title: const Text(
          'Saved Controls',
          style: TextStyle(
            color: _text,
            fontSize: 19,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _showAddDialog,
            icon: const Icon(Icons.add_rounded, color: _text, size: 27),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: _text))
          : _controls.isEmpty
          ? _buildEmptyState()
          : _buildControlsList(),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: const BoxDecoration(
                color: _surfaceLight,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.bookmark_border_rounded,
                color: _text,
                size: 35,
              ),
            ),
            const SizedBox(height: 20),
            const Text(
              'No saved controls yet',
              style: TextStyle(
                color: _text,
                fontSize: 17,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Save your frequently used TV commands\nfor quick access.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _muted, fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _showAddDialog,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add your first control'),
              style: FilledButton.styleFrom(
                backgroundColor: _text,
                foregroundColor: _background,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildControlsList() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
      children: [
        const Text(
          'YOUR SHORTCUTS',
          style: TextStyle(
            color: _muted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 16),
        for (final control in _controls) _buildControlCard(control),
      ],
    );
  }

  Widget _buildControlCard(SavedControl control) {
    final info = _actions[control.actionId];

    return Container(
      margin: const EdgeInsets.only(bottom: 11),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          const SizedBox(width: 14),
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: _surfaceLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              info?.icon ?? Icons.control_camera_rounded,
              color: _text,
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: () => _executeControl(control),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      control.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _text,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      info?.name ?? 'Remote command',
                      style: const TextStyle(color: _muted, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: () => _executeControl(control),
            tooltip: 'Run command',
            icon: const Icon(
              Icons.play_circle_outline_rounded,
              color: _text,
              size: 25,
            ),
          ),
          PopupMenuButton<String>(
            color: _surfaceLight,
            icon: const Icon(Icons.more_vert_rounded, color: _muted),
            onSelected: (value) {
              if (value == 'rename') {
                _renameControl(control);
              } else if (value == 'delete') {
                _deleteControl(control);
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'rename',
                child: Row(
                  children: [
                    Icon(Icons.edit_outlined, color: _text, size: 18),
                    SizedBox(width: 10),
                    Text('Rename', style: TextStyle(color: _text)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline_rounded, color: _text, size: 18),
                    SizedBox(width: 10),
                    Text('Delete', style: TextStyle(color: _text)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _ActionInfo {
  final String name;
  final IconData icon;

  const _ActionInfo(this.name, this.icon);
}

class _SavedControlInput {
  final String name;
  final String actionId;

  const _SavedControlInput({required this.name, required this.actionId});
}
