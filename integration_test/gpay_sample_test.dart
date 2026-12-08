import 'package:fake_upi_detector/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native OCR reads the bundled Google Pay receipt', (
    tester,
  ) async {
    await tester.pumpWidget(const MyApp());
    await tester.tap(find.text('Try Google Pay sample'));
    await tester.pumpAndSettle();

    expect(find.text('Detected app · Google Pay'), findsOneWidget);
    expect(find.text('Payment amount detected'), findsOneWidget);
    expect(find.text('Completion status detected'), findsOneWidget);
    expect(find.text('Basic checks passed'), findsOneWidget);

    await tester.tap(find.text('Extracted text'));
    await tester.pumpAndSettle();
    expect(find.textContaining('₹1'), findsOneWidget);
  });
}
