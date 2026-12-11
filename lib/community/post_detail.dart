import 'package:flutter/material.dart';

import '../confirmation_sheet.dart';
import 'community_data.dart';
import 'community_widgets.dart';

class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen({
    super.key,
    required this.api,
    required this.post,
    required this.ensureWriter,
    this.verified,
  });

  final CommunityApi api;
  final CommunityPost post;

  /// The user's verified neighborhood in the post's community, if any.
  final Neighborhood? verified;

  /// Returns the user's neighborhood in this community, verifying first
  /// when needed; null when the user stopped.
  final Future<Neighborhood?> Function() ensureWriter;

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  late Neighborhood? _author = widget.verified;
  List<CommunityComment>? _comments;
  bool _failed = false;
  bool _sending = false;
  CommunityComment? _replyTo;

  CommunityPost get _post => widget.post;
  bool get _mine => _post.authorId == widget.api.currentUserId;

  @override
  void initState() {
    super.initState();
    _load();
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final comments = await widget.api.comments(_post);
      if (mounted) {
        setState(() {
          _comments = comments;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<Neighborhood?> _writer() async {
    if (_author != null) return _author;
    _focus.unfocus();
    final author = await widget.ensureWriter();
    if (mounted && author != null) setState(() => _author = author);
    return author;
  }

  Future<void> _startComment([CommunityComment? replyTo]) async {
    if (await _writer() == null || !mounted) return;
    setState(() => _replyTo = replyTo);
    _focus.requestFocus();
  }

  Future<void> _send() async {
    final body = _input.text.trim();
    final author = _author;
    if (body.isEmpty || author == null || _sending) return;
    setState(() => _sending = true);
    try {
      await widget.api.addComment(
        _post,
        author: author,
        body: body,
        parentId: _replyTo?.parentId ?? _replyTo?.id,
      );
      _input.clear();
      _replyTo = null;
      _focus.unfocus();
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('댓글을 남기지 못했어요. 다시 시도해 주세요.')),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _toggleLike() async {
    if (await _writer() == null || !mounted) return;
    try {
      await widget.api.setLiked(_post, !_post.liked);
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _delete() async {
    final confirmed = await showConfirmationSheet(
      context: context,
      title: '글을 삭제할까요?',
      message: '삭제한 글과 댓글은 되돌릴 수 없어요.',
      action: '삭제',
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.api.deletePost(_post);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('글을 삭제하지 못했어요.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final muted = TextStyle(fontSize: 13, color: colors.onSurfaceVariant);
    final comments = _comments;
    final top = comments?.where((c) => c.parentId == null) ?? const [];
    return Scaffold(
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        actions: [
          if (_mine)
            PopupMenuButton<void>(
              tooltip: '더보기',
              icon: const Icon(Icons.more_horiz_rounded),
              itemBuilder: (_) => [
                PopupMenuItem(onTap: _delete, child: const Text('삭제')),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Row(
                    children: [
                      NameAvatar(_post.authorName, size: 40),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _post.authorName,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Row(
                            children: [
                              DongBadge(_post.dong),
                              Text(
                                ' · ${timeAgo(_post.createdAt)}',
                                style: muted,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 4,
                        children: [
                          TopicTag(_post.topic),
                          if (_post.district != null) TopicTag(_post.district!),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _post.title,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SelectableText(
                        _post.body,
                        style: const TextStyle(fontSize: 16, height: 1.6),
                      ),
                    ],
                  ),
                ),
                for (final photo in _post.photos)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(photo, fit: BoxFit.cover),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 4),
                  child: Row(
                    children: [
                      TextButton.icon(
                        key: const Key('like-post'),
                        onPressed: _toggleLike,
                        style: TextButton.styleFrom(
                          foregroundColor: _post.liked
                              ? yellowText
                              : colors.onSurfaceVariant,
                        ),
                        icon: Icon(
                          _post.liked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 18,
                        ),
                        label: Text('공감 ${_post.likes}'),
                      ),
                      TextButton.icon(
                        onPressed: () => _startComment(),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.onSurfaceVariant,
                        ),
                        icon: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 18,
                        ),
                        label: Text('댓글 ${comments?.length ?? _post.comments}'),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: colors.outlineVariant),
                if (_failed)
                  Center(
                    child: TextButton(
                      onPressed: _load,
                      child: const Text('댓글을 불러오지 못했어요. 다시 시도'),
                    ),
                  )
                else if (comments == null)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (comments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      '첫 댓글을 남겨 보세요.',
                      textAlign: TextAlign.center,
                      style: muted,
                    ),
                  ),
                for (final c in top) ...[
                  _CommentTile(
                    comment: c,
                    byAuthor: c.authorId == _post.authorId,
                    onReply: () => _startComment(c),
                  ),
                  for (final r in comments!.where((r) => r.parentId == c.id))
                    _CommentTile(
                      comment: r,
                      reply: true,
                      byAuthor: r.authorId == _post.authorId,
                      onReply: () => _startComment(r),
                    ),
                ],
              ],
            ),
          ),
          _inputBar(colors),
        ],
      ),
    );
  }

  Widget _inputBar(ColorScheme colors) => DecoratedBox(
    decoration: BoxDecoration(
      color: colors.surface,
      border: Border(top: BorderSide(color: colors.outlineVariant)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_replyTo != null)
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 6),
                child: Row(
                  children: [
                    Text(
                      '${_replyTo!.authorName}님에게 답글',
                      style: TextStyle(
                        fontSize: 13,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => setState(() => _replyTo = null),
                      child: Icon(
                        Icons.close_rounded,
                        size: 18,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('comment-input'),
                    controller: _input,
                    focusNode: _focus,
                    readOnly: _author == null,
                    onTap: _author == null ? () => _startComment() : null,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 1000,
                    decoration: InputDecoration(
                      hintText: '댓글을 남겨 주세요',
                      counterText: '',
                      isDense: true,
                      filled: true,
                      fillColor: colors.surfaceContainerLow,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 11,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('send-comment'),
                  tooltip: '댓글 보내기',
                  color: yellowText,
                  onPressed: _input.text.trim().isEmpty || _sending
                      ? null
                      : _send,
                  icon: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.onReply,
    this.reply = false,
    this.byAuthor = false,
  });

  final CommunityComment comment;
  final VoidCallback onReply;
  final bool reply;
  final bool byAuthor;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(
      fontSize: 12.5,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(reply ? 56 : 16, 14, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          NameAvatar(comment.authorName, size: reply ? 28 : 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 4,
                  children: [
                    Text(
                      comment.authorName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    DongBadge(comment.dong, fontSize: 12.5),
                    Text(
                      [
                        if (byAuthor) '작성자',
                        timeAgo(comment.createdAt),
                      ].map((s) => '· $s').join(' '),
                      style: muted,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(comment.body, style: const TextStyle(fontSize: 15)),
                GestureDetector(
                  onTap: onReply,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      '답글 달기',
                      style: muted.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
