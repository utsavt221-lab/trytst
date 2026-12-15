import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'types.dart';

const kTargetLongEdge = 1080;

/// Runs image preparation in a background isolate.
Future<Prepared> prepare(Uint8List raw) {
  return Isolate.run(() => _prepareSync(raw));
}

Prepared _prepareSync(Uint8List raw) {
  final img.Image? decoded;
  try {
    decoded = img.decodeImage(raw);
  } on img.ImageException {
    throw const FormatException('Not a valid image');
  }
  if (decoded == null) {
    throw const FormatException('Not a valid image');
  }
  final orientation = decoded.exif.imageIfd.orientation;
  final src = orientation != null && orientation != 1
      ? img.bakeOrientation(decoded)
      : decoded;
  final long = math.max(src.width, src.height);

  final scale = long > kTargetLongEdge ? kTargetLongEdge / long : 1.0;

  final small = scale == 1.0
      ? src
      : img.copyResize(
          src,
          width: math.max(1, (src.width * scale).round()),
          height: math.max(1, (src.height * scale).round()),
        );

  final frame = _ocrFrame(small);
  return Prepared(
    img.encodeJpg(frame, quality: 92),
    frame.width,
    frame.height,
    _laplacianVariance(frame),
  );
}

/// Resolve grayscale and transparency before both JPEG encoding and blur detection.
img.Image _ocrFrame(img.Image image) {
  if (image.numChannels < 3) {
    image = image.convert(
      format: img.Format.uint8,
      numChannels: image.hasAlpha ? 4 : 3,
    );
  }
  if (!image.hasAlpha) return image;

  final background =
      image.backgroundColor?.convert(format: img.Format.uint8) ??
      img.ColorRgb8(255, 255, 255);
  final frame = img.Image(width: image.width, height: image.height)
    ..clear(background);
  return img.compositeImage(frame, image);
}

/// Estimates image sharpness using Laplacian variance.
double _laplacianVariance(img.Image im) {
  final s = im.width > 540 ? img.copyResize(im, width: 540) : im;

  double sum = 0;
  double sumSq = 0;
  var n = 0;

  for (var y = 1; y < s.height - 1; y++) {
    for (var x = 1; x < s.width - 1; x++) {
      final v =
          4 * _lum(s, x, y) -
          _lum(s, x - 1, y) -
          _lum(s, x + 1, y) -
          _lum(s, x, y - 1) -
          _lum(s, x, y + 1);

      sum += v;
      sumSq += v * v;
      n++;
    }
  }

  if (n == 0) return 0;

  final mean = sum / n;
  // The blur threshold is in 8-bit luminance units, including for 16-bit PNGs.
  final channelScale = 255 / s.maxChannelValue;
  return (sumSq / n - mean * mean) * channelScale * channelScale;
}

double _lum(img.Image im, int x, int y) {
  return im.getPixel(x, y).luminance.toDouble();
}
