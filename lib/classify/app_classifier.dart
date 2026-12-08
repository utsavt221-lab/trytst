import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../pipeline/types.dart';

const _headerEndY = 0.2;
const _footerStartY = 0.85;
const _poweredBy = 'powered by ';
const _upiAddress = r'[\w.+-]*@[\w.-]+';

String _normalize(String text) =>
    text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

Future<String> classifyApp(Prepared p, OcrDoc doc) async {
  // Only the last text row in the footer can override other app mentions.
  // OCR blocks may be returned out of visual order.
  final lastRowY = doc.lines.fold(_footerStartY, (lowest, line) {
    return line.text.trim().isEmpty ? lowest : math.max(lowest, line.y);
  });
  final headerLabels = <String>{};
  final footerLabels = <String>{};
  final issuerLabels = <String>{};
  for (final line in doc.lines) {
    final label = _normalize(line.text);
    if (line.y <= _headerEndY) headerLabels.add(label);
    // Adjacent labels on the same row can have slightly different OCR boxes.
    if (line.y >= _footerStartY && line.y + line.h / 2 >= lastRowY) {
      footerLabels.add(label);
    }
    if (label.startsWith(_poweredBy)) {
      issuerLabels.add(label.substring(_poweredBy.length));
    }
  }

  final headerApps = <String>{};
  final footerApps = <String>{};
  final issuerApps = <String>{};
  final text = _normalize(doc.text);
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
    if (markers.any(headerLabels.contains)) headerApps.add(app);
    if (markers.any(footerLabels.contains)) footerApps.add(app);
    if (markers.any(issuerLabels.contains)) issuerApps.add(app);
    final pattern = RegExp(
      r'\b(?:' + markers.map(RegExp.escape).join('|') + r')\b',
    );
    // A VPA and its optional "on PhonePe" suffix identify the account provider.
    final account = RegExp('$_upiAddress(?: on ${pattern.pattern})?');
    final receiptText = text.replaceAll(account, ' ');
    final score = pattern
        .allMatches(receiptText)
        .map((m) => m[0])
        .toSet()
        .length;
    if (score > bestScore) {
      bestScore = score;
      bestApp = app;
      tied = false;
    } else if (score > 0 && score == bestScore) {
      tied = true;
    }
  }

  for (final apps in [footerApps, issuerApps, headerApps]) {
    if (apps.isNotEmpty) return apps.length == 1 ? apps.single : 'unknown';
  }
  return tied ? 'unknown' : bestApp;
}
