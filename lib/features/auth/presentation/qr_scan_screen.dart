import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_motion.dart';
import '../../../core/widgets/animated_primitives.dart';
import '../../../core/widgets/app_toast.dart';
import '../../../data/mock/hostel_seed_data.dart';
import '../../../data/providers/repository_providers.dart';

/// Parsed payload from a `hisabmate://connect?uid=...&code=...&name=...` QR code.
class ConnectQrPayload {
  const ConnectQrPayload({
    required this.uid,
    required this.shortCode,
    this.displayName,
  });

  final String uid;
  final String shortCode;
  final String? displayName;
}

/// Pure parser for 1-on-1 HisabMate friend-connect QR URIs.
class ConnectQrParser {
  const ConnectQrParser._();

  static ConnectQrPayload? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    if (uri.scheme.toLowerCase() != 'hisabmate') return null;
    if (uri.host.toLowerCase() != 'connect') return null;

    final uid = uri.queryParameters['uid']?.trim();
    final shortCode = uri.queryParameters['code']?.trim().toUpperCase();
    if (uid == null || uid.isEmpty || shortCode == null || shortCode.isEmpty) {
      return null;
    }

    final rawName = uri.queryParameters['name']?.trim();
    return ConnectQrPayload(
      uid: uid,
      shortCode: shortCode,
      displayName: (rawName == null || rawName.isEmpty) ? null : rawName,
    );
  }
}

/// Camera QR Scanner + Manual ShortCode/Phone fallback for 1-on-1 Roommate Linking.
class QrScanScreen extends ConsumerStatefulWidget {
  const QrScanScreen({super.key});

  @override
  ConsumerState<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends ConsumerState<QrScanScreen> {
  final TextEditingController _manualCtrl = TextEditingController();
  late final MobileScannerController _scannerController;

  bool _isProcessing = false;
  bool _hasLinked = false;
  String? _statusMessage;
  bool _isError = false;
  String? _cameraNotice;

  bool get _isCameraPlatformSupported =>
      kIsWeb ||
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  @override
  void initState() {
    super.initState();
    _scannerController = MobileScannerController(autoStart: false);
    if (_isCameraPlatformSupported) {
      unawaited(_startCameraSafely());
    } else {
      _cameraNotice =
          'Camera QR scanning is unavailable on this platform. Enter your roommate\'s 6-char Hostel Code or phone number below.';
    }
  }

  Future<void> _startCameraSafely() async {
    try {
      await _scannerController.start();
    } on MissingPluginException {
      if (mounted) {
        setState(() {
          _cameraNotice =
              'Camera plugin unavailable in this environment. Use manual Hostel Code lookup below.';
        });
      }
    } on UnimplementedError {
      if (mounted) {
        setState(() {
          _cameraNotice =
              'Camera preview is not supported here. Use manual Hostel Code lookup below.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _cameraNotice =
              'Camera permission or hardware unavailable. Use manual Hostel Code lookup below.';
        });
      }
    }
  }

  @override
  void dispose() {
    _manualCtrl.dispose();
    unawaited(_disposeScannerSafely());
    super.dispose();
  }

  Future<void> _disposeScannerSafely() async {
    try {
      await _scannerController.dispose();
    } catch (_) {
      // Ignore MissingPluginException / disposal races on headless runners.
    }
  }

  void _onBarcodeCapture(BarcodeCapture capture) {
    if (_isProcessing || _hasLinked) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue ?? barcode.displayValue;
      if (raw == null || raw.trim().isEmpty) continue;
      final parsed = ConnectQrParser.tryParse(raw);
      if (parsed != null) {
        unawaited(_processRawInput(raw));
        return;
      }
    }
  }

  Future<void> _processRawInput(String rawInput) async {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty || _isProcessing) return;

    setState(() {
      _isProcessing = true;
      _statusMessage = null;
      _isError = false;
    });

    try {
      final currentUser = switch (ref.read(currentUserProvider)) {
        AsyncData(:final value) when value != null => value,
        _ => ref.read(authRepositoryProvider).currentUserSync ??
            HostelSeedData.demoUser,
      };

      final parsedQr = ConnectQrParser.tryParse(trimmed);
      if (parsedQr != null && parsedQr.uid == currentUser.uid) {
        if (mounted) {
          setState(() {
            _statusMessage = 'You cannot link with your own Hostel QR.';
            _isError = true;
          });
        }
        return;
      }

      final lookupQuery = parsedQr?.shortCode ?? trimmed;
      final contactRepo = ref.read(contactRepositoryProvider);
      final targetUser = await contactRepo.lookupAppUserByCodeOrPhone(
        lookupQuery,
      );

      if (targetUser == null) {
        if (mounted) {
          setState(() {
            _statusMessage = 'No hostel mate found for "$lookupQuery".';
            _isError = true;
          });
        }
        return;
      }

      if (targetUser.uid == currentUser.uid) {
        if (mounted) {
          setState(() {
            _statusMessage = 'You cannot link with yourself.';
            _isError = true;
          });
        }
        return;
      }

      await contactRepo.linkAppUserContact(
        currentUser: currentUser,
        targetUser: targetUser,
      );

      _hasLinked = true;
      if (!mounted) return;
      AppToast.show(
        context,
        message: 'Linked ${targetUser.displayName} (${targetUser.shortCode})!',
        clearFloatingNav: false,
      );
      if (context.canPop()) {
        context.pop();
      } else {
        setState(() {
          _statusMessage =
              'Linked ${targetUser.displayName} (${targetUser.shortCode})!';
          _isError = false;
        });
      }
    } catch (e) {
      if (mounted) {
        final friendly = switch (e) {
          ArgumentError(:final message)
              when message is String &&
                  message.trim().isNotEmpty &&
                  !message.toLowerCase().contains('http') &&
                  !message.toLowerCase().contains('neon') &&
                  !message.toLowerCase().contains('postgres') &&
                  !message.toLowerCase().contains('exception') =>
            message.trim(),
          _ => 'Could not link roommate. Please try again.',
        };
        setState(() {
          _statusMessage = friendly;
          _isError = true;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brightness = theme.brightness;
    final accentColor = AppColors.accentFor(brightness);
    final statusColor = _isError
        ? AppColors.deboFor(brightness)
        : AppColors.paboFor(brightness);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Scan Roommate QR'),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = math.max(
              16.0,
              (constraints.maxWidth - 640.0) / 2,
            );
            final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

            return ListView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                16,
                horizontalPadding,
                bottomInset + 24,
              ),
              children: [
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        height: 250,
                        child: _cameraNotice != null ||
                                !_isCameraPlatformSupported
                            ? _CameraFallbackView(
                                message: _cameraNotice ??
                                    'Camera unavailable. Use manual code entry below.',
                              )
                            : Stack(
                                fit: StackFit.expand,
                                children: [
                                  MobileScanner(
                                    controller: _scannerController,
                                    onDetect: _onBarcodeCapture,
                                    errorBuilder: (context, error) {
                                      return const _CameraFallbackView(
                                        message:
                                            'Camera unavailable. Check camera permission or enter the 6-char code below.',
                                      );
                                    },
                                  ),
                                  IgnorePointer(
                                    child: Center(
                                      child: AnimatedContainer(
                                        duration: AppMotion.durationFor(
                                          context,
                                          AppMotion.state,
                                        ),
                                        curve: AppMotion.decelerate,
                                        width: 180,
                                        height: 180,
                                        decoration: BoxDecoration(
                                          borderRadius:
                                              BorderRadius.circular(24),
                                          border: Border.all(
                                            color: _hasLinked
                                                ? AppColors.paboFor(brightness)
                                                : (_isError
                                                    ? AppColors.deboFor(
                                                        brightness,
                                                      )
                                                    : accentColor),
                                            width: 2.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Text(
                          'Point your camera at a roommate\'s HisabMate QR in Profile & Settings to establish a 1-on-1 synced khata.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Or Link by Hostel Code / Phone',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Enter a 6-character code (e.g. HM305A), BD phone number, or paste a hisabmate://connect URI.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _manualCtrl,
                          textInputAction: TextInputAction.search,
                          onSubmitted: _processRawInput,
                          decoration: const InputDecoration(
                            labelText: 'Hostel Code / Phone / QR URI',
                            hintText: 'HM305A or 01799887766',
                            prefixIcon: Icon(Icons.qr_code_scanner_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _isProcessing
                              ? null
                              : () => _processRawInput(_manualCtrl.text),
                          icon: _isProcessing
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.person_add_alt_1_rounded),
                          label: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              _isProcessing
                                  ? 'Linking...'
                                  : 'Find & Link Roommate',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                        SmoothSizeSwitcher(
                          child: _statusMessage == null
                              ? const SizedBox.shrink(
                                  key: ValueKey<String>('qr_status_empty'),
                                )
                              : Padding(
                                  key: ValueKey<String>(
                                    'qr_status_${_isError}_${_statusMessage!}',
                                  ),
                                  padding: const EdgeInsets.only(top: 12),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: statusColor.withAlpha(24),
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: statusColor.withAlpha(80),
                                      ),
                                    ),
                                    child: Text(
                                      _statusMessage!,
                                      style: TextStyle(
                                        color: statusColor,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CameraFallbackView extends StatelessWidget {
  const _CameraFallbackView({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colorScheme.surfaceContainerHighest,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.qr_code_2_rounded,
                size: 52,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
