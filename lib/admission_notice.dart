import 'dart:async';
import 'app_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class AdmissionNotice extends StatefulWidget {
  const AdmissionNotice({super.key});
  @override
  State<AdmissionNotice> createState() => _AdmissionNoticeState();
}

class _AdmissionNoticeState extends State<AdmissionNotice>
    with WidgetsBindingObserver {
  Map<String, dynamic>? notice;
  Timer? refresh;
  Timer? expiry;
  bool active = true;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    refresh?.cancel();
    expiry?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    active = state == AppLifecycleState.resumed;
    refresh?.cancel();
    if (active) _load();
  }

  Future<void> _load() async {
    final request = ++generation;
    try {
      final row = await Supabase.instance.client
          .from('home_notice')
          .select()
          .maybeSingle();
      if (!mounted || request != generation) return;
      expiry?.cancel();
      final end = DateTime.tryParse(row?['ends_at'] as String? ?? '');
      final remaining = end?.difference(DateTime.now());
      setState(() => notice = remaining?.isNegative == true ? null : row);
      if (remaining != null && !remaining.isNegative) {
        expiry = Timer(remaining, () {
          setState(() => notice = null);
          if (active) _load();
        });
      }
    } catch (error) {
      debugPrint('공지 조회 실패: $error');
    } finally {
      if (mounted && active && request == generation) {
        refresh?.cancel();
        refresh = Timer(const Duration(seconds: 30), _load);
      }
    }
  }

  Future<void> _openGuide(BuildContext context, String link) async {
    try {
      // The official link serves a PDF attachment. Use an HTML viewer so
      // Android WebView can display the document inline as well.
      final viewer = link.contains('sse.icees.kr/boardCnts/fileDown.do')
          ? Uri.https('docs.google.com', '/gview', {
              'embedded': '1',
              'url': link,
            })
          : Uri.parse(link);
      if (await launchUrl(viewer, mode: LaunchMode.inAppWebView)) return;
    } on PlatformException {
      // Show the same recovery message when the platform rejects the URL.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('관련 링크를 열 수 없어요.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final row = notice;
    if (row == null) return const SizedBox.shrink();
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = dark ? const Color(0xfffff4ca) : const Color(0xff302e2b);
    final accent = dark ? const Color(0xffffde87) : const Color(0xff775516);
    return Material(
      color: dark ? const Color(0xff403722) : const Color(0xfffff8dc),
      elevation: 3,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => showAppSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (context) {
            final theme = Theme.of(context);
            return SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '공지사항',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: '닫기',
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ],
                    ),
                    Text(
                      row['title'] as String,
                      style: theme.textTheme.titleLarge,
                    ),
                    const SizedBox(height: 20),
                    Text(row['body'] as String),
                    if (row['link'] case final String link) ...[
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: () => _openGuide(context, link),
                        child: Text(
                          row['button_label'] as String? ?? '관련 링크 열기',
                        ),
                      ),
                    ],
                    if (row['source_url'] case final String source) ...[
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => _openGuide(context, source),
                        child: Text('공식 출처 · ${row['source_name']}'),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xffffdf6b),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.campaign_outlined,
                  size: 23,
                  color: Color(0xff624609),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '공지',
                      style: TextStyle(
                        color: accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      row['title'] as String,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, size: 20, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}
