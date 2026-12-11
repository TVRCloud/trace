// The bank or provider behind an account (bank account, card, wallet), stored as its id on `Account.institution`
// (null when not known). The same list lives in `packages/shared/src/institutions.ts`; keep the two in step
// (`test/institutions_test.dart` reads the TS file and fails when they drift). Used to tell accounts apart in pickers
// ("HDFC · •• 4321") and to offer a shared credit limit only between cards of one bank (ADR 0028).

class Institution {
  const Institution(this.id, this.name, this.short, this.hints);

  final String id;

  /// Full name, shown in the bank picker.
  final String name;

  /// Short name, shown in account rows.
  final String short;

  /// Lower-case words that, found in an account or card name, suggest this institution.
  final List<String> hints;
}

const institutions = <Institution>[
  Institution('hdfc', 'HDFC Bank', 'HDFC', ['hdfc']),
  Institution('icici', 'ICICI Bank', 'ICICI', ['icici']),
  Institution('sbi', 'State Bank of India', 'SBI', ['sbi', 'state bank']),
  Institution('axis', 'Axis Bank', 'Axis', ['axis']),
  Institution('kotak', 'Kotak Mahindra Bank', 'Kotak', ['kotak']),
  Institution('idfc', 'IDFC FIRST Bank', 'IDFC FIRST', ['idfc']),
  Institution('indusind', 'IndusInd Bank', 'IndusInd', ['indusind']),
  Institution('yes', 'Yes Bank', 'Yes Bank', ['yes bank']),
  Institution('pnb', 'Punjab National Bank', 'PNB', ['pnb', 'punjab national']),
  Institution('bob', 'Bank of Baroda', 'BoB', ['bank of baroda', 'baroda']),
  Institution('canara', 'Canara Bank', 'Canara', ['canara']),
  Institution('union', 'Union Bank of India', 'Union', ['union bank']),
  Institution('federal', 'Federal Bank', 'Federal', ['federal']),
  Institution('rbl', 'RBL Bank', 'RBL', ['rbl']),
  Institution('au', 'AU Small Finance Bank', 'AU', ['au bank', 'au small']),
  Institution('idbi', 'IDBI Bank', 'IDBI', ['idbi']),
  Institution('boi', 'Bank of India', 'BOI', ['bank of india']),
  Institution('indian', 'Indian Bank', 'Indian Bank', ['indian bank']),
  Institution('iob', 'Indian Overseas Bank', 'IOB', ['indian overseas', 'iob']),
  Institution('south_indian', 'South Indian Bank', 'SIB', ['south indian']),
  Institution('hsbc', 'HSBC', 'HSBC', ['hsbc']),
  Institution('sc', 'Standard Chartered', 'StanChart', ['standard chartered', 'stanchart']),
  Institution('amex', 'American Express', 'Amex', ['amex', 'american express']),
  Institution('onecard', 'OneCard', 'OneCard', ['onecard']),
  Institution('paytm', 'Paytm Payments Bank', 'Paytm', ['paytm']),
  Institution('airtel', 'Airtel Payments Bank', 'Airtel', ['airtel']),
  Institution('amazon_pay', 'Amazon Pay', 'Amazon Pay', ['amazon pay', 'amazonpay']),
  Institution('phonepe', 'PhonePe', 'PhonePe', ['phonepe']),
  Institution('jupiter', 'Jupiter', 'Jupiter', ['jupiter']),
  Institution('fi', 'Fi', 'Fi', ['fi money']),
];

final Map<String, Institution> _byId = {for (final i in institutions) i.id: i};

/// The institution for a stored id; null for null or an id this app does not know (a newer server's).
Institution? institutionById(String? id) => id == null ? null : _byId[id];

final _nonWord = RegExp('[^a-z0-9]+');

/// A best guess from an account or card name ("HDFC Regalia" is HDFC), or null. A hint must match whole words, and
/// the longest matching hint wins ("Bank of India" over "Indian Bank" style overlaps). Same rule as the TS
/// `guessInstitution`.
String? guessInstitution(String name) {
  final text = ' ${name.toLowerCase().replaceAll(_nonWord, ' ')} ';
  String? best;
  var len = 0;
  for (final i in institutions) {
    for (final h in i.hints) {
      if (text.contains(' $h ') && h.length > len) {
        best = i.id;
        len = h.length;
      }
    }
  }
  return best;
}

/// Whether two accounts may share a credit limit by their institutions (ADR 0028): yes when both are the same, and
/// also when either is not known (old data). Same rule as the TS `sameInstitution`.
bool sameInstitution(String? a, String? b) => a == null || a.isEmpty || b == null || b.isEmpty || a == b;
