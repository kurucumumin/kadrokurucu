import 'package:supabase_flutter/supabase_flutter.dart';

/// Amounts are integer minor units; no floating-point money arithmetic.
int? parseFundAmount(String raw) {
  final input = raw.trim().replaceAll(',', '.');
  if (!RegExp(r'^\d{1,8}(\.\d{1,2})?$').hasMatch(input)) return null;
  final parts = input.split('.');
  final cents = int.parse(parts.first) * 100 + (parts.length == 2 ? int.parse(parts.last.padRight(2, '0')) : 0);
  return cents > 0 && cents <= 1000000000 ? cents : null;
}

String fundMoney(int cents, String currency) =>
    '${cents ~/ 100},${(cents % 100).toString().padLeft(2, '0')} ${currency == 'EUR' ? '€' : '₺'}';

class TeamFundRepository {
  const TeamFundRepository(this.client);
  final SupabaseClient client;

  Future<Map<String, dynamic>> pool(String currency) async =>
      await client.from('team_fund_pools').select().eq('currency', currency).single();

  Future<List<Map<String, dynamic>>> items(String currency) async {
    final result = <Map<String, dynamic>>[];
    for (var offset = 0;; offset += 100) {
      final page = await client.from('team_fund_items').select().eq('currency', currency).order('created_at', ascending: false).order('id').range(offset, offset + 99);
      result.addAll(page);
      if (page.length < 100) return result;
    }
  }

  Future<List<Map<String, dynamic>>> entries(String currency) async =>
      await client.from('team_fund_entries').select('kind,amount_cents,payer,item_id,note,created_at').eq('currency', currency).order('created_at', ascending: false).order('id', ascending: false).limit(100);

  Future<void> addItem(String currency, String name, int target) async {
    await client.from('team_fund_items').insert({'currency': currency, 'name': name, 'target_cents': target});
  }

  Future<void> contribute(String currency, String payer, int amount, String note) async {
    await client.from('team_fund_entries').insert({'currency': currency, 'kind': 'contribution', 'payer': payer, 'amount_cents': amount, 'note': note});
  }

  Future<void> purchase(String currency, String item, int amount, String note) async {
    await client.from('team_fund_entries').insert({'currency': currency, 'kind': 'purchase', 'item_id': item, 'amount_cents': amount, 'note': note});
  }
}
