import '../pipeline/types.dart';

final rupeeAmount = RegExp(
  r'(?:₹|\b(?:rs\.?|inr))\s*[0-9][0-9,]*(?:\.[0-9]{1,2})?',
  caseSensitive: false,
);

Future<List<Check>> runBasicChecks(
  Prepared prepared,
  OcrDoc doc,
  String app,
) async {
  final text = doc.text.toLowerCase();

  final hasAmount = rupeeAmount.hasMatch(text);

  const incomplete =
      r'(?:pending|processing|failed|unsuccessful|declined|cancelled|canceled|'
      r'reversed|refunded|unpaid)';
  final hasIncompleteStatus = RegExp(
    r"(?:\bnot|n['’]t)\s+(?:yet\s+)?(?:(?:be|been)\s+)?(?:successfully\s+)?"
    r'(?:completed|successful|success|paid|processed)\b'
    '|^\\s*$incomplete(?:\\s+(?:payment|transaction))?\\s*[.!]?\\s*\$'
    '|\\b(?:payment|transaction|status)\\b\\s*[:-]?\\s*'
    '(?:(?:is|was|has(?:\\s+been)?)\\s+)?(?:still\\s+)?$incomplete\\b',
    multiLine: true,
  ).hasMatch(text);
  // “Paid to” and “Paid by” label the parties even on failed receipts.
  final completion = RegExp(
    r'\b(?:completed|successful|success)\b'
    r'|^paid[.!]?$'
    r'|\b(?:you|successfully)\s+paid\b|\bpaid\s+successfully\b'
    r'|\b(?:payment|transaction|status)\s*[:-]?\s*(?:(?:is|was)\s+)?paid\b'
    '|\\bpaid\\s*${rupeeAmount.pattern}',
  );
  final hasCompletedStatus =
      !hasIncompleteStatus &&
      text.split('\n').any((line) => completion.hasMatch(line.trim()));

  return [
    Check(
      'amount',
      hasAmount ? 0.0 : 0.7,
      hasAmount
          ? 'Payment amount detected'
          : 'Payment amount not readable. Review required.',
    ),
    Check(
      'status',
      hasCompletedStatus ? 0.0 : 0.7,
      hasCompletedStatus
          ? 'Completion status detected'
          : hasIncompleteStatus
          ? 'Payment status indicates an incomplete payment. Review required.'
          : 'Completion status not detected. Review required.',
    ),
  ];
}
