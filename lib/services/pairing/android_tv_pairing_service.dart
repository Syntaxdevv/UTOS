
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:utos/services/pairing/android_tv_certificate_service.dart';
import 'package:utos/services/protocol/protobuf_frame_codec.dart';

class AndroidTvPairingService {
  static const int pairingPort = 6467;

  static const Duration connectionTimeout =
      Duration(seconds: 10);

  SecureSocket? _socket;
  StreamSubscription<Uint8List>? _subscription;

  final ProtobufFrameDecoder _decoder =
      ProtobufFrameDecoder();

  final StreamController<Uint8List> _messageController =
      StreamController<Uint8List>();

  Stream<Uint8List> get messages => _messageController.stream;

  bool get isConnected => _socket != null;

  String? get serverCertificatePem =>
      _socket?.peerCertificate?.pem;
  Future<bool> isReachable(String host) async {
    try {
      final socket = await Socket.connect(
        host,
        pairingPort,
        timeout: const Duration(seconds: 5),
      );

      await socket.close();
      return true;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    }
  }

  Future<void> connect({
    required String host,
    required AndroidTvClientIdentity identity,
  }) async {
    if (_socket != null) {
      throw StateError(
        'A pairing connection is already active.',
      );
    }

    _decoder.reset();

    final context = SecurityContext(withTrustedRoots: true);

    context.useCertificateChainBytes(
      Uint8List.fromList(
        utf8.encode(identity.certificatePem),
      ),
    );

    context.usePrivateKeyBytes(
      Uint8List.fromList(
        utf8.encode(identity.privateKeyPem),
      ),
    );

    SecureSocket? socket;

    try {
      socket = await SecureSocket.connect(
        host,
        pairingPort,
        context: context,
        timeout: connectionTimeout,
        onBadCertificate: (_) => true,
      );

      final serverCertificate = socket.peerCertificate;

      if (serverCertificate == null ||
          serverCertificate.pem.isEmpty) {
        throw const HandshakeException(
          'TV did not provide a server certificate.',
        );
      }

      _socket = socket;

      _subscription = socket.listen(
        (chunk) {
          try {
            final decodedMessages =
                _decoder.addChunk(chunk);

            for (final message in decodedMessages) {
              _messageController.add(message);
            }
          } catch (error, stackTrace) {
            _messageController.addError(
              error,
              stackTrace,
            );

            disconnect();
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          _messageController.addError(
            error,
            stackTrace,
          );

          disconnect();
        },
        onDone: () {
          disconnect();
        },
        cancelOnError: false,
      );
    } catch (_) {
      _socket = null;
      await socket?.close();
      _decoder.reset();
      rethrow;
    }
  }

  /// Sends one serialized protobuf message.
  void sendMessage(List<int> messageBytes) {
    final socket = _socket;

    if (socket == null) {
      throw StateError(
        'No active pairing connection.',
      );
    }

    final frame =
        ProtobufFrameCodec.encodeFrame(messageBytes);

    socket.add(frame);
  }

  Future<void> disconnect() async {
    final subscription = _subscription;
    final socket = _socket;

    _subscription = null;
    _socket = null;

    await subscription?.cancel();
    await socket?.close();

    _decoder.reset();
  }


  Future<void> dispose() async {
    await disconnect();
    await _messageController.close();
  }
}
