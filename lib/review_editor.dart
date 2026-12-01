import 'package:flutter/material.dart';
import 'catalog.dart';
import 'institution_badge.dart';

class ReviewEditor extends StatefulWidget {
  const ReviewEditor({
    super.key,
    required this.institution,
    required this.save,
    this.maxLength = 1000,
  });

  final Institution institution;
  final Future<void> Function(String, String, int?) save;
  final int maxLength;

  @override
  State<ReviewEditor> createState() => _ReviewEditorState();
}

class _ReviewEditorState extends State<ReviewEditor> {
  final _body = TextEditingController();
  String _nickname = '';
  int? _rating;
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
      await widget.save(
        _body.text.trim(),
        _nickname.trim().isEmpty ? '익명 보호자' : _nickname.trim(),
        _rating,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '후기를 저장하지 못했어요. 다시 등록해 주세요.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        backgroundColor: theme.colorScheme.surface,
        appBar: AppBar(
          automaticallyImplyLeading: false,
          centerTitle: false,
          title: const Text(
            '후기 작성',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          actions: [
            IconButton(
              tooltip: '후기 작성 닫기',
              onPressed: _saving ? null : () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(top: 10, bottom: 8),
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: ListTile(
                        leading: InstitutionBadge(
                          widget.institution.type,
                          size: 36,
                        ),
                        title: Text(
                          widget.institution.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        subtitle: Text(widget.institution.type.label),
                      ),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      decoration: const InputDecoration(
                        labelText: '닉네임',
                        hintText: '익명 보호자',
                      ),
                      maxLength: 24,
                      enabled: !_saving,
                      onChanged: (value) => _nickname = value,
                    ),
                    Wrap(
                      children: [
                        for (var score = 1; score <= 5; score++)
                          IconButton(
                            tooltip: '$score점',
                            onPressed: _saving
                                ? null
                                : () => setState(() => _rating = score),
                            icon: Icon(
                              score <= (_rating ?? 0)
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              color: Colors.orange,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '후기 내용',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      key: const Key('review-body'),
                      controller: _body,
                      readOnly: _saving,
                      minLines: MediaQuery.viewInsetsOf(context).bottom > 0
                          ? 3
                          : 7,
                      maxLines: 10,
                      keyboardType: TextInputType.multiline,
                      maxLength: widget.maxLength,
                      onChanged: (_) => setState(() => _error = null),
                      decoration: InputDecoration(
                        hintText: '기관에서의 경험을 들려주세요.',
                        filled: true,
                        fillColor: theme.colorScheme.surfaceContainerLow,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: theme.colorScheme.outlineVariant,
                          ),
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        errorText: _error,
                        errorMaxLines: 2,
                        alignLabelWithHint: true,
                      ),
                    ),
                    Row(
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 7),
                        const Expanded(child: Text('아이와 선생님의 실명은 빼주세요.')),
                      ],
                    ),
                  ],
                ),
              ),
              FilledButton(
                onPressed: _saving || _body.text.trim().isEmpty
                    ? null
                    : _submit,
                child: Text(_saving ? '저장 중…' : '후기 등록'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
