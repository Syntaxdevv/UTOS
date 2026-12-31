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
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openPhraseManager() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF15171C),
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
    const background = Color(0xFF0B0C0F);
    const textColor = Color(0xFFF3F3F5);
    const muted = Color(0xFF92949D);
    const accent = Color(0xFF6C9EFF);
    const border = Color(0xFF30333B);
    const surface = Color(0xFF191B20);

    final visiblePhrases = _phrases
        .where((phrase) => phrase.favorite)
        .take(6)
        .toList();

    return Scaffold(
      backgroundColor: background,
      appBar: AppBar(
        backgroundColor: background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_rounded,
            color: textColor,
            size: 27,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Keyboard',
          style: TextStyle(
            color: textColor,
            fontSize: 22,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 28),
          children: [
            const Text(
              'Type on your TV',
              style: TextStyle(
                color: textColor,
                fontSize: 19,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Select a text field on your TV first, then type using your phone.',
              style: TextStyle(color: muted, fontSize: 14, height: 1.5),
            ),
            const SizedBox(height: 25),
            TextField(
              controller: _controller,
              focusNode: _focusNode,
              autofocus: true,
              enabled: !_isSending,
              maxLength: 256,
              maxLines: 3,
              minLines: 1,
              keyboardType: _numericMode
                  ? TextInputType.number
                  : TextInputType.text,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submitText(),
              style: const TextStyle(
                color: textColor,
                fontSize: 17,
                height: 1.5,
              ),
              cursorColor: accent,
              decoration: InputDecoration(
                hintText: 'Type something for your TV',
                hintStyle: const TextStyle(color: muted),
                counterText: '',
                filled: true,
                fillColor: surface,
                contentPadding: const EdgeInsets.all(17),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: accent),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _remote.isReady ? 'TV connected' : 'TV disconnected',
                  style: TextStyle(
                    color: _remote.isReady ? Colors.greenAccent : muted,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '${_controller.text.length}/256',
                  style: const TextStyle(color: muted, fontSize: 12),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Quick Text',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: _openPhraseManager,
                  icon: const Icon(Icons.tune_rounded, size: 17),
                  label: const Text('Manage'),
                  style: TextButton.styleFrom(foregroundColor: accent),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_isLoading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (visiblePhrases.isEmpty)
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border),
                ),
                child: const Text(
                  'No favorite phrases yet. Open Manage to add or favorite phrases.',
                  style: TextStyle(color: muted, fontSize: 13),
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 9,
                children: visiblePhrases.map((phrase) {
                  return ActionChip(
                    label: Text(phrase.title),
                    avatar: const Icon(
                      Icons.star_rounded,
                      size: 16,
                      color: accent,
                    ),
                    onPressed: () => _insertPhrase(phrase.text),
                    backgroundColor: surface,
                    side: const BorderSide(color: border),
                    labelStyle: const TextStyle(color: textColor),
                  );
                }).toList(),
              ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSending ? null : _clearText,
                    icon: const Icon(Icons.close_rounded, size: 19),
                    label: const Text('Clear'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: muted,
                      side: const BorderSide(color: border),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      setState(() {
                        _numericMode = !_numericMode;
                      });

                      _focusNode.requestFocus();
                    },
                    icon: Icon(
                      _numericMode
                          ? Icons.keyboard_rounded
                          : Icons.dialpad_rounded,
                      size: 19,
                    ),
                    label: Text(_numericMode ? 'ABC Mode' : '123 Mode'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: accent,
                      side: const BorderSide(color: border),
                      padding: const EdgeInsets.symmetric(vertical: 15),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _isSending ? null : _submitText,
                icon: const Icon(Icons.keyboard_return_rounded),
                label: const Text(
                  'Send to TV',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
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
              backgroundColor: const Color(0xFF191B20),
              title: Text(
                phrase == null ? 'Add Quick Text' : 'Edit Quick Text',
                style: const TextStyle(color: Colors.white),
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: titleController,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Title',
                        hintText: 'Example: My YouTube',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: textController,
                      maxLines: 3,
                      style: const TextStyle(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Text to insert',
                        hintText: 'Enter your phrase',
                      ),
                    ),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: category,
                      dropdownColor: const Color(0xFF22242A),
                      decoration: const InputDecoration(labelText: 'Category'),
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
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    if (titleController.text.trim().isEmpty ||
                        textController.text.trim().isEmpty) {
                      return;
                    }

                    Navigator.pop(dialogContext, true);
                  },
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

  Future<void> _confirmDelete(_QuickPhrase phrase) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF191B20),
          title: const Text(
            'Delete Quick Text?',
            style: TextStyle(color: Colors.white),
          ),
          content: Text(
            'Delete "${phrase.title}" from your saved phrases?',
            style: const TextStyle(color: Color(0xFF92949D)),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(context, false);
              },
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context, true);
              },
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.redAccent),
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
                    color: const Color(0xFF555861),
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Quick Text Manager',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => _showPhraseDialog(),
                    icon: const Icon(
                      Icons.add_circle_outline_rounded,
                      color: Color(0xFF6C9EFF),
                    ),
                    tooltip: 'Add phrase',
                  ),
                ],
              ),
              const SizedBox(height: 5),
              const Text(
                'Save frequently used text and insert it quickly.',
                style: TextStyle(color: Color(0xFF92949D), fontSize: 13),
              ),
              const SizedBox(height: 18),
              TextField(
                controller: _searchController,
                onChanged: (value) {
                  setState(() => _search = value);
                },
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Search phrases...',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: Color(0xFF92949D),
                  ),
                  filled: true,
                  fillColor: const Color(0xFF202228),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: filtered.isEmpty
                    ? const Center(
                        child: Text(
                          'No phrases found.',
                          style: TextStyle(color: Color(0xFF92949D)),
                        ),
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) {
                          return const Divider(
                            color: Color(0xFF30333B),
                            height: 1,
                          );
                        },
                        itemBuilder: (context, index) {
                          final phrase = filtered[index];

                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              phrase.title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            subtitle: Text(
                              '${phrase.category} · ${phrase.text}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFF92949D),
                                fontSize: 12,
                              ),
                            ),
                            onTap: () {
                              widget.onInsert(phrase);
                            },
                            trailing: PopupMenuButton<String>(
                              icon: const Icon(
                                Icons.more_vert_rounded,
                                color: Color(0xFF92949D),
                              ),
                              color: const Color(0xFF25272E),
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
                                    style: const TextStyle(color: Colors.white),
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'edit',
                                  child: Text(
                                    'Edit',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text(
                                    'Delete',
                                    style: TextStyle(color: Colors.redAccent),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (context) {
                      return AlertDialog(
                        backgroundColor: const Color(0xFF191B20),
                        title: const Text(
                          'Restore default phrases?',
                          style: TextStyle(color: Colors.white),
                        ),
                        content: const Text(
                          'This will replace your current phrases with the default list.',
                          style: TextStyle(color: Color(0xFF92949D)),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () {
                              Navigator.pop(context, false);
                            },
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(context, true);
                            },
                            child: const Text('Restore'),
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
                },
                icon: const Icon(Icons.restore_rounded),
                label: const Text('Restore default phrases'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF92949D),
                  side: const BorderSide(color: Color(0xFF30333B)),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
