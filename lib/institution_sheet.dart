import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'catalog.dart';
import 'shared_reviews.dart';
import 'institution_badge.dart';

class InstitutionSheet extends StatefulWidget {
  const InstitutionSheet({
    super.key,
    required this.institution,
    required this.store,
    required this.catalog,
  });

  final Institution institution;
  final ReviewStore store;
  final List<Institution> catalog;

  @override
  State<InstitutionSheet> createState() => _InstitutionSheetState();
}

class _InstitutionSheetState extends State<InstitutionSheet> {
  late Future<List<Review>?> _reviews;
  bool _registered = false;

  @override
  void initState() {
    super.initState();
    if (!_shared) _load();
  }

  bool get _shared =>
      widget.store is DeviceReviewStore && !widget.institution.isExample;

  Future<List<Review>?> _readReviews() async {
    final own = await widget.store.read(widget.institution.id);
    if (own.isEmpty) {
      final otherInstitutions = await Future.wait([
        for (final institution in widget.catalog)
          if (institution.id != widget.institution.id)
            widget.store.read(institution.id),
      ]);
      if (!otherInstitutions.any((reviews) => reviews.isNotEmpty)) return null;
    }
    return [...own, ...?sampleReviews[widget.institution.id]];
  }

  void _load() {
    _reviews = _readReviews();
    // The review tab may be opened after the read has already failed.
    _reviews.ignore();
  }

  void _reload() => setState(_load);

  Future<void> _write() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) =>
            ReviewEditor(institution: widget.institution, store: widget.store),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _registered = true;
        _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final institution = widget.institution;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return FractionallySizedBox(
      heightFactor: .79,
      child: SafeArea(
        top: false,
        child: DefaultTabController(
          length: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InstitutionBadge(institution.type, size: 42),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            institution.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${institution.type.label} · ${institution.isExample ? '예시 기관' : '공공데이터'}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '기관 상세 닫기',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              TabBar(
                labelColor: colors.onSurface,
                labelStyle: const TextStyle(fontWeight: FontWeight.w800),
                indicatorColor: colors.onSurface,
                indicatorSize: TabBarIndicatorSize.tab,
                indicatorPadding: const EdgeInsets.symmetric(horizontal: 12),
                tabs: const [
                  Tab(text: '기관 정보'),
                  Tab(text: '학부모 후기'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                      children: [
                        _InstitutionFact(
                          icon: Icons.place_outlined,
                          label: '주소',
                          value: institution.fullAddress,
                          action: IconButton(
                            tooltip: '주소 복사',
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: institution.fullAddress),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('주소를 복사했어요.')),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 18),
                          ),
                        ),
                        const Divider(height: 1),
                        _InstitutionFact(
                          icon: Icons.apartment_rounded,
                          label: '설립 유형',
                          value: institution.operator,
                        ),
                        if (institution.isExample ||
                            institution.hours.isNotEmpty)
                          _InstitutionFact(
                            icon: Icons.schedule_rounded,
                            label: '운영 시간',
                            value: institution.hours,
                          ),
                        if (institution.transport.isNotEmpty)
                          _InstitutionFact(
                            icon: Icons.directions_bus_outlined,
                            label: '통학차량',
                            value: institution.transport,
                          ),
                        if (!institution.isExample) ...[
                          const Divider(height: 1),
                          _InstitutionFact(
                            icon: Icons.source_outlined,
                            label: '출처',
                            value: institution.source,
                          ),
                        ],
                      ],
                    ),
                    if (_shared)
                      SharedReviews(
                        code: institution.id.substring('kindergarten:'.length),
                      )
                    else
                      FutureBuilder<List<Review>?>(
                        future: _reviews,
                        builder: (context, snapshot) {
                          if (snapshot.connectionState !=
                              ConnectionState.done) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          if (snapshot.hasError) {
                            return Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('후기를 불러오지 못했어요.'),
                                  TextButton(
                                    onPressed: _reload,
                                    child: const Text('다시 불러오기'),
                                  ),
                                ],
                              ),
                            );
                          }
                          final reviews = snapshot.data;
                          if (reviews == null) {
                            return _LockedReviews(
                              onWrite: _write,
                              isExample: institution.isExample,
                            );
                          }
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: ListView(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    16,
                                    20,
                                    8,
                                  ),
                                  children: [
                                    if (_registered)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 12,
                                        ),
                                        child: DecoratedBox(
                                          decoration: BoxDecoration(
                                            color: colors.surfaceContainerLow,
                                            borderRadius: BorderRadius.circular(
                                              10,
                                            ),
                                          ),
                                          child: const Padding(
                                            padding: EdgeInsets.all(10),
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons.check_rounded,
                                                  size: 18,
                                                ),
                                                SizedBox(width: 7),
                                                Expanded(
                                                  child: Text('후기 등록 완료'),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    Text(
                                      '학부모 후기 ${reviews.length}',
                                      style: theme.textTheme.titleLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w800,
                                          ),
                                    ),
                                    const SizedBox(height: 12),
                                    const Divider(height: 1),
                                    if (reviews.isEmpty)
                                      const Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 30,
                                        ),
                                        child: Center(
                                          child: Text('아직 등록된 후기가 없어요.'),
                                        ),
                                      ),
                                    for (final review in reviews)
                                      _ReviewTile(review: review),
                                  ],
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  8,
                                  16,
                                  12,
                                ),
                                child: FilledButton.icon(
                                  onPressed: _write,
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 19,
                                  ),
                                  label: const Text('후기 작성하기'),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LockedReviews extends StatelessWidget {
  const _LockedReviews({required this.onWrite, required this.isExample});

  final bool isExample;

  final VoidCallback onWrite;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircleAvatar(
              radius: 28,
              backgroundColor: colors.surfaceContainerLow,
              foregroundColor: colors.onSurfaceVariant,
              child: const Icon(Icons.lock_outline_rounded, size: 27),
            ),
            const SizedBox(height: 16),
            Text(
              '첫 후기를 남겨주세요',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              isExample
                  ? '후기 1건을 등록하면 다른 보호자의 후기를 읽을 수 있어요.'
                  : '작성한 후기는 이 기기에 유치원별로 저장돼요.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(160, 48),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
              onPressed: onWrite,
              child: const Text('후기 작성하기'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstitutionFact extends StatelessWidget {
  const _InstitutionFact({
    required this.icon,
    required this.label,
    required this.value,
    this.action,
  });

  final IconData icon;
  final String label;
  final String value;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      minLeadingWidth: 24,
      leading: Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
      title: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      subtitle: Text(
        value.isEmpty ? '자료 없음' : value,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      trailing: action,
    );
  }
}

class _ReviewTile extends StatelessWidget {
  const _ReviewTile({required this.review});

  final Review review;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final date = review.date.toLocal();
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: colors.surfaceContainerHighest,
                foregroundColor: colors.onSurfaceVariant,
                child: const Icon(Icons.person_outline_rounded, size: 19),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    review.author,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    '${date.year}.$month.$day',
                    style: TextStyle(
                      color: colors.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(review.body, style: const TextStyle(fontSize: 15, height: 1.55)),
          const SizedBox(height: 12),
          const Divider(height: 1),
        ],
      ),
    );
  }
}

class ReviewEditor extends StatefulWidget {
  const ReviewEditor({
    super.key,
    required this.institution,
    required this.store,
  });

  final Institution institution;
  final ReviewStore store;

  @override
  State<ReviewEditor> createState() => _ReviewEditorState();
}

class _ReviewEditorState extends State<ReviewEditor> {
  final _body = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || _body.text.trim().isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.store.add(widget.institution.id, _body.text);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '후기를 저장하지 못했어요. 다시 등록해 주세요.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: theme.colorScheme.surface,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: false,
          title: const Text(
            '후기 작성',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: '후기 작성 닫기',
              onPressed: _saving ? null : () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 10, bottom: 8),
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: ListTile(
                        leading: InstitutionBadge(
                          widget.institution.type,
                          size: 36,
                        ),
                        title: Text(
                          widget.institution.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(widget.institution.type.label),
                      ),
                    ),
                    const SizedBox(height: 24),
                    const Text(
                      '후기 내용',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('review-body'),
                      controller: _body,
                      readOnly: _saving,
                      minLines: MediaQuery.viewInsetsOf(context).bottom > 0
                          ? 3
                          : 7,
                      maxLines: 10,
                      keyboardType: TextInputType.multiline,
                      maxLength: 1000,
                      onChanged: (_) => setState(() => _error = null),
                      decoration: InputDecoration(
                        hintText: '기관에서의 경험을 들려주세요.',
                        filled: true,
                        fillColor: theme.colorScheme.surfaceContainerLow,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        errorText: _error,
                        errorMaxLines: 2,
                        alignLabelWithHint: true,
                      ),
                    ),
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 7),
                        const Expanded(child: Text('아이와 선생님의 실명은 빼주세요.')),
                      ],
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: _saving || _body.text.trim().isEmpty
                    ? null
                    : _submit,
                child: Text(_saving ? '저장 중…' : '후기 등록'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
