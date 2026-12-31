import 'package:basic_utils/basic_utils.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class SecureKeyValueStorage {
  Future<String?> read({required String key});

  Future<void> write({required String key, required String value});

  Future<void> delete({required String key});
}

class FlutterSecureKeyValueStorage implements SecureKeyValueStorage {
  const FlutterSecureKeyValueStorage();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  @override
  Future<String?> read({required String key}) {
    return _storage.read(key: key);
  }

  @override
  Future<void> write({required String key, required String value}) {
    return _storage.write(key: key, value: value);
  }

  @override
  Future<void> delete({required String key}) {
    return _storage.delete(key: key);
  }
}

class AndroidTvClientIdentity {
  final String certificatePem;
  final String privateKeyPem;
  final String publicKeyPem;

  const AndroidTvClientIdentity({
    required this.certificatePem,
    required this.privateKeyPem,
    required this.publicKeyPem,
  });
}

class AndroidTvCertificateService {
  static const String _certificateKey = 'utos_client_certificate_pem';

  static const String _privateKey = 'utos_client_private_key_pem';

  static const String _publicKey = 'utos_client_public_key_pem';

  final SecureKeyValueStorage _storage;

  AndroidTvCertificateService({SecureKeyValueStorage? storage})
    : _storage = storage ?? const FlutterSecureKeyValueStorage();

  Future<AndroidTvClientIdentity> getOrCreateIdentity() async {
    final certificate = await _storage.read(key: _certificateKey);

    final privateKey = await _storage.read(key: _privateKey);

    final publicKey = await _storage.read(key: _publicKey);

    if (certificate != null && privateKey != null && publicKey != null) {
      return AndroidTvClientIdentity(
        certificatePem: certificate,
        privateKeyPem: privateKey,
        publicKeyPem: publicKey,
      );
    }

    final keyPair = CryptoUtils.generateRSAKeyPair(keySize: 2048);

    final rsaPrivateKey = keyPair.privateKey as RSAPrivateKey;

    final rsaPublicKey = keyPair.publicKey as RSAPublicKey;

    final csr = X509Utils.generateRsaCsrPem(
      {'CN': 'UTOS'},
      rsaPrivateKey,
      rsaPublicKey,
      signingAlgorithm: 'SHA-256',
    );

    final certificatePem = X509Utils.generateSelfSignedCertificate(
      rsaPrivateKey,
      csr,
      3650,
      serialNumber: DateTime.now().millisecondsSinceEpoch.toString(),
    );

    final privateKeyPem = CryptoUtils.encodeRSAPrivateKeyToPem(rsaPrivateKey);

    final publicKeyPem = CryptoUtils.encodeRSAPublicKeyToPem(rsaPublicKey);

    await _storage.write(key: _certificateKey, value: certificatePem);

    await _storage.write(key: _privateKey, value: privateKeyPem);

    await _storage.write(key: _publicKey, value: publicKeyPem);

    return AndroidTvClientIdentity(
      certificatePem: certificatePem,
      privateKeyPem: privateKeyPem,
      publicKeyPem: publicKeyPem,
    );
  }

  Future<void> clearIdentity() async {
    await _storage.delete(key: _certificateKey);
    await _storage.delete(key: _privateKey);
    await _storage.delete(key: _publicKey);
  }
}
