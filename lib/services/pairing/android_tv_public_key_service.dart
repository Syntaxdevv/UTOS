import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';

class AndroidTvPublicKeyService {
  RSAPublicKey extractRsaPublicKey(String certificatePem) {
    if (certificatePem.trim().isEmpty) {
      throw const FormatException('Certificate cannot be empty.');
    }

    if (!certificatePem.contains('-----BEGIN CERTIFICATE-----') ||
        !certificatePem.contains('-----END CERTIFICATE-----')) {
      throw const FormatException('Invalid X.509 certificate PEM format.');
    }

    try {
      final certificate = X509Utils.x509CertificateFromPem(certificatePem);

      final tbsCertificate = certificate.tbsCertificate;

      if (tbsCertificate == null) {
        throw const FormatException('Certificate does not contain TBS data.');
      }

      final publicKeyHex = tbsCertificate.subjectPublicKeyInfo.bytes;

      if (publicKeyHex == null || publicKeyHex.isEmpty) {
        throw const FormatException(
          'Certificate does not contain public key data.',
        );
      }

      final publicKeyBytes = HexUtils.decode(publicKeyHex);

      final publicKey = CryptoUtils.rsaPublicKeyFromDERBytes(
        Uint8List.fromList(publicKeyBytes),
      );

      if (publicKey.modulus == null ||
          publicKey.exponent == null ||
          publicKey.modulus! <= BigInt.zero ||
          publicKey.exponent! <= BigInt.zero) {
        throw const FormatException('Invalid RSA public key values.');
      }

      return publicKey;
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException(
        'Unable to extract an RSA public key from the certificate.',
      );
    }
  }
}
