import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../services/firebase_service.dart';
import 'newbie_zone_screen.dart';

/// 💬 카카오톡 스타일 대화방 전용 관리 화면
/// - 하단 내비게이션 메뉴에는 노출되지 않으며, 우측 하단 플로팅 대화방 버튼으로만 진입합니다.
/// - 좌측 상단 뒤로가기 버튼으로 직전 화면으로 복귀합니다.
class ChatRoomListScreen extends StatefulWidget {
  const ChatRoomListScreen({super.key});

  @override
  State<ChatRoomListScreen> createState() => _ChatRoomListScreenState();
}

class _ChatRoomListScreenState extends State<ChatRoomListScreen> {
  Future<void> _refreshRooms() async {
    unawaited(HapticFeedback.lightImpact());
    try {
      final refreshed = await AppFirebaseService.instance.getRidePostsOnce();
      if (refreshed.isNotEmpty) {
        gRidePosts = refreshed;
      }
    } catch (_) {}
    if (mounted) setState(() {});
  }

  DateTime _roomActivityTime(RidePost post) {
    if (post.lastMessageAt != null) return post.lastMessageAt!;
    if (post.chatMessages.isNotEmpty) return post.chatMessages.last.time;
    return post.bumpedAt ?? post.createdAt;
  }

  String _formatRoomTime(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(targetDay).inDays;

    if (diffDays <= 0) {
      final period = dt.hour < 12 ? '오전' : '오후';
      final hour = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
      final minute = dt.minute.toString().padLeft(2, '0');
      return '$period $hour:$minute';
    }
    if (diffDays == 1) return '어제';
    return '${dt.month}월 ${dt.day}일';
  }

  String _buildPreviewSubtitle(RidePost post) {
    final lastText = (post.lastMessageText ?? '').trim();
    if (lastText.isNotEmpty) {
      final sender = (post.lastMessageSender ?? '').trim();
      if (sender.isNotEmpty && sender != '시스템') {
        return '$sender: $lastText';
      }
      return lastText;
    }
    if (post.chatMessages.isNotEmpty) {
      final last = post.chatMessages.last;
      if (!last.isSystem && last.sender.isNotEmpty) {
        return '${last.sender}: ${last.text}';
      }
      return last.text;
    }
    final resortShort = post.resortName.split(' ').first;
    return '$resortShort · ${post.dateText} ${post.timeSlot} 대화방이 열려 있어요';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<RidePost>>(
      valueListenable: gRidePostsNotifier,
      builder: (context, allPosts, _) {
        final joinedRooms = allPosts.where((p) => p.canAccessChat).toList()
          ..sort((a, b) => _roomActivityTime(b).compareTo(_roomActivityTime(a)));

        final totalUnread = joinedRooms.fold<int>(0, (sum, p) => sum + p.unreadCount);

        return Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            backgroundColor: Colors.white,
            foregroundColor: Colors.black87,
            elevation: 0,
            scrolledUnderElevation: 0.5,
            surfaceTintColor: Colors.white,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
              tooltip: '뒤로가기',
              onPressed: () => Navigator.of(context).pop(),
            ),
            titleSpacing: 0,
            title: Row(
              children: [
                const Text(
                  '대화방',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.4,
                    color: Colors.black87,
                  ),
                ),
                const SizedBox(width: 7),
                Text(
                  '${joinedRooms.length}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.grey.shade500,
                  ),
                ),
                if (totalUnread > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '안 읽음 ${totalUnread > 99 ? '99+' : totalUnread}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(height: 1, color: Colors.grey.shade100),
            ),
          ),
          body: joinedRooms.isEmpty
              ? _buildEmptyState(context)
              : RefreshIndicator(
                  color: const Color(0xFF2563EB),
                  onRefresh: _refreshRooms,
                  child: ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    itemCount: joinedRooms.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      indent: 78,
                      endIndent: 16,
                      color: Colors.grey.shade100,
                    ),
                    itemBuilder: (context, index) {
                      return _buildChatRoomRow(joinedRooms[index]);
                    },
                  ),
                ),
        );
      },
    );
  }

  Widget _buildChatRoomRow(RidePost post) {
    final isRandom = post.purpose.contains('랜덤');
    final isNewbie = post.isNewbiePost;
    final resortShort = post.resortName.split(' ').first;
    final activityTime = _roomActivityTime(post);

    // 카테고리별 아바타 & 라벨
    Widget avatar;
    String categoryLabel;
    Color categoryColor;
    Color categoryBg;

    if (isNewbie) {
      final mode = getNewbieModeInfo(post.newbieMode);
      categoryLabel = mode.shortLabel;
      categoryColor = mode.color;
      categoryBg = mode.bgColor;
      avatar = Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: mode.bgColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: mode.color.withValues(alpha: 0.25), width: 1.2),
        ),
        alignment: Alignment.center,
        child: Text(mode.emoji, style: const TextStyle(fontSize: 22)),
      );
    } else if (isRandom) {
      categoryLabel = '4인 파티';
      categoryColor = const Color(0xFFD97706);
      categoryBg = const Color(0xFFFEF3C7);
      avatar = Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFFF59E0B), Color(0xFFEA580C)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(18),
        ),
        alignment: Alignment.center,
        child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 26),
      );
    } else {
      categoryLabel = '같이타요';
      categoryColor = const Color(0xFF2563EB);
      categoryBg = const Color(0xFFEFF6FF);
      final isSki = post.discipline.contains('스키');
      avatar = Container(
        width: 50,
        height: 50,
        decoration: BoxDecoration(
          color: const Color(0xFFEFF6FF),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF2563EB).withValues(alpha: 0.2), width: 1.2),
        ),
        alignment: Alignment.center,
        child: Icon(
          isSki ? Icons.downhill_skiing_rounded : Icons.snowboarding_rounded,
          color: const Color(0xFF2563EB),
          size: 25,
        ),
      );
    }

    return InkWell(
      key: ValueKey('chat_room_tile_${post.id}'),
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ChatRoomScreen(post: post)),
        ).then((_) {
          if (mounted) setState(() {});
        });
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            avatar,
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          post.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF111827),
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${post.currentMembers}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: categoryBg,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          categoryLabel,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: categoryColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        resortShort,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _buildPreviewSubtitle(post),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: post.unreadCount > 0 ? Colors.black87 : Colors.grey.shade600,
                      fontWeight: post.unreadCount > 0 ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatRoomTime(activityTime),
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade500,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 6),
                if (post.unreadCount > 0)
                  Container(
                    constraints: const BoxConstraints(minWidth: 21),
                    padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      post.unreadCount > 99 ? '99+' : '${post.unreadCount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 20),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.chat_bubble_outline_rounded,
                size: 40,
                color: Color(0xFF2563EB),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              '참여 중인 대화방이 없어요',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '같이타요 또는 뉴비존에서 모집글을 작성하거나\n동행에 참여하면 대화방이 여기에 모여요.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey.shade600,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back_rounded, size: 18),
              label: const Text('이전 화면으로 돌아가기'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF2563EB),
                side: const BorderSide(color: Color(0xFF2563EB)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
