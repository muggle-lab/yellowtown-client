import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'catalog.dart';

class InstitutionInfo extends StatelessWidget {
  const InstitutionInfo({
    super.key,
    required this.institution,
    required this.tab,
  });

  final Institution institution;
  final int tab;

  static const _education = {
    'teachersInfo': '직위·자격별 교직원',
    'yearOfWork': '교원 근속연수',
    'lessonDay': '수업일수',
    'afterSchoolPresent': '방과후과정',
  };

  static const _facilities = {
    'building': '건물 현황',
    'classArea': '교실 면적',
    'schoolBus': '통학차량',
    'schoolMeal': '급식 운영',
    'environmentHygiene': '환경위생',
    'safetyEdu': '안전점검',
    'safetyInstruct': '안전교육',
    'deductionSociety': '공제회 가입',
    'insurance': '보험 가입',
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

  Widget _fact(String label, Object? value, {Widget? trailing}) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: Text(value == null || value == '' ? '자료 없음' : '$value'),
    trailing: trailing,
  );

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    ),
  );

  Widget _groupTable({Map<String, dynamic>? previous}) {
    final groups = _groups(_enrollment);
    if (groups.isEmpty) return const Text('공시 자료가 없어요.');
    final earlier = {
      for (final row in _groups(previous)) row['label']: row['children'],
    };
    return SingleChildScrollView(
      key: const PageStorageKey('group-table-scroll'),
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 14,
        horizontalMargin: 8,
        columns: [
          const DataColumn(label: Text('연령')),
          if (previous != null)
            DataColumn(label: Text(_period(previous['timing'] as String))),
          DataColumn(
            label: Text(
              previous == null ? '원아 수' : _period(institution.timing),
            ),
          ),
          if (previous == null) ...[
            const DataColumn(label: Text('학급 수')),
            const DataColumn(label: Text('정원')),
          ],
        ],
        rows: [
          for (final group in groups)
            DataRow(
              cells: [
                DataCell(Text(group['label'] as String)),
                if (previous != null)
                  DataCell(Text('${earlier[group['label']] ?? '—'}')),
                DataCell(Text('${group['children'] ?? '—'}')),
                if (previous == null) ...[
                  DataCell(Text('${group['classes'] ?? '—'}')),
                  DataCell(Text('${group['capacity'] ?? '—'}')),
                ],
              ],
            ),
        ],
      ),
    );
  }

  Widget _panel(
    BuildContext context,
    List<Widget> rows, {
    bool outlined = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: outlined ? colors.surface : colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: outlined
            ? BorderSide(color: colors.outlineVariant)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, row) in rows.indexed) ...[
              if (index > 0) Divider(height: 1, color: colors.outlineVariant),
              row,
            ],
          ],
        ),
      ),
    );
  }

  Widget _section(String key, String title) {
    final rows = _rows(key);
    return ExpansionTile(
      key: PageStorageKey(key),
      tilePadding: EdgeInsets.zero,
      title: Text(title),
      children: [
        if (rows.isEmpty) _fact('공시 자료', null),
        for (final (index, row) in rows.indexed) ...[
          if (index > 0) const Divider(),
          for (final entry in row.entries)
            _fact(
              entry.key,
              entry.key == '공시차수' ? _period('${entry.value}') : entry.value,
            ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = _groups(_enrollment);
    final capacity = _enrollment?['capacity'] as int?;
    final current =
        groups.isEmpty || groups.any((row) => row['children'] == null)
        ? null
        : groups.fold<int>(0, (total, row) => total + (row['children'] as int));
    final ratio = current != null && capacity != null && capacity > 0
        ? (current * 100 / capacity).round()
        : null;
    final bus = _rows('schoolBus').firstOrNull?['차량운영여부'];
    final afterSchool = _rows('afterSchoolPresent').firstOrNull;
    final previous = _data['previous'] as Map<String, dynamic>?;
    return ListView(
      key: PageStorageKey('institution-info-${institution.id}-$tab'),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
      children: switch (tab) {
        0 => [
          if (_enrollment != null) ...[
            _heading(context, '원아 현황'),
            Text(
              '${_period(institution.timing)} 공시',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              color: Theme.of(context).colorScheme.surfaceContainerLow,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    for (final metric in [('현원', current), ('정원', capacity)])
                      Column(
                        children: [
                          Text(metric.$1),
                          Text(
                            '${metric.$2 ?? '—'}명',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    if (ratio != null)
                      SizedBox.square(
                        dimension: 74,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            CircularProgressIndicator(
                              value: (ratio / 100).clamp(0, 1),
                              color: brandYellow,
                              backgroundColor: Theme.of(context).dividerColor,
                              semanticsLabel: '충족률',
                            ),
                            Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '충족률',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelSmall,
                                  ),
                                  Text(
                                    '$ratio%',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w800),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            _heading(context, '연령별 원아 수'),
            _panel(context, [
              for (final group in groups.where(
                (g) => g['children'] != 0 || g['classes'] != 0,
              ))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      SizedBox(width: 60, child: Text(group['label'])),
                      Expanded(
                        child: LinearProgressIndicator(
                          value: current == null || current == 0
                              ? 0
                              : (group['children'] ?? 0) / current,
                          minHeight: 9,
                          borderRadius: BorderRadius.circular(6),
                          color: brandYellow,
                        ),
                      ),
                      SizedBox(
                        width: 54,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              '${group['children'] ?? '—'}명',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (current != null &&
                                current > 0 &&
                                group['children'] != null)
                              Text(
                                '(${(group['children'] * 100 / current).round()}%)',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ], outlined: true),
          ] else ...[
            _fact('운영 시간', institution.hours),
            if (institution.transport.isNotEmpty || bus != null)
              _fact(
                '통학차량',
                bus == 'Y'
                    ? '운영'
                    : (bus == 'N' ? '미운영' : institution.transport),
              ),
            if (afterSchool != null) _fact('방과후과정 운영 시간', afterSchool['운영시간']),
          ],
          if (!institution.isExample)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '출처 유치원알리미',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
        1 => [
          _fact(
            '주소',
            institution.fullAddress,
            trailing: TextButton(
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
          _fact('설립 유형', institution.operator),
          _fact('운영 시간', institution.hours),
          if (_data['phone'] case final String phone when phone.isNotEmpty)
            _fact('전화번호', phone),
          for (final entry in (_data['basic'] as Map? ?? const {}).entries)
            _fact('${entry.key}', entry.value),
        ],
        2 => [
          _heading(context, '학급·교직원'),
          _panel(context, [
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              key: const PageStorageKey('age-groups'),
              title: const Text('연령별 학급 편성'),
              children: [_groupTable()],
            ),
            for (final item in _education.entries.take(2))
              _section(item.key, item.value),
          ]),
          _heading(context, '교육과정'),
          _panel(context, [
            for (final item in _education.entries.skip(2))
              _section(item.key, item.value),
          ]),
        ],
        3 => [
          _heading(context, '시설·생활'),
          _panel(context, [
            for (final item in _facilities.entries.take(4))
              _section(item.key, item.value),
          ]),
          _heading(context, '보건·안전'),
          _panel(context, [
            for (final item in _facilities.entries.skip(4))
              _section(item.key, item.value),
          ]),
        ],
        _ => [
          if (institution.isExample)
            const Text('예시 기관의 공시 자료는 없어요.')
          else ...[
            _fact('출처', institution.source),
            if (previous != null) ...[
              _heading(context, '공시차수별 원아 수'),
              _groupTable(previous: previous),
            ],
          ],
        ],
      },
    );
  }
}
