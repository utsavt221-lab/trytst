import 'package:fake_upi_detector/checks/basic_checks.dart';
import 'package:fake_upi_detector/classify/app_classifier.dart';
import 'package:fake_upi_detector/pipeline/ocr_stage.dart';
import 'package:fake_upi_detector/pipeline/pipeline.dart';
import 'package:fake_upi_detector/pipeline/prep.dart';
import 'package:fake_upi_detector/pipeline/types.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const receipts = {
    'gpay_sample.jpeg': 'gpay',
    'paytm_sample.jpeg': 'paytm',
    'paytm_sample1.2.jpeg': 'paytm',
    'phonepe_sample.jpeg': 'phonepe',
    'phonepay_sample1.2.jpeg': 'phonepe',
  };

  for (final receipt in receipts.entries) {
    testWidgets('native pipeline checks ${receipt.key}', (tester) async {
      final data = await rootBundle.load('test_images/${receipt.key}');
      final pipeline = Pipeline(
        prepare: prepare,
        ocr: (prepared) async {
          final doc = await runOcr(prepared);
          final ui = RegExp(
            r'\b(?:phonepe|phonepay|paytm|google|gpay|payment|payments|rupee|rupees|upi|paid|to|from|by|bank|account|successfully|successful|success|completed|money|received|sent|credit|credited|debited|transaction|transfer|details|status|split|share|view|history|balance|again|help|powered|utr|id|cashback|ref|no|number|reference|pay|receipt|support|contact|note|message|check|one|two|three|four|five|six|seven|eight|nine|ten|hundred|thousand|merchant|send|done|unavailable)\b',
            caseSensitive: false,
          );
          for (final line in doc.lines) {
            final words = ui.allMatches(line.text).map((m) => m[0]).join(' ');
            final amount = rupeeAmount.firstMatch(line.text)?[0] ?? '';
            debugPrint('OCR ${receipt.key} x=${line.x.toStringAsFixed(2)} y=${line.y.toStringAsFixed(2)} h=${line.h.toStringAsFixed(2)}: $words $amount');
          }
          return doc;
        },
        classify: classifyApp,
        checks: runBasicChecks,
      );

      final verdict = await pipeline.run(Uint8List.sublistView(data));
      debugPrint('RESULT ${receipt.key} ${verdict.app} ${verdict.label} ${verdict.reasons}');
      expect(verdict.app, receipt.value);
      expect(verdict.label, Label.real, reason: verdict.reasons.join(', '));
      expect(verdict.checks.map((check) => check.id), containsAll(['amount', 'status']));
    });
  }
}
