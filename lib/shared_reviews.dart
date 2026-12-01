import 'package:flutter/material.dart';
import 'login_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const reviewApi = 'https://zykviymtkudfsxogtfez.supabase.co';
const reviewPublishableKey = 'sb_publishable_XIkp1u6xjNDHYSjYPHU3jQ_6ByxmbD4';
SupabaseClient get _client => Supabase.instance.client;

class SharedReviews extends StatefulWidget {
  const SharedReviews({super.key, required this.code});
  final String code;
  @override
  State<SharedReviews> createState() => _SharedReviewsState();
}

class _SharedReviewsState extends State<SharedReviews>
    with AutomaticKeepAliveClientMixin {
  final email = TextEditingController();
  final password = TextEditingController();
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

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> load() async {
    if (await _client.rpc('can_read_reviews') != true) {
      rows = null;
      return;
    }
    final items = await _client
        .from('reviews')
        .select('id,body,author_id')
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

  Future<void> authenticate(bool register) => run(() async {
    if (register) {
      final response = await _client.auth.signUp(
        email: email.text.trim(),
        password: password.text,
      );
      if (response.session == null) {
        if (mounted) {
          password.clear();
          error = '인증 메일을 확인한 뒤 로그인해 주세요.';
        }
        return;
      }
    } else {
      await _client.auth.signInWithPassword(
        email: email.text.trim(),
        password: password.text,
      );
    }
    if (mounted) password.clear();
    await load();
  });
  Future<void> change(
    String method, {
    String? id,
    String initial = '',
    bool report = false,
  }) async {
    final deleting = method == 'DELETE';
    final title = deleting
        ? '후기 삭제'
        : report
        ? '신고 사유'
        : id == null
        ? '후기 작성'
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
            .eq('id', id!)
            .eq('kindergarten_code', widget.code)
            .select('id')
            .single();
      } else if (id != null) {
        await _client
            .from('reviews')
            .update({'body': value.trim()})
            .eq('id', id)
            .eq('kindergarten_code', widget.code)
            .select('id')
            .single();
      } else {
        await _client.from('reviews').insert({
          'kindergarten_code': widget.code,
          'body': value.trim(),
        });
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
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_client.auth.currentSession == null) ...[
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    await Navigator.of(context).push<void>(
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                    if (mounted && _client.auth.currentSession != null) {
                      await run(load);
                    }
                  },
            child: const Text('카카오 로그인'),
          ),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: '이메일'),
          ),
          TextField(
            controller: password,
            obscureText: true,
            decoration: const InputDecoration(labelText: '비밀번호'),
          ),
          FilledButton(
            onPressed: busy ? null : () => authenticate(false),
            child: const Text('로그인'),
          ),
          TextButton(
            onPressed: busy ? null : () => authenticate(true),
            child: const Text('회원가입'),
          ),
        ] else ...[
          ListTile(
            title: Text(_client.auth.currentUser?.email ?? ''),
            trailing: TextButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      await _client.auth.signOut();
                      rows = null;
                      error = null;
                    }),
              child: const Text('로그아웃'),
            ),
          ),
          if (rows == null) const Text('후기를 한 건 작성하면 다른 보호자의 후기를 읽을 수 있어요.'),
          if (rows?.isEmpty == true) const Text('아직 등록된 후기가 없어요.'),
          for (final row in rows ?? [])
            ListTile(
              title: Text(row['body']),
              subtitle: Text(row['mine'] ? '나의 후기' : '보호자 후기'),
              trailing: PopupMenuButton<String>(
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
            onPressed: busy ? null : () => change('POST'),
            child: const Text('후기 작성하기'),
          ),
        ],
        if (busy) const LinearProgressIndicator(),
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
