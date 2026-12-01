import 'empty_reviews.dart';
import 'town_loading_indicator.dart';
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
        .from('reviews')
        .select('id,body,author_id,created_at,nickname,rating')
        .eq('kindergarten_code', widget.code)
        .order('created_at', ascending: false);
    rows = [
      for (final item in items)
        {...item, 'mine': item['author_id'] == _client.auth.currentUser?.id},
    ];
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

  Future<void> writeReview() => run(() async {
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
          save: (body, nickname, rating) async {
            await _client.from('reviews').insert({
              'kindergarten_code': widget.code,
              'body': body,
              'nickname': nickname,
              'rating': rating,
            });
          },
        ),
      ),
    );
    if (mounted && _client.auth.currentSession != null) await load();
  });

  Future<void> change(
    String method, {
    required String id,
    String initial = '',
    bool report = false,
  }) async {
    final deleting = method == 'DELETE';
    final title = deleting
        ? '후기 삭제'
        : report
        ? '신고 사유'
        : '후기 수정';
    var value = initial;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: deleting
            ? const Text('이 후기를 삭제할까요?')
            : TextFormField(
                initialValue: initial,
                autofocus: true,
                maxLines: 4,
                maxLength: 4000,
                onChanged: (text) => value = text,
              ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('취소'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              deleting
                  ? '삭제'
                  : report
                  ? '신고'
                  : '저장',
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (!deleting && value.trim().isEmpty) {
      setState(() => error = '내용을 입력해 주세요.');
      return;
    }
    await run(() async {
      if (report) {
        await _client.from('review_reports').insert({
          'review_id': id,
          'reason': value.trim(),
        });
      } else if (deleting) {
        await _client
            .from('reviews')
            .delete()
            .eq('id', id)
            .eq('kindergarten_code', widget.code)
            .select('id')
            .single();
      } else {
        await _client
            .from('reviews')
            .update({'body': value.trim()})
            .eq('id', id)
            .eq('kindergarten_code', widget.code)
            .select('id')
            .single();
      }
      await load();
      if (report && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('신고를 접수했어요.')));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (busy) return const Center(child: TownLoadingIndicator());
    if (rows?.isEmpty == true && error == null) {
      return EmptyReviews(onWrite: writeReview);
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (rows == null) const Text('후기를 한 건 작성하면 다른 보호자의 후기를 읽을 수 있어요.'),
        if (_client.auth.currentSession != null)
          for (final row in rows ?? [])
            ReviewTile(
              review: Review(
                row['body'],
                DateTime.parse(row['created_at']),
                author: row['nickname'] ?? '익명 보호자',
                rating: row['rating'],
              ),
              menu: PopupMenuButton<String>(
                enabled: !busy,
                onSelected: (action) => change(
                  action == '삭제'
                      ? 'DELETE'
                      : action == '수정'
                      ? 'PATCH'
                      : 'POST',
                  id: row['id'],
                  initial: action == '수정' ? row['body'] : '',
                  report: action == '신고',
                ),
                itemBuilder: (_) => [
                  for (final action in row['mine'] ? ['수정', '삭제'] : ['신고'])
                    PopupMenuItem(value: action, child: Text(action)),
                ],
              ),
            ),
        FilledButton(
          onPressed: busy ? null : writeReview,
          child: const Text('후기 등록하기'),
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
    );
  }
}
