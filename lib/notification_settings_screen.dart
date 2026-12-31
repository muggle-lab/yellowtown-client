import 'package:flutter/material.dart';

import 'catalog.dart';
import 'community/community_push.dart';
import 'profile_app_bar.dart';

class NotificationSettingsScreen extends StatefulWidget {
  const NotificationSettingsScreen({
    super.key,
    required this.load,
    required this.save,
  });

  final Future<PushSettings> Function() load;
  final Future<bool> Function(PushSettings, {required bool enabling}) save;

  @override
  State<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends State<NotificationSettingsScreen> {
  PushSettings? value;
  bool busy = false;
  Future<void> load() async {
    setState(() => busy = true);
    try {
      value = await widget.load();
    } catch (_) {
      value = null;
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> update(PushSettings next) async {
    setState(() => busy = true);
    final current = value!;
    final enabling =
        (!current.comments && next.comments) ||
        (!current.replies && next.replies) ||
        (!current.debates && next.debates);
    if (await widget.save(next, enabling: enabling)) value = next;
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: profileAppBar(context, '알림'),
      backgroundColor: colors.surfaceContainerLow,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
              child: Text(
                '동네 이야기',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
            Material(
              color: colors.surface,
              borderRadius: BorderRadius.circular(17),
              clipBehavior: Clip.antiAlias,
              child: _settings(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _settings() {
    final v = value;
    if (v == null) {
      return ListTile(
        title: const Text('동네 이야기 알림'),
        subtitle: Text(busy ? '불러오는 중…' : '다시 불러오기'),
        onTap: busy ? null : load,
      );
    }
    const track = WidgetStatePropertyAll(Color(0xfff2f4f6));
    const outline = WidgetStatePropertyAll(Colors.transparent);
    return Column(
      children: [
        SwitchListTile(
          title: const Text('내 글에 달린 댓글'),
          trackColor: track,
          activeThumbColor: brandYellow,
          trackOutlineColor: outline,
          value: v.comments,
          onChanged: busy
              ? null
              : (b) => update((
                  comments: b,
                  replies: v.replies,
                  debates: v.debates,
                )),
        ),
        const Divider(height: 1),
        SwitchListTile(
          title: const Text('내 댓글에 달린 답글'),
          trackColor: track,
          activeThumbColor: brandYellow,
          trackOutlineColor: outline,
          value: v.replies,
          onChanged: busy
              ? null
              : (b) => update((
                  comments: v.comments,
                  replies: b,
                  debates: v.debates,
                )),
        ),
        const Divider(height: 1),
        SwitchListTile(
          title: const Text('오늘의 육아 토론'),
          trackColor: track,
          activeThumbColor: brandYellow,
          trackOutlineColor: outline,
          value: v.debates,
          onChanged: busy
              ? null
              : (b) => update((
                  comments: v.comments,
                  replies: v.replies,
                  debates: b,
                )),
        ),
      ],
    );
  }
}
