import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/asymmetric/api.dart';
import 'package:utos/services/pairing/pairing_secret_service.dart';

void main() {
  late PairingSecretService service;

  late RSAPublicKey clientKey;
  late RSAPublicKey serverKey;

  setUp(() {
    service = PairingSecretService();

    clientKey = RSAPublicKey(
      BigInt.parse('123456789012345678901234567890'),
      BigInt.from(65537),
    );

    serverKey = RSAPublicKey(
      BigInt.parse('987654321098765432109876543210'),
      BigInt.from(65537),
    );
  });

  group('PairingSecretService', () {
    test('calculates a 32-byte SHA-256 digest', () {
      final digest = service.calculateDigest(
        clientPublicKey: clientKey,
        serverPublicKey: serverKey,
        pairingCode: 'A1B2C3',
      );

      expect(digest, hasLength(32));
    });

    test('produces a deterministic digest', () {
      final first = service.calculateDigest(
        clientPublicKey: clientKey,
        serverPublicKey: serverKey,
        pairingCode: 'A1B2C3',
      );

      final second = service.calculateDigest(
        clientPublicKey: clientKey,
        serverPublicKey: serverKey,
        pairingCode: 'A1B2C3',
      );

      expect(first, orderedEquals(second));
    });

    test('rejects pairing codes with invalid length', () {
      expect(
        () => service.calculateDigest(
          clientPublicKey: clientKey,
          serverPublicKey: serverKey,
          pairingCode: 'A1B2',
        ),
        throwsFormatException,
      );
    });

    test('rejects pairing codes containing non-hex characters', () {
      expect(
        () => service.calculateDigest(
          clientPublicKey: clientKey,
          serverPublicKey: serverKey,
          pairingCode: 'XYZ123',
        ),
        throwsFormatException,
      );
    });

    test('rejects an incorrect pairing checksum', () {
      expect(
        () => service.createSecret(
          clientPublicKey: clientKey,
          serverPublicKey: serverKey,
          pairingCode: '000000',
        ),
        throwsFormatException,
      );
    });
  });
}
