
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:pointycastle/asymmetric/api.dart';

import 'package:utos/services/pairing/android_tv_certificate_service.dart';
import 'package:utos/services/pairing/android_tv_pairing_protocol.dart';
import 'package:utos/services/pairing/android_tv_pairing_service.dart';
import 'package:utos/services/pairing/android_tv_public_key_service.dart';
import 'package:utos/services/protocol/messages/polo.pb.dart';
import 'package:utos/services/storage/paired_device_storage.dart';

enum PairingCoordinatorStage {
  idle,
  connecting,
  waitingForPairingCode,
  verifyingPairingCode,
  savingDevice,
  paired,
  failed,
}

class PairingCoordinatorState {
  final PairingCoordinatorStage stage;
  final String? error;

  const PairingCoordinatorState({
    required this.stage,
    this.error,
  });
}

class AndroidTvPairingCoordinator {
  static const int remoteControlPort = 6466;

  late final AndroidTvPairingService _pairingService;
  late final AndroidTvCertificateService _certificateService;
  late final AndroidTvPublicKeyService _publicKeyService;
  late final AndroidTvPairingProtocol _protocol;
  late final PairedDeviceStorage _deviceStorage;

  final StreamController<PairingCoordinatorState> _stateController =
      StreamController<PairingCoordinatorState>.broadcast();

  StreamSubscription<Uint8List>? _messageSubscription;

  PairingCoordinatorState _state = const PairingCoordinatorState(
    stage: PairingCoordinatorStage.idle,
  );

  AndroidTvClientIdentity? _identity;

  RSAPublicKey? _clientPublicKey;
  RSAPublicKey? _serverPublicKey;

  String? _host;
  String? _deviceName;
  String? _serverCertificatePem;

  bool _disposed = false;
  bool _isSavingDevice = false;
  bool _isFailing = false;

  AndroidTvPairingCoordinator({
    required AndroidTvPairingService pairingService,
    required AndroidTvCertificateService certificateService,
    required AndroidTvPublicKeyService publicKeyService,
    required AndroidTvPairingProtocol protocol,
    required PairedDeviceStorage deviceStorage,
  }) {
    _pairingService = pairingService;
    _certificateService = certificateService;
    _publicKeyService = publicKeyService;
    _protocol = protocol;
    _deviceStorage = deviceStorage;
  }

  PairingCoordinatorState get state => _state;

  Stream<PairingCoordinatorState> get states => _stateController.stream;

  bool get isWaitingForPairingCode =>
      _state.stage == PairingCoordinatorStage.waitingForPairingCode;

  bool get isPaired => _state.stage == PairingCoordinatorStage.paired;

  Future<void> start({
    required String host,
    required String deviceName,
  }) async {
    if (_disposed) {
      throw StateError('Pairing coordinator is disposed.');
    }

    if (_state.stage != PairingCoordinatorStage.idle) {
      throw StateError('Pairing has already started.');
    }

    if (host.trim().isEmpty || deviceName.trim().isEmpty) {
      throw ArgumentError(
        'Host and device name cannot be empty.',
      );
    }

    _host = host.trim();
    _deviceName = deviceName.trim();

    _setState(PairingCoordinatorStage.connecting);

    try {
      debugPrint('UTOS PAIRING: Creating client identity...');

      final identity = await _certificateService.getOrCreateIdentity();

      if (_disposed) return;

      _identity = identity;

      debugPrint('UTOS PAIRING: Connecting to $_host:6467...');

      await _pairingService.connect(
        host: _host!,
        identity: identity,
      );

      if (_disposed) {
        await _pairingService.disconnect();
        return;
      }

      debugPrint('UTOS PAIRING: TLS connection established.');

      final serverCertificatePem =
          _pairingService.serverCertificatePem;

      if (serverCertificatePem == null ||
          serverCertificatePem.trim().isEmpty) {
        throw const FormatException(
          'Unable to obtain the TV server certificate.',
        );
      }

      _serverCertificatePem = serverCertificatePem;

      debugPrint('UTOS PAIRING: Extracting public keys...');

      _clientPublicKey = _publicKeyService.extractRsaPublicKey(
        identity.certificatePem,
      );

      _serverPublicKey = _publicKeyService.extractRsaPublicKey(
        serverCertificatePem,
      );

      if (_disposed) return;

      _messageSubscription = _pairingService.messages.listen(
        _handleIncomingMessage,
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('UTOS PAIRING STREAM ERROR: $error');
          debugPrintStack(stackTrace: stackTrace);
          unawaited(_fail(error));
        },
        onDone: () {
          debugPrint('UTOS PAIRING: Connection stream closed.');

          if (_state.stage != PairingCoordinatorStage.paired &&
              _state.stage != PairingCoordinatorStage.savingDevice &&
              _state.stage != PairingCoordinatorStage.failed) {
            unawaited(
              _fail(
                StateError(
                  'Pairing connection was closed unexpectedly.',
                ),
              ),
            );
          }
        },
        cancelOnError: false,
      );

      debugPrint('UTOS PAIRING: Sending pairing request...');

      final request = _protocol.start(
        clientName: 'UTOS',
      );

      _sendMessage(request);

      debugPrint('UTOS PAIRING: Pairing request sent.');
    } catch (error, stackTrace) {
      debugPrint('UTOS PAIRING ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!_disposed) {
        await _fail(error);
      }

      rethrow;
    }
  }

  void submitPairingCode(String pairingCode) {
    if (_disposed) {
      throw StateError('Pairing coordinator is disposed.');
    }

    if (!isWaitingForPairingCode) {
      throw StateError(
        'The TV is not ready for a pairing code.',
      );
    }

    final clientPublicKey = _clientPublicKey;
    final serverPublicKey = _serverPublicKey;

    if (clientPublicKey == null || serverPublicKey == null) {
      throw StateError(
        'Pairing public keys are unavailable.',
      );
    }

    _setState(
      PairingCoordinatorStage.verifyingPairingCode,
    );

    try {
      debugPrint('UTOS PAIRING: Verifying pairing code...');

      final secretMessage = _protocol.submitPairingCode(
        pairingCode: pairingCode,
        clientPublicKey: clientPublicKey,
        serverPublicKey: serverPublicKey,
      );

      _sendMessage(secretMessage);

      debugPrint('UTOS PAIRING: Secret message sent.');
    } catch (error, stackTrace) {
      debugPrint('UTOS PAIRING CODE ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);

      unawaited(_fail(error));
      rethrow;
    }
  }

  void _handleIncomingMessage(Uint8List bytes) {
    if (_disposed ||
        _state.stage == PairingCoordinatorStage.failed ||
        _state.stage == PairingCoordinatorStage.paired ||
        _state.stage == PairingCoordinatorStage.savingDevice ||
        _isSavingDevice ||
        _isFailing) {
      return;
    }

    try {
      debugPrint(
        'UTOS PAIRING: Received ${bytes.length} bytes.',
      );

      final message = OuterMessage.fromBuffer(bytes);

      if (_protocol.stage == PairingProtocolStage.waitingForSecretAck) {
        debugPrint('UTOS PAIRING: Processing SecretAck...');

        _protocol.handleSecretAck(message);

        _isSavingDevice = true;

        _setState(
          PairingCoordinatorStage.savingDevice,
        );

        unawaited(_savePairedDevice());
        return;
      }

      final response = _protocol.handleIncoming(message);

      if (response != null) {
        debugPrint('UTOS PAIRING: Sending protocol response...');
        _sendMessage(response);
      }

      if (_protocol.isReadyForPairingCode) {
        debugPrint('UTOS PAIRING: Ready for pairing code.');

        _setState(
          PairingCoordinatorStage.waitingForPairingCode,
        );
      }
    } catch (error, stackTrace) {
      debugPrint('UTOS PAIRING MESSAGE ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);

      unawaited(_fail(error));
    }
  }

  Future<void> _savePairedDevice() async {
    if (_disposed || !_isSavingDevice) return;

    try {
      final identity = _identity;
      final host = _host;
      final deviceName = _deviceName;
      final serverCertificate = _serverCertificatePem;

      if (identity == null ||
          host == null ||
          deviceName == null ||
          serverCertificate == null ||
          serverCertificate.trim().isEmpty) {
        throw StateError(
          'Pairing information or TV server certificate is missing.',
        );
      }

      debugPrint('UTOS PAIRING: Saving paired device...');

      await _deviceStorage.saveDevice(
        name: deviceName,
        host: host,
        port: remoteControlPort,
        certificate: identity.certificatePem,
        privateKey: identity.privateKeyPem,
        serverCertificate: serverCertificate,
      );

      if (_disposed ||
          _isFailing ||
          _state.stage == PairingCoordinatorStage.failed) {
        return;
      }

      _setState(PairingCoordinatorStage.paired);

      debugPrint('UTOS PAIRING: Pairing successful.');

      await _messageSubscription?.cancel();
      _messageSubscription = null;

      await _pairingService.disconnect();
    } catch (error, stackTrace) {
      debugPrint('UTOS PAIRING SAVE ERROR: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (!_disposed) {
        await _fail(error);
      }
    }
  }

  void _sendMessage(OuterMessage message) {
    if (_disposed) {
      throw StateError('Pairing coordinator is disposed.');
    }

    _pairingService.sendMessage(
      message.writeToBuffer(),
    );
  }

  void _setState(
    PairingCoordinatorStage stage, {
    String? error,
  }) {
    if (_disposed || _stateController.isClosed) {
      return;
    }

    _state = PairingCoordinatorState(
      stage: stage,
      error: error,
    );

    _stateController.add(_state);
  }

  Future<void> _fail(Object error) async {
    if (_disposed ||
        _isFailing ||
        _state.stage == PairingCoordinatorStage.failed ||
        _state.stage == PairingCoordinatorStage.paired) {
      return;
    }

    _isFailing = true;

    debugPrint('UTOS PAIRING FAILED: $error');

    _setState(
      PairingCoordinatorStage.failed,
      error: error.toString(),
    );

    try {
      await _messageSubscription?.cancel();
      _messageSubscription = null;

      await _pairingService.disconnect();
    } catch (cleanupError, stackTrace) {
      debugPrint(
        'UTOS PAIRING CLEANUP ERROR: $cleanupError',
      );
      debugPrintStack(stackTrace: stackTrace);
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;

    _disposed = true;

    try {
      await _messageSubscription?.cancel();
      _messageSubscription = null;

      await _pairingService.dispose();
    } finally {
      _identity = null;
      _serverCertificatePem = null;
      _clientPublicKey = null;
      _serverPublicKey = null;

      if (!_stateController.isClosed) {
        await _stateController.close();
      }
    }
  }
}
