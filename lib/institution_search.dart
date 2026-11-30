import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog.dart';
import 'institution_badge.dart';

class InstitutionSearch extends StatefulWidget {
  const InstitutionSearch({
    super.key,
    required this.institutions,
    required this.region,
  });

  final List<Institution> institutions;
  final String region;

  @override
  State<InstitutionSearch> createState() => _InstitutionSearchState();
}

class _InstitutionSearchState extends State<InstitutionSearch> {
  static const _historyKey = 'institution-search-history.v1';

  final _search = TextEditingController();
  late final Future<SharedPreferences> _preferences;
  List<String> _recent = [];

  @override
  void initState() {
    super.initState();
    _preferences = SharedPreferences.getInstance();
    _loadHistory();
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
        ..._recent.where((value) => _normalize(value) != _normalize(entry)),
      ].take(10).toList(),
    );
  }

  void _useQuery(String text) {
    setState(() {
      _search.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    });
  }

  String _normalize(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'\s+'), '');

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final query = _normalize(_search.text);
    final results = [
      for (final institution in widget.institutions)
        if (_normalize(widget.region).contains(query) ||
            _normalize(
              '${institution.name} ${institution.fullAddress} ${institution.type.label}',
            ).contains(query))
          institution,
    ];
    final dark = theme.brightness == Brightness.dark;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: colors.surface,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                child: TextField(
                  key: const Key('institution-search'),
                  controller: _search,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _remember,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: colors.surfaceContainerHigh,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    hintText: '기관 이름이나 주소 검색',
                    prefixIcon: IconButton(
                      tooltip: '지도로 돌아가기',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 19,
                      ),
                    ),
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
              Expanded(
                child: query.isEmpty
                    ? ListView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                          if (_recent.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 14),
                              child: Text(
                                '최근 검색어가 없어요.',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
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
                                icon: const Icon(Icons.close_rounded, size: 18),
                              ),
                            ),
                        ],
                      )
                    : results.isEmpty
                    ? const Center(child: Text('검색 결과가 없어요.'))
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: results.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final institution = results[index];
                          return ListTile(
                            key: ValueKey('result-${institution.id}'),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 6,
                            ),
                            leading: InstitutionBadge(
                              institution.type,
                              size: 36,
                            ),
                            title: Text(
                              institution.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              '${institution.fullAddress}\n${institution.type.label}',
                            ),
                            trailing: const Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                            ),
                            onTap: () {
                              _remember(_search.text);
                              Navigator.pop(context, institution);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
