import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:fake_upi_detector/checks/basic_checks.dart';
import 'package:fake_upi_detector/pipeline/types.dart';

void main() {
  final prepared = Prepared(Uint8List(0), 460, 1080, 100);

  OcrDoc makeDoc(String text) {
    return OcrDoc([OcrLine(text, 0, 0, 1, 1)]);
  }

  test('Amount and status are detected', () async {
    final checks = await runBasicChecks(
      prepared,
      makeDoc('Google Pay ₹1 Completed'),
      'gpay',
    );

    expect(checks.length, 2);
    expect(checks[0].score, 0.0);
    expect(checks[1].score, 0.0);
  });

  test('Missing amount triggers review', () async {
    final checks = await runBasicChecks(
      prepared,
      makeDoc('Google Pay Completed'),
      'gpay',
    );

    expect(checks[0].score, 0.7);
  });

  test('Missing status triggers review', () async {
    final checks = await runBasicChecks(
      prepared,
      makeDoc('Google Pay ₹1'),
      'gpay',
    );

    expect(checks[1].score, 0.7);
  });

  test('Payee and payer fields do not establish completion', () async {
    for (final field in [
      'Paid to Merchant',
      'Paid by Customer',
      'Paid to Success Stores',
      'Paid by Successful Traders',
      'Completed Projects',
      'UPI ID: success@paytm',
    ]) {
      final checks = await runBasicChecks(
        prepared,
        makeDoc('Google Pay\n₹100\n$field'),
        'gpay',
      );

      expect(checks[1].score, 0.7, reason: field);
    }
  });

  test('Explicit payment statuses still indicate completion', () async {
    for (final status in [
      'Paid',
      'Status: Paid',
      'Paid ₹100 to Merchant',
      'You paid Merchant',
      'Paid successfully',
      'Payment successful',
      'Completed successfully',
      'Your transaction has been completed',
      'Status: Success',
      'Payment status: Successful',
      'Payment was successfully completed',
    ]) {
      final checks = await runBasicChecks(
        prepared,
        makeDoc('Google Pay\n₹100\n$status'),
        'gpay',
      );

      expect(checks[1].score, 0, reason: status);
    }
  });

  test('Missing both fields triggers review', () async {
    final checks = await runBasicChecks(
      prepared,
      makeDoc('Google Pay'),
      'gpay',
    );

    expect(checks[0].score, 0.7);
    expect(checks[1].score, 0.7);
  });

  test('A Paytm receipt with a failed status still requires review', () async {
    final checks = await runBasicChecks(
      prepared,
      makeDoc('Paytm\n₹1\nOne Rupees\nPayment failed'),
      'paytm',
    );

    expect(checks.singleWhere((check) => check.id == 'amount').score, 0);
    expect(
      checks.singleWhere((check) => check.id == 'status').reason,
      contains('incomplete payment'),
    );
  });

  test('Paytm received status tolerates OCR from the adjacent icons', () async {
    for (final label in ['(- Money Received', 'L Money Received']) {
      final checks = await runBasicChecks(
        prepared,
        makeDoc('₹100\n$label'),
        'paytm',
      );
      expect(checks[1].score, 0, reason: label);
    }

    for (final label in ['No money received', 'Money received?']) {
      final checks = await runBasicChecks(
        prepared,
        makeDoc('₹100\n$label'),
        'paytm',
      );
      expect(checks[1].needsRetake, isTrue, reason: label);
    }
    final failed = await runBasicChecks(
      prepared,
      makeDoc('₹100\n(- Money Received\nPayment failed'),
      'paytm',
    );
    expect(failed[1].hardFail, isTrue);
  });

  test('Paytm reference and account digits cannot supply an amount', () async {
    final checks = await runBasicChecks(
      prepared,
      makeDoc('Paytm\nPaid Successfully\nBank - 1234\nRef No: 1234 5678 9012'),
      'paytm',
    );

    expect(checks.singleWhere((check) => check.id == 'amount').score, 0.7);
  });

  test('Digits following the word Orders are not a rupee amount', () async {
    final checks = await runBasicChecks(
      prepared,
      makeDoc('Orders 123\nCompleted'),
      'gpay',
    );

    expect(checks[0].score, 0.7);
  });

  test('A negated or incomplete payment status overrides Paid to', () async {
    for (final status in [
      'Not paid',
      'Payment not successful',
      'Not yet completed',
      'Payment has not yet been completed',
      'Failed',
      'Transaction was declined',
      'Payment has failed',
      'Transaction has been reversed',
      'Payment is still pending',
      'Status: Pending',
      'Pending payment',
      'Failed transaction.',
    ]) {
      final checks = await runBasicChecks(
        prepared,
        makeDoc('Paid to Merchant\n₹100\n$status'),
        'gpay',
      );

      expect(checks[0].score, 0);
      expect(checks[1].score, 0.7, reason: status);
    }
  });

  test(
    'A pending payment reminder does not negate a completed receipt',
    () async {
      final checks = await runBasicChecks(
        prepared,
        makeDoc('Google Pay\n₹100\nCompleted\nPending payment reminders'),
        'gpay',
      );

      expect(checks[1].score, 0);
    },
  );

  test('Help questions do not supply or override a payment outcome', () async {
    final questionOnly = await runBasicChecks(
      prepared,
      makeDoc('Google Pay\n₹100\nPayment successful?'),
      'gpay',
    );
    expect(questionOnly[1].needsRetake, isTrue);

    final completed = await runBasicChecks(
      prepared,
      makeDoc('Google Pay\n₹100\nCompleted\nWhy is my payment pending?'),
      'gpay',
    );
    expect(completed[1].score, 0);

    final failed = await runBasicChecks(
      prepared,
      makeDoc('Google Pay\n₹100\nPayment failed. Need help?'),
      'gpay',
    );
    expect(failed[1].hardFail, isTrue);
  });

  test('An explicit failure takes precedence over positive text', () async {
    for (final status in [
      'Payment could not be completed',
      "Transaction wasn't successful",
      'Payment has not been processed',
      'Payment incomplete',
      'Transaction did not succeed',
      "Payment didn't go through",
      'Transaction status: Failure',
      'Payment in progress',
      'Transaction timed out',
    ]) {
      final checks = await runBasicChecks(
        prepared,
        makeDoc('Google Pay\n₹100\nPaid\n$status'),
        'gpay',
      );

      expect(checks[1].score, 0.7, reason: status);
      expect(checks[1].hardFail, isTrue, reason: status);
      expect(checks[1].reason, contains('incomplete payment'));
    }
  });
}
