import 'package:trace_money/features/munshi/ask_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Wednesday 5 November 2025.
  final now = DateTime(2025, 11, 5, 14, 30);
  const cats = ['food', 'groceries', 'fuel', 'health'];

  AskQuery? ask(String s) => parseAsk(s, now, categories: cats);

  test('spend this week runs Monday to today', () {
    final q = ask("What did I spend this week?")!;
    expect(q.metric, AskMetric.spend);
    expect(q.range.from, DateTime(2025, 11, 3));
    expect(q.range.to, DateTime(2025, 11, 5));
    expect(q.range.label, 'this week');
    // Compared with the same three days of last week.
    expect(q.range.previousFrom, DateTime(2025, 10, 27));
    expect(q.range.previousTo, DateTime(2025, 10, 29));
  });

  test('last week is the whole of the week before', () {
    final q = ask('how much did I spend last week')!;
    expect(q.range.from, DateTime(2025, 10, 27));
    expect(q.range.to, DateTime(2025, 11, 2));
    expect(q.range.previousFrom, DateTime(2025, 10, 20));
  });

  test('today and yesterday', () {
    expect(ask('spent today')!.range.from, DateTime(2025, 11, 5));
    final y = ask('what did I spend yesterday')!.range;
    expect(y.from, DateTime(2025, 11, 4));
    expect(y.to, DateTime(2025, 11, 4));
  });

  test('this month and last month', () {
    final a = ask('spending this month')!.range;
    expect(a.from, DateTime(2025, 11, 1));
    final b = ask('expenses last month')!.range;
    expect(b.from, DateTime(2025, 10, 1));
    expect(b.to, DateTime(2025, 10, 31));
    expect(b.previousTo, DateTime(2025, 9, 30));
  });

  test('January looks back into December', () {
    final q = parseAsk('spent last month', DateTime(2026, 1, 10), categories: cats)!;
    expect(q.range.from, DateTime(2025, 12, 1));
    expect(q.range.to, DateTime(2025, 12, 31));
  });

  test('last N days, as digits or a word', () {
    final a = ask('spend in the last 30 days')!.range;
    expect(a.days, 30);
    expect(a.to, DateTime(2025, 11, 5));
    expect(ask('what did I spend in the last seven days')!.range.days, 7);
  });

  test('a weekday means the latest one that has happened', () {
    final q = ask('how much did I spend on Monday')!;
    expect(q.range.from, DateTime(2025, 11, 3));
    // Today is Wednesday: Wednesday means today.
    expect(ask('spent on Wednesday')!.range.from, DateTime(2025, 11, 5));
    // Friday is ahead: last Friday.
    expect(ask('spent on Friday')!.range.from, DateTime(2025, 10, 31));
  });

  test('a category the person has, singular or plural', () {
    expect(ask('how much on food this month')!.category, 'food');
    expect(ask('grocery spending last week')!.category, 'groceries');
    expect(ask('how much on petrol this week')!.category, 'fuel');
  });

  test('a merchant when no category is named', () {
    final q = ask('how much did I spend at Blue Tokai last week')!;
    expect(q.merchant, 'blue tokai');
    expect(q.category, isNull);
    expect(q.range.label, 'last week');
  });

  test('a range word is never read as a merchant', () {
    expect(ask('what did I spend on yesterday')!.merchant, isNull);
    expect(ask('how much did I spend on my spending')!.merchant, isNull);
  });

  test('income, balance, budget left, count', () {
    expect(ask('what is my income this month')!.metric, AskMetric.income);
    expect(ask("what's my balance")!.metric, AskMetric.balance);
    expect(ask('how much is left in my food budget')!.metric, AskMetric.budgetLeft);
    expect(ask('how many transactions this week')!.metric, AskMetric.count);
  });

  test('no range means this month', () {
    final q = ask('how much did I spend')!;
    expect(q.range.label, 'this month');
  });

  test('income is not filtered by a category called income or salary', () {
    final q = parseAsk('what is my salary this month', now, categories: const ['income', 'salary', 'food'])!;
    expect(q.metric, AskMetric.income);
    expect(q.category, isNull);
  });

  test('last Monday said on a Monday is a week ago', () {
    final mon = DateTime(2025, 11, 3, 9);
    expect(parseAsk('spent on Monday', mon)!.range.from, DateTime(2025, 11, 3));
    expect(parseAsk('what did I spend last Monday', mon)!.range.from, DateTime(2025, 10, 27));
  });

  test('the same question is one key', () {
    expect(ask('spent this week'), ask('spent this week'));
    expect(ask('spent this week').hashCode, ask('spent this week').hashCode);
  });

  test('biggest, over budget, last N, saved', () {
    expect(ask('what was my biggest expense last month')!.metric, AskMetric.biggest);
    expect(ask('am I over budget')!.metric, AskMetric.overBudget);
    final r = ask('show my last 3 transactions')!;
    expect(r.metric, AskMetric.recent);
    expect(r.take, 3);
    expect(ask('what are my recent transactions')!.take, 5);
    expect(ask('how much did I save this month')!.metric, AskMetric.saved);
  });

  test('a named month', () {
    final q = ask('total spending for october')!;
    expect(q.range.from, DateTime(2025, 10, 1));
    expect(q.range.to, DateTime(2025, 10, 31));
    expect(q.range.label, 'in October');
    expect(q.merchant, isNull);
    // A month still ahead means last year's.
    expect(ask('what did I spend in december')!.range.from, DateTime(2024, 12, 1));
  });

  test('two windows: the first one said is the one asked', () {
    final q = ask('what is my spending this week compared to last week')!;
    expect(q.range.label, 'this week');
  });

  test('not understood is null, never a guess', () {
    expect(ask('how am I doing this month'), isNull);
    expect(ask('where did my money go'), isNull);
    expect(ask('spent two hundred rupees on lunch'), isNull);
    expect(ask('add 200 for lunch'), isNull);
    expect(ask('ഈ ആഴ്ച എത്ര ചെലവായി'), isNull);
  });

  test('a count of rows or a year is not an amount; a week of expenses is not the last 5', () {
    expect(ask('last 10 transactions')!.take, 10);
    expect(ask('spending in 2025')!.metric, AskMetric.spend);
    final q = ask('show last week expenses')!;
    expect(q.metric, AskMetric.spend);
    expect(q.range.label, 'last week');
  });

  test('a shop name is a merchant, not a category', () {
    final q = ask('how much have I spent on swiggy this month')!;
    expect(q.merchant, 'swiggy');
    expect(q.category, isNull);
  });

  test('chatter is not a question', () {
    expect(ask(''), isNull);
    expect(ask('play some music'), isNull);
    expect(ask('hello there'), isNull);
  });

  test('speech slips are put right: call name, polite lead-ins, sound-alikes, to-date phrases', () {
    expect(ask('Munshi, can you please tell me what I spent this weak')!.range.label, 'this week');
    expect(ask('hey munshi how much did I spend to day')!.range.label, 'today');
    expect(ask('what are my expanses last mount')!.range.label, 'last month');
    expect(ask('how much have I spent month to date')!.range.label, 'this month');
    expect(ask('I want to know my spending in the last 7 days')!.range.days, 7);
    expect(ask('what did I spend 500 rupees on food this week')!.category, 'food');
  });

  test('only the name said is a greeting, not a question', () {
    expect(isCallNameOnly('Hey Munshi'), isTrue);
    expect(isCallNameOnly('munshi'), isTrue);
    expect(isCallNameOnly('hey munshi what did I spend today'), isFalse);
    expect(ask('hey munshi'), isNull);
    // The recogniser often turns the name into another word.
    expect(isCallNameOnly('hey mumbai'), isTrue);
    expect(isCallNameOnly('hey balance'), isFalse);
    expect(isCallNameOnly('ok thanks'), isFalse);
    expect(isCallNameOnly('hi there'), isFalse);
    expect(ask('hey mumbai what did I spend today')!.range.label, 'today');
    expect(ask('okay munchie how much did I spend this week')!.range.label, 'this week');
  });
}
