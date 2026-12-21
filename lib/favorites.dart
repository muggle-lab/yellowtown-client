import 'dart:async';
import 'town_loading_indicator.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'catalog.dart';
import 'login_screen.dart';
import 'public_map.dart';

class SchoolFavorites extends ChangeNotifier {
  static final instance = SchoolFavorites();
  Future<SharedPreferences> get ready => SharedPreferences.getInstance();
  String prefix(String user) => 'favorite.school.$user/';
  bool contains(SharedPreferences prefs, String user, Institution school) =>
      prefs.containsKey('${prefix(user)}${school.id}');

  List<Institution> schools(
    SharedPreferences prefs,
    String user,
    PublicMapData? map,
  ) {
    final saved =
        prefs.getKeys().where((key) => key.startsWith(prefix(user))).map((key) {
          final entry =
              jsonDecode(prefs.getString(key)!) as Map<String, dynamic>;
          final id = key.substring(prefix(user).length);
          final school = entry['record'] == null
              ? institutions.where((s) => s.id == id).firstOrNull
              : map
                    ?.withRecords([entry['record'] as Map<String, dynamic>])
                    .institutions
                    .single;
          return (school: school, time: entry['time'] as int);
        }).toList()..sort((a, b) => b.time.compareTo(a.time));
    return saved.map((item) => item.school).whereType<Institution>().toList();
  }

  String _queue(String user) => 'favorite.sync.$user';
  String _merged(String user) => 'favorite.merged.$user';
  String _key(String user, String code) => '${prefix(user)}kindergarten:$code';
  final _running = <String>{};
  final _dirty = <String>{};
  final _generation = <String, int>{};
  bool enabled = false;

  Map<String, dynamic> _pending(SharedPreferences prefs, String user) =>
      jsonDecode(prefs.getString(_queue(user)) ?? '{}') as Map<String, dynamic>;

  List<String> localCodes(SharedPreferences prefs, String user) {
    final start = _key(user, '');
    final ids = prefs.getKeys().where((k) => k.startsWith(start)).toList();
    int time(String key) => (jsonDecode(prefs.getString(key)!)['time'] as int);
    ids.sort((a, b) => time(a).compareTo(time(b)));
    return ids.map((k) => k.substring(start.length)).toList();
  }

  void refresh() {
    if (!enabled) return;
    final user = Supabase.instance.client.auth.currentUser?.id;
    if (user == null) return;
    if (!_running.add(user)) {
      _dirty.add(user);
      return;
    }
    unawaited(
      withoutLoadingOverlay(() async {
        try {
          await _sync(user);
        } catch (_) {
          // Keep the device cache and durable changes for the next foreground sync.
          debugPrint('Favorite synchronization will retry.');
        } finally {
          _running.remove(user);
          if (_dirty.remove(user)) refresh();
        }
      }),
    );
  }

  Future<void> _sync(String user) async {
    final db = Supabase.instance.client;
    final prefs = await ready;
    final generation = _generation[user];
    bool valid() =>
        db.auth.currentUser?.id == user && generation == _generation[user];
    if (!valid()) return;
    final local = localCodes(prefs, user);
    final changes = _pending(prefs, user);
    final result = await db
        .rpc(
          'sync_school_favorites',
          params: {
            'owner_id': user,
            'legacy_codes': prefs.getBool(_merged(user)) == true
                ? <String>[]
                : local,
            'changes': changes,
          },
        )
        .timeout(const Duration(seconds: 15));
    if (!valid()) return;
    final ids = (result as List).cast<String>();
    final missing = ids
        .where((id) => !prefs.containsKey(_key(user, id)))
        .toList();
    final records = <String, Map<String, dynamic>>{};
    for (var offset = 0; offset < missing.length; offset += 30) {
      final rows = await db
          .from('kindergartens')
          .select('code,${PublicMapData.recordColumns}')
          .inFilter('code', missing.skip(offset).take(30).toList())
          .timeout(const Duration(seconds: 15));
      if (!valid()) return;
      for (final row in rows) {
        if (row['disclosure'] != null) {
          records[row['code'] as String] = PublicMapData.disclosureFromRow(row);
        }
      }
    }
    if (!valid()) return;
    if (!await prefs.setBool(_merged(user), true)) return;
    for (final code in local.where((id) => !ids.contains(id))) {
      if (!valid()) return;
      if (!await prefs.remove(_key(user, code))) {
        throw StateError('favorite removal failed');
      }
    }
    final now = DateTime.now().microsecondsSinceEpoch;
    for (final entry in records.entries) {
      if (!valid()) return;
      if (!await prefs.setString(
        _key(user, entry.key),
        jsonEncode({
          'record': entry.value,
          'time': now - ids.length + ids.indexOf(entry.key),
        }),
      )) {
        throw StateError('favorite cache failed');
      }
    }
    if (!valid()) return;
    if (changes.isNotEmpty) await prefs.remove(_queue(user));
    if (records.isNotEmpty || local.any((id) => !ids.contains(id))) {
      notifyListeners();
    }
  }

  Future<void> clearForUser(String user) async {
    _generation[user] = (_generation[user] ?? 0) + 1;
    final prefs = await ready;
    await prefs.remove(_queue(user));
    await prefs.remove(_merged(user));
    for (final key in prefs.getKeys().where(
      (key) => key.startsWith(prefix(user)),
    )) {
      if (!await prefs.remove(key)) throw StateError('favorite removal failed');
    }
    notifyListeners();
  }

  Future<void> toggle(String user, Institution school) async {
    final prefs = await ready;
    final key = '${prefix(user)}${school.id}';
    if (!school.isExample) {
      _generation[user] = (_generation[user] ?? 0) + 1;
      final changes = _pending(prefs, user);
      changes[school.id.substring('kindergarten:'.length)] = !contains(
        prefs,
        user,
        school,
      );
      if (!await prefs.setString(_queue(user), jsonEncode(changes))) {
        throw StateError('favorite queue failed');
      }
    }
    final ok = contains(prefs, user, school)
        ? await prefs.remove(key)
        : await prefs.setString(
            key,
            jsonEncode({
              'time': DateTime.now().microsecondsSinceEpoch,
              if (!school.isExample) 'record': school.disclosure,
            }),
          );
    if (!school.isExample) refresh();
    if (!ok) {
      throw StateError('favorite write failed');
    }
    notifyListeners();
  }
}

class FavoriteHeart extends StatelessWidget {
  const FavoriteHeart({super.key, this.selected = true, this.size = 25});
  final bool selected;
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _HeartPainter(selected, Theme.of(context).colorScheme.outline),
  );
}

class _HeartPainter extends CustomPainter {
  const _HeartPainter(this.selected, this.outline);
  final bool selected;
  final Color outline;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 32, size.height / 32);
    final heart = Path()
      ..moveTo(16, 28)
      ..cubicTo(14, 28, 2, 19, 2, 11)
      ..cubicTo(2, 3, 11, 1, 16, 8)
      ..cubicTo(21, 1, 30, 3, 30, 11)
      ..cubicTo(30, 18, 18, 28, 16, 28)
      ..close();
    if (selected) {
      canvas.drawPath(
        heart,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xffffec8c), Color(0xffffc333)],
          ).createShader(const Rect.fromLTWH(0, 0, 32, 32)),
      );
    }
    canvas.drawPath(
      heart,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = selected ? const Color(0xffb97306) : outline,
    );
    if (selected) {
      canvas.drawPath(
        Path()
          ..moveTo(6.5, 11)
          ..quadraticBezierTo(7, 8, 10, 8),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.4
          ..strokeCap = StrokeCap.round
          ..color = Colors.white,
      );
    }
  }

  @override
  bool shouldRepaint(_HeartPainter old) =>
      old.selected != selected || old.outline != outline;
}

class FavoriteButton extends StatefulWidget {
  const FavoriteButton(this.school, {super.key, this.detail = false});
  final Institution school;
  final bool detail;
  @override
  State<FavoriteButton> createState() => _FavoriteButtonState();
}

class _FavoriteButtonState extends State<FavoriteButton> {
  bool busy = false;
  @override
  Widget build(BuildContext context) {
    final store = SchoolFavorites.instance;
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) => FutureBuilder<SharedPreferences>(
        future: store.ready,
        builder: (context, snapshot) => ListenableBuilder(
          listenable: store,
          builder: (context, _) {
            final user = auth.currentUser;
            final saved =
                user != null &&
                snapshot.hasData &&
                store.contains(snapshot.data!, user.id, widget.school);
            return IconButton(
              tooltip: saved ? '찜 해제' : '찜하기',
              style: IconButton.styleFrom(
                minimumSize: const Size.square(48),
                backgroundColor: widget.detail && saved
                    ? const Color(0xfffff3c9)
                    : null,
              ),
              onPressed: busy || !snapshot.hasData
                  ? null
                  : () async {
                      setState(() => busy = true);
                      try {
                        if (auth.currentUser == null) {
                          await Navigator.push<void>(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const LoginScreen(),
                            ),
                          );
                        }
                        final active = auth.currentUser;
                        if (mounted && active != null) {
                          await store.toggle(active.id, widget.school);
                        }
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('찜목록을 변경하지 못했어요. 다시 시도해주세요.'),
                            ),
                          );
                        }
                      } finally {
                        if (mounted) setState(() => busy = false);
                      }
                    },
              icon: FavoriteHeart(
                selected: saved,
                size: widget.detail ? 29 : 23,
              ),
            );
          },
        ),
      ),
    );
  }
}
