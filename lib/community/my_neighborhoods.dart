import 'package:flutter/material.dart';

import '../confirmation_sheet.dart';
import 'community_data.dart';
import 'community_widgets.dart';
import 'neighborhood_verification.dart';

/// 내 동네 관리: up to two verified neighborhoods, kept until the user
/// replaces or removes them.
class MyNeighborhoodsScreen extends StatefulWidget {
  const MyNeighborhoodsScreen({super.key, required this.services});
  final CommunityServices services;

  @override
  State<MyNeighborhoodsScreen> createState() => _MyNeighborhoodsScreenState();
}

class _MyNeighborhoodsScreenState extends State<MyNeighborhoodsScreen> {
  List<Neighborhood>? _mine;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final mine = await widget.services.api.myNeighborhoods();
      if (mounted) {
        setState(() {
          _mine = mine;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _verify({Neighborhood? replacing}) async {
    await verifyCurrentLocation(
      context,
      widget.services,
      reason: replacing == null ? VerifyReason.add : VerifyReason.replace,
      replacing: replacing,
    );
    if (mounted) await _load();
  }

  Future<void> _remove(Neighborhood n) async {
    final confirmed = await showConfirmationSheet(
      context: context,
      title: '${josa(n.dong, '을', '를')} 삭제할까요?',
      message: '${n.community.name} 커뮤니티에 글과 댓글을 쓰려면 다시 인증해야 해요. 쓴 글은 그대로 남아요.',
      action: '삭제',
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.services.api.removeNeighborhood(n);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('동네를 삭제하지 못했어요.')));
      }
    }
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final mine = _mine;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '내 동네 관리',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
      body: _failed
          ? Center(
              child: TextButton(
                onPressed: _load,
                child: const Text('내 동네를 불러오지 못했어요. 다시 시도'),
              ),
            )
          : mine == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
                  child: Text(
                    '동네는 $maxNeighborhoods곳까지 인증할 수 있어요.\n'
                    '인증한 동네에서 글과 댓글을 쓸 수 있어요.',
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (mine.isNotEmpty)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.outlineVariant),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        for (final (i, n) in mine.indexed) ...[
                          if (i > 0)
                            Divider(height: 1, color: colors.outlineVariant),
                          ListTile(
                            contentPadding: const EdgeInsets.only(
                              left: 16,
                              right: 4,
                            ),
                            leading: const Icon(Icons.location_on_rounded),
                            title: Text(
                              n.dong,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            subtitle: Text(
                              '${n.community.name} · '
                              '${n.verifiedAt.month}월 ${n.verifiedAt.day}일 인증',
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                OutlinedButton(
                                  onPressed: () => _verify(replacing: n),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    foregroundColor: colors.onSurface,
                                    side: BorderSide(
                                      color: colors.outlineVariant,
                                    ),
                                    shape: const StadiumBorder(),
                                  ),
                                  child: const Text('바꾸기'),
                                ),
                                IconButton(
                                  tooltip: '${n.dong} 삭제',
                                  onPressed: () => _remove(n),
                                  icon: const Icon(Icons.close_rounded),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                if (mine.length < maxNeighborhoods) ...[
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    key: const Key('add-neighborhood'),
                    onPressed: _verify,
                    icon: const Icon(Icons.my_location_rounded),
                    label: Text(
                      mine.isEmpty ? '지금 위치로 동네 인증하기' : '지금 위치로 동네 추가하기',
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text.rich(
                    const TextSpan(
                      children: [
                        TextSpan(
                          text: '이사했나요?\n',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(text: '새 동네에서 '),
                        TextSpan(
                          text: '바꾸기',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        TextSpan(text: '를 누르면 지금 위치로 다시 인증해 그 자리를 새 동네로 바꿔요.'),
                      ],
                    ),
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
