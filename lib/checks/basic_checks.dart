import '../pipeline/types.dart';

final rupeeAmount = RegExp(
  r'(?:₹|\b(?:rs\.?|inr))\s*[0-9][0-9,]*(?:\.[0-9]{1,2})?',
  caseSensitive: false,
);

const _numberWord =
    r'(?:zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|'
    r'twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|'
    r'twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety)';
const _scaleWord = r'(?:hundred|thousand|lakh|crore)';
const _writtenNumber =
    '$_numberWord(?:[ -]+(?:and[ -]+)?(?:$_numberWord|$_scaleWord))*';
final _writtenRupees = RegExp(
  '^(?:$_writtenNumber +rupees?|rupees? +$_writtenNumber)'
  r'(?: +only)?[.]?$',
);

// Android OCR can read Paytm's back arrow as "(-" and its cash icon as "L".
final _paytmReceived = RegExp(r'^(?:(?:←|<-?|\(-|[il])\s+)?money\s+received$');

Future<List<Check>> runBasicChecks(
  Prepared prepared,
  OcrDoc doc,
  String app,
) async {
  final text = doc.text.toLowerCase();

  // Paytm prints the amount in words on its own line below the numeric amount.
  final hasAmount =
      rupeeAmount.hasMatch(text) ||
      (app == 'paytm' &&
          text.split('\n').any((line) => _writtenRupees.hasMatch(line.trim())));

  // OCR may include help questions on the same screen as the receipt.
  // Keep a preceding statement, e.g. "Payment failed. Need help?".
  final statusLines = text
      .split(RegExp(r'\n|(?<=[.!?])\s+(?=[a-z])'))
      .map((line) => line.trim())
      .where((line) => !line.endsWith('?'));
  const incomplete =
      r'(?:pending|processing|in\s+progress|failed|failure|timed\s+out|'
      r'unsuccessful|declined|cancelled|canceled|reversed|refunded|unpaid|incomplete)';
  final hasIncompleteStatus = RegExp(
    r"(?:\bnot|n['’]t)\s+(?:yet\s+)?(?:(?:be|been)\s+)?(?:successfully\s+)?"
    r'(?:completed?|successful|success|succeed|paid|processed|go\s+through|received)\b'
    '|^\\s*$incomplete(?:\\s+(?:payment|transaction))?\\s*[.!]?\\s*\$'
    '|\\b(?:payment|transaction|status)\\b\\s*[:-]?\\s*'
    '(?:(?:is|was|has(?:\\s+been)?)\\s+)?(?:still\\s+)?$incomplete\\b',
    multiLine: true,
  ).hasMatch(statusLines.join('\n'));
  // A bare outcome belongs on its own (or after the amount). A payee name
  // such as “Success Stores” can otherwise look like a successful payment.
  const outcome = r'(?:completed|successful|success|paid)\b';
  final completion = RegExp(
    '(?:^|${rupeeAmount.pattern}\\s+)$outcome'
    r'(?:\s+successfully)?[.!]?$'
    r'|^(?:your\s+)?(?:(?:payment|transaction)(?:\s+status)?|status)\b\s*[:-]?\s*'
    r'(?:(?:is|was|has\s+been)\s+)?(?:successfully\s+)?'
    '$outcome'
    r'|^(?:you|successfully)\s+paid\b|^paid\s+successfully\b'
    '|^paid\\s*${rupeeAmount.pattern}',
  );
  final hasCompletedStatus =
      !hasIncompleteStatus &&
      statusLines.any(
        (line) =>
            completion.hasMatch(line) ||
            (app == 'paytm' && _paytmReceived.hasMatch(line)),
      );

  return [
    Check(
      'amount',
      hasAmount ? 0.0 : 0.7,
      hasAmount
          ? 'Payment amount detected'
          : 'Payment amount not readable. Review required.',
      needsRetake: !hasAmount,
    ),
    Check(
      'status',
      hasCompletedStatus ? 0.0 : 0.7,
      hasCompletedStatus
          ? 'Completion status detected'
          : hasIncompleteStatus
          ? 'Payment status indicates an incomplete payment. Review required.'
          : 'Completion status not detected. Review required.',
      hardFail: hasIncompleteStatus,
      needsRetake: !hasCompletedStatus && !hasIncompleteStatus,
    ),
  ];
}
