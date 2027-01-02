import 'catalog.dart';

final _spaces = RegExp(r'\s+');
String compact(String value) => value.toLowerCase().replaceAll(_spaces, '');

const _consonants = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ';

String _initials(String value, {bool syllables = true}) => String.fromCharCodes(
  value.codeUnits.map((c) {
    if (syllables && c >= 0xac00 && c <= 0xd7a3) {
      return _consonants.codeUnitAt((c - 0xac00) ~/ 588);
    }
    if (c >= 0x1100 && c <= 0x1112) return _consonants.codeUnitAt(c - 0x1100);
    return c;
  }),
);

class SearchEntry {
  SearchEntry({
    required this.id,
    required this.name,
    required this.address,
    required this.type,
  });
  final String id, name, address;
  final InstitutionType type;
  late final _name = compact(name);
  late final _address = compact(address);
  late final _nameInitials = _initials(_name);
  late final _addressInitials = _initials(_address);
}

/// 시 앞의 도 이름을 뺀 주소 (예: '경기도 안양시 만안구 전파로 27' → '안양시 만안구 전파로 27').
String shortAddress(String address) =>
    address.trim().replaceFirst(RegExp(r'^\S+도\s+(?=\S+시(\s|$))'), '');

class InstitutionQuery {
  InstitutionQuery(String input)
    : terms = input
          .trim()
          .split(_spaces)
          .where((s) => s.isNotEmpty)
          .map((s) => _initials(s.toLowerCase(), syllables: false))
          .toList();
  final List<String> terms;
  late final _full = terms.join();
  late final _initialTerms = terms
      .where((s) => s.split('').every(_consonants.contains))
      .toSet();

  int? _rank(SearchEntry e) {
    var rank = 4;
    final name = e._name;
    final full = _full;
    if (name == full || name == '$full${e.type.label}') return 0;
    if (name.startsWith(full)) return 1;
    if (name.contains(full)) return 2;
    if (e._address.contains(full)) return 4;
    for (final term in terms) {
      final initial = _initialTerms.contains(term);
      if (initial && e._nameInitials.contains(term)) {
        if (rank > 3) rank = 3;
      } else if (name.contains(term) && term != e.type.label) {
        final score = name == term || name == '$term${e.type.label}'
            ? 0
            : name.startsWith(term)
            ? 1
            : 2;
        if (score < rank) rank = score;
      } else if (!e._address.contains(term) &&
          !(initial && e._addressInitials.contains(term)) &&
          !e.type.label.contains(term)) {
        return null;
      }
    }
    return rank;
  }

  /// 이름으로 찾은 기관인지 여부. 아니면 주소로만 찾은 기관이다.
  /// [search] 결과는 이름으로 찾은 기관이 항상 앞에 온다.
  bool matchesName(SearchEntry entry) => (_rank(entry) ?? 4) < 4;

  List<SearchEntry> search(List<SearchEntry> entries, Set<String> visible) {
    if (terms.isEmpty) return [];
    final buckets = List.generate(10, (_) => <SearchEntry>[]);
    for (final entry in entries) {
      final rank = _rank(entry);
      if (rank != null) {
        buckets[rank * 2 + (visible.contains(entry.id) ? 0 : 1)].add(entry);
      }
    }
    return buckets.expand((b) => b).toList();
  }

  // Map compact matches back to the original spacing for display.
  List<({String text, bool matched})> fragments(String text) {
    final value = compact(text);
    final marks = List.filled(value.length, false);
    for (final term in {...terms, terms.join()}) {
      if (term.isEmpty) continue;
      final source = _initialTerms.contains(term) ? _initials(value) : value;
      for (final match in term.allMatches(source)) {
        marks.fillRange(match.start, match.end, true);
      }
    }
    final parts = <({String text, bool matched})>[];
    var offset = 0, start = 0;
    var active = false;
    for (var i = 0; i < text.length; i++) {
      if (_spaces.hasMatch(text[i])) continue;
      final matched = marks[offset++];
      if (matched != active) {
        if (i > start) {
          parts.add((text: text.substring(start, i), matched: active));
        }
        start = i;
        active = matched;
      }
    }
    parts.add((text: text.substring(start), matched: active));
    return parts;
  }
}
