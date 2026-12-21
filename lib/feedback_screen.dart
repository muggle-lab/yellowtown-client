import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'catalog.dart';
import 'profile_app_bar.dart';

final feedbackButtonStyle = FilledButton.styleFrom(
  backgroundColor: brandYellow,
  foregroundColor: onBrandYellow,
  minimumSize: const Size.fromHeight(52),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
  textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
);

Future<void> openFeedback(BuildContext context, String owner) async {
  final sent = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => _FeedbackScreen(owner: owner)),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('소중한 의견 고맙습니다!')));
  }
}

class _FeedbackScreen extends StatefulWidget {
  const _FeedbackScreen({required this.owner});
  final String owner;

  @override
  State<_FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<_FeedbackScreen> {
  final body = TextEditingController();
  bool sending = false;

  @override
  void dispose() {
    body.dispose();
    super.dispose();
  }

  void notice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> send() async {
    if (sending) return;
    final message = body.text.trim();
    if (message.isEmpty) return notice('내용을 입력해 주세요.');
    final db = Supabase.instance.client;
    if (db.auth.currentUser?.id != widget.owner) {
      return notice('로그인을 다시 확인해 주세요.');
    }
    FocusScope.of(context).unfocus();
    setState(() => sending = true);
    try {
      await db.from('app_feedback').insert({
        'user_id': widget.owner,
        'category': '기타',
        'body': message,
      });
    } catch (_) {
      if (mounted) {
        setState(() => sending = false);
        notice('의견을 보내지 못했어요. 잠시 후 다시 시도해 주세요.');
      }
      return;
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final cream = dark
        ? Color.alphaBlend(brandYellow.withValues(alpha: .12), colors.surface)
        : const Color(0xfffff5cd);
    return PopScope(
      canPop: !sending,
      child: Scaffold(
        backgroundColor: colors.surface,
        appBar: profileAppBar(context, '의견 보내기', backgroundColor: cream),
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: const Alignment(0, .14),
              colors: [cream, colors.surface],
            ),
          ),
          child: SafeArea(
            child: AbsorbPointer(
              absorbing: sending,
              child: Column(
                children: [
                  Expanded(
                    child: CustomScrollView(
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                          sliver: SliverList.list(
                            children: [
                              Image.asset(
                                'assets/inbox-mailbox.png',
                                height: 88,
                                fit: BoxFit.contain,
                                excludeFromSemantics: true,
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                '부모님의 이야기를 들려주세요',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 23,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '보내주신 의견은 운영자가 꼼꼼히 읽을게요.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 20),
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: dark
                                        ? colors.outlineVariant
                                        : const Color(0xffede6d1),
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x10a17715),
                                      blurRadius: 18,
                                      offset: Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      '노란동네 운영자에게',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    TextField(
                                      controller: body,
                                      minLines: 7,
                                      maxLines: 7,
                                      maxLength: 1000,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        height: 1.5,
                                      ),
                                      decoration: const InputDecoration(
                                        hintText:
                                            '불편했던 점이나 바라는 기능을 자유롭게 적어주세요.',
                                        hintMaxLines: 3,
                                        border: InputBorder.none,
                                        contentPadding: EdgeInsets.zero,
                                        isDense: true,
                                      ),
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
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.lock_outline,
                              size: 16,
                              color: colors.onSurfaceVariant,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                '운영자에게만 전달돼요.',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        FilledButton(
                          style: feedbackButtonStyle,
                          onPressed: sending ? null : send,
                          child: Text(sending ? '보내는 중…' : '의견 보내기'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
