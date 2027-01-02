import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'public_map.dart';
import 'catalog.dart';
import 'community/community_widgets.dart';
import 'institution_suggestions.dart';
import 'highlight_message.dart';
import 'home_tab_bar.dart';
import 'institution_badge.dart';
import 'town_loading_indicator.dart';

class InstitutionSearch extends StatefulWidget {
  const InstitutionSearch({
    super.key,
    required this.institutions,
    required this.region,
    this.databaseMap,
    this.origin = HomeTab.map,
  });

  final List<Institution> institutions;
  final String region;
  final PublicMapData? databaseMap;

  /// 검색을 연 탭. 왼쪽 버튼으로 이 탭에 돌아간다.
  final HomeTab origin;

  @override
  State<InstitutionSearch> createState() => _InstitutionSearchState();
}

class _InstitutionSearchState extends State<InstitutionSearch> {
  static const _historyKey = 'institution-search-history.v1';

  final _search = TextEditingController();
  final _focus = FocusNode();
  late final Future<SharedPreferences> _preferences;
  List<String> _recent = [];

  List<SearchEntry> _entries = [];
  bool _indexReady = false;
  bool _loading = false;
  bool _failed = false;
  bool _showAll = false;
  static const _limit = 6;
  late final _visible = widget.institutions
      .map(
        (i) => widget.databaseMap == null
            ? i.id
            : i.id.replaceFirst(RegExp(r'^kindergarten:'), ''),
      )
      .toSet();
  bool _opening = false;

  static Future<List<SearchEntry>>? _cachedIndex;
  static DateTime? _indexTime;

  static Future<List<SearchEntry>> _fetchIndex() async {
    final entries = <SearchEntry>[];
    String? after;
    while (true) {
      var request = Supabase.instance.client
          .from('kindergartens')
          .select('code,name:disclosure->>name,address:disclosure->>address')
          .not('disclosure', 'is', null);
      if (after != null) request = request.gt('code', after);
      final rows = await request.order('code', ascending: true).limit(1000);
      if (rows.isEmpty) break;
      for (final row in rows) {
        entries.add(
          SearchEntry(
            id: row['code'] as String,
            name: row['name'] as String,
            address: row['address'] as String,
            type: InstitutionType.kindergarten,
          ),
        );
      }
      if (rows.length < 1000) break;
      after = entries.last.id;
    }
    entries.sort((a, b) => a.name.compareTo(b.name));
    return entries;
  }

  Future<void> _loadIndex() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    if (_cachedIndex == null ||
        DateTime.now().difference(_indexTime!) > const Duration(minutes: 5)) {
      _indexTime = DateTime.now();
      _cachedIndex = _fetchIndex();
    }
    final pending = _cachedIndex!;
    try {
      final entries = await pending;
      if (mounted) {
        setState(() {
          _entries = entries;
          _indexReady = true;
        });
      }
    } catch (_) {
      if (identical(_cachedIndex, pending)) _cachedIndex = null;
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _select(SearchEntry entry) async {
    if (_opening) return;
    final text = _search.text;
    setState(() => _opening = true);
    try {
      final map = widget.databaseMap;
      final Institution institution;
      if (map == null) {
        institution = widget.institutions.firstWhere(
          (item) => item.id == entry.id,
        );
      } else {
        final row = await Supabase.instance.client
            .from('kindergartens')
            .select(PublicMapData.recordColumns)
            .eq('code', entry.id)
            .single();
        institution = map
            .withRecords([PublicMapData.disclosureFromRow(row)])
            .institutions
            .single;
      }
      if (!mounted) return;
      _remember(text);
      Navigator.pop(context, institution);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('기관 정보를 불러오지 못했어요. 다시 시도해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _preferences = SharedPreferences.getInstance();
    _loadHistory();
    if (widget.databaseMap == null) {
      _entries = [
        for (final i in widget.institutions)
          SearchEntry(
            id: i.id,
            name: i.name,
            address: i.fullAddress,
            type: i.type,
          ),
      ];
    }
  }

  Future<void> _loadHistory() async {
    try {
      final preferences = await _preferences;
      if (mounted) {
        setState(() => _recent = preferences.getStringList(_historyKey) ?? []);
      }
    } catch (_) {
      // Search remains available if device storage is unavailable.
    }
  }

  Future<void> _saveHistory(List<String> entries) async {
    setState(() => _recent = entries);
    try {
      final preferences = await _preferences;
      await preferences.setStringList(_historyKey, entries);
    } catch (_) {
      // The current screen still keeps its in-memory history.
    }
  }

  void _remember(String text) {
    final entry = text.trim();
    if (entry.isEmpty) return;
    _saveHistory(
      [
        entry,
        ..._recent.where((value) => compact(value) != compact(entry)),
      ].take(10).toList(),
    );
  }

  void _submit(String text) {
    FocusScope.of(context).unfocus();
    setState(() => _showAll = true);
    _remember(text);
  }

  void _queryChanged(String text) {
    _showAll = false;
    if (widget.databaseMap != null &&
        text.trim().isNotEmpty &&
        !_indexReady &&
        !_loading &&
        !_failed) {
      _loadIndex();
    } else {
      setState(() {});
    }
  }

  void _useQuery(String text) {
    _search.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _queryChanged(text);
  }

  void _searchAgain() {
    _useQuery('');
    _focus.requestFocus();
  }

  @override
  void dispose() {
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = compact(_search.text);
    final matcher = InstitutionQuery(_search.text);
    final results = matcher.search(_entries, _visible);
    final limited = !_showAll && results.length > _limit;
    // 이름으로 찾은 기관이 앞에 오므로 첫 주소 일치 항목에서 묶음이 나뉜다.
    final firstByAddress = results.indexWhere((e) => !matcher.matchesName(e));
    final nameCount = firstByAddress < 0 ? results.length : firstByAddress;
    final dark = theme.brightness == Brightness.dark;
    // 목록 끝이 떠 있는 검색창에 가리지 않게 한다.
    final barSpace = homeTabBarOffset(context) + homeTabBarHeight + 16;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: colors.surface,
        body: SafeArea(
          bottom: false,
          // 가로 모드는 상단 safe area가 0이라 지도 화면과 같은 16pt를 확보한다.
          minimum: EdgeInsets.only(
            top: MediaQuery.orientationOf(context) == Orientation.landscape
                ? 16
                : 0,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 8, 20, 10),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '검색',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: query.isEmpty && _recent.isEmpty
                        ? _SearchEmpty(
                            image: 'assets/search-house.png',
                            imageHeight: 130,
                            title: '최근 검색어가 없어요',
                            message: '유치원 이름이나 지역으로 검색해 보세요',
                            bottomSpace: barSpace,
                          )
                        : query.isEmpty
                        ? ListView(
                            padding: EdgeInsets.fromLTRB(20, 8, 20, barSpace),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '최근 검색',
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  if (_recent.isNotEmpty)
                                    TextButton(
                                      onPressed: () => _saveHistory([]),
                                      child: const Text('전체 삭제'),
                                    ),
                                ],
                              ),
                              for (final entry in _recent)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  leading: const Icon(
                                    Icons.history_rounded,
                                    size: 21,
                                  ),
                                  title: Text(entry),
                                  onTap: () => _useQuery(entry),
                                  trailing: IconButton(
                                    tooltip: '$entry 검색 기록 삭제',
                                    onPressed: () => _saveHistory(
                                      _recent
                                          .where((value) => value != entry)
                                          .toList(),
                                    ),
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                  ),
                                ),
                            ],
                          )
                        : _loading
                        ? const Center(child: TownLoadingIndicator())
                        : _failed
                        ? Center(
                            child: TextButton(
                              onPressed: _loadIndex,
                              child: const Text('기관 목록을 불러오지 못했어요. 다시 시도'),
                            ),
                          )
                        : results.isEmpty
                        ? _SearchEmpty(
                            image: 'assets/search-empty.png',
                            imageHeight: 160,
                            title: '검색 결과가 없어요',
                            message:
                                '${_quotedWith(_search.text.trim())} 일치하는 곳을 찾지 못했어요\n'
                                '다른 이름이나 지역으로 검색해 보세요',
                            bottomSpace: barSpace,
                            onRetry: _searchAgain,
                          )
                        : ListView.separated(
                            padding: EdgeInsets.fromLTRB(20, 0, 20, barSpace),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            itemCount: limited ? _limit + 1 : results.length,
                            separatorBuilder: (_, index) =>
                                index + 1 == nameCount
                                ? const SizedBox(height: 20)
                                : const Divider(height: 1),
                            itemBuilder: (context, index) {
                              if (limited && index == _limit) {
                                return TextButton(
                                  onPressed: () => _submit(_search.text),
                                  child: Text(
                                    '검색 결과 전체 보기 (${results.length})',
                                  ),
                                );
                              }
                              final institution = results[index];
                              final tile = ListTile(
                                key: ValueKey('result-${institution.id}'),
                                contentPadding: EdgeInsets.zero,
                                horizontalTitleGap: 12,
                                minLeadingWidth: 27,
                                leading:
                                    institution.type ==
                                        InstitutionType.kindergarten
                                    ? Image.asset(
                                        'assets/kindergarten-marker.png',
                                        width: 27,
                                        height: 30,
                                        excludeFromSemantics: true,
                                      )
                                    : InstitutionBadge(
                                        institution.type,
                                        size: 27,
                                      ),
                                title: _MarkedText(
                                  matcher.fragments(institution.name),
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  shortAddress(institution.address),
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                trailing: const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                ),
                                onTap: _opening
                                    ? null
                                    : () => _select(institution),
                              );
                              if (index != 0 && index != nameCount) return tile;
                              final byName = index < nameCount;
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _SectionTitle(
                                    byName ? '이름이 일치하는 유치원' : '주소가 일치하는 유치원',
                                    count: byName
                                        ? nameCount
                                        : results.length - nameCount,
                                  ),
                                  tile,
                                ],
                              );
                            },
                          ),
                  ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: _searchBar(query),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 홈의 하단 탭 자리에 놓이는 검색창. 키보드가 열리면 그 위로 올라간다.
  Widget _searchBar(String query) => Padding(
    padding: EdgeInsets.fromLTRB(21, 0, 21, homeTabBarOffset(context)),
    child: Row(
      children: [
        GlassCircleButton(
          tooltip: '${josa(widget.origin.label, '으로', '로')} 돌아가기',
          icon: widget.origin.icon,
          onPressed: () => Navigator.pop(context),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SizedBox(
            height: homeTabBarHeight,
            child: GlassSurface(
              child: Center(
                child: TextField(
                  key: const Key('institution-search'),
                  controller: _search,
                  focusNode: _focus,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: _queryChanged,
                  onSubmitted: _submit,
                  textAlignVertical: TextAlignVertical.center,
                  decoration: InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    hintText: '유치원 검색',
                    prefixIcon: const Icon(Icons.search_rounded, size: 24),
                    suffixIcon: query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '검색어 지우기',
                            onPressed: () => _useQuery(''),
                            icon: const Icon(Icons.cancel_rounded, size: 19),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// '햇님유치원' → '‘햇님유치원’과'. 조사는 따옴표 안의 마지막 글자에 맞춘다.
String _quotedWith(String text) =>
    '‘$text’${josa(text, '과', '와').substring(text.length)}';

/// 최근 검색어나 검색 결과가 없을 때의 그림과 안내.
class _SearchEmpty extends StatelessWidget {
  const _SearchEmpty({
    required this.image,
    required this.imageHeight,
    required this.title,
    required this.message,
    required this.bottomSpace,
    this.onRetry,
  });

  final String image;
  final double imageHeight;
  final String title;
  final String message;

  /// 떠 있는 검색창에 가리지 않게 비워 둘 높이.
  final double bottomSpace;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 8, 24, bottomSpace),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          children: [
            Image.asset(image, height: imageHeight, excludeFromSemantics: true),
            const SizedBox(height: 14),
            CustomPaint(
              foregroundPainter: const YellowUnderline(),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                height: 1.5,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 52),
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                ),
                onPressed: onRetry,
                child: const Text('다시 검색하기'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {required this.count});
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 4),
      child: Text.rich(
        TextSpan(
          text: title,
          children: [
            TextSpan(
              text: ' $count',
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
      ),
    ),
  );
}

/// 검색어와 일치하는 글자 아래쪽에 형광펜을 칠한 글.
class _MarkedText extends StatefulWidget {
  const _MarkedText(this.parts, {required this.style});
  final List<({String text, bool matched})> parts;
  final TextStyle style;

  @override
  State<_MarkedText> createState() => _MarkedTextState();
}

class _MarkedTextState extends State<_MarkedText> {
  final _text = GlobalKey();

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _MarkerPainter(_text, widget.parts),
    child: Text(
      widget.parts.map((part) => part.text).join(),
      key: _text,
      style: widget.style,
    ),
  );
}

class _MarkerPainter extends CustomPainter {
  const _MarkerPainter(this.text, this.parts);
  final GlobalKey text;
  final List<({String text, bool matched})> parts;

  @override
  void paint(Canvas canvas, Size size) {
    final paragraph = text.currentContext?.findRenderObject();
    if (paragraph is! RenderParagraph) return;
    final paint = Paint()..color = brandYellow;
    var start = 0;
    for (final part in parts) {
      final end = start + part.text.length;
      if (part.matched) {
        for (final box in paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: end),
        )) {
          final rect = box.toRect();
          canvas.drawRect(
            Rect.fromLTRB(
              rect.left,
              rect.top + rect.height * .58,
              rect.right,
              rect.bottom,
            ),
            paint,
          );
        }
      }
      start = end;
    }
  }

  // 글자 크기 설정이 바뀌면 검색어가 같아도 칠할 위치가 달라진다.
  @override
  bool shouldRepaint(_MarkerPainter oldDelegate) => true;
}
