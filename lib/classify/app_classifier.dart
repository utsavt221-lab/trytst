import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';

import '../pipeline/types.dart';

const _headerEndY = 0.2;
const _footerStartY = 0.85;
const _upiAddress = r'[\w.+-]*@[\w.-]+';
final _transactionField = RegExp(r'^(.+ transaction id)\b');

String _normalize(String text) =>
    text.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

// The PhonePe summary omits its name. Its Split Expense action sits above a
// single row containing View Details on the left and Share Receipt on the right.
bool _hasPhonePeSummary(List<OcrLine> lines) {
  OcrLine? heading, split, details, share;
  for (final line in lines) {
    final label = _normalize(line.text);
    if (label == 'payment successful') heading = line;
    if (label.contains('split expense')) split = line;
    if (label.contains('view details')) details = line;
    if (label.contains('share receipt')) share = line;
  }
  if (heading == null || split == null || details == null || share == null) {
    return false;
  }
  return heading.y < split.y &&
      split.y < math.min(details.y, share.y) &&
      details.x <= share.x &&
      details.y < share.y + share.h &&
      share.y < details.y + details.h;
}

// Paytm repeats the Money Received heading in a badge above the sender's
// side-by-side Pay and View History actions. The sender's app can vary.
bool _hasPaytmReceivedLayout(List<OcrLine> lines) {
  var hasHeading = false;
  OcrLine? badge, pay, history;
  for (final line in lines) {
    final label = _normalize(line.text);
    // OCR can include the back arrow or the badge icon in the same line.
    if (label == 'money received' || label.endsWith(' money received')) {
      if (line.y <= _headerEndY) {
        hasHeading = true;
      } else {
        badge = line;
      }
    }
    if (label == 'pay') pay = line;
    if (label == 'view history') history = line;
  }
  if (!hasHeading || badge == null || pay == null || history == null) {
    return false;
  }
  return badge.y < math.min(pay.y, history.y) &&
      pay.x + pay.w <= history.x &&
      pay.y < history.y + history.h &&
      history.y < pay.y + pay.h;
}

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
    // OCR can place the transaction ID and its field name on the same line.
    issuerLabels.add(_transactionField.firstMatch(label)?.group(1) ?? label);
    if (line.y <= _headerEndY) headerLabels.add(label);
    // Adjacent labels on the same row can have slightly different OCR boxes.
    if (line.y >= _footerStartY && line.y + line.h / 2 >= lastRowY) {
      footerLabels.add(label);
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
    final issuerMarkers = [
      ...?(data['issuerLabels'] as List?)?.cast<String>().map(_normalize),
      for (final marker in markers) ...[
        'powered by $marker',
        '$marker transaction id',
        'contact $marker support',
      ],
    ];
    if (issuerMarkers.any(issuerLabels.contains)) {
      issuerApps.add(app);
    }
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
  if (_hasPhonePeSummary(doc.lines)) return 'phonepe';
  if (_hasPaytmReceivedLayout(doc.lines)) return 'paytm';
  return tied ? 'unknown' : bestApp;
}
