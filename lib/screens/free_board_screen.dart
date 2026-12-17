import 'dart:async';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../main.dart';
import '../services/firebase_service.dart';
import '../widgets/webcam_hub_view.dart';

// -------------------------------------------------------------
// 💬 자유게시판 데이터 모델 (게시글 / 댓글)
// -------------------------------------------------------------
class FreePost {
  final String id;
  final String authorUid;
  final String authorName;
  final bool isAnonymous;
  final String title;
  final String content;
  final List<String> imageUrls;
  final int commentCount;
  final int viewCount;
  final int likeCount;
  final List<String> likedUserIds;
  final int reportCount;
  final bool isBlinded;
  final List<String> reportedUserIds;
  final DateTime createdAt;

  const FreePost({
    required this.id,
    required this.authorUid,
    required this.authorName,
    this.isAnonymous = false,
    required this.title,
    required this.content,
    this.imageUrls = const [],
    this.commentCount = 0,
    this.viewCount = 0,
    this.likeCount = 0,
    this.likedUserIds = const [],
    this.reportCount = 0,
    this.isBlinded = false,
    this.reportedUserIds = const [],
    required this.createdAt,
  });

  bool get isMine => gCurrentUser != null && authorUid.isNotEmpty && authorUid == gCurrentUser!.id;
  bool get shouldHide => isBlinded || reportCount >= 3;
  String get displayAuthorName => isAnonymous ? '익명의라이더' : (authorName.isNotEmpty ? authorName : '라이더');

  /// ❤️ 현재 로그인 사용자가 이 글에 좋아요를 눌렀는지
  bool get isLikedByMe {
    final uid = gCurrentUser?.id ?? '';
    return uid.isNotEmpty && likedUserIds.contains(uid);
  }
}

/// 게시판 목록용 짧은 숫자 표기 (1234 → 1.2천, 12000 → 1.2만)
String formatFreeBoardCount(int n) {
  if (n >= 10000) {
    final v = n / 10000;
    return '${v >= 10 ? v.toStringAsFixed(0) : v.toStringAsFixed(1).replaceAll('.0', '')}만';
  }
  if (n >= 1000) {
    return '${(n / 1000).toStringAsFixed(1).replaceAll('.0', '')}천';
  }
  return '$n';
}

class FreeComment {
  final String id;
  final String authorUid;
  final String authorName;
  final bool isAnonymous;
  final String content;
  final String? parentCommentId;
  final String? replyToAuthorName;
  final bool isDeleted;
  final int reportCount;
  final bool isBlinded;
  final List<String> reportedUserIds;
  final DateTime createdAt;

  const FreeComment({
    required this.id,
    required this.authorUid,
    required this.authorName,
    this.isAnonymous = false,
    required this.content,
    this.parentCommentId,
    this.replyToAuthorName,
    this.isDeleted = false,
    this.reportCount = 0,
    this.isBlinded = false,
    this.reportedUserIds = const [],
    required this.createdAt,
  });

  bool get isMine => gCurrentUser != null && authorUid.isNotEmpty && authorUid == gCurrentUser!.id;
  bool get shouldHide => isBlinded || reportCount >= 3;
  bool get isReply => parentCommentId != null && parentCommentId!.isNotEmpty;
  String get displayAuthorName => isAnonymous ? '익명의라이더' : (authorName.isNotEmpty ? authorName : '라이더');
}

/// 🧵 댓글 1개와 그 아래에 달린 대댓글(답글) 묶음
class FreeCommentThread {
  final FreeComment? parent;
  final List<FreeComment> replies;

  const FreeCommentThread({
    required this.parent,
    required this.replies,
  });
}

/// 댓글 목록을 원댓글 + 대댓글(1단계 중첩) 스레드 순으로 정리합니다.
/// - 삭제된 원댓글에 대댓글이 없으면 스레드 자체를 생략합니다.
/// - 원댓글이 유실되었더라도 대댓글이 남아있으면 삭제된 원댓글 헤더 아래에 안전하게 노출합니다.
List<FreeCommentThread> groupFreeComments(List<FreeComment> comments) {
  final sorted = List<FreeComment>.from(comments)
    ..sort((a, b) => a.createdAt.compareTo(b.createdAt));

  final parents = <FreeComment>[];
  final repliesByParent = <String, List<FreeComment>>{};

  for (final c in sorted) {
    if (c.isReply) {
      repliesByParent.putIfAbsent(c.parentCommentId!, () => []).add(c);
    } else {
      parents.add(c);
    }
  }

  final threads = <FreeCommentThread>[];
  final consumedParentIds = <String>{};

  for (final p in parents) {
    final childReplies = repliesByParent[p.id] ?? const <FreeComment>[];
    consumedParentIds.add(p.id);
    if (p.isDeleted && childReplies.isEmpty) continue;
    threads.add(FreeCommentThread(parent: p, replies: childReplies));
  }

  // 원댓글 문서가 이미 삭제되었으나 대댓글이 남아 있는 경우
  for (final entry in repliesByParent.entries) {
    if (consumedParentIds.contains(entry.key) || entry.value.isEmpty) continue;
    threads.add(FreeCommentThread(parent: null, replies: entry.value));
  }

  return threads;
}

String formatFreeBoardTimeAgo(DateTime dt) {
  final diff = DateTime.now().difference(dt);
  if (diff.inSeconds < 60) return '방금 전';
  if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
  if (diff.inHours < 24) return '${diff.inHours}시간 전';
  if (diff.inDays < 7) return '${diff.inDays}일 전';
  return '${dt.month}/${dt.day}';
}

// -------------------------------------------------------------
// 🏔️ 탭 4: 라운지 허브 (스키장 정보 | 자유게시판)
// -------------------------------------------------------------
class LoungeHubScreen extends StatefulWidget {
  final int initialSubTabIndex;
  final int subTabTick;
  final ValueChanged<int>? onSubTabChanged;

  const LoungeHubScreen({
    super.key,
    this.initialSubTabIndex = 0,
    this.subTabTick = 0,
    this.onSubTabChanged,
  });

  @override
  State<LoungeHubScreen> createState() => _LoungeHubScreenState();
}

class _LoungeHubScreenState extends State<LoungeHubScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: kLoungeTabCount,
      vsync: this,
      initialIndex: widget.initialSubTabIndex.clamp(0, kLoungeTabCount - 1),
    );
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        widget.onSubTabChanged?.call(_tabController.index);
      }
    });
    gWebcamHubFocusRequest.addListener(_handleWebcamFocusRequest);
  }

  /// 스키장 상세의 '웹캠 보기' → 웹캠 탭으로 전환 (스키장 선택은 WebcamHubView가 처리)
  void _handleWebcamFocusRequest() {
    if (gWebcamHubFocusRequest.value == null || !mounted) return;
    if (_tabController.index != kLoungeTabWebcam) {
      _tabController.animateTo(kLoungeTabWebcam);
    }
  }

  @override
  void didUpdateWidget(covariant LoungeHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.subTabTick != oldWidget.subTabTick) {
      final target = widget.initialSubTabIndex.clamp(0, kLoungeTabCount - 1);
      if (_tabController.index != target) {
        _tabController.animateTo(target);
      }
    }
  }

  @override
  void dispose() {
    gWebcamHubFocusRequest.removeListener(_handleWebcamFocusRequest);
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.landscape_rounded,
                color: Color(0xFF2563EB),
                size: 20,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              '라운지',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 20,
                letterSpacing: -0.5,
                color: Colors.black87,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
              decoration: BoxDecoration(
                color: const Color(0xFF2563EB),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                '스키장 · 소통',
                style: TextStyle(fontSize: 10.5, color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: Colors.grey.shade200, width: 1)),
            ),
            child: TabBar(
              controller: _tabController,
              labelColor: const Color(0xFF2563EB),
              unselectedLabelColor: Colors.grey.shade600,
              indicatorColor: const Color(0xFF2563EB),
              indicatorWeight: 3,
              labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              tabs: const [
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.landscape_rounded, size: 17),
                      SizedBox(width: 5),
                      Text('스키장 정보'),
                    ],
                  ),
                ),
                Tab(
                  key: ValueKey('lounge_tab_webcam'),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.videocam_rounded, size: 17),
                      SizedBox(width: 5),
                      Text('웹캠'),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.forum_rounded, size: 16),
                      SizedBox(width: 5),
                      Text('자유게시판'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          ResortInfoScreen(embeddedInHub: true),
          WebcamHubView(),
          FreeBoardTabView(),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------
// 💬 자유게시판 목록 탭 뷰
// -------------------------------------------------------------
class FreeBoardTabView extends StatefulWidget {
  final Stream<List<FreePost>>? customPostsStream;

  const FreeBoardTabView({super.key, this.customPostsStream});

  @override
  State<FreeBoardTabView> createState() => _FreeBoardTabViewState();
}

class _FreeBoardTabViewState extends State<FreeBoardTabView> {
  Stream<List<FreePost>>? _postsStream;

  @override
  void initState() {
    super.initState();
    _postsStream = widget.customPostsStream ?? AppFirebaseService.instance.streamFreePosts();
  }

  bool _isVisiblePost(FreePost post) {
    if (post.shouldHide) return false;
    if (post.isMine) return true;
    if (post.authorUid.isNotEmpty &&
        (gCurrentUser?.isUserBlocked(post.authorUid, uid: post.authorUid) ?? false)) {
      return false;
    }
    if (!post.isAnonymous && (gCurrentUser?.isUserBlocked(post.authorName) ?? false)) {
      return false;
    }
    return true;
  }

  void _openWriteScreen() {
    if (!ensureUserLoggedIn(context, actionName: '자유게시판 글 작성')) return;
    if (checkUserSanctionAndAlert(context)) return;

    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const WriteFreePostScreen()),
    ).then((created) {
      if (created == true && mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'free_board_write_fab',
        onPressed: _openWriteScreen,
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.edit_rounded, size: 19),
        label: const Text('글쓰기', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: ValueListenableBuilder<UserProfile?>(
        valueListenable: gCurrentUserNotifier,
        builder: (context, _, _) {
          return StreamBuilder<List<FreePost>>(
            stream: _postsStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final allPosts = snapshot.data ?? [];
              final posts = allPosts.where(_isVisiblePost).toList();

              return CustomScrollView(
                physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                slivers: [
                  CupertinoSliverRefreshControl(
                    refreshTriggerPullDistance: 60,
                    refreshIndicatorExtent: 45,
                    onRefresh: () async {
                      unawaited(HapticFeedback.lightImpact());
                      if (mounted) setState(() {});
                    },
                  ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.photo_camera_outlined, color: Color(0xFF2563EB), size: 18),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '슬로프 인증샷, 장비 이야기, 시즌 잡담을 자유롭게 나눠보세요! (사진 최대 3장 첨부 가능)',
                                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700, height: 1.35),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (posts.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.forum_outlined, size: 48, color: Colors.grey.shade300),
                              const SizedBox(height: 12),
                              Text(
                                '아직 등록된 게시글이 없어요',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '오늘의 슬로프 사진이나 라이딩 이야기로\n자유게시판 첫 글을 남겨보세요!',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13, color: Colors.grey.shade500, height: 1.45),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton.icon(
                                onPressed: _openWriteScreen,
                                icon: const Icon(Icons.edit_rounded, size: 17),
                                label: const Text('첫 글 작성하기', style: TextStyle(fontWeight: FontWeight.bold)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF2563EB),
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 92),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) => _buildPostCard(posts[index]),
                          childCount: posts.length,
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildPostCard(FreePost post) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200, width: 1.1),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => FreePostDetailScreen(post: post)),
          ).then((_) {
            if (mounted) setState(() {});
          });
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 작성자 · 시간 · 댓글 수
              Row(
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: post.isAnonymous
                        ? Colors.grey.shade200
                        : const Color(0xFF2563EB).withValues(alpha: 0.12),
                    child: Icon(
                      post.isAnonymous ? Icons.visibility_off_rounded : Icons.person_rounded,
                      size: 14,
                      color: post.isAnonymous ? Colors.grey.shade600 : const Color(0xFF2563EB),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      post.displayAuthorName,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.grey.shade800,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '· ${formatFreeBoardTimeAgo(post.createdAt)}',
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
                  ),
                  const Spacer(),
                  if (post.imageUrls.isNotEmpty) ...[
                    Icon(Icons.photo_outlined, size: 14, color: Colors.grey.shade500),
                    const SizedBox(width: 3),
                    Text(
                      '${post.imageUrls.length}',
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Icon(Icons.visibility_outlined, size: 14, color: Colors.grey.shade500),
                  const SizedBox(width: 3),
                  Text(
                    formatFreeBoardCount(post.viewCount),
                    key: ValueKey('free_post_view_count_${post.id}'),
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 10),
                  Icon(
                    post.isLikedByMe ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    size: 14,
                    color: post.isLikedByMe ? const Color(0xFFEF4444) : Colors.grey.shade500,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    formatFreeBoardCount(post.likeCount),
                    key: ValueKey('free_post_like_count_${post.id}'),
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 10),
                  Icon(Icons.chat_bubble_outline_rounded, size: 14, color: Colors.grey.shade500),
                  const SizedBox(width: 3),
                  Text(
                    '${post.commentCount}',
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 제목
              Text(
                post.title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.black87,
                  height: 1.3,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 5),

              // 본문 미리보기
              Text(
                post.content,
                style: TextStyle(fontSize: 13.5, color: Colors.grey.shade700, height: 1.45),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),

              // 첨부 사진 썸네일 미리보기 (최대 3장)
              if (post.imageUrls.isNotEmpty) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 92,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: post.imageUrls.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, idx) {
                      return ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.network(
                          post.imageUrls[idx],
                          width: 92,
                          height: 92,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            width: 92,
                            height: 92,
                            color: Colors.grey.shade200,
                            child: Icon(Icons.broken_image_outlined, color: Colors.grey.shade400),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// ✍️ 자유게시판 글 작성 화면 (사진 최대 3장 + 익명 + 안전 필터)
// -------------------------------------------------------------
class WriteFreePostScreen extends StatefulWidget {
  const WriteFreePostScreen({super.key});

  @override
  State<WriteFreePostScreen> createState() => _WriteFreePostScreenState();
}

class _WriteFreePostScreenState extends State<WriteFreePostScreen> {
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final ImagePicker _picker = ImagePicker();
  final List<_PickedPhoto> _photos = [];
  bool _isAnonymous = false;
  bool _isSubmitting = false;

  static const int _maxPhotos = 3;

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    final remaining = _maxPhotos - _photos.length;
    if (remaining <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('사진은 최대 3장까지 첨부할 수 있습니다.')),
      );
      return;
    }

    try {
      final pickedList = await _picker.pickMultiImage(
        imageQuality: 78,
        maxWidth: 1440,
      );
      if (pickedList.isEmpty) return;

      final toAdd = pickedList.take(remaining);
      final loaded = <_PickedPhoto>[];
      for (final xfile in toAdd) {
        final bytes = await xfile.readAsBytes();
        loaded.add(_PickedPhoto(bytes: bytes, name: xfile.name));
      }
      if (mounted) {
        setState(() {
          _photos.addAll(loaded);
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('사진을 불러오지 못했습니다: $e')),
      );
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();

    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('제목을 입력해 주세요.')),
      );
      return;
    }
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('내용을 입력해 주세요.')),
      );
      return;
    }

    final badTitle = ContentFilterService.validate(title);
    if (badTitle != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red.shade700, content: Text(badTitle)),
      );
      return;
    }
    final badContent = ContentFilterService.validate(content);
    if (badContent != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red.shade700, content: Text(badContent)),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final uploadedUrls = <String>[];
      for (int i = 0; i < _photos.length; i++) {
        final photo = _photos[i];
        final url = await AppFirebaseService.instance.uploadFreeBoardImageBytes(
          photo.bytes,
          'photo_${i}_${photo.name.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '')}',
        );
        if (url != null && url.isNotEmpty) {
          uploadedUrls.add(url);
        }
      }

      if (_photos.isNotEmpty && uploadedUrls.isEmpty) {
        if (mounted) {
          setState(() => _isSubmitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('사진 업로드에 실패했습니다. 잠시 후 다시 시도해 주세요.')),
          );
        }
        return;
      }

      await AppFirebaseService.instance.createFreePost(
        title: title,
        content: content,
        imageUrls: uploadedUrls,
        isAnonymous: _isAnonymous,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF059669),
          content: Text('게시글이 등록되었습니다! 💬'),
        ),
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('게시글 등록 중 오류가 발생했습니다: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text(
          '자유게시판 글쓰기',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.black87),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: _isSubmitting ? null : _submit,
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                disabledBackgroundColor: Colors.grey.shade300,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('등록', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 제목
            TextField(
              controller: _titleController,
              maxLength: 60,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                hintText: '제목을 입력하세요',
                hintStyle: TextStyle(color: Colors.grey.shade400, fontWeight: FontWeight.w500),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
                ),
                counterText: '',
              ),
            ),
            const SizedBox(height: 14),

            // 본문
            TextField(
              controller: _contentController,
              maxLines: 8,
              maxLength: 1000,
              style: const TextStyle(fontSize: 14.5, height: 1.5),
              decoration: InputDecoration(
                hintText: '슬로프 후기, 장비 질문, 시즌 소식 등 자유롭게 이야기를 나눠보세요.\n(비속어, 광고, 불법 유료 강습 홍보는 자동 차단됩니다.)',
                hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 13.5, height: 1.45),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: Colors.grey.shade300),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 14),

            // 사진 첨부 영역 (최대 3장)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '사진 첨부 (${_photos.length}/$_maxPhotos)',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                ),
                OutlinedButton.icon(
                  onPressed: (_isSubmitting || _photos.length >= _maxPhotos) ? null : _pickImages,
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                  label: const Text('사진 추가', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF2563EB),
                    side: const BorderSide(color: Color(0xFF2563EB)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  ),
                ),
              ],
            ),
            if (_photos.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 104,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _photos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, idx) {
                    return Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(
                            _photos[idx].bytes,
                            width: 104,
                            height: 104,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: GestureDetector(
                            onTap: _isSubmitting
                                ? null
                                : () => setState(() => _photos.removeAt(idx)),
                            child: Container(
                              padding: const EdgeInsets.all(4),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close, color: Colors.white, size: 14),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 16),

            // 익명 작성 옵션
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
              ),
              // 배경색 상자 안에서도 눌림 효과가 보이도록 투명 Material로 감쌈 (Flutter 3.50 검사)
              child: Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                secondary: const Icon(Icons.visibility_off_outlined, color: Color(0xFF475569)),
                title: const Text('익명으로 작성하기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                subtitle: const Text('닉네임 대신 "익명의라이더"로 표시됩니다', style: TextStyle(fontSize: 11.5, color: Colors.grey)),
                value: _isAnonymous,
                activeThumbColor: const Color(0xFF2563EB),
                onChanged: _isSubmitting ? null : (val) => setState(() => _isAnonymous = val),
              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickedPhoto {
  final Uint8List bytes;
  final String name;
  const _PickedPhoto({required this.bytes, required this.name});
}

// -------------------------------------------------------------
// 📄 자유게시판 상세 화면 (사진 핀치 줌 · 실시간 댓글/대댓글 · 신고/차단/삭제)
// -------------------------------------------------------------
class FreePostDetailScreen extends StatefulWidget {
  final FreePost post;
  final Stream<List<FreeComment>>? customCommentsStream;

  const FreePostDetailScreen({
    super.key,
    required this.post,
    this.customCommentsStream,
  });

  @override
  State<FreePostDetailScreen> createState() => _FreePostDetailScreenState();
}

class _FreePostDetailScreenState extends State<FreePostDetailScreen> {
  final _commentController = TextEditingController();
  final _commentFocusNode = FocusNode();
  Stream<List<FreeComment>>? _commentsStream;
  bool _commentAnonymous = false;
  bool _isSendingComment = false;
  FreeComment? _replyTargetComment;
  String? _replyRootCommentId;

  // ❤️ 좋아요 · 👀 조회수 (누르는 즉시 화면에 반영하고 서버 결과로 보정)
  late bool _liked = widget.post.isLikedByMe;
  late int _likeCount = widget.post.likeCount;
  late int _viewCount = widget.post.viewCount;
  bool _isTogglingLike = false;

  /// 같은 글을 한 번 실행 중에 여러 번 열어도 조회수는 1번만 올림
  static final Set<String> _viewedPostIds = <String>{};

  bool get _isLiveFirebase => widget.customCommentsStream == null;

  @override
  void initState() {
    super.initState();
    _commentsStream =
        widget.customCommentsStream ?? AppFirebaseService.instance.streamFreeComments(widget.post.id);
    _countView();
  }

  void _countView() {
    final post = widget.post;
    if (post.id.isEmpty || post.isMine || _viewedPostIds.contains(post.id)) return;
    _viewedPostIds.add(post.id);
    _viewCount += 1;
    if (_isLiveFirebase) {
      AppFirebaseService.instance.incrementFreePostView(post.id);
    }
  }

  Future<void> _toggleLike() async {
    if (_isTogglingLike) return;
    if (gCurrentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('로그인 후 좋아요를 누를 수 있어요.')),
      );
      return;
    }
    HapticFeedback.lightImpact();
    final prevLiked = _liked;
    final prevCount = _likeCount;
    setState(() {
      _isTogglingLike = true;
      _liked = !prevLiked;
      _likeCount = (prevCount + (prevLiked ? -1 : 1)).clamp(0, 1 << 31);
    });
    if (!_isLiveFirebase) {
      setState(() => _isTogglingLike = false);
      return;
    }
    final result = await AppFirebaseService.instance.toggleFreePostLike(widget.post.id);
    if (!mounted) return;
    setState(() {
      _isTogglingLike = false;
      if (result == null) {
        _liked = prevLiked;
        _likeCount = prevCount;
      } else {
        _liked = result.liked;
        _likeCount = result.likeCount;
      }
    });
    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('좋아요를 반영하지 못했어요. 잠시 후 다시 시도해 주세요.')),
      );
    }
  }

  Widget _buildLikeButton() {
    const likeColor = Color(0xFFEF4444);
    return Center(
      child: Material(
        color: _liked ? likeColor.withValues(alpha: 0.08) : Colors.white,
        shape: StadiumBorder(
          side: BorderSide(color: _liked ? likeColor.withValues(alpha: 0.45) : Colors.grey.shade300, width: 1.2),
        ),
        child: InkWell(
          key: const ValueKey('free_post_like_button'),
          customBorder: const StadiumBorder(),
          onTap: _toggleLike,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                  child: Icon(
                    _liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    key: ValueKey(_liked),
                    size: 20,
                    color: _liked ? likeColor : Colors.grey.shade600,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  '좋아요 $_likeCount',
                  key: const ValueKey('free_post_detail_like_count'),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: _liked ? likeColor : Colors.grey.shade700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _commentController.dispose();
    _commentFocusNode.dispose();
    super.dispose();
  }

  void _startReply(FreeComment target) {
    if (target.isDeleted) return;
    setState(() {
      _replyTargetComment = target;
      _replyRootCommentId = target.isReply ? target.parentCommentId! : target.id;
    });
    _commentFocusNode.requestFocus();
  }

  void _cancelReply() {
    setState(() {
      _replyTargetComment = null;
      _replyRootCommentId = null;
    });
  }

  void _openFullImageViewer(String url) {
    showDialog(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: EdgeInsets.zero,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 4.0,
                child: Image.network(url, fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 44,
              right: 16,
              child: IconButton(
                icon: const Icon(Icons.close, color: Colors.white, size: 28),
                onPressed: () => Navigator.pop(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitComment() async {
    if (_isSendingComment) return;
    if (!ensureUserLoggedIn(context, actionName: '댓글 작성')) return;
    if (checkUserSanctionAndAlert(context)) return;

    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    final bad = ContentFilterService.validate(text);
    if (bad != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(backgroundColor: Colors.red.shade700, content: Text(bad)),
      );
      return;
    }

    setState(() => _isSendingComment = true);
    try {
      final replyTarget = _replyTargetComment;
      final replyRootId = _replyRootCommentId;
      await AppFirebaseService.instance.addFreeComment(
        postId: widget.post.id,
        postTitle: widget.post.title,
        postAuthorUid: widget.post.authorUid,
        content: text,
        isAnonymous: _commentAnonymous,
        parentCommentId: replyRootId,
        replyToAuthorUid: replyTarget?.authorUid,
        replyToAuthorName: replyTarget != null && replyTarget.isReply ? replyTarget.displayAuthorName : null,
      );
      _commentController.clear();
      if (mounted) {
        setState(() {
          _replyTargetComment = null;
          _replyRootCommentId = null;
        });
        FocusScope.of(context).unfocus();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('댓글 등록에 실패했습니다: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSendingComment = false);
    }
  }

  Future<void> _confirmDeletePost() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('게시글 삭제', style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text('작성하신 게시글을 삭제하시겠습니까?\n삭제 후에는 복구할 수 없습니다.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
            child: const Text('삭제'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await AppFirebaseService.instance.deleteFreePost(widget.post.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('게시글이 삭제되었습니다.')),
    );
    Navigator.pop(context, true);
  }

  void _showReportPostDialog() {
    if (!ensureUserLoggedIn(context, actionName: '게시글 신고')) return;
    String selectedReason = '욕설 및 타인 비방 / 성희롱';
    final reasons = [
      '욕설 및 타인 비방 / 성희롱',
      '광고 / 도배 / 상업적 유도',
      '불법 유료 강습 / 금전 유도',
      '허위 정보 / 기타 부적절한 게시물',
    ];
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: const Text('게시글 신고', style: TextStyle(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('신고 사유를 선택해 주세요. 누적 3회 신고 시 자동 블라인드 처리됩니다.', style: TextStyle(fontSize: 12.5, color: Colors.grey)),
              const SizedBox(height: 10),
              ...reasons.map((r) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      selectedReason == r ? Icons.radio_button_checked : Icons.radio_button_off,
                      color: selectedReason == r ? Colors.red.shade600 : Colors.grey,
                      size: 20,
                    ),
                    title: Text(r, style: const TextStyle(fontSize: 13.5)),
                    onTap: () => setDialogState(() => selectedReason = r),
                  )),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final uid = gCurrentUser?.id ?? AppFirebaseService.instance.currentUid;
                final already = await AppFirebaseService.instance.reportFreePost(
                  postId: widget.post.id,
                  reporterUid: uid,
                  reason: selectedReason,
                );
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(already ? '이미 신고하신 게시글입니다.' : '신고가 접수되었습니다. 검토 후 조치하겠습니다.'),
                  ),
                );
              },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
              child: const Text('신고하기'),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmBlockAuthor(String targetUid, String displayName) {
    if (!ensureUserLoggedIn(context, actionName: '사용자 차단')) return;
    if (targetUid.isEmpty || targetUid == gCurrentUser?.id) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text('사용자 차단', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('\'$displayName\' 님을 차단하시겠습니까?\n차단 시 이 사용자의 모든 글과 댓글이 즉시 숨김 처리됩니다.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('취소')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              if (gCurrentUser != null) {
                gCurrentUser!.blockUser(targetUid);
                await AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
              }
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('\'$displayName\' 님을 차단했습니다.')),
              );
              if (targetUid == widget.post.authorUid) {
                Navigator.pop(context, true);
              } else {
                setState(() {});
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white),
            child: const Text('차단하기'),
          ),
        ],
      ),
    );
  }

  bool _isVisibleComment(FreeComment c) {
    if (c.isDeleted) return true; // 대댓글 스레드 유지를 위해 groupFreeComments에서 조건부 노출
    if (c.shouldHide) return false;
    if (c.isMine) return true;
    if (c.authorUid.isNotEmpty &&
        (gCurrentUser?.isUserBlocked(c.authorUid, uid: c.authorUid) ?? false)) {
      return false;
    }
    return true;
  }

  Widget _buildDeletedParentCard() {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, size: 15, color: Colors.grey.shade500),
          const SizedBox(width: 6),
          Text(
            '삭제된 댓글입니다.',
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500, fontStyle: FontStyle.italic),
          ),
        ],
      ),
    );
  }

  Widget _buildCommentCard(FreeComment c, {required bool isReply}) {
    final post = widget.post;
    final isReplyingTarget = _replyTargetComment?.id == c.id;

    return Container(
      key: ValueKey('free_comment_${c.id}'),
      margin: EdgeInsets.only(left: isReply ? 22 : 0, bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isReplyingTarget
            ? const Color(0xFFEFF6FF)
            : (isReply ? const Color(0xFFF1F5F9) : const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isReplyingTarget
              ? const Color(0xFF2563EB)
              : (isReply ? const Color(0xFFE2E8F0) : Colors.grey.shade200),
          width: isReplyingTarget ? 1.3 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // 작성자·시간 영역이 남는 폭을 모두 차지해 답글/삭제/차단 버튼을 카드 오른쪽 끝에 고정
              // (Flexible 닉네임 + Spacer 조합은 남는 폭을 반씩 나눠 버튼 오른쪽에 빈 여백이 생김)
              Expanded(
                child: Row(
                  children: [
                    if (isReply) ...[
                      Icon(Icons.subdirectory_arrow_right_rounded, size: 15, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                    ],
                    Flexible(
                      child: Text(
                        c.displayAuthorName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (c.authorUid.isNotEmpty && c.authorUid == post.authorUid) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          '작성자',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                        ),
                      ),
                    ],
                    const SizedBox(width: 6),
                    Text(
                      formatFreeBoardTimeAgo(c.createdAt),
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                key: ValueKey('reply_btn_${c.id}'),
                onTap: () => _startReply(c),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Text(
                    '답글',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isReplyingTarget ? const Color(0xFF2563EB) : Colors.grey.shade600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (c.isMine)
                GestureDetector(
                  onTap: () async {
                    if (_replyTargetComment?.id == c.id) {
                      _cancelReply();
                    }
                    await AppFirebaseService.instance.deleteFreeComment(post.id, c.id);
                  },
                  child: Text('삭제', style: TextStyle(fontSize: 11.5, color: Colors.red.shade400)),
                )
              else
                GestureDetector(
                  onTap: () => _confirmBlockAuthor(c.authorUid, c.displayAuthorName),
                  child: Text('차단', style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
                ),
            ],
          ),
          const SizedBox(height: 5),
          Padding(
            padding: EdgeInsets.only(left: isReply ? 19 : 0),
            child: Text.rich(
              TextSpan(
                style: TextStyle(fontSize: 13.5, color: Colors.grey.shade800, height: 1.4),
                children: [
                  if (isReply && c.replyToAuthorName != null && c.replyToAuthorName!.isNotEmpty)
                    TextSpan(
                      text: '@${c.replyToAuthorName} ',
                      style: const TextStyle(
                        color: Color(0xFF2563EB),
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  TextSpan(text: c.content),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: const Text('자유게시판', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: Colors.black87)),
        actions: [
          if (post.isMine)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
              tooltip: '게시글 삭제',
              onPressed: _confirmDeletePost,
            )
          else
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'report') {
                  _showReportPostDialog();
                } else if (value == 'block') {
                  _confirmBlockAuthor(post.authorUid, post.displayAuthorName);
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'report', child: Text('🚨 게시글 신고하기')),
                PopupMenuItem(value: 'block', child: Text('🚫 작성자 차단하기')),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 작성자 헤더
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 17,
                        backgroundColor: post.isAnonymous
                            ? Colors.grey.shade200
                            : const Color(0xFF2563EB).withValues(alpha: 0.12),
                        child: Icon(
                          post.isAnonymous ? Icons.visibility_off_rounded : Icons.person_rounded,
                          size: 18,
                          color: post.isAnonymous ? Colors.grey.shade700 : const Color(0xFF2563EB),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.displayAuthorName,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                          Text(
                            '${formatFreeBoardTimeAgo(post.createdAt)} · 조회 ${formatFreeBoardCount(_viewCount)}',
                            key: const ValueKey('free_post_detail_view_count'),
                            style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // 제목 & 본문
                  Text(
                    post.title,
                    style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: Colors.black87, height: 1.3),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    post.content,
                    style: TextStyle(fontSize: 15, color: Colors.grey.shade800, height: 1.6),
                  ),

                  // 첨부 사진 (탭 시 풀스크린 핀치 줌)
                  if (post.imageUrls.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    ...post.imageUrls.map((url) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: GestureDetector(
                            onTap: () => _openFullImageViewer(url),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.network(
                                url,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  height: 160,
                                  color: Colors.grey.shade100,
                                  child: const Center(child: Icon(Icons.broken_image_outlined, color: Colors.grey)),
                                ),
                              ),
                            ),
                          ),
                        )),
                  ],

                  const SizedBox(height: 22),
                  _buildLikeButton(),
                  const SizedBox(height: 18),
                  Divider(color: Colors.grey.shade200, thickness: 1),
                  const SizedBox(height: 12),

                  // 실시간 댓글 · 대댓글 섹션
                  StreamBuilder<List<FreeComment>>(
                    stream: _commentsStream,
                    builder: (context, snap) {
                      final visible = (snap.data ?? []).where(_isVisibleComment).toList();
                      final threads = groupFreeComments(visible);
                      final activeCount = visible.where((c) => !c.isDeleted).length;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '댓글 $activeCount',
                            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: Colors.black87),
                          ),
                          const SizedBox(height: 12),
                          if (threads.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: Text(
                                  '첫 번째 댓글을 남겨보세요!',
                                  style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                                ),
                              ),
                            )
                          else
                            ...threads.expand((thread) {
                              final widgets = <Widget>[];
                              if (thread.parent == null || thread.parent!.isDeleted) {
                                widgets.add(_buildDeletedParentCard());
                              } else {
                                widgets.add(_buildCommentCard(thread.parent!, isReply: false));
                              }
                              for (final reply in thread.replies) {
                                if (!reply.isDeleted) {
                                  widgets.add(_buildCommentCard(reply, isReply: true));
                                }
                              }
                              return widgets;
                            }),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          // 하단 댓글/대댓글 입력 바
          SafeArea(
            top: false,
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_replyTargetComment != null)
                    Container(
                      key: const ValueKey('reply_target_banner'),
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(14, 8, 10, 6),
                      color: const Color(0xFFEFF6FF),
                      child: Row(
                        children: [
                          const Icon(Icons.subdirectory_arrow_right_rounded, size: 15, color: Color(0xFF2563EB)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${_replyTargetComment!.displayAuthorName}님에게 답글 작성 중',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF1D4ED8),
                              ),
                            ),
                          ),
                          GestureDetector(
                            key: const ValueKey('cancel_reply_btn'),
                            onTap: _cancelReply,
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(Icons.close_rounded, size: 16, color: Color(0xFF1D4ED8)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () => setState(() => _commentAnonymous = !_commentAnonymous),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: _commentAnonymous ? const Color(0xFF2563EB).withValues(alpha: 0.12) : Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: _commentAnonymous ? const Color(0xFF2563EB) : Colors.grey.shade300,
                              ),
                            ),
                            child: Text(
                              '익명',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: _commentAnonymous ? const Color(0xFF2563EB) : Colors.grey.shade600,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: _commentController,
                            focusNode: _commentFocusNode,
                            maxLines: 3,
                            minLines: 1,
                            decoration: InputDecoration(
                              hintText: _replyTargetComment != null ? '답글을 입력하세요...' : '댓글을 입력하세요...',
                              hintStyle: TextStyle(fontSize: 13.5, color: Colors.grey.shade400),
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              filled: true,
                              fillColor: const Color(0xFFF8FAFC),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                                borderSide: BorderSide(color: Colors.grey.shade200),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(20),
                                borderSide: BorderSide(color: Colors.grey.shade200),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          onPressed: _isSendingComment ? null : _submitComment,
                          icon: _isSendingComment
                              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Icon(Icons.send_rounded, color: Color(0xFF2563EB)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
