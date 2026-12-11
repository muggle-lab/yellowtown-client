import 'favorites.dart';
import 'recruitment_dates.dart';
import 'empty_reviews.dart';
import 'town_loading_indicator.dart';
import 'review_tile.dart';
import 'package:flutter/material.dart';

import 'catalog.dart';
import 'shared_reviews.dart';
import 'review_editor.dart';
import 'institution_info.dart';
import 'package:url_launcher/url_launcher.dart';

class InstitutionSheet extends StatefulWidget {
  const InstitutionSheet({
    super.key,
    required this.institution,
    required this.store,
    required this.catalog,
    this.openReviews = false,
  });

  final Institution institution;
  final bool openReviews;
  final ReviewStore store;
  final List<Institution> catalog;

  @override
  State<InstitutionSheet> createState() => _InstitutionSheetState();
}

String? _regionLabel(Institution institution) {
  final parts = [
    if (institution.region.isNotEmpty) institution.region,
    if (institution.isExample) '예시 기관',
  ];
  return parts.isEmpty ? null : parts.join(' · ');
}

class _InstitutionSheetState extends State<InstitutionSheet>
    with WidgetsBindingObserver, SeoulDateObserver<InstitutionSheet> {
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
    _reviews = trackLoading(_readReviews);
    // The review tab may be opened after the read has already failed.
    _reviews.ignore();
  }

  void _reload() => setState(_load);

  Future<void> _write() async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => ReviewEditor(
          institution: widget.institution,
          save: (body, rating) async {
            await widget.store.add(widget.institution.id, body, rating: rating);
          },
        ),
      ),
    );
    if (saved == true && mounted) {
      setState(() {
        _registered = true;
        _load();
      });
    }
  }

  Widget _reviewPanel(Institution institution, ColorScheme colors) {
    return _shared
        ? SharedReviews(institution: institution)
        : FutureBuilder<List<Review>?>(
            future: _reviews,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox.shrink();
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
              if (reviews.isEmpty) return EmptyReviews(onWrite: _write);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                      children: [
                        if (_registered)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.all(10),
                                child: Row(
                                  children: [
                                    Icon(Icons.check_rounded, size: 18),
                                    SizedBox(width: 7),
                                    Expanded(child: Text('후기 등록 완료')),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        for (final review in reviews)
                          ReviewTile(review: review),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: FilledButton.icon(
                      onPressed: _write,
                      icon: const Icon(Icons.edit_outlined, size: 19),
                      label: const Text('후기 작성하기'),
                    ),
                  ),
                ],
              );
            },
          );
  }

  Future<void> _call(BuildContext context, String phone) async {
    final opened = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(phone)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final institution = widget.institution;
    final phone = (institution.disclosure['phone'] as String? ?? '').trim();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final actionStyle = OutlinedButton.styleFrom(
      foregroundColor: colors.onSurface,
      backgroundColor: colors.surface,
      side: BorderSide(color: colors.outlineVariant),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      minimumSize: const Size(70, 36),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      textStyle: theme.textTheme.labelLarge?.copyWith(
        fontWeight: FontWeight.w700,
      ),
    );
    return FractionallySizedBox(
      heightFactor: 1,
      child: SafeArea(
        top: false,
        child: DefaultTabController(
          length: 6,
          initialIndex: widget.openReviews ? 1 : 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
                          if (_regionLabel(institution)
                              case final label?) ...[
                            const SizedBox(height: 5),
                            Text(
                              label,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (institution.type == InstitutionType.kindergarten)
                      FavoriteButton(institution, detail: true),
                  ],
                ),
              ),
              if (institution.showRecruitmentLabel)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: OutlinedButton(
                    style: actionStyle.copyWith(
                      minimumSize: const WidgetStatePropertyAll(
                        Size.fromHeight(48),
                      ),
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 16),
                      ),
                      side: const WidgetStatePropertyAll(
                        BorderSide(color: brandYellow),
                      ),
                    ),
                    onPressed: phone.isEmpty
                        ? null
                        : () {
                            if (institution.showRecruitmentLabel) {
                              _call(context, phone);
                            }
                          },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('추가모집 전화 문의'),
                                const SizedBox(height: 4),
                                Text(
                                  phone.isEmpty
                                      ? '등록된 전화번호가 없어요.'
                                      : '남은 자리와 접수 방법을 유치원에 문의하세요.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.phone_outlined),
                        ],
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    if (phone.isNotEmpty) ...[
                      OutlinedButton.icon(
                        style: actionStyle,
                        icon: const Icon(Icons.phone_outlined, size: 18),
                        onPressed: () => _call(context, phone),
                        label: const Text('전화'),
                      ),
                      if (institution.position != null)
                        const SizedBox(width: 8),
                    ],
                    if (institution.position != null)
                      OutlinedButton.icon(
                        style: actionStyle,
                        icon: const Icon(Icons.location_on_outlined, size: 18),
                        onPressed: () => Navigator.pop(context, true),
                        label: const Text('지도'),
                      ),
                  ],
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  labelPadding: EdgeInsets.symmetric(horizontal: 9),
                  dividerHeight: 0,
                  indicator: UnderlineTabIndicator(
                    borderSide: BorderSide(color: brandYellow, width: 3),
                    borderRadius: BorderRadius.all(Radius.circular(1.5)),
                  ),
                  tabs: [
                    Tab(text: '한눈에 보기'),
                    Tab(text: '학부모 후기'),
                    Tab(text: '기본정보'),
                    Tab(text: '교육·운영'),
                    Tab(text: '시설·환경'),
                    Tab(text: '공시정보'),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    InstitutionInfo(institution: institution, tab: 0),
                    _reviewPanel(institution, colors),
                    for (var tab = 1; tab < 5; tab++)
                      InstitutionInfo(institution: institution, tab: tab),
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
