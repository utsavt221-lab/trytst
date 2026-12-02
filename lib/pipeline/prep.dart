
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'types.dart';

const kTargetLongEdge = 1080; // VERIFY on real devices
const kMinSharpness = 40.0;   // VERIFY using real screenshots

/// Runs image preparation in a background isolate.
Future<Prepared> prepare(Uint8List raw) {
  return Isolate.run(() => _prepareSync(raw));
}

Prepared _prepareSync(Uint8List raw) {
  final src = img.decodeImage(raw);

  if (src == null) {
    throw const FormatException('Not a valid image');
  }

  final long = math.max(src.width, src.height);

  final scale = long > kTargetLongEdge
      ? kTargetLongEdge / long
      : 1.0;

  final small = scale == 1.0
      ? src
      : img.copyResize(
          src,
          width: (src.width * scale).round(),
          height: (src.height * scale).round(),
        );

  return Prepared(
    Uint8List.fromList(img.encodeJpg(small, quality: 92)),
    small.width,
    small.height,
    _laplacianVariance(small),
  );
}

/// Estimates image sharpness using Laplacian variance.
double _laplacianVariance(img.Image im) {
  final s = im.width > 540
      ? img.copyResize(im, width: 540)
      : im;

  double sum = 0;
  double sumSq = 0;
  var n = 0;

  for (var y = 1; y < s.height - 1; y++) {
    for (var x = 1; x < s.width - 1; x++) {
      final v = 4 * _lum(s, x, y)
          - _lum(s, x - 1, y)
          - _lum(s, x + 1, y)
          - _lum(s, x, y - 1)
          - _lum(s, x, y + 1);

      sum += v;
      sumSq += v * v;
      n++;
    }
  }

  if (n == 0) return 0;

  final mean = sum / n;
  return sumSq / n - mean * mean;
}

double _lum(img.Image im, int x, int y) {
  return im.getPixel(x, y).luminance.toDouble();
}
