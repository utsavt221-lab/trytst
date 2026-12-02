import 'package:fake_upi_detector/checks/basic_checks.dart';
import 'package:fake_upi_detector/classify/app_classifier.dart';
import 'package:fake_upi_detector/pipeline/pipeline.dart';
import 'package:fake_upi_detector/pipeline/prep.dart';
import 'package:fake_upi_detector/pipeline/types.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Google Pay sample passes checks with a recipient on Paytm', () async {
    final asset = await rootBundle.load('test_images/gpay_sample.jpeg');
    final bytes = asset.buffer.asUint8List(
      asset.offsetInBytes,
      asset.lengthInBytes,
    );

    final pipeline = Pipeline(
      prepare: prepare,
      classify: classifyApp,
      checks: runBasicChecks,
      ocr: (prepared) async {
        expect(prepared.width, 460);
        expect(prepared.height, 1080);
        expect(prepared.sharpness, greaterThanOrEqualTo(kMinSharpnessDefault));

        // Receipt text transcribed from the fixture for the native OCR boundary.
        return const OcrDoc([
          OcrLine('₹1', 0.45, 0.22, 0.10, 0.05),
          OcrLine('Completed', 0.43, 0.38, 0.20, 0.02),
          OcrLine('UPI transaction ID', 0.10, 0.57, 0.30, 0.02),
          OcrLine('on Paytm', 0.38, 0.66, 0.15, 0.02),
          OcrLine('on Google Pay', 0.36, 0.72, 0.25, 0.02),
          OcrLine('Google transaction ID', 0.10, 0.76, 0.37, 0.02),
          OcrLine('Google Pay', 0.44, 0.96, 0.20, 0.02),
        ]);
      },
    );

    final verdict = await pipeline.run(bytes);

    expect(verdict.app, 'gpay');
    expect(verdict.label, Label.real);
    expect(verdict.reasons, isEmpty);
  });
}
