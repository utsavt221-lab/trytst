import '../pipeline/types.dart';

Future<List<Check>> runBasicChecks(
  Prepared prepared,
  OcrDoc doc,
  String app,
) async {
  final text = doc.text.toLowerCase();

  final hasAmount = RegExp(
    r'(?:₹|\b(?:rs\.?|inr))\s*[0-9][0-9,]*(?:\.[0-9]{1,2})?',
  ).hasMatch(text);

  const completed = r'(?:completed|successful|success|paid)';
  const incomplete =
      r'(?:pending|processing|failed|unsuccessful|declined|cancelled|canceled|'
      r'reversed|refunded|unpaid)';
  // A receipt can still contain a "Paid to" field when the transaction fails.
  final hasIncompleteStatus = RegExp(
    '\\bnot\\s+(?:yet\\s+)?(?:been\\s+)?$completed\\b'
    '|^\\s*$incomplete(?:\\s+(?:payment|transaction))?\\s*[.!]?\\s*\$'
    '|\\b(?:payment|transaction|status)\\b\\s*[:-]?\\s*'
    '(?:(?:is|was|has(?:\\s+been)?)\\s+)?(?:still\\s+)?$incomplete\\b',
    multiLine: true,
  ).hasMatch(text);
  final hasCompletedStatus =
      !hasIncompleteStatus && RegExp('\\b$completed\\b').hasMatch(text);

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
