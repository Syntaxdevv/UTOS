import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:pointycastle/asymmetric/api.dart';

import 'package:utos/services/pairing/android_tv_certificate_service.dart';
import 'package:utos/services/pairing/android_tv_pairing_coordinator.dart';
import 'package:utos/services/pairing/android_tv_pairing_protocol.dart';
import 'package:utos/services/pairing/android_tv_pairing_service.dart';
import 'package:utos/services/pairing/android_tv_public_key_service.dart';
import 'package:utos/services/pairing/pairing_secret_service.dart';
import 'package:utos/services/protocol/messages/polo.pb.dart';
import 'package:utos/services/storage/paired_device_storage.dart';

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

class FakePairingService extends AndroidTvPairingService {
  final StreamController<Uint8List> controller =
      StreamController<Uint8List>.broadcast();

  final List<OuterMessage> sentMessages = [];

  bool connected = false;
  bool disconnected = false;

  @override
  Stream<Uint8List> get messages => controller.stream;

  @override
  String? get serverCertificatePem => 'fake-server-certificate';

  @override
  Future<void> connect({
    required String host,
    required AndroidTvClientIdentity identity,
  }) async {
    connected = true;
  }

  @override
  void sendMessage(List<int> messageBytes) {
    sentMessages.add(OuterMessage.fromBuffer(messageBytes));
  }

  void emitMessage(OuterMessage message) {
    controller.add(Uint8List.fromList(message.writeToBuffer()));
  }

  @override
  Future<void> disconnect() async {
    disconnected = true;
    connected = false;
  }

  @override
  Future<void> dispose() async {
    await controller.close();
  }
}

class FakeCertificateService extends AndroidTvCertificateService {
  @override
  Future<AndroidTvClientIdentity> getOrCreateIdentity() async {
    return const AndroidTvClientIdentity(
      certificatePem: 'fake-client-certificate',
      privateKeyPem: 'fake-client-private-key',
      publicKeyPem: 'fake-client-public-key',
    );
  }
}

class FakePublicKeyService extends AndroidTvPublicKeyService {
  final RSAPublicKey testKey = RSAPublicKey(BigInt.from(3233), BigInt.from(17));

  @override
  RSAPublicKey extractRsaPublicKey(String certificatePem) {
    return testKey;
  }
}

class FakePairedDeviceStorage extends PairedDeviceStorage {
  Map<String, dynamic>? savedDevice;
  int saveCount = 0;

  @override
  Future<void> saveDevice({
    required String name,
    required String host,
    required int port,
    required String certificate,
    required String privateKey,
    String? serverCertificate,
  }) async {
    saveCount++;

    savedDevice = {
      'name': name,
      'host': host,
      'port': port,
      'certificate': certificate,
      'privateKey': privateKey,
      'serverCertificate': serverCertificate,
    };
  }
}

void main() {
  late FakePairingService pairingService;
  late FakeCertificateService certificateService;
  late FakePublicKeyService publicKeyService;
  late FakePairedDeviceStorage deviceStorage;
  late AndroidTvPairingProtocol protocol;
  late AndroidTvPairingCoordinator coordinator;

  OuterMessage tvMessage({
    OuterMessage_Status status = OuterMessage_Status.STATUS_OK,
    void Function(OuterMessage)? configure,
  }) {
    final message = OuterMessage(protocolVersion: 2, status: status);

    configure?.call(message);

    return message;
  }

  void prepareProtocol() {
    pairingService.emitMessage(
      tvMessage(
        configure: (message) {
          message.pairingRequestAck = PairingRequestAck();
        },
      ),
    );

    pairingService.emitMessage(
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

    pairingService.emitMessage(
      tvMessage(
        configure: (message) {
          message.configurationAck = ConfigurationAck();
        },
      ),
    );
  }

  Future<void> waitForMessages() async {
    await pumpEventQueue();
  }

  setUp(() {
    pairingService = FakePairingService();
    certificateService = FakeCertificateService();
    publicKeyService = FakePublicKeyService();
    deviceStorage = FakePairedDeviceStorage();

    protocol = AndroidTvPairingProtocol(
      secretService: FakePairingSecretService(),
    );

    coordinator = AndroidTvPairingCoordinator(
      pairingService: pairingService,
      certificateService: certificateService,
      publicKeyService: publicKeyService,
      protocol: protocol,
      deviceStorage: deviceStorage,
    );
  });

  tearDown(() async {
    await coordinator.dispose();
  });

  group('AndroidTvPairingCoordinator', () {
    test('starts pairing and sends PairingRequest', () async {
      await coordinator.start(
        host: '192.168.1.100',
        deviceName: 'TCL Google TV',
      );

      expect(pairingService.connected, isTrue);

      expect(coordinator.state.stage, PairingCoordinatorStage.connecting);

      expect(pairingService.sentMessages, hasLength(1));

      expect(pairingService.sentMessages.first.hasPairingRequest(), isTrue);
    });

    test('rejects empty host', () async {
      await expectLater(
        coordinator.start(host: '', deviceName: 'TCL Google TV'),
        throwsArgumentError,
      );

      expect(coordinator.state.stage, PairingCoordinatorStage.idle);
    });

    test('rejects empty device name', () async {
      await expectLater(
        coordinator.start(host: '192.168.1.100', deviceName: ''),
        throwsArgumentError,
      );

      expect(coordinator.state.stage, PairingCoordinatorStage.idle);
    });

    test('rejects starting pairing more than once', () async {
      await coordinator.start(
        host: '192.168.1.100',
        deviceName: 'TCL Google TV',
      );

      expect(
        () =>
            coordinator.start(host: '192.168.1.101', deviceName: 'Another TV'),
        throwsStateError,
      );
    });

    test('waits for pairing code after configuration ACK', () async {
      await coordinator.start(
        host: '192.168.1.100',
        deviceName: 'TCL Google TV',
      );

      prepareProtocol();
      await waitForMessages();

      expect(
        coordinator.state.stage,
        PairingCoordinatorStage.waitingForPairingCode,
      );

      expect(coordinator.isWaitingForPairingCode, isTrue);
    });

    test('sends Secret after submitting pairing code', () async {
      await coordinator.start(
        host: '192.168.1.100',
        deviceName: 'TCL Google TV',
      );

      prepareProtocol();
      await waitForMessages();

      coordinator.submitPairingCode('123456');

      expect(
        coordinator.state.stage,
        PairingCoordinatorStage.verifyingPairingCode,
      );

      expect(pairingService.sentMessages, hasLength(4));

      expect(pairingService.sentMessages[0].hasPairingRequest(), isTrue);

      expect(pairingService.sentMessages[1].hasOptions(), isTrue);

      expect(pairingService.sentMessages[2].hasConfiguration(), isTrue);

      expect(pairingService.sentMessages[3].hasSecret(), isTrue);

      expect(pairingService.sentMessages[3].secret.secret, [1, 2, 3, 4]);
    });

    test(
      'saves device and server certificate after successful SecretAck',
      () async {
        await coordinator.start(
          host: '192.168.1.100',
          deviceName: 'TCL Google TV',
        );

        prepareProtocol();
        await waitForMessages();

        coordinator.submitPairingCode('123456');

        pairingService.emitMessage(
          tvMessage(
            configure: (message) {
              message.secretAck = SecretAck(secret: [1, 2, 3, 4]);
            },
          ),
        );

        await waitForMessages();

        expect(coordinator.state.stage, PairingCoordinatorStage.paired);

        expect(coordinator.isPaired, isTrue);
        expect(deviceStorage.saveCount, 1);

        expect(deviceStorage.savedDevice?['name'], 'TCL Google TV');

        expect(deviceStorage.savedDevice?['host'], '192.168.1.100');

        expect(
          deviceStorage.savedDevice?['port'],
          AndroidTvPairingCoordinator.remoteControlPort,
        );

        expect(
          deviceStorage.savedDevice?['certificate'],
          'fake-client-certificate',
        );

        expect(
          deviceStorage.savedDevice?['privateKey'],
          'fake-client-private-key',
        );

        expect(
          deviceStorage.savedDevice?['serverCertificate'],
          'fake-server-certificate',
        );

        expect(pairingService.disconnected, isTrue);
      },
    );

    test('fails when SecretAck has unsuccessful status', () async {
      await coordinator.start(
        host: '192.168.1.100',
        deviceName: 'TCL Google TV',
      );

      prepareProtocol();
      await waitForMessages();

      coordinator.submitPairingCode('123456');

      pairingService.emitMessage(
        tvMessage(
          status: OuterMessage_Status.STATUS_BAD_SECRET,
          configure: (message) {
            message.secretAck = SecretAck(secret: [1, 2, 3, 4]);
          },
        ),
      );

      await waitForMessages();

      expect(coordinator.state.stage, PairingCoordinatorStage.failed);

      expect(coordinator.state.error, isNotNull);
      expect(deviceStorage.saveCount, 0);
      expect(pairingService.disconnected, isTrue);
    });
  });
}
