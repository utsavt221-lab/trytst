import 'dart:typed_data';

import 'package:fake_upi_detector/pipeline/prep.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  test('resizes a rotated WebP in its displayed orientation', () async {
    final source = img.Image(width: 1200, height: 600);
    source.exif.imageIfd.orientation = 6;

    final prepared = await prepare(img.encodeWebP(source));
    final jpeg = img.decodeJpg(prepared.jpeg)!;
    expect((prepared.width, prepared.height), (540, 1080));
    expect((jpeg.width, jpeg.height), (540, 1080));
  });

  test('PNG bit depth does not change the sharpness verdict', () async {
    final scores = <double>[];
    for (final format in [
      img.Format.uint1,
      img.Format.uint8,
      img.Format.uint16,
    ]) {
      final source = img.Image(
        width: 32,
        height: 32,
        numChannels: 1,
        format: format,
      );
      for (final pixel in source) {
        pixel.r = pixel.x.isEven ? source.maxChannelValue : 0;
      }
      final prepared = await prepare(img.encodePng(source));
      final frame = img.decodeJpg(prepared.jpeg)!;
      final white = frame.getPixel(0, 0);
      expect([white.r, white.g, white.b], everyElement(greaterThan(250)));
      scores.add(prepared.sharpness);
    }
    expect(scores.first, greaterThan(40));
    for (final score in scores.skip(1)) {
      expect(score, closeTo(scores.first, 0.01));
    }
  });

  test('a corrupt PNG reports an unreadable image', () async {
    final bytes = img.encodePng(img.Image(width: 10, height: 10));
    final truncated = Uint8List.sublistView(bytes, 0, 24);
    await expectLater(prepare(truncated), throwsFormatException);
  });

  test('transparent PNGs are checked as they appear to OCR', () async {
    for (final channels in [2, 4]) {
      final source = img.Image(width: 32, height: 32, numChannels: channels);
      for (final pixel in source) {
        pixel.a = pixel.x < 16 ? 255 : 0;
      }

      final prepared = await prepare(img.encodePng(source));
      final frame = img.decodeJpg(prepared.jpeg)!;
      expect(frame.getPixel(4, 4).luminance, lessThan(5));
      expect(frame.getPixel(28, 4).luminance, greaterThan(250));
      expect(prepared.sharpness, greaterThan(40), reason: '$channels channels');
    }
  });
}
