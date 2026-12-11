import 'dart:async';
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
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(builder: (_) => _NoticeDetail(row: row)),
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
            ],
          ),
        ),
      ),
    );
  }
}

class _NoticeDetail extends StatelessWidget {
  const _NoticeDetail({required this.row});
  final Map<String, dynamic> row;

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
    final theme = Theme.of(context);
    final link = row['link'] as String?;
    // 가로 모드에서는 상단 safe area가 0이라 내비바가 화면 끝에 붙는다.
    // 이때만 상단 여백을 넣어 Scaffold가 내비바를 그만큼 내려 그리게 한다.
    final media = MediaQuery.of(context);
    final landscapeTopGap =
        media.orientation == Orientation.landscape && media.padding.top == 0;
    return MediaQuery(
      data: landscapeTopGap
          ? media.copyWith(
              padding: media.padding.copyWith(top: 16),
              viewPadding: media.viewPadding.copyWith(top: 16),
            )
          : media,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          systemOverlayStyle: SystemUiOverlayStyle.dark,
          centerTitle: false,
          titleSpacing: 8,
          title: Text(
            row['title'] as String,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 17,
              height: 1.2,
              fontWeight: FontWeight.w600,
              color: Colors.black87,
            ),
          ),
        ),
        // 하단은 safe area와 버튼 여백을 더하지 않고 둘 중 큰 값만 쓴다.
        body: SafeArea(
          top: false,
          minimum: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                  children: [
                    SelectableText(
                      row['body'] as String,
                      style: theme.textTheme.bodyLarge?.copyWith(height: 1.65),
                    ),
                    if (row['source_url'] case final String source)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () => _openGuide(context, source),
                            child: Text('공식 출처 · ${row['source_name']}'),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (link != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                    ),
                    onPressed: () => _openGuide(context, link),
                    child: Text(row['button_label'] as String? ?? '관련 링크 열기'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
