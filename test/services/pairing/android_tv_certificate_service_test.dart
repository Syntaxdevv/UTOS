import 'package:flutter_test/flutter_test.dart';
import 'package:utos/services/pairing/android_tv_certificate_service.dart';

class FakeSecureStorage implements SecureKeyValueStorage {
  final Map<String, String> _data = {};

  @override
  Future<String?> read({required String key}) async {
    return _data[key];
  }

  @override
  Future<void> write({required String key, required String value}) async {
    _data[key] = value;
  }

  @override
  Future<void> delete({required String key}) async {
    _data.remove(key);
  }
}

void main() {
  late FakeSecureStorage storage;
  late AndroidTvCertificateService service;

  setUp(() {
    storage = FakeSecureStorage();

    service = AndroidTvCertificateService(storage: storage);
  });

  group('AndroidTvCertificateService', () {
    test('generates a client identity', () async {
      final identity = await service.getOrCreateIdentity();

      expect(identity.certificatePem, isNotEmpty);
      expect(identity.privateKeyPem, isNotEmpty);
      expect(identity.publicKeyPem, isNotEmpty);

      expect(identity.certificatePem, contains('BEGIN CERTIFICATE'));

      expect(identity.privateKeyPem, contains('PRIVATE KEY'));
    });

    test('stores generated identity', () async {
      final identity = await service.getOrCreateIdentity();

      final storedIdentity = await service.getOrCreateIdentity();

      expect(storedIdentity.certificatePem, identity.certificatePem);

      expect(storedIdentity.privateKeyPem, identity.privateKeyPem);

      expect(storedIdentity.publicKeyPem, identity.publicKeyPem);
    });

    test('reuses the same identity on subsequent calls', () async {
      final first = await service.getOrCreateIdentity();
      final second = await service.getOrCreateIdentity();

      expect(second.certificatePem, first.certificatePem);

      expect(second.privateKeyPem, first.privateKeyPem);

      expect(second.publicKeyPem, first.publicKeyPem);
    });

    test('creates a new identity after clearing storage', () async {
      final first = await service.getOrCreateIdentity();

      await service.clearIdentity();

      final second = await service.getOrCreateIdentity();

      expect(second.certificatePem, isNot(first.certificatePem));

      expect(second.privateKeyPem, isNot(first.privateKeyPem));
    });

    test('clears all stored identity values', () async {
      await service.getOrCreateIdentity();

      await service.clearIdentity();

      final identity = await service.getOrCreateIdentity();

      expect(identity.certificatePem, isNotEmpty);
      expect(identity.privateKeyPem, isNotEmpty);
      expect(identity.publicKeyPem, isNotEmpty);
    });
  });
}
