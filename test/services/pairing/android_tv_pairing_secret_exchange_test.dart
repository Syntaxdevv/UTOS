import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/asymmetric/api.dart';

import 'package:utos/services/pairing/android_tv_pairing_protocol.dart';
import 'package:utos/services/pairing/pairing_secret_service.dart';
import 'package:utos/services/protocol/messages/polo.pb.dart';

class FakePairingSecretService extends PairingSecretService {
  @override
  Uint8List createSecret({
    required RSAPublicKey clientPublicKey,
    required RSAPublicKey serverPublicKey,
    required String pairingCode,
  }) {
    return Uint8List.fromList([1, 2, 3, 4]);
  }
}

void main() {
  late AndroidTvPairingProtocol protocol;

  final testKey = RSAPublicKey(BigInt.from(3233), BigInt.from(17));

  OuterMessage tvMessage({
    OuterMessage_Status status = OuterMessage_Status.STATUS_OK,
    void Function(OuterMessage)? configure,
  }) {
    final message = OuterMessage(protocolVersion: 2, status: status);

    configure?.call(message);

    return message;
  }

  void prepareProtocol() {
    protocol.start(clientName: 'UTOS');

    protocol.handleIncoming(
      tvMessage(
        configure: (message) {
          message.pairingRequestAck = PairingRequestAck();
        },
      ),
    );

    protocol.handleIncoming(
      tvMessage(
        configure: (message) {
          message.options = Options(
            outputEncodings: [
              Options_Encoding(
                type: Options_Encoding_EncodingType.ENCODING_TYPE_HEXADECIMAL,
                symbolLength: 6,
              ),
            ],
          );
        },
      ),
    );

    protocol.handleIncoming(
      tvMessage(
        configure: (message) {
          message.configurationAck = ConfigurationAck();
        },
      ),
    );
  }

  void submitValidCode() {
    protocol.submitPairingCode(
      pairingCode: '123456',
      clientPublicKey: testKey,
      serverPublicKey: testKey,
    );
  }

  setUp(() {
    protocol = AndroidTvPairingProtocol(
      secretService: FakePairingSecretService(),
    );
  });

  group('Secret Exchange', () {
    test('sends Secret after receiving pairing code', () {
      prepareProtocol();

      final message = protocol.submitPairingCode(
        pairingCode: '123456',
        clientPublicKey: testKey,
        serverPublicKey: testKey,
      );

      expect(message.hasSecret(), isTrue);
      expect(message.secret.secret, [1, 2, 3, 4]);

      expect(protocol.stage, PairingProtocolStage.waitingForSecretAck);
    });

    test('rejects pairing code before configuration ACK', () {
      protocol.start(clientName: 'UTOS');

      expect(() => submitValidCode(), throwsStateError);
    });

    test('accepts valid SecretAck', () {
      prepareProtocol();
      submitValidCode();

      protocol.handleSecretAck(
        tvMessage(
          configure: (message) {
            message.secretAck = SecretAck(secret: [1, 2, 3, 4]);
          },
        ),
      );

      expect(protocol.isCompleted, isTrue);
      expect(protocol.stage, PairingProtocolStage.completed);
    });

    test('rejects response without SecretAck', () {
      prepareProtocol();
      submitValidCode();

      expect(
        () => protocol.handleSecretAck(tvMessage()),
        throwsFormatException,
      );

      expect(protocol.stage, PairingProtocolStage.failed);
    });

    test('rejects SecretAck with unsuccessful status', () {
      prepareProtocol();
      submitValidCode();

      expect(
        () => protocol.handleSecretAck(
          tvMessage(
            status: OuterMessage_Status.STATUS_BAD_SECRET,
            configure: (message) {
              message.secretAck = SecretAck(secret: [1, 2, 3, 4]);
            },
          ),
        ),
        throwsFormatException,
      );

      expect(protocol.stage, PairingProtocolStage.failed);
    });

    test('rejects SecretAck when not waiting for it', () {
      prepareProtocol();

      expect(
        () => protocol.handleSecretAck(
          tvMessage(
            configure: (message) {
              message.secretAck = SecretAck(secret: [1, 2, 3, 4]);
            },
          ),
        ),
        throwsStateError,
      );
    });
  });
}
