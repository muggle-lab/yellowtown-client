import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import 'catalog.dart';

/// 공시 자료를 모은 기관 상세의 '한눈에 보기' 화면이다.
class InstitutionInfo extends StatelessWidget {
  const InstitutionInfo({super.key, required this.institution});

  final Institution institution;

  static const _education = {
    'teachersInfo': '교직원',
    'yearOfWork': '교원 근속연수',
    'lessonDay': '수업일수',
    'afterSchoolPresent': '방과후과정',
  };

  static const _living = {
    'building': '건물',
    'classArea': '교실 면적',
    'schoolBus': '통학차량',
    'schoolMeal': '급식',
  };

  static const _safety = {
    'environmentHygiene': '환경위생',
    'safetyEdu': '안전점검',
    'safetyInstruct': '안전교육',
    'deductionSociety': '공제회',
    'insurance': '보험',
  };

  Map<String, dynamic> get _data => institution.disclosure;
  Map<String, dynamic>? get _enrollment =>
      _data['enrollment'] as Map<String, dynamic>?;
  List<Map<String, dynamic>> _rows(String key) =>
      ((_data['disclosures'] as Map?)?[key] as List? ?? const [])
          .cast<Map<String, dynamic>>();

  List<Map<String, dynamic>> _groups(Map<String, dynamic>? enrollment) =>
      (enrollment?['groups'] as List? ?? const []).cast<Map<String, dynamic>>();

  String _period(String value) => value.length == 5
      ? '${value.substring(0, 4)}년 ${value.substring(4)}차'
      : value;

  /// '09시00분~19시00분' → '09:00~19:00'
  String _hours(String value) => value.replaceAllMapped(
    RegExp(r'(\d{1,2})시\s*(\d{2})분'),
    (match) => '${match[1]}:${match[2]}',
  );

  /// 공시 원문 값을 화면에 보여줄 문구로 바꾼다.
  String _display(String key, Object? value) {
    final text = '${value ?? ''}'.trim();
    if (text.isEmpty) return '자료 없음';
    if (key == '공시차수') return _period(text);
    if (RegExp(r'일자?$').hasMatch(key) && RegExp(r'^\d{8}$').hasMatch(text)) {
      return '${text.substring(0, 4)}.${text.substring(4, 6)}.${text.substring(6)}';
    }
    return _hours(text);
  }

  /// 여러 열의 합. 숫자로 읽을 수 있는 값이 하나도 없으면 null이다.
  int? _sum(Map<String, dynamic>? row, List<String> keys) {
    final values = [
      for (final key in keys) int.tryParse('${row?[key] ?? ''}'),
    ].nonNulls;
    return values.isEmpty ? null : values.reduce((a, b) => a + b);
  }

  String? _joined(Iterable<String?> parts) {
    final text = parts.nonNulls.where((part) => part.isNotEmpty).join(' · ');
    return text.isEmpty ? null : text;
  }

  int? get _teachers => _sum(_rows('teachersInfo').firstOrNull, const [
    '수석교사수',
    '보직교사수',
    '일반교사수',
    '특수교사수',
  ]);

  int? get _afterSchoolChildren => _sum(
    _rows('afterSchoolPresent').firstOrNull,
    const ['독립편성참여원아수', '오후재편성참여원아수'],
  );

  bool get _safetyChecked {
    final row = _rows('safetyEdu').firstOrNull;
    return const [
      '소방안전점검여부',
      '가스점검여부',
      '전기설비점검여부',
    ].every((key) => row?[key] == 'Y');
  }

  /// 항목을 펼치기 전에 보여줄 핵심 값. 요약할 수 없으면 null이다.
  String? _summary(String key) {
    final rows = _rows(key);
    final row = rows.firstOrNull;
    if (row == null) {
      return key == 'schoolBus' && institution.transport.isNotEmpty
          ? institution.transport
          : '자료 없음';
    }
    String text(String field) => '${row[field] ?? ''}'.trim();
    String? count(String prefix, int? value, String unit) =>
        value == null ? null : '$prefix$value$unit';
    switch (key) {
      case 'teachersInfo':
        return _joined([
          count('교사 ', _teachers, '명'),
          count('기간제/강사 ', _sum(row, const ['기간제교사/강사수']), '명'),
        ]);
      case 'yearOfWork':
        return _joined([
          count(
            '4년 미만 ',
            _sum(row, const ['1년미만교사수', '1년이상2년미만교사수', '2년이상4년미만교사수']),
            '명',
          ),
          count('4년 이상 ', _sum(row, const ['4년이상6년미만교사수', '6년이상교사수']), '명'),
        ]);
      case 'lessonDay':
        final days = {
          for (final field in const [
            '만 3세 수업일수',
            '만 4세 수업일수',
            '만 5세 수업일수',
            '혼합연령수업일수',
          ])
            int.tryParse(text(field)) ?? 0,
        }.where((value) => value > 0).toList()..sort();
        final after = int.tryParse(text('방과후 과정수업일수')) ?? 0;
        return _joined([
          if (days.length == 1) '교육과정 ${days.first}일',
          if (days.length > 1) '교육과정 ${days.first}~${days.last}일',
          if (after > 0) '방과후 $after일',
        ]);
      case 'afterSchoolPresent':
        return _joined([
          _hours(text('운영시간')),
          count('', _afterSchoolChildren, '명 참여'),
        ]);
      case 'building':
        final year = text('건축년도');
        return _joined([
          if (year.isNotEmpty) '$year 건축',
          text('건물층수').split('/').first.trim(),
        ]);
      case 'classArea':
        final rooms = text('교실수');
        return _joined([if (rooms.isNotEmpty) '교실 $rooms', text('교실면적')]);
      case 'schoolBus':
        final buses = _sum(row, const ['운행차량수']) ?? 0;
        return switch (row['차량운영여부']) {
          'Y' => buses > 0 ? '운영 · $buses대' : '운영',
          'N' => '미운영',
          _ => null,
        };
      case 'schoolMeal':
        return _joined([text('급식운영방식구분')]);
      case 'environmentHygiene':
        return _joined([
          if (text('실내공기질 점검결과') == '적합') '공기질 적합',
          if (text('미세먼지 검사결과') == '적합') '미세먼지 적합',
        ]);
      case 'safetyEdu':
        return _safetyChecked ? '소방·가스·전기 점검 완료' : null;
      case 'deductionSociety':
        return row['학교안전공제회 가입여부'] == 'Y' ? '학교안전공제회 가입' : null;
      case 'insurance':
        final joined = rows.where((row) => row['가입여부'] == 'Y').length;
        return joined > 0 ? '$joined종 가입' : null;
      default:
        return null;
    }
  }

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    ),
  );

  /// 직전 공시와 이번 공시의 연령별 원아 수를 나란히 보여준다.
  Widget _groupTable(BuildContext context, Map<String, dynamic> previous) {
    final muted = TextStyle(
      fontSize: 13,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    final earlier = {
      for (final row in _groups(previous)) row['label']: row['children'],
    };
    TableRow row(List<String> cells, TextStyle style) => TableRow(
      children: [
        for (final (index, cell) in cells.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Text(
              cell,
              style: style,
              textAlign: index == 0 ? TextAlign.start : TextAlign.end,
            ),
          ),
      ],
    );
    return Table(
      children: [
        row([
          '연령',
          _period('${previous['timing']}'),
          _period(institution.timing),
        ], muted),
        for (final group in _groups(_enrollment))
          if (group['children'] != 0 || (earlier[group['label']] ?? 0) != 0)
            row([
              '${group['label']}',
              '${earlier[group['label']] ?? '—'}',
              '${group['children'] ?? '—'}',
            ], const TextStyle(fontSize: 14)),
      ],
    );
  }

  Widget _source(BuildContext context) {
    final previous = _data['previous'] as Map<String, dynamic>?;
    return _panel(context, [
      _valueRow(context, '출처', institution.source, labelFlex: 2),
      if (previous != null && _groups(_enrollment).isNotEmpty) ...[
        Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant),
        const SizedBox(height: 14),
        const Text(
          '공시차수별 원아 수',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        _groupTable(context, previous),
        const SizedBox(height: 8),
      ],
    ]);
  }

  Widget _bar(BuildContext context, num? value, num? total, double height) =>
      LinearProgressIndicator(
        value: value == null || total == null || total <= 0
            ? 0
            : (value / total).clamp(0, 1).toDouble(),
        minHeight: height,
        borderRadius: BorderRadius.circular(6),
        color: brandYellow,
        backgroundColor: Theme.of(context).colorScheme.outlineVariant,
      );

  Widget _outlined(BuildContext context, Widget child) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }

  /// 정원 대비 현재 원아 수와 연령별 현황을 한 카드에 모은다.
  Widget _enrollmentCard(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = TextStyle(fontSize: 14, color: colors.onSurfaceVariant);
    final groups = _groups(_enrollment);
    final capacity = _enrollment?['capacity'] as int?;
    final current =
        groups.isEmpty || groups.any((row) => row['children'] == null)
        ? null
        : groups.fold<int>(0, (total, row) => total + (row['children'] as int));
    final ratio = current != null && capacity != null && capacity > 0
        ? (current * 100 / capacity).round()
        : null;
    return _outlined(
      context,
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('현재 원아', style: muted),
            const SizedBox(height: 2),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 6,
              children: [
                Text.rich(
                  TextSpan(
                    text: '${current ?? '—'}명',
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 30,
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                    children: [
                      TextSpan(
                        text: '  / 정원 ${capacity ?? '—'}명',
                        style: muted.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ),
                if (ratio != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: brandYellow.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      child: Text(
                        '충족률 $ratio%',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            ExcludeSemantics(child: _bar(context, current, capacity, 12)),
            const SizedBox(height: 18),
            for (final group in groups.where(
              (g) => g['children'] != 0 || g['classes'] != 0,
            )) ...[
              Divider(height: 1, color: colors.outlineVariant),
              _groupRow(context, group),
            ],
          ],
        ),
      ),
    );
  }

  Widget _groupRow(BuildContext context, Map<String, dynamic> group) {
    final colors = Theme.of(context).colorScheme;
    final children = group['children'] as int?;
    final capacity = group['capacity'] as int?;
    final muted = TextStyle(fontSize: 14, color: colors.onSurfaceVariant);
    final label = Text(
      '${group['label']}',
      style: const TextStyle(fontSize: 14),
    );
    final count = Text.rich(
      TextSpan(
        text: '${children ?? '—'}',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: colors.onSurface,
        ),
        children: [
          TextSpan(
            text: capacity == null || capacity == 0 ? '명' : ' / $capacity명',
            style: muted.copyWith(fontWeight: FontWeight.w400),
          ),
        ],
      ),
      textAlign: TextAlign.end,
    );
    final classes = Text(
      '${group['classes'] ?? '—'}학급',
      textAlign: TextAlign.end,
      style: muted.copyWith(fontSize: 13),
    );
    final bar = ExcludeSemantics(child: _bar(context, children, capacity, 9));
    final scaler = MediaQuery.textScalerOf(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        // 글자를 크게 쓰면 막대를 아래 줄로 내려 숫자가 잘리지 않게 한다.
        child: scaler.scale(14) > 18
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(spacing: 12, children: [label, count, classes]),
                  const SizedBox(height: 8),
                  bar,
                ],
              )
            : Row(
                children: [
                  SizedBox(width: scaler.scale(44), child: label),
                  const SizedBox(width: 10),
                  Expanded(child: bar),
                  const SizedBox(width: 8),
                  SizedBox(width: scaler.scale(78), child: count),
                  const SizedBox(width: 6),
                  SizedBox(width: scaler.scale(42), child: classes),
                ],
              ),
      ),
    );
  }

  Widget _valueRow(
    BuildContext context,
    String label,
    Object? value, {
    Widget? trailing,
    double vertical = 12,
    int labelFlex = 3,
  }) => Padding(
    padding: EdgeInsets.symmetric(vertical: vertical),
    child: Row(
      children: [
        Expanded(
          flex: labelFlex,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 5,
          // 버튼이 있어도 값의 시작 위치가 다른 행과 같도록 값 칸 안에 넣는다.
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _display(label, value),
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ],
    ),
  );

  Widget _basicSection(BuildContext context) {
    final divider = Divider(
      height: 1,
      color: Theme.of(context).colorScheme.outlineVariant,
    );
    final phone = _data['phone'] as String? ?? '';
    final more = _data['basic'] as Map? ?? const {};
    return _panel(context, [
      _valueRow(
        context,
        '주소',
        institution.fullAddress,
        vertical: 4,
        labelFlex: 2,
        trailing: TextButton(
          style: TextButton.styleFrom(
            minimumSize: const Size(44, 44),
            padding: const EdgeInsets.only(left: 8),
            alignment: Alignment.centerRight,
          ),
          onPressed: () async {
            await Clipboard.setData(
              ClipboardData(text: institution.fullAddress),
            );
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('주소를 복사했어요.')));
            }
          },
          child: const Text('복사'),
        ),
      ),
      divider,
      _valueRow(context, '설립 유형', institution.operator, labelFlex: 2),
      divider,
      _valueRow(context, '운영 시간', institution.hours, labelFlex: 2),
      if (phone.isNotEmpty) ...[
        divider,
        _valueRow(context, '전화번호', phone, labelFlex: 2),
      ],
      if (more.isNotEmpty) ...[
        divider,
        ExpansionTile(
          key: const PageStorageKey('basic-more'),
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: EdgeInsets.zero,
          title: const Text(
            '설립일·교육청 등 더보기',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          children: [
            for (final entry in more.entries)
              _valueRow(
                context,
                '${entry.key}',
                entry.value,
                vertical: 8,
                labelFlex: 2,
              ),
          ],
        ),
      ],
    ]);
  }

  Widget _panel(BuildContext context, List<Widget> children) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _disclosures(BuildContext context, Map<String, String> items) {
    final hasData = items.keys.any(
      (key) =>
          _rows(key).isNotEmpty ||
          key == 'schoolBus' && institution.transport.isNotEmpty,
    );
    final colors = Theme.of(context).colorScheme;
    return _panel(context, [
      if (hasData)
        for (final (index, item) in items.entries.indexed) ...[
          if (index > 0) Divider(height: 1, color: colors.outlineVariant),
          _disclosure(context, item.key, item.value),
        ]
      else
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 14),
          child: Text('공시 자료가 없어요.', style: TextStyle(fontSize: 14)),
        ),
    ]);
  }

  Widget _disclosure(BuildContext context, String key, String title) {
    final rows = _rows(key);
    return ExpansionTile(
      key: PageStorageKey(key),
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: EdgeInsets.zero,
      title: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          if (_summary(key) case final summary?)
            Text(
              summary,
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
      children: [
        if (rows.isEmpty) _valueRow(context, '공시 자료', null),
        for (final (index, row) in rows.indexed) ...[
          if (index > 0) const Divider(),
          for (final entry in row.entries)
            _valueRow(context, entry.key, entry.value, vertical: 6),
        ],
        const SizedBox(height: 8),
      ],
    );
  }

  Widget _groupLabel(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.only(top: 4, bottom: 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w700,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    Widget section(String title, List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_heading(context, title), ...children],
    );
    return _SectionScroll(
      storageKey: 'institution-info-${institution.id}',
      sections: {
        if (_enrollment != null)
          '원아 현황': section('원아·학급 현황', [
            Text('${_period(institution.timing)} 공시 기준', style: small),
            const SizedBox(height: 16),
            _enrollmentCard(context),
          ]),
        '기본정보': section('기본정보', [_basicSection(context)]),
        '교육·운영': section('교육·운영', [_disclosures(context, _education)]),
        '시설·환경': section('시설·환경', [
          _groupLabel(context, '시설·생활'),
          _disclosures(context, _living),
          const SizedBox(height: 12),
          _groupLabel(context, '보건·안전'),
          _disclosures(context, _safety),
        ]),
      },
      footer: institution.isExample
          ? null
          : section('공시정보', [_source(context)]),
    );
  }
}

/// 섹션을 쭉 이어 보여주고, 위에 고정된 버튼으로 각 섹션에 바로 이동한다.
class _SectionScroll extends StatefulWidget {
  const _SectionScroll({
    required this.storageKey,
    required this.sections,
    this.footer,
  });

  final String storageKey;

  /// 바로가기 이름 → 섹션 내용.
  final Map<String, Widget> sections;

  /// 바로가기 없이 맨 아래에 두는 내용.
  final Widget? footer;

  @override
  State<_SectionScroll> createState() => _SectionScrollState();
}

class _SectionScrollState extends State<_SectionScroll> {
  final _controller = ScrollController();
  final _keys = <String, GlobalKey>{};
  late String _active = widget.sections.keys.first;
  bool _jumping = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_track);
    // 다른 탭에 다녀오면 스크롤 위치가 복원되므로 표시도 맞춘다.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _track();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _track() {
    if (_jumping || !_controller.hasClients) return;
    final position = _controller.position;
    final names = widget.sections.keys;
    var active = names.first;
    if (position.maxScrollExtent > 0 &&
        position.pixels >= position.maxScrollExtent) {
      active = names.last;
    } else {
      for (final name in names) {
        final box = _keys[name]?.currentContext?.findRenderObject();
        if (box == null) continue;
        final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0);
        if (top.offset <= position.pixels + 40) active = name;
      }
    }
    if (active != _active) setState(() => _active = active);
  }

  Future<void> _goTo(String name) async {
    final box = _keys[name]?.currentContext?.findRenderObject();
    if (box == null) return;
    setState(() => _active = name);
    _jumping = true;
    // Scrollable.ensureVisible은 바깥 탭 화면까지 가로로 밀 수 있어 쓰지 않는다.
    await _controller.position.ensureVisible(
      box,
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
    // 이동 중에 다른 버튼을 눌렀으면 마지막 이동이 끝날 때 푼다.
    if (_active == name) _jumping = false;
  }

  Widget _shortcut(BuildContext context, String name) {
    final colors = Theme.of(context).colorScheme;
    final selected = name == _active;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? brandYellow : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _goTo(name),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Center(
                child: Text(
                  name,
                  key: ValueKey('shortcut-$name'),
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      LayoutBuilder(
        // 버튼이 화면보다 넓어지면(큰 글자) 가로로 밀어 볼 수 있다.
        builder: (context, constraints) => SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth - 40),
            child: IntrinsicWidth(
              child: Row(
                children: [
                  for (final (index, name) in widget.sections.keys.indexed) ...[
                    if (index > 0) const SizedBox(width: 6),
                    Expanded(child: _shortcut(context, name)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
      Expanded(
        child: SingleChildScrollView(
          key: PageStorageKey(widget.storageKey),
          controller: _controller,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final MapEntry(:key, :value) in widget.sections.entries)
                Padding(
                  key: _keys.putIfAbsent(key, GlobalKey.new),
                  padding: const EdgeInsets.only(bottom: 16),
                  child: value,
                ),
              ?widget.footer,
            ],
          ),
        ),
      ),
    ],
  );
}
