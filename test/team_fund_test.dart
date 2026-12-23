import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/services/team_fund_repository.dart';

void main() {
  test('amounts are parsed exactly as minor units', () {
    expect(parseFundAmount('120,05'), 12005);
    expect(parseFundAmount(' 4.5 '), 450);
    expect(parseFundAmount('0,01'), 1);
    expect(parseFundAmount('0'), isNull);
    expect(parseFundAmount('-10'), isNull);
    expect(parseFundAmount('1,234'), isNull);
    expect(parseFundAmount('NaN'), isNull);
    expect(parseFundAmount('10000001'), isNull);
    expect(fundMoney(12005, 'TRY'), '120,05 ₺');
    expect(fundMoney(450, 'EUR'), '4,50 €');
  });
}
