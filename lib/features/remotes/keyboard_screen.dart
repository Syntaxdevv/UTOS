import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/remote/android_tv_remote_service.dart';
import '../../services/protocol/messages/remotemessage.pb.dart';

class KeyboardScreen extends StatefulWidget {
  final AndroidTvRemoteService remoteService;

  const KeyboardScreen({super.key, required this.remoteService});

  @override
  State<KeyboardScreen> createState() => _KeyboardScreenState();
}

class _QuickPhrase {
  final String id;
  String title;
  String text;
  String category;
  bool favorite;

  _QuickPhrase({
    required this.id,
    required this.title,
    required this.text,
    required this.category,
    this.favorite = false,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'text': text,
    'category': category,
    'favorite': favorite,
  };

  factory _QuickPhrase.fromJson(Map<String, dynamic> json) {
    return _QuickPhrase(
      id: json['id']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      category: json['category']?.toString() ?? 'General',
      favorite: json['favorite'] == true,
    );
  }
}

class _KeyboardScreenState extends State<KeyboardScreen> {
  static const _storageKey = 'utos_quick_phrases_v1';

  static const _background = Color(0xFF080808);
  static const _surface = Color(0xFF151515);
  static const _border = Color(0xFF292929);
  static const _textColor = Color(0xFFFFFFFF);
  static const _muted = Color(0xFF888888);
  static const _secondarySurface = Color(0xFF202020);

  static final List<_QuickPhrase> _defaults = [
    _QuickPhrase(
      id: 'default_1',
      title: 'YouTube',
      text: 'YouTube',
      category: 'Apps',
    ),
    _QuickPhrase(
      id: 'default_2',
      title: 'Netflix',
      text: 'Netflix',
      category: 'Apps',
    ),
    _QuickPhrase(
      id: 'default_3',
      title: 'Google',
      text: 'Google',
      category: 'Search',
    ),
    _QuickPhrase(
      id: 'default_4',
      title: 'Hello',
      text: 'Hello!',
      category: 'General',
    ),
    _QuickPhrase(
      id: 'default_5',
      title: 'Search',
      text: 'Search for ',
      category: 'Search',
    ),
    _QuickPhrase(
      id: 'default_6',
      title: 'Website',
      text: 'www.',
      category: 'General',
    ),
  ];

  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();

  List<_QuickPhrase> _phrases = [];

  bool _isLoading = true;
  bool _isSending = false;
  bool _numericMode = false;

  AndroidTvRemoteService get _remote => widget.remoteService;

  @override
  void initState() {
    super.initState();
    _loadPhrases();
  }

  Future<void> _loadPhrases() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_storageKey);

      if (saved == null) {
        _phrases = _defaults.map(_copyPhrase).toList();
        await _savePhrases();
      } else {
        final decoded = jsonDecode(saved) as List<dynamic>;

        _phrases = decoded
            .whereType<Map<String, dynamic>>()
            .map(_QuickPhrase.fromJson)
            .toList();
      }
    } catch (_) {
      _phrases = _defaults.map(_copyPhrase).toList();
    }

    if (!mounted) return;

    setState(() {
      _isLoading = false;
    });
  }

  _QuickPhrase _copyPhrase(_QuickPhrase phrase) {
    return _QuickPhrase(
      id: phrase.id,
      title: phrase.title,
      text: phrase.text,
      category: phrase.category,
      favorite: phrase.favorite,
    );
  }

  Future<void> _savePhrases() async {
    final prefs = await SharedPreferences.getInstance();

    final encoded = jsonEncode(
      _phrases.map((phrase) => phrase.toJson()).toList(),
    );

    await prefs.setString(_storageKey, encoded);
  }

  void _insertPhrase(String text) {
    final current = _controller.value;
    final selection = current.selection;

    final start = selection.isValid ? selection.start : current.text.length;
    final end = selection.isValid ? selection.end : current.text.length;

    final updatedText = current.text.replaceRange(start, end, text);
    final cursorPosition = start + text.length;

    _controller.value = TextEditingValue(
      text: updatedText,
      selection: TextSelection.collapsed(offset: cursorPosition),
    );

    _focusNode.requestFocus();
    setState(() {});
  }

  void _clearText() {
    _controller.clear();
    _focusNode.requestFocus();
    setState(() {});
  }

  void _submitText() {
    if (_isSending || !_remote.isReady) {
      return;
    }

    final text = _controller.text;

    if (text.isNotEmpty && (!_remote.isImeSupported || !_remote.canSendText)) {
      _showMessage('Text input is not supported by this TV.');
      return;
    }

    try {
      setState(() => _isSending = true);

      if (text.isNotEmpty) {
        _remote.sendText(text);
      }

      _remote.sendKey(RemoteKeyCode.KEYCODE_ENTER);

      if (!mounted) return;

      setState(() => _isSending = false);
      _focusNode.requestFocus();
    } catch (_) {
      if (!mounted) return;

      setState(() => _isSending = false);
      _showMessage('Unable to send text to your TV.');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: _secondarySurface,
      ),
    );
  }

  Future<void> _openPhraseManager() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (context) {
        return _PhraseManager(
          phrases: _phrases,
          onAdd: _addPhrase,
          onEdit: _editPhrase,
          onDelete: _deletePhrase,
          onToggleFavorite: _toggleFavorite,
          onInsert: (phrase) {
            Navigator.pop(context);
            _insertPhrase(phrase.text);
          },
          onRestoreDefaults: _restoreDefaults,
        );
      },
    );

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _addPhrase(String title, String text, String category) async {
    final phrase = _QuickPhrase(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      text: text,
      category: category,
    );

    setState(() {
      _phrases.add(phrase);
    });

    await _savePhrases();
  }

  Future<void> _editPhrase(
    _QuickPhrase phrase,
    String title,
    String text,
    String category,
  ) async {
    setState(() {
      phrase.title = title;
      phrase.text = text;
      phrase.category = category;
    });

    await _savePhrases();
  }

  Future<void> _deletePhrase(_QuickPhrase phrase) async {
    setState(() {
      _phrases.removeWhere((item) => item.id == phrase.id);
    });

    await _savePhrases();
  }

  Future<void> _toggleFavorite(_QuickPhrase phrase) async {
    setState(() {
      phrase.favorite = !phrase.favorite;
    });

    await _savePhrases();
  }

  Future<void> _restoreDefaults() async {
    setState(() {
      _phrases = _defaults.map(_copyPhrase).toList();
    });

    await _savePhrases();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final favoritePhrases = _phrases
        .where((phrase) => phrase.favorite)
        .take(6)
        .toList();

    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: _textColor,
            size: 24,
          ),
        ),
        title: const Text(
          'Keyboard',
          style: TextStyle(
            color: _textColor,
            fontSize: 19,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          IconButton(
            onPressed: _openPhraseManager,
            tooltip: 'Manage Quick Text',
            icon: const Icon(Icons.tune_rounded, color: _muted, size: 21),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
          children: [
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _remote.isReady
                        ? const Color(0xFFBDBDBD)
                        : const Color(0xFF555555),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _remote.isReady ? 'TV connected' : 'TV disconnected',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
                const Spacer(),
                Text(
                  '${_controller.text.length}/256',
                  style: const TextStyle(color: _muted, fontSize: 12),
                ),
              ],
            ),

            const SizedBox(height: 14),

            TextField(
              controller: _controller,
              focusNode: _focusNode,
              autofocus: true,
              enabled: !_isSending,
              maxLength: 256,
              maxLines: 4,
              minLines: 3,
              keyboardType: _numericMode
                  ? TextInputType.number
                  : TextInputType.text,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submitText(),
              style: const TextStyle(
                color: _textColor,
                fontSize: 16,
                height: 1.5,
              ),
              cursorColor: Colors.white,
              decoration: InputDecoration(
                hintText: 'Type something for your TV...',
                hintStyle: const TextStyle(color: _muted, fontSize: 14),
                counterText: '',
                filled: true,
                fillColor: _surface,
                contentPadding: const EdgeInsets.all(18),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: _border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFF777777)),
                ),
              ),
            ),

            const SizedBox(height: 8),

            Row(
              children: [
                TextButton.icon(
                  onPressed: _isSending ? null : _clearText,
                  icon: const Icon(Icons.close_rounded, size: 17),
                  label: const Text('Clear'),
                  style: TextButton.styleFrom(
                    foregroundColor: _muted,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _numericMode = !_numericMode;
                    });

                    _focusNode.requestFocus();
                  },
                  icon: const Icon(Icons.dialpad_rounded, size: 17),
                  label: Text(_numericMode ? 'ABC Mode' : '123 Mode'),
                  style: TextButton.styleFrom(
                    foregroundColor: _muted,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 26),

            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Quick Text',
                    style: TextStyle(
                      color: _textColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _openPhraseManager,
                  style: TextButton.styleFrom(foregroundColor: _muted),
                  child: const Text('Manage'),
                ),
              ],
            ),

            const SizedBox(height: 10),

            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                ),
              )
            else if (favoritePhrases.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _border),
                ),
                child: const Text(
                  'No favorite phrases yet.',
                  style: TextStyle(color: _muted, fontSize: 13),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: favoritePhrases.map((phrase) {
                  return ActionChip(
                    onPressed: () => _insertPhrase(phrase.text),
                    backgroundColor: _surface,
                    side: const BorderSide(color: _border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    avatar: const Icon(
                      Icons.star_rounded,
                      size: 15,
                      color: Colors.white,
                    ),
                    label: Text(
                      phrase.title,
                      style: const TextStyle(color: _textColor, fontSize: 13),
                    ),
                  );
                }).toList(),
              ),

            const SizedBox(height: 30),

            SizedBox(
              height: 54,
              child: FilledButton.icon(
                onPressed: _isSending ? null : _submitText,
                icon: _isSending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          color: Colors.black,
                          strokeWidth: 2,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 19),
                label: Text(
                  _isSending ? 'Sending...' : 'Send to TV',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: Colors.black,
                  disabledBackgroundColor: const Color(0xFF777777),
                  disabledForegroundColor: Colors.black,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(13),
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

class _PhraseManager extends StatefulWidget {
  final List<_QuickPhrase> phrases;

  final Future<void> Function(String, String, String) onAdd;

  final Future<void> Function(_QuickPhrase, String, String, String) onEdit;

  final Future<void> Function(_QuickPhrase) onDelete;
  final Future<void> Function(_QuickPhrase) onToggleFavorite;
  final ValueChanged<_QuickPhrase> onInsert;
  final Future<void> Function() onRestoreDefaults;

  const _PhraseManager({
    required this.phrases,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.onToggleFavorite,
    required this.onInsert,
    required this.onRestoreDefaults,
  });

  @override
  State<_PhraseManager> createState() => _PhraseManagerState();
}

class _PhraseManagerState extends State<_PhraseManager> {
  static const _background = Color(0xFF151515);
  static const _surface = Color(0xFF202020);
  static const _border = Color(0xFF303030);
  static const _textColor = Colors.white;
  static const _muted = Color(0xFF888888);

  final TextEditingController _searchController = TextEditingController();

  String _search = '';

  static const _categories = ['General', 'Search', 'Apps', 'Personal', 'Other'];

  Future<void> _showPhraseDialog([_QuickPhrase? phrase]) async {
    final titleController = TextEditingController(text: phrase?.title ?? '');

    final textController = TextEditingController(text: phrase?.text ?? '');

    String category = phrase?.category ?? 'General';

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: _background,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: _border),
              ),
              title: Text(
                phrase == null ? 'Add Quick Text' : 'Edit Quick Text',
                style: const TextStyle(
                  color: _textColor,
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                ),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      style: const TextStyle(color: _textColor),
                      decoration: _dialogInputDecoration(
                        'Title',
                        'Example: My YouTube',
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: textController,
                      maxLines: 3,
                      style: const TextStyle(color: _textColor),
                      decoration: _dialogInputDecoration(
                        'Text to insert',
                        'Enter your phrase',
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      dropdownColor: _surface,
                      style: const TextStyle(color: _textColor, fontSize: 14),
                      decoration: _dialogInputDecoration('Category', ''),
                      items: _categories.map((item) {
                        return DropdownMenuItem<String>(
                          value: item,
                          child: Text(item),
                        );
                      }).toList(),
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() {
                            category = value;
                          });
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    Navigator.pop(dialogContext, false);
                  },
                  child: const Text('Cancel', style: TextStyle(color: _muted)),
                ),
                FilledButton(
                  onPressed: () {
                    if (titleController.text.trim().isEmpty ||
                        textController.text.trim().isEmpty) {
                      return;
                    }

                    Navigator.pop(dialogContext, true);
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                  ),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == true) {
      final title = titleController.text.trim();
      final text = textController.text.trim();

      if (phrase == null) {
        await widget.onAdd(title, text, category);
      } else {
        await widget.onEdit(phrase, title, text, category);
      }

      if (mounted) {
        setState(() {});
      }
    }

    titleController.dispose();
    textController.dispose();
  }

  InputDecoration _dialogInputDecoration(String label, String hint) {
    return InputDecoration(
      labelText: label,
      hintText: hint.isEmpty ? null : hint,
      labelStyle: const TextStyle(color: _muted),
      hintStyle: const TextStyle(color: _muted),
      filled: true,
      fillColor: _surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Colors.white),
      ),
    );
  }

  Future<void> _confirmDelete(_QuickPhrase phrase) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: _background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: _border),
          ),
          title: const Text(
            'Delete Quick Text?',
            style: TextStyle(color: _textColor),
          ),
          content: Text(
            'Delete "${phrase.title}" from your saved phrases?',
            style: const TextStyle(color: _muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel', style: TextStyle(color: _muted)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.white),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await widget.onDelete(phrase);

      if (mounted) {
        setState(() {});
      }
    }
  }

  Future<void> _confirmRestoreDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: _background,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: _border),
          ),
          title: const Text(
            'Restore default phrases?',
            style: TextStyle(color: _textColor),
          ),
          content: const Text(
            'This will replace your current phrases with the default list.',
            style: TextStyle(color: _muted),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel', style: TextStyle(color: _muted)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Restore', style: TextStyle(color: _textColor)),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await widget.onRestoreDefaults();

      if (mounted) {
        setState(() {});
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = widget.phrases.where((phrase) {
      final query = _search.toLowerCase();

      return phrase.title.toLowerCase().contains(query) ||
          phrase.text.toLowerCase().contains(query) ||
          phrase.category.toLowerCase().contains(query);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.78,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFF555555),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),

              const SizedBox(height: 22),

              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Quick Text',
                      style: TextStyle(
                        color: _textColor,
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => _showPhraseDialog(),
                    tooltip: 'Add phrase',
                    icon: const Icon(Icons.add_rounded, color: _textColor),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              TextField(
                controller: _searchController,
                onChanged: (value) {
                  setState(() => _search = value);
                },
                style: const TextStyle(color: _textColor, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Search phrases...',
                  hintStyle: const TextStyle(color: _muted),
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: _muted,
                    size: 20,
                  ),
                  filled: true,
                  fillColor: _surface,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 13,
                    horizontal: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: const BorderSide(color: _border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: const BorderSide(color: _border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: const BorderSide(color: Colors.white),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No phrases found.',
                          style: TextStyle(color: _muted),
                        ),
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) {
                          return const Divider(color: _border, height: 1);
                        },
                        itemBuilder: (context, index) {
                          final phrase = filtered[index];

                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 2,
                              vertical: 3,
                            ),
                            title: Text(
                              phrase.title,
                              style: const TextStyle(
                                color: _textColor,
                                fontWeight: FontWeight.w500,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(
                                '${phrase.category} · ${phrase.text}',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: _muted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            onTap: () => widget.onInsert(phrase),
                            trailing: PopupMenuButton<String>(
                              icon: const Icon(
                                Icons.more_horiz_rounded,
                                color: _muted,
                              ),
                              color: const Color(0xFF202020),
                              onSelected: (value) async {
                                if (value == 'favorite') {
                                  await widget.onToggleFavorite(phrase);

                                  if (mounted) {
                                    setState(() {});
                                  }
                                } else if (value == 'edit') {
                                  await _showPhraseDialog(phrase);
                                } else if (value == 'delete') {
                                  await _confirmDelete(phrase);
                                }
                              },
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: 'favorite',
                                  child: Text(
                                    phrase.favorite
                                        ? 'Remove favorite'
                                        : 'Add favorite',
                                    style: const TextStyle(color: _textColor),
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'edit',
                                  child: Text(
                                    'Edit',
                                    style: TextStyle(color: _textColor),
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text(
                                    'Delete',
                                    style: TextStyle(color: _textColor),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),

              const SizedBox(height: 12),

              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _confirmRestoreDefaults,
                  icon: const Icon(Icons.restore_rounded, size: 18),
                  label: const Text('Restore default phrases'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _muted,
                    side: const BorderSide(color: _border),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
