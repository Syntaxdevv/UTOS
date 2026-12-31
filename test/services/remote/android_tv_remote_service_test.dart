
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:basic_utils/basic_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:utos/services/pairing/android_tv_certificate_service.dart';
import 'package:utos/services/protocol/messages/remotemessage.pb.dart';
import 'package:utos/services/protocol/protobuf_frame_codec.dart';
import 'package:utos/services/remote/android_tv_remote_service.dart';

class MockTvServer {
  MockTvServer._({
    required this.server,
    required this.certificatePem,
  });

  final SecureServerSocket server;
  final String certificatePem;

  final ProtobufFrameDecoder _decoder = ProtobufFrameDecoder();

  final StreamController<RemoteMessage> _messages =
      StreamController<RemoteMessage>.broadcast();

  SecureSocket? socket;
  StreamSubscription<Uint8List>? _subscription;

  Stream<RemoteMessage> get messages => _messages.stream;

  static Future<MockTvServer> start() async {
    final keyPair = CryptoUtils.generateRSAKeyPair(keySize: 2048);

    final privateKey = keyPair.privateKey as RSAPrivateKey;
    final publicKey = keyPair.publicKey as RSAPublicKey;

    final csr = X509Utils.generateRsaCsrPem(
      {'CN': 'UTOS Mock TV'},
      privateKey,
      publicKey,
      signingAlgorithm: 'SHA-256',
    );

    final certificatePem = X509Utils.generateSelfSignedCertificate(
      privateKey,
      csr,
      365,
      serialNumber: DateTime.now().microsecondsSinceEpoch.toString(),
    );

    final privateKeyPem = CryptoUtils.encodeRSAPrivateKeyToPem(privateKey);

    final context = SecurityContext();

    context.useCertificateChainBytes(
      Uint8List.fromList(utf8.encode(certificatePem)),
    );

    context.usePrivateKeyBytes(
      Uint8List.fromList(utf8.encode(privateKeyPem)),
    );

    final server = await SecureServerSocket.bind(
      InternetAddress.loopbackIPv4,
      0,
      context,
    );

    return MockTvServer._(
      server: server,
      certificatePem: certificatePem,
    );
  }

  int get port => server.port;

  Future<void> acceptConnection() async {
    socket = await server.first;

    _subscription = socket!.listen(
      (chunk) {
        try {
          final frames = _decoder.addChunk(chunk);

          for (final frame in frames) {
            _messages.add(RemoteMessage.fromBuffer(frame));
          }
        } catch (error, stackTrace) {
          if (!_messages.isClosed) {
            _messages.addError(error, stackTrace);
          }
        }
      },
      onError: (Object error, StackTrace stackTrace) {
      },
    );
  }

  Future<void> send(RemoteMessage message) async {
    final currentSocket = socket;

    if (currentSocket == null) {
      throw StateError('Mock TV has no active connection.');
    }

    currentSocket.add(
      ProtobufFrameCodec.encodeFrame(message.writeToBuffer()),
    );

    await currentSocket.flush();
  }

  
  Future<void> closeConnection() async {
    await socket?.close();
  }

  Future<void> close() async {
    await _subscription?.cancel();

    try {
      await socket?.close();
    } catch (_) {
     
    }

    try {
      await server.close();
    } catch (_) {
     
    }

    if (!_messages.isClosed) {
      await _messages.close();
    }
  }
}

AndroidTvClientIdentity createClientIdentity() {
  final keyPair = CryptoUtils.generateRSAKeyPair(keySize: 2048);

  final privateKey = keyPair.privateKey as RSAPrivateKey;
  final publicKey = keyPair.publicKey as RSAPublicKey;

  final csr = X509Utils.generateRsaCsrPem(
    {'CN': 'UTOS Test Client'},
    privateKey,
    publicKey,
    signingAlgorithm: 'SHA-256',
  );

  final certificatePem = X509Utils.generateSelfSignedCertificate(
    privateKey,
    csr,
    365,
    serialNumber: DateTime.now().microsecondsSinceEpoch.toString(),
  );

  return AndroidTvClientIdentity(
    certificatePem: certificatePem,
    privateKeyPem: CryptoUtils.encodeRSAPrivateKeyToPem(privateKey),
    publicKeyPem: CryptoUtils.encodeRSAPublicKeyToPem(publicKey),
  );
}

void main() {
  group('AndroidTvRemoteService', () {
    late MockTvServer tv;
    late AndroidTvRemoteService remote;
    late AndroidTvClientIdentity identity;

    setUp(() async {
      tv = await MockTvServer.start();
      identity = createClientIdentity();

      remote = AndroidTvRemoteService(
        port: tv.port,
        connectionTimeout: const Duration(seconds: 5),
        handshakeTimeout: const Duration(seconds: 3),
      );
    });

    tearDown(() async {
      await remote.dispose();
      await tv.close();
    });

    Future<void> connectReady() async {
      final connection = remote.connect(
        host: '127.0.0.1',
        identity: identity,
        serverCertificatePem: tv.certificatePem,
      );

      await tv.acceptConnection();

      await tv.send(
        RemoteMessage(
          remoteStart: RemoteStart(started: true),
        ),
      );

      await connection;
    }

    Future<void> waitForStateEvents(
      List<RemoteConnectionState> states,
      int expectedCount,
    ) async {
      for (var attempt = 0; attempt < 100; attempt++) {
        if (states.length >= expectedCount) {
          return;
        }

        await Future<void>.delayed(
          const Duration(milliseconds: 10),
        );
      }

      throw TimeoutException(
        'Expected $expectedCount connection-state events, '
        'but received ${states.length}.',
      );
    }

    Future<void> waitForImeReady() async {
      for (var attempt = 0; attempt < 50; attempt++) {
        if (remote.canSendText) {
          return;
        }

        await Future<void>.delayed(
          const Duration(milliseconds: 10),
        );
      }

      throw TimeoutException(
        'IME state was not ready within the expected time.',
      );
    }

    Future<void> waitForDisconnected() async {
      for (var attempt = 0; attempt < 100; attempt++) {
        if (remote.connectionState ==
            RemoteConnectionState.disconnected) {
          return;
        }

        await Future<void>.delayed(
          const Duration(milliseconds: 10),
        );
      }

      throw TimeoutException(
        'Remote service did not return to disconnected state.',
      );
    }

    // CONNECTION STATE TESTS

    test('starts with disconnected connection state', () {
      expect(
        remote.connectionState,
        RemoteConnectionState.disconnected,
      );
    });

    test('emits connecting and connected states', () async {
      final states = <RemoteConnectionState>[];

      final subscription = remote.connectionStates.listen(states.add);

      await connectReady();

      await waitForStateEvents(states, 2);

      expect(
        states,
        [
          RemoteConnectionState.connecting,
          RemoteConnectionState.connected,
        ],
      );

      await subscription.cancel();
    });

    test('emits disconnected after manual disconnect', () async {
      final states = <RemoteConnectionState>[];

      final subscription = remote.connectionStates.listen(states.add);

      await connectReady();
      await remote.disconnect();

      await waitForStateEvents(states, 3);

      expect(
        states,
        [
          RemoteConnectionState.connecting,
          RemoteConnectionState.connected,
          RemoteConnectionState.disconnected,
        ],
      );

      expect(
        remote.connectionState,
        RemoteConnectionState.disconnected,
      );

      await subscription.cancel();
    });

    test('returns to disconnected after failed handshake', () async {
      final states = <RemoteConnectionState>[];

      final subscription = remote.connectionStates.listen(states.add);

      final connection = remote.connect(
        host: '127.0.0.1',
        identity: identity,
        serverCertificatePem: tv.certificatePem,
      );

      await tv.acceptConnection();

      await expectLater(
        connection,
        throwsA(isA<TimeoutException>()),
      );

      await waitForStateEvents(states, 2);

      expect(
        states,
        [
          RemoteConnectionState.connecting,
          RemoteConnectionState.disconnected,
        ],
      );

      expect(
        remote.connectionState,
        RemoteConnectionState.disconnected,
      );

      await subscription.cancel();
    });

    test('detects unexpected TV disconnection', () async {
      final states = <RemoteConnectionState>[];

      final subscription = remote.connectionStates.listen(states.add);

      await connectReady();

      await tv.closeConnection();

      await waitForDisconnected();
      await waitForStateEvents(states, 3);

      expect(
        remote.connectionState,
        RemoteConnectionState.disconnected,
      );

      expect(
        states,
        [
          RemoteConnectionState.connecting,
          RemoteConnectionState.connected,
          RemoteConnectionState.disconnected,
        ],
      );

      expect(remote.isConnected, isFalse);
      expect(remote.isReady, isFalse);

      await subscription.cancel();
    });
    test('connects successfully after RemoteStart', () async {
      final connection = remote.connect(
        host: '127.0.0.1',
        identity: identity,
        serverCertificatePem: tv.certificatePem,
      );

      await tv.acceptConnection();

      await tv.send(
        RemoteMessage(
          remoteStart: RemoteStart(started: true),
        ),
      );

      await connection;

      expect(remote.isConnected, isTrue);
      expect(remote.isReady, isTrue);
    });

    test('rejects RemoteStart when started is false', () async {
      final connection = remote.connect(
        host: '127.0.0.1',
        identity: identity,
        serverCertificatePem: tv.certificatePem,
      );

      await tv.acceptConnection();

      await tv.send(
        RemoteMessage(
          remoteStart: RemoteStart(started: false),
        ),
      );

      await expectLater(
        connection,
        throwsA(isA<StateError>()),
      );

      expect(remote.isReady, isFalse);
      expect(remote.isConnected, isFalse);
    });

    test('times out when TV does not send RemoteStart', () async {
      remote = AndroidTvRemoteService(
        port: tv.port,
        connectionTimeout: const Duration(seconds: 5),
        handshakeTimeout: const Duration(milliseconds: 200),
      );

      final connection = remote.connect(
        host: '127.0.0.1',
        identity: identity,
        serverCertificatePem: tv.certificatePem,
      );

      await tv.acceptConnection();

      await expectLater(
        connection,
        throwsA(isA<TimeoutException>()),
      );

      expect(remote.isReady, isFalse);
      expect(remote.isConnected, isFalse);
    });

    test('rejects a mismatched server certificate', () async {
      final serverAccept = tv.acceptConnection();

      final serverAcceptExpectation = expectLater(
        serverAccept,
        throwsA(anything),
      );

      await expectLater(
        remote.connect(
          host: '127.0.0.1',
          identity: identity,
          serverCertificatePem: 'INVALID CERTIFICATE',
        ),
        throwsA(anything),
      );

      await serverAcceptExpectation;

      expect(remote.isConnected, isFalse);
      expect(remote.isReady, isFalse);
    });


    test('negotiates supported features', () async {
      final connection = remote.connect(
        host: '127.0.0.1',
        identity: identity,
        serverCertificatePem: tv.certificatePem,
      );

      await tv.acceptConnection();

      final configureResponse = tv.messages.firstWhere(
        (message) => message.hasRemoteConfigure(),
      );

      await tv.send(
        RemoteMessage(
          remoteConfigure: RemoteConfigure(
            code1: 0x7FFFFFFF,
          ),
        ),
      );

      final response = await configureResponse;

      expect(response.remoteConfigure.code1, 615);
      expect(remote.activeFeatures, 615);
      expect(remote.isImeSupported, isTrue);

      await tv.send(
        RemoteMessage(
          remoteStart: RemoteStart(started: true),
        ),
      );

      await connection;

      expect(remote.isReady, isTrue);
    });

    // REMOTE CONTROL TESTS

    test('sends D-pad key commands', () async {
      await connectReady();

      final incomingKey = tv.messages.firstWhere(
        (message) => message.hasRemoteKeyInject(),
      );

      remote.up();

      final received = await incomingKey;

      expect(
        received.remoteKeyInject.keyCode,
        RemoteKeyCode.KEYCODE_DPAD_UP,
      );

      expect(
        received.remoteKeyInject.direction,
        RemoteDirection.SHORT,
      );
    });

    test('responds to TV ping requests', () async {
      await connectReady();

      final pingResponse = tv.messages.firstWhere(
        (message) => message.hasRemotePingResponse(),
      );

      await tv.send(
        RemoteMessage(
          remotePingRequest: RemotePingRequest(
            val1: 123,
            val2: 456,
          ),
        ),
      );

      final received = await pingResponse;

      expect(received.remotePingResponse.val1, 123);
    });

    // IME TESTS

    test('updates IME counters from RemoteImeKeyInject', () async {
      await connectReady();

      await tv.send(
        RemoteMessage(
          remoteImeKeyInject: RemoteImeKeyInject(
            appInfo: RemoteAppInfo(counter: 12),
            textFieldStatus: RemoteTextFieldStatus(
              counterField: 34,
              value: 'Search',
            ),
          ),
        ),
      );

      await waitForImeReady();

      expect(remote.canSendText, isTrue);
    });

    test('updates IME field counter from RemoteImeShowRequest', () async {
      await connectReady();

      await tv.send(
        RemoteMessage(
          remoteImeKeyInject: RemoteImeKeyInject(
            appInfo: RemoteAppInfo(counter: 15),
          ),
        ),
      );

      await tv.send(
        RemoteMessage(
          remoteImeShowRequest: RemoteImeShowRequest(
            remoteTextFieldStatus: RemoteTextFieldStatus(
              counterField: 42,
              value: 'Search',
            ),
          ),
        ),
      );

      final incomingEdit = tv.messages.firstWhere(
        (message) => message.hasRemoteImeBatchEdit(),
      );

      await waitForImeReady();

      remote.sendText('UTOS');

      final received = await incomingEdit;
      final batchEdit = received.remoteImeBatchEdit;

      expect(batchEdit.imeCounter, 15);
      expect(batchEdit.fieldCounter, 42);
    });

    test('sends text using the latest IME counters', () async {
      await connectReady();

      await tv.send(
        RemoteMessage(
          remoteImeKeyInject: RemoteImeKeyInject(
            appInfo: RemoteAppInfo(counter: 21),
            textFieldStatus: RemoteTextFieldStatus(
              counterField: 56,
              value: '',
            ),
          ),
        ),
      );

      final incomingEdit = tv.messages.firstWhere(
        (message) => message.hasRemoteImeBatchEdit(),
      );

      await waitForImeReady();

      remote.sendText('Hello TV');

      final received = await incomingEdit;
      final batchEdit = received.remoteImeBatchEdit;

      expect(batchEdit.imeCounter, 21);
      expect(batchEdit.fieldCounter, 56);

      expect(batchEdit.editInfo, hasLength(1));

      final edit = batchEdit.editInfo.first;

      expect(edit.insert, 1);
      expect(edit.hasTextFieldStatus(), isTrue);

      expect(edit.textFieldStatus.value, 'Hello TV');
      expect(edit.textFieldStatus.start, 'Hello TV'.length);
      expect(edit.textFieldStatus.end, 'Hello TV'.length);
    });

    test('does not send text when IME counters are missing', () async {
      await connectReady();

      expect(remote.isReady, isTrue);
      expect(remote.canSendText, isFalse);

      expect(
        () => remote.sendText('Hello TV'),
        throwsA(isA<StateError>()),
      );
    });

    // DISCONNECTION TESTS

    test('disconnects and resets connection and IME state', () async {
      await connectReady();

      await tv.send(
        RemoteMessage(
          remoteImeKeyInject: RemoteImeKeyInject(
            appInfo: RemoteAppInfo(counter: 30),
            textFieldStatus: RemoteTextFieldStatus(
              counterField: 60,
              value: '',
            ),
          ),
        ),
      );

      await waitForImeReady();

      expect(remote.isReady, isTrue);
      expect(remote.canSendText, isTrue);

      await remote.disconnect();

      expect(remote.isConnected, isFalse);
      expect(remote.isReady, isFalse);
      expect(remote.canSendText, isFalse);
    });

    test('does not allow commands before connection is ready', () {
      expect(
        remote.up,
        throwsA(isA<StateError>()),
      );
    });
  });
}
