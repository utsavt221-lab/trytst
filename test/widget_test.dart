import 'dart:typed_data';

import 'package:fake_upi_detector/checks/basic_checks.dart';
import 'package:fake_upi_detector/classify/app_classifier.dart';
import 'package:fake_upi_detector/main.dart';
import 'package:fake_upi_detector/pipeline/pipeline.dart';
import 'package:fake_upi_detector/pipeline/types.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Home offers a screenshot picker and one sample per app',
    (tester) async {
      await tester.pumpWidget(const MyApp());

      expect(find.text('Choose screenshot'), findsOneWidget);
      expect(find.text('Try Google Pay sample'), findsOneWidget);
      expect(find.text('Try Paytm sample'), findsOneWidget);
      expect(find.text('Try PhonePe sample'), findsOneWidget);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.android,
      TargetPlatform.iOS,
    }),
    skip: kIsWeb,
  );

  testWidgets('Desktop directs users to the mobile scanner', (tester) async {
    await tester.pumpWidget(const MyApp());

    expect(
      find.text('Open the Android or iOS app to scan a screenshot.'),
      findsOneWidget,
    );
    expect(find.text('Choose screenshot'), findsNothing);
    expect(find.text('Try Google Pay sample'), findsNothing);
    expect(find.text('Try Paytm sample'), findsNothing);
    expect(find.text('Try PhonePe sample'), findsNothing);
  }, variant: TargetPlatformVariant.desktop());

  testWidgets(
    'A selected receipt shows its verdict and survives cancellation',
    (tester) async {
      Uint8List? selection = Uint8List.fromList([1, 2, 3]);
      final pipeline = Pipeline(
        prepare: (bytes) async {
          expect(bytes, orderedEquals([1, 2, 3]));
          return Prepared(bytes, 100, 200, 100);
        },
        ocr: (_) async => const OcrDoc([
          OcrLine('₹100', 0.2, 0.2, 0.2, 0.1),
          OcrLine('Completed', 0.2, 0.4, 0.2, 0.1),
          OcrLine('Google Pay', 0.2, 0.9, 0.2, 0.1),
        ]),
        classify: classifyApp,
        checks: runBasicChecks,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ScreenshotDetectorPage(
            pickScreenshot: () async => selection,
            pipeline: pipeline,
          ),
        ),
      );

      await tester.tap(find.text('Choose screenshot'));
      await tester.pumpAndSettle();
      expect(find.text('Basic checks passed'), findsOneWidget);
      expect(find.text('Detected app · Google Pay'), findsOneWidget);

      selection = null;
      await tester.tap(find.text('Choose screenshot'));
      await tester.pumpAndSettle();
      expect(find.text('Basic checks passed'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);

      await tester.tap(find.text('Extracted text'));
      await tester.pumpAndSettle();
      expect(find.text('₹100\nCompleted\nGoogle Pay'), findsOneWidget);
    },
  );
}
