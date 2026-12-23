/// Reads all visible rows in bounded requests. The caller must supply a stable
/// total order. Offset pagination is not a transactional snapshot; concurrent
/// inserts/deletes may require another refresh.
Future<List<T>> readAllPages<T>(
  Future<List<T>> Function(int offset, int inclusiveEnd) readPage, {
  required Object Function(T) keyOf,
  int pageSize = 100,
}) async {
  if (pageSize <= 0) throw ArgumentError.value(pageSize, 'pageSize');
  final result = <T>[];
  final seen = <Object>{};
  var offset = 0;
  while (true) {
    final page = await readPage(offset, offset + pageSize - 1);
    if (page.isEmpty) return result;
    var added = 0;
    for (final item in page) {
      if (seen.add(keyOf(item))) {
        result.add(item);
        added++;
      }
    }
    if (added == 0) {
      throw StateError('Sayfalama ilerlemedi. Yenilemeyi deneyin.');
    }
    // A server may cap the response below the requested page size.
    offset += page.length;
  }
}
