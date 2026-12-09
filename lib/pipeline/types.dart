import 'dart:typed_data';

enum Label { real, suspicious, retake }

/// Stores the result of one security check.
class Check {
  const Check(
    this.id,
    this.score,
    this.reason, {
    this.hardFail = false,
    this.needsRetake = false,
  });

  final String id;
  final double score;
  final String reason;
  final bool hardFail;

  /// The screenshot did not provide enough information to evaluate this check.
  final bool needsRetake;
}

/// Stores the position of text detected in an image.
class OcrLine {
  const OcrLine(this.text, this.x, this.y, this.w, this.h);

  final String text;
  final double x, y, w, h;
}

/// Stores all text detected in a screenshot.
class OcrDoc {
  const OcrDoc(this.lines);

  final List<OcrLine> lines;

  String get text => lines.map((l) => l.text).join('\n');
}

/// Stores the prepared screenshot.
class Prepared {
  const Prepared(this.jpeg, this.width, this.height, this.sharpness);

  final Uint8List jpeg;
  final int width, height;
  final double sharpness;
}

/// Stores the final detection result.
class Verdict {
  const Verdict({
    required this.label,
    required this.confidence,
    required this.reasons,
    required this.app,
    required this.timingsMs,
    this.extractedText = '',
    this.checks = const [],
  });

  final Label label;
  final double confidence;
  final List<String> reasons;
  final String app;
  final Map<String, int> timingsMs;
  final String extractedText;
  final List<Check> checks;
}
