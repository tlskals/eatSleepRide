part of '../main.dart';

// -------------------------------------------------------------
// 소묶음 3: 같이 탔어요 (후기 & 실시간 설질/사진 피드)
// -------------------------------------------------------------
class RideReviewListView extends StatefulWidget {
  const RideReviewListView({super.key});

  @override
  State<RideReviewListView> createState() => _RideReviewListViewState();
}

class _RideReviewListViewState extends State<RideReviewListView> {
  String _selectedResort = '전체';

  void _showBlockUserDialog(String nickname, {String? targetUid}) {
    final blockTarget = (targetUid != null && targetUid.isNotEmpty) ? targetUid : nickname;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('사용자 차단', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('\'$nickname\' 님을 차단하시겠습니까?\n\n차단 시 해당 사용자가 작성한 모든 모집글과 후기가 더 이상 노출되지 않습니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              setState(() {
                if (gCurrentUser != null) {
                  gCurrentUser!.blockUser(blockTarget);
                  AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
                }
              });
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: const Color(0xFF1E3A8A),
                  content: Text('\'$nickname\' 님을 차단했습니다.'),
                ),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('차단하기'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unblockedReviews = gRideReviews.where((r) {
      if (r.shouldHide) return false;
      // 내 리뷰는 항상 표시
      if (r.isAuthor || (gCurrentUser != null && r.authorUid == gCurrentUser!.id)) return true;
      if (r.authorUid != null && r.authorUid!.isNotEmpty &&
          (gCurrentUser?.isUserBlocked(r.authorUid!, uid: r.authorUid) ?? false)) {
        return false;
      }
      if (gCurrentUser?.isUserBlocked(r.authorName) ?? false) return false;
      return true;
    }).toList();
    final filteredReviews = _selectedResort == '전체'
        ? unblockedReviews
        : unblockedReviews.where((r) => r.resortName.contains(_selectedResort)).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: Column(
        children: [
          // 상단 스키장 필터 칩
          Container(
            color: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  _buildFilterChip('전체'),
                  ...kSkiResorts.map((r) => _buildFilterChip(r.shortName)),
                ],
              ),
            ),
          ),
          const Divider(height: 1),

          // 후기 피드 리스트
          Expanded(
            child: filteredReviews.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32.0),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.08),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.photo_camera_back_outlined, size: 52, color: Color(0xFF2563EB)),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            '[$_selectedResort] 등록된 후기가 없습니다',
                            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black87),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            '오늘의 생생한 슬로프 현장 사진과\n설질 후기를 첫 번째로 공유해보세요! (+100P 지급)',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: Colors.grey, height: 1.4),
                          ),
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: () {
                              if (!ensureUserLoggedIn(context, actionName: '설질 & 라이딩 후기를 작성')) return;
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const WriteRideReviewScreen()),
                              ).then((_) {
                                if (mounted) setState(() {});
                              });
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            icon: const Icon(Icons.add_photo_alternate_rounded, size: 18),
                            label: const Text('첫 설질 후기 & 사진 등록하기', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    itemCount: filteredReviews.length,
                    itemBuilder: (context, index) {
                      final review = filteredReviews[index];
                      return _buildReviewCard(review);
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          if (!ensureUserLoggedIn(context, actionName: '설질 & 라이딩 후기를 작성')) return;
          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const WriteRideReviewScreen()),
          ).then((_) {
            if (mounted) setState(() {});
          });
        },
        backgroundColor: const Color(0xFF2563EB),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_photo_alternate_rounded, size: 20),
        label: const Text('후기 & 사진 남기기', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildFilterChip(String name) {
    final isSelected = _selectedResort == name;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedResort = name;
        });
      },
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected ? const Color(0xFF2563EB) : Colors.grey.shade300,
          ),
        ),
        child: Center(
          child: Text(
            name,
            style: TextStyle(
              fontSize: 13,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? Colors.white : Colors.black87,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReviewCard(RideReview review) {
    final timeStr = DateTime.now().difference(review.createdAt).inHours < 1
        ? '${DateTime.now().difference(review.createdAt).inMinutes}분 전'
        : (DateTime.now().difference(review.createdAt).inHours < 24
            ? '${DateTime.now().difference(review.createdAt).inHours}시간 전'
            : '${review.createdAt.month}월 ${review.createdAt.day}일');

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: Colors.grey.shade200, width: 1.2),
      ),
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. 작성자 & 스키장 헤더
            Row(
              children: [
                CircleAvatar(
                  radius: 17,
                  backgroundColor: const Color(0xFF2563EB).withValues(alpha: 0.08),
                  child: Padding(
                    padding: const EdgeInsets.all(2.0),
                    child: Image.asset(
                      (review.tags.any((t) => t.contains('보드')) || review.content.contains('보드'))
                          ? 'assets/logos/penguin_board.png'
                          : 'assets/logos/penguin_ski.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              review.authorName,
                              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Colors.black87),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: Colors.blue.shade50,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              review.resortName.split(' ')[0],
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.blue.shade800),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(timeStr, style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                    ],
                  ),
                ),
                if (review.isMyReview)
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Colors.grey),
                    tooltip: '후기 삭제',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                          title: const Row(
                            children: [
                              Icon(Icons.delete_outline_rounded, color: Colors.red, size: 22),
                              SizedBox(width: 8),
                              Text('후기 삭제', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                            ],
                          ),
                          content: const Text(
                            '작성하신 슬로프 후기를 삭제하시겠습니까?\n삭제된 후기는 복구할 수 없습니다.',
                            style: TextStyle(fontSize: 13.5, height: 1.45),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('취소', style: TextStyle(color: Colors.grey)),
                            ),
                            ElevatedButton(
                              onPressed: () async {
                                Navigator.pop(ctx);
                                if (review.id.isNotEmpty) {
                                  await AppFirebaseService.instance.deleteRideReview(review.id);
                                }
                                setState(() {
                                  gRideReviews.removeWhere((r) => r.id == review.id);
                                });
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('후기가 삭제되었습니다.'), backgroundColor: Colors.black87),
                                );
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.red.shade600,
                                foregroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              child: const Text('삭제하기'),
                            ),
                          ],
                        ),
                      );
                    },
                  )
                else
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_vert, size: 18, color: Colors.grey),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    itemBuilder: (context) => [
                      const PopupMenuItem(
                        value: 'hide',
                        child: Row(
                          children: [
                            Icon(Icons.visibility_off_outlined, size: 16, color: Colors.black87),
                            SizedBox(width: 8),
                            Text('이 후기 피드에서 즉시 숨기기', style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'report',
                        child: Row(
                          children: [
                            Icon(Icons.flag_outlined, size: 16, color: Colors.orange),
                            SizedBox(width: 8),
                            Text('후기 신고하기 (24h 검토)', style: TextStyle(fontSize: 13)),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'block',
                        child: Row(
                          children: [
                            Icon(Icons.block_rounded, size: 16, color: Colors.red),
                            SizedBox(width: 8),
                            Text('작성자 차단하기', style: TextStyle(fontSize: 13, color: Colors.red)),
                          ],
                        ),
                      ),
                    ],
                    onSelected: (val) {
                    if (val == 'hide') {
                      setState(() {
                        hideContentPermanently(review.id);
                      });
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          backgroundColor: Color(0xFF1E3A8A),
                          content: Text('후기가 회원님의 피드에서 즉시 숨김(삭제) 처리되었습니다.'),
                        ),
                      );
                    } else if (val == 'block') {
                      _showBlockUserDialog(review.authorName, targetUid: review.authorUid);
                    } else if (val == 'report') {
                      final currentUserId = gCurrentUser?.id ?? 'me';
                      if (review.reportedUserIds.contains(currentUserId)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('이미 신고가 접수된 후기입니다.')),
                        );
                        return;
                      }

                      showReportContentDialog(
                        context: context,
                        targetType: '후기',
                        targetAuthor: review.authorName,
                        targetUid: review.authorUid,
                        targetId: review.id,
                        contentSnippet: review.content,
                        currentReportCount: review.reportCount,
                        onReportSuccess: (catId, catName, details) {
                          setState(() {
                            hideContentPermanently(review.id);
                            review.reportCount += 1;
                            review.reportedUserIds.add(currentUserId);
                            if (review.reportCount >= 3) {
                              review.isBlinded = true;
                            }
                          });

                          AppFirebaseService.instance.submitReport(
                            reporterUid: currentUserId,
                            reporterNickname: gCurrentUser?.nickname ?? '익명',
                            targetUid: review.authorUid,
                            targetNickname: review.authorName,
                            targetType: 'review',
                            targetId: review.id,
                            category: catId,
                            categoryName: catName,
                            contentSnippet: review.content,
                            additionalDetails: details,
                          );

                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              backgroundColor: Color(0xFF1E3A8A),
                              content: Text('🚨 신고가 접수되어 피드에서 즉시 숨김 처리되었습니다. 공정 검증을 거쳐 이용 제한 조치가 적용됩니다.'),
                            ),
                          );
                        },
                      );
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),

            // 후기 본문 텍스트
            Text(
              review.content,
              style: const TextStyle(fontSize: 14.5, color: Colors.black87, height: 1.45),
            ),
            const SizedBox(height: 12),

            // 4. 첨부된 슬로프 사진 갤러리 (실제 Storage 사진 & 프리셋 지원)
            if (review.photoLabels.isNotEmpty) ...[
              SizedBox(
                height: 140,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: review.photoLabels.length,
                  itemBuilder: (context, photoIdx) {
                    final photoLabel = review.photoLabels[photoIdx];
                    final isNetworkImage = photoLabel.startsWith('http');

                    if (isNetworkImage) {
                      return GestureDetector(
                        onTap: () {
                          // 사진 크게 보기 다이얼로그
                          showDialog(
                            context: context,
                            builder: (context) => Dialog(
                              backgroundColor: Colors.transparent,
                              insetPadding: const EdgeInsets.all(12),
                              child: Stack(
                                alignment: Alignment.topRight,
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: Image.network(
                                      photoLabel,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const CircleAvatar(
                                      backgroundColor: Colors.black54,
                                      child: Icon(Icons.close, color: Colors.white),
                                    ),
                                    onPressed: () => Navigator.pop(context),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                        child: Container(
                          width: 200,
                          margin: const EdgeInsets.only(right: 10),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(
                                  photoLabel,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (context, child, progress) {
                                    if (progress == null) return child;
                                    return Container(
                                      color: Colors.grey.shade200,
                                      child: const Center(
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      ),
                                    );
                                  },
                                  errorBuilder: (context, error, stackTrace) => Container(
                                    color: Colors.grey.shade300,
                                    child: const Center(child: Icon(Icons.broken_image, color: Colors.grey)),
                                  ),
                                ),
                                Positioned(
                                  top: 8,
                                  left: 8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Row(
                                      children: [
                                        Icon(Icons.verified, color: Colors.amber, size: 12),
                                        SizedBox(width: 4),
                                        Text('현장 인증', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }

                    return Container(
                      width: 200,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            const Color(0xFF1E3A8A),
                            const Color(0xFF2563EB).withValues(alpha: 0.8),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.08),
                            blurRadius: 6,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.25),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.camera_alt_rounded, color: Colors.white, size: 12),
                                    SizedBox(width: 4),
                                    Text('슬로프 사진', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Center(
                            child: Icon(Icons.snowboarding_rounded, color: Colors.white.withValues(alpha: 0.8), size: 40),
                          ),
                          Text(
                            photoLabel,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 5. 태그 목록
            if (review.tags.isNotEmpty) ...[
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: review.tags.map((tag) {
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      tag,
                      style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
            ],

            const Divider(height: 1),
            const SizedBox(height: 8),

            // 6. 하단 인터랙션 (좋아요 & 댓글)
            Row(
              children: [
                InkWell(
                  onTap: () {
                    setState(() {
                      review.isLiked = !review.isLiked;
                      review.likeCount += review.isLiked ? 1 : -1;
                    });
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          review.isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          size: 18,
                          color: review.isLiked ? Colors.red : Colors.grey,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${review.likeCount}',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: review.isLiked ? Colors.red : Colors.grey.shade700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  '100% 실명 비공개',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade400),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// -------------------------------------------------------------
// 같이 탔어요: 후기 & 사진 작성 화면
// -------------------------------------------------------------
class WriteRideReviewScreen extends StatefulWidget {
  const WriteRideReviewScreen({super.key});

  @override
  State<WriteRideReviewScreen> createState() => _WriteRideReviewScreenState();
}

class _WriteRideReviewScreenState extends State<WriteRideReviewScreen> {
  SkiResort _selectedResort = kSkiResorts.first;
  final TextEditingController _contentController = TextEditingController();
  final List<String> _attachedPhotos = [];
  final List<XFile> _selectedFiles = [];
  final List<String> _selectedTags = [];
  final ImagePicker _picker = ImagePicker();
  bool _isUploading = false;


  final List<String> _presetTags = [
    '#4인파티매칭후기',
    '#설질대박',
    '#야간라이딩',
    '#초보환영',
    '#인생샷',
    '#안전라이딩',
    '#땡보딩',
  ];

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _pickFromGallery() async {
    try {
      final List<XFile> images = await _picker.pickMultiImage(imageQuality: 80);
      if (images.isNotEmpty) {
        setState(() {
          _selectedFiles.addAll(images);
        });
      }
    } catch (e) {
      debugPrint('Gallery pick error: $e');
    }
  }

  Future<void> _pickFromCamera() async {
    try {
      final XFile? photo = await _picker.pickImage(source: ImageSource.camera, imageQuality: 80);
      if (photo != null) {
        setState(() {
          _selectedFiles.add(photo);
        });
      }
    } catch (e) {
      debugPrint('Camera pick error: $e');
    }
  }

  void _addPhotoDialog() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              const Text('슬로프 사진 추가 방식 선택', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              const Text('오늘 촬영한 슬로프 현장 사진을 업로드해 보세요.', style: TextStyle(fontSize: 12.5, color: Colors.grey)),
              const SizedBox(height: 16),

              // 1. 갤러리에서 선택
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.photo_library_rounded, color: Color(0xFF2563EB)),
                ),
                title: const Text('앨범/갤러리에서 사진 선택', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
                subtitle: const Text('여러 장의 고화질 현장 사진을 첨부할 수 있습니다.', style: TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: () {
                  Navigator.pop(context);
                  _pickFromGallery();
                },
              ),

              // 2. 카메라로 촬영
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: Colors.amber.shade50, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.camera_alt_rounded, color: Colors.amber),
                ),
                title: const Text('카메라로 바로 촬영하기', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14.5)),
                subtitle: const Text('슬로프에서 지금 바로 촬영하여 등록합니다.', style: TextStyle(fontSize: 12)),
                trailing: const Icon(Icons.chevron_right, color: Colors.grey),
                onTap: () {
                  Navigator.pop(context);
                  _pickFromCamera();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _submitReview() async {
    if (!ensureUserLoggedIn(context, actionName: '설질 후기를 등록')) return;

    final content = _contentController.text.trim();
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('후기 내용을 입력해 주세요.')),
      );
      return;
    }

    // 🛡️ 금칙어 & 외부 링크 실시간 필터링
    final filterError = ContentFilterService.validate(content);
    if (filterError != null) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 24),
              SizedBox(width: 8),
              Text('등록 제한 안내', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16.5)),
            ],
          ),
          content: Text(filterError, style: const TextStyle(fontSize: 13.5, height: 1.45)),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF2563EB),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('확인'),
            ),
          ],
        ),
      );
      return;
    }

    setState(() {
      _isUploading = true;
    });

    // 📸 1. Firebase Storage에 선택된 실제 이미지들 업로드
    final List<String> finalPhotoUrls = List.from(_attachedPhotos);
    for (final file in _selectedFiles) {
      try {
        final bytes = await file.readAsBytes();
        final url = await AppFirebaseService.instance.uploadReviewImageBytes(bytes, file.name);
        if (url != null) {
          finalPhotoUrls.insert(0, url);
        }
      } catch (e) {
        debugPrint('Image upload error: $e');
      }
    }

    final newReview = RideReview(
      id: '',
      authorName: gCurrentUser?.nickname ?? '익명의 라이더',
      resortName: _selectedResort.name,
      snowCondition: '',
      rating: 5,
      content: content,
      photoLabels: finalPhotoUrls,
      tags: List.from(_selectedTags),
      createdAt: DateTime.now(),
      likeCount: 1,
      isLiked: true,
      commentCount: 0,
    );

    // 🚀 Firestore 클라우드에 실시간 후기 저장
    AppFirebaseService.instance.createReview(newReview);
    gRideReviews.insert(0, newReview);

    if (mounted) {
      setState(() {
        _isUploading = false;
      });
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: Color(0xFF1E3A8A),
          content: Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Text('후기와 사진이 클라우드에 성공적으로 등록되었습니다! 🎿 (+100P 지급)'),
            ],
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('후기 & 사진 작성', style: TextStyle(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 🛡️ Apple Guideline 1.2: 안전 수칙 및 클린 커뮤니티 가이드라인 고지 카드
            Container(
              margin: const EdgeInsets.only(bottom: 20),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF2F2),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFFCA5A5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.shield_rounded, color: Color(0xFFDC2626), size: 18),
                      SizedBox(width: 6),
                      Text(
                        '커뮤니티 안전 가이드라인 및 이용 수칙',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF991B1B)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '• 본 서비스는 만 19세(18+) 이상 성인 라이더 전용 커뮤니티입니다.\n'
                    '• 부적절한 후기 및 음란/선정적 사진 등록 시 즉각 삭제 처리될 수 있습니다.\n'
                    '• 이용 규정을 위반하는 경우 계정 이용에 제한이 있을 수 있습니다.\n'
                    '• 후기 등록 시 서비스 이용약관(EULA)에 동의한 것으로 간주됩니다.',
                    style: TextStyle(fontSize: 11, color: Color(0xFF7F1D1D), height: 1.4),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () => showAppTermsDialog(context),
                    child: const Text(
                      '📜 서비스 이용약관(EULA) 전문 확인하기 >',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2563EB), decoration: TextDecoration.underline),
                    ),
                  ),
                ],
              ),
            ),
            // 1. 스키장 선택
            const Text('다녀온 스키장', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200, width: 1.2),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<SkiResort>(
                  value: _selectedResort,
                  isExpanded: true,
                  items: kSkiResorts.map((resort) {
                    return DropdownMenuItem(
                      value: resort,
                      child: Row(
                        children: [
                          Container(
                            width: 32,
                            height: 22,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: Colors.grey.shade200),
                            ),
                            child: Image.asset(resort.logoAsset, fit: BoxFit.contain),
                          ),
                          const SizedBox(width: 10),
                          Text(resort.name, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedResort = val);
                  },
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 2. 슬로프 사진 첨부
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('슬로프 사진 첨부', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                TextButton.icon(
                  onPressed: _addPhotoDialog,
                  icon: const Icon(Icons.add_a_photo_rounded, size: 16, color: Color(0xFF2563EB)),
                  label: const Text('사진 추가', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                ),
              ],
            ),
            // 선택된 실제 사진 썸네일 리스트
            if (_selectedFiles.isNotEmpty) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 90,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  itemCount: _selectedFiles.length,
                  itemBuilder: (context, index) {
                    final file = _selectedFiles[index];
                    return FutureBuilder<Uint8List>(
                      future: file.readAsBytes(),
                      builder: (context, snapshot) {
                        return Container(
                          width: 90,
                          height: 90,
                          margin: const EdgeInsets.only(right: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.3)),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(11),
                                child: snapshot.hasData
                                    ? Image.memory(snapshot.data!, fit: BoxFit.cover)
                                    : Container(color: Colors.grey.shade200, child: const Center(child: CircularProgressIndicator(strokeWidth: 2))),
                              ),
                              Positioned(
                                top: 4,
                                right: 4,
                                child: GestureDetector(
                                  onTap: () {
                                    setState(() {
                                      _selectedFiles.removeAt(index);
                                    });
                                  },
                                  child: const CircleAvatar(
                                    radius: 11,
                                    backgroundColor: Colors.black87,
                                    child: Icon(Icons.close, size: 12, color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
            if (_attachedPhotos.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _attachedPhotos.map((photo) {
                  return Chip(
                    avatar: const Icon(Icons.image, size: 16, color: Color(0xFF2563EB)),
                    label: Text(photo, style: const TextStyle(fontSize: 12)),
                    deleteIcon: const Icon(Icons.close, size: 14),
                    onDeleted: () {
                      setState(() {
                        _attachedPhotos.remove(photo);
                      });
                    },
                  );
                }).toList(),
              ),
            ],
            const SizedBox(height: 20),

            // 5. 후기 내용 작성
            const Text('후기 & 슬로프 꿀팁 공유', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            TextField(
              controller: _contentController,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: '오늘의 슬로프 설질, 4인 매칭 메이트와의 즐거웠던 기억, 리프트 대기 상황 등을 자유롭게 공유해 주세요!',
                hintStyle: TextStyle(fontSize: 13.5, color: Colors.grey.shade400),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(16),
                  borderSide: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
                ),
              ),
            ),
            const SizedBox(height: 20),

            // 6. 태그 선택
            const Text('추천 태그 선택', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presetTags.map((tag) {
                final isSelected = _selectedTags.contains(tag);
                return FilterChip(
                  label: Text(tag),
                  selected: isSelected,
                  selectedColor: Colors.blue.shade100,
                  checkmarkColor: const Color(0xFF2563EB),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    color: isSelected ? const Color(0xFF1E3A8A) : Colors.black87,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  ),
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        _selectedTags.add(tag);
                      } else {
                        _selectedTags.remove(tag);
                      }
                    });
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: 30),

            // 등록 버튼
            SizedBox(
              width: double.infinity,
              height: 54,
              child: ElevatedButton(
                onPressed: _isUploading ? null : _submitReview,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2563EB),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 2,
                ),
                child: _isUploading
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
                          SizedBox(width: 12),
                          Text('사진 클라우드 업로드 중...', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                        ],
                      )
                    : const Text('후기 & 사진 등록 완료 🏂', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}
