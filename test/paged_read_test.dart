import 'package:flutter_test/flutter_test.dart';
import 'package:kadro_kurucu_app/services/paged_read.dart';

void main() {
  test('empty collection', () async {
    expect(await readAllPages<int>((_, __) async => [], keyOf: (v) => v), isEmpty);
  });
  test('continues below requested page size when server caps results', () async {
    final offsets = <int>[];
    final result = await readAllPages<int>((offset, end) async {
      offsets.add(offset);
      return [1, 2, 3, 4, 5].skip(offset).take(2).toList();
    }, keyOf: (v) => v, pageSize: 3);
    expect(result, [1, 2, 3, 4, 5]);
    expect(offsets, [0, 2, 4, 5]);
  });
  test('deduplicates overlapping pages', () async {
    final result = await readAllPages<int>((offset, _) async {
      if (offset == 0) return [1, 2];
      if (offset == 2) return [2, 3];
      return [];
    }, keyOf: (v) => v, pageSize: 2);
    expect(result, [1, 2, 3]);
  });
  test('rejects repeated pages and propagates failed reads', () async {
    await expectLater(readAllPages<int>((_, __) async => [1], keyOf: (v) => v), throwsStateError);
    await expectLater(readAllPages<int>((_, __) async => throw StateError('offline'), keyOf: (v) => v), throwsStateError);
  });
}
