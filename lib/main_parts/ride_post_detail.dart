part of '../main.dart';

class RidePostDetailScreen extends StatefulWidget {
  final RidePost post;

  const RidePostDetailScreen({super.key, required this.post});

  @override
  State<RidePostDetailScreen> createState() => _RidePostDetailScreenState();
}

class _RidePostDetailScreenState extends State<RidePostDetailScreen> {
  void _handleBumpPost() {
    final post = widget.post;
    if (!post.isAuthor || post.isExpired) return;

    final now = DateTime.now();
    if (post.bumpedAt != null) {
      final diffInSeconds = now.difference(post.bumpedAt!).inSeconds;
      const intervalSeconds = 5 * 60; // 5분 = 300초
      if (diffInSeconds < intervalSeconds) {
        final remainingSec = intervalSeconds - diffInSeconds;
        final remainingMin = (remainingSec / 60).ceil();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: const Color(0xFF1E293B),
            content: Row(
              children: [
                const Icon(Icons.access_time_rounded, color: Colors.amber, size: 20),
                const SizedBox(width: 8),
                Text('게시글 끌어올리기는 5분 간격으로 가능합니다. (약 $remainingMin분 후 가능)'),
              ],
            ),
          ),
        );
        return;
      }
    }

    setState(() {
      post.bumpedAt = now;
    });

    // 전역 리스트 gRidePosts 및 메모리 동기화
    final idx = gRidePosts.indexWhere((p) => (p.id.isNotEmpty && p.id == post.id) || (p.title == post.title && p.authorName == post.authorName));
    if (idx != -1) {
      gRidePosts[idx].bumpedAt = now;
    }

    if (post.id.isNotEmpty) {
      AppFirebaseService.instance.bumpRidePost(post.id, now);
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: Color(0xFF1E3A8A),
        content: Row(
          children: [
            Icon(Icons.bolt_rounded, color: Colors.amber, size: 20),
            SizedBox(width: 8),
            Text('⚡ 게시글을 목록 최상단으로 끌어올렸습니다.'),
          ],
        ),
      ),
    );
  }

  void _joinRide() {
    if (!ensureUserLoggedIn(context, actionName: '모임에 참여')) return;

    if (gPostBanUntil != null && DateTime.now().isBefore(gPostBanUntil!)) {
      final remainingMin = gPostBanUntil!.difference(DateTime.now()).inMinutes;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade800,
          content: Text('🚨 슬로프 파티 중도 퇴장 페널티로 인해 앞으로 ${remainingMin + 1}분 동안 참가 신청이 제한됩니다.'),
        ),
      );
      return;
    }

    if (widget.post.isFull) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('모집 정원이 마감되었습니다.')),
      );
      return;
    }

    // 🔒 차단한 사용자가 참여 중인지 체크 (익명성 유지하며 노티)
    final hasBlockedParticipant = widget.post.participantNames.any(
      (name) => gCurrentUser?.isUserBlocked(name) ?? false,
    );

    if (hasBlockedParticipant) {
      _showBlockedParticipantWarningDialog();
      return;
    }

    _executeJoinRide();
  }

  void _showBlockedParticipantWarningDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 24),
            SizedBox(width: 8),
            Text('차단된 사용자 참여 안내', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
          ],
        ),
        content: const Text(
          '이 모임의 참가자 중 회원님이 차단하신 사용자가 1명 포함되어 있습니다.\n\n불편한 만남을 방지하기 위해 참여 전 확인을 권장합니다. 그래도 참여하시겠습니까?',
          style: TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _executeJoinRide();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('그래도 참여하기'),
          ),
        ],
      ),
    );
  }

  void _executeJoinRide() {
    final String myAssignedName;
    if (widget.post.isAnonymous) {
      myAssignedName = widget.post.getNextAnonymousName();
    } else {
      myAssignedName = gCurrentUser?.nickname ?? '익명의 라이더';
    }

    setState(() {
      widget.post.isJoined = true;
      widget.post.currentMembers += 1;
      if (!widget.post.participantNames.contains(myAssignedName)) {
        widget.post.participantNames.add(myAssignedName);
      }
      widget.post.chatMessages.add(
        ChatMessage(
          sender: '시스템',
          text: '새로운 슬로프 메이트($myAssignedName)가 대화방에 참여했습니다! 👋\n만남 장소와 착용 복장을 조율해보세요.',
          time: DateTime.now(),
          isSystem: true,
        ),
      );
    });

    // 🚀 Firestore 실시간 참여 동기화
    if (widget.post.id.isNotEmpty) {
      AppFirebaseService.instance.toggleJoinRidePost(widget.post.id, myAssignedName);
    }

    // 🔔 방장에게 동행 참가 푸시 알림 전송 (상대방 기기만 수신)
    final authorUid = widget.post.authorUid;
    NotificationService.instance.notifyRider(
      senderNickname: myAssignedName,
      targetAuthorName: widget.post.authorName,
      targetParticipants: [widget.post.authorName],
      targetUids: (authorUid != null && authorUid.isNotEmpty) ? [authorUid] : null,
      title: '🎉 [${widget.post.resortName.split(' ')[0]}] 동행 참가 알림',
      body: '\'$myAssignedName\' 님이 \'${widget.post.title}\' 모임에 참가했습니다!',
      type: 'ride_join',
      postId: widget.post.id,
    );

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: Color(0xFF1E3A8A),
        content: Text('동행 참가 신청이 완료되었습니다! 대화방에 입장해보세요. 🎉'),
      ),
    );
  }


  void _showBlockAuthorDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('작성자 차단', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('\'${widget.post.authorName}\' 님을 차단하시겠습니까?\n\n차단 시 해당 작성자의 글이 목록에서 숨김 처리되며, 향후 참가 시 알림이 제공됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('취소', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              if (gCurrentUser != null) {
                final target = (widget.post.authorUid != null && widget.post.authorUid!.isNotEmpty)
                    ? widget.post.authorUid!
                    : widget.post.authorName;
                gCurrentUser!.blockUser(target);
                AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
              }
              Navigator.pop(context);
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: const Color(0xFF1E3A8A),
                  content: Text('\'${widget.post.authorName}\' 님을 차단했습니다.'),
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

  void _showDeletePostDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: Colors.red, size: 22),
            SizedBox(width: 8),
            Text('모집글 삭제', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: const Text(
          '작성하신 같이타요 모집글을 삭제하시겠습니까?\n\n삭제 시 목록에서 즉시 제거되며 대화방이 닫힙니다.',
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
              if (widget.post.id.isNotEmpty) {
                await AppFirebaseService.instance.deleteRidePost(widget.post.id);
              }
              markRidePostDeleted(widget.post);
              if (!mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('모집글이 삭제되었습니다.'), backgroundColor: Colors.black87),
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
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<RidePost>>(
      valueListenable: gRidePostsNotifier,
      builder: (context, allPosts, _) {
        final post = allPosts.firstWhere(
          (p) => p.id.isNotEmpty && p.id == widget.post.id,
          orElse: () => widget.post,
        );
        final bool canEnterChat = post.canAccessChat;

        return Scaffold(
      appBar: AppBar(
        title: const Text('모집글 상세 정보'),
        actions: [
          if (canEnterChat)
            IconButton(
              icon: const Icon(Icons.mark_chat_unread_rounded, color: Color(0xFF2563EB)),
              tooltip: '대화방 열기',
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ChatRoomScreen(post: post)),
                ).then((_) => setState(() {}));
              },
            ),
          if (post.isAuthor)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Colors.black87),
              onSelected: (val) {
                if (val == 'bump') {
                  _handleBumpPost();
                } else if (val == 'delete') {
                  _showDeletePostDialog();
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'bump',
                  child: Row(
                    children: [
                      Icon(Icons.bolt_rounded, size: 18, color: Colors.amber),
                      SizedBox(width: 8),
                      Text('게시글 끌어올리기', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red),
                      SizedBox(width: 8),
                      Text('모집글 삭제하기', style: TextStyle(fontSize: 13, color: Colors.red, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              ],
            )
          else
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert, color: Colors.black87),
              onSelected: (val) {
                if (val == 'hide') {
                  setState(() {
                    hideContentPermanently(post.id);
                  });
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      backgroundColor: Color(0xFF1E3A8A),
                      content: Text('게시글이 회원님의 피드에서 즉시 숨김(삭제) 처리되었습니다.'),
                    ),
                  );
                } else if (val == 'block') {
                  _showBlockAuthorDialog();
                } else if (val == 'report') {
                  final currentUserId = gCurrentUser?.id ?? 'me';
                  if (post.reportedUserIds.contains(currentUserId)) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('이미 신고가 접수된 모집글입니다.')),
                    );
                    return;
                  }

                  showReportContentDialog(
                    context: context,
                    targetType: '모집글',
                    targetAuthor: post.authorName,
                    currentReportCount: post.reportCount,
                    onReportSuccess: (catId, catName, details) {
                      setState(() {
                        hideContentPermanently(post.id);
                        post.reportCount += 1;
                        post.reportedUserIds.add(currentUserId);
                        if (post.reportCount >= 3) {
                          post.isBlinded = true;
                        }
                      });

                      // 🚨 Firestore 실시간 신고 및 3회 자동 블라인드 저장
                      if (post.id.isNotEmpty) {
                        AppFirebaseService.instance.reportRidePost(post.id, currentUserId);
                      }

                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          backgroundColor: Color(0xFF1E3A8A),
                          content: Text('🚨 신고가 접수되어 피드에서 즉시 숨김 처리되었습니다. (24시간 이내 관리자 검토 후 영구 조치)'),
                        ),
                      );
                    },
                  );
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'hide',
                  child: Row(
                    children: [
                      Icon(Icons.visibility_off_outlined, size: 16, color: Colors.black87),
                      SizedBox(width: 8),
                      Text('이 글 피드에서 즉시 숨기기', style: TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'report',
                  child: Row(
                    children: [
                      Icon(Icons.flag_outlined, size: 16, color: Colors.orange),
                      SizedBox(width: 8),
                      Text('게시글 신고하기 (24h 검토)', style: TextStyle(fontSize: 13)),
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
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(18.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: const Color(0xFF2563EB).withValues(alpha: 0.15),
                  child: const Icon(Icons.person, color: Color(0xFF2563EB)),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(post.authorName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                        if (post.isAnonymous) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.3)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.shield_rounded, size: 10, color: Color(0xFF2563EB)),
                                SizedBox(width: 2),
                                Text('익명모드', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    Text('모집현황: ${post.currentMembers}/${post.maxMembers + 1}명', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                  ],
                ),
                const Spacer(),
                if (post.isAuthor)
                  const Chip(label: Text('내가 작성함', style: TextStyle(fontSize: 11)))
                else if (post.isJoined)
                  const Chip(label: Text('참가 중', style: TextStyle(fontSize: 11, color: Colors.green))),
              ],
            ),

            const SizedBox(height: 18),
            if (post.isNewbiePost) ...[
              Builder(
                builder: (_) {
                  final mode = getNewbieModeInfo(post.newbieMode);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: mode.bgColor,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: mode.color.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      '${mode.emoji} ${mode.label}',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: mode.color),
                    ),
                  );
                },
              ),
            ],
            Text(
              post.title,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold, height: 1.3),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                children: [
                  _buildInfoRow('스키장', post.resortName),
                  const Divider(height: 16),
                  _buildInfoRow('슬로프', post.slopes.join(', ')),
                  const Divider(height: 16),
                  _buildInfoRow('종목/스타일', '${post.discipline} (${post.style})'),
                  const Divider(height: 16),
                  if (post.isNewbiePost && post.currentAbility.isNotEmpty) ...[
                    _buildInfoRow(post.newbieMode == 'mentor' ? '스승 실력' : '현재 실력', post.currentAbility),
                    const Divider(height: 16),
                  ] else ...[
                    _buildInfoRow('실력 레벨', post.skillLevel),
                    const Divider(height: 16),
                  ],
                  if (post.isNewbiePost && post.growthGoal.isNotEmpty) ...[
                    _buildInfoRow(post.newbieMode == 'mentor' ? '조언 가능' : '성장 방향성', post.growthGoal),
                    const Divider(height: 16),
                  ],
                  _buildInfoRow('모집 목적', post.purpose),
                  const Divider(height: 16),
                  _buildInfoRow('일정/시간대', '${post.dateText} • ${post.timeSlot}'),
                ],
              ),
            ),
            if (post.isNewbiePost) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFA7F3D0)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.verified_user_outlined, size: 17, color: Color(0xFF059669)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '100% 무료 순수 동행·조언 전용입니다. 유료 강습·금전 요구나 성별 편향 언행 발견 시 즉시 신고해 주세요.',
                        style: TextStyle(fontSize: 11.5, color: Color(0xFF065F46), fontWeight: FontWeight.w600, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 18),
            const Text('상세 설명 및 라이딩 계획', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Text(
                post.content.isNotEmpty ? post.content : '작성된 추가 설명이 없습니다.',
                style: TextStyle(fontSize: 13.5, color: Colors.grey.shade800, height: 1.45),
              ),
            ),
            if (post.isNewbiePost)
              NewbieApplicationsSection(
                post: post,
                onStateChanged: () {
                  if (mounted) setState(() {});
                },
              ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: canEnterChat ? Colors.green.shade50 : const Color(0xFF2563EB).withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: canEnterChat ? Colors.green.shade200 : const Color(0xFF2563EB).withValues(alpha: 0.2)),
              ),
              child: Row(
                children: [
                  Icon(
                    canEnterChat ? Icons.mark_chat_unread_rounded : Icons.lock_outline_rounded,
                    size: 18,
                    color: canEnterChat ? Colors.green.shade700 : const Color(0xFF2563EB),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      canEnterChat
                          ? '현재 참여 중입니다. 하단 버튼이나 우측 플로팅 말풍선 아이콘으로 만남 위치/착장을 조율하세요!'
                          : (post.isNewbiePost
                              ? '뉴비존은 승인제로 운영됩니다. 하단 [신청서 보내기] 후 글 작성자가 실력과 방향성을 확인하고 수락하면 전용 대화방이 열립니다.'
                              : '만남 장소와 착장 조율은 참가자 전용 대화방에서 비공개로 진행됩니다. [참가하기] 후 입장할 수 있습니다.'),
                      style: TextStyle(
                        fontSize: 12,
                        color: canEnterChat ? Colors.green.shade800 : Colors.blue.shade900,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
        ),
        child: SafeArea(
          child: post.isExpired
              ? Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.lock_clock_outlined, size: 16, color: Colors.grey),
                      SizedBox(width: 6),
                      Text(
                        '모집 일정이 만료되어 대화방이 자동 종료되었습니다',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.grey),
                      ),
                    ],
                  ),
                )
              : canEnterChat
                  ? Row(
                      children: [
                        if (post.isAuthor && !post.isExpired) ...[
                          Expanded(
                            flex: 4,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF2563EB),
                                side: const BorderSide(color: Color(0xFF2563EB), width: 1.5),
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: _handleBumpPost,
                              icon: const Icon(Icons.bolt_rounded, size: 18),
                              label: const Text('끌어올리기', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold)),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                        Expanded(
                          flex: 6,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF2563EB),
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => ChatRoomScreen(post: post)),
                              ).then((_) => setState(() {}));
                            },
                            icon: const Icon(Icons.mark_chat_unread_rounded),
                            label: const Text('대화방 열기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    )
                  : (post.isNewbiePost
                      ? StreamBuilder<List<NewbieApplication>>(
                          stream: AppFirebaseService.instance.streamNewbieApplications(post.id),
                          builder: (context, snap) {
                            final myUid = gCurrentUser?.id ?? '';
                            final apps = snap.data ?? [];
                            final myMatches = myUid.isNotEmpty
                                ? apps.where((a) => a.applicantUid == myUid).toList()
                                : <NewbieApplication>[];
                            final myApp = myMatches.isNotEmpty ? myMatches.first : null;
                            final mode = getNewbieModeInfo(post.newbieMode);

                            if (myApp != null && myApp.status == 'pending') {
                              return OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: const Color(0xFFB45309),
                                  side: const BorderSide(color: Color(0xFFF59E0B), width: 1.5),
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: () async {
                                  await AppFirebaseService.instance.cancelNewbieApplication(
                                    postId: post.id,
                                    applicantUid: myUid,
                                  );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('참여 신청을 취소했습니다.')),
                                    );
                                  }
                                },
                                icon: const Icon(Icons.hourglass_top_rounded, size: 18),
                                label: const Text(
                                  '작성자 수락 대기 중 (터치 시 신청 취소)',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                                ),
                              );
                            }

                            if (myApp != null && myApp.status == 'rejected') {
                              return FilledButton(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Colors.grey.shade400,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                onPressed: null,
                                child: const Text(
                                  '이번 동행은 성사되지 않았습니다',
                                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold),
                                ),
                              );
                            }

                            return FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: post.isFull ? Colors.grey : mode.color,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              onPressed: post.isFull
                                  ? null
                                  : () async {
                                      final sent = await showNewbieApplicationSheet(
                                        context: context,
                                        post: post,
                                      );
                                      if (sent && context.mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(
                                            backgroundColor: mode.color,
                                            content: const Text('📩 신청서를 보냈습니다! 작성자가 수락하면 대화방이 열립니다.'),
                                          ),
                                        );
                                      }
                                    },
                              child: Text(
                                post.isFull
                                    ? '모집이 마감되었습니다'
                                    : (post.newbieMode == 'mentee'
                                        ? '🤝 일일스승 신청서 보내기 (승인제)'
                                        : (post.newbieMode == 'mentor'
                                            ? '🙋‍♂️ 일일제자 신청서 보내기 (${post.currentMembers}/${post.maxMembers + 1}명)'
                                            : '🐣 뉴비끼리 참여 신청서 보내기 (${post.currentMembers}/${post.maxMembers + 1}명)')),
                                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                              ),
                            );
                          },
                        )
                      : FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: post.isFull ? Colors.grey : const Color(0xFF2563EB),
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: post.isFull ? null : _joinRide,
                          child: Text(
                            post.isFull ? '모집이 마감되었습니다' : '같이 타기 참가하기 (${post.currentMembers}/${post.maxMembers + 1}명)',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                        )),
        ),
      ),
    );
      },
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      children: [
        SizedBox(
          width: 80,
          child: Text(label, style: const TextStyle(fontSize: 13, color: Colors.grey, fontWeight: FontWeight.w500)),
        ),
        Expanded(
          child: Text(value, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }
}

// -------------------------------------------------------------
// 참가자 전용 대화방 화면
// -------------------------------------------------------------
