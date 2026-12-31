import 'package:flutter/material.dart';

import '../catalog.dart';

const noticeBackground = Color(0xfffff8dc);
const noticeIconBackground = Color(0xffffdf6b);
const slateBlue = Color(0xff52647a);

/// Appends the particle that fits [word]'s last syllable, e.g.
/// `josa('안양7동', '을', '를')` is 안양7동을. For 으로/로, a final ㄹ takes 로.
String josa(String word, String withFinal, String withoutFinal) {
  final last = word.isEmpty ? 0 : word.codeUnitAt(word.length - 1);
  if (last < 0xac00 || last > 0xd7a3) return '$word$withFinal';
  final finalConsonant = (last - 0xac00) % 28;
  final useFinal =
      finalConsonant != 0 && !(withFinal == '으로' && finalConsonant == 8);
  return '$word${useFinal ? withFinal : withoutFinal}';
}

String timeAgo(DateTime time, {DateTime? now}) {
  final diff = (now ?? DateTime.now()).difference(time);
  if (diff.inMinutes < 1) return '방금 전';
  if (diff.inHours < 1) return '${diff.inMinutes}분 전';
  if (diff.inDays < 1) return '${diff.inHours}시간 전';
  if (diff.inDays < 7) return '${diff.inDays}일 전';
  return '${time.month}월 ${time.day}일';
}

/// Verified 행정동 name shown next to an author.
class DongBadge extends StatelessWidget {
  const DongBadge(this.dong, {super.key, this.fontSize = 13});
  final String dong;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.verified_user_rounded, size: fontSize + 1, color: slateBlue),
      const SizedBox(width: 2),
      Text(
        dong,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: slateBlue,
        ),
      ),
    ],
  );
}

class TopicTag extends StatelessWidget {
  const TopicTag(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    ),
  );
}

enum PillStyle { ink, yellow, line }

/// Rounded filter or choice chip used on the feed and the editor.
class Pill extends StatelessWidget {
  const Pill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.selectedStyle = PillStyle.ink,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final PillStyle selectedStyle;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (background, foreground) = !selected
        ? (colors.surface, colors.onSurface)
        : selectedStyle == PillStyle.yellow
        ? (brandYellow, onBrandYellow)
        : (colors.onSurface, colors.surface);
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: background,
        shape: StadiumBorder(
          side: selected
              ? BorderSide.none
              : BorderSide(color: colors.outlineVariant, width: 1.5),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.center,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: foreground,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PillRow extends StatelessWidget {
  const PillRow({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        for (final (i, child) in children.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          child,
        ],
      ],
    ),
  );
}

/// Yellow notice card, matching the 공지 card on the map. The icon is
/// optional.
class NoticeCard extends StatelessWidget {
  const NoticeCard({
    super.key,
    this.icon,
    required this.title,
    required this.message,
    this.action,
    this.onTap,
  });

  final IconData? icon;
  final String title;
  final String message;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: noticeBackground,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            if (icon != null) ...[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: noticeIconBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: const Color(0xff624609)),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: Color(0xff302e2b),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    message,
                    style: const TextStyle(fontSize: 13, color: slateBlue),
                  ),
                ],
              ),
            ),
            if (action != null) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: brandYellow,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  action!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: onBrandYellow,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class CheckLine extends StatelessWidget {
  const CheckLine(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(Icons.check_circle_rounded, size: 18, color: slateBlue),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
      ],
    ),
  );
}

class TeamBadge extends StatelessWidget {
  const TeamBadge({super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xFFFFEB98),
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Text(
      '운영자',
      style: TextStyle(
        color: Color(0xFF614300),
        fontSize: 11,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class CommunityAuthorHeader extends StatelessWidget {
  const CommunityAuthorHeader({
    super.key,
    required this.avatar,
    required this.author,
    required this.team,
    required this.area,
    required this.date,
  });
  final Widget avatar;
  final String author, area, date;
  final bool team;
  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(
      fontSize: 13,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      child: Row(
        children: [
          avatar,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  children: [
                    Text(
                      author,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (team) const TeamBadge(),
                  ],
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    DongBadge(area),
                    Text(' · $date', style: muted),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class EmptyCommunityComments extends StatelessWidget {
  const EmptyCommunityComments({super.key});
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = TextStyle(color: colors.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      child: Column(
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '댓글 0',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 24),
          Text('첫 댓글을 남겨보세요.', style: muted.copyWith(fontSize: 16)),
        ],
      ),
    );
  }
}

InputDecoration commentDecoration(ColorScheme colors) => InputDecoration(
  hintText: '댓글을 남겨 주세요',
  counterText: '',
  isDense: true,
  filled: true,
  fillColor: colors.surfaceContainerLow,
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(20),
    borderSide: BorderSide.none,
  ),
);
