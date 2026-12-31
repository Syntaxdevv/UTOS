import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:pointycastle/asymmetric/api.dart';

class PairingSecretService {
  Uint8List calculateDigest({
    required RSAPublicKey clientPublicKey,
    required RSAPublicKey serverPublicKey,
    required String pairingCode,
  }) {
    if (!RegExp(r'^[0-9A-Fa-f]{6}$').hasMatch(pairingCode)) {
      throw const FormatException(
        'Pairing code must contain exactly 6 hexadecimal characters.',
      );
    }

    final clientModulus = _bigIntToBytes(clientPublicKey.modulus!);

    final clientExponent = _bigIntToBytes(clientPublicKey.exponent!);

    final serverModulus = _bigIntToBytes(serverPublicKey.modulus!);

    final serverExponent = _bigIntToBytes(serverPublicKey.exponent!);

    final codeBytes = _hexToBytes(pairingCode.substring(2));

    final input = <int>[
      ...clientModulus,
      ...clientExponent,
      ...serverModulus,
      ...serverExponent,
      ...codeBytes,
    ];

    return Uint8List.fromList(sha256.convert(input).bytes);
  }

  Uint8List createSecret({
    required RSAPublicKey clientPublicKey,
    required RSAPublicKey serverPublicKey,
    required String pairingCode,
  }) {
    final digest = calculateDigest(
      clientPublicKey: clientPublicKey,
      serverPublicKey: serverPublicKey,
      pairingCode: pairingCode,
    );

    final expectedChecksum = int.parse(pairingCode.substring(0, 2), radix: 16);

    if (digest[0] != expectedChecksum) {
      throw const FormatException('Invalid pairing code.');
    }

    return digest;
  }

  Uint8List _bigIntToBytes(BigInt value) {
    if (value < BigInt.zero) {
      throw ArgumentError('RSA public key values cannot be negative.');
    }

    if (value == BigInt.zero) {
      return Uint8List.fromList([0]);
    }

    var hex = value.toRadixString(16);

    if (hex.length.isOdd) {
      hex = '0$hex';
    }

    return _hexToBytes(hex);
  }

  Uint8List _hexToBytes(String hex) {
    if (hex.length.isOdd || !RegExp(r'^[0-9A-Fa-f]*$').hasMatch(hex)) {
      throw const FormatException('Invalid hexadecimal value.');
    }

    final result = <int>[];

    for (var i = 0; i < hex.length; i += 2) {
      result.add(int.parse(hex.substring(i, i + 2), radix: 16));
    }

    return Uint8List.fromList(result);
  }
}
