import 'dart:typed_data';

import 'package:pointycastle/asymmetric/api.dart';
import 'package:utos/services/pairing/pairing_secret_service.dart';
import 'package:utos/services/protocol/messages/polo.pb.dart';

enum PairingProtocolStage {
  idle,
  waitingForPairingRequestAck,
  waitingForOptions,
  waitingForConfigurationAck,
  awaitingPairingCode,
  waitingForSecretAck,
  completed,
  failed,
}

class AndroidTvPairingProtocol {
  static const int protocolVersion = 2;
  static const int pairingCodeLength = 6;

  final PairingSecretService _secretService;

  AndroidTvPairingProtocol({PairingSecretService? secretService})
    : _secretService = secretService ?? PairingSecretService();

  PairingProtocolStage _stage = PairingProtocolStage.idle;

  PairingProtocolStage get stage => _stage;

  bool get isReadyForPairingCode =>
      _stage == PairingProtocolStage.awaitingPairingCode;

  bool get isCompleted => _stage == PairingProtocolStage.completed;

  OuterMessage start({required String clientName}) {
    if (_stage != PairingProtocolStage.idle) {
      throw StateError('Pairing protocol has already started.');
    }

    if (clientName.trim().isEmpty) {
      throw ArgumentError('Client name cannot be empty.');
    }

    _stage = PairingProtocolStage.waitingForPairingRequestAck;

    return _createMessage()
      ..pairingRequest = PairingRequest(
        serviceName: 'atvremote',
        clientName: clientName.trim(),
      );
  }

  OuterMessage? handleIncoming(OuterMessage message) {
    if (_stage == PairingProtocolStage.idle ||
        _stage == PairingProtocolStage.failed ||
        _stage == PairingProtocolStage.completed) {
      throw StateError('Pairing protocol is not active.');
    }

    try {
      _validateMessage(message);

      switch (_stage) {
        case PairingProtocolStage.waitingForPairingRequestAck:
          return _handlePairingRequestAck(message);

        case PairingProtocolStage.waitingForOptions:
          return _handleOptions(message);

        case PairingProtocolStage.waitingForConfigurationAck:
          _handleConfigurationAck(message);
          return null;

        case PairingProtocolStage.awaitingPairingCode:
        case PairingProtocolStage.waitingForSecretAck:
          throw StateError('Unexpected incoming message.');

        case PairingProtocolStage.idle:
        case PairingProtocolStage.completed:
        case PairingProtocolStage.failed:
          throw StateError('Invalid pairing protocol state.');
      }
    } catch (_) {
      _stage = PairingProtocolStage.failed;
      rethrow;
    }
  }

  OuterMessage submitPairingCode({
    required String pairingCode,
    required RSAPublicKey clientPublicKey,
    required RSAPublicKey serverPublicKey,
  }) {
    if (!isReadyForPairingCode) {
      throw StateError('Protocol is not ready for a pairing code.');
    }

    try {
      final secret = _secretService.createSecret(
        clientPublicKey: clientPublicKey,
        serverPublicKey: serverPublicKey,
        pairingCode: pairingCode,
      );

      _stage = PairingProtocolStage.waitingForSecretAck;

      return _createMessage()
        ..secret = Secret(secret: Uint8List.fromList(secret));
    } catch (_) {
      _stage = PairingProtocolStage.failed;
      rethrow;
    }
  }

  void handleSecretAck(OuterMessage message) {
    if (_stage != PairingProtocolStage.waitingForSecretAck) {
      throw StateError('Not waiting for SecretAck.');
    }

    try {
      _validateMessage(message);

      if (!message.hasSecretAck()) {
        throw const FormatException('Expected SecretAck from TV.');
      }

      _stage = PairingProtocolStage.completed;
    } catch (_) {
      _stage = PairingProtocolStage.failed;
      rethrow;
    }
  }

  OuterMessage _handlePairingRequestAck(OuterMessage message) {
    if (!message.hasPairingRequestAck()) {
      throw const FormatException('Expected PairingRequestAck from TV.');
    }

    _stage = PairingProtocolStage.waitingForOptions;

    return _createMessage()
      ..options = Options(
        preferredRole: Options_RoleType.ROLE_TYPE_INPUT,
        inputEncodings: [
          Options_Encoding(
            type: Options_Encoding_EncodingType.ENCODING_TYPE_HEXADECIMAL,
            symbolLength: pairingCodeLength,
          ),
        ],
      );
  }

  OuterMessage _handleOptions(OuterMessage message) {
    if (!message.hasOptions()) {
      throw const FormatException('Expected Options from TV.');
    }

    final tvSupportsHexadecimal = message.options.outputEncodings.any(
      (encoding) =>
          encoding.type ==
              Options_Encoding_EncodingType.ENCODING_TYPE_HEXADECIMAL &&
          encoding.symbolLength == pairingCodeLength,
    );

    if (!tvSupportsHexadecimal) {
      throw const FormatException(
        'TV does not advertise six-character hexadecimal pairing.',
      );
    }

    _stage = PairingProtocolStage.waitingForConfigurationAck;

    return _createMessage()
      ..configuration = Configuration(
        encoding: Options_Encoding(
          type: Options_Encoding_EncodingType.ENCODING_TYPE_HEXADECIMAL,
          symbolLength: pairingCodeLength,
        ),
        clientRole: Options_RoleType.ROLE_TYPE_INPUT,
      );
  }

  void _handleConfigurationAck(OuterMessage message) {
    if (!message.hasConfigurationAck()) {
      throw const FormatException('Expected ConfigurationAck from TV.');
    }

    _stage = PairingProtocolStage.awaitingPairingCode;
  }

  void _validateMessage(OuterMessage message) {
    if (message.protocolVersion != protocolVersion) {
      throw FormatException(
        'Unsupported protocol version: ${message.protocolVersion}',
      );
    }

    if (message.status != OuterMessage_Status.STATUS_OK) {
      throw FormatException(
        'TV returned pairing status: ${message.status.value}',
      );
    }
  }

  OuterMessage _createMessage() {
    return OuterMessage(
      protocolVersion: protocolVersion,
      status: OuterMessage_Status.STATUS_OK,
    );
  }

  void reset() {
    _stage = PairingProtocolStage.idle;
  }
}
