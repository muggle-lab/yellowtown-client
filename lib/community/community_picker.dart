import 'package:flutter/material.dart';

import 'community_data.dart';
import 'neighborhood_verification.dart';

enum PickerReason { browse, denied, failed, unmapped }

/// Lets the user pick a community to read by name. Used when the location
/// is unavailable and for "다른 동네 둘러보기".
class CommunityPicker extends StatefulWidget {
  const CommunityPicker({
    super.key,
    required this.api,
    required this.onPick,
    this.reason = PickerReason.browse,
  });

  final CommunityApi api;
  final ValueChanged<Community> onPick;
  final PickerReason reason;

  @override
  State<CommunityPicker> createState() => _CommunityPickerState();
}

class _CommunityPickerState extends State<CommunityPicker> {
  final _query = TextEditingController();
  List<Community>? _all;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final all = await widget.api.communities();
      if (mounted) setState(() => _all = all);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final query = _query.text.replaceAll(' ', '');
    final shown = (_all ?? const <Community>[])
        .where(
          (c) =>
              query.isEmpty ||
              '${c.province}${c.name}${c.districts.join()}'.contains(query),
        )
        .toList();
    final (title, message) = switch (widget.reason) {
      PickerReason.denied => (
        '위치 권한이 꺼져 있어요',
        '근처 동네 이야기를 보려면 위치 권한이 필요해요.\n권한 없이 동네를 직접 골라 볼 수도 있어요.',
      ),
      PickerReason.failed => ('현재 위치를 확인하지 못했어요', '동네를 직접 골라 둘러볼 수 있어요.'),
      PickerReason.unmapped => (
        '이 지역은 아직 준비 중이에요',
        '준비되는 동안 다른 동네를 둘러볼 수 있어요.',
      ),
      PickerReason.browse => (null, null),
    };
    return Column(
      children: [
        Expanded(
          child: ListView(
            children: [
              if (title != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                  child: Column(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Icon(
                          widget.reason == PickerReason.unmapped
                              ? Icons.construction_rounded
                              : Icons.location_off_outlined,
                          size: 34,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        message!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          height: 1.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  key: const Key('community-search'),
                  controller: _query,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: '시·군·구 이름으로 찾기',
                    prefixIcon: const Icon(Icons.search_rounded),
                    filled: true,
                    fillColor: colors.surfaceContainerLow,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              if (_failed)
                Center(
                  child: TextButton(
                    onPressed: _load,
                    child: const Text('동네 목록을 불러오지 못했어요. 다시 시도'),
                  ),
                )
              else if (_all == null)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    '찾는 동네가 없어요.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: colors.onSurfaceVariant),
                  ),
                ),
              for (final c in shown)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  title: Text(
                    c.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    [
                      c.province,
                      if (c.hasDistricts) c.districts.join('·'),
                    ].join(' · '),
                  ),
                  trailing: Icon(
                    Icons.visibility_outlined,
                    color: colors.onSurfaceVariant,
                  ),
                  onTap: () => widget.onPick(c),
                ),
            ],
          ),
        ),
        if (widget.reason == PickerReason.denied)
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              onPressed: () => openLocationSettings(context),
              child: const Text('설정에서 위치 권한 켜기'),
            ),
          ),
      ],
    );
  }
}

class CommunityPickerScreen extends StatelessWidget {
  const CommunityPickerScreen({super.key, required this.api});
  final CommunityApi api;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text(
        '다른 동네 둘러보기',
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
      ),
    ),
    body: CommunityPicker(api: api, onPick: (c) => Navigator.pop(context, c)),
  );
}
