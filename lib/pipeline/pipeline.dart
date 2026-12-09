import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'types.dart';

typedef PrepareFn = Future<Prepared> Function(Uint8List raw);
typedef ClassifyFn = Future<String> Function(Prepared p, OcrDoc doc);
typedef OcrFn = Future<OcrDoc> Function(Prepared p);
typedef ChecksFn = Future<List<Check>> Function(
  Prepared p,
  OcrDoc doc,
  String app,
);

const kSuspiciousAt = 0.6;
const kMinSharpnessDefault = 40.0;

class Timings {
  final Map<String, int> values = {};

  Future<T> measure<T>(String name, Future<T> Function() task) async {
    final watch = Stopwatch()..start();
    final result = await task();
    watch.stop();
    values[name] = watch.elapsedMilliseconds;
    return result;
  }
}

class Pipeline {
  Pipeline({
    required this.prepare,
    required this.classify,
    required this.ocr,
    required this.checks,
    this.minSharpness = kMinSharpnessDefault,
  });

  final PrepareFn prepare;
  final ClassifyFn classify;
  final OcrFn ocr;
  final ChecksFn checks;
  final double minSharpness;

  Future<Verdict> run(Uint8List raw) async {
    final timings = Timings();

    final p = await timings.measure('prepare', () => prepare(raw));

    if (p.sharpness < minSharpness) {
      return Verdict(
        label: Label.retake,
        confidence: 0.0,
        reasons: ['Image is too blurry. Please upload a clearer screenshot.'],
        app: 'unknown',
        timingsMs: timings.values,
      );
    }
    final doc = await timings.measure('ocr', () => ocr(p));
    final app = await timings.measure('classify', () => classify(p, doc));

    final foundChecks = [
      if (app == 'unknown')
        const Check(
          'app',
          0,
          'Payment app could not be identified. Include the app name in the screenshot.',
          needsRetake: true,
        ),
      ...await timings.measure('checks', () => checks(p, doc, app)),
    ];

    final verdict = fuse(foundChecks);

    return Verdict(
      label: verdict.label,
      confidence: verdict.confidence,
      reasons: verdict.reasons,
      app: app,
      timingsMs: timings.values,
      extractedText: doc.text,
      checks: foundChecks,
    );
  }
}

Verdict fuse(List<Check> checks) {
  if (checks.isEmpty) {
    return const Verdict(
      label: Label.retake,
      confidence: 0.0,
      reasons: ['No checks were available. Try a full payment screenshot.'],
      app: 'unknown',
      timingsMs: {},
    );
  }

  final suspicious = checks
      .where((c) => c.hardFail || (!c.needsRetake && c.score >= kSuspiciousAt))
      .toList();
  final missing = checks.where((c) => c.needsRetake).toList();
  final worstScore = checks.map((c) => c.score).reduce(math.max);
  final label = suspicious.isNotEmpty
      ? Label.suspicious
      : missing.isNotEmpty
      ? Label.retake
      : Label.real;
  final findings = suspicious.isNotEmpty ? suspicious : missing;

  return Verdict(
    label: label,
    confidence: label == Label.retake
        ? 0.0
        : (1 - worstScore).clamp(0.0, 1.0).toDouble(),
    reasons: findings.map((c) => c.reason).toList(),
    app: 'unknown',
    timingsMs: {},
  );
}
