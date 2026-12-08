import 'package:fake_upi_detector/checks/basic_checks.dart';
import 'package:fake_upi_detector/classify/app_classifier.dart';
import 'package:fake_upi_detector/pipeline/pipeline.dart';
import 'package:fake_upi_detector/pipeline/prep.dart';
import 'package:fake_upi_detector/pipeline/types.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Paytm sample passes checks with a recipient on PhonePe', () async {
    final asset = await rootBundle.load('test_images/paytm_sample.jpeg');
    final pipeline = Pipeline(
      prepare: prepare,
      ocr: (_) async => const OcrDoc([
        // OCR can miss the large ₹1 glyph while retaining "One Rupees".
        OcrLine('paytm', 0.40, 0.08, 0.20, 0.05),
        OcrLine('recipient@axl on PhonePe', 0.23, 0.26, 0.55, 0.03),
        OcrLine('One Rupees', 0.38, 0.52, 0.24, 0.03),
        OcrLine('Paid Successfully', 0.35, 0.58, 0.30, 0.03),
        OcrLine('From', 0.46, 0.67, 0.08, 0.02),
        OcrLine('Ref No:', 0.45, 0.88, 0.11, 0.03),
      ]),
      classify: classifyApp,
      checks: runBasicChecks,
    );

    final verdict = await pipeline.run(Uint8List.sublistView(asset));

    expect(verdict.app, 'paytm');
    expect(verdict.label, Label.real);
    expect(verdict.reasons, isEmpty);
  });
}
