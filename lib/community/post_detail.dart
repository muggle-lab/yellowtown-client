import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'community_push.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import '../town_loading_indicator.dart';

import '../catalog.dart';
import '../confirmation_sheet.dart';
import '../profile_avatar.dart';
import 'community_data.dart';
import 'community_widgets.dart';

// 일반 프로필은 서버에서 이미 모자이크되므로 운영팀만 앱 로고를 사용한다.
const _teamAuthorId = '936a5706-3f35-4685-9840-9f9e46c7e3df';

class _TeamBadge extends StatelessWidget {
  const _TeamBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xFFFFEB98),
      borderRadius: BorderRadius.circular(6),
    ),
    child: const Text(
      '운영자',
      style: TextStyle(
        color: Color(0xFF614300),
        fontSize: 11,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen({
    super.key,
    required this.api,
    required this.post,
    required this.ensureWriter,
    required this.signIn,
    this.verified,
    this.focusCommentId,
  });

  final Future<bool> Function(BuildContext) signIn;
  final CommunityApi api;
  final CommunityPost post;
  final String? focusCommentId;

  /// The user's verified neighborhood in the post's community, if any.
  final Neighborhood? verified;

  /// Returns the user's neighborhood in this community, verifying first
  /// when needed; null when the user stopped.
  final Future<Neighborhood?> Function() ensureWriter;

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  final _target = GlobalKey();
  final _replyTarget = GlobalKey();
  final _scroll = ScrollController();
  double _keyboardHeight = 0;

  GlobalKey? _commentKey(String id) {
    if (widget.focusCommentId == id) return _target;
    return _replyTo?.id == id ? _replyTarget : null;
  }

  void _alignComment() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_focus.hasFocus ||
          _author == null ||
          !_scroll.hasClients) {
        return;
      }
      final reply = _replyTo;
      if (reply != null) {
        final tile = _commentKey(reply.id)?.currentContext;
        if (tile != null) {
          _scroll.position.ensureVisible(
            tile.findRenderObject()!,
            alignment: 1,
          );
        }
        return;
      }
      final end = _scroll.position.maxScrollExtent;
      if (_scroll.offset == end) return;
      _scroll.jumpTo(end);
      // A lazy list refines its estimated extent after laying out the last rows.
      _alignComment();
    });
  }

  bool _focused = false;
  ModalRoute<dynamic>? _route;
  late final StreamSubscription<String> _updates;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final height = MediaQuery.viewInsetsOf(context).bottom;
    if (height > _keyboardHeight) _alignComment();
    _keyboardHeight = height;
    _route = ModalRoute.of(context);
    if (_route != null) ActivePost.routes[_route!] = _post.id;
  }

  void _focusTarget() {
    if (_focused || widget.focusCommentId == null) return;
    _focused = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = _target.currentContext;
      if (target == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('더 이상 볼 수 없는 댓글이에요.')));
      } else {
        Scrollable.ensureVisible(
          target,
          alignment: 0.4,
          duration: const Duration(milliseconds: 300),
        );
      }
    });
  }

  final _input = TextEditingController();
  final _focus = FocusNode();
  late Neighborhood? _author = widget.verified;
  List<CommunityComment>? _comments;
  bool _failed = false;
  bool _sending = false;
  CommunityComment? _replyTo;

  CommunityPost get _post => widget.post;
  final _photos = <String, ImageProvider>{};

  Future<void> _loadPhotos(List<CommunityComment> comments) async {
    final authors = {_post.authorId, for (final c in comments) c.authorId}
      ..remove(_teamAuthorId)
      ..remove(widget.api.currentUserId)
      ..removeAll(_photos.keys);
    if (authors.isEmpty) return;
    final photos = await withoutLoadingOverlay(
      () => widget.api.authorPhotos(_post.id, authors),
    );
    if (mounted && photos.isNotEmpty) setState(() => _photos.addAll(photos));
  }

  Widget _avatar(String authorId, double size) {
    if (authorId == _teamAuthorId) {
      return AvatarImage(
        image: const AssetImage('assets/community-team.png'),
        size: size,
      );
    }
    final user = widget.api.profileUser;
    if (user?.id == authorId) {
      return ProfileAvatar(user: user, size: size, blur: true);
    }
    return AvatarImage(image: _photos[authorId], size: size, blur: true);
  }

  bool get _mine => _post.authorId == widget.api.currentUserId;

  @override
  void initState() {
    super.initState();
    _updates = communityPush.updates.stream.listen((id) {
      if (mounted && _route?.isCurrent == true && id == _post.id) _load();
    });
    _load();
    _focus.addListener(_alignComment);
    _input.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _updates.cancel();
    ActivePost.routes.remove(_route);
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final comments = await withoutLoadingOverlay(
        () => widget.api.comments(_post),
      );
      if (mounted) {
        setState(() {
          _comments = comments;
          _failed = false;
        });
        _focusTarget();
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
    if (mounted) unawaited(_loadPhotos(_comments ?? const []));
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
    _alignComment();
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
        replyToCommentId: _replyTo?.id,
      );
      if (!mounted) return;
      _input.clear();
      _replyTo = null;
      _focus.unfocus();
      await _load();
      if (mounted) unawaited(communityPush.sync(afterWrite: true));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is PostgrestException && error.code == 'PT429'
                  ? '댓글은 1분에 10개까지 남길 수 있어요.'
                  : '댓글을 남기지 못했어요. 다시 시도해 주세요.',
            ),
          ),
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

  bool _moderating = false;

  Future<void> _moderate({required bool block}) async {
    if (_moderating) return;
    _moderating = true;
    try {
      if (widget.api.currentUserId == null) {
        if (!await widget.signIn(context) || !mounted) return;
        setState(() {});
        if (_mine || widget.api.currentUserId == null) return;
      }
      final confirmed = await showConfirmationSheet(
        context: context,
        title: block ? '이 사용자를 차단할까요?' : '이 게시글을 신고할까요?',
        message: block
            ? '이 사용자의 게시글, 댓글, 후기가 숨겨져요. 계정 관리에서 차단을 해제할 수 있어요.'
            : '욕설, 비방, 개인정보 노출 등 문제가 있는 게시글을 운영팀에 신고해 주세요.',
        action: block ? '차단하기' : '신고하기',
      );
      if (confirmed != true || !mounted) return;
      if (block) {
        await widget.api.blockAuthor(_post);
      } else {
        await widget.api.reportPost(_post);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(block ? '사용자를 차단했어요.' : '신고가 접수됐어요.')),
      );
      if (block && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.pop(context);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            block ? '차단하지 못했어요. 다시 시도해 주세요.' : '신고하지 못했어요. 다시 시도해 주세요.',
          ),
        ),
      );
    } finally {
      _moderating = false;
    }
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
    final showEmpty = !_failed && comments != null && comments.isEmpty;
    final top = comments?.where((c) => c.parentId == null) ?? const [];
    return Scaffold(
      appBar: AppBar(
        backgroundColor: colors.surface,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        actions: [
          PopupMenuButton<void>(
            tooltip: '더보기',
            icon: const Icon(Icons.more_horiz_rounded),
            itemBuilder: (_) => [
              if (_mine)
                PopupMenuItem(onTap: _delete, child: const Text('삭제'))
              else ...[
                PopupMenuItem(
                  onTap: () => _moderate(block: false),
                  child: const Text('신고하기'),
                ),
                PopupMenuItem(
                  onTap: () => _moderate(block: true),
                  child: const Text('사용자 차단'),
                ),
              ],
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: _content(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: Row(
                    children: [
                      _avatar(_post.authorId, 40),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 6,
                              children: [
                                Text(
                                  _post.authorName,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                if (_post.authorId == _teamAuthorId)
                                  const _TeamBadge(),
                              ],
                            ),
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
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
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_post.hasTopicTag || _post.district != null) ...[
                        Wrap(
                          spacing: 4,
                          children: [
                            if (_post.hasTopicTag) TopicTag(_post.topic),
                            if (_post.district != null)
                              TopicTag(_post.district!),
                          ],
                        ),
                        const SizedBox(height: 10),
                      ],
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
                      child: Image(image: photo, fit: BoxFit.cover),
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
                          foregroundColor: colors.onSurfaceVariant,
                        ),
                        icon: Icon(
                          _post.liked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: _post.liked ? brandYellow : null,
                          size: 18,
                        ),
                        label: Text('공감 ${_post.likes}'),
                      ),
                      if (!showEmpty)
                        TextButton.icon(
                          onPressed: () => _startComment(),
                          style: TextButton.styleFrom(
                            foregroundColor: colors.onSurfaceVariant,
                          ),
                          icon: const Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 18,
                          ),
                          label: Text(
                            '댓글 ${comments?.length ?? _post.comments}',
                          ),
                        ),
                    ],
                  ),
                ),
                if (showEmpty)
                  Container(height: 8, color: colors.surfaceContainerLow)
                else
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
                    child: Center(child: TownLoadingIndicator()),
                  )
                else if (showEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                    child: Column(
                      children: [
                        const Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '댓글 0',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          '첫 댓글을 남겨보세요.',
                          style: muted.copyWith(fontSize: 16),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: () => _startComment(),
                          style: FilledButton.styleFrom(
                            backgroundColor: colors.surfaceContainerHigh,
                            foregroundColor: colors.onSurface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(
                            Icons.drive_file_rename_outline,
                            size: 19,
                          ),
                          label: const Text(
                            '댓글 쓰기',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (final c in top) ...[
                  _CommentTile(
                    key: _commentKey(c.id),
                    avatar: _avatar(c.authorId, 34),
                    comment: c,
                    byAuthor: c.authorId == _post.authorId,
                    onReply: () => _startComment(c),
                  ),
                  for (final r in comments!.where((r) => r.parentId == c.id))
                    _CommentTile(
                      key: _commentKey(r.id),
                      avatar: _avatar(r.authorId, 28),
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

  Widget _content({required List<Widget> children}) {
    const padding = EdgeInsets.only(bottom: 16);
    if (widget.focusCommentId == null) {
      return ListView(
        controller: _scroll,
        // Keep the tapped row mounted as the keyboard shrinks the viewport.
        scrollCacheExtent: _replyTo == null
            ? null
            : ScrollCacheExtent.pixels(MediaQuery.sizeOf(context).height),
        padding: padding,
        children: children,
      );
    }
    // An off-screen target must be laid out before ensureVisible can find it.
    return SingleChildScrollView(
      controller: _scroll,
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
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
                  color: slateBlue,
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
    super.key,
    required this.avatar,
    required this.comment,
    required this.onReply,
    this.reply = false,
    this.byAuthor = false,
  });

  final Widget avatar;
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
          avatar,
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
                    if (comment.authorId == _teamAuthorId) const _TeamBadge(),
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
