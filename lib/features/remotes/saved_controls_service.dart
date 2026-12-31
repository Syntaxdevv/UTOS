import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class SavedControl {
  final String id;
  final String name;
  final String actionId;

  const SavedControl({
    required this.id,
    required this.name,
    required this.actionId,
  });

  Map<String, dynamic> toJson() {
    return {'id': id, 'name': name, 'actionId': actionId};
  }

  factory SavedControl.fromJson(Map<String, dynamic> json) {
    return SavedControl(
      id: json['id'] as String,
      name: json['name'] as String,
      actionId: json['actionId'] as String,
    );
  }
}

class SavedControlsService {
  static const String _storageKey = 'utos_saved_controls';

  Future<List<SavedControl>> getControls() async {
    final preferences = await SharedPreferences.getInstance();
    final stored = preferences.getString(_storageKey);

    if (stored == null || stored.isEmpty) {
      return [];
    }

    try {
      final decoded = jsonDecode(stored) as List<dynamic>;

      return decoded
          .map(
            (item) =>
                SavedControl.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveControls(List<SavedControl> controls) async {
    final preferences = await SharedPreferences.getInstance();

    final encoded = jsonEncode(
      controls.map((control) => control.toJson()).toList(),
    );

    await preferences.setString(_storageKey, encoded);
  }

  Future<void> addControl(SavedControl control) async {
    final controls = await getControls();

    controls.add(control);

    await saveControls(controls);
  }

  Future<void> updateControl(SavedControl updated) async {
    final controls = await getControls();

    final index = controls.indexWhere((control) => control.id == updated.id);

    if (index == -1) return;

    controls[index] = updated;

    await saveControls(controls);
  }

  Future<void> deleteControl(String id) async {
    final controls = await getControls();

    controls.removeWhere((control) => control.id == id);

    await saveControls(controls);
  }
}
