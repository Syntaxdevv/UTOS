import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class PairedDeviceStorage {
  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static const String _storageKey = 'utos_paired_devices';

  Future<void> saveDevice({
    required String name,
    required String host,
    required int port,
    required String certificate,
    required String privateKey,
    String? serverCertificate,
  }) async {
    final devices = await getDevices();

    devices.removeWhere((device) => device['host'] == host);

    devices.add({
      'name': name,
      'host': host,
      'port': port,
      'certificate': certificate,
      'privateKey': privateKey,
      'serverCertificate': serverCertificate,
    });

    await _storage.write(key: _storageKey, value: jsonEncode(devices));
  }

  Future<List<Map<String, dynamic>>> getDevices() async {
    final data = await _storage.read(key: _storageKey);

    if (data == null || data.isEmpty) {
      return [];
    }

    try {
      final decoded = jsonDecode(data) as List;

      return decoded.map((item) => Map<String, dynamic>.from(item)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>?> getDevice(String host) async {
    final devices = await getDevices();

    for (final device in devices) {
      if (device['host'] == host) {
        return device;
      }
    }

    return null;
  }

  Future<void> updateDeviceName({
    required String host,
    required String name,
  }) async {
    final devices = await getDevices();

    final index = devices.indexWhere((device) => device['host'] == host);

    if (index == -1) {
      return;
    }

    devices[index]['name'] = name.trim();

    await _storage.write(key: _storageKey, value: jsonEncode(devices));
  }

  Future<void> removeDevice(String host) async {
    final devices = await getDevices();

    devices.removeWhere((device) => device['host'] == host);

    await _storage.write(key: _storageKey, value: jsonEncode(devices));
  }

  Future<void> clearDevices() async {
    await _storage.delete(key: _storageKey);
  }
}
