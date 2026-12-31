import 'package:flutter_test/flutter_test.dart';
import 'package:basic_utils/basic_utils.dart';

import 'package:utos/services/pairing/android_tv_public_key_service.dart';

void main() {
  late AndroidTvPublicKeyService service;

  setUp(() {
    service = AndroidTvPublicKeyService();
  });

  String generateTestCertificate() {
    final keyPair = CryptoUtils.generateRSAKeyPair(keySize: 2048);

    final privateKey = keyPair.privateKey as RSAPrivateKey;
    final publicKey = keyPair.publicKey as RSAPublicKey;

    final csr = X509Utils.generateRsaCsrPem(
      {'CN': 'UTOS Test'},
      privateKey,
      publicKey,
    );

    return X509Utils.generateSelfSignedCertificate(
      privateKey,
      csr,
      365,
      serialNumber: '123456',
    );
  }

  group('AndroidTvPublicKeyService', () {
    test('extracts RSA public key from certificate', () {
      final certificate = generateTestCertificate();

      final publicKey = service.extractRsaPublicKey(certificate);

      expect(publicKey, isA<RSAPublicKey>());
      expect(publicKey.modulus, isNotNull);
      expect(publicKey.exponent, isNotNull);
    });

    test('extracts the same key values from certificate', () {
      final keyPair = CryptoUtils.generateRSAKeyPair(keySize: 2048);

      final privateKey = keyPair.privateKey as RSAPrivateKey;
      final originalPublicKey = keyPair.publicKey as RSAPublicKey;

      final csr = X509Utils.generateRsaCsrPem(
        {'CN': 'UTOS Test'},
        privateKey,
        originalPublicKey,
      );

      final certificate = X509Utils.generateSelfSignedCertificate(
        privateKey,
        csr,
        365,
        serialNumber: '123457',
      );

      final extractedKey = service.extractRsaPublicKey(certificate);

      expect(extractedKey.modulus, originalPublicKey.modulus);

      expect(extractedKey.exponent, originalPublicKey.exponent);
    });

    test('rejects an empty certificate', () {
      expect(() => service.extractRsaPublicKey(''), throwsFormatException);
    });

    test('rejects invalid PEM format', () {
      expect(
        () => service.extractRsaPublicKey('invalid certificate'),
        throwsFormatException,
      );
    });
  });
}
