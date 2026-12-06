import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kp_sk_app/features/contacts/contact_qr_scanner.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

const _methods = MethodChannel('dev.steenbakker.mobile_scanner/scanner/method');
const _events = MethodChannel('dev.steenbakker.mobile_scanner/scanner/event');
const _orientation = MethodChannel(
  'dev.steenbakker.mobile_scanner/scanner/deviceOrientation',
);
const _payload = 'BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Jo Test\r\nEND:VCARD';

void main() {
  testWidgets(
    'unsupported platforms show the explanation without enabling the camera',
    (tester) async {
      final calls = _mockCamera(tester);
      await _openScanner(tester, (_) {});
      expect(find.text('Scanning is unavailable here.'), findsOneWidget);
      expect(find.byType(MobileScanner), findsNothing);
      expect(calls, isEmpty);
    },
    variant: TargetPlatformVariant({TargetPlatform.windows}),
  );

  testWidgets(
    'denied camera access is explained and never starts the preview',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final calls = _mockCamera(tester, grant: false);
      await _openScanner(tester, (_) {});
      expect(calls, containsAll(['state', 'request']));
      expect(calls, isNot(contains('start')));
      expect(find.text('Enable camera access in settings.'), findsOneWidget);
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS}),
  );

  testWidgets('the camera pauses in the background and resumes on return', (
    tester,
  ) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final calls = _mockCamera(tester);
    await _openScanner(tester, (_) {});
    expect(calls.where((method) => method == 'start'), hasLength(1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(calls.last, 'stop');

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(calls.where((method) => method == 'start'), hasLength(2));
  }, variant: TargetPlatformVariant({TargetPlatform.iOS}));

  testWidgets(
    'first camera QR is returned once and camera stops on route close',
    (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      final calls = _mockCamera(tester);
      final returned = <String?>[];
      await _openScanner(tester, returned.add);
      final scanner = tester.widget<MobileScanner>(find.byType(MobileScanner));
      expect(scanner.controller!.formats, [BarcodeFormat.qrCode]);
      expect(scanner.controller!.returnImage, isFalse);
      expect(scanner.scanWindow, isNull);
      expect(scanner.controller!.detectionSpeed, DetectionSpeed.normal);
      expect(calls, contains('updateScanWindow'));
      final preview = tester.getRect(find.byType(MobileScanner));
      final guide = tester.getRect(
        find.byKey(const ValueKey('contact-qr-guide')),
      );
      expect(guide, preview);

      expect(calls, contains('start'));
      scanner.onDetect!(
        const BarcodeCapture(
          barcodes: [
            Barcode(format: BarcodeFormat.ean13, rawValue: '12345'),
            Barcode(format: BarcodeFormat.qrCode, rawValue: ' '),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MobileScanner), findsOneWidget);
      expect(returned, isEmpty);

      scanner.onDetect!(
        const BarcodeCapture(
          barcodes: [
            Barcode(format: BarcodeFormat.qrCode, rawValue: _payload),
            Barcode(format: BarcodeFormat.qrCode, rawValue: 'ignored'),
          ],
        ),
      );
      scanner.onDetect!(
        const BarcodeCapture(
          barcodes: [Barcode(format: BarcodeFormat.qrCode, rawValue: 'late')],
        ),
      );
      await tester.pumpAndSettle();
      expect(returned, [_payload]);
      expect(find.byType(MobileScanner), findsNothing);
      expect(calls.last, 'stop');
    },
    variant: TargetPlatformVariant({TargetPlatform.iOS}),
  );
}

List<String> _mockCamera(WidgetTester tester, {bool grant = true}) {
  final messenger = tester.binding.defaultBinaryMessenger;
  final calls = <String>[];
  messenger.setMockMethodCallHandler(_methods, (call) async {
    calls.add(call.method);
    return switch (call.method) {
      'state' => grant ? 1 : 0,
      'request' => grant,
      'start' => {
        'textureId': 7,
        'cameraDirection': 1,
        'numberOfCameras': 1,
        'size': {'width': 640.0, 'height': 480.0},
      },
      _ => null,
    };
  });
  messenger.setMockMethodCallHandler(_events, (_) async => null);
  messenger.setMockMethodCallHandler(_orientation, (_) async => null);
  return calls;
}

Future<void> _openScanner(
  WidgetTester tester,
  ValueChanged<String?> onResult,
) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              onResult(
                await scanContactQrCode(
                  context,
                  title: 'Scan QR code',
                  instruction: 'Point at the other person’s QR code.',
                  permissionDenied: 'Enable camera access in settings.',
                  unavailable: 'Scanning is unavailable here.',
                ),
              );
            },
            child: const Text('Open scanner'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open scanner'));
  await tester.pumpAndSettle();
}
