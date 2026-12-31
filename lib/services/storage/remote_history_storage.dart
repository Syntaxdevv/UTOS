
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class RemoteHistoryEntry {
  final String id;
  final String deviceName;
  final String action;
  final String category;
  final DateTime timestamp;

  const RemoteHistoryEntry({
    required this.id,
    required this.deviceName,
    required this.action,
    required this.category,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'deviceName': deviceName,
      'action': action,
      'category': category,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  factory RemoteHistoryEntry.fromJson(Map<String, dynamic> json) {
    return RemoteHistoryEntry(
      id: json['id'] as String,
      deviceName: json['deviceName'] as String,
      action: json['action'] as String,
      category: json['category'] as String,
      timestamp: DateTime.parse(json['timestamp'] as String),
    );
  }
}

class RemoteHistoryStorage {
  static const String _storageKey = 'utos_remote_history_v1';

  Future<List<RemoteHistoryEntry>> getHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_storageKey);

    if (saved == null || saved.isEmpty) {
      return [];
    }

    try {
      final decoded = jsonDecode(saved) as List<dynamic>;

      return decoded
          .map(
            (item) => RemoteHistoryEntry.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList()
        ..sort(
          (a, b) => b.timestamp.compareTo(a.timestamp),
        );
    } catch (_) {
      return [];
    }
  }

  Future<void> addHistory({
    required String deviceName,
    required String action,
    required String category,
  }) async {
    final history = await getHistory();

    final entry = RemoteHistoryEntry(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      deviceName: deviceName,
      action: action,
      category: category,
      timestamp: DateTime.now(),
    );

    history.insert(0, entry);
    final limitedHistory = history.take(200).toList();

    final prefs = await SharedPreferences.getInstance();

    await prefs.setString(
      _storageKey,
      jsonEncode(
        limitedHistory.map((item) => item.toJson()).toList(),
      ),
    );
  }

  Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }
}
