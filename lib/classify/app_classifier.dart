import 'dart:convert';

import 'package:flutter/services.dart';

import '../pipeline/types.dart';

const _brandLabels = {
  'google pay': 'gpay',
  'googlepay': 'gpay',
  'g pay': 'gpay',
  'gpay': 'gpay',
  'phonepe': 'phonepe',
  'phone pe': 'phonepe',
  'paytm': 'paytm',
};

String _normalize(String text) =>
    text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

Future<String> classifyApp(Prepared p, OcrDoc doc) async {
  // The footer can identify the receipt issuer even when the sender and
  // recipient account details mention other apps. OCR order varies by block.
  final footerApps = <String>{};
  var lowestY = double.negativeInfinity;
  for (final line in doc.lines) {
    final app = _brandLabels[_normalize(line.text)];
    if (app == null || line.y < lowestY) continue;
    if (line.y > lowestY) {
      lowestY = line.y;
      footerApps.clear();
    }
    footerApps.add(app);
  }
  if (footerApps.isNotEmpty) {
    return footerApps.length == 1 ? footerApps.single : 'unknown';
  }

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
    final pattern = RegExp(
      r'\b(?:' + markers.map(RegExp.escape).join('|') + r')\b',
    );
    final score = pattern.allMatches(text).map((m) => m[0]).toSet().length;
    if (score > bestScore) {
      bestScore = score;
      bestApp = data['app'] as String;
      tied = false;
    } else if (score > 0 && score == bestScore) {
      tied = true;
    }
  }
  return tied ? 'unknown' : bestApp;
}
