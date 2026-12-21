import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:flutter/material.dart';
import 'catalog.dart';
import 'package:flutter/services.dart';

class ReviewEditor extends StatefulWidget {
  const ReviewEditor({
    super.key,
    required this.institution,
    required this.save,
    this.initialBody,
    this.initialRating,
    this.maxLength = 1000,
  });

  final String? initialBody;
  final int? initialRating;
  final Institution institution;
  final Future<void> Function(String, int?) save;
  final int maxLength;

  @override
  State<ReviewEditor> createState() => _ReviewEditorState();
}

class _ReviewEditorState extends State<ReviewEditor> {
  late final _body = TextEditingController(text: widget.initialBody);
  late int? _rating = widget.initialRating;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || _body.text.trim().isEmpty) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(_body.text.trim(), _rating);
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error is PostgrestException && error.code == 'PT429'
            ? '후기는 24시간에 5개까지 작성할 수 있어요.'
            : '후기를 저장하지 못했어요. 다시 등록해 주세요.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    const background = Colors.white;
    const muted = Color(0xff646b75);
    final institution = widget.institution;
    final district = RegExp(
      r'[가-힣0-9]+(?:동|구)(?=\s|\)|,|$)',
    ).firstMatch(institution.fullAddress)?.group(0);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final theme = ThemeData(
      brightness: Brightness.light,
      fontFamily: 'WantedSans',
      colorScheme: const ColorScheme.light(
        primary: onBrandYellow,
        surface: background,
      ),
    );
    return Theme(
      data: theme,
      child: PopScope(
        canPop: !_saving,
        child: Scaffold(
          backgroundColor: background,
          appBar: AppBar(
            backgroundColor: background,
            surfaceTintColor: Colors.transparent,
            systemOverlayStyle: SystemUiOverlayStyle.dark,
            centerTitle: true,
            title: Text(
              widget.initialBody == null ? '후기 작성' : '후기 수정',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            leading: IconButton(
              tooltip: widget.initialBody == null ? '후기 작성 닫기' : '후기 수정 닫기',
              onPressed: _saving ? null : () => Navigator.pop(context),
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
            ),
          ),
          body: SafeArea(
            top: false,
            bottom: false,
            child: LayoutBuilder(
              builder: (context, constraints) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                        children: [
                          Center(
                            child: CircleAvatar(
                              radius: 42,
                              backgroundColor: const Color(0xfffff6ce),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Image.asset(
                                  'assets/kindergarten-marker.png',
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            institution.name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            [
                              if (district != null) district,
                              institution.type.label,
                            ].join(' · '),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: muted),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            alignment: WrapAlignment.center,
                            children: [
                              for (var score = 1; score <= 5; score++)
                                IconButton(
                                  tooltip: '$score점',
                                  onPressed: _saving
                                      ? null
                                      : () => setState(() => _rating = score),
                                  padding: EdgeInsets.zero,
                                  iconSize: 48,
                                  icon: Icon(
                                    Icons.star_rounded,
                                    color: score <= (_rating ?? 0)
                                        ? brandYellow
                                        : const Color(0xffd4d8de),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 34),
                          const Text.rich(
                            TextSpan(
                              text: '내용 입력 ',
                              children: [
                                TextSpan(
                                  text: '*',
                                  style: TextStyle(color: Color(0xff846500)),
                                ),
                              ],
                            ),
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: keyboardOpen
                                ? 150
                                : (constraints.maxHeight * .32).clamp(
                                    180.0,
                                    320.0,
                                  ),
                            child: TextField(
                              key: const Key('review-body'),
                              controller: _body,
                              readOnly: _saving,
                              expands: true,
                              minLines: null,
                              maxLines: null,
                              textAlignVertical: TextAlignVertical.top,
                              maxLength: widget.maxLength,
                              onChanged: (_) => setState(() => _error = null),
                              decoration: InputDecoration(
                                counterText: '',
                                hintText: '기관에서의 경험을 들려주세요.',
                                hintStyle: const TextStyle(color: muted),
                                contentPadding: const EdgeInsets.all(16),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  borderSide: const BorderSide(
                                    color: Color(0xffb7bec7),
                                  ),
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                errorText: _error,
                                errorMaxLines: 2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 22),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                          backgroundColor: brandYellow,
                          foregroundColor: onBrandYellow,
                          disabledBackgroundColor: const Color(0xffe6e8eb),
                          disabledForegroundColor: const Color(0xff696f78),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: _saving || _body.text.trim().isEmpty
                            ? null
                            : _submit,
                        child: Text(
                          _saving
                              ? '저장 중…'
                              : widget.initialBody == null
                              ? '작성 완료'
                              : '수정 완료',
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    if (!keyboardOpen)
                      ColoredBox(
                        color: const Color(0xfff5f6f8),
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  '후기 유의사항',
                                  style: TextStyle(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '아이와 선생님의 실명은 빼주세요.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
