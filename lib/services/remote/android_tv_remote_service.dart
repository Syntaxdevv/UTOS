import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'package:utos/services/pairing/android_tv_certificate_service.dart';
import 'package:utos/services/protocol/messages/remotemessage.pb.dart';
import 'package:utos/services/protocol/protobuf_frame_codec.dart';

enum RemoteConnectionState { disconnected, connecting, connected, reconnecting }

typedef RemoteReconnectCallback = Future<void> Function();

class AndroidTvRemoteService {
  static const int remotePort = 6466;

  static const Duration connectionTimeout = Duration(seconds: 10);
  static const Duration handshakeTimeout = Duration(seconds: 10);
  static const Duration reconnectDelay = Duration(seconds: 2);

  static const int maxReconnectAttempts = 5;

  static const int _featurePing = 1 << 0;
  static const int _featureKey = 1 << 1;
  static const int _featureIme = 1 << 2;
  static const int _featurePower = 1 << 5;
  static const int _featureVolume = 1 << 6;
  static const int _featureAppLink = 1 << 9;

  static const int _requestedFeatures =
      _featurePing |
      _featureKey |
      _featureIme |
      _featurePower |
      _featureVolume |
      _featureAppLink;

  final int _remotePort;
  final Duration _connectionTimeout;
  final Duration _handshakeTimeout;

  AndroidTvRemoteService({
    int port = remotePort,
    this._connectionTimeout = connectionTimeout,
    this._handshakeTimeout = handshakeTimeout,
  }) : _remotePort = port;

  SecureSocket? _socket;
  StreamSubscription<Uint8List>? _subscription;

  final ProtobufFrameDecoder _decoder = ProtobufFrameDecoder();

  final StreamController<RemoteMessage> _messageController =
      StreamController<RemoteMessage>.broadcast();

  final StreamController<RemoteConnectionState> _connectionStateController =
      StreamController<RemoteConnectionState>.broadcast();

  RemoteConnectionState _connectionState = RemoteConnectionState.disconnected;

  Completer<bool>? _readyCompleter;

  Future<void>? _terminationFuture;
  Future<void>? _reconnectFuture;

  RemoteReconnectCallback? _reconnectCallback;

  bool _isReady = false;
  bool _isDisposed = false;
  bool _isDisconnecting = false;
  bool _isReconnecting = false;
  bool _manualDisconnect = false;

  int _reconnectAttempts = 0;
  int _activeFeatures = _requestedFeatures;
  int _connectionGeneration = 0;

  int _imeCounter = 0;
  int _imeFieldCounter = 0;

  bool _hasImeCounter = false;
  bool _hasImeFieldCounter = false;

  Stream<RemoteMessage> get messages => _messageController.stream;

  Stream<RemoteConnectionState> get connectionStates =>
      _connectionStateController.stream;

  RemoteConnectionState get connectionState => _connectionState;

  bool get isConnected =>
      _socket != null && _connectionState == RemoteConnectionState.connected;

  bool get isReady => _isReady;

  bool get isReconnecting => _isReconnecting;

  int get reconnectAttempts => _reconnectAttempts;

  int get activeFeatures => _activeFeatures;

  int get imeCounter => _imeCounter;

  int get imeFieldCounter => _imeFieldCounter;

  bool get isImeSupported => (_activeFeatures & _featureIme) != 0;

  bool get isAppLinkSupported => (_activeFeatures & _featureAppLink) != 0;

  bool get isVolumeProtocolSupported => (_activeFeatures & _featureVolume) != 0;

  bool get canSendText =>
      _isReady && isImeSupported && _hasImeCounter && _hasImeFieldCounter;

  void configureAutoReconnect(RemoteReconnectCallback callback) {
    if (_isDisposed) return;

    _reconnectCallback = callback;
    _manualDisconnect = false;
  }

  void disableAutoReconnect() {
    _reconnectCallback = null;
    _manualDisconnect = true;
  }

  void _setConnectionState(RemoteConnectionState state) {
    if (_connectionState == state) return;

    _connectionState = state;

    if (!_connectionStateController.isClosed) {
      _connectionStateController.add(state);
    }

    _log('Connection state: $state');
  }

  void _log(String message) {
    debugPrint('[UTOS REMOTE] $message');
  }

  bool _sameCertificate(String first, String second) {
    String normalize(String pem) {
      return pem
          .replaceAll('-----BEGIN CERTIFICATE-----', '')
          .replaceAll('-----END CERTIFICATE-----', '')
          .replaceAll(RegExp(r'\s+'), '');
    }

    return normalize(first) == normalize(second);
  }

  void _resetImeState() {
    _imeCounter = 0;
    _imeFieldCounter = 0;
    _hasImeCounter = false;
    _hasImeFieldCounter = false;
  }

  Future<void> connect({
    required String host,
    required AndroidTvClientIdentity identity,
    required String serverCertificatePem,
  }) async {
    if (_isDisposed) {
      throw StateError('Remote service has already been disposed.');
    }

    if (_socket != null) {
      throw StateError('A remote connection is already active.');
    }

    if (_connectionState == RemoteConnectionState.connecting) {
      throw StateError('A remote connection attempt is already in progress.');
    }

    if (_isDisconnecting || _terminationFuture != null) {
      throw StateError('Remote service is currently disconnecting.');
    }

    if (host.trim().isEmpty) {
      throw ArgumentError('TV host cannot be empty.');
    }

    if (serverCertificatePem.trim().isEmpty) {
      throw ArgumentError(
        'TV server certificate cannot be empty. Pair the TV again.',
      );
    }

    final generation = ++_connectionGeneration;

    _setConnectionState(
      _isReconnecting
          ? RemoteConnectionState.reconnecting
          : RemoteConnectionState.connecting,
    );

    _log('Connecting to ${host.trim()}:$_remotePort');

    _decoder.reset();
    _activeFeatures = _requestedFeatures;
    _isReady = false;
    _resetImeState();

    final context = SecurityContext(withTrustedRoots: false);

    context.useCertificateChainBytes(
      Uint8List.fromList(utf8.encode(identity.certificatePem)),
    );

    context.usePrivateKeyBytes(
      Uint8List.fromList(utf8.encode(identity.privateKeyPem)),
    );

    SecureSocket? socket;

    try {
      socket = await SecureSocket.connect(
        host.trim(),
        _remotePort,
        context: context,
        timeout: _connectionTimeout,
        onBadCertificate: (certificate) {
          return _sameCertificate(certificate.pem, serverCertificatePem);
        },
      );

      final peerCertificate = socket.peerCertificate;

      if (peerCertificate == null ||
          !_sameCertificate(peerCertificate.pem, serverCertificatePem)) {
        throw StateError('TV certificate mismatch. Connection rejected.');
      }

      if (_isDisposed || generation != _connectionGeneration) {
        throw StateError('Remote connection attempt was cancelled.');
      }

      _socket = socket;

      _log('TLS connection established.');

      final completer = Completer<bool>();
      _readyCompleter = completer;

      final handshakeFuture = completer.future.timeout(_handshakeTimeout);

      _subscription = socket.listen(
        (chunk) {
          if (generation != _connectionGeneration) return;
          if (!identical(_socket, socket)) return;

          _handleChunk(chunk);
        },
        onError: (Object error, StackTrace stackTrace) {
          if (generation != _connectionGeneration) return;
          if (!identical(_socket, socket)) return;

          _log('Socket error: $error');

          if (!_messageController.isClosed) {
            _messageController.addError(error, stackTrace);
          }

          unawaited(
            _handleUnexpectedDisconnect(
              error: error,
              expectedGeneration: generation,
            ),
          );
        },
        onDone: () {
          if (generation != _connectionGeneration) return;
          if (!identical(_socket, socket)) return;

          _log('Socket closed by remote endpoint.');

          unawaited(
            _handleUnexpectedDisconnect(expectedGeneration: generation),
          );
        },
        cancelOnError: false,
      );

      final started = await handshakeFuture;

      if (!started) {
        throw StateError('TV did not start the remote session.');
      }

      if (_isDisposed ||
          _socket == null ||
          !_isReady ||
          generation != _connectionGeneration) {
        throw StateError('Remote connection closed during handshake.');
      }

      _reconnectAttempts = 0;

      _setConnectionState(RemoteConnectionState.connected);

      _log('Remote session is ready.');
      _log('IME supported: $isImeSupported');
      _log('App Link supported: $isAppLinkSupported');
      _log('Volume protocol supported: $isVolumeProtocolSupported');

      _logImeState();
    } catch (error) {
      _log('Connection failed: $error');

      if (generation == _connectionGeneration) {
        await _terminateConnection(
          error: error,
          expectedGeneration: generation,
        );
      }

      if (socket != null && !identical(_socket, socket)) {
        try {
          await socket.close();
        } catch (closeError) {
          _log('Socket cleanup error: $closeError');
        }
      }

      rethrow;
    }
  }

  Future<void> _handleUnexpectedDisconnect({
    Object? error,
    int? expectedGeneration,
  }) async {
    if (_isDisposed || _manualDisconnect) return;

    if (expectedGeneration != null &&
        expectedGeneration != _connectionGeneration) {
      return;
    }

    final wasConnected = _connectionState == RemoteConnectionState.connected;

    await _terminateConnection(
      error: error,
      expectedGeneration: expectedGeneration,
    );

    if (!wasConnected ||
        _isDisposed ||
        _manualDisconnect ||
        _reconnectCallback == null) {
      return;
    }

    await retryConnection();
  }

  Future<void> retryConnection() {
    if (_isDisposed || _manualDisconnect) {
      return Future<void>.value();
    }

    if (_reconnectCallback == null) {
      _log('Automatic reconnect is not configured.');
      return Future<void>.value();
    }

    if (_reconnectFuture != null) {
      return _reconnectFuture!;
    }

    final future = _performReconnect();

    _reconnectFuture = future;

    return future.whenComplete(() {
      if (identical(_reconnectFuture, future)) {
        _reconnectFuture = null;
      }
    });
  }

  Future<void> _performReconnect() async {
    if (_isDisposed || _manualDisconnect) return;

    _isReconnecting = true;

    try {
      for (var attempt = 1; attempt <= maxReconnectAttempts; attempt++) {
        if (_isDisposed || _manualDisconnect) return;

        _reconnectAttempts = attempt;

        _setConnectionState(RemoteConnectionState.reconnecting);

        _log('Reconnect attempt $attempt of $maxReconnectAttempts.');

        if (attempt > 1) {
          await Future.delayed(reconnectDelay);
        }

        if (_isDisposed || _manualDisconnect) return;

        try {
          final callback = _reconnectCallback;

          if (callback == null) return;

          await callback();

          if (isConnected && _isReady) {
            _log('Automatic reconnection successful.');
            _reconnectAttempts = 0;
            return;
          }

          throw StateError(
            'Reconnect callback completed without an active connection.',
          );
        } catch (error) {
          _log('Reconnect attempt $attempt failed: $error');

          if (_isDisposed || _manualDisconnect) return;

          if (_socket != null) {
            await _terminateConnection(error: error);
          }
        }
      }

      _log('Maximum reconnect attempts reached.');

      _setConnectionState(RemoteConnectionState.disconnected);
    } finally {
      _isReconnecting = false;
    }
  }

  void _handleChunk(Uint8List chunk) {
    try {
      final frames = _decoder.addChunk(chunk);

      for (final frame in frames) {
        final message = RemoteMessage.fromBuffer(frame);

        if (!_messageController.isClosed) {
          _messageController.add(message);
        }

        _handleMessage(message);
      }
    } catch (error, stackTrace) {
      _log('Incoming message decoding failed: $error');

      if (!_messageController.isClosed) {
        _messageController.addError(error, stackTrace);
      }

      unawaited(_handleUnexpectedDisconnect(error: error));
    }
  }

  void _handleMessage(RemoteMessage message) {
    if (message.hasRemoteConfigure()) {
      _log('MESSAGE TYPE: RemoteConfigure');
      _handleConfigure(message.remoteConfigure);
      return;
    }

    if (message.hasRemoteSetActive()) {
      _log('MESSAGE TYPE: RemoteSetActive');
      _handleSetActive();
      return;
    }

    if (message.hasRemotePingRequest()) {
      _log('MESSAGE TYPE: RemotePingRequest');
      _handlePing(message.remotePingRequest);
      return;
    }

    if (message.hasRemoteImeKeyInject()) {
      _log('MESSAGE TYPE: RemoteImeKeyInject');
      _handleImeKeyInject(message.remoteImeKeyInject);
      return;
    }

    if (message.hasRemoteImeShowRequest()) {
      _log('MESSAGE TYPE: RemoteImeShowRequest');
      _handleImeShowRequest(message.remoteImeShowRequest);
      return;
    }

    if (message.hasRemoteImeBatchEdit()) {
      _log('MESSAGE TYPE: RemoteImeBatchEdit');
      _handleImeBatchEdit(message.remoteImeBatchEdit);
      return;
    }

    if (message.hasRemoteStart()) {
      _log('MESSAGE TYPE: RemoteStart');
      _handleStart(message.remoteStart);
      return;
    }

    if (message.hasRemoteError()) {
      _handleRemoteError(message.remoteError);
      return;
    }

    _log('MESSAGE TYPE: Unknown or unhandled message');
    _log('Incoming message: ${message.toProto3Json()}');
  }

  void _handleRemoteError(RemoteError remoteError) {
    _log('MESSAGE TYPE: RemoteError');
    _log('================================');
    _log('ANDROID TV PROTOCOL ERROR');
    _log('Remote error value: ${remoteError.value}');

    if (remoteError.hasMessage()) {
      final nestedMessage = remoteError.message;

      _log('Remote error contains nested message.');
      _log('Nested message: ${nestedMessage.toProto3Json()}');

      if (nestedMessage.hasRemoteConfigure()) {
        _log('Error related to: RemoteConfigure');
      } else if (nestedMessage.hasRemoteSetActive()) {
        _log('Error related to: RemoteSetActive');
      } else if (nestedMessage.hasRemoteKeyInject()) {
        _log('Error related to: RemoteKeyInject');
      } else if (nestedMessage.hasRemoteAppLinkLaunchRequest()) {
        _log('Error related to: RemoteAppLinkLaunchRequest');
      } else if (nestedMessage.hasRemoteAdjustVolumeLevel()) {
        _log('Error related to: RemoteAdjustVolumeLevel');
      } else if (nestedMessage.hasRemoteImeBatchEdit()) {
        _log('Error related to: RemoteImeBatchEdit');
      } else {
        _log('Error related to an unrecognized nested message.');
      }
    } else {
      _log('Remote error has no nested message.');
    }

    _log('================================');

    final error = StateError(
      'Android TV returned a remote protocol error. '
      'Value: ${remoteError.value}',
    );

    if (!_messageController.isClosed) {
      _messageController.addError(error);
    }

    unawaited(_handleUnexpectedDisconnect(error: error));
  }

  void _handleConfigure(RemoteConfigure configure) {
    _activeFeatures = _requestedFeatures & configure.code1;

    _log('TV supported features: ${configure.code1}');
    _log('Negotiated features: $_activeFeatures');
    _log('IME supported: $isImeSupported');

    _sendMessage(
      RemoteMessage(
        remoteConfigure: RemoteConfigure(
          code1: _activeFeatures,
          deviceInfo: RemoteDeviceInfo(
            unknown1: 1,
            unknown2: '1',
            packageName: 'atvremote',
            appVersion: '1.0.0',
          ),
        ),
      ),
    );
  }

  void _handleSetActive() {
    _log('Received RemoteSetActive.');

    _sendMessage(
      RemoteMessage(remoteSetActive: RemoteSetActive(active: _activeFeatures)),
    );
  }

  void _handlePing(RemotePingRequest request) {
    _sendMessage(
      RemoteMessage(remotePingResponse: RemotePingResponse(val1: request.val1)),
    );
  }

  void _handleImeKeyInject(RemoteImeKeyInject inject) {
    _log('Received RemoteImeKeyInject.');

    if (inject.hasAppInfo()) {
      _imeCounter = inject.appInfo.counter;
      _hasImeCounter = true;
      _log('IME app counter: $_imeCounter');
    }

    if (inject.hasTextFieldStatus()) {
      _imeFieldCounter = inject.textFieldStatus.counterField;
      _hasImeFieldCounter = true;
      _log('IME field counter: $_imeFieldCounter');
    } else {
      _log('No text field status in this message.');
    }

    _logImeState();
  }

  void _handleImeShowRequest(RemoteImeShowRequest request) {
    _log('Received RemoteImeShowRequest.');

    if (!request.hasRemoteTextFieldStatus()) {
      _log('IME show request has no text field status.');
      return;
    }

    _imeFieldCounter = request.remoteTextFieldStatus.counterField;

    _hasImeFieldCounter = true;

    _log('IME field counter: $_imeFieldCounter');

    _logImeState();
  }

  void _handleImeBatchEdit(RemoteImeBatchEdit batch) {
    _log('Received RemoteImeBatchEdit.');
    _log('Incoming IME counter: ${batch.imeCounter}');
    _log('Incoming field counter: ${batch.fieldCounter}');
    _logImeState();
  }

  void _logImeState() {
    _log('========== IME STATE ==========');
    _log('Connection ready: $_isReady');
    _log('IME supported: $isImeSupported');
    _log('IME counter: $_imeCounter');
    _log('Field counter: $_imeFieldCounter');
    _log('Has IME counter: $_hasImeCounter');
    _log('Has field counter: $_hasImeFieldCounter');
    _log('Can send text: $canSendText');
    _log('================================');
  }

  void _handleStart(RemoteStart start) {
    _isReady = start.started;

    _log('Received RemoteStart: ${start.started}');

    final completer = _readyCompleter;

    if (completer != null && !completer.isCompleted) {
      completer.complete(start.started);
    }

    if (!start.started) {
      _log('TV rejected or stopped the remote session.');

      unawaited(
        _terminateConnection(
          error: StateError('TV stopped the remote session.'),
        ),
      );

      return;
    }

    _logImeState();
  }

  void _sendMessage(RemoteMessage message) {
    final socket = _socket;

    if (socket == null || _isDisconnecting) {
      throw StateError('No active remote connection.');
    }

    final payload = message.writeToBuffer();
    final frame = ProtobufFrameCodec.encodeFrame(payload);

    socket.add(frame);

    _log(
      'Outgoing message queued. '
      'Payload bytes: ${payload.length}, '
      'frame bytes: ${frame.length}',
    );
  }

  void sendKey(RemoteKeyCode keyCode) {
    _ensureReady();

    _log('Sending key: $keyCode');

    _sendMessage(
      RemoteMessage(
        remoteKeyInject: RemoteKeyInject(
          keyCode: keyCode,
          direction: RemoteDirection.SHORT,
        ),
      ),
    );
  }

  void launchAppLink(String appLink) {
    _ensureReady();

    if (!isAppLinkSupported) {
      throw StateError('TV does not support App Link launching.');
    }

    final value = appLink.trim();

    if (value.isEmpty) {
      throw ArgumentError('App link cannot be empty.');
    }

    _log('Launching App Link: $value');

    _sendMessage(
      RemoteMessage(
        remoteAppLinkLaunchRequest: RemoteAppLinkLaunchRequest(appLink: value),
      ),
    );
  }

  void sendText(String text) {
    _log('Text send requested.');
    _log('Text length: ${text.length}');

    _ensureReady();

    if (!isImeSupported) {
      throw StateError('TV does not support IME text input.');
    }

    if (text.isEmpty) {
      throw ArgumentError('Text cannot be empty.');
    }

    if (!_hasImeCounter || !_hasImeFieldCounter) {
      throw StateError(
        'TV has not provided usable IME counters. '
        'Open a text field on the TV first.',
      );
    }

    final edit = RemoteEditInfo(
      insert: 1,
      textFieldStatus: RemoteImeObject(
        start: text.length,
        end: text.length,
        value: text,
      ),
    );

    _sendMessage(
      RemoteMessage(
        remoteImeBatchEdit: RemoteImeBatchEdit(
          imeCounter: _imeCounter,
          fieldCounter: _imeFieldCounter,
          editInfo: [edit],
        ),
      ),
    );

    _log('RemoteImeBatchEdit queued to socket.');
  }

  Future<void> focusSearchField() async {
    _ensureReady();

    _log('Checking current TV text field status.');

    await Future.delayed(const Duration(milliseconds: 250));

    _logImeState();

    if (canSendText) {
      _log('IME field status is available.');
    } else {
      _log(
        'No confirmed active IME field. '
        'Select the TV search input manually.',
      );
    }
  }

  void startLongPress(RemoteKeyCode keyCode) {
    _ensureReady();

    _sendMessage(
      RemoteMessage(
        remoteKeyInject: RemoteKeyInject(
          keyCode: keyCode,
          direction: RemoteDirection.START_LONG,
        ),
      ),
    );
  }

  void endLongPress(RemoteKeyCode keyCode) {
    _ensureReady();

    _sendMessage(
      RemoteMessage(
        remoteKeyInject: RemoteKeyInject(
          keyCode: keyCode,
          direction: RemoteDirection.END_LONG,
        ),
      ),
    );
  }

  void _ensureReady() {
    if (_isDisposed) {
      throw StateError('Remote service has been disposed.');
    }

    if (!_isReady || _socket == null || _isDisconnecting) {
      throw StateError('Remote session is not ready.');
    }
  }

  void up() => sendKey(RemoteKeyCode.KEYCODE_DPAD_UP);

  void down() => sendKey(RemoteKeyCode.KEYCODE_DPAD_DOWN);

  void left() => sendKey(RemoteKeyCode.KEYCODE_DPAD_LEFT);

  void right() => sendKey(RemoteKeyCode.KEYCODE_DPAD_RIGHT);

  void select() => sendKey(RemoteKeyCode.KEYCODE_DPAD_CENTER);

  void back() => sendKey(RemoteKeyCode.KEYCODE_BACK);

  void home() => sendKey(RemoteKeyCode.KEYCODE_HOME);

  void menu() => sendKey(RemoteKeyCode.KEYCODE_MENU);

  void deleteCharacter() => sendKey(RemoteKeyCode.KEYCODE_DEL);

  void enter() => sendKey(RemoteKeyCode.KEYCODE_ENTER);

  void volumeUp() => sendKey(RemoteKeyCode.KEYCODE_VOLUME_UP);

  void volumeDown() => sendKey(RemoteKeyCode.KEYCODE_VOLUME_DOWN);

  void mute() => sendKey(RemoteKeyCode.KEYCODE_VOLUME_MUTE);

  void adjustVolume() {
    _ensureReady();

    if (!isVolumeProtocolSupported) {
      throw StateError('TV does not support volume protocol.');
    }

    _log('Sending volume adjustment request.');

    _sendMessage(
      RemoteMessage(remoteAdjustVolumeLevel: RemoteAdjustVolumeLevel()),
    );
  }

  void power() => sendKey(RemoteKeyCode.KEYCODE_POWER);

  void playPause() => sendKey(RemoteKeyCode.KEYCODE_MEDIA_PLAY_PAUSE);

  void stop() => sendKey(RemoteKeyCode.KEYCODE_MEDIA_STOP);

  void next() => sendKey(RemoteKeyCode.KEYCODE_MEDIA_NEXT);

  void previous() => sendKey(RemoteKeyCode.KEYCODE_MEDIA_PREVIOUS);

  Future<void> _terminateConnection({
    Object? error,
    int? expectedGeneration,
  }) async {
    if (expectedGeneration != null &&
        expectedGeneration != _connectionGeneration) {
      return;
    }

    final existing = _terminationFuture;

    if (existing != null) {
      await existing;
      return;
    }

    final future = _performTermination(error: error);

    _terminationFuture = future;

    try {
      await future;
    } finally {
      if (identical(_terminationFuture, future)) {
        _terminationFuture = null;
      }
    }
  }

  Future<void> _performTermination({Object? error}) async {
    _isDisconnecting = true;

    final subscription = _subscription;
    final socket = _socket;
    final completer = _readyCompleter;

    _subscription = null;
    _socket = null;
    _readyCompleter = null;

    _isReady = false;

    _setConnectionState(RemoteConnectionState.disconnected);

    _resetImeState();
    _decoder.reset();

    try {
      if (completer != null && !completer.isCompleted) {
        completer.completeError(
          error ??
              StateError(
                'Remote connection closed before the session started.',
              ),
        );
      }

      await subscription?.cancel();
      await socket?.close();
    } catch (cleanupError) {
      _log('Connection cleanup error: $cleanupError');
    } finally {
      _isDisconnecting = false;
    }
  }

  Future<void> disconnect() async {
    _manualDisconnect = true;
    _reconnectAttempts = 0;
    _connectionGeneration++;

    await _terminateConnection(
      error: StateError('Remote connection was disconnected.'),
    );
  }

  Future<void> dispose() async {
    if (_isDisposed) return;

    _isDisposed = true;
    _manualDisconnect = true;
    _reconnectCallback = null;

    await disconnect();

    if (!_messageController.isClosed) {
      await _messageController.close();
    }

    if (!_connectionStateController.isClosed) {
      await _connectionStateController.close();
    }
  }
}
