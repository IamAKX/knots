import 'package:flutter_test/flutter_test.dart';
import 'package:knots/data/store.dart';

void main() {
  Rec item(Map<String, dynamic> d) => Rec('x', {'item': 'Saree', ...d});

  void check(Map<String, dynamic> d, String status, double total, double paid) {
    final e = expenseOf(item(d));
    expect((e.s('status'), e.n('amount'), e.n('paid')), (status, total, paid));
  }

  test('shopping status decides what the expense shows', () {
    check({'status': toBuy, 'estimate': 900}, 'Pending', 900, 0);
    check(
      {'status': partPaid, 'estimate': 900, 'advance': 200},
      partPaid,
      900,
      200,
    );
    check({'status': fullyPaid, 'actual': 800}, fullyPaid, 800, 800);
  });

  test('only booked and paid vendors become expenses', () {
    Rec v(String status, double advance) => Rec(status, {
      'name': 'Caterer',
      'status': status,
      'quote': 1000,
      'advance': advance,
    });
    final out = buildExpenses([], [
      v('Shortlisted', 0),
      v('Booked', 300),
      v('Paid', 300),
    ]);
    expect(
      {for (final e in out) e.id: (e.s('status'), e.n('amount'), e.n('paid'))},
      {'Booked': (partPaid, 1000, 300), 'Paid': (fullyPaid, 1000, 1000)},
    );
  });

  test('price delta needs both prices and a difference', () {
    expect(shopDelta(item({'estimate': 900, 'actual': 1000})), 100);
    expect(shopDelta(item({'estimate': 900, 'actual': 800})), -100);
    expect(shopDelta(item({'estimate': 900, 'actual': 900})), null);
    expect(shopDelta(item({'estimate': 900})), null);
    expect(shopDelta(item({'actual': 900})), null);
  });

  test('shopping totals compare only items with both prices', () {
    final t = shopTotals([
      item({'estimate': 900, 'actual': 1000}),
      item({'estimate': 500, 'actual': 300}),
      item({'estimate': 700}),
      item({'actual': 50}),
    ]);
    expect(t, (estimated: 1400.0, actual: 1300.0, listed: 2100.0, compared: 2));
    expect(shopTotals([]).compared, 0);
  });

  test('items saved before statuses existed', () {
    check({'purchased': true, 'actual': 500}, fullyPaid, 500, 500);
    check({'purchased': false, 'estimate': 500}, 'Pending', 500, 0);
  });
}
