part of '../main.dart';

class ChatRoomScreen extends StatefulWidget {
  final RidePost post;

  const ChatRoomScreen({super.key, required this.post});

  @override
  State<ChatRoomScreen> createState() => _ChatRoomScreenState();
}

class _ChatRoomScreenState extends State<ChatRoomScreen> {
  // 🕯️ 최신 모집글 상태 (방장이 방을 종료하면 실시간 목록에서 closedAt 이 반영됨)
  RidePost get _livePost {
    if (widget.post.id.isEmpty) return widget.post;
    for (final p in gRidePosts) {
      if (p.id == widget.post.id) return p;
    }
    return widget.post;
  }

  String _endedRoomNotice() {
    final post = _livePost;
    final until = post.roomReadableUntil;
    final untilText = until == null
        ? ''
        : ' ${until.month}월 ${until.day}일 ${until.hour.toString().padLeft(2, '0')}:${until.minute.toString().padLeft(2, '0')}까지 대화 내용을 볼 수 있어요.';
    return post.isClosed
        ? '방장이 모임을 종료했습니다.$untilText'
        : '모집 일정이 만료(익일 02:00)되어 대화방이 종료되었습니다.$untilText';
  }

  final TextEditingController _msgController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  /// 💬 메시지 구독은 한 번만 (화면이 다시 그려질 때마다 재구독하지 않도록)
  late final Stream<List<ChatMessage>> _messageStream = widget.post.id.isNotEmpty
      ? AppFirebaseService.instance.streamChatMessages(widget.post.id)
      : const Stream.empty();

  /// 📌 위쪽 대화를 보는 동안 고정해 둔 목록 (null = 맨 아래에서 최신 대화를 보는 중)
  /// 새 메시지를 목록에 바로 넣지 않아 보던 위치가 움직이지 않고, 맨 아래로 돌아오면 한꺼번에 반영
  List<ChatMessage>? _heldMessages;
  List<ChatMessage> _latestMessages = const [];
  DateTime? _newestMessageTime;

  void _onChatScroll() {
    final offset = _scrollController.offset;
    if (_heldMessages == null && offset > 60) {
      _heldMessages = List.of(_latestMessages);
    } else if (_heldMessages != null && offset <= 1) {
      setState(() => _heldMessages = null);
    }
  }

  void _scrollToLatest() {
    if (_heldMessages != null) setState(() => _heldMessages = null);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.animateTo(
        0, // 목록이 아래쪽 기준(reverse)이라 0이 항상 정확한 맨 아래
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    });
  }

  /// 고정된 동안 도착한 상대방의 가장 최근 메시지 (차단한 사용자 제외)
  ChatMessage? _newestUnseenMessage() {
    final held = _heldMessages;
    if (held == null || held.isEmpty) return null;
    final seenUntil = held.lastWhere((m) => !m.isMe, orElse: () => held.last).time;
    for (final m in _latestMessages.reversed) {
      if (!m.time.isAfter(seenUntil)) return null;
      if (!m.isMe && !_isMessageFromBlockedUser(m)) return m;
    }
    return null;
  }

  Widget _buildNewMessageBanner(ChatMessage msg) {
    return Material(
      key: const ValueKey('chat_new_message_banner'),
      color: context.pal.card,
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: context.pal.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _scrollToLatest,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              if (!msg.isSystem) ...[
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 110),
                  child: Text(
                    msg.sender,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: context.pal.sub),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  msg.previewText.replaceAll('\n', ' '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: context.pal.text),
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: context.pal.sub),
            ],
          ),
        ),
      ),
    );
  }

  final ImagePicker _mediaPicker = ImagePicker();

  /// 📎 사진/동영상 업로드 진행 상태 (null = 업로드 중 아님)
  double? _mediaUploadProgress;
  String _mediaUploadLabel = '';

  /// 동영상 첨부 제한 (데이터·저장공간 보호)
  static const Duration kChatVideoMaxDuration = Duration(seconds: 60);
  static const int kChatVideoMaxBytes = 50 * 1024 * 1024;
  StreamSubscription<Map<String, dynamic>?>? _postDocSub;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onChatScroll);
    gActiveChatPostId = widget.post.id;
    gUnreadCountByPostId[widget.post.id] = 0;
    widget.post.unreadCount = 0;
    for (final p in gRidePosts) {
      if (p.id == widget.post.id) p.unreadCount = 0;
    }
    final unreadTotal = gRidePosts.where((p) => p.canAccessChat).fold<int>(0, (acc, p) => acc + p.unreadCount);
    gUnreadChatCountNotifier.value = unreadTotal;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      gRidePostsNotifier.value = List<RidePost>.from(gRidePosts);
    });
    if (unreadTotal == 0) {
      NotificationService.instance.clearAllNotificationsAndBadge();
    }

    if (widget.post.id.isNotEmpty) {
      _postDocSub = AppFirebaseService.instance
          .streamGatheringDoc(widget.post.id)
          .listen((data) {
        if (!mounted || data == null) return;
        final pNames = List<String>.from(data['participantNames'] ?? []);
        final pUids = List<String>.from(data['participantUids'] ?? []);
        final membersCount = (data['currentMembers'] as num?)?.toInt() ?? pNames.length;
        final refillNeeded = (data['needsRefill'] as bool?) ?? false;
        final memberLeft = (data['hasMemberLeft'] as bool?) ?? widget.post.hasMemberLeft;

        setState(() {
          widget.post.participantNames = pNames;
          widget.post.participantUids = pUids;
          widget.post.currentMembers = membersCount;
          widget.post.needsRefill = refillNeeded;
          widget.post.hasMemberLeft = memberLeft;
        });
      });
    }
  }

  @override
  void dispose() {
    if (gActiveChatPostId == widget.post.id) {
      gActiveChatPostId = null;
    }
    _postDocSub?.cancel();
    _msgController.dispose();
    _scrollController.dispose();
    gUnreadCountByPostId[widget.post.id] = 0;
    widget.post.unreadCount = 0;
    for (final p in gRidePosts) {
      if (p.id == widget.post.id) p.unreadCount = 0;
    }
    final unreadTotal = gRidePosts.where((p) => p.canAccessChat).fold<int>(0, (acc, p) => acc + p.unreadCount);
    gUnreadChatCountNotifier.value = unreadTotal;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      gRidePostsNotifier.value = List<RidePost>.from(gRidePosts);
    });
    if (unreadTotal == 0) {
      NotificationService.instance.clearAllNotificationsAndBadge();
    }
    super.dispose();
  }

  String _formatMessageTime(DateTime dt) {
    final period = dt.hour < 12 ? '오전' : '오후';
    final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final minute = dt.minute.toString().padLeft(2, '0');
    return '$period $hour:$minute';
  }

  void _sendMessage() {
    if (_livePost.isRoomEnded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('종료된 대화방에서는 메시지를 전송할 수 없습니다.')),
      );
      return;
    }
    final text = _msgController.text.trim();
    if (text.isEmpty) return;
    if (!ensureUserLoggedIn(context, actionName: '채팅 메시지를 전송')) return;

    // 🛡️ 금칙어 & 외부 링크 실시간 필터링
    // (운영자 안내에는 업데이트 링크 등이 필요하므로 운영자 방의 운영자만 제외)
    final filterError = widget.post.isOperatorRoom && isOperatorAccount ? null : ContentFilterService.validate(text);
    if (filterError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.pal.danger,
          content: Text(filterError),
        ),
      );
      return;
    }

    final myNickname = _myChatNickname();
    final newMsg = ChatMessage(
      sender: myNickname,
      senderUid: gCurrentUser?.id,
      realSenderName: gCurrentUser?.nickname,
      text: text,
      time: DateTime.now(),
      isMe: true,
    );

    _deliverMessage(newMsg, myNickname);
    _msgController.clear();
  }

  /// 대화방 내 내 표시 이름 (익명방이면 익명 배정명)
  String _myChatNickname() {
    // 🎉 이벤트 매칭 방: 이벤트 닉네임(참여자 목록의 내 이름)으로 표시
    if (widget.post.id.startsWith('event_match_')) {
      final i = widget.post.participantUids.indexOf(gCurrentUser?.id ?? '');
      if (i != -1 && i < widget.post.participantNames.length) return widget.post.participantNames[i];
    }
    if (widget.post.isAnonymous) {
      if (widget.post.isAuthor) {
        return '익명의라이더 A (방장)';
      }
      return widget.post.participantNames.firstWhere(
        (name) => name != widget.post.authorName && name.startsWith('익명의라이더'),
        orElse: () => '익명의라이더 B',
      );
    }
    return gCurrentUser?.nickname ?? '익명의 라이더';
  }

  bool _ensureCanSend() {
    if (_livePost.isRoomEnded) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('종료된 대화방에서는 메시지를 전송할 수 없습니다.')),
      );
      return false;
    }
    return ensureUserLoggedIn(context, actionName: '채팅 메시지를 전송');
  }

  /// 📎 + 버튼: 사진/동영상 첨부 시트
  Future<void> _showMediaAttachSheet() async {
    if (_mediaUploadProgress != null) return;
    if (!_ensureCanSend()) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              key: const ValueKey('chat_attach_gallery_photo'),
              leading: Icon(Icons.photo_library_outlined, color: context.pal.acct),
              title: const Text('앨범에서 사진 보내기'),
              onTap: () => Navigator.pop(ctx, 'gallery_photo'),
            ),
            ListTile(
              key: const ValueKey('chat_attach_camera_photo'),
              leading: Icon(Icons.photo_camera_outlined, color: context.pal.acct),
              title: const Text('카메라로 찍어서 보내기'),
              onTap: () => Navigator.pop(ctx, 'camera_photo'),
            ),
            ListTile(
              key: const ValueKey('chat_attach_gallery_video'),
              leading: Icon(Icons.video_library_outlined, color: context.pal.acct),
              title: const Text('앨범에서 동영상 보내기'),
              subtitle: Text('최대 ${kChatVideoMaxDuration.inSeconds}초 · 50MB', style: const TextStyle(fontSize: 12)),
              onTap: () => Navigator.pop(ctx, 'gallery_video'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;

    XFile? picked;
    final isVideo = choice == 'gallery_video';
    try {
      if (isVideo) {
        picked = await _mediaPicker.pickVideo(
          source: ImageSource.gallery,
          maxDuration: kChatVideoMaxDuration,
        );
      } else {
        picked = await _mediaPicker.pickImage(
          source: choice == 'camera_photo' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 1920,
          maxHeight: 1920,
          imageQuality: 82,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('사진·동영상에 접근할 수 없어요. 설정에서 권한을 확인해주세요.')),
        );
      }
      return;
    }
    if (picked == null || !mounted) return;

    if (isVideo) {
      final size = await picked.length();
      if (size > kChatVideoMaxBytes) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('동영상은 50MB 이하만 보낼 수 있어요.')),
          );
        }
        return;
      }
    }

    await _uploadAndSendMedia(picked.path, isVideo: isVideo);
  }

  Future<void> _uploadAndSendMedia(String filePath, {required bool isVideo}) async {
    if (widget.post.id.isEmpty) return;
    setState(() {
      _mediaUploadProgress = 0;
      _mediaUploadLabel = isVideo ? '동영상 보내는 중' : '사진 보내는 중';
    });

    final url = await AppFirebaseService.instance.uploadChatMediaFile(
      postId: widget.post.id,
      filePath: filePath,
      isVideo: isVideo,
      onProgress: (p) {
        if (mounted) setState(() => _mediaUploadProgress = p);
      },
    );

    if (!mounted) return;
    setState(() => _mediaUploadProgress = null);

    if (url == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isVideo ? '동영상 전송에 실패했어요. 다시 시도해주세요.' : '사진 전송에 실패했어요. 다시 시도해주세요.')),
      );
      return;
    }

    final myNickname = _myChatNickname();
    final mediaMsg = ChatMessage(
      sender: myNickname,
      senderUid: gCurrentUser?.id,
      realSenderName: gCurrentUser?.nickname,
      text: '',
      time: DateTime.now(),
      isMe: true,
      mediaUrl: url,
      mediaType: isVideo ? 'video' : 'image',
    );
    _deliverMessage(mediaMsg, myNickname);
  }

  /// 메시지 로컬 반영 + Firestore 저장 + 상대방 푸시 + 스크롤
  void _deliverMessage(ChatMessage newMsg, String myNickname) {
    setState(() {
      widget.post.chatMessages.add(newMsg);
    });

    // 🚀 Firestore 실시간 메시지 전송
    if (widget.post.id.isNotEmpty) {
      AppFirebaseService.instance.sendChatMessage(widget.post.id, newMsg);
    }

    // 🔔 대화방 참가자들에게 푸시 알림 전송 (발신자 본인 기기 제외, 상대방 기기들만 수신)
    final targetParticipants = List<String>.from(widget.post.participantNames);
    if (!targetParticipants.contains(widget.post.authorName)) {
      targetParticipants.add(widget.post.authorName);
    }
    targetParticipants.remove(myNickname);

    final targetUids = List<String>.from(widget.post.participantUids);
    if (widget.post.authorUid != null &&
        widget.post.authorUid!.isNotEmpty &&
        !targetUids.contains(widget.post.authorUid)) {
      targetUids.add(widget.post.authorUid!);
    }
    final myUid = AppFirebaseService.instance.currentUid;
    targetUids.remove(myUid);

    // 🔔 대화방에 나 외의 실제 수신자가 있을 때만 알림 문서 기록 (혼자 있는 방 메시지 오발송·불필요 과금 원천 차단)
    if (targetUids.isNotEmpty || targetParticipants.isNotEmpty) {
      NotificationService.instance.notifyRider(
        senderNickname: myNickname,
        targetAuthorName: widget.post.authorName,
        targetParticipants: targetParticipants,
        targetUids: targetUids.isNotEmpty ? targetUids : null,
        title: '[${widget.post.resortName.split(' ')[0]}] 새 메시지',
        body: '$myNickname: ${newMsg.previewText}',
        type: 'chat_message',
        postId: widget.post.id,
      );
    }

    _scrollToLatest();
  }

  bool _isMessageFromBlockedUser(ChatMessage msg) {
    if (msg.isMe || msg.isSystem) return false;
    final user = gCurrentUser;
    if (user == null) return false;
    if (msg.senderUid != null && msg.senderUid == user.id) return false;
    if (msg.realSenderName != null && msg.realSenderName == user.nickname) return false;
    if (msg.senderUid != null && msg.senderUid!.isNotEmpty) {
      if (user.isUserBlocked(msg.senderUid!, uid: msg.senderUid)) return true;
    }
    if (msg.realSenderName != null && msg.realSenderName!.isNotEmpty) {
      if (user.isUserBlocked(msg.realSenderName!)) return true;
    }
    if (!msg.sender.startsWith('익명의') && !msg.sender.startsWith('익명')) {
      if (user.isUserBlocked(msg.sender)) return true;
    }
    return false;
  }

  void _showBlockParticipantModal() {
    final myUid = gCurrentUser?.id ?? '';
    final String myAssignedName;
    if (widget.post.isAnonymous) {
      if (widget.post.isAuthor) {
        myAssignedName = '익명의라이더 A';
      } else {
        myAssignedName = widget.post.participantNames.firstWhere(
          (name) => name != widget.post.authorName && (name.startsWith('익명의라이더') || name.startsWith('익명의 라이더')),
          orElse: () => '',
        );
      }
    } else {
      myAssignedName = gCurrentUser?.nickname ?? '';
    }
    final myRealName = gCurrentUser?.nickname ?? '';

    final otherParticipants = <Map<String, String>>[];
    if (!widget.post.isAuthor &&
        widget.post.authorName.isNotEmpty &&
        widget.post.authorName != myAssignedName &&
        widget.post.authorName != myRealName &&
        (widget.post.authorUid == null || widget.post.authorUid != myUid)) {
      otherParticipants.add({
        'name': widget.post.authorName,
        'uid': widget.post.authorUid ?? '',
      });
    }

    for (int i = 0; i < widget.post.participantNames.length; i++) {
      final p = widget.post.participantNames[i];
      final pUid = (i < widget.post.participantUids.length) ? widget.post.participantUids[i] : '';
      if (p.isNotEmpty &&
          p != myAssignedName &&
          p != myRealName &&
          p != '나' &&
          p != '나 (방장)' &&
          (pUid.isEmpty || pUid != myUid) &&
          !otherParticipants.any((item) => item['name'] == p && item['uid'] == pUid)) {
        otherParticipants.add({
          'name': p,
          'uid': pUid,
        });
      }
    }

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
                  decoration: BoxDecoration(color: context.pal.card2, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Icon(Icons.shield_outlined, color: context.pal.danger, size: 22),
                  SizedBox(width: 8),
                  Text('비매너 참가자 차단 및 신고', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
                ],
              ),
              const SizedBox(height: 6),
              Text('차단 시 해당 사용자의 글과 후기가 숨김 처리되며, 향후 대화 및 참가 시 알림이 제공됩니다.', style: TextStyle(fontSize: 12, color: context.pal.sub)),
              const SizedBox(height: 16),
              if (otherParticipants.isEmpty)
                Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(child: Text('차단할 수 있는 다른 참가자가 없습니다.', style: TextStyle(color: context.pal.sub))),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: otherParticipants.length,
                    separatorBuilder: (context, index) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final item = otherParticipants[index];
                      final name = item['name'] ?? '';
                      final targetUid = item['uid'] ?? '';
                      final isBlocked = (targetUid.isNotEmpty)
                          ? (gCurrentUser?.isUserBlocked(targetUid, uid: targetUid) ?? false)
                          : (gCurrentUser?.isUserBlocked(name) ?? false);

                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        leading: CircleAvatar(
                          backgroundColor: isBlocked ? context.pal.dangerSoft : context.pal.acct.withValues(alpha: 0.1),
                          child: Icon(
                            isBlocked ? Icons.block_rounded : Icons.person,
                            color: isBlocked ? context.pal.danger : context.pal.acct,
                            size: 18,
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                            if (isBlocked) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: context.pal.dangerSoft,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: context.pal.dangerLine, width: 0.8),
                                ),
                                child: Text('차단됨', style: TextStyle(fontSize: 10, color: context.pal.danger, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ],
                        ),
                        trailing: ElevatedButton(
                          onPressed: () {
                            final blockTarget = targetUid.isNotEmpty ? targetUid : name;
                            if (!isBlocked) {
                              // 🚫 차단은 확인 후 차단 + 대화방 퇴장
                              Navigator.pop(context);
                              _confirmBlockAndLeave(name, blockTarget);
                              return;
                            }
                            setState(() {
                              if (isBlocked) {
                                gCurrentUser?.unblockUser(blockTarget);
                              } else {
                                gCurrentUser?.blockUser(blockTarget);
                              }
                              if (gCurrentUser != null) {
                                AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
                              }
                            });
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                backgroundColor: isBlocked ? context.pal.text : context.pal.danger,
                                content: Text(isBlocked ? '\'$name\' 님 차단을 해제했습니다.' : '\'$name\' 님을 차단했습니다.'),
                              ),
                            );
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: isBlocked ? context.pal.card2 : context.pal.dangerSoft,
                            foregroundColor: isBlocked ? context.pal.text : context.pal.danger,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: Text(isBlocked ? '차단 해제' : '차단하기', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _confirmBlockAndLeave(String name, String blockTarget) {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.block_rounded, color: context.pal.danger, size: 22),
            const SizedBox(width: 8),
            const Text('차단하기', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: Text(
          '\'$name\' 님을 차단하시겠습니까?\n\n차단하면 이 대화방에서 나가게 되며, 앞으로 서로의 글과 모임이 보이지 않습니다.',
          style: const TextStyle(fontSize: 13.5, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('취소', style: TextStyle(color: context.pal.sub)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(dialogCtx);
              setState(() => gCurrentUser?.blockUser(blockTarget));
              if (gCurrentUser != null) {
                AppFirebaseService.instance.saveUserProfile(gCurrentUser!);
              }
              final isRandomMatch = (widget.post.purpose.contains('랜덤') || widget.post.purpose.contains('파티 매칭')) && !widget.post.purpose.contains('2인 매칭');
              // 차단으로 인한 퇴장은 4인 매칭 중도 퇴장 페널티를 적용하지 않음
              _executeLeave(isRandomMatch: isRandomMatch, applyPenalty: false, blockedName: name);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: context.pal.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('차단하고 나가기'),
          ),
        ],
      ),
    );
  }

  void _confirmLeaveChatRoom() {
    final isRandomMatch = (widget.post.purpose.contains('랜덤') || widget.post.purpose.contains('파티 매칭')) && !widget.post.purpose.contains('2인 매칭');

    if (isRandomMatch) {
      showDialog(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: context.pal.danger, size: 24),
              SizedBox(width: 8),
              Text('4인 매칭 대화방 퇴장 경고', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.pal.dangerSoft,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: context.pal.dangerLine),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '지금 퇴장 시 아래 페널티가 즉시 적용됩니다:',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: context.pal.danger),
                    ),
                    SizedBox(height: 8),
                    Text('1. 오늘의 4인 매칭 기회 즉시 소멸 (금일 재매칭 불가)', style: TextStyle(fontSize: 12, color: context.pal.text, height: 1.35)),
                    SizedBox(height: 4),
                    Text('2. 향후 2시간 동안 모든 메이트 모집글 작성 및 참여 제한', style: TextStyle(fontSize: 12, color: context.pal.text, height: 1.35)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '다른 메이트들의 소중한 라이딩 시간을 보호하기 위해 무분별한 중도 퇴장을 제한하고 있습니다.\n\n정말 대화방에서 퇴장하시겠습니까?',
                style: TextStyle(fontSize: 12.5, color: context.pal.sub, height: 1.4),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text('계속 대화하기', style: TextStyle(color: context.pal.sub, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogCtx);
                _executeLeave(isRandomMatch: true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: context.pal.danger,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('경고 확인 후 퇴장'),
            ),
          ],
        ),
      );
    } else {
      showDialog(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('대화방 나가기', style: TextStyle(fontWeight: FontWeight.bold)),
          content: const Text('대화방에서 나가시겠습니까? 나가시면 참여 목록에서 제외됩니다.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogCtx),
              child: Text('취소', style: TextStyle(color: context.pal.sub)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogCtx);
                _executeLeave(isRandomMatch: false);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: context.pal.danger,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text('나가기'),
            ),
          ],
        ),
      );
    }
  }

  void _executeLeave({required bool isRandomMatch, bool applyPenalty = true, String? blockedName}) {
    final myNickname = gCurrentUser?.nickname ?? '익명의 라이더';
    setState(() {
      widget.post.participantNames.remove(myNickname);
      widget.post.currentMembers = (widget.post.currentMembers - 1).clamp(1, 4);
      widget.post.isJoined = false;

      final sysMsg = ChatMessage(
        sender: '시스템',
        text: isRandomMatch
            ? '$myNickname 님이 대화방을 퇴장하셨습니다 (현재 ${widget.post.currentMembers}명).\n상단 [1명 실시간 충원] 버튼을 눌러 새 메이트를 충원할 수 있습니다'
            : '$myNickname 님이 대화방을 퇴장하셨습니다.',
        time: DateTime.now(),
        isSystem: true,
      );
      widget.post.chatMessages.add(sysMsg);
      if (widget.post.id.isNotEmpty) {
        AppFirebaseService.instance.sendChatMessage(widget.post.id, sysMsg);
        AppFirebaseService.instance.toggleJoinRidePost(widget.post.id, myNickname);
      }
    });

    if (isRandomMatch && applyPenalty) {
      gDailyRandomMatchRemaining = 0;
      gPostBanUntil = DateTime.now().add(const Duration(hours: 2));
    }

    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: (isRandomMatch && applyPenalty) ? context.pal.danger : context.pal.text,
        content: Text(
          blockedName != null
              ? '\'$blockedName\' 님을 차단하고 대화방에서 나왔습니다.'
              : isRandomMatch
                  ? '대화방에서 퇴장했습니다. (향후 2시간 동안 모집글 작성 및 참여가 제한됩니다)'
                  : '대화방에서 퇴장했습니다.',
        ),
      ),
    );
  }


  void _confirmDeletePostAndCloseRoom() {
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Icon(Icons.delete_outline_rounded, color: context.pal.danger, size: 22),
            SizedBox(width: 8),
            Text('모집글 삭제 및 방 종료', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
          ],
        ),
        content: const Text('작성하신 모집글을 삭제하고 대화방을 종료하시겠습니까?\n\n목록에서는 즉시 사라지고, 참여자들은 24시간 동안 대화 내용만 볼 수 있어요. 이후 자동으로 삭제됩니다.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('취소', style: TextStyle(color: context.pal.sub)),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              await endRidePostRoom(widget.post);
              markRidePostDeleted(widget.post);
              if (!mounted) return;
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('모집글이 삭제되고 대화방이 종료되었습니다.'), backgroundColor: Colors.black87),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: context.pal.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('삭제 및 종료'),
          ),
        ],
      ),
    );
  }

  void _bumpFromChatRoom() {
    final post = widget.post;
    final now = DateTime.now();
    if (post.bumpedAt != null) {
      final diff = now.difference(post.bumpedAt!);
      if (diff.inMinutes < 5) {
        final remainingMin = 5 - diff.inMinutes;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: context.pal.sub,
            content: Text('게시글 끌어올리기는 5분 간격으로 가능합니다. (약 $remainingMin분 후 가능)'),
          ),
        );
        return;
      }
    }
    setState(() {
      post.bumpedAt = now;
    });
    for (final p in gRidePosts) {
      if (p.id.isNotEmpty && p.id == post.id) {
        p.bumpedAt = now;
      }
    }
    gRidePostsNotifier.value = List<RidePost>.from(gRidePosts);
    if (post.id.isNotEmpty) {
      AppFirebaseService.instance.bumpRidePost(post.id, now);
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: context.pal.text,
        content: Text('모집글을 목록 최상단으로 끌어올렸습니다! 새 메이트를 기다려보세요.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isRandomMatch = (widget.post.purpose.contains('랜덤') || widget.post.purpose.contains('파티 매칭')) && !widget.post.purpose.contains('2인 매칭');
    final bool needsRefill = isRandomMatch && widget.post.currentMembers < 4;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.post.displayTitle,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              widget.post.isOperatorRoom
                  ? '운영자와 1:1 대화'
                  : '${widget.post.resortName.split(' ')[0]} • 참여자 전용 (${widget.post.currentMembers}/${widget.post.maxMembers + 1}명)',
              style: TextStyle(fontSize: 11.5, color: context.pal.sub),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            icon: Icon(Icons.more_vert, color: context.pal.text),
            onSelected: (val) {
              if (val == 'block') {
                _showBlockParticipantModal();
              } else if (val == 'leave') {
                _confirmLeaveChatRoom();
              } else if (val == 'delete_post') {
                _confirmDeletePostAndCloseRoom();
              }
            },
            itemBuilder: (context) => [
              if (widget.post.isAuthor)
                PopupMenuItem(
                  value: 'delete_post',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline_rounded, size: 16, color: context.pal.danger),
                      SizedBox(width: 8),
                      Text('모집글 삭제 및 방 종료', style: TextStyle(fontSize: 13, color: context.pal.danger, fontWeight: FontWeight.bold)),
                    ],
                  ),
                ),
              PopupMenuItem(
                value: 'block',
                child: Row(
                  children: [
                    Icon(Icons.block_rounded, size: 16, color: context.pal.danger),
                    SizedBox(width: 8),
                    Text('참가자 차단 및 신고', style: TextStyle(fontSize: 13, color: context.pal.danger)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'leave',
                child: Row(
                  children: [
                    Icon(Icons.exit_to_app_rounded, size: 16, color: context.pal.sub),
                    SizedBox(width: 8),
                    Text('대화방 나가기', style: TextStyle(fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: StreamBuilder<List<ChatMessage>>(
        stream: _messageStream,
        builder: (context, snapshot) {
          final previousNewest = _newestMessageTime;
          _latestMessages = (snapshot.hasData && snapshot.data!.isNotEmpty)
              ? snapshot.data!
              : widget.post.chatMessages;
          _newestMessageTime = _latestMessages.isEmpty ? null : _latestMessages.last.time;
          final displayMessages = _heldMessages ?? _latestMessages;
          final unseenMessage = _newestUnseenMessage();
          // 맨 아래 근처에서 새 메시지를 받으면 끝까지 따라 내려감
          if (_heldMessages == null &&
              _newestMessageTime != previousNewest &&
              _scrollController.hasClients &&
              _scrollController.offset > 0) {
            _scrollToLatest();
          }

          final myUid = gCurrentUser?.id ?? '';
          final bool hasBlockedUserInRoom = displayMessages.any((m) => _isMessageFromBlockedUser(m)) ||
              widget.post.participantUids.any((uid) => uid.isNotEmpty && uid != myUid && (gCurrentUser?.isUserBlocked(uid, uid: uid) ?? false)) ||
              (!widget.post.isAuthor && widget.post.authorUid != null && widget.post.authorUid!.isNotEmpty && widget.post.authorUid != myUid && (gCurrentUser?.isUserBlocked(widget.post.authorUid!, uid: widget.post.authorUid) ?? false));

          return Column(
            children: [
              if (hasBlockedUserInRoom)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: context.pal.dangerSoft,
                    border: Border(bottom: BorderSide(color: context.pal.dangerLine)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 16, color: context.pal.danger),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '내가 차단한 사용자가 대화방에 참여 중입니다. 슬로프 만남 시 주의하세요.',
                          style: TextStyle(fontSize: 11.5, color: context.pal.danger, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                )
              else if (_livePost.isRoomEnded)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  color: context.pal.card2,
                  child: Row(
                    children: [
                      Icon(Icons.lock_clock_outlined, size: 16, color: context.pal.sub),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _endedRoomNotice(),
                          style: TextStyle(fontSize: 11.5, color: context.pal.text, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                )
              else if (needsRefill)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: context.pal.warnSoft,
                    border: Border(bottom: BorderSide(color: context.pal.warn)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        widget.post.needsRefill ? Icons.sync_rounded : Icons.group_outlined,
                        size: 18,
                        color: context.pal.warn,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.post.needsRefill
                                  ? '실시간 1명 충원 대기 중 (${widget.post.currentMembers}/4명)'
                                  : '참여자 1명이 퇴장했습니다 (현재 ${widget.post.currentMembers}명)',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: context.pal.warn),
                            ),
                            Text(
                              widget.post.needsRefill
                                  ? '다른 라이더가 4인 매칭 시작 시 이 방으로 즉시 합류합니다.'
                                  : '3명이서 타거나, 실시간으로 1명을 충원할 수 있습니다.',
                              style: TextStyle(fontSize: 11, color: context.pal.warn),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          final newStatus = !widget.post.needsRefill;
                          setState(() {
                            widget.post.needsRefill = newStatus;
                          });
                          if (widget.post.id.isNotEmpty) {
                            await AppFirebaseService.instance.requestRandomMatchRefill(widget.post.id, newStatus);
                          }
                          if (!mounted) return;
                          messenger.showSnackBar(
                            SnackBar(
                              backgroundColor: newStatus ? context.pal.warn : context.pal.sub,
                              content: Text(
                                newStatus
                                    ? '실시간 충원 대기열에 등록되었습니다! 새 메이트가 입장하면 자동 매칭됩니다.'
                                    : '충원 요청이 취소되었습니다.',
                              ),
                            ),
                          );
                        },
                        icon: Icon(widget.post.needsRefill ? Icons.close_rounded : Icons.bolt_rounded, size: 14),
                        label: Text(
                          widget.post.needsRefill ? '충원 취소' : '1명 실시간 충원',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: widget.post.needsRefill ? context.pal.sub : context.pal.warn,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                      ),
                    ],
                  ),
                )
              else if (!isRandomMatch && widget.post.currentMembers <= 1)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: widget.post.hasMemberLeft
                        ? context.pal.warnSoft
                        : context.pal.soft,
                    border: Border(
                      bottom: BorderSide(
                        color: widget.post.hasMemberLeft
                            ? context.pal.warn
                            : context.pal.line,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        widget.post.hasMemberLeft
                            ? Icons.refresh_rounded
                            : Icons.hourglass_empty_rounded,
                        size: 18,
                        color: widget.post.hasMemberLeft
                            ? context.pal.warn
                            : context.pal.acct,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.post.hasMemberLeft
                                  ? '상대방이 퇴장해 모집이 자동으로 다시 열렸어요'
                                  : '아직 참여한 메이트가 없어요',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: widget.post.hasMemberLeft
                                    ? context.pal.warn
                                    : context.pal.text,
                              ),
                            ),
                            const SizedBox(height: 1),
                            Text(
                              widget.post.hasMemberLeft
                                  ? '글을 새로 쓰지 않아도 새 메이트가 참여할 수 있어요.'
                                  : '미리 공지를 남길 수 있으며, 참여자가 들어오면 알림을 보내드려요.',
                              style: TextStyle(
                                fontSize: 11,
                                color: widget.post.hasMemberLeft
                                    ? context.pal.warn
                                    : context.pal.acct,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.post.isAuthor) ...[
                        const SizedBox(width: 8),
                        ElevatedButton.icon(
                          onPressed: _bumpFromChatRoom,
                          icon: const Icon(Icons.bolt_rounded, size: 14),
                          label: const Text(
                            '끌어올리기',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: widget.post.hasMemberLeft
                                ? context.pal.warn
                                : context.pal.acc,
                            foregroundColor: context.pal.on,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                        ),
                      ],
                    ],
                  ),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  color: context.pal.card2,
                  child: Row(
                    children: [
                      Icon(Icons.shield_outlined, size: 16, color: context.pal.sub),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          widget.post.isOperatorRoom
                              ? '같이타요 운영자와의 1:1 대화방이에요. 비밀번호나 결제 정보는 묻지 않아요.'
                              : '참가 승인된 인원만 입장 가능한 대화방입니다. 만남 위치나 복장을 안전하게 조율하세요!',
                          style: TextStyle(fontSize: 11.5, color: context.pal.sub),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                // 아래쪽 기준 목록: 입장하면 바로 최신 메시지가 보이고, 사진이 늦게 떠도 맨 아래가 유지됨
                // (메시지가 적을 때는 shrinkWrap + topCenter로 위에서부터 채움)
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                Align(
                  alignment: Alignment.topCenter,
                  child: ListView.builder(
                  key: const ValueKey('chat_message_list'),
                  reverse: true,
                  shrinkWrap: true,
                  controller: _scrollController,
                  padding: const EdgeInsets.all(16),
                  itemCount: displayMessages.length,
                  itemBuilder: (context, index) {
                    final msg = displayMessages[displayMessages.length - 1 - index];

                    if (msg.isSystem) {
                      return Center(
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 10),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            color: context.pal.card2,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            msg.text,
                            style: TextStyle(fontSize: 12, color: context.pal.text, height: 1.4),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      );
                    }

                    final bool isBlockedSender = _isMessageFromBlockedUser(msg);

                    final timeStr = _formatMessageTime(msg.time);
                    final timeWidget = Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 10,
                          color: context.pal.sub,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    );

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: msg.isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (msg.isMe) timeWidget,
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                            constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.70),
                            decoration: BoxDecoration(
                              color: isBlockedSender
                                  ? context.pal.dangerSoft
                                  : (msg.isMe ? context.pal.myBubble : context.pal.card),
                              borderRadius: BorderRadius.circular(14),
                              border: isBlockedSender
                                  ? Border.all(color: context.pal.dangerLine, width: 1.2)
                                  : null,
                            ),
                            child: Column(
                              crossAxisAlignment: msg.isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                              children: [
                                if (!msg.isMe) ...[
                                  if (isBlockedSender)
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          msg.sender,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.bold,
                                            color: context.pal.danger,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: context.pal.dangerSoft,
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(color: context.pal.dangerLine, width: 0.8),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.block_rounded, size: 9.5, color: context.pal.danger),
                                              SizedBox(width: 2.5),
                                              Text(
                                                '차단된 사용자',
                                                style: TextStyle(
                                                  fontSize: 9.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: context.pal.danger,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    )
                                  else
                                    Text(
                                      msg.sender,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: context.pal.sub,
                                      ),
                                    ),
                                  const SizedBox(height: 3),
                                ],
                                if (msg.hasMedia && !isBlockedSender)
                                  ChatMediaBubbleContent(
                                    mediaUrl: msg.mediaUrl!,
                                    isVideo: msg.isVideo,
                                    maxWidth: (MediaQuery.of(context).size.width * 0.70 - 28).clamp(120.0, 240.0),
                                  )
                                else if (msg.hasMedia && isBlockedSender)
                                  Text(
                                    msg.isVideo ? '차단한 사용자가 보낸 동영상입니다.' : '차단한 사용자가 보낸 사진입니다.',
                                    style: TextStyle(fontSize: 13, color: context.pal.danger),
                                  ),
                                if (msg.text.isNotEmpty) ...[
                                  if (msg.hasMedia) const SizedBox(height: 6),
                                  Text(
                                    msg.text,
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: isBlockedSender
                                          ? context.pal.danger
                                          : (msg.isMe ? context.pal.onMyBubble : context.pal.text),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (!msg.isMe) timeWidget,
                        ],
                      ),
                    );
                  },
                  ),
                ),
                    if (unseenMessage != null)
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 10,
                        child: _buildNewMessageBanner(unseenMessage),
                      ),
                  ],
                ),
              ),
          _livePost.isRoomEnded
              ? Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: context.pal.card2,
                    border: Border(top: BorderSide(color: context.pal.line)),
                  ),
                  child: SafeArea(
                    child: Center(
                      child: Text(
                        '종료된 대화방에서는 새 메시지를 전송할 수 없습니다.',
                        style: TextStyle(fontSize: 12.5, color: context.pal.sub, fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                )
              : Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: context.pal.card,
                    border: Border(top: BorderSide(color: context.pal.line)),
                  ),
                  child: SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_mediaUploadProgress != null)
                          Padding(
                            key: const ValueKey('chat_media_upload_progress'),
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                Text(
                                  '$_mediaUploadLabel ${(_mediaUploadProgress! * 100).round()}%',
                                  style: TextStyle(fontSize: 12, color: context.pal.sub, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: _mediaUploadProgress,
                                      minHeight: 4,
                                      backgroundColor: context.pal.card2,
                                      color: context.pal.acct,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        Row(
                      children: [
                        IconButton(
                          key: const ValueKey('chat_attach_media_btn'),
                          tooltip: '사진·동영상 보내기',
                          onPressed: _mediaUploadProgress != null ? null : _showMediaAttachSheet,
                          icon: Icon(
                            Icons.add_circle_outline_rounded,
                            color: _mediaUploadProgress != null ? context.pal.sub : context.pal.acct,
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _msgController,
                            onSubmitted: (_) => _sendMessage(),
                            decoration: InputDecoration(
                              hintText: widget.post.isOperatorRoom ? '메시지를 입력하세요' : '메시지를 입력하세요 (예: 검정 자켓/흰 헬멧입니다)',
                              hintStyle: TextStyle(fontSize: 13, color: context.pal.sub),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              filled: true,
                              fillColor: context.pal.card2,
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filled(
                          style: IconButton.styleFrom(backgroundColor: context.pal.acc),
                          icon: Icon(Icons.send_rounded, size: 18, color: context.pal.on),
                          onPressed: _sendMessage,
                        ),
                      ],
                    ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// -------------------------------------------------------------
// 글쓰기 화면
// -------------------------------------------------------------
