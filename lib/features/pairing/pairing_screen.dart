import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../services/pairing/android_tv_certificate_service.dart';
import '../../services/pairing/android_tv_pairing_coordinator.dart';
import '../../services/pairing/android_tv_pairing_protocol.dart';
import '../../services/pairing/android_tv_pairing_service.dart';
import '../../services/pairing/android_tv_public_key_service.dart';
import '../../services/pairing/pairing_secret_service.dart';
import '../../services/storage/paired_device_storage.dart';

const Color _white = Color(0xFFF5F5F5);
const Color _black = Color(0xFF050505);
const Color _muted = Color(0xFF929292);
const Color _border = Color(0xFF303030);
const Color _surface = Color(0xFF141414);
const Color _surfaceLight = Color(0xFF202020);
const Color _error = Color(0xFFD0D0D0);

class PairingScreen extends StatefulWidget {
  final String deviceName;
  final String host;

  const PairingScreen({
    super.key,
    required this.deviceName,
    required this.host,
  });

  @override
  State<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends State<PairingScreen> {
  final TextEditingController _codeController = TextEditingController();
  final FocusNode _codeFocusNode = FocusNode();

  late final AndroidTvPairingCoordinator _coordinator;

  StreamSubscription<PairingCoordinatorState>? _subscription;

  PairingCoordinatorState? _pairingState;

  String? _errorMessage;
  bool _isSubmitting = false;
  bool _hasStarted = false;

  PairingCoordinatorStage get _stage =>
      _pairingState?.stage ?? PairingCoordinatorStage.idle;

  bool get _isWaitingForCode =>
      _stage == PairingCoordinatorStage.waitingForPairingCode;

  bool get _isFailed => _stage == PairingCoordinatorStage.failed;

  bool get _isBusy =>
      _stage == PairingCoordinatorStage.connecting ||
      _stage == PairingCoordinatorStage.verifyingPairingCode ||
      _stage == PairingCoordinatorStage.savingDevice ||
      _isSubmitting;

  @override
  void initState() {
    super.initState();

    _coordinator = AndroidTvPairingCoordinator(
      pairingService: AndroidTvPairingService(),
      certificateService: AndroidTvCertificateService(),
      publicKeyService: AndroidTvPublicKeyService(),
      protocol: AndroidTvPairingProtocol(secretService: PairingSecretService()),
      deviceStorage: PairedDeviceStorage(),
    );

    _subscription = _coordinator.states.listen(_handlePairingState);

    _startPairing();
  }

  Future<void> _startPairing() async {
    if (_hasStarted) return;

    _hasStarted = true;

    if (mounted) {
      setState(() {
        _errorMessage = null;
        _pairingState = const PairingCoordinatorState(
          stage: PairingCoordinatorStage.connecting,
        );
      });
    }

    try {
      await _coordinator.start(
        host: widget.host,
        deviceName: widget.deviceName,
      );
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = error.toString();
      });
    }
  }

  void _handlePairingState(PairingCoordinatorState state) {
    if (!mounted) return;

    setState(() {
      _pairingState = state;
      _isSubmitting = false;

      if (state.stage == PairingCoordinatorStage.failed) {
        _errorMessage = state.error ?? 'Pairing failed.';
      } else if (state.stage != PairingCoordinatorStage.waitingForPairingCode) {
        _errorMessage = null;
      }
    });

    if (state.stage == PairingCoordinatorStage.waitingForPairingCode) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _codeFocusNode.requestFocus();
        }
      });
    }

    if (state.stage == PairingCoordinatorStage.paired) {
      Navigator.of(context).pop(true);
    }
  }

  void _submitCode() {
    final code = _codeController.text.trim().toUpperCase();

    if (!RegExp(r'^[0-9A-F]{6}$').hasMatch(code)) {
      setState(() {
        _errorMessage = 'Please enter the 6-character code shown on your TV.';
      });
      return;
    }

    if (!_isWaitingForCode || _isSubmitting) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      _coordinator.submitPairingCode(code);
    } catch (error) {
      setState(() {
        _isSubmitting = false;
        _errorMessage = error.toString();
      });
    }
  }

  String get _statusMessage {
    switch (_stage) {
      case PairingCoordinatorStage.idle:
        return 'Preparing a secure connection';
      case PairingCoordinatorStage.connecting:
        return 'Connecting to your television';
      case PairingCoordinatorStage.waitingForPairingCode:
        return 'Your TV is ready for verification';
      case PairingCoordinatorStage.verifyingPairingCode:
        return 'Verifying your pairing code';
      case PairingCoordinatorStage.savingDevice:
        return 'Securing and saving your device';
      case PairingCoordinatorStage.paired:
        return 'Your television is connected';
      case PairingCoordinatorStage.failed:
        return 'Connection could not be established';
    }
  }

  @override
  void dispose() {
    _codeController.dispose();
    _codeFocusNode.dispose();
    _subscription?.cancel();
    unawaited(_coordinator.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        brightness: Brightness.dark,
        primaryColor: _white,
        scaffoldBackgroundColor: _black,
        colorScheme: const ColorScheme.dark(
          primary: _white,
          onPrimary: _black,
          secondary: _white,
          onSecondary: _black,
          surface: _surface,
          onSurface: _white,
          error: _error,
          onError: _black,
        ),
        textSelectionTheme: const TextSelectionThemeData(
          cursorColor: _white,
          selectionColor: Color(0xFF555555),
          selectionHandleColor: _white,
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: _white,
          circularTrackColor: _surfaceLight,
        ),
      ),
      child: Scaffold(
        backgroundColor: _black,
        appBar: AppBar(
          backgroundColor: _black,
          foregroundColor: _white,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          centerTitle: true,
          title: const Text(
            'Connect Device',
            style: TextStyle(
              color: _white,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(23, 20, 23, 25),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 45,
                  ),
                  child: IntrinsicHeight(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildDeviceHeader(),
                        if (_isBusy && !_isWaitingForCode) ...[
                          const SizedBox(height: 30),
                          _buildProgressStatus(),
                        ],
                        if (_isWaitingForCode) ...[
                          const SizedBox(height: 38),
                          _buildPairingCodeSection(),
                        ],
                        if (_isFailed) ...[
                          const SizedBox(height: 24),
                          _buildErrorSection(),
                        ],
                        const Spacer(),
                        const SizedBox(height: 35),
                        _buildBottomAction(),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDeviceHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Center(
          child: Container(
            width: 106,
            height: 106,
            decoration: BoxDecoration(
              color: _surface,
              shape: BoxShape.circle,
              border: Border.all(color: _border, width: 1),
            ),
            child: const Icon(Icons.tv_rounded, color: _white, size: 48),
          ),
        ),
        const SizedBox(height: 22),
        Center(
          child: Text(
            widget.deviceName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _white,
              fontSize: 23,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.lan_rounded, color: _muted, size: 14),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                widget.host,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _muted, fontSize: 12),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _border),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline_rounded, color: _white, size: 13),
              SizedBox(width: 6),
              Text(
                'SECURE PAIRING',
                style: TextStyle(
                  color: _muted,
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProgressStatus() {
    return Row(
      children: [
        const SizedBox(
          width: 17,
          height: 17,
          child: CircularProgressIndicator(strokeWidth: 2, color: _white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            _statusMessage,
            style: const TextStyle(
              color: _muted,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPairingCodeSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Pairing code',
          style: TextStyle(
            color: _white,
            fontSize: 20,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Enter the 6-character code displayed on your television.',
          style: TextStyle(color: _muted, fontSize: 12, height: 1.5),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _codeController,
          focusNode: _codeFocusNode,
          enabled: !_isBusy,
          cursorColor: _white,
          keyboardType: TextInputType.text,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          maxLength: 6,
          onChanged: (_) {
            if (_errorMessage != null) {
              setState(() => _errorMessage = null);
            }
          },
          onSubmitted: (_) => _submitCode(),
          style: const TextStyle(
            color: _white,
            fontSize: 25,
            fontWeight: FontWeight.w700,
            letterSpacing: 10,
          ),
          decoration: InputDecoration(
            hintText: 'A1B2C3',
            hintStyle: TextStyle(
              color: _muted.withValues(alpha: 0.35),
              fontSize: 21,
              letterSpacing: 7,
            ),
            counterText: '',
            filled: true,
            fillColor: _surface,
            contentPadding: const EdgeInsets.symmetric(
              vertical: 19,
              horizontal: 12,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: _border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: _white, width: 1.4),
            ),
            disabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(13),
              borderSide: const BorderSide(color: _border),
            ),
          ),
        ),
        if (_errorMessage != null) ...[
          const SizedBox(height: 12),
          _buildInlineError(_errorMessage!),
        ],
        const SizedBox(height: 14),
        const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, color: _muted, size: 15),
            SizedBox(width: 8),
            Expanded(
              child: Text(
                'Make sure the code matches the one currently shown on your TV.',
                style: TextStyle(color: _muted, fontSize: 11, height: 1.5),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildErrorSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: _border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.error_outline_rounded, color: _error, size: 19),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Unable to connect',
                  style: TextStyle(
                    color: _white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _errorMessage ?? 'An unexpected pairing error occurred.',
                  style: const TextStyle(
                    color: _muted,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInlineError(String message) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.error_outline_rounded, color: _error, size: 16),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(color: _error, fontSize: 11, height: 1.5),
          ),
        ),
      ],
    );
  }

  Widget _buildBottomAction() {
    if (_isFailed) {
      return SizedBox(
        width: double.infinity,
        height: 53,
        child: OutlinedButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: OutlinedButton.styleFrom(
            foregroundColor: _white,
            side: const BorderSide(color: _border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
          child: const Text(
            'Go Back',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );
    }

    if (!_isWaitingForCode) {
      return SizedBox(
        width: double.infinity,
        height: 53,
        child: OutlinedButton(
          onPressed: () => Navigator.of(context).pop(false),
          style: OutlinedButton.styleFrom(
            foregroundColor: _muted,
            side: const BorderSide(color: _border),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
          child: const Text('Cancel'),
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      height: 54,
      child: ElevatedButton(
        onPressed: _isBusy ? null : _submitCode,
        style: ElevatedButton.styleFrom(
          backgroundColor: _white,
          foregroundColor: _black,
          surfaceTintColor: Colors.transparent,
          disabledBackgroundColor: _surfaceLight,
          disabledForegroundColor: _muted,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
          ),
        ),
        child: _isBusy
            ? const SizedBox(
                width: 21,
                height: 21,
                child: CircularProgressIndicator(strokeWidth: 2, color: _black),
              )
            : const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.link_rounded, size: 19, color: _black),
                  SizedBox(width: 9),
                  Text(
                    'Connect to TV',
                    style: TextStyle(
                      color: _black,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
