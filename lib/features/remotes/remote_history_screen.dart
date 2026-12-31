import 'package:material_ui/material_ui.dart';

import '../../services/storage/remote_history_storage.dart';

const Color _background = Color(0xFF050505);
const Color _surface = Color(0xFF151515);
const Color _text = Color(0xFFF5F5F5);
const Color _muted = Color(0xFF929292);
const Color _border = Color(0xFF303030);

class RemoteHistoryScreen extends StatefulWidget {
  const RemoteHistoryScreen({super.key});

  @override
  State<RemoteHistoryScreen> createState() => _RemoteHistoryScreenState();
}

class _RemoteHistoryScreenState extends State<RemoteHistoryScreen> {
  final RemoteHistoryStorage _storage = RemoteHistoryStorage();

  late Future<List<RemoteHistoryEntry>> _historyFuture;

  String _selectedFilter = 'All';

  final List<String> _filters = [
    'All',
    'Navigation',
    'Volume',
    'Media',
    'System',
    'Channel',
  ];

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  void _loadHistory() {
    _historyFuture = _storage.getHistory();
  }

  Future<void> _refreshHistory() async {
    setState(_loadHistory);
    await _historyFuture;
  }

  List<RemoteHistoryEntry> _filterHistory(List<RemoteHistoryEntry> entries) {
    if (_selectedFilter == 'All') return entries;

    return entries.where((entry) => entry.category == _selectedFilter).toList();
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: _surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: const BorderSide(color: _border),
          ),
          title: const Text(
            'Clear Remote History?',
            style: TextStyle(color: _text, fontWeight: FontWeight.w700),
          ),
          content: const Text(
            'All recorded remote activities will be deleted. This cannot be undone.',
            style: TextStyle(color: _muted, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel', style: TextStyle(color: _muted)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'Clear History',
                style: TextStyle(
                  color: Color(0xFFE32636),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    await _storage.clearHistory();

    if (!mounted) return;

    setState(_loadHistory);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Remote history cleared.'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'Navigation':
        return Icons.navigation_rounded;
      case 'Volume':
        return Icons.volume_up_rounded;
      case 'Media':
        return Icons.play_circle_outline_rounded;
      case 'System':
        return Icons.settings_outlined;
      case 'Channel':
        return Icons.live_tv_rounded;
      default:
        return Icons.history_rounded;
    }
  }

  String _formatDate(DateTime date) {
    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);
    final entryDate = DateTime(date.year, date.month, date.day);
    final difference = today.difference(entryDate).inDays;

    if (difference == 0) return 'Today';
    if (difference == 1) return 'Yesterday';

    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    return '${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  String _formatTime(DateTime date) {
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$hour:$minute $period';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        backgroundColor: _background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded, color: _text),
        ),
        title: const Text(
          'Remote History',
          style: TextStyle(
            color: _text,
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Clear history',
            onPressed: _clearHistory,
            icon: const Icon(Icons.delete_outline_rounded, color: _muted),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshHistory,
        color: _text,
        backgroundColor: _surface,
        child: FutureBuilder<List<RemoteHistoryEntry>>(
          future: _historyFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: _text, strokeWidth: 2),
              );
            }

            if (snapshot.hasError) {
              return _buildError();
            }

            final entries = snapshot.data ?? [];
            final filteredEntries = _filterHistory(entries);

            return ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 30),
              children: [
                _buildSummary(entries.length),
                const SizedBox(height: 25),
                _buildFilterHeader(),
                const SizedBox(height: 13),
                _buildFilters(),
                const SizedBox(height: 22),
                if (filteredEntries.isEmpty)
                  _buildEmptyState(entries.isEmpty)
                else
                  ..._buildHistoryList(filteredEntries),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSummary(int total) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(15),
            ),
            child: const Icon(Icons.history_rounded, color: _text, size: 24),
          ),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Recorded Activities',
                  style: TextStyle(color: _muted, fontSize: 11),
                ),
                const SizedBox(height: 5),
                Text(
                  '$total ${total == 1 ? 'activity' : 'activities'}',
                  style: const TextStyle(
                    color: _text,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterHeader() {
    return const Text(
      'FILTER ACTIVITIES',
      style: TextStyle(
        color: _muted,
        fontSize: 10,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.4,
      ),
    );
  }

  Widget _buildFilters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: [
          for (final filter in _filters)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: _FilterChip(
                label: filter,
                selected: _selectedFilter == filter,
                onTap: () {
                  setState(() {
                    _selectedFilter = filter;
                  });
                },
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _buildHistoryList(List<RemoteHistoryEntry> entries) {
    final widgets = <Widget>[];
    String? previousDate;

    for (final entry in entries) {
      final dateLabel = _formatDate(entry.timestamp);

      if (dateLabel != previousDate) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 5, bottom: 12),
            child: Text(
              dateLabel.toUpperCase(),
              style: const TextStyle(
                color: _muted,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
          ),
        );

        previousDate = dateLabel;
      }

      widgets.add(
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _HistoryTile(
            entry: entry,
            icon: _categoryIcon(entry.category),
            time: _formatTime(entry.timestamp),
          ),
        ),
      );
    }

    return widgets;
  }

  Widget _buildEmptyState(bool hasHistory) {
    return Padding(
      padding: const EdgeInsets.only(top: 65),
      child: Column(
        children: [
          Icon(
            hasHistory
                ? Icons.filter_list_off_rounded
                : Icons.history_toggle_off_rounded,
            color: _muted,
            size: 48,
          ),
          const SizedBox(height: 17),
          Text(
            hasHistory ? 'No matching activities' : 'No remote history yet',
            style: const TextStyle(
              color: _text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            hasHistory
                ? 'Try selecting another category.'
                : 'Your remote activities will appear here.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: _muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(25),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, color: _muted, size: 42),
            const SizedBox(height: 14),
            const Text(
              'Unable to load remote history.',
              style: TextStyle(color: _text),
            ),
            const SizedBox(height: 12),
            TextButton(
              onPressed: () {
                setState(_loadHistory);
              },
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? _text : _surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: selected ? _text : _border),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? _background : _muted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  final RemoteHistoryEntry entry;
  final IconData icon;
  final String time;

  const _HistoryTile({
    required this.entry,
    required this.icon,
    required this.time,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(17),
        border: Border.all(color: _border),
      ),
      child: Row(
        children: [
          Container(
            width: 43,
            height: 43,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.055),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: _text, size: 20),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.action,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: _text,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '${entry.deviceName} • ${entry.category}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _muted, fontSize: 10),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            time,
            style: const TextStyle(
              color: _muted,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
