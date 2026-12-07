import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../pipeline/types.dart';

const _footerStartY = 0.85;
const _poweredBy = 'powered by ';
final _upiAddress = RegExp(r'[\w.+-]*@[\w.-]+');

String _normalize(String text) =>
    text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

Future<String> classifyApp(Prepared p, OcrDoc doc) async {
  // Only the last text row in the footer can override other app mentions.
  // OCR blocks may be returned out of visual order.
  final lastRowY = doc.lines.fold(_footerStartY, (lowest, line) {
    return line.text.trim().isEmpty ? lowest : math.max(lowest, line.y);
  });
  final footerLabels = <String>{};
  final issuerLabels = <String>{};
  for (final line in doc.lines) {
    final label = _normalize(line.text);
    if (line.y == lastRowY) footerLabels.add(label);
    if (label.startsWith(_poweredBy)) {
      issuerLabels.add(label.substring(_poweredBy.length));
    }
  }

  final footerApps = <String>{};
  final issuerApps = <String>{};
  // The handle in a UPI address identifies an account's provider.
  final text = _normalize(doc.text.replaceAll(_upiAddress, ' '));
  var bestApp = 'unknown';
  var bestScore = 0;
  var tied = false;

  for (final app in ['gpay', 'phonepe', 'paytm']) {
    final jsonText = await rootBundle.loadString('assets/templates/$app.json');
    final data = jsonDecode(jsonText) as Map<String, dynamic>;
    // Match the longest alias first so "Paytm UPI" counts as one mention.
    final markers = {
      app,
      ...(data['markers'] as List).cast<String>(),
    }.map(_normalize).toList()..sort((a, b) => b.length.compareTo(a.length));
    if (markers.any(footerLabels.contains)) footerApps.add(app);
    if (markers.any(issuerLabels.contains)) issuerApps.add(app);
    final pattern = RegExp(
      r'\b(?:' + markers.map(RegExp.escape).join('|') + r')\b',
    );
    final score = pattern.allMatches(text).map((m) => m[0]).toSet().length;
    if (score > bestScore) {
      bestScore = score;
      bestApp = app;
      tied = false;
    } else if (score > 0 && score == bestScore) {
      tied = true;
    }
  }

  for (final apps in [footerApps, issuerApps]) {
    if (apps.isNotEmpty) return apps.length == 1 ? apps.single : 'unknown';
  }
  return tied ? 'unknown' : bestApp;
}
