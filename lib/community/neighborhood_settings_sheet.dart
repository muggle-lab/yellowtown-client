import 'package:flutter/material.dart';

import '../confirmation_sheet.dart';
import 'community_data.dart';
import 'community_widgets.dart';

enum NeighborhoodSettingsAction { add, browse }

/// 내 동네 설정: opened from the community name at the top of the feed.
///
/// Pops with the [Community] to open, or a [NeighborhoodSettingsAction].
/// Removing a neighborhood happens here and keeps the sheet open.
class NeighborhoodSettingsSheet extends StatefulWidget {
  const NeighborhoodSettingsSheet({
    super.key,
    required this.api,
    required this.mine,
    required this.current,
    this.nearbyDong,
  });

  final CommunityApi api;
  final List<Neighborhood> mine;

  /// The community on screen.
  final Community? current;

  /// Set when the feed shows the community around the user's location.
  final String? nearbyDong;

  @override
  State<NeighborhoodSettingsSheet> createState() =>
      _NeighborhoodSettingsSheetState();
}

class _NeighborhoodSettingsSheetState extends State<NeighborhoodSettingsSheet> {
  late final _mine = [...widget.mine];

  Future<void> _remove(Neighborhood n) async {
    final confirmed = await showConfirmationSheet(
      context: context,
      title: '${josa(n.dong, '을', '를')} 삭제할까요?',
      message: '${n.community.name} 커뮤니티에 글과 댓글을 쓰려면 다시 인증해야 해요. 쓴 글은 그대로 남아요.',
      action: '삭제',
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.api.removeNeighborhood(n);
      if (mounted) setState(() => _mine.remove(n));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('동네를 삭제하지 못했어요.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 15, color: colors.onSurfaceVariant);
    final current = widget.current;
    final viewing = widget.nearbyDong != null
        ? '지금 ${widget.nearbyDong} 근처를 보고 있어요.'
        : current != null
        ? '지금 ${josa(current.name, '을', '를')} 둘러보고 있어요.'
        : null;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('내 동네 설정', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text('최대 $maxNeighborhoods개의 동네를 인증할 수 있어요.', style: muted),
            const SizedBox(height: 14),
            if (_mine.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: noticeBackground,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(
                        Icons.location_on_rounded,
                        color: noticeAccent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '아직 인증한 동네가 없어요',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (viewing != null)
                            Text(
                              viewing,
                              style: muted.copyWith(fontSize: 13.5),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            for (final n in _mine)
              _NeighborhoodRow(
                neighborhood: n,
                selected: n.community == current,
                onTap: () => Navigator.pop(context, n.community),
                onRemove: () => _remove(n),
              ),
            const SizedBox(height: 10),
            if (_mine.length < maxNeighborhoods)
              FilledButton.icon(
                key: const Key('add-neighborhood'),
                onPressed: () =>
                    Navigator.pop(context, NeighborhoodSettingsAction.add),
                icon: const Icon(Icons.add_rounded),
                label: const Text('동네 추가'),
              )
            else
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  '$maxNeighborhoods곳을 모두 인증했어요. 다른 동네를 인증하려면 하나를 지워 주세요.',
                  style: muted.copyWith(fontSize: 13.5, height: 1.5),
                ),
              ),
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                key: const Key('browse-communities'),
                style: TextButton.styleFrom(
                  foregroundColor: colors.onSurfaceVariant,
                ),
                onPressed: () =>
                    Navigator.pop(context, NeighborhoodSettingsAction.browse),
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: const Text(
                  '다른 동네 둘러보기',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NeighborhoodRow extends StatelessWidget {
  const _NeighborhoodRow({
    required this.neighborhood,
    required this.selected,
    required this.onTap,
    required this.onRemove,
  });

  final Neighborhood neighborhood;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final n = neighborhood;
    final verified = n.verifiedAt;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            children: [
              Container(
                width: 26,
                height: 26,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? colors.onSurface : null,
                  border: selected
                      ? null
                      : Border.all(color: colors.outlineVariant, width: 2),
                ),
                child: selected
                    ? Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: colors.surface,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.dong,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${[n.community.name, ?n.district].join(' ')} · '
                      '${verified.month}월 ${verified.day}일 인증',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '${n.dong} 삭제',
                color: colors.onSurfaceVariant,
                onPressed: onRemove,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
