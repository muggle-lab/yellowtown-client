import 'package:flutter/material.dart';

import 'permission_page.dart';

class NotificationPermissionScreen extends StatefulWidget {
  const NotificationPermissionScreen({super.key, required this.request});
  final Future<void> Function() request;

  @override
  State<NotificationPermissionScreen> createState() =>
      _NotificationPermissionScreenState();
}

class _NotificationPermissionScreenState
    extends State<NotificationPermissionScreen> {
  bool _asking = false;
  bool _failed = false;

  Future<void> _allow() async {
    if (_asking) return;
    setState(() {
      _asking = true;
      _failed = false;
    });
    try {
      await widget.request();
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context, true);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _asking = false;
          _failed = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PermissionPage(
    preview: const _NotificationPreview(),
    title: '동네 이야기 알림,\n이렇게 도착해요',
    description: '앱을 닫아도 새 댓글과 답글을 알려드려요.\n알림을 누르면 해당 대화로 바로 이동해요.',
    primary: '알림 허용하기',
    secondary: '나중에 하기',
    onAllow: _asking ? null : _allow,
    error: _failed ? '알림 권한을 요청하지 못했어요. 다시 시도해 주세요.' : null,
  );
}

const _ink = Color(0xff202633);
const _shadow = [
  BoxShadow(color: Color(0x18785113), offset: Offset(0, 8), blurRadius: 24),
];

class _NotificationPreview extends StatelessWidget {
  const _NotificationPreview();
  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xfffff6d7),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 56),
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: MediaQuery.withNoTextScaling(
              child: SizedBox(
                width: 330,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 84,
                      height: 84,
                      decoration: const BoxDecoration(
                        color: Color(0xffffda54),
                        shape: BoxShape.circle,
                        boxShadow: _shadow,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Transform.rotate(
                            angle: -.22,
                            child: const Icon(
                              Icons.notifications_rounded,
                              size: 54,
                              color: _ink,
                            ),
                          ),
                          const Positioned(
                            top: 10,
                            right: 10,
                            child: CircleAvatar(
                              radius: 10.5,
                              backgroundColor: Colors.white,
                              child: Text(
                                '2',
                                style: TextStyle(
                                  color: _ink,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 26),
                    const _ExampleAlert('내 글에 새 댓글이 달렸어요.', '지금'),
                    const SizedBox(height: 14),
                    const _ExampleAlert('내 댓글에 답글이 달렸어요.', '3분 전'),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ExampleAlert extends StatelessWidget {
  const _ExampleAlert(this.body, this.time);
  final String body, time;
  @override
  Widget build(BuildContext context) {
    const subtitle = TextStyle(
      color: Color(0xff626a78),
      fontWeight: FontWeight.w500,
      fontSize: 14,
      letterSpacing: -.4,
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: _shadow,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.asset(
              'assets/community-team.png',
              width: 46,
              height: 46,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      '동네 이야기',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.4,
                        color: _ink,
                      ),
                    ),
                    const Spacer(),
                    Text(time, style: subtitle.copyWith(fontSize: 12)),
                  ],
                ),
                const SizedBox(height: 3),
                Text(body, style: subtitle),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
