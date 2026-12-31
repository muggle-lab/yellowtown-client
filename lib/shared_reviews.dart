import 'kindergarten_review_summary.dart';
import 'review_ai_summary.dart' show ParentReviewsTitle;
import 'app_sheet.dart';
import 'locked_reviews.dart';
import 'profile_name.dart';
import 'external_reviews.dart';
import 'empty_reviews.dart';

import 'package:flutter/material.dart';
import 'login_screen.dart';
import 'review_skeleton.dart';
import 'review_tile.dart';
import 'town_loading_indicator.dart' show withoutLoadingOverlay;
import 'review_editor.dart';
import 'catalog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get _client => Supabase.instance.client;

class SharedReviews extends StatefulWidget {
  const SharedReviews({super.key, required this.institution});
  final Institution institution;
  String get code => institution.id.substring('kindergarten:'.length);
  @override
  State<SharedReviews> createState() => _SharedReviewsState();
}

class _SharedReviewsState extends State<SharedReviews>
    with AutomaticKeepAliveClientMixin {
  // 빈 화면과 목록 화면이 바뀌어도 AI 요약과 연관 후기를 다시 불러오지 않는다.
  final _summaryKey = GlobalKey();
  final _relatedKey = GlobalKey();
  List<dynamic>? rows;
  bool busy = false;
  String? error;
  @override
  bool get wantKeepAlive => true;
  @override
  void initState() {
    super.initState();
    if (_client.auth.currentSession != null) run(load);
  }

  // 스켈레톤이 보이는 동안에는 가운데 로딩 표시를 겹쳐 띄우지 않는다.
  Future<void> load() => rows == null ? withoutLoadingOverlay(_load) : _load();

  Future<void> _load() async {
    if (await _client.rpc('can_read_reviews') != true) {
      rows = null;
      return;
    }
    final items = await _client
        .from('visible_reviews')
        .select('id,body,author_id,created_at,nickname,rating')
        .eq('kindergarten_code', widget.code)
        .order('created_at', ascending: false);
    rows = items;
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (_) {
      error = '요청을 완료하지 못했어요. 계정 정보와 연결 상태를 확인해 주세요.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> writeReview([Map<String, dynamic>? existing]) => run(() async {
    if (_client.auth.currentSession == null) {
      await Navigator.of(
        context,
      ).push<void>(MaterialPageRoute(builder: (_) => const LoginScreen()));
      if (!mounted || _client.auth.currentSession == null) return;
    }
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReviewEditor(
          institution: widget.institution,
          maxLength: 4000,
          initialBody: existing?['body'],
          initialRating: existing?['rating'],
          save: (body, rating) async {
            if (existing != null) {
              await _client
                  .from('reviews')
                  .update({
                    'body': body,
                    if (rating != existing['rating']) 'rating': rating,
                  })
                  .eq('id', existing['id'])
                  .eq('kindergarten_code', widget.code)
                  .select('id')
                  .single();
              return;
            }
            await _client.from('reviews').insert({
              'kindergarten_code': widget.code,
              'body': body,
              'nickname': reviewAuthorName(
                profileName(_client.auth.currentUser?.userMetadata),
              ),
              'rating': rating,
            });
          },
        ),
      ),
    );
    if (mounted && _client.auth.currentSession != null) await load();
  });

  Future<bool?> showReviewConfirmation({
    required String title,
    required String message,
    required String action,
    required Color background,
    required Color foreground,
    String cancelLabel = '취소',
  }) {
    return showAppSheet<bool>(
      context: context,
      builder: (ctx) {
        final theme = Theme.of(ctx);
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: theme.textTheme.titleLarge),
                const SizedBox(height: 8),
                Text(message),
                const SizedBox(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFF0F1F3),
                          foregroundColor: theme.colorScheme.onSurface,
                          side: BorderSide.none,
                        ),
                        onPressed: () => Navigator.pop(ctx, false),
                        child: Text(cancelLabel),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: background,
                          foregroundColor: foreground,
                        ),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: Text(action),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> blockAuthor(Map<String, dynamic> row) async {
    final confirmed = await showReviewConfirmation(
      title: '이 작성자를 차단할까요?',
      message: '이 작성자가 남긴 후기와 앞으로 작성할 후기가 내 목록에서 숨겨져요.',
      action: '차단하기',
      background: brandYellow,
      foreground: onBrandYellow,
    );
    if (confirmed != true || !mounted) return;
    await run(() async {
      try {
        await _client.from('user_blocks').insert({
          'blocked_id': row['author_id'],
          'nickname': row['nickname'] ?? '익명 보호자',
        });
      } on PostgrestException catch (e) {
        if (e.code != '23505') rethrow;
      }
      rows?.removeWhere((review) => review['author_id'] == row['author_id']);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('작성자를 차단했어요. 계정 관리에서 해제할 수 있어요.')),
        );
      }
    });
  }

  Future<void> deleteReview(String id) async {
    final confirmed = await showReviewConfirmation(
      title: '후기를 삭제할까요?',
      message: '삭제한 후기는 복구할 수 없어요.',
      action: '삭제',
      cancelLabel: '괜찮아요',
      background: brandYellow,
      foreground: onBrandYellow,
    );
    if (confirmed != true || !mounted) return;
    await run(() async {
      await _client
          .from('reviews')
          .delete()
          .eq('id', id)
          .eq('kindergarten_code', widget.code)
          .select('id')
          .single();
      await load();
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final user = _client.auth.currentUser;
    final loading = busy && rows == null && user != null;
    if (user != null && rows?.isEmpty == true && error == null) {
      return EmptyReviews(
        onWrite: writeReview,
        school: widget.institution,
        summaryKey: _summaryKey,
        relatedKey: _relatedKey,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              KindergartenReviewSummary(widget.code, key: _summaryKey),
              const ParentReviewsTitle(),
              if (loading)
                const ParentReviewsSkeleton()
              else if ((user == null || rows == null) && error == null)
                const Padding(
                  padding: EdgeInsets.only(top: 16, bottom: 24),
                  child: LockedReviews(),
                ),
              if (user != null)
                for (final row in rows ?? [])
                  ReviewTile(
                    isMine: row['author_id'] == user.id,
                    profileUser: row['author_id'] == user.id
                        ? _client.auth.currentUser
                        : null,
                    showDivider: row != rows!.last,
                    review: Review(
                      row['body'],
                      DateTime.parse(row['created_at']),
                      author: row['nickname'] as String? ?? '익명 보호자',
                      rating: row['rating'],
                    ),
                    menu: PopupMenuButton<String>(
                      enabled: !busy,
                      icon: const Icon(Icons.more_horiz),
                      tooltip: '후기 더보기',
                      onSelected: (action) async {
                        switch (action) {
                          case '수정':
                            await writeReview(row);
                            break;
                          case '삭제':
                            await deleteReview(row['id']);
                            break;
                          case '작성자 차단':
                            await blockAuthor(row);
                            break;
                          case '신고하기':
                            final confirmed = await showReviewConfirmation(
                              title: '이 후기를 신고할까요?',
                              message: '욕설이나 비방, 개인정보가 담긴 후기는 신고 대상이에요.',
                              action: '신고하기',
                              background: brandYellow,
                              foreground: onBrandYellow,
                            );
                            if (confirmed != true || !context.mounted) {
                              return;
                            }
                            await showAppSheet<void>(
                              context: context,
                              builder: (ctx) => SafeArea(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    0,
                                    20,
                                    20,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                        '신고가 완료되었어요',
                                        style: Theme.of(
                                          ctx,
                                        ).textTheme.titleLarge,
                                      ),
                                      const SizedBox(height: 8),
                                      const Text(
                                        '운영팀이 신고 내용을 검토한 후, 해당 후기를 삭제하거나 그대로 유지할 예정이에요.',
                                      ),
                                      const SizedBox(height: 24),
                                      FilledButton(
                                        onPressed: () => Navigator.pop(ctx),
                                        child: const Text('확인'),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                            break;
                        }
                      },
                      itemBuilder: (_) => row['author_id'] == user.id
                          ? [
                              const PopupMenuItem(
                                value: '수정',
                                child: Text('수정'),
                              ),
                              PopupMenuItem(
                                value: '삭제',
                                child: Text(
                                  '삭제',
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.error,
                                  ),
                                ),
                              ),
                            ]
                          : const [
                              PopupMenuItem<String>(
                                value: '작성자 차단',
                                child: Text('작성자 차단'),
                              ),
                              PopupMenuItem<String>(
                                value: '신고하기',
                                child: Text('신고하기'),
                              ),
                            ],
                    ),
                  ),
              ExternalReviews(widget.institution, key: _relatedKey),
              if (error != null) ...[
                Text(error!),
                TextButton(
                  onPressed: busy ? null : () => run(load),
                  child: const Text('다시 불러오기'),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: writeReview,
            icon: const Icon(Icons.edit_outlined, size: 19),
            label: const Text('후기 작성하기'),
          ),
        ),
      ],
    );
  }
}
