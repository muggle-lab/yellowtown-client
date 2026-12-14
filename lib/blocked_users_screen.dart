import 'profile_app_bar.dart';
import 'package:flutter/material.dart';
import 'town_loading_indicator.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final client = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> users = load();
  final pending = <String>{};

  Future<List<Map<String, dynamic>>> load() async {
    final rows = <Map<String, dynamic>>[];
    const size = 200;
    while (true) {
      final page = await client
          .from('user_blocks')
          .select('blocked_id,nickname')
          .order('created_at', ascending: false)
          .order('blocked_id')
          .range(rows.length, rows.length + size - 1);
      rows.addAll(page);
      if (page.length < size) return rows;
    }
  }

  Future<void> unblock(String id) async {
    setState(() => pending.add(id));
    try {
      await client.from('user_blocks').delete().eq('blocked_id', id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('차단을 해제하지 못했어요. 다시 시도해 주세요.')),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => pending.remove(id));
    }
    if (!mounted) return;
    setState(() {
      users = load();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('차단을 해제했어요. 이 작성자의 후기를 다시 볼 수 있어요.')),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
    appBar: profileAppBar(context, '차단한 사용자'),
    body: FutureBuilder<List<Map<String, dynamic>>>(
      future: users,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: TownLoadingIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() {
                users = load();
              }),
              child: const Text('목록을 불러오지 못했어요. 다시 시도'),
            ),
          );
        }
        final items = snapshot.requireData;
        if (items.isEmpty) return const Center(child: Text('차단한 사용자가 없어요.'));
        return ListView.builder(
          itemCount: items.length,
          itemBuilder: (_, index) {
            final row = items[index];
            final id = row['blocked_id'] as String;
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: Text(row['nickname'] as String),
              trailing: TextButton(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(48, 48),
                  alignment: AlignmentDirectional.centerEnd,
                ),
                onPressed: pending.contains(id) ? null : () => unblock(id),
                child: const Text('차단 해제'),
              ),
            );
          },
        );
      },
    ),
  );
}
