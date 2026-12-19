import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fake_upi_detector/classify/app_classifier.dart';
import 'package:fake_upi_detector/pipeline/types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const emptyLine = OcrLine('', 0, 0, 1, 1);

  final prepared = Prepared(Uint8List(0), 100, 200, 100);

  test('Identifies Google Pay', () async {
    final doc = OcrDoc([const OcrLine('Google Pay', 0, 0, 1, 1)]);

    expect(await classifyApp(prepared, doc), 'gpay');
  });

  test('Identifies PhonePe', () async {
    final doc = OcrDoc([const OcrLine('PhonePe', 0, 0, 1, 1)]);

    expect(await classifyApp(prepared, doc), 'phonepe');
  });

  test('Identifies Paytm', () async {
    final doc = OcrDoc([const OcrLine('Paytm', 0, 0, 1, 1)]);

    expect(await classifyApp(prepared, doc), 'paytm');
  });

  test('Unknown text returns unknown', () async {
    final doc = OcrDoc([emptyLine]);

    expect(await classifyApp(prepared, doc), 'unknown');
  });

  test(
    'Google Pay footer identifies a receipt with other app mentions',
    () async {
      const doc = OcrDoc([
        OcrLine('Google Pay', 0.4, 0.96, 0.2, 0.03),
        OcrLine('Completed', 0.4, 0.39, 0.2, 0.03),
        OcrLine('Recipient on Paytm', 0.1, 0.66, 0.6, 0.03),
        OcrLine('Sender on Google Pay', 0.1, 0.73, 0.6, 0.03),
        OcrLine('Paytm', 0.1, 0.67, 0.2, 0.03),
      ]);

      expect(await classifyApp(prepared, doc), 'gpay');
    },
  );

  test('Conflicting brands without a distinct footer return unknown', () async {
    const doc = OcrDoc([
      OcrLine('Sent via PhonePe', 0, 0.4, 1, 0.1),
      OcrLine('Received via Google Pay', 0, 0.5, 1, 0.1),
    ]);

    expect(await classifyApp(prepared, doc), 'unknown');
  });

  test(
    'Google transaction ID identifies a cropped Google Pay receipt',
    () async {
      const doc = OcrDoc([
        OcrLine('on Paytm', 0.38, 0.66, 0.15, 0.02),
        OcrLine('Google transaction ID', 0.10, 0.76, 0.37, 0.02),
      ]);

      expect(await classifyApp(prepared, doc), 'gpay');
    },
  );

  test(
    'A Google transaction ID can share its OCR line with its value',
    () async {
      const doc = OcrDoc([
        OcrLine('on Paytm', 0.38, 0.66, 0.15, 0.02),
        OcrLine('Google transaction ID: CICAgK12', 0.1, 0.76, 0.65, 0.02),
      ]);
      expect(await classifyApp(prepared, doc), 'gpay');
    },
  );

  test('A generic transaction ID with its value gives no issuer', () async {
    const doc = OcrDoc([
      OcrLine('UPI transaction ID: 123456789012', 0.1, 0.76, 0.65, 0.02),
    ]);
    expect(await classifyApp(prepared, doc), 'unknown');
  });

  test('A single Paytm UPI mention cannot outweigh Google Pay', () async {
    const doc = OcrDoc([
      OcrLine('Sender on Google Pay', 0, 0.4, 1, 0.1),
      OcrLine('Recipient on Paytm UPI', 0, 0.5, 1, 0.1),
    ]);

    expect(await classifyApp(prepared, doc), 'unknown');
  });

  test('Template search recognizes inline Google Pay branding', () async {
    const doc = OcrDoc([OcrLine('Powered by G Pay', 0, 0.8, 1, 0.1)]);
    expect(await classifyApp(prepared, doc), 'gpay');
  });

  test(
    'A standalone brand in account details has no footer priority',
    () async {
      const doc = OcrDoc([
        OcrLine('Sent via Google Pay', 0.1, 0.4, 0.6, 0.03),
        OcrLine('Paytm', 0.1, 0.65, 0.2, 0.03),
      ]);

      expect(await classifyApp(prepared, doc), 'unknown');
    },
  );

  test(
    'Explicit issuer branding wins over a brand above the last row',
    () async {
      const doc = OcrDoc([
        OcrLine('Paytm', 0.1, 0.88, 0.2, 0.03),
        OcrLine('Transaction details', 0.1, 0.94, 0.5, 0.03),
        OcrLine('Powered by G Pay', 0.1, 0.7, 0.4, 0.03),
      ]);

      expect(await classifyApp(prepared, doc), 'gpay');
    },
  );

  test('Paytm UPI is recognized as a footer brand', () async {
    const doc = OcrDoc([
      OcrLine('Paytm UPI', 0.4, 0.95, 0.2, 0.03),
      OcrLine('PhonePe', 0.1, 0.45, 0.2, 0.03),
    ]);

    expect(await classifyApp(prepared, doc), 'paytm');
  });

  test('A Paytm header outweighs an inline recipient app', () async {
    const doc = OcrDoc([
      OcrLine('Recipient on PhonePe', 0.2, 0.26, 0.6, 0.03),
      OcrLine('Paytm', 0.4, 0.08, 0.2, 0.05),
    ]);

    expect(await classifyApp(prepared, doc), 'paytm');
  });

  test('A Google Pay footer takes precedence over a Paytm header', () async {
    const doc = OcrDoc([
      OcrLine('Google Pay', 0.4, 0.96, 0.2, 0.03),
      OcrLine('Paytm', 0.4, 0.08, 0.2, 0.05),
    ]);

    expect(await classifyApp(prepared, doc), 'gpay');
  });

  test('Only the recipient app is visible on a cropped receipt', () async {
    const doc = OcrDoc([
      OcrLine('recipient@axl on PhonePe', 0.2, 0.26, 0.6, 0.03),
      OcrLine('Paid Successfully', 0.35, 0.58, 0.3, 0.03),
    ]);

    expect(await classifyApp(prepared, doc), 'unknown');
  });

  test('Two brands on the same footer row leave the issuer unknown', () async {
    const doc = OcrDoc([
      OcrLine('Paytm UPI', 0.1, 0.95, 0.2, 0.03),
      OcrLine('PhonePe', 0.5, 0.954, 0.2, 0.03),
    ]);

    expect(await classifyApp(prepared, doc), 'unknown');
  });

  test('A Google Pay footer below another brand keeps its priority', () async {
    const doc = OcrDoc([
      OcrLine('Google Pay', 0.4, 0.95, 0.2, 0.03),
      OcrLine('Paytm', 0.1, 0.91, 0.2, 0.03),
    ]);

    expect(await classifyApp(prepared, doc), 'gpay');
  });

  test('Brand names inside UPI addresses do not identify the issuer', () async {
    const account = OcrLine('UPI ID: phonepe.merchant@paytm', 0, 0.4, 1, 0.03);
    expect(await classifyApp(prepared, const OcrDoc([account])), 'unknown');
    const doc = OcrDoc([
      account,
      OcrLine('From account on Google Pay', 0, 0.5, 1, 0.03),
    ]);
    expect(await classifyApp(prepared, doc), 'gpay');
  });

  test('Generic payment text cannot match part of a brand name', () async {
    const doc = OcrDoc([OcrLine('Processing payment', 0, 0.4, 1, 0.1)]);
    expect(await classifyApp(prepared, doc), 'unknown');
  });

  test('Branded receipt fields take priority over the recipient app', () async {
    for (final field in ['PhonePe Transaction ID', 'Contact PhonePe Support']) {
      final doc = OcrDoc([
        const OcrLine('Sent to Paytm', 0.1, 0.32, 0.8, 0.02),
        OcrLine(field, 0.1, 0.44, 0.6, 0.02),
      ]);
      expect(await classifyApp(prepared, doc), 'phonepe', reason: field);
    }
  });

  test('Recognizes the unbranded PhonePe payment summary layout', () async {
    const doc = OcrDoc([
      OcrLine('Share Receipt', 0.65, 0.51, 0.28, 0.02),
      OcrLine('Payment Successful', 0.28, 0.21, 0.45, 0.02),
      OcrLine('Split Expense', 0.67, 0.40, 0.25, 0.02),
      OcrLine('View Details', 0.25, 0.50, 0.21, 0.02),
    ]);
    expect(await classifyApp(prepared, doc), 'phonepe');
  });

  test('Paytm received-money receipt has a row of Pay and View History actions',
      () async {
    const receipt = [
      OcrLine('Money Received', 0.05, 0.07, 0.30, 0.02),
      OcrLine('Money Received', 0.15, 0.31, 0.25, 0.02),
      OcrLine('sender@paytm', 0.09, 0.56, 0.30, 0.02),
      OcrLine('Pay', 0.12, 0.62, 0.08, 0.02),
    ];
    const withActions = OcrDoc([
      ...receipt,
      OcrLine('View History', 0.30, 0.62, 0.22, 0.02),
    ]);
    const withSeparateActions = OcrDoc([
      ...receipt,
      OcrLine('View History', 0.30, 0.74, 0.22, 0.02),
    ]);

    expect(await classifyApp(prepared, withActions), 'paytm');
    expect(await classifyApp(prepared, withSeparateActions), 'unknown');
  });

  test('Generic action labels alone do not identify a receipt', () async {
    const doc = OcrDoc([
      OcrLine('Payment Successful', 0.28, 0.21, 0.45, 0.02),
      OcrLine('Share Receipt', 0.65, 0.32, 0.28, 0.02),
      OcrLine('Split Expense', 0.67, 0.40, 0.25, 0.02),
      OcrLine('View Details', 0.25, 0.51, 0.21, 0.02),
    ]);
    expect(await classifyApp(prepared, doc), 'unknown');
  });
}
