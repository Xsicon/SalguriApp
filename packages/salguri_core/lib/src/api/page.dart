/// One page of a list from the API: `{items, next_cursor}`. [nextCursor]
/// is null on the last page.
class Page<T> {
  const Page(this.items, this.nextCursor);

  final List<T> items;
  final String? nextCursor;

  bool get isLast => nextCursor == null;

  factory Page.fromJson(Map<String, dynamic> json, T Function(Map<String, dynamic> json) item) => Page(
        [for (final e in json['items'] as List) item(e as Map<String, dynamic>)],
        json['next_cursor'] as String?,
      );
}
