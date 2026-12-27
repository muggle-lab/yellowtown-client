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

const _tabStyle = TextStyle(
  fontFamily: 'WantedSans',
  fontSize: 15,
  fontWeight: FontWeight.w700,
);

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
  late Future<List<Review>> _reviews;
  bool _registered = false;

  @override
  void initState() {
    super.initState();
    if (!_shared) _load();
  }

  bool get _shared =>
      widget.store is DeviceReviewStore && !widget.institution.isExample;

  Future<List<Review>> _readReviews() async {
    final own = await widget.store.read(widget.institution.id);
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
        : FutureBuilder<List<Review>>(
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
              final reviews = snapshot.requireData;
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
          length: 2,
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
                          if (_regionLabel(institution) case final label?) ...[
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Material(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: TabBar(
                      dividerHeight: 0,
                      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
                      labelColor: colors.onSurface,
                      unselectedLabelColor: colors.onSurfaceVariant,
                      labelStyle: _tabStyle,
                      unselectedLabelStyle: _tabStyle,
                      splashBorderRadius: BorderRadius.circular(9),
                      indicatorSize: TabBarIndicatorSize.tab,
                      indicator: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(9),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x29232e3d),
                            offset: Offset(0, 1),
                            blurRadius: 3,
                          ),
                        ],
                      ),
                      tabs: const [
                        Tab(height: 44, text: '한눈에 보기'),
                        Tab(height: 44, text: '학부모 후기'),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    InstitutionInfo(institution: institution),
                    _reviewPanel(institution, colors),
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
