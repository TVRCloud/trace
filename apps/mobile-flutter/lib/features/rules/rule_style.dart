import '../../core/api/rules_api.dart';
import '../../core/category_style.dart';

/// What a rule looks at, as a short label.
String fieldLabel(RuleField f) => switch (f) {
  RuleField.merchant => 'Merchant',
  RuleField.upi => 'UPI id',
  RuleField.text => 'Message',
};

/// "contains" / "is", reading after the field: "Merchant contains swiggy".
String opLabel(RuleOp o) => switch (o) {
  RuleOp.contains => 'contains',
  RuleOp.equals => 'is',
};

/// The condition as one phrase: `Merchant contains "swiggy"`.
String whenText(CategoryRule r) =>
    '${fieldLabel(r.field)} ${opLabel(r.op)} "${r.value}"';

/// What the rule does, in the order a person reads it: the category, the
/// clean name, the tags. Empty when it sets nothing (the server never saves
/// such a rule).
List<String> thenParts(CategoryRule r) => [
  if (r.category != null) 'Category ${categoryLabel(r.category!)}',
  if (r.merchantName != null) 'Name ${r.merchantName}',
  if (r.tags.isNotEmpty) 'Tags ${r.tags.join(', ')}',
  if (r.accountId != null &&
      r.category == null &&
      r.merchantName == null &&
      r.tags.isEmpty)
    'Account',
];

/// The spoken form of a whole rule.
String ruleSpoken(CategoryRule r, {required int place, required int of}) {
  final then = thenParts(r).join(', ');
  return '${whenText(r)}, $then. Runs ${ordinal(place)} of $of'
      '${r.isActive ? '' : ', switched off'}';
}

String ordinal(int n) {
  if (n % 100 >= 11 && n % 100 <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}
