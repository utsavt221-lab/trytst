
import 'dart:typed_data';

import 'package:fake_upi_detector/pipeline/pipeline.dart';
import 'package:fake_upi_detector/pipeline/types.dart';
import 'package:test/test.dart';

void main() {
  final prepared = Prepared(
    Uint8List.fromList([1, 2, 3]),
    100,
    200,
    100,
  );

  test('Blurry image returns RETAKE', () async {
    final pipeline = Pipeline(
      prepare: (_) async => Prepared(
        prepared.jpeg,
        100,
        200,
        10,
      ),
      classify: (_, _) async => 'gpay',
      ocr: (_) async => const OcrDoc([]),
     checks: (_, _, _) async => [],
    );

    final result = await pipeline.run(prepared.jpeg);

    expect(result.label, Label.retake);
  });

  test('Hard fail returns SUSPICIOUS', () {
    final result = fuse([
      const Check(
        'test',
        0.9,
        'Suspicious indicator found',
        hardFail: true,
      ),
    ]);

    expect(result.label, Label.suspicious);
  });

  test('Clean checks return REAL', () {
    final result = fuse([
      const Check('test', 0.1, 'No issue found'),
    ]);

    expect(result.label, Label.real);
  });
}
