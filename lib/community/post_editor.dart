import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'community_data.dart';
import 'community_widgets.dart';

const maxPostPhotos = 10;

class PostEditor extends StatefulWidget {
  const PostEditor({
    super.key,
    required this.api,
    required this.author,
    this.initialTitle,
    this.initialTopic,
  });
  final CommunityApi api;
  final Neighborhood author;

  /// Starts the post with a suggested question, e.g. from the home card.
  final String? initialTitle;
  final String? initialTopic;

  @override
  State<PostEditor> createState() => _PostEditorState();
}

class _PostEditorState extends State<PostEditor> {
  late final _title = TextEditingController(text: widget.initialTitle);
  final _body = TextEditingController();
  final _photos = <Uint8List>[];
  late String _topic = postTopics.contains(widget.initialTopic)
      ? widget.initialTopic!
      : postTopics.first;
  late String? _district = widget.author.district;
  bool _saving = false;
  String? _error;

  Community get _community => widget.author.community;

  bool get _ready =>
      _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _title.addListener(() => setState(() {}));
    _body.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _addPhotos() async {
    final left = maxPostPhotos - _photos.length;
    if (left <= 0) return;
    try {
      final files = await ImagePicker().pickMultiImage(
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
        limit: left,
        requestFullMetadata: false,
      );
      final bytes = [
        for (final file in files.take(left)) await file.readAsBytes(),
      ];
      if (mounted) setState(() => _photos.addAll(bytes));
    } catch (e) {
      if (!mounted) return;
      final code = e is PlatformException ? e.code : null;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            code == 'photo_access_denied'
                ? '사진 권한이 꺼져 있어요. 설정에서 사진 접근을 허용해 주세요.'
                : '사진을 불러오지 못했어요.',
          ),
        ),
      );
    }
  }

  Future<void> _submit() async {
    if (_saving || !_ready) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final post = await widget.api.createPost(
        author: widget.author,
        topic: _topic,
        district: _district,
        title: _title.text.trim(),
        body: _body.text.trim(),
        photos: _photos,
      );
      if (mounted) Navigator.pop(context, post);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '글을 올리지 못했어요. 다시 시도해 주세요.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Widget label(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            tooltip: '닫기',
            icon: const Icon(Icons.close_rounded),
            onPressed: _saving ? null : () => Navigator.pop(context),
          ),
          title: const Text(
            '글쓰기',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          actions: [
            TextButton(
              key: const Key('submit-post'),
              onPressed: _ready && !_saving ? _submit : null,
              child: Text(
                '등록',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: _ready && !_saving
                      ? yellowText
                      : colors.outlineVariant,
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: ListView(
                children: [
                  Container(
                    margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: noticeBackground,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.verified_user_rounded,
                          size: 16,
                          color: yellowText,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: widget.author.dong,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                TextSpan(
                                  text:
                                      ' 인증 완료 · ${_community.name} 커뮤니티에 올라가요',
                                ),
                              ],
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              color: noticeAccent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  label('주제'),
                  PillRow(
                    children: [
                      for (final t in postTopics)
                        Pill(
                          label: t,
                          selected: _topic == t,
                          selectedStyle: PillStyle.yellow,
                          onTap: () => setState(() => _topic = t),
                        ),
                    ],
                  ),
                  if (_community.hasDistricts) ...[
                    label('지역'),
                    PillRow(
                      children: [
                        Pill(
                          label: '${_community.name} 전체',
                          selected: _district == null,
                          onTap: () => setState(() => _district = null),
                        ),
                        for (final d in _community.districts)
                          Pill(
                            label: d,
                            selected: _district == d,
                            onTap: () => setState(() => _district = d),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      key: const Key('post-title'),
                      controller: _title,
                      maxLength: 60,
                      textInputAction: TextInputAction.next,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                      decoration: const InputDecoration(
                        hintText: '제목',
                        counterText: '',
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  Divider(
                    indent: 16,
                    endIndent: 16,
                    color: colors.outlineVariant,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      key: const Key('post-body'),
                      controller: _body,
                      maxLength: 4000,
                      minLines: 8,
                      maxLines: null,
                      style: const TextStyle(fontSize: 16, height: 1.5),
                      decoration: const InputDecoration(
                        hintText: '동네 이웃에게 묻거나 나누고 싶은 이야기를 적어 주세요.',
                        counterText: '',
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _error!,
                        style: TextStyle(color: colors.error),
                      ),
                    ),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                height: 88,
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: colors.outlineVariant)),
                ),
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  children: [
                    InkWell(
                      key: const Key('add-photos'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: _photos.length < maxPostPhotos ? _addPhotos : null,
                      child: Container(
                        width: 64,
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.photo_camera_outlined,
                              color: colors.onSurfaceVariant,
                            ),
                            Text(
                              '${_photos.length}/$maxPostPhotos',
                              style: TextStyle(
                                fontSize: 12,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    for (final (i, photo) in _photos.indexed)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.memory(
                                photo,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                              ),
                            ),
                            Positioned(
                              top: -6,
                              right: -6,
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => _photos.removeAt(i)),
                                child: const CircleAvatar(
                                  radius: 10,
                                  backgroundColor: Colors.black87,
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_photos.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(left: 12),
                        child: Center(
                          child: Text(
                            '사진은 $maxPostPhotos장까지 올릴 수 있어요',
                            style: TextStyle(
                              fontSize: 13,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
