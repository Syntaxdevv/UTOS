import 'package:flutter_test/flutter_test.dart';
import 'package:utos/services/pairing/android_tv_pairing_protocol.dart';
import 'package:utos/services/protocol/messages/polo.pb.dart';

void main() {
  late AndroidTvPairingProtocol protocol;

  OuterMessage tvMessage({
    OuterMessage_Status status = OuterMessage_Status.STATUS_OK,
    int version = AndroidTvPairingProtocol.protocolVersion,
  }) {
    return OuterMessage(protocolVersion: version, status: status);
  }

  setUp(() {
    protocol = AndroidTvPairingProtocol();
  });

  group('AndroidTvPairingProtocol', () {
    test('starts in idle stage', () {
      expect(protocol.stage, PairingProtocolStage.idle);
      expect(protocol.isReadyForPairingCode, isFalse);
    });

    test('creates a pairing request', () {
      final message = protocol.start(clientName: 'UTOS');

      expect(protocol.stage, PairingProtocolStage.waitingForPairingRequestAck);
      expect(message.protocolVersion, 2);
      expect(message.status, OuterMessage_Status.STATUS_OK);
      expect(message.hasPairingRequest(), isTrue);
      expect(message.pairingRequest.serviceName, 'atvremote');
      expect(message.pairingRequest.clientName, 'UTOS');
    });

    test('trims client name', () {
      final message = protocol.start(clientName: ' UTOS ');

      expect(message.pairingRequest.clientName, 'UTOS');
    });

    test('rejects empty client name', () {
      expect(() => protocol.start(clientName: '   '), throwsArgumentError);

      expect(protocol.stage, PairingProtocolStage.idle);
    });

    test('rejects starting twice', () {
      protocol.start(clientName: 'UTOS');

      expect(() => protocol.start(clientName: 'UTOS'), throwsStateError);
    });

    test('accepts PairingRequestAck and sends Options', () {
      protocol.start(clientName: 'UTOS');

      final response = protocol.handleIncoming(
        tvMessage()
          ..pairingRequestAck = PairingRequestAck(serverName: 'TCL TV'),
      );

      expect(response, isNotNull);
      expect(response!.hasOptions(), isTrue);
      expect(protocol.stage, PairingProtocolStage.waitingForOptions);
      expect(response.options.preferredRole, Options_RoleType.ROLE_TYPE_INPUT);
      expect(response.options.inputEncodings, hasLength(1));
      expect(
        response.options.inputEncodings.first.type,
        Options_Encoding_EncodingType.ENCODING_TYPE_HEXADECIMAL,
      );
      expect(response.options.inputEncodings.first.symbolLength, 6);
    });

    test('rejects unexpected message after starting', () {
      protocol.start(clientName: 'UTOS');

      expect(() => protocol.handleIncoming(tvMessage()), throwsFormatException);

      expect(protocol.stage, PairingProtocolStage.failed);
    });

    test('rejects unsupported protocol version', () {
      protocol.start(clientName: 'UTOS');

      expect(
        () => protocol.handleIncoming(
          tvMessage(version: 99)..pairingRequestAck = PairingRequestAck(),
        ),
        throwsFormatException,
      );

      expect(protocol.stage, PairingProtocolStage.failed);
    });

    test('rejects unsuccessful TV status', () {
      protocol.start(clientName: 'UTOS');

      expect(
        () => protocol.handleIncoming(
          tvMessage(status: OuterMessage_Status.STATUS_ERROR)
            ..pairingRequestAck = PairingRequestAck(),
        ),
        throwsFormatException,
      );

      expect(protocol.stage, PairingProtocolStage.failed);
    });

    test('rejects unsupported hexadecimal encoding', () {
      protocol.start(clientName: 'UTOS');

      protocol.handleIncoming(
        tvMessage()..pairingRequestAck = PairingRequestAck(),
      );

      expect(
        () => protocol.handleIncoming(
          tvMessage()
            ..options = Options(
              outputEncodings: [
                Options_Encoding(
                  type: Options_Encoding_EncodingType.ENCODING_TYPE_NUMERIC,
                  symbolLength: 6,
                ),
              ],
            ),
        ),
        throwsFormatException,
      );

      expect(protocol.stage, PairingProtocolStage.failed);
    });

    test('accepts supported hexadecimal encoding', () {
      protocol.start(clientName: 'UTOS');

      protocol.handleIncoming(
        tvMessage()..pairingRequestAck = PairingRequestAck(),
      );

      final response = protocol.handleIncoming(
        tvMessage()
          ..options = Options(
            outputEncodings: [
              Options_Encoding(
                type: Options_Encoding_EncodingType.ENCODING_TYPE_HEXADECIMAL,
                symbolLength: 6,
              ),
            ],
          ),
      );

      expect(response, isNotNull);
      expect(response!.hasConfiguration(), isTrue);
      expect(protocol.stage, PairingProtocolStage.waitingForConfigurationAck);
      expect(
        response.configuration.clientRole,
        Options_RoleType.ROLE_TYPE_INPUT,
      );
      expect(
        response.configuration.encoding.type,
        Options_Encoding_EncodingType.ENCODING_TYPE_HEXADECIMAL,
      );
    });

    test('accepts ConfigurationAck', () {
      protocol.start(clientName: 'UTOS');

      protocol.handleIncoming(
        tvMessage()..pairingRequestAck = PairingRequestAck(),
      );

      protocol.handleIncoming(
        tvMessage()
          ..options = Options(
            outputEncodings: [
              Options_Encoding(
                type: Options_Encoding_EncodingType.ENCODING_TYPE_HEXADECIMAL,
                symbolLength: 6,
              ),
            ],
          ),
      );

      final response = protocol.handleIncoming(
        tvMessage()..configurationAck = ConfigurationAck(),
      );

      expect(response, isNull);
      expect(protocol.isReadyForPairingCode, isTrue);
      expect(protocol.stage, PairingProtocolStage.awaitingPairingCode);
    });

    test('rejects messages while awaiting pairing code', () {
      protocol.start(clientName: 'UTOS');

      protocol.handleIncoming(
        tvMessage()..pairingRequestAck = PairingRequestAck(),
      );

      protocol.handleIncoming(
        tvMessage()
          ..options = Options(
            outputEncodings: [
              Options_Encoding(
                type: Options_Encoding_EncodingType.ENCODING_TYPE_HEXADECIMAL,
                symbolLength: 6,
              ),
            ],
          ),
      );

      protocol.handleIncoming(
        tvMessage()..configurationAck = ConfigurationAck(),
      );

      expect(() => protocol.handleIncoming(tvMessage()), throwsStateError);

      expect(protocol.stage, PairingProtocolStage.failed);
    });

    test('reset returns protocol to idle', () {
      protocol.start(clientName: 'UTOS');

      protocol.reset();

      expect(protocol.stage, PairingProtocolStage.idle);
      expect(protocol.isReadyForPairingCode, isFalse);
    });
  });
}
