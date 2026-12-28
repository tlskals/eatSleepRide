part of '../main.dart';

// -------------------------------------------------------------
// ✏️ 모집글 수정 (일반 동행 · 뉴비존 공통)
// -------------------------------------------------------------

/// 수정할 수 있는 항목만 모은 값. 익명 여부·뉴비존 유형은 참여자 이름·신청서와 얽혀 있어 수정하지 않음
class RidePostEdit {
  final String title, content, resortName, discipline, style, skillLevel, purpose, dateText, timeSlot;
  final List<String> slopes;
  final int maxMembers;
  final DateTime? targetDate;
  final String currentAbility, growthGoal;
  final bool? requiresApproval; // null이면 참여 방식은 그대로

  const RidePostEdit({
    required this.title,
    required this.content,
    required this.resortName,
    required this.slopes,
    required this.discipline,
    required this.style,
    required this.skillLevel,
    required this.purpose,
    required this.dateText,
    required this.timeSlot,
    required this.maxMembers,
    required this.targetDate,
    this.currentAbility = '',
    this.growthGoal = '',
    this.requiresApproval,
  });

  /// 이미 참여한 사람이 꼭 알아야 하는 변경 (장소·타는 날·시간대). 없으면 null
  String? scheduleChangeNotice(RidePost before) {
    String short(String resort) => resort.split(' ')[0];
    final a = before.targetDate, b = targetDate;
    final dateChanged = a == null || b == null
        ? before.dateText != dateText
        : a.year != b.year || a.month != b.month || a.day != b.day;
    final lines = [
      if (before.resortName != resortName) '스키장: ${short(before.resortName)} → ${short(resortName)}',
      if (dateChanged) '타는 날: ${rideDayLabel(before)} → ${dateText.replaceFirst(RegExp(r'^(오늘|내일)\s*(?=\d)'), '')}',
      if (before.timeSlot != timeSlot) '시간대: ${before.timeSlot} → $timeSlot',
    ];
    return lines.isEmpty ? null : '방장이 모집글을 수정했어요.\n${lines.join('\n')}';
  }

  void applyTo(RidePost post) {
    post
      ..title = title
      ..content = content
      ..resortName = resortName
      ..slopes = List.of(slopes)
      ..discipline = discipline
      ..style = style
      ..skillLevel = skillLevel
      ..purpose = purpose
      ..dateText = dateText
      ..timeSlot = timeSlot
      ..maxMembers = maxMembers
      ..targetDate = targetDate
      ..currentAbility = currentAbility
      ..growthGoal = growthGoal
      ..requiresApproval = requiresApproval ?? post.requiresApproval;
  }

  Map<String, dynamic> toFirestore() => {
        'title': title,
        'content': content,
        'resortName': resortName,
        'slopes': slopes,
        'discipline': discipline,
        'style': style,
        'skillLevel': skillLevel,
        'purpose': purpose,
        'dateText': dateText,
        'timeSlot': timeSlot,
        'maxMembers': maxMembers,
        'targetDate': targetDate == null ? null : Timestamp.fromDate(targetDate!),
        'currentAbility': currentAbility,
        'growthGoal': growthGoal,
        'requiresApproval': ?requiresApproval,
      };
}

/// 내가 쓴, 아직 끝나지 않은 모집글만 수정 가능 (서버 규칙도 작성자 본인만 허용)
bool canEditRidePost(RidePost post) {
  final uid = gCurrentUser?.id ?? '';
  return uid.isNotEmpty &&
      post.id.isNotEmpty &&
      post.authorUid == uid &&
      !post.isRoomEnded &&
      !post.isOperatorRoom &&
      !post.purpose.contains('랜덤');
}

/// 이미 들어온 인원보다 적게는 줄일 수 없음. 고를 수 있는 인원(본인 제외)에 지금 값도 포함
List<int> memberCountOptions(List<int> base, RidePost? editing) {
  if (editing == null) return base;
  return ({...base, editing.maxMembers}.where((c) => c + 1 >= editing.currentMembers).toList())..sort();
}

Future<bool> openEditRidePost(BuildContext context, RidePost post) async {
  if (!ensureUserLoggedIn(context, actionName: '모집글 수정')) return false;
  if (checkUserSanctionAndAlert(context)) return false;
  final saved = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) => post.isNewbiePost ? WriteNewbiePostScreen(editing: post) : WriteRidePostScreen(editing: post),
    ),
  );
  return saved == true;
}

/// 서버 저장 → 화면 반영 → 일정이 바뀌었으면 대화방 안내와 알림. 실패하면 안내 문구를 반환
Future<String?> saveRidePostEdit(RidePost post, RidePostEdit edit) async {
  final live = gRidePosts.where((p) => p.id == post.id).firstOrNull ?? post;
  if (!canEditRidePost(live)) return '이미 끝난 모집글이라 수정할 수 없어요.';
  if (edit.maxMembers + 1 < live.currentMembers) {
    return '이미 ${live.currentMembers}명이 함께하고 있어 그보다 적게 줄일 수 없어요.';
  }
  final notice = edit.scheduleChangeNotice(live);
  try {
    await AppFirebaseService.instance.updateRidePost(post.id, edit);
  } catch (_) {
    return '수정하지 못했어요. 네트워크를 확인하고 다시 시도해 주세요.';
  }
  edit.applyTo(post);
  // 저장하는 동안 목록이 새로 왔을 수 있으므로 다시 찾아 반영
  for (final p in gRidePosts) {
    if (p.id == post.id) edit.applyTo(p);
  }
  gRidePostsNotifier.value = List<RidePost>.from(gRidePosts);

  final myUid = gCurrentUser?.id ?? '';
  final others = live.participantUids.where((u) => u.isNotEmpty && u != myUid).toSet().toList();
  if (notice != null && others.isNotEmpty) {
    try {
      await AppFirebaseService.instance.sendChatMessage(
        post.id,
        ChatMessage(sender: '시스템', text: notice, time: DateTime.now(), isSystem: true),
      );
      await NotificationService.instance.notifyRider(
        senderNickname: post.authorName,
        targetAuthorName: post.authorName,
        targetUids: others,
        title: '[${post.resortName.split(' ')[0]}] 모집 일정이 바뀌었어요',
        body: notice.split('\n').skip(1).join(' / '),
        type: 'chat_message',
        postId: post.id,
      );
    } catch (e) {
      debugPrint('모집글 수정 안내 실패: $e');
      return '수정은 저장됐지만 참여자에게 안내를 보내지 못했어요. 대화방에서 직접 알려 주세요.';
    }
  }
  return null;
}
