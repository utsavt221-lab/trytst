import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fake_upi_detector/classify/app_classifier.dart';
import 'package:fake_upi_detector/pipeline/types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const emptyLine = OcrLine('', 0, 0, 1, 1);

  final prepared = Prepared(Uint8List(0), 100, 200, 100);

  test('Identifies Google Pay', () async {
    final doc = OcrDoc([const OcrLine('Google Pay', 0, 0, 1, 1)]);

    expect(await classifyApp(prepared, doc), 'gpay');
  });

  test('Identifies PhonePe', () async {
    final doc = OcrDoc([const OcrLine('PhonePe', 0, 0, 1, 1)]);

    expect(await classifyApp(prepared, doc), 'phonepe');
  });

  test('Identifies Paytm', () async {
    final doc = OcrDoc([const OcrLine('Paytm', 0, 0, 1, 1)]);

    expect(await classifyApp(prepared, doc), 'paytm');
  });

  test('Unknown text returns unknown', () async {
    final doc = OcrDoc([emptyLine]);

    expect(await classifyApp(prepared, doc), 'unknown');
  });

  test(
    'Google Pay footer identifies a receipt with other app mentions',
    () async {
      const doc = OcrDoc([
        OcrLine('Google Pay', 0.4, 0.96, 0.2, 0.03),
        OcrLine('Completed', 0.4, 0.39, 0.2, 0.03),
        OcrLine('Recipient on Paytm', 0.1, 0.66, 0.6, 0.03),
        OcrLine('Sender on Google Pay', 0.1, 0.73, 0.6, 0.03),
        OcrLine('Paytm', 0.1, 0.67, 0.2, 0.03),
      ]);

      expect(await classifyApp(prepared, doc), 'gpay');
    },
  );

  test('Conflicting brands without a distinct footer return unknown', () async {
    const doc = OcrDoc([
      OcrLine('Sent via PhonePe', 0, 0.4, 1, 0.1),
      OcrLine('Received via Google Pay', 0, 0.5, 1, 0.1),
    ]);

    expect(await classifyApp(prepared, doc), 'unknown');
  });

  test('A single Paytm UPI mention cannot outweigh Google Pay', () async {
    const doc = OcrDoc([
      OcrLine('Sender on Google Pay', 0, 0.4, 1, 0.1),
      OcrLine('Recipient on Paytm UPI', 0, 0.5, 1, 0.1),
    ]);

    expect(await classifyApp(prepared, doc), 'unknown');
  });

  test('Template search recognizes inline Google Pay branding', () async {
    const doc = OcrDoc([OcrLine('Powered by G Pay', 0, 0.8, 1, 0.1)]);
    expect(await classifyApp(prepared, doc), 'gpay');
  });

  test('Generic payment text cannot match part of a brand name', () async {
    const doc = OcrDoc([OcrLine('Processing payment', 0, 0.4, 1, 0.1)]);
    expect(await classifyApp(prepared, doc), 'unknown');
  });
}
