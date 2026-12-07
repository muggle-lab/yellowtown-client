import 'app_sheet.dart';
import 'profile_name.dart';
import 'dart:ui' show ImageFilter;
import 'empty_reviews.dart';
import 'package:flutter/material.dart';
import 'login_screen.dart';
import 'review_tile.dart';
import 'review_editor.dart';
import 'catalog.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const reviewApi = 'https://zykviymtkudfsxogtfez.supabase.co';
const reviewPublishableKey = 'sb_publishable_XIkp1u6xjNDHYSjYPHU3jQ_6ByxmbD4';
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

  Future<void> load() async {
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

  Future<void> openLogin() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => const LoginScreen()));
    if (mounted && _client.auth.currentSession != null) await run(load);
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
    if (_client.auth.currentSession == null) {
      return _ReviewGate(needsLogin: true, onPressed: openLogin);
    }
    if (busy) return const SizedBox.shrink();
    if (rows == null && error == null) {
      return _ReviewGate(needsLogin: false, onPressed: writeReview);
    }
    if (rows?.isEmpty == true && error == null) {
      return EmptyReviews(onWrite: writeReview);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_client.auth.currentSession != null)
                for (final row in rows ?? [])
                  ReviewTile(
                    isMine: row['author_id'] == _client.auth.currentUser?.id,
                    profileUser:
                        row['author_id'] == _client.auth.currentUser?.id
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
                            if (confirmed != true || !context.mounted) return;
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
                      itemBuilder: (_) =>
                          row['author_id'] == _client.auth.currentUser?.id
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
              if (error != null) ...[
                Text(error!),
                if (_client.auth.currentSession != null)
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
          child: FilledButton(
            onPressed: writeReview,
            child: const Text('후기 등록하기'),
          ),
        ),
      ],
    );
  }
}

class _ReviewGate extends StatelessWidget {
  const _ReviewGate({required this.needsLogin, required this.onPressed});

  final bool needsLogin;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.titleLarge?.copyWith(
      fontWeight: FontWeight.w800,
      height: 1.4,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Only synthetic preview rows are rendered before access is granted.
              ExcludeSemantics(
                child: ClipRect(
                  child: ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
                    child: Opacity(
                      opacity: 0.25,
                      child: ListView.builder(
                        primary: false,
                        physics: const NeverScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        itemBuilder: (_, index) => ReviewTile(
                          review: Review(
                            '아이와 함께한 유치원 생활에 대한 이야기예요.',
                            DateTime(2026, 1, 1),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CustomPaint(
                        foregroundPainter: const _YellowUnderline(),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            needsLogin ? '로그인하고 후기를 한 건 남기면' : '내 후기 한 건으로',
                            textAlign: TextAlign.center,
                            style: style,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        '다른 보호자의 후기를 읽을 수 있어요.',
                        textAlign: TextAlign.center,
                        style: style,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: onPressed,
            child: Text(needsLogin ? '로그인하기' : '후기 등록하기'),
          ),
        ),
      ],
    );
  }
}

class _YellowUnderline extends CustomPainter {
  const _YellowUnderline();

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height - 3;
    final width = size.width;
    final line = Path()
      ..moveTo(2, y)
      ..cubicTo(width * .34, y - 5, width * .67, y + 4, width - 2, y);
    canvas.drawPath(
      line,
      Paint()
        ..color = brandYellow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_YellowUnderline oldDelegate) => false;
}
