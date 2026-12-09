import 'dart:typed_data';

import 'package:fake_upi_detector/pipeline/pipeline.dart';
import 'package:fake_upi_detector/pipeline/types.dart';
import 'package:test/test.dart';

void main() {
  final prepared = Prepared(Uint8List.fromList([1, 2, 3]), 100, 200, 100);

  test('Blurry image returns RETAKE', () async {
    final pipeline = Pipeline(
      prepare: (_) async => Prepared(prepared.jpeg, 100, 200, 10),
      classify: (_, _) async => 'gpay',
      ocr: (_) async => const OcrDoc([]),
      checks: (_, _, _) async => [],
    );

    final result = await pipeline.run(prepared.jpeg);

    expect(result.label, Label.retake);
  });

  test('Hard fail returns SUSPICIOUS', () {
    final result = fuse([
      const Check('test', 0.9, 'Suspicious indicator found', hardFail: true),
    ]);

    expect(result.label, Label.suspicious);
  });

  test('Clean checks return REAL', () {
    final result = fuse([const Check('test', 0.1, 'No issue found')]);

    expect(result.label, Label.real);
  });

  const missingAmount = Check(
    'amount',
    0.7,
    'Amount could not be read.',
    needsRetake: true,
  );

  test('Missing evidence requests a retake', () {
    final result = fuse([missingAmount, const Check('status', 0, 'Paid')]);
    expect(result.label, Label.retake);
    expect(result.reasons, [missingAmount.reason]);
    expect(fuse([]).label, Label.retake);
  });

  test('A risk finding takes precedence over unreadable text', () {
    for (final risk in [
      const Check('risk', 0.8, 'Risk indicator'),
      const Check('status', 0.5, 'Payment failed', hardFail: true),
    ]) {
      final result = fuse([missingAmount, risk]);
      expect(result.label, Label.suspicious);
      expect(result.reasons, [risk.reason]);
    }
  });

  test(
    'An unknown app requests a retake but preserves an explicit failure',
    () async {
      for (final failed in [false, true]) {
        final status = failed ? 'Payment failed' : 'Paid';
        final pipeline = Pipeline(
          prepare: (_) async => prepared,
          ocr: (_) async => OcrDoc([OcrLine(status, 0, 0, 1, 1)]),
          classify: (_, _) async => 'unknown',
          checks: (_, _, _) async => [
            Check('status', failed ? 0.7 : 0, status, hardFail: failed),
          ],
        );
        final result = await pipeline.run(prepared.jpeg);
        expect(result.label, failed ? Label.suspicious : Label.retake);
        expect(result.extractedText, status);
        expect(result.reasons.single, failed ? status : contains('app name'));
      }
    },
  );
}
