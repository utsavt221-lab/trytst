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

    if (app == 'unknown') {
      return Verdict(
        label: Label.suspicious,
        confidence: 0.5,
        reasons: ['Payment app could not be identified.'],
        app: app,
        timingsMs: timings.values,
        extractedText: doc.text,
      );
    }

    final foundChecks = await timings.measure(
      'checks',
      () => checks(p, doc, app),
    );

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
      label: Label.suspicious,
      confidence: 0.5,
      reasons: ['No security checks were performed.'],
      app: 'unknown',
      timingsMs: {},
    );
  }

  final hardFails = checks.where((c) => c.hardFail).toList();

  final worstScore = checks.map((c) => c.score).reduce(math.max);

  final reasons = hardFails.isNotEmpty
      ? hardFails.map((c) => c.reason).toList()
      : checks
            .where((c) => c.score >= kSuspiciousAt)
            .map((c) => c.reason)
            .toList();

  return Verdict(
    label: hardFails.isNotEmpty || worstScore >= kSuspiciousAt
        ? Label.suspicious
        : Label.real,
    confidence: (1 - worstScore).clamp(0.0, 1.0).toDouble(),
    reasons: reasons,
    app: 'unknown',
    timingsMs: {},
  );
}
