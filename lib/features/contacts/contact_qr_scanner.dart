import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Native scanning stays local: Android bundles the ML Kit model and iOS uses
/// the system Vision framework. Don't start the browser scanner, whose
/// fallback can fetch a decoder from a CDN.
bool get contactQrScanSupported =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

/// Opens the camera and returns the first QR payload without opening links
/// or interpreting any of its content. Cancellation returns null.
Future<String?> scanContactQrCode(
  BuildContext context, {
  required String title,
  required String instruction,
  required String permissionDenied,
  required String unavailable,
}) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    builder: (_) => _ContactQrScanner(
      title: title,
      instruction: instruction,
      permissionDenied: permissionDenied,
      unavailable: unavailable,
      supported: contactQrScanSupported,
    ),
  ),
);

class _ContactQrScanner extends StatefulWidget {
  const _ContactQrScanner({
    required this.title,
    required this.instruction,
    required this.permissionDenied,
    required this.unavailable,
    required this.supported,
  });

  final String title;
  final String instruction;
  final String permissionDenied;
  final String unavailable;
  final bool supported;

  @override
  State<_ContactQrScanner> createState() => _ContactQrScannerState();
}

class _ContactQrScannerState extends State<_ContactQrScanner>
    with WidgetsBindingObserver {
  MobileScannerController? _controller;
  Future<void> _cameraOperation = Future.value();
  bool _returned = false;
  bool _foreground = true;
  MobileScannerErrorCode? _controllerError;

  @override
  void initState() {
    super.initState();
    if (!widget.supported) return;
    _controller = MobileScannerController(
      autoStart: false,
      formats: const [BarcodeFormat.qrCode],
      // The route already returns exactly once. Allow another detection if
      // the first frame arrived during a route or lifecycle transition.
      detectionSpeed: DetectionSpeed.normal,
      returnImage: false,
    );
    final life = WidgetsBinding.instance.lifecycleState;
    _foreground = life == null || life == AppLifecycleState.resumed;
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncCamera();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (active == _foreground) return;
    _foreground = active;
    _syncCamera();
  }

  // Permission dialogs can interrupt startup by changing the lifecycle.
  // Sequential camera operations avoid starting or stopping in parallel.
  void _syncCamera() {
    final controller = _controller;
    if (controller == null) return;
    _cameraOperation = _cameraOperation.then((_) async {
      if (!mounted) return;
      try {
        if (!_foreground || _returned) {
          await controller.stop();
        } else if (!controller.value.isRunning) {
          if (_controllerError != null) {
            setState(() => _controllerError = null);
          }
          await controller.start();
          // Clear any native crop left by a previous preview/hot reload.
          if (controller.value.isRunning) {
            await controller.updateScanWindow(null);
          }
        }
      } on MobileScannerException catch (error) {
        if (mounted && !_returned) {
          setState(() => _controllerError = error.errorCode);
        }
      } on Exception {
        if (mounted && !_returned) {
          setState(
            () => _controllerError = MobileScannerErrorCode.genericError,
          );
        }
      }
    });
  }

  void _detected(BarcodeCapture capture) {
    if (!mounted ||
        _returned ||
        !_foreground ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    for (final barcode in capture.barcodes) {
      final result = barcode.rawValue;
      if (barcode.format != BarcodeFormat.qrCode ||
          result == null ||
          result.trim().isEmpty) {
        continue;
      }
      _returned = true;
      _syncCamera();
      Navigator.of(context).pop(result);
      return;
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    if (controller != null) {
      WidgetsBinding.instance.removeObserver(this);
      _controller = null;
      unawaited(_disposeCamera(controller));
    }
    super.dispose();
  }

  Future<void> _disposeCamera(MobileScannerController controller) async {
    try {
      await controller.dispose();
    } on Exception {
      // The platform may already have released a disconnected camera.
    }
  }

  @override
  Widget build(BuildContext context) {
    final scanner = _controller;
    return PopScope<String>(
      onPopInvokedWithResult: (popped, _) {
        if (!popped || _returned) return;
        _returned = true;
        _syncCamera();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: scanner == null
                    ? _CameraMessage(message: widget.unavailable)
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Flexible(
                            flex: 5,
                            child: _controllerError == null
                                ? _preview(scanner)
                                : _cameraError(_controllerError!),
                          ),
                          const SizedBox(height: 16),
                          Flexible(
                            child: SingleChildScrollView(
                              child: Text(
                                widget.instruction,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.bodyLarge,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _preview(MobileScannerController controller) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: ValueListenableBuilder(
      valueListenable: controller,
      builder: (context, camera, _) => LayoutBuilder(
        builder: (context, constraints) {
          final size = constraints.biggest;
          final side = math.min(
            280.0,
            math.min(size.width, size.height) * 0.72,
          );
          final window = Rect.fromCenter(
            center: size.center(Offset.zero),
            width: side,
            height: side,
          );
          return Stack(
            fit: StackFit.expand,
            children: [
              MobileScanner(
                controller: controller,
                fit: BoxFit.cover,
                useAppLifecycleState: false,
                tapToFocus: true,
                errorBuilder: (_, error) => _cameraError(error.errorCode),
                onDetect: _detected,
              ),
              // Keep the guide in preview coordinates. Decode the whole frame
              // so a readable QR just outside the guide still works.
              if (camera.isRunning && camera.error == null)
                IgnorePointer(
                  child: CustomPaint(
                    key: const ValueKey('contact-qr-guide'),
                    painter: _QrTargetPainter(window),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );

  Widget _cameraError(MobileScannerErrorCode code) => _CameraMessage(
    message: code == MobileScannerErrorCode.permissionDenied
        ? widget.permissionDenied
        : widget.unavailable,
  );
}

class _CameraMessage extends StatelessWidget {
  const _CameraMessage({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.no_photography_outlined, size: 32),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _QrTargetPainter extends CustomPainter {
  const _QrTargetPainter(this.window);

  final Rect window;

  @override
  void paint(Canvas canvas, Size size) {
    final cutout = RRect.fromRectAndRadius(window, const Radius.circular(12));
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Offset.zero & size)
        ..addRRect(cutout),
      Paint()..color = const Color(0x66000000),
    );
    canvas.drawRRect(
      cutout,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(_QrTargetPainter oldDelegate) =>
      oldDelegate.window != window;
}
