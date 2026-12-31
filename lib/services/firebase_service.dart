import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:kakao_flutter_sdk_user/kakao_flutter_sdk_user.dart' as kakao;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'notification_service.dart';
import '../main.dart';
import '../screens/free_board_screen.dart';

/// Firebase 인증 세션 확인 결과
/// - ok: 앱 회원과 Firebase 세션 일치
/// - invalid: 토큰 만료·해지 등으로 다시 로그인 필요
/// - retryLater: 네트워크 등 일시적 문제 (다음 실행 때 재시도)
enum FirebaseSessionResult { ok, invalid, retryLater }

class AppFirebaseService {
  static final AppFirebaseService _instance = AppFirebaseService._internal();
  factory AppFirebaseService() => _instance;
  AppFirebaseService._internal();

  static AppFirebaseService get instance => _instance;

  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseStorage _storage = FirebaseStorage.instance;

  User? get currentFirebaseUser => _auth.currentUser;
  String get currentUid => (gCurrentUser != null && gCurrentUser!.id.isNotEmpty)
      ? gCurrentUser!.id
      : (_auth.currentUser?.uid ?? 'guest_user');

  // -------------------------------------------------------------
  // 📸 Firebase Storage 실제 사진 업로드
  // -------------------------------------------------------------
  Future<String?> uploadReviewImageBytes(Uint8List bytes, String fileName) async {
    try {
      final safeUid = currentUid.isNotEmpty ? currentUid : 'guest';
      final path = 'review_photos/$safeUid/${DateTime.now().millisecondsSinceEpoch}_$fileName';
      final ref = _storage.ref().child(path);
      final uploadTask = await ref.putData(
        bytes,
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final downloadUrl = await uploadTask.ref.getDownloadURL();
      debugPrint('📸 [Storage] 업로드 성공: $downloadUrl');
      return downloadUrl;
    } catch (e) {
      debugPrint('📸 [Storage Error] 사진 업로드 실패: $e');
      return null;
    }
  }

  /// 📎 대화방 사진·동영상 업로드 (chat_media/{postId}/...)
  /// - 사진은 image_picker 단계에서 리사이즈/압축된 파일을 그대로 업로드
  /// - 동영상은 메모리에 올리지 않고 파일 스트림(putFile)으로 업로드
  Future<String?> uploadChatMediaFile({
    required String postId,
    required String filePath,
    required bool isVideo,
    void Function(double progress)? onProgress,
  }) async {
    try {
      final safeUid = currentUid.isNotEmpty ? currentUid : 'guest';
      final lower = filePath.toLowerCase();
      final String ext;
      final String contentType;
      if (isVideo) {
        ext = lower.endsWith('.mov') ? 'mov' : (lower.endsWith('.m4v') ? 'm4v' : 'mp4');
        contentType = ext == 'mov' ? 'video/quicktime' : 'video/mp4';
      } else {
        ext = lower.endsWith('.png') ? 'png' : (lower.endsWith('.heic') ? 'heic' : 'jpg');
        contentType = ext == 'png' ? 'image/png' : (ext == 'heic' ? 'image/heic' : 'image/jpeg');
      }
      final path = 'chat_media/$postId/${safeUid}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final task = _storage.ref().child(path).putFile(
            File(filePath),
            SettableMetadata(contentType: contentType),
          );
      final sub = task.snapshotEvents.listen((snap) {
        if (onProgress != null && snap.totalBytes > 0) {
          onProgress(snap.bytesTransferred / snap.totalBytes);
        }
      });
      try {
        final done = await task;
        return await done.ref.getDownloadURL();
      } finally {
        await sub.cancel();
      }
    } catch (e) {
      debugPrint('📎 [Chat Media Storage Error] 업로드 실패: $e');
      return null;
    }
  }

  /// 📸 자유게시판 사진 업로드 (최대 3장 지원)
  Future<String?> uploadFreeBoardImageBytes(Uint8List bytes, String fileName) async {
    try {
      final safeUid = currentUid.isNotEmpty ? currentUid : 'guest';
      final path = 'free_board_photos/$safeUid/${DateTime.now().millisecondsSinceEpoch}_$fileName';
      final ref = _storage.ref().child(path);
      final uploadTask = await ref.putData(
        bytes,
        SettableMetadata(contentType: 'image/jpeg'),
      );
      final downloadUrl = await uploadTask.ref.getDownloadURL();
      debugPrint('📸 [FreeBoard Storage] 업로드 성공: $downloadUrl');
      return downloadUrl;
    } catch (e) {
      debugPrint('📸 [FreeBoard Storage Error] 사진 업로드 실패: $e');
      return null;
    }
  }

  // -------------------------------------------------------------
  // 🔑 소셜 로그인 (카카오 / Apple / Google)
  // -------------------------------------------------------------
  Future<UserProfile?> signInWithApple() async {
    try {
      final appleCredential = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );

      final OAuthProvider oAuthProvider = OAuthProvider("apple.com");
      final AuthCredential credential = oAuthProvider.credential(
        idToken: appleCredential.identityToken,
        accessToken: appleCredential.authorizationCode,
      );

      final userCredential = await _auth.signInWithCredential(credential);
      final user = userCredential.user;
      final uniqueId = user?.uid ?? appleCredential.userIdentifier ?? currentUid;

      // 🔍 1. 기존에 Firestore에 등록된 유저인지 먼저 확인 (닉네임/설정 유지!)
      final existingProfile = await fetchUserProfile(uniqueId);
      if (existingProfile != null) {
        gCurrentUser = existingProfile;
        listenBlockedBy();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('saved_user_profile_json', jsonEncode(existingProfile.toJson()));
        unawaited(NotificationService.instance.syncTokenForUser(existingProfile.id));
        debugPrint('Apple 로그인 성공 (기존 회원 복원): ${existingProfile.nickname} (${existingProfile.id})');
        return existingProfile;
      }

      // 2. 최초 신규 가입자일 때만 기본 프로필 생성
      final givenName = appleCredential.givenName;
      String candidateNick = (givenName != null && givenName.isNotEmpty)
          ? '$givenName 라이더'
          : '익명의라이더#${uniqueId.length >= 4 ? uniqueId.substring(uniqueId.length - 4) : "appl"}';

      final isAvail = await isNicknameAvailable(candidateNick);
      if (!isAvail) {
        candidateNick = '익명의라이더#${uniqueId.length >= 4 ? uniqueId.substring(uniqueId.length - 4) : "appl"}';
      }

      final profile = UserProfile(
        id: uniqueId,
        provider: SocialAuthProvider.apple,
        email: appleCredential.email ?? user?.email ?? 'apple_user@icloud.com',
        nickname: candidateNick,
        preferredDiscipline: '스노보드',
        homeResort: '비발디파크',
        level: '초중급',
        ageGroup: '20대',
        joinedAt: DateTime.now(),
        completedRidesCount: 0,
        taggedReviewsCount: 0,
        snowPoints: 0,
        riderTitle: '비기너 라이더 🏂',
      );
      gCurrentUser = profile;
      listenBlockedBy();
      await saveUserProfile(profile);
      unawaited(_loadCarriedSanction(profile.id));
      unawaited(NotificationService.instance.syncTokenForUser(profile.id));
      return profile;
    } catch (e) {
      debugPrint('Apple Sign In error (or cancelled): $e');
      return null;
    }
  }

  Future<UserProfile?> signInWithKakao() async {
    try {
      bool isInstalled = false;
      try {
        isInstalled = await kakao.isKakaoTalkInstalled();
      } catch (_) {
        isInstalled = false;
      }

      if (isInstalled) {
        try {
          await kakao.UserApi.instance.loginWithKakaoTalk();
        } catch (e) {
          debugPrint('KakaoTalk app login failed or not logged in, falling back to Kakao Account: $e');
          if (e is PlatformException && e.code == 'CANCELED') {
            return null;
          }
          await kakao.UserApi.instance.loginWithKakaoAccount();
        }
      } else {
        await kakao.UserApi.instance.loginWithKakaoAccount();
      }

      kakao.User kakaoUser = await kakao.UserApi.instance.me();
      final kakaoId = kakaoUser.id.toString();
      final targetUid = 'kakao_$kakaoId';

      // 🔐 카카오 사용자도 Firebase 인증 세션을 갖도록 서버에서 커스텀 토큰 교환 (보안 규칙의 본인 확인용)
      final firebaseResult = await _signInFirebaseWithKakaoToken(expectedUid: targetUid);
      if (firebaseResult != FirebaseSessionResult.ok) {
        debugPrint('⚠️ Kakao → Firebase 세션 연결 실패($firebaseResult). 다음 실행 시 재시도합니다.');
      }

      // 🔍 1. 기존에 Firestore에 등록된 유저인지 먼저 확인 (닉네임/설정 유지!)
      final existingProfile = await fetchUserProfile(targetUid);
      if (existingProfile != null) {
        gCurrentUser = existingProfile;
        listenBlockedBy();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('saved_user_profile_json', jsonEncode(existingProfile.toJson()));
        unawaited(NotificationService.instance.syncTokenForUser(existingProfile.id));
        debugPrint('Kakao 로그인 성공 (기존 회원 복원): ${existingProfile.nickname} (${existingProfile.id})');
        return existingProfile;
      }

      // 2. 최초 신규 가입자일 때만 기본 프로필 생성
      final email = kakaoUser.kakaoAccount?.email ?? 'kakao_$kakaoId@kakao.com';
      final kakaoNick = kakaoUser.kakaoAccount?.profile?.nickname;
      String candidateNick = (kakaoNick != null && kakaoNick.isNotEmpty)
          ? kakaoNick
          : '익명의라이더#${kakaoId.length >= 4 ? kakaoId.substring(kakaoId.length - 4) : kakaoId}';

      final isAvail = await isNicknameAvailable(candidateNick);
      if (!isAvail) {
        candidateNick = '익명의라이더#${kakaoId.length >= 4 ? kakaoId.substring(kakaoId.length - 4) : kakaoId}';
      }

      final profile = UserProfile(
        id: targetUid,
        provider: SocialAuthProvider.kakao,
        email: email,
        nickname: candidateNick,
        preferredDiscipline: '스노보드',
        homeResort: '비발디파크',
        level: '초중급',
        ageGroup: '20대',
        joinedAt: DateTime.now(),
        completedRidesCount: 0,
        taggedReviewsCount: 0,
        snowPoints: 0,
        riderTitle: '비기너 라이더 🏂',
      );
      gCurrentUser = profile;
      listenBlockedBy();
      await saveUserProfile(profile);
      unawaited(_loadCarriedSanction(profile.id));
      unawaited(NotificationService.instance.syncTokenForUser(profile.id));
      return profile;
    } catch (e) {
      debugPrint('Kakao Sign In error (or cancelled): $e');
      return null;
    }
  }

  Future<UserProfile?> signInWithGoogle() async {
    try {
      final GoogleSignIn googleSignIn = GoogleSignIn();
      final GoogleSignInAccount? googleUser = await googleSignIn.signIn();
      if (googleUser == null) {
        debugPrint('Google Sign In cancelled by user');
        return null;
      }

      final GoogleSignInAuthentication googleAuth = await googleUser.authentication;
      final AuthCredential credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      final userCredential = await _auth.signInWithCredential(credential);
      final user = userCredential.user;
      final uid = user?.uid ?? 'google_${googleUser.id}';

      // 🔍 1. 기존에 Firestore에 등록된 유저인지 먼저 확인 (닉네임/설정 유지!)
      final existingProfile = await fetchUserProfile(uid);
      if (existingProfile != null) {
        gCurrentUser = existingProfile;
        listenBlockedBy();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('saved_user_profile_json', jsonEncode(existingProfile.toJson()));
        unawaited(NotificationService.instance.syncTokenForUser(existingProfile.id));
        debugPrint('Google 로그인 성공 (기존 회원 복원): ${existingProfile.nickname} (${existingProfile.id})');
        return existingProfile;
      }

      // 2. 최초 신규 가입자일 때만 기본 프로필 생성
      final email = googleUser.email;
      final name = googleUser.displayName;
      String candidateNick = (name != null && name.isNotEmpty)
          ? name
          : '익명의라이더#${uid.length >= 4 ? uid.substring(uid.length - 4) : "goog"}';

      final isAvail = await isNicknameAvailable(candidateNick);
      if (!isAvail) {
        candidateNick = '익명의라이더#${uid.length >= 4 ? uid.substring(uid.length - 4) : "goog"}';
      }

      final profile = UserProfile(
        id: uid,
        provider: SocialAuthProvider.google,
        email: email,
        nickname: candidateNick,
        preferredDiscipline: '스노보드',
        homeResort: '휘닉스파크',
        level: '중급',
        ageGroup: '20대',
        joinedAt: DateTime.now(),
        completedRidesCount: 0,
        taggedReviewsCount: 0,
        snowPoints: 0,
        riderTitle: '비기너 라이더 🏂',
      );
      gCurrentUser = profile;
      listenBlockedBy();
      await saveUserProfile(profile);
      unawaited(_loadCarriedSanction(profile.id));
      unawaited(NotificationService.instance.syncTokenForUser(profile.id));
      return profile;
    } catch (e) {
      debugPrint('Google Sign In error: $e');
      return null;
    }
  }

  // -------------------------------------------------------------
  // 🔍 닉네임 서버 중복 체크 (Firestore users 컬렉션 실시간 질의)
  // -------------------------------------------------------------
  Future<bool> isNicknameAvailable(String nickname, {String? excludeUid}) async {
    final clean = nickname.trim();
    if (clean.length < 2 || clean.length > 10) return false;

    // 시스템 예약어 / 관리자 사칭 방지
    final lower = clean.toLowerCase();
    if (lower == '시스템' ||
        lower == '관리자' ||
        lower == 'admin' ||
        lower == '운영자' ||
        lower.startsWith('관리자') ||
        lower.startsWith('운영자')) {
      return false;
    }

    try {
      final query = await _firestore
          .collection('users')
          .where('nickname', isEqualTo: clean)
          .limit(2)
          .get()
          .timeout(const Duration(seconds: 4));

      for (var doc in query.docs) {
        if (excludeUid != null && doc.id == excludeUid) {
          continue; // 내 계정의 현재 닉네임이면 중복 아님
        }
        return false; // 이미 다른 사용자가 선점한 닉네임
      }
      return true; // 사용 가능
    } catch (e) {
      debugPrint('Firestore isNicknameAvailable error: $e');
      return false;
    }
  }

  // -------------------------------------------------------------
  // 🔍 Firestore 서버에서 유저 프로필 조회 (신규/기존 판별 및 복원)
  // -------------------------------------------------------------
  Future<UserProfile?> fetchUserProfile(String uid) async {
    try {
      final docSnapshot = await _firestore.collection('users').doc(uid).get().timeout(const Duration(seconds: 4));
      if (!docSnapshot.exists) _profileSyncedUid = uid; // 새 회원: 서버에 확인할 옛 설정이 없음
      if (docSnapshot.exists && docSnapshot.data() != null) {
        final data = docSnapshot.data()!;
        _profileSyncedUid = uid;
        return UserProfile(
          id: uid,
          provider: SocialAuthProvider.values.firstWhere(
            (p) => p.name == (data['provider'] ?? 'kakao'),
            orElse: () => SocialAuthProvider.kakao,
          ),
          email: data['email'] ?? '',
          nickname: data['nickname'] ?? '익명의라이더#${uid.length >= 4 ? uid.substring(uid.length - 4) : uid}',
          preferredDiscipline: data['preferredDiscipline'] ?? '스노보드',
          homeResort: data['homeResort'] ?? '비발디파크',
          level: data['level'] ?? '초중급',
          ageGroup: data['ageGroup'] ?? '20대',
          photoUrl: data['photoUrl'] as String?,
          profilePublic: data['profilePublic'] == true,
          joinedAt: (data['joinedAt'] is Timestamp)
              ? (data['joinedAt'] as Timestamp).toDate()
              : DateTime.now(),
          completedRidesCount: data['completedRidesCount'] ?? 0,
          taggedReviewsCount: data['taggedReviewsCount'] ?? 0,
          snowPoints: data['snowPoints'] ?? 0,
          riderTitle: data['riderTitle'] ?? '비기너 라이더 🏂',
          blockedUsers: (List<String>.from(data['blockedUsers'] ?? []))
              .where((b) => b.trim().isNotEmpty && !b.startsWith('익명의') && !b.startsWith('익명'))
              .toList(),
          matchNotification: data['matchNotification'] ?? true,
          chatNotification: data['chatNotification'] ?? true,
          baseResortNotification: data['baseResortNotification'] ?? false,
          eventNotification: data['eventNotification'] ?? true,
          eventConsentDate: (data['eventConsentDate'] is Timestamp)
              ? (data['eventConsentDate'] as Timestamp).toDate()
              : null,
          rankingNamePublic: data['rankingNamePublic'] == true,
          titleBadgeId: '${data['titleBadge'] ?? ''}',
          badgesHidden: data['badgesHidden'] == true,
          lastPostPointDate: (data['lastPostPointDate'] as Timestamp?)?.toDate(),
          lastSnowPointDate: (data['lastSnowPointDate'] is Timestamp)
              ? (data['lastSnowPointDate'] as Timestamp).toDate()
              : null,
          lastAttendanceDate: (data['lastAttendanceDate'] is Timestamp)
              ? (data['lastAttendanceDate'] as Timestamp).toDate()
              : null,
          sanctionCount: data['sanctionCount'] ?? 0,
          sanctionUntil: (data['sanctionUntil'] is Timestamp)
              ? (data['sanctionUntil'] as Timestamp).toDate()
              : null,
          isPermanentlyBanned: data['isPermanentlyBanned'] ?? false,
          sanctionReason: data['sanctionReason'],
        );
      }
    } catch (e) {
      debugPrint('Error fetching user profile for $uid: $e');
    }
    return null;
  }

  // -------------------------------------------------------------
  // 1. 유저 프로필 로컬 및 클라우드 동기화 (자동 로그인 세션 유지)
  // -------------------------------------------------------------
  Future<UserProfile?> initUserAuthAndProfile() async {
    try {
      // 1. 기기 로컬 캐시(SharedPreferences)에서 이전 로그인 세션 복원
      final prefs = await SharedPreferences.getInstance();
      final savedJsonStr = prefs.getString('saved_user_profile_json');
      if (savedJsonStr != null && savedJsonStr.isNotEmpty) {
        try {
          final Map<String, dynamic> data = jsonDecode(savedJsonStr);
          final restored = UserProfile.fromJson(data);
          gCurrentUser = restored;
          listenBlockedBy();
          debugPrint('Auto-login restored from local storage: ${restored.nickname} (${restored.id})');

          // 🔐 Firebase 인증 세션을 먼저 맞춘 뒤 백그라운드 동기화 (보안 규칙상 본인 세션이 있어야 쓰기 가능)
          unawaited(() async {
            final session = await ensureFirebaseSession(restored);
            if (session == FirebaseSessionResult.invalid) {
              debugPrint('🔐 저장된 로그인의 인증이 만료되어 다시 로그인이 필요합니다.');
              await signOut();
              notifyCurrentUserChanged();
              return;
            }
            unawaited(_syncProfileFromFirestore(restored.id));
            unawaited(checkAndAwardDailyAttendance());
            unawaited(NotificationService.instance.syncTokenForUser(restored.id));
          }());
          return restored;
        } catch (e) {
          debugPrint('Error parsing saved user profile: $e');
        }
      }

      // 2. 로컬 캐시가 없는 경우 Firebase Auth 확인
      User? user = _auth.currentUser;
      if (user == null || user.isAnonymous) {
        gCurrentUser = null;
        return null;
      }

      final uid = user.uid;
      final loadedProfile = await fetchUserProfile(uid);
      if (loadedProfile != null) {
        gCurrentUser = loadedProfile;
        listenBlockedBy();
        await saveUserProfile(loadedProfile);
        unawaited(_syncProfileFromFirestore(loadedProfile.id));
        unawaited(checkAndAwardDailyAttendance());
        unawaited(NotificationService.instance.syncTokenForUser(loadedProfile.id));
        return loadedProfile;
      } else {
        gCurrentUser = null;
        return null;
      }
    } catch (e) {
      debugPrint('Firebase initUserAuthAndProfile error: $e');
      gCurrentUser = null;
      return null;
    }
  }

  Future<void> _syncProfileFromFirestore(String uid) async {
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        if (gCurrentUser != null && gCurrentUser!.id == uid) {
          gCurrentUser!.nickname = data['nickname'] ?? gCurrentUser!.nickname;
          gCurrentUser!.homeResort = data['homeResort'] ?? gCurrentUser!.homeResort;
          gCurrentUser!.preferredDiscipline = data['preferredDiscipline'] ?? gCurrentUser!.preferredDiscipline;
          gCurrentUser!.level = data['level'] ?? gCurrentUser!.level;
          gCurrentUser!.ageGroup = data['ageGroup'] ?? gCurrentUser!.ageGroup;
          gCurrentUser!.photoUrl = data['photoUrl'] as String?;
          gCurrentUser!.profilePublic = data['profilePublic'] == true;
          _profileSyncedUid = uid;
          gCurrentUser!.sanctionCount = data['sanctionCount'] ?? gCurrentUser!.sanctionCount;
          gCurrentUser!.sanctionUntil = (data['sanctionUntil'] is Timestamp)
              ? (data['sanctionUntil'] as Timestamp).toDate()
              : gCurrentUser!.sanctionUntil;
          gCurrentUser!.isPermanentlyBanned = data['isPermanentlyBanned'] ?? gCurrentUser!.isPermanentlyBanned;
          gCurrentUser!.sanctionReason = data['sanctionReason'] ?? gCurrentUser!.sanctionReason;
          gCurrentUser!.snowPoints = data['snowPoints'] ?? gCurrentUser!.snowPoints;
          gCurrentUser!.rankingNamePublic = data['rankingNamePublic'] == true;
          gCurrentUser!.titleBadgeId = '${data['titleBadge'] ?? ''}';
          gCurrentUser!.badgesHidden = data['badgesHidden'] == true;
          gCurrentUser!.lastPostPointDate = (data['lastPostPointDate'] as Timestamp?)?.toDate() ?? gCurrentUser!.lastPostPointDate;
          unawaited(_applyMyRideCount(uid));
          gCurrentUser!.taggedReviewsCount = data['taggedReviewsCount'] ?? gCurrentUser!.taggedReviewsCount;
          gCurrentUser!.lastSnowPointDate = (data['lastSnowPointDate'] is Timestamp)
              ? (data['lastSnowPointDate'] as Timestamp).toDate()
              : gCurrentUser!.lastSnowPointDate;
          gCurrentUser!.lastAttendanceDate = (data['lastAttendanceDate'] is Timestamp)
              ? (data['lastAttendanceDate'] as Timestamp).toDate()
              : gCurrentUser!.lastAttendanceDate;
          gCurrentUser!.blockedUsers = (List<String>.from(data['blockedUsers'] ?? gCurrentUser!.blockedUsers))
              .where((b) => b.trim().isNotEmpty && !b.startsWith('익명의') && !b.startsWith('익명'))
              .toList();
          if (data.containsKey('matchNotification')) {
            gCurrentUser!.matchNotification = data['matchNotification'] != false;
          }
          if (data.containsKey('chatNotification')) {
            gCurrentUser!.chatNotification = data['chatNotification'] != false;
          }
          if (data.containsKey('baseResortNotification')) {
            gCurrentUser!.baseResortNotification = data['baseResortNotification'] == true;
          }
          if (data.containsKey('eventNotification')) {
            gCurrentUser!.eventNotification = data['eventNotification'] != false;
          }
          // 로컬 캐시도 갱신
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('saved_user_profile_json', jsonEncode(gCurrentUser!.toJson()));
          notifyCurrentUserChanged();
          unawaited(_publishProfileCardIfChanged(gCurrentUser!));
        }
      }
    } catch (_) {}
  }

  /// 🔄 사용자 프로필 강제 최신화 (Firestore -> 로컬 캐시 & UI 즉시 갱신)
  /// ⚖️ 새로 가입한 직후, 서버가 탈퇴 전 제재를 이어 붙였으면 앱을 다시 켜지 않아도 적용
  Future<void> _loadCarriedSanction(String uid) async {
    for (final wait in const [5, 20]) {
      await Future<void>.delayed(Duration(seconds: wait));
      final me = gCurrentUser;
      if (me == null || me.id != uid) return;
      try {
        final data = (await _firestore.collection('users').doc(uid).get()).data();
        final until = data?['sanctionUntil'];
        if (((data?['sanctionCount'] as num?) ?? 0) > 0) {
          me.sanctionCount = (data!['sanctionCount'] as num).toInt();
          me.sanctionUntil = until is Timestamp ? until.toDate() : null;
          me.isPermanentlyBanned = data['isPermanentlyBanned'] == true;
          me.sanctionReason = data['sanctionReason'] as String?;
          notifyCurrentUserChanged();
          return;
        }
      } catch (e) {
        debugPrint('제재 확인 실패: $e');
      }
    }
  }

  Future<UserProfile?> refreshUserProfile(String uid) async {
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      if (doc.exists && doc.data() != null) {
        final data = doc.data()!;
        if (gCurrentUser != null && gCurrentUser!.id == uid) {
          gCurrentUser!.nickname = data['nickname'] ?? gCurrentUser!.nickname;
          gCurrentUser!.homeResort = data['homeResort'] ?? gCurrentUser!.homeResort;
          gCurrentUser!.preferredDiscipline = data['preferredDiscipline'] ?? gCurrentUser!.preferredDiscipline;
          gCurrentUser!.level = data['level'] ?? gCurrentUser!.level;
          gCurrentUser!.ageGroup = data['ageGroup'] ?? gCurrentUser!.ageGroup;
          gCurrentUser!.photoUrl = data['photoUrl'] as String?;
          gCurrentUser!.profilePublic = data['profilePublic'] == true;
          _profileSyncedUid = uid;
          gCurrentUser!.sanctionCount = data['sanctionCount'] ?? gCurrentUser!.sanctionCount;
          gCurrentUser!.sanctionUntil = (data['sanctionUntil'] is Timestamp)
              ? (data['sanctionUntil'] as Timestamp).toDate()
              : gCurrentUser!.sanctionUntil;
          gCurrentUser!.isPermanentlyBanned = data['isPermanentlyBanned'] ?? gCurrentUser!.isPermanentlyBanned;
          gCurrentUser!.sanctionReason = data['sanctionReason'] ?? gCurrentUser!.sanctionReason;
          gCurrentUser!.snowPoints = data['snowPoints'] ?? gCurrentUser!.snowPoints;
          gCurrentUser!.rankingNamePublic = data['rankingNamePublic'] == true;
          gCurrentUser!.titleBadgeId = '${data['titleBadge'] ?? ''}';
          gCurrentUser!.badgesHidden = data['badgesHidden'] == true;
          gCurrentUser!.lastPostPointDate = (data['lastPostPointDate'] as Timestamp?)?.toDate() ?? gCurrentUser!.lastPostPointDate;
          unawaited(_applyMyRideCount(uid));
          gCurrentUser!.taggedReviewsCount = data['taggedReviewsCount'] ?? gCurrentUser!.taggedReviewsCount;
          gCurrentUser!.lastSnowPointDate = (data['lastSnowPointDate'] is Timestamp)
              ? (data['lastSnowPointDate'] as Timestamp).toDate()
              : gCurrentUser!.lastSnowPointDate;
          gCurrentUser!.lastAttendanceDate = (data['lastAttendanceDate'] is Timestamp)
              ? (data['lastAttendanceDate'] as Timestamp).toDate()
              : gCurrentUser!.lastAttendanceDate;
          gCurrentUser!.blockedUsers = (List<String>.from(data['blockedUsers'] ?? gCurrentUser!.blockedUsers))
              .where((b) => b.trim().isNotEmpty && !b.startsWith('익명의') && !b.startsWith('익명'))
              .toList();
          if (data.containsKey('matchNotification')) {
            gCurrentUser!.matchNotification = data['matchNotification'] != false;
          }
          if (data.containsKey('chatNotification')) {
            gCurrentUser!.chatNotification = data['chatNotification'] != false;
          }
          if (data.containsKey('baseResortNotification')) {
            gCurrentUser!.baseResortNotification = data['baseResortNotification'] == true;
          }
          if (data.containsKey('eventNotification')) {
            gCurrentUser!.eventNotification = data['eventNotification'] != false;
          }

          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('saved_user_profile_json', jsonEncode(gCurrentUser!.toJson()));
          notifyCurrentUserChanged();
          debugPrint('🔄 사용자 프로필 실시간 갱신 완료: ${gCurrentUser!.nickname} (${gCurrentUser!.snowPoints}P)');
          return gCurrentUser;
        }
      }
    } catch (e) {
      debugPrint('Error refreshing user profile: $e');
    }
    return gCurrentUser;
  }

  /// 📅 매일 첫 앱 접속 출석체크 (+10P 자동 적립)
  Future<bool> checkAndAwardDailyAttendance() async {
    final user = gCurrentUser;
    if (user == null || user.id.isEmpty) return false;

    final now = DateTime.now();
    if (user.lastAttendanceDate != null) {
      final last = user.lastAttendanceDate!;
      if (last.year == now.year && last.month == now.month && last.day == now.day) {
        return false; // 이미 오늘 출석체크 완료
      }
    }

    user.lastAttendanceDate = now;
    await _earnPoints(user, 10);
    notifyCurrentUserChanged();
    debugPrint('🎉 [출석체크] +10P 적립 성공! 총 보유: ${user.snowPoints}P');
    return true;
  }

  /// [earned]: 방금 받은 파우더 포인트. 서버(동행 집계)도 점수를 더하므로 전체 값을 덮어쓰지 않고 더하기만 함
  Future<void> _earnPoints(UserProfile user, int earned) {
    user.snowPoints += earned;
    return saveUserProfile(user, earned: earned);
  }

  /// ❄️ 파우더 포인트 순위 (1~50위는 서버 집계, 내 순위는 나보다 점수가 높은 사람 수 + 1)
  Future<PowderRanking> fetchPowderRanking() async {
    const limit = Duration(seconds: 12);
    final doc = await _firestore.collection('app_config').doc('powder_ranking').get().timeout(limit);
    final me = gCurrentUser;
    int? myRank;
    if (me != null && me.id.isNotEmpty && me.snowPoints > 0) {
      try {
        final above = await _firestore
            .collection('users')
            .where('snowPoints', isGreaterThan: me.snowPoints)
            .count()
            .get()
            .timeout(limit);
        myRank = (above.count ?? 0) + 1;
        if (me.rideStats.withMyPoints(rank: myRank, points: me.snowPoints).pointRank != me.rideStats.pointRank) {
          me.rideStats = me.rideStats.withMyPoints(rank: myRank, points: me.snowPoints);
          notifyCurrentUserChanged();
        }
      } catch (e) {
        debugPrint('내 순위 조회 실패: $e');
      }
    }
    return PowderRanking(top: PowderRanking.parse(doc.data()), myRank: myRank);
  }

  /// 🎖️ 칭호 바꾸기 (빈 값이면 해제) / 칭호·뱃지 숨기기. 실패하면 되돌리고 false
  /// 다른 사람에게는 서버(onUserBadgeChanged)가 ride_counts로 옮겨 보여줌
  Future<bool> updateBadgeSettings({String? titleId, bool? hidden}) async {
    final user = gCurrentUser;
    if (user == null || user.id.isEmpty) return false;
    final oldTitle = user.titleBadgeId, oldHidden = user.badgesHidden;
    user.titleBadgeId = titleId ?? oldTitle;
    user.badgesHidden = hidden ?? oldHidden;
    try {
      await _firestore.collection('users').doc(user.id).set({
        'titleBadge': ?titleId,
        'badgesHidden': ?hidden,
      }, SetOptions(merge: true)).timeout(const Duration(seconds: 12));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_user_profile_json', jsonEncode(user.toJson()));
      final stats = await fetchRideStats(user.id);
      if (stats != null) _rideStats[user.id] = Future.value(stats.withMySettings(user));
      myRideStatsRevision.value++;
      return true;
    } catch (e) {
      debugPrint('칭호·뱃지 설정 저장 실패: $e');
      user.titleBadgeId = oldTitle;
      user.badgesHidden = oldHidden;
      return false;
    }
  }

  /// ❄️ 순위에 내 이름 공개·숨김. 실패하면 되돌리고 false
  /// (saveUserProfile에는 넣지 않음: 다른 기기의 옛 값으로 다시 공개되는 일을 막음)
  Future<bool> updateRankingNamePublic(bool isPublic) async {
    final user = gCurrentUser;
    if (user == null || user.id.isEmpty) return false;
    final old = user.rankingNamePublic;
    user.rankingNamePublic = isPublic;
    try {
      await _firestore
          .collection('users')
          .doc(user.id)
          .set({'rankingNamePublic': isPublic}, SetOptions(merge: true)).timeout(const Duration(seconds: 12));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_user_profile_json', jsonEncode(user.toJson()));
      return true;
    } catch (e) {
      debugPrint('순위 이름 설정 저장 실패: $e');
      user.rankingNamePublic = old;
      return false;
    }
  }

  Future<void> saveUserProfile(UserProfile profile, {int earned = 0}) async {
    try {
      // 1. 기기 로컬 캐시 저장 (자동 로그인 유지)
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_user_profile_json', jsonEncode(profile.toJson()));

      // 2. Firestore 클라우드 저장
      final uid = profile.id.isEmpty ? currentUid : profile.id;
      final Map<String, dynamic> data = {
        'id': uid,
        'provider': profile.provider.name,
        'email': profile.email,
        'nickname': profile.nickname,
        'preferredDiscipline': profile.preferredDiscipline,
        'homeResort': profile.homeResort,
        'level': profile.level,
        'ageGroup': profile.ageGroup,
        'joinedAt': Timestamp.fromDate(profile.joinedAt),
        'taggedReviewsCount': profile.taggedReviewsCount,
        if (earned > 0) 'snowPoints': FieldValue.increment(earned),
        if (profile.lastPostPointDate != null) 'lastPostPointDate': Timestamp.fromDate(profile.lastPostPointDate!),
        'riderTitle': profile.riderTitle,
        'blockedUsers': profile.blockedUsers,
        'matchNotification': profile.matchNotification,
        'chatNotification': profile.chatNotification,
        'baseResortNotification': profile.baseResortNotification,
        'eventNotification': profile.eventNotification,
        'eventConsentDate': profile.eventConsentDate != null ? Timestamp.fromDate(profile.eventConsentDate!) : null,
        'lastSnowPointDate': profile.lastSnowPointDate != null ? Timestamp.fromDate(profile.lastSnowPointDate!) : null,
        'lastAttendanceDate': profile.lastAttendanceDate != null ? Timestamp.fromDate(profile.lastAttendanceDate!) : null,
        // ⚠️ 제재 정보(sanctionCount/sanctionUntil/isPermanentlyBanned/sanctionReason)는
        //    서버(Cloud Functions)만 기록 — 본인이 스스로 해제하지 못하도록 보안 규칙에서도 차단
        'updatedAt': FieldValue.serverTimestamp(),
      };

      final token = NotificationService.instance.fcmToken;
      if (token != null && token.isNotEmpty) {
        data['fcmToken'] = token;
        data['lastTokenUpdated'] = FieldValue.serverTimestamp();
      }

      await _firestore.collection('users').doc(uid).set(data, SetOptions(merge: true));
      notifyCurrentUserChanged();
      unawaited(_publishProfileCardIfChanged(profile));
    } catch (e) {
      debugPrint('Firebase saveUserProfile error: $e');
    }
  }

  // -------------------------------------------------------------
  // 👤 대화방에 보이는 프로필 (public_profiles/{uid})
  // -------------------------------------------------------------
  /// 서버의 공개 설정을 확인한 회원. 확인 전에는 올리지 않음
  /// (다른 기기에서 비공개로 바꿨는데 이 기기의 옛 값으로 다시 공개되는 일을 막음)
  String? _profileSyncedUid;
  String? _publishedProfileCard;

  Future<void> _publishProfileCard(UserProfile profile) async {
    final map = PublicProfile.of(profile).toMap();
    await _firestore
        .collection('public_profiles')
        .doc(profile.id)
        .set({...map, 'updatedAt': FieldValue.serverTimestamp()})
        .timeout(const Duration(seconds: 12));
    _publishedProfileCard = '${profile.id}${jsonEncode(map)}';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('published_profile_card', _publishedProfileCard!);
  }

  Future<void> _publishProfileCardIfChanged(UserProfile profile) async {
    if (profile.id.isEmpty || _profileSyncedUid != profile.id) return;
    try {
      _publishedProfileCard ??= (await SharedPreferences.getInstance()).getString('published_profile_card');
      if (_publishedProfileCard == '${profile.id}${jsonEncode(PublicProfile.of(profile).toMap())}') return;
      await _publishProfileCard(profile);
    } catch (e) {
      debugPrint('공개 프로필 저장 실패: $e');
    }
  }

  /// 사진·공개 여부 변경. 대화방에 보이는 정보까지 서버에 저장된 뒤에만 true
  Future<bool> updateProfileCard({String? photoUrl, bool clearPhoto = false, bool? isPublic}) async {
    final user = gCurrentUser;
    if (user == null || user.id.isEmpty) return false;
    final oldPhoto = user.photoUrl, oldPublic = user.profilePublic;
    user.photoUrl = clearPhoto ? null : (photoUrl ?? oldPhoto);
    user.profilePublic = isPublic ?? oldPublic;
    try {
      await _publishProfileCard(user);
      await _firestore.collection('users').doc(user.id).set(
        {'photoUrl': user.photoUrl, 'profilePublic': user.profilePublic},
        SetOptions(merge: true),
      ).timeout(const Duration(seconds: 12));
      _profileSyncedUid = user.id;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('saved_user_profile_json', jsonEncode(user.toJson()));
      notifyCurrentUserChanged();
      if (oldPhoto != null && oldPhoto != user.photoUrl) {
        unawaited(_storage.refFromURL(oldPhoto).delete().catchError((Object e) => debugPrint('이전 프로필 사진 삭제 실패: $e')));
      }
      return true;
    } catch (e) {
      debugPrint('프로필 저장 실패: $e');
      user.photoUrl = oldPhoto;
      user.profilePublic = oldPublic;
      return false;
    }
  }

  Future<String?> uploadProfilePhoto(Uint8List bytes) async {
    final uid = gCurrentUser?.id ?? '';
    if (uid.isEmpty) return null;
    try {
      final task = await _storage
          .ref()
          .child('profile_photos/$uid/${DateTime.now().millisecondsSinceEpoch}.jpg')
          .putData(bytes, SettableMetadata(contentType: 'image/jpeg'))
          .timeout(const Duration(seconds: 40));
      return await task.ref.getDownloadURL();
    } catch (e) {
      debugPrint('프로필 사진 업로드 실패: $e');
      return null;
    }
  }

  /// 🤝 성사된 동행 횟수 (서버가 매일 새벽 집계, ride_counts/{uid}). 앱을 켜 둔 동안 사람마다 한 번만 조회
  final Map<String, Future<RideStats?>> _rideStats = {};

  /// 못 읽으면 null (표시하지 않음), 아직 기록이 없으면 0
  final Map<String, DateTime> _rideStatsAt = {};

  /// 순위 뱃지가 10분마다 바뀌므로 10분이 지나면 다시 읽음
  Future<RideStats?> fetchRideStats(String uid) {
    final now = DateTime.now();
    if (now.difference(_rideStatsAt[uid] ?? DateTime(2000)) > const Duration(minutes: 10)) {
      _rideStats.remove(uid);
      _rideStatsAt[uid] = now;
    }
    return _rideStats[uid] ??= _loadRideStats(uid);
  }

  Future<RideStats?> _loadRideStats(String uid) async {
    try {
      return RideStats.fromMap((await _firestore.collection('ride_counts').doc(uid).get()).data());
    } catch (e) {
      debugPrint('동행 횟수 조회 실패: $e');
      unawaited(Future.microtask(() => _rideStats.remove(uid)));
      return null;
    }
  }

  Future<void> _applyMyRideCount(String uid) async {
    _rideStats.remove(uid);
    final stats = await fetchRideStats(uid);
    final me = gCurrentUser;
    if (stats == null || me == null || me.id != uid) return;
    me.rideStats = stats.withMyPoints(rank: stats.pointRank, points: me.snowPoints);
    me.completedRidesCount = stats.count;
    notifyCurrentUserChanged();
    try {
      await fetchPowderRanking(); // 이름을 숨겼으면 서버 기록에 순위가 없으므로 순위표로 확인
    } catch (e) {
      debugPrint('내 순위 뱃지 확인 실패: $e');
    }
  }

  /// 대화 상대의 공개 프로필 (등록된 것이 없거나 읽지 못하면 null)
  Future<PublicProfile?> fetchPublicProfile(String uid) async {
    try {
      final data = (await _firestore.collection('public_profiles').doc(uid).get()).data();
      return data == null ? null : PublicProfile.fromMap(data);
    } catch (e) {
      debugPrint('공개 프로필 조회 실패: $e');
      return null;
    }
  }

  // -------------------------------------------------------------
  // 🔐 Firebase 인증 세션 보장 (보안 규칙의 request.auth.uid == 앱 회원 ID)
  // -------------------------------------------------------------
  static const String _kakaoAuthEndpoint =
      'https://asia-northeast3-eatsleepride-bdd5f.cloudfunctions.net/kakaoAuth';

  /// 앱에 복원된 회원과 Firebase 인증 세션이 일치하는지 확인하고, 카카오 회원은 필요 시 자동 재연결
  Future<FirebaseSessionResult> ensureFirebaseSession(UserProfile profile) async {
    final current = _auth.currentUser;
    if (current != null && !current.isAnonymous && current.uid == profile.id) {
      return FirebaseSessionResult.ok;
    }
    if (profile.provider == SocialAuthProvider.kakao) {
      return _signInFirebaseWithKakaoToken(expectedUid: profile.id);
    }
    // Apple/Google은 Firebase가 세션을 기기에 보관하므로, 없으면 다시 로그인해야 함
    return FirebaseSessionResult.invalid;
  }

  /// 카카오 SDK에 저장된 토큰을 서버에서 검증받아 Firebase 커스텀 토큰으로 로그인
  Future<FirebaseSessionResult> _signInFirebaseWithKakaoToken({required String expectedUid}) async {
    String? accessToken;
    try {
      // 만료된 액세스 토큰은 SDK가 리프레시 토큰으로 자동 갱신
      await kakao.UserApi.instance.accessTokenInfo();
      accessToken = (await kakao.TokenManagerProvider.instance.manager.getToken())?.accessToken;
    } on kakao.KakaoClientException catch (e) {
      debugPrint('Kakao token unavailable: $e');
      return FirebaseSessionResult.invalid;
    } on kakao.KakaoApiException catch (e) {
      debugPrint('Kakao token rejected: $e');
      return FirebaseSessionResult.invalid;
    } on kakao.KakaoAuthException catch (e) {
      debugPrint('Kakao token expired: $e');
      return FirebaseSessionResult.invalid;
    } catch (e) {
      debugPrint('Kakao token check failed (network?): $e');
      return FirebaseSessionResult.retryLater;
    }
    if (accessToken == null || accessToken.isEmpty) return FirebaseSessionResult.invalid;

    try {
      final resp = await http
          .post(
            Uri.parse(_kakaoAuthEndpoint),
            headers: const {'Content-Type': 'application/json'},
            body: jsonEncode({'accessToken': accessToken}),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 401) return FirebaseSessionResult.invalid;
      if (resp.statusCode != 200) return FirebaseSessionResult.retryLater;
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final token = body['token'] as String?;
      if (token == null || body['uid'] != expectedUid) return FirebaseSessionResult.invalid;
      final cred = await _auth.signInWithCustomToken(token);
      return cred.user?.uid == expectedUid ? FirebaseSessionResult.ok : FirebaseSessionResult.invalid;
    } catch (e) {
      debugPrint('Kakao → Firebase custom token sign-in failed: $e');
      return FirebaseSessionResult.retryLater;
    }
  }

  // -------------------------------------------------------------
  // 🚫 양방향 차단: 나를 차단한 사용자 실시간 구독
  //    users.blockedUsers 에 내 uid(또는 예전 방식으로 저장된 내 닉네임)가 든 문서를 찾음
  // -------------------------------------------------------------
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _blockedBySub;
  String _blockedByKey = '';

  void listenBlockedBy() {
    final user = gCurrentUser;
    if (user == null || user.id.isEmpty) return;
    final keys = <String>{user.id, if (user.nickname.trim().isNotEmpty) user.nickname.trim()}.toList();
    final key = keys.join('|');
    if (key == _blockedByKey && _blockedBySub != null) return;
    _blockedBySub?.cancel();
    _blockedByKey = key;
    _blockedBySub = _firestore
        .collection('users')
        .where('blockedUsers', arrayContainsAny: keys)
        .snapshots()
        .listen((snap) {
      final ids = snap.docs.map((d) => d.id).where((id) => id != user.id).toSet();
      if (ids.length == gBlockedByUids.length && ids.containsAll(gBlockedByUids)) return;
      gBlockedByUids
        ..clear()
        ..addAll(ids);
      // 목록 화면들이 다시 필터링하도록 알림
      gRidePostsNotifier.value = List<RidePost>.from(gRidePostsNotifier.value);
    }, onError: (e) => debugPrint('listenBlockedBy error: $e'));
  }

  void stopBlockedByListener() {
    _blockedBySub?.cancel();
    _blockedBySub = null;
    _blockedByKey = '';
    gBlockedByUids.clear();
  }

  /// 📴 로그아웃하는 계정에서 이 기기의 푸시 주소를 뗌 (다른 계정으로 로그인한 뒤 이전 계정의 알림이 오지 않게)
  Future<void> _detachPushToken() async {
    final uid = gCurrentUser?.id ?? '';
    if (uid.isEmpty) return;
    try {
      await _firestore
          .collection('users')
          .doc(uid)
          .update({'fcmToken': FieldValue.delete()}).timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('detachPushToken error: $e');
    }
  }

  /// 🚪 로그아웃 (로컬 저장소 및 인증 세션 초기화)
  Future<void> signOut() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final provider = gCurrentUser?.provider;
      if (provider != null) await prefs.setString(kLastLoginProviderKey, provider.name);
      await prefs.remove('saved_user_profile_json');
      await NotificationService.instance.clearBaseResortTopicSubscription();
      await _detachPushToken();
      gCurrentUser = null;
      stopBlockedByListener();
      try {
        await _auth.signOut();
      } catch (_) {}
      debugPrint('User signed out and local session cleared.');
    } catch (e) {
      debugPrint('SignOut error: $e');
    }
  }

  /// 🔒 Apple App Store 심사 필수 준수: 회원탈퇴 (계정 영구 삭제 및 클라우드 데이터 즉시 파기)
  static const String _deleteAccountEndpoint =
      'https://asia-northeast3-eatsleepride-bdd5f.cloudfunctions.net/deleteAccount';

  /// 🗑️ 회원탈퇴: 서버(deleteAccount 함수)가 글·댓글·대화·사진·알림·계정을 모두 삭제하고,
  /// 앱은 소셜 로그인 연결 해제(카카오 연결 끊기·Apple 토큰 해지·Google 연결 해제)와 기기 정리를 담당
  /// 성공 시 null, 실패 시 사용자에게 보여줄 안내 문구를 반환
  Future<String?> deleteUserAccount(String uid) async {
    final profile = gCurrentUser;
    if (profile == null) return '로그인 정보를 찾을 수 없어요. 다시 로그인해 주세요.';

    // 1) 본인 확인용 Firebase 세션 확보
    final session = await ensureFirebaseSession(profile);
    if (session != FirebaseSessionResult.ok || _auth.currentUser == null) {
      return session == FirebaseSessionResult.retryLater
          ? '네트워크 연결을 확인한 뒤 다시 시도해 주세요.'
          : '로그인이 만료되었어요. 다시 로그인한 뒤 탈퇴를 진행해 주세요.';
    }

    // 2) Apple: 계정 삭제 전 '애플로 로그인' 연결 해지 (App Store 요구사항, 재인증 필요)
    if (profile.provider == SocialAuthProvider.apple) {
      try {
        final cred = await SignInWithApple.getAppleIDCredential(scopes: const []);
        await _auth.revokeTokenWithAuthorizationCode(cred.authorizationCode);
      } on SignInWithAppleAuthorizationException catch (e) {
        if (e.code == AuthorizationErrorCode.canceled) return '탈퇴를 취소했어요.';
        debugPrint('Apple revoke skipped: $e');
      } catch (e) {
        debugPrint('Apple revoke failed (계속 진행): $e');
      }
    }

    // 3) 서버에서 모든 데이터·파일·인증 계정 삭제
    try {
      final idToken = await _auth.currentUser!.getIdToken(true);
      final resp = await http
          .post(
            Uri.parse(_deleteAccountEndpoint),
            headers: {'Authorization': 'Bearer $idToken'},
          )
          .timeout(const Duration(seconds: 120));
      if (resp.statusCode != 200) {
        debugPrint('deleteAccount failed: ${resp.statusCode} ${resp.body}');
        return resp.statusCode == 401
            ? '로그인이 만료되었어요. 다시 로그인한 뒤 탈퇴를 진행해 주세요.'
            : '탈퇴 처리 중 문제가 생겼어요. 잠시 후 다시 시도해 주세요.';
      }
      debugPrint('🗑️ 회원탈퇴 서버 처리 완료: ${resp.body}');
    } catch (e) {
      debugPrint('deleteAccount request error: $e');
      return '네트워크 연결을 확인한 뒤 다시 시도해 주세요.';
    }

    // 4) 소셜 로그인 연결 해제 (실패해도 탈퇴 자체는 완료된 상태)
    if (profile.provider == SocialAuthProvider.kakao) {
      try {
        await kakao.UserApi.instance.unlink();
      } catch (e) {
        debugPrint('Kakao unlink failed: $e');
      }
    } else if (profile.provider == SocialAuthProvider.google) {
      try {
        await GoogleSignIn().disconnect();
      } catch (e) {
        debugPrint('Google disconnect failed: $e');
      }
    }

    // 5) 기기 정리
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('saved_user_profile_json');
      await prefs.remove(kLastLoginProviderKey);
      await NotificationService.instance.clearBaseResortTopicSubscription();
      await FirebaseMessaging.instance.unsubscribeFromTopic('all_users');
      await FirebaseMessaging.instance.unsubscribeFromTopic('events');
    } catch (_) {}
    gCurrentUser = null;
    try {
      await _auth.signOut();
    } catch (_) {}
    return null;
  }

  // -------------------------------------------------------------
  // 2. 같이 타요 모집글 (`gatherings` 컬렉션)
  // -------------------------------------------------------------
  Stream<Map<String, dynamic>?> streamGatheringDoc(String postId) {
    return _firestore
        .collection('gatherings')
        .doc(postId)
        .snapshots()
        .map((doc) => doc.exists ? doc.data() : null);
  }

  /// 💸 읽기 절감: 앱이 보여줄 수 있는 글은 최대 '작성 후 7일 뒤 일정 + 다음날 02시'까지이므로
  /// 최근 [kRidePostQueryWindow] 안에 작성된 모집글만 구독 (만료된 과거 글 전체를 매번 읽지 않음)
  static const Duration kRidePostQueryWindow = Duration(days: 10);

  Query<Map<String, dynamic>> _recentGatheringsQuery() {
    final since = DateTime.now().subtract(kRidePostQueryWindow);
    return _firestore
        .collection('gatherings')
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since));
  }

  Stream<List<RidePost>> streamRidePosts() {
    return _recentGatheringsQuery()
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final myUid = gCurrentUser?.id ?? '';
        final participants = List<String>.from(data['participantNames'] ?? []);
        final participantUids = List<String>.from(data['participantUids'] ?? []);
        final author = data['authorName'] ?? '익명';
        final authorUid = data['authorUid'] ?? '';
        final isAnonymous = data['isAnonymous'] as bool? ?? true;
        final hasMemberLeft = data['hasMemberLeft'] as bool? ?? false;
        final isRandom = (data['purpose'] as String? ?? '').contains('랜덤');
        final isAuthor = !isRandom && myUid.isNotEmpty && isMineByAccount(ownerUid: authorUid, ownerName: author);
        final isJoined = isMemberByAccount(participantUids: participantUids, participantNames: participants) || isAuthor;

        DateTime? createdAt;
        if (data['createdAt'] != null && data['createdAt'] is Timestamp) {
          createdAt = (data['createdAt'] as Timestamp).toDate();
        }
        DateTime? bumpedAt;
        if (data['bumpedAt'] != null && data['bumpedAt'] is Timestamp) {
          bumpedAt = (data['bumpedAt'] as Timestamp).toDate();
        }
        DateTime? targetDate;
        if (data['targetDate'] != null && data['targetDate'] is Timestamp) {
          targetDate = (data['targetDate'] as Timestamp).toDate();
        }
        DateTime? lastMessageAt;
        if (data['lastMessageAt'] != null && data['lastMessageAt'] is Timestamp) {
          lastMessageAt = (data['lastMessageAt'] as Timestamp).toDate();
        }

        return RidePost(
          id: doc.id,
          title: data['title'] ?? '',
          content: data['content'] ?? '',
          resortName: data['resortName'] ?? '',
          slopes: List<String>.from(data['slopes'] ?? []),
          discipline: data['discipline'] ?? '보드',
          style: data['style'] ?? '라이딩',
          skillLevel: data['skillLevel'] ?? '초급',
          purpose: data['purpose'] ?? '동행/원정',
          dateText: data['dateText'] ?? '오늘',
          timeSlot: data['timeSlot'] ?? '주간',
          maxMembers: data['maxMembers'] ?? 3,
          currentMembers: data['currentMembers'] ?? (participants.length),
          authorName: author,
          authorUid: authorUid,
          participantNames: participants,
          participantUids: participantUids,
          isJoined: isJoined,
          isAuthor: isAuthor,
          isAnonymous: isAnonymous,
          hasMemberLeft: hasMemberLeft,
          needsRefill: data['needsRefill'] as bool? ?? false,
          isCustomMatch: data['isCustomMatch'] as bool? ?? false,
          matchFilterAgeGroups: List<String>.from(data['matchFilterAgeGroups'] ?? []),
          chatMessages: [],
          unreadCount: gUnreadCountByPostId[doc.id] ?? 0,
          reportCount: data['reportCount'] ?? 0,
          isBlinded: data['isBlinded'] ?? false,
          reportedUserIds: List<String>.from(data['reportedUserIds'] ?? []),
          createdAt: createdAt,
          bumpedAt: bumpedAt,
          isNewbiePost: data['isNewbiePost'] as bool? ?? false,
          newbieMode: data['newbieMode'] as String? ?? '',
          currentAbility: data['currentAbility'] as String? ?? '',
          growthGoal: data['growthGoal'] as String? ?? '',
          targetDate: targetDate,
          pendingApplicationCount: (data['pendingApplicationCount'] as num?)?.toInt() ?? 0,
          requiresApproval: gatheringRequiresApproval(data),
          lastMessageText: data['lastMessageText'] as String?,
          lastMessageSender: data['lastMessageSender'] as String?,
          lastMessageAt: lastMessageAt,
          closedAt: data['closedAt'] is Timestamp ? (data['closedAt'] as Timestamp).toDate() : null,
        );
      }).toList();
    });
  }

  Future<List<RidePost>> getRidePostsOnce() async {
    try {
      final snapshot = await _recentGatheringsQuery().get();
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final myUid = gCurrentUser?.id ?? '';
        final participants = List<String>.from(data['participantNames'] ?? []);
        final participantUids = List<String>.from(data['participantUids'] ?? []);
        final author = data['authorName'] ?? '익명';
        final authorUid = data['authorUid'] ?? '';
        final isAnonymous = data['isAnonymous'] as bool? ?? true;
        final hasMemberLeft = data['hasMemberLeft'] as bool? ?? false;
        final isRandom = (data['purpose'] as String? ?? '').contains('랜덤');
        final isAuthor = !isRandom && myUid.isNotEmpty && isMineByAccount(ownerUid: authorUid, ownerName: author);
        final isJoined = isMemberByAccount(participantUids: participantUids, participantNames: participants) || isAuthor;

        DateTime? createdAt;
        if (data['createdAt'] != null && data['createdAt'] is Timestamp) {
          createdAt = (data['createdAt'] as Timestamp).toDate();
        }
        DateTime? bumpedAt;
        if (data['bumpedAt'] != null && data['bumpedAt'] is Timestamp) {
          bumpedAt = (data['bumpedAt'] as Timestamp).toDate();
        }
        DateTime? targetDate;
        if (data['targetDate'] != null && data['targetDate'] is Timestamp) {
          targetDate = (data['targetDate'] as Timestamp).toDate();
        }
        DateTime? lastMessageAt;
        if (data['lastMessageAt'] != null && data['lastMessageAt'] is Timestamp) {
          lastMessageAt = (data['lastMessageAt'] as Timestamp).toDate();
        }

        return RidePost(
          id: doc.id,
          title: data['title'] ?? '',
          content: data['content'] ?? '',
          resortName: data['resortName'] ?? '',
          slopes: List<String>.from(data['slopes'] ?? []),
          discipline: data['discipline'] ?? '보드',
          style: data['style'] ?? '라이딩',
          skillLevel: data['skillLevel'] ?? '초급',
          purpose: data['purpose'] ?? '동행/원정',
          dateText: data['dateText'] ?? '오늘',
          timeSlot: data['timeSlot'] ?? '주간',
          maxMembers: data['maxMembers'] ?? 3,
          currentMembers: data['currentMembers'] ?? (participants.length),
          authorName: author,
          authorUid: authorUid,
          participantNames: participants,
          participantUids: participantUids,
          isJoined: isJoined,
          isAuthor: isAuthor,
          isAnonymous: isAnonymous,
          hasMemberLeft: hasMemberLeft,
          needsRefill: data['needsRefill'] as bool? ?? false,
          isCustomMatch: data['isCustomMatch'] as bool? ?? false,
          matchFilterAgeGroups: List<String>.from(data['matchFilterAgeGroups'] ?? []),
          chatMessages: [],
          unreadCount: gUnreadCountByPostId[doc.id] ?? 0,
          reportCount: data['reportCount'] ?? 0,
          isBlinded: data['isBlinded'] ?? false,
          reportedUserIds: List<String>.from(data['reportedUserIds'] ?? []),
          createdAt: createdAt,
          bumpedAt: bumpedAt,
          isNewbiePost: data['isNewbiePost'] as bool? ?? false,
          newbieMode: data['newbieMode'] as String? ?? '',
          currentAbility: data['currentAbility'] as String? ?? '',
          growthGoal: data['growthGoal'] as String? ?? '',
          targetDate: targetDate,
          pendingApplicationCount: (data['pendingApplicationCount'] as num?)?.toInt() ?? 0,
          requiresApproval: gatheringRequiresApproval(data),
          lastMessageText: data['lastMessageText'] as String?,
          lastMessageSender: data['lastMessageSender'] as String?,
          lastMessageAt: lastMessageAt,
          closedAt: data['closedAt'] is Timestamp ? (data['closedAt'] as Timestamp).toDate() : null,
        );
      }).toList();
    } catch (e) {
      debugPrint('Firebase getRidePostsOnce error: $e');
      return [];
    }
  }

  Future<RidePost?> getRidePostById(String postId) async {
    try {
      final doc = await _firestore.collection('gatherings').doc(postId).get();
      if (!doc.exists || doc.data() == null) return null;
      final data = doc.data()!;
      final myUid = gCurrentUser?.id ?? '';
      final participants = List<String>.from(data['participantNames'] ?? []);
      final participantUids = List<String>.from(data['participantUids'] ?? []);
      final author = data['authorName'] ?? '익명';
      final authorUid = data['authorUid'] ?? '';
      final isAnonymous = data['isAnonymous'] as bool? ?? true;
      final hasMemberLeft = data['hasMemberLeft'] as bool? ?? false;
      final isRandom = (data['purpose'] as String? ?? '').contains('랜덤');
      final isAuthor = !isRandom && myUid.isNotEmpty && isMineByAccount(ownerUid: authorUid, ownerName: author);
      final isJoined = isMemberByAccount(participantUids: participantUids, participantNames: participants) || isAuthor;

      DateTime? createdAt;
      if (data['createdAt'] != null && data['createdAt'] is Timestamp) {
        createdAt = (data['createdAt'] as Timestamp).toDate();
      }
      DateTime? bumpedAt;
      if (data['bumpedAt'] != null && data['bumpedAt'] is Timestamp) {
        bumpedAt = (data['bumpedAt'] as Timestamp).toDate();
      }
      DateTime? targetDate;
      if (data['targetDate'] != null && data['targetDate'] is Timestamp) {
        targetDate = (data['targetDate'] as Timestamp).toDate();
      }
      DateTime? lastMessageAt;
      if (data['lastMessageAt'] != null && data['lastMessageAt'] is Timestamp) {
        lastMessageAt = (data['lastMessageAt'] as Timestamp).toDate();
      }

      return RidePost(
        id: doc.id,
        title: data['title'] ?? '',
        content: data['content'] ?? '',
        resortName: data['resortName'] ?? '',
        slopes: List<String>.from(data['slopes'] ?? []),
        discipline: data['discipline'] ?? '보드',
        style: data['style'] ?? '라이딩',
        skillLevel: data['skillLevel'] ?? '초급',
        purpose: data['purpose'] ?? '동행/원정',
        dateText: data['dateText'] ?? '오늘',
        timeSlot: data['timeSlot'] ?? '주간',
        maxMembers: data['maxMembers'] ?? 3,
        currentMembers: data['currentMembers'] ?? (participants.length),
        authorName: author,
        authorUid: authorUid,
        participantNames: participants,
        participantUids: participantUids,
        isJoined: isJoined,
        isAuthor: isAuthor,
        isAnonymous: isAnonymous,
        hasMemberLeft: hasMemberLeft,
        needsRefill: data['needsRefill'] as bool? ?? false,
        chatMessages: [],
        unreadCount: gUnreadCountByPostId[doc.id] ?? 0,
        reportCount: data['reportCount'] ?? 0,
        isBlinded: data['isBlinded'] ?? false,
        reportedUserIds: List<String>.from(data['reportedUserIds'] ?? []),
        createdAt: createdAt,
        bumpedAt: bumpedAt,
        isNewbiePost: data['isNewbiePost'] as bool? ?? false,
        newbieMode: data['newbieMode'] as String? ?? '',
        currentAbility: data['currentAbility'] as String? ?? '',
        growthGoal: data['growthGoal'] as String? ?? '',
        targetDate: targetDate,
        pendingApplicationCount: (data['pendingApplicationCount'] as num?)?.toInt() ?? 0,
        requiresApproval: gatheringRequiresApproval(data),
        lastMessageText: data['lastMessageText'] as String?,
        lastMessageSender: data['lastMessageSender'] as String?,
        lastMessageAt: lastMessageAt,
        closedAt: data['closedAt'] is Timestamp ? (data['closedAt'] as Timestamp).toDate() : null,
      );
    } catch (e) {
      debugPrint('Firebase getRidePostById error: $e');
      return null;
    }
  }

  /// 🛠️ 운영자 전용: 닉네임(앞부분) 또는 사용자 ID로 검색
  Future<List<({String uid, String nickname, String homeResort})>> searchUsersForOperator(String input) async {
    final q = input.trim();
    if (q.isEmpty || !isOperatorAccount) return [];
    final users = _firestore.collection('users');
    final results = await Future.wait([
      users.orderBy('nickname').startAt([q]).endAt(['$q\uf8ff']).limit(20).get().then((s) => s.docs),
      if (!q.contains('/')) users.doc(q).get().then((d) => [d]),
      if (RegExp(r'^\d+$').hasMatch(q)) users.doc('kakao_$q').get().then((d) => [d]),
    ]);
    final seen = <String>{kOperatorUid};
    return [
      for (final d in results.expand((e) => e))
        if (d.exists && seen.add(d.id))
          (
            uid: d.id,
            nickname: d.data()?['nickname'] as String? ?? '(닉네임 없음)',
            homeResort: d.data()?['homeResort'] as String? ?? '',
          ),
    ];
  }

  /// 🛠️ 운영자 전용: 최근 문의 100건 (최신순, 실시간)
  Stream<List<OperatorInquiry>> streamInquiriesForOperator() {
    return _firestore
        .collection('inquiries')
        .orderBy('createdAt', descending: true)
        .limit(100)
        .snapshots()
        .map((s) => [for (final d in s.docs) OperatorInquiry.fromMap(d.id, d.data())]);
  }

  Future<void> setInquiryDone(String inquiryId, bool done) {
    return _firestore.collection('inquiries').doc(inquiryId).update({'status': done ? 'done' : 'pending'});
  }

  /// 🛠️ 운영자 전용: 상대와 1:1 대화방 생성 (알림은 보내지 않음 — 첫 메시지를 보낼 때 알림이 감)
  Future<RidePost> createOperatorRoom({required String targetUid, required String targetNickname}) async {
    final me = gCurrentUser;
    if (me == null || !isOperatorAccount) throw StateError('운영자 계정이 아닙니다.');
    final now = DateTime.now();
    final post = RidePost(
      id: 'operator_${now.millisecondsSinceEpoch}',
      authorUid: me.id,
      title: '같이타요 운영자',
      content: '같이타요 운영자와의 1:1 대화방입니다.',
      resortName: '같이타요',
      slopes: const [],
      discipline: '무관',
      style: '무관',
      skillLevel: '무관',
      purpose: kOperatorRoomPurpose,
      dateText: '1:1 대화',
      timeSlot: '',
      maxMembers: 1,
      currentMembers: 2,
      authorName: me.nickname,
      participantNames: [me.nickname, targetNickname],
      participantUids: [me.id, targetUid],
      isJoined: true,
      isAnonymous: false,
      chatMessages: [],
      createdAt: now,
      // 만료 = targetDate 다음날 02:00 → 약 7일 동안 대화 가능 (앱은 최근 10일 글만 불러옴)
      targetDate: DateTime(now.year, now.month, now.day + 6),
    );
    await _firestore.collection('gatherings').doc(post.id).set({
      'title': post.title,
      'content': post.content,
      'resortName': post.resortName,
      'slopes': post.slopes,
      'discipline': post.discipline,
      'style': post.style,
      'skillLevel': post.skillLevel,
      'purpose': post.purpose,
      'dateText': post.dateText,
      'timeSlot': post.timeSlot,
      'maxMembers': post.maxMembers,
      'currentMembers': post.currentMembers,
      'authorName': post.authorName,
      'authorUid': post.authorUid,
      'participantNames': post.participantNames,
      'participantUids': post.participantUids,
      'isAnonymous': false,
      'reportCount': 0,
      'isBlinded': false,
      'reportedUserIds': [],
      'createdAt': Timestamp.fromDate(now),
      'targetDate': Timestamp.fromDate(post.targetDate!),
    });
    return post;
  }

  Future<void> createRidePost(RidePost post) async {
    try {
      final authorUid = gCurrentUser?.id ?? currentUid;
      final postData = {
        'title': post.title,
        'content': post.content,
        'resortName': post.resortName,
        'slopes': post.slopes,
        'discipline': post.discipline,
        'style': post.style,
        'skillLevel': post.skillLevel,
        'purpose': post.purpose,
        'dateText': post.dateText,
        'timeSlot': post.timeSlot,
        'maxMembers': post.maxMembers,
        'currentMembers': post.currentMembers,
        'authorName': post.authorName,
        'authorUid': authorUid,
        'participantNames': post.participantNames,
        'participantUids': post.participantUids.isNotEmpty ? post.participantUids : [authorUid],
        'isAnonymous': post.isAnonymous,
        'hasMemberLeft': post.hasMemberLeft,
        'needsRefill': post.needsRefill,
        'isCustomMatch': post.isCustomMatch,
        'matchFilterAgeGroups': post.matchFilterAgeGroups,
        'reportCount': 0,
        'isBlinded': false,
        'reportedUserIds': [],
        'createdAt': Timestamp.fromDate(post.createdAt),
        'bumpedAt': post.bumpedAt != null ? Timestamp.fromDate(post.bumpedAt!) : null,
        'isNewbiePost': post.isNewbiePost,
        'newbieMode': post.newbieMode,
        'currentAbility': post.currentAbility,
        'growthGoal': post.growthGoal,
        'targetDate': post.targetDate != null ? Timestamp.fromDate(post.targetDate!) : null,
        'pendingApplicationCount': 0,
        'requiresApproval': post.requiresApproval,
      };

      DocumentReference docRef;
      if (post.id.isNotEmpty && !post.id.startsWith('post_')) {
        docRef = _firestore.collection('gatherings').doc(post.id);
        await docRef.set(postData, SetOptions(merge: true));
      } else {
        docRef = await _firestore.collection('gatherings').add(postData);
      }

      // 개설 안내 시스템 메시지 추가
      await docRef.collection('messages').add({
        'sender': '시스템',
        'text': post.isNewbiePost
            ? '🌱 [${post.authorName}]님이 뉴비존(${post.purpose}) 대화방을 개설했습니다! 순수 무료 동행·조언 공간이며 유료 강습·금전 요구 및 성별 편향 대화는 금지됩니다.'
            : '🎉 [${post.authorName}]님이 같이타요 슬로프 방을 개설했습니다! 안전하고 즐거운 라이딩 되세요.',
        'time': FieldValue.serverTimestamp(),
        'isMe': false,
        'isSystem': true,
      });

      // 파우더 포인트 50P 적립 (1일 1회 첫 개설 보상)
      final me = gCurrentUser;
      if (me != null && !me.hasEarnedPostPointToday) {
        me.lastPostPointDate = DateTime.now();
        await _earnPoints(me, 50);
      }

      // 🔔 내 베이스 스키장 새 글 알림 트리거 (같이타요 · 뉴비존 대상, 4인 파티/랜덤 매칭 제외)
      // FCM 토픽 방식(resort_<id>)으로 발송하여 Firestore 읽기 0건 · 완전 무료($0) 유지
      final isRandomOrParty =
          post.purpose.contains('랜덤') || post.purpose.contains('파티');
      final resortTopic = NotificationService.resolveBaseResortTopic(post.resortName);
      if (!isRandomOrParty && resortTopic != null && resortTopic.isNotEmpty) {
        try {
          final resortShort = post.resortName.split(' ')[0];
          final boardLabel = post.isNewbiePost ? '뉴비존' : '같이타요';
          final emoji = post.isNewbiePost ? '🌱' : '🏂';
          await _firestore.collection('notifications').add({
            'type': 'base_resort_post',
            'postId': docRef.id,
            'resortName': post.resortName,
            'resortTopic': resortTopic,
            'isNewbiePost': post.isNewbiePost,
            'senderUid': authorUid,
            'targetUids': const [],
            'title': '$emoji [$resortShort] 새 $boardLabel 글이 올라왔어요!',
            'body': '${post.title} (${post.dateText} · ${post.timeSlot})',
            'createdAt': FieldValue.serverTimestamp(),
          });
        } catch (e) {
          debugPrint('Firebase base_resort_post notification error: $e');
        }
      }
    } catch (e) {
      debugPrint('Firebase createRidePost error: $e');
      rethrow;
    }
  }

  // -------------------------------------------------------------
  // 2-1. 🌱 뉴비존 참여 신청서 (작성자 검토 -> 수락/거절 승인제)
  // -------------------------------------------------------------
  Stream<List<NewbieApplication>> streamNewbieApplications(String postId) {
    if (postId.isEmpty) return Stream.value([]);
    return _firestore
        .collection('gatherings')
        .doc(postId)
        .collection('applications')
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs.map((doc) {
        final data = doc.data();
        DateTime createdAt = DateTime.now();
        if (data['createdAt'] != null && data['createdAt'] is Timestamp) {
          createdAt = (data['createdAt'] as Timestamp).toDate();
        }
        return NewbieApplication(
          id: doc.id,
          applicantUid: data['applicantUid'] as String? ?? doc.id,
          applicantName: data['applicantName'] as String? ?? '라이더',
          discipline: data['discipline'] as String? ?? '스노보드',
          ability: data['ability'] as String? ?? '',
          message: data['message'] as String? ?? '',
          status: data['status'] as String? ?? 'pending',
          rejectMessage: data['rejectMessage'] as String? ?? '',
          reapplied: data['reapplied'] == true,
          createdAt: createdAt,
        );
      }).toList();
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<void> _syncPendingApplicationCount(String postId) async {
    try {
      final snap = await _firestore
          .collection('gatherings')
          .doc(postId)
          .collection('applications')
          .where('status', isEqualTo: 'pending')
          .get();
      await _firestore.collection('gatherings').doc(postId).update({
        'pendingApplicationCount': snap.docs.length,
      });
    } catch (e) {
      debugPrint('Firebase _syncPendingApplicationCount error: $e');
    }
  }

  /// 신청서 보내기. 거절된 뒤에는 한 번만 다시 보낼 수 있고, 이미 썼으면 false
  Future<bool> submitNewbieApplication({
    required String postId,
    required String applicantUid,
    required String applicantName,
    required String discipline,
    required String ability,
    required String message,
  }) async {
    final appRef = _firestore
        .collection('gatherings')
        .doc(postId)
        .collection('applications')
        .doc(applicantUid);

    final reapplied = NewbieApplication.nextReapplied((await appRef.get()).data());
    if (reapplied == null) return false;

    await appRef.set({
      'applicantUid': applicantUid,
      'applicantName': applicantName,
      'discipline': discipline,
      'ability': ability,
      'message': message,
      'status': 'pending',
      if (reapplied) 'reapplied': true,
      'createdAt': FieldValue.serverTimestamp(),
    });

    await _syncPendingApplicationCount(postId);

    // 🔔 글 작성자에게 실시간 FCM 푸시 알림 발송 (기존 Cloud Function sendPushOnNotification 활용)
    try {
      final postDoc = await _firestore.collection('gatherings').doc(postId).get();
      final postData = postDoc.data();
      final authorUid = postData?['authorUid'] as String? ?? '';
      final postTitle = postData?['title'] as String? ?? '모집글';
      if (authorUid.isNotEmpty && authorUid != applicantUid) {
        await _firestore.collection('notifications').add({
          'type': 'newbie_application',
          'postId': postId,
          'senderUid': applicantUid,
          'targetUids': [authorUid],
          'title': reapplied ? '🌱 참여 신청서가 다시 도착했어요!' : '🌱 새 참여 신청서가 도착했어요!',
          'body': '[$postTitle] $discipline · $ability — 신청서를 확인하고 수락 여부를 선택해 주세요.',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      debugPrint('Firebase submitNewbieApplication notification error: $e');
    }
    return true;
  }

  Future<void> cancelNewbieApplication({
    required String postId,
    required String applicantUid,
  }) async {
    final appRef = _firestore
        .collection('gatherings')
        .doc(postId)
        .collection('applications')
        .doc(applicantUid);
    // 재신청을 쓴 신청서는 지우지 않고 취소로만 표시 (지우면 재신청 횟수가 처음으로 돌아감)
    if ((await appRef.get()).data()?['reapplied'] == true) {
      await appRef.update({'status': 'canceled'});
    } else {
      await appRef.delete();
    }
    await _syncPendingApplicationCount(postId);
  }

  /// 작성자가 신청서를 수락 -> 정원 확인 후 participantUids/participantNames 추가 & 대화방 환영 메시지 발송
  /// 성공 시 null 반환, 실패 사유가 있으면 에러 문자열 반환
  Future<String?> acceptNewbieApplication({
    required String postId,
    required NewbieApplication app,
  }) async {
    try {
      final docRef = _firestore.collection('gatherings').doc(postId);
      final doc = await docRef.get();
      if (!doc.exists || doc.data() == null) return '게시글을 찾을 수 없습니다.';

      final data = doc.data()!;
      final List<String> participants = List<String>.from(data['participantNames'] ?? []);
      final List<String> participantUids = List<String>.from(data['participantUids'] ?? []);
      final int maxMembers = (data['maxMembers'] as num?)?.toInt() ?? 1;
      final bool isAnonymous = data['isAnonymous'] as bool? ?? true;

      if (participantUids.contains(app.applicantUid)) {
        await docRef.collection('applications').doc(app.applicantUid).update({'status': 'accepted'});
        await _syncPendingApplicationCount(postId);
        return null;
      }

      if (participants.length >= maxMembers + 1) {
        return '모집 정원이 이미 마감되었습니다.';
      }

      final displayName = isAnonymous ? RidePost.nextAnonymousName(participants) : app.applicantName;

      participants.add(displayName);
      participantUids.add(app.applicantUid);

      await docRef.collection('applications').doc(app.applicantUid).update({
        'status': 'accepted',
        'acceptedAt': FieldValue.serverTimestamp(),
      });

      await docRef.update({
        'participantNames': participants,
        'participantUids': participantUids,
        'currentMembers': participants.length,
      });

      await docRef.collection('messages').add({
        'sender': '시스템',
        'text': '🎉 [$displayName]님의 신청이 수락되어 대화방에 합류했습니다! (${app.discipline} · ${app.ability})\n만남 위치와 착장을 편하게 조율해보세요.',
        'time': FieldValue.serverTimestamp(),
        'isMe': false,
        'isSystem': true,
      });

      await _syncPendingApplicationCount(postId);

      // 🔔 수락된 신청자에게 실시간 FCM 푸시 알림 발송
      try {
        final authorUid = data['authorUid'] as String? ?? '';
        final postTitle = data['title'] as String? ?? '모집글';
        if (app.applicantUid.isNotEmpty && app.applicantUid != authorUid) {
          await _firestore.collection('notifications').add({
            'type': 'newbie_accepted',
            'postId': postId,
            'senderUid': authorUid,
            'targetUids': [app.applicantUid],
            'title': '🎉 참여 신청이 수락되었습니다!',
            'body': '[$postTitle] 전용 대화방이 열렸어요. 만남 위치와 착장을 조율해보세요!',
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      } catch (e) {
        debugPrint('Firebase acceptNewbieApplication notification error: $e');
      }

      return null;
    } catch (e) {
      debugPrint('Firebase acceptNewbieApplication error: $e');
      return '수락 처리 중 오류가 발생했습니다.';
    }
  }

  /// 신청 거절. [message]가 있으면 신청서에 남기고 신청자에게 푸시로 알림
  /// (신고·차단으로 거절할 때는 message 없이 호출 → 알림을 보내지 않음)
  Future<void> rejectNewbieApplication({
    required String postId,
    required String applicantUid,
    String message = '',
  }) async {
    await _firestore
        .collection('gatherings')
        .doc(postId)
        .collection('applications')
        .doc(applicantUid)
        .update({
      'status': 'rejected',
      'rejectedAt': FieldValue.serverTimestamp(),
      if (message.isNotEmpty) 'rejectMessage': message,
    });
    await _syncPendingApplicationCount(postId);

    if (message.isEmpty) return;
    // 🔔 신청자에게 거절 메시지 푸시 알림
    try {
      final data = (await _firestore.collection('gatherings').doc(postId).get()).data();
      final authorUid = data?['authorUid'] as String? ?? '';
      final postTitle = data?['title'] as String? ?? '모집글';
      if (applicantUid.isNotEmpty && applicantUid != authorUid) {
        await _firestore.collection('notifications').add({
          'type': 'newbie_rejected',
          'postId': postId,
          'senderUid': authorUid,
          'targetUids': [applicantUid],
          'title': '이번 동행은 함께하지 못하게 됐어요',
          'body': '[$postTitle] $message',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      debugPrint('Firebase rejectNewbieApplication notification error: $e');
    }
  }

  /// 참여 중이면 퇴장, 아니면 참여. 새로 참여했으면 방에서 쓰는 내 이름을 돌려줌
  Future<String?> toggleJoinRidePost(String postId, String userName) async {
    try {
      final docRef = _firestore.collection('gatherings').doc(postId);
      final doc = await docRef.get();
      if (!doc.exists) return null;

      final data = doc.data()!;
      List<String> participants = List<String>.from(data['participantNames'] ?? []);
      List<String> participantUids = List<String>.from(data['participantUids'] ?? []);
      final myUid = gCurrentUser?.id ?? currentUid;

      // 🪪 이미 참여 중인지는 계정(UID)으로만 판별 — 닉네임이 같은 다른 참여자를 나로 착각해 내보내지 않도록
      final alreadyIn = myUid.isNotEmpty ? participantUids.contains(myUid) : participants.contains(userName);
      if (alreadyIn) {
        // 이미 참여 중이면 퇴장
        final uidIdx = myUid.isNotEmpty ? participantUids.indexOf(myUid) : -1;
        if (uidIdx != -1 && uidIdx < participants.length) {
          participants.removeAt(uidIdx);
        } else {
          participants.remove(userName);
        }
        if (myUid.isNotEmpty) {
          participantUids.remove(myUid);
        }

        final isRandom = (data['purpose'] as String? ?? '').contains('랜덤');
        final Map<String, dynamic> updateData = {
          'participantNames': participants,
          'participantUids': participantUids,
          'currentMembers': participants.length,
          'hasMemberLeft': true,
        };
        if (isRandom && data['authorUid'] == myUid) {
          updateData['authorUid'] = participantUids.isNotEmpty ? participantUids.first : '';
          updateData['authorName'] = participants.isNotEmpty ? participants.first : '익명';
        }
        // 🔐 퇴장 안내는 아직 참여자일 때 먼저 남김 (보안 규칙: 대화방 참여자만 메시지 작성 가능)
        await docRef.collection('messages').add({
          'sender': '시스템',
          'text': '👋 [$userName]님이 방에서 나갔습니다.',
          'time': FieldValue.serverTimestamp(),
          'isMe': false,
          'isSystem': true,
        });
        await docRef.update(updateData);
        // 🌱 신청서로 들어온 방에서 퇴장한 경우 신청서 상태도 'left'로 정리
        if (!isRandom && myUid.isNotEmpty) {
          try {
            final appDoc = await docRef.collection('applications').doc(myUid).get();
            if (appDoc.exists) {
              await docRef.collection('applications').doc(myUid).update({
                'status': 'left',
                'leftAt': FieldValue.serverTimestamp(),
              });
            }
          } catch (_) {}
        }
      } else {
        // 새로 참여
        final appRef = myUid.isEmpty ? null : docRef.collection('applications').doc(myUid);
        final appStatus = (await appRef?.get())?.data()?['status'] as String?;
        // 두 사람이 동시에 참여해도 자리와 익명 이름이 겹치지 않게 한 번에 처리
        final joinedName = await _firestore.runTransaction<String>((tx) async {
          final fresh = (await tx.get(docRef)).data();
          if (fresh == null) throw const RideJoinException('삭제된 모집글이에요.');
          final names = List<String>.from(fresh['participantNames'] ?? []);
          final uids = List<String>.from(fresh['participantUids'] ?? []);
          final blocked = directJoinBlockReason(fresh, appStatus);
          if (blocked != null) throw RideJoinException(blocked);
          if (names.length >= ((fresh['maxMembers'] ?? 3) as int) + 1) {
            throw const RideJoinException('모집 정원이 마감되었습니다.');
          }
          final name = (fresh['isAnonymous'] as bool? ?? true) ? RidePost.nextAnonymousName(names) : userName;
          names.add(name);
          if (myUid.isNotEmpty && !uids.contains(myUid)) uids.add(myUid);
          tx.update(docRef, {
            'participantNames': names,
            'participantUids': uids,
            'currentMembers': names.length,
          });
          return name;
        });
        await docRef.collection('messages').add({
          'sender': '시스템',
          'text': '🏂 [$joinedName]님이 슬로프 동행에 참여했습니다! 반갑게 인사해주세요.',
          'time': FieldValue.serverTimestamp(),
          'isMe': false,
          'isSystem': true,
        });
        // 승인제일 때 보낸 신청서가 대기 중이었다면 정리 (방장에게 대기로 남지 않게)
        if (appStatus == 'pending') {
          try {
            await appRef!.update({'status': 'accepted', 'acceptedAt': FieldValue.serverTimestamp()});
            await _syncPendingApplicationCount(postId);
          } catch (e) {
            debugPrint('Firebase toggleJoinRidePost application cleanup error: $e');
          }
        }
        return joinedName;
      }
      return null;
    } catch (e) {
      debugPrint('Firebase toggleJoinRidePost error: $e');
      rethrow;
    }
  }

  // -------------------------------------------------------------
  // 🎉 신청형 이벤트 매칭: 신청서 match_applications/{eventId}/users/{uid}
  //  - 매칭·결과 기록은 서버(functions/match_apply.js)만 수행
  // -------------------------------------------------------------
  DocumentReference<Map<String, dynamic>> _matchApplicationRef(String eventId, String uid) =>
      _firestore.collection('match_applications').doc(eventId).collection('users').doc(uid);

  Future<({Map<String, dynamic>? config, String countEventId, int count})> fetchMatchApplyConfig() async {
    final col = _firestore.collection('app_config');
    final docs = await Future.wait([col.doc('match_apply').get(), col.doc('match_apply_count').get()]);
    Object? plain(Object? v) => v is Timestamp ? v.toDate() : (v is List ? v.map(plain).toList() : v);
    final config = docs[0].data()?.map((k, v) => MapEntry<String, dynamic>(k, plain(v)));
    final c = docs[1].data();
    return (
      config: config,
      countEventId: (c?['eventId'] as String?) ?? '',
      count: (c?['count'] as num?)?.toInt() ?? 0,
    );
  }

  Stream<Map<String, dynamic>?> streamMatchApplication(String eventId, String uid) =>
      _matchApplicationRef(eventId, uid).snapshots().map((d) => d.data());

  /// 날짜(예: 2026-12-31) → 매칭 결과
  Stream<Map<String, Map<String, dynamic>>> streamMatchResults(String eventId, String uid) =>
      _matchApplicationRef(eventId, uid)
          .collection('results')
          .snapshots()
          .map((s) => {for (final d in s.docs) d.id: d.data()});

  Future<void> saveMatchApplication(String eventId, String uid, Map<String, dynamic> data) =>
      _matchApplicationRef(eventId, uid).set({
        ...data,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  Future<void> deleteMatchApplication(String eventId, String uid) =>
      _matchApplicationRef(eventId, uid).delete();

  Future<Map<String, dynamic>> submitReport({
    required String reporterUid,
    required String reporterNickname,
    String? targetUid,
    required String targetNickname,
    required String targetType, // 'gathering', 'review', 'snow_comment', 'user'
    required String targetId,
    required String category, // 'profanity', 'ad_spam', 'no_show', 'fraud_other'
    required String categoryName,
    String contentSnippet = '',
    String additionalDetails = '',
  }) async {
    try {
      final safeTargetUid = targetUid ?? '';
      final reportRef = _firestore.collection('reports').doc();

      // 1. 공정 자동 검증 수행
      bool isVerified = false;
      String verificationNote = '';

      if (category == 'profanity') {
        final detected = ContentFilterService.hasProfanity(contentSnippet) ||
            ContentFilterService.hasProfanity(additionalDetails);
        if (detected) {
          isVerified = true;
          verificationNote = '비속어/비방 키워드 자동 검출 완료 (1회 즉시 위반 확정)';
        }
      } else if (category == 'ad_spam') {
        final detected = ContentFilterService.hasAdOrSpam(contentSnippet) ||
            ContentFilterService.hasAdOrSpam(additionalDetails);
        if (detected) {
          isVerified = true;
          verificationNote = '광고/외부링크/연락처 패턴 자동 검출 완료 (1회 즉시 위반 확정)';
        }
      }

      // 2. 신고 내역 기록
      await reportRef.set({
        'reporterUid': reporterUid,
        'reporterNickname': reporterNickname,
        'targetUid': safeTargetUid,
        'targetNickname': targetNickname,
        'targetType': targetType,
        'targetId': targetId,
        'category': category,
        'categoryName': categoryName,
        'contentSnippet': contentSnippet,
        'additionalDetails': additionalDetails,
        'isVerified': isVerified,
        'verificationNote': verificationNote,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 3. 해당 타겟 콘텐츠의 신고자 목록 및 카운트 갱신
      if ((targetType == 'gathering' || targetType == 'ride_post') && targetId.isNotEmpty) {
        final gatheringRef = _firestore.collection('gatherings').doc(targetId);
        final snap = await gatheringRef.get();
        if (snap.exists) {
          final data = snap.data() ?? {};
          final reportedUsers = List<String>.from(data['reportedUserIds'] ?? []);
          if (!reportedUsers.contains(reporterUid)) {
            reportedUsers.add(reporterUid);
          }
          final currentReports = reportedUsers.length;
          final isBlinded = currentReports >= 3 || isVerified;
          await gatheringRef.update({
            'reportCount': currentReports,
            'reportedUserIds': reportedUsers,
            'isBlinded': isBlinded,
          });
        }
      } else if (targetType == 'review' && targetId.isNotEmpty) {
        final reviewRef = _firestore.collection('reviews').doc(targetId);
        final snap = await reviewRef.get();
        if (snap.exists) {
          final data = snap.data() ?? {};
          final reportedUsers = List<String>.from(data['reportedUserIds'] ?? []);
          if (!reportedUsers.contains(reporterUid)) {
            reportedUsers.add(reporterUid);
          }
          final currentReports = reportedUsers.length;
          final isBlinded = currentReports >= 3 || isVerified;
          await reviewRef.update({
            'reportCount': currentReports,
            'reportedUserIds': reportedUsers,
            'isBlinded': isBlinded,
          });
        }
      } else if (targetType == 'snow_comment' && targetId.isNotEmpty) {
        final commentRef = _firestore.collection('live_snow_comments').doc(targetId);
        final snap = await commentRef.get();
        if (snap.exists) {
          final data = snap.data() ?? {};
          final reportedUsers = List<String>.from(data['reportedUserIds'] ?? []);
          if (!reportedUsers.contains(reporterUid)) {
            reportedUsers.add(reporterUid);
          }
          final currentReports = reportedUsers.length;
          final isBlinded = currentReports >= 3 || isVerified;
          await commentRef.update({
            'reportCount': currentReports,
            'reportedUserIds': reportedUsers,
            'isBlinded': isBlinded,
          });
        }
      }

      // 4. 피신고자(targetUid)의 누적 신고 및 제재 판정은 서버(Cloud Functions: onReportCreated)가 처리
      //    (클라이언트가 다른 회원의 제재 정보를 직접 쓰지 못하도록 보안 규칙에서 차단)

      return {
        'success': true,
        'isVerified': isVerified,
        'sanctionApplied': false,
      };
    } catch (e) {
      debugPrint('submitReport error: $e');
      return {'success': false, 'error': e.toString()};
    }
  }

  Future<void> reportRidePost(String postId, String reporterUserId) async {
    try {
      final docRef = _firestore.collection('gatherings').doc(postId);
      final doc = await docRef.get();
      if (!doc.exists) return;

      final data = doc.data()!;
      List<String> reportedUsers = List<String>.from(data['reportedUserIds'] ?? []);
      int currentReports = data['reportCount'] ?? 0;

      if (!reportedUsers.contains(reporterUserId)) {
        reportedUsers.add(reporterUserId);
        currentReports += 1;
        final isBlinded = currentReports >= 3;

        await docRef.update({
          'reportCount': currentReports,
          'reportedUserIds': reportedUsers,
          'isBlinded': isBlinded,
        });
      }
    } catch (e) {
      debugPrint('Firebase reportRidePost error: $e');
      rethrow;
    }
  }

  /// ✏️ 모집글 수정 (작성자 본인만 — 참여자·대화방 정보는 건드리지 않음)
  Future<void> updateRidePost(String postId, RidePostEdit edit) =>
      _firestore.collection('gatherings').doc(postId).update(edit.toFirestore()).timeout(const Duration(seconds: 12));

  Future<void> bumpRidePost(String postId, DateTime bumpedAt) async {
    try {
      final docRef = _firestore.collection('gatherings').doc(postId);
      await docRef.update({
        'bumpedAt': Timestamp.fromDate(bumpedAt),
      });
    } catch (e) {
      debugPrint('Firebase bumpRidePost error: $e');
      rethrow;
    }
  }

  /// 🗑️ 모집글 영구 삭제
  /// 🕯️ 모집글 종료: 문서를 바로 지우지 않고 종료 시각만 남김
  ///  - 목록에서는 즉시 숨김, 참여자는 24시간 동안 대화 내용 열람 (새 메시지는 불가)
  ///  - isBlinded 도 함께 켜서 구버전 앱에서는 기존처럼 바로 사라지게 함
  ///  - 실제 삭제는 서버 cleanupOldData 가 처리
  /// 반환: 이번에 종료했으면 true, 이미 종료된(또는 없어진) 글이면 false
  Future<bool> closeRidePost(String postId) async {
    try {
      final ref = _firestore.collection('gatherings').doc(postId);
      final closedNow = await _firestore.runTransaction<bool>((tx) async {
        final snap = await tx.get(ref);
        if (!snap.exists || snap.data()?['closedAt'] != null) return false;
        tx.update(ref, {
          'closedAt': FieldValue.serverTimestamp(),
          'isBlinded': true,
          'needsRefill': false,
        });
        return true;
      });
      debugPrint('Firebase closeRidePost success for: $postId ($closedNow)');
      return closedNow;
    } catch (e) {
      debugPrint('Firebase closeRidePost error: $e');
      rethrow;
    }
  }

  /// 🕯️ 서버의 최신 참여자 기준으로, 방장 혼자일 때만 모집글을 삭제 (트랜잭션)
  /// 반환: true = 삭제함(혼자였거나 이미 없음), false = 다른 참여자가 있어 삭제하지 않음
  Future<bool> deleteRidePostIfAlone(String postId, String myUid) async {
    final docRef = _firestore.collection('gatherings').doc(postId);
    return _firestore.runTransaction<bool>((tx) async {
      final snap = await tx.get(docRef);
      if (!snap.exists) return true;
      final uids = List<String>.from(snap.data()?['participantUids'] ?? const []);
      final hasOthers = uids.any((u) => u.isNotEmpty && u != myUid);
      if (hasOthers) return false;
      tx.delete(docRef);
      return true;
    });
  }

  Future<void> deleteRidePost(String postId) async {
    try {
      final docRef = _firestore.collection('gatherings').doc(postId);
      await docRef.delete();
      debugPrint('Firebase deleteRidePost success for: $postId');
    } catch (e) {
      debugPrint('Firebase deleteRidePost error: $e');
      rethrow;
    }
  }

  // -------------------------------------------------------------
  // 3. 실시간 채팅 (`gatherings/{postId}/messages` 서브컬렉션)
  // -------------------------------------------------------------
  static const int kChatMessageLoadLimit = 200;

  Stream<List<ChatMessage>> streamChatMessages(String postId) {
    return _firestore
        .collection('gatherings')
        .doc(postId)
        .collection('messages')
        .orderBy('time', descending: false)
        // 💸 읽기 절감: 대화방을 열 때 최근 메시지만 불러옴 (오래 이어진 방도 매번 전체를 읽지 않음)
        .limitToLast(kChatMessageLoadLimit)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final sender = data['sender'] ?? '';
        final senderUid = data['senderUid'] as String?;
        final realSenderName = data['realSenderName'] as String?;
        final isSystem = data['isSystem'] ?? false;
        final isMe = (!isSystem) &&
            isMineByAccount(ownerUid: senderUid, ownerName: realSenderName ?? sender);

        DateTime messageTime = DateTime.now();
        if (data['time'] is Timestamp) {
          messageTime = (data['time'] as Timestamp).toDate();
        }

        return ChatMessage(
          sender: sender,
          senderUid: senderUid,
          realSenderName: realSenderName,
          text: data['text'] ?? '',
          time: messageTime,
          isMe: isMe,
          isSystem: isSystem,
          mediaUrl: data['mediaUrl'] as String?,
          mediaType: data['mediaType'] as String?,
        );
      }).toList();
    });
  }

  Future<void> sendChatMessage(String postId, ChatMessage message) async {
    try {
      await _firestore
          .collection('gatherings')
          .doc(postId)
          .collection('messages')
          .add({
        'sender': message.sender,
        'senderUid': message.senderUid ?? gCurrentUser?.id,
        'realSenderName': message.realSenderName ?? gCurrentUser?.nickname,
        'text': message.text,
        'time': FieldValue.serverTimestamp(),
        'isMe': false,
        'isSystem': message.isSystem,
        if (message.hasMedia) 'mediaUrl': message.mediaUrl,
        if (message.hasMedia) 'mediaType': message.mediaType,
      });

      // 💬 대화방 목록 최신 메시지 미리보기/최신순 정렬을 위해 부모 문서 메타데이터 갱신 (추가 읽기 0건)
      try {
        await _firestore.collection('gatherings').doc(postId).set({
          'lastMessageText': message.previewText,
          'lastMessageSender': message.isSystem ? '시스템' : message.sender,
          'lastMessageAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (e) {
        debugPrint('Firebase update lastMessage metadata skip: $e');
      }
    } catch (e) {
      debugPrint('Firebase sendChatMessage error: $e');
      rethrow;
    }
  }

  // -------------------------------------------------------------
  // 4. 설질 후기 & 피드 (`reviews` 컬렉션)
  // -------------------------------------------------------------
  /// 💸 읽기 절감: 설질 피드는 최신 [kReviewFeedLimit]개만 구독
  static const int kReviewFeedLimit = 50;

  Stream<List<RideReview>> streamReviews() {
    return _firestore
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .limit(kReviewFeedLimit)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final myUid = gCurrentUser?.id ?? '';
        final authorUid = data['authorUid'] ?? '';
        final isAuthor = myUid.isNotEmpty && isMineByAccount(ownerUid: authorUid, ownerName: data['authorName'] ?? '');
        return RideReview(
          id: doc.id,
          authorName: data['authorName'] ?? '익명',
          authorUid: authorUid,
          isAuthor: isAuthor,
          resortName: data['resortName'] ?? '',
          snowCondition: data['snowCondition'] ?? '양호',
          rating: data['rating'] ?? 5,
          content: data['content'] ?? '',
          photoLabels: List<String>.from(data['photoLabels'] ?? []),
          tags: List<String>.from(data['tags'] ?? []),
          createdAt: (data['createdAt'] is Timestamp)
              ? (data['createdAt'] as Timestamp).toDate()
              : DateTime.now(),
          likeCount: data['likeCount'] ?? 0,
          commentCount: data['commentCount'] ?? 0,
          reportCount: data['reportCount'] ?? 0,
          isBlinded: data['isBlinded'] ?? false,
          reportedUserIds: List<String>.from(data['reportedUserIds'] ?? []),
        );
      }).toList();
    });
  }

  Future<List<RideReview>> getReviewsOnce() async {
    try {
      final snapshot = await _firestore
          .collection('reviews')
          .orderBy('createdAt', descending: true)
          .limit(kReviewFeedLimit)
          .get();
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final myUid = gCurrentUser?.id ?? '';
        final authorUid = data['authorUid'] ?? '';
        final isAuthor = myUid.isNotEmpty && isMineByAccount(ownerUid: authorUid, ownerName: data['authorName'] ?? '');
        return RideReview(
          id: doc.id,
          authorName: data['authorName'] ?? '익명',
          authorUid: authorUid,
          isAuthor: isAuthor,
          resortName: data['resortName'] ?? '',
          snowCondition: data['snowCondition'] ?? '양호',
          rating: data['rating'] ?? 5,
          content: data['content'] ?? '',
          photoLabels: List<String>.from(data['photoLabels'] ?? []),
          tags: List<String>.from(data['tags'] ?? []),
          createdAt: (data['createdAt'] is Timestamp)
              ? (data['createdAt'] as Timestamp).toDate()
              : DateTime.now(),
          likeCount: data['likeCount'] ?? 0,
          commentCount: data['commentCount'] ?? 0,
          reportCount: data['reportCount'] ?? 0,
          isBlinded: data['isBlinded'] ?? false,
          reportedUserIds: List<String>.from(data['reportedUserIds'] ?? []),
        );
      }).toList();
    } catch (e) {
      debugPrint('Firebase getReviewsOnce error: $e');
      return [];
    }
  }

  Future<void> createReview(RideReview review) async {
    try {
      final authorUid = gCurrentUser?.id ?? currentUid;
      await _firestore.collection('reviews').add({
        'authorName': review.authorName,
        'authorUid': authorUid,
        'resortName': review.resortName,
        'snowCondition': review.snowCondition,
        'rating': review.rating,
        'content': review.content,
        'photoLabels': review.photoLabels,
        'tags': review.tags,
        'likeCount': review.likeCount,
        'commentCount': review.commentCount,
        'reportCount': 0,
        'isBlinded': false,
        'reportedUserIds': [],
        'createdAt': FieldValue.serverTimestamp(),
      });

      // 파우더 포인트 100P 지급
      if (gCurrentUser != null) {
        gCurrentUser!.taggedReviewsCount += 1;
        await _earnPoints(gCurrentUser!, 100);
      }
    } catch (e) {
      debugPrint('Firebase createReview error: $e');
      rethrow;
    }
  }

  Future<void> reportReview(String reviewId, String reporterUserId) async {
    try {
      final docRef = _firestore.collection('reviews').doc(reviewId);
      final doc = await docRef.get();
      if (!doc.exists) return;

      final data = doc.data()!;
      List<String> reportedUsers = List<String>.from(data['reportedUserIds'] ?? []);
      int currentReports = data['reportCount'] ?? 0;

      if (!reportedUsers.contains(reporterUserId)) {
        reportedUsers.add(reporterUserId);
        currentReports += 1;
        final isBlinded = currentReports >= 3;

        await docRef.update({
          'reportCount': currentReports,
          'reportedUserIds': reportedUsers,
          'isBlinded': isBlinded,
        });
      }
    } catch (e) {
      debugPrint('Firebase reportReview error: $e');
      rethrow;
    }
  }

  // -------------------------------------------------------------
  // 5. 실시간 설질 한줄평 (`live_snow_comments` 컬렉션)
  // -------------------------------------------------------------
  /// ❄️ 매일 새벽 03:00 (03:00 AM) 기준 설질 한줄평 피드 초기화 기준 시각 계산
  /// - 현재 시각이 새벽 03:00 이전(00:00~02:59)이면: 전날 새벽 03:00 이후 작성된 글까지 유지 (야간/심야 라이딩 세션)
  /// - 현재 시각이 새벽 03:00 이후(03:00~23:59)이면: 당일 새벽 03:00 이후 작성된 글만 표시
  static DateTime getDailySnowCommentCutoffTime([DateTime? now]) {
    final current = now ?? DateTime.now();
    if (current.hour < 3) {
      final yesterday = current.subtract(const Duration(days: 1));
      return DateTime(yesterday.year, yesterday.month, yesterday.day, 3, 0, 0);
    } else {
      return DateTime(current.year, current.month, current.day, 3, 0, 0);
    }
  }

  /// ⭐️ 1일 1회 설질 포인트(+50P) 적립 기준 시각 (매일 오전 08:00 초기화)
  /// - 00:00~07:59: 전날 오전 08:00 이후 적립 내역 확인
  /// - 08:00~23:59: 당일 오전 08:00 이후 적립 내역 확인
  static DateTime getDailySnowPointCutoffTime([DateTime? now]) {
    final current = now ?? DateTime.now();
    if (current.hour < 8) {
      final yesterday = current.subtract(const Duration(days: 1));
      return DateTime(yesterday.year, yesterday.month, yesterday.day, 8, 0, 0);
    } else {
      return DateTime(current.year, current.month, current.day, 8, 0, 0);
    }
  }

  /// ❄️ 설질 한줄평 작성 가능 시간 여부 확인 (새벽 03:00 ~ 08:00 슬로프 정비 시간 작성 불가)
  static bool isSnowCommentWritable([DateTime? now]) {
    final current = now ?? DateTime.now();
    final hour = current.hour;
    // 03:00 ~ 07:59 (새벽 3시부터 8시 직전까지) 작성 제한
    return !(hour >= 3 && hour < 8);
  }

  /// 기본은 오늘(새벽 3시 이후) 글만. includePast=true면 최근 7일치 (지난 소식 표시용)
  Stream<List<LiveSnowComment>> streamLiveSnowComments({String? resortId, bool includePast = false}) {
    // 오래된 글까지 매번 내려받지 않도록 최근 7일만 조회
    final from = getDailySnowCommentCutoffTime().subtract(const Duration(days: 7));
    return _firestore
        .collection('live_snow_comments')
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
        .snapshots()
        .map((snapshot) {
      final cutoffTime = getDailySnowCommentCutoffTime();
      final list = snapshot.docs.map((doc) {
        final data = doc.data();
        DateTime created = DateTime.now();
        if (data['createdAt'] is Timestamp) {
          created = (data['createdAt'] as Timestamp).toDate();
        }
        return LiveSnowComment(
          id: doc.id,
          resortId: (data['resortId'] ?? '').toString(),
          resortName: (data['resortName'] ?? '').toString(),
          authorName: (data['authorName'] ?? '익명의 라이더').toString(),
          authorUid: data['authorUid']?.toString(),
          content: (data['content'] ?? '').toString(),
          snowCondition: (data['snowCondition'] ?? '양호/양설').toString(),
          snowConditionEmoji: (data['snowConditionEmoji'] ?? '✨').toString(),
          createdAt: created,
          likes: (data['likes'] ?? 0) as int,
          likedUserNames: List<String>.from(data['likedUserNames'] ?? []),
        );
      }).where((comment) {
        // ❄️ 새벽 03:00 이전의 이전 날짜 한줄평은 목록에서 제외 (새벽 03:00 정각 자동 초기화)
        if (!includePast && comment.createdAt.isBefore(cutoffTime)) {
          return false;
        }

        // 내 글은 항상 표시
        final isMyComment = gCurrentUser != null &&
            comment.authorUid != null &&
            comment.authorUid == gCurrentUser!.id;

        // 차단된 유저 필터링
        if (!isMyComment && gCurrentUser != null) {
          if (comment.authorUid != null &&
              comment.authorUid!.isNotEmpty &&
              (gCurrentUser!.isUserBlocked(comment.authorUid!, uid: comment.authorUid) || isBlockedByUser(comment.authorUid))) {
            return false;
          }
        }

        // 스키장 ID / 이름 필터링
        if (resortId != null && resortId.isNotEmpty && resortId != 'all') {
          final target = resortId.toLowerCase();
          final rId = comment.resortId.toLowerCase();
          final rName = comment.resortName.toLowerCase();
          final matches = rId == target || rId.contains(target) || rName.contains(target) || target.contains(rId);
          if (!matches) return false;
        }

        return true;
      }).toList();

      // 최신순 정렬
      list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return list;
    });
  }

  Future<bool> addLiveSnowComment(LiveSnowComment comment) async {
    if (!isSnowCommentWritable()) {
      throw Exception('새벽 슬로프 정비 시간(03:00~08:00)에는 설질 한줄평을 작성할 수 없습니다.');
    }
    try {
      await _firestore.collection('live_snow_comments').add({
        'resortId': comment.resortId,
        'resortName': comment.resortName,
        'authorName': comment.authorName,
        'authorUid': comment.authorUid ?? currentUid,
        'content': comment.content,
        'snowCondition': comment.snowCondition,
        'snowConditionEmoji': comment.snowConditionEmoji,
        'createdAt': FieldValue.serverTimestamp(),
        'likes': 0,
        'likedUserNames': [],
      });

      // 🎁 설질 한줄평 작성 시 1일 1회에 한해 +50 스노우 포인트 지급 (매일 오전 08:00 초기화)
      bool awardedPoint = false;
      if (gCurrentUser != null) {
        if (!gCurrentUser!.hasEarnedSnowPointToday) {
          gCurrentUser!.lastSnowPointDate = DateTime.now();
          await _earnPoints(gCurrentUser!, 50);
          awardedPoint = true;
        }
      }
      return awardedPoint;
    } catch (e) {
      debugPrint('Firebase addLiveSnowComment error: $e');
      rethrow;
    }
  }

  /// 내가 남긴 설질 바꾸기 (설질을 바꾸면 시각도 지금으로, 글만 고치면 시각은 그대로)
  Future<void> updateLiveSnowComment(String id, {String? condition, String? emoji, String? content}) =>
      _firestore.collection('live_snow_comments').doc(id).update({
        if (condition != null) ...{
          'snowCondition': condition,
          'snowConditionEmoji': emoji ?? '',
          'createdAt': FieldValue.serverTimestamp(),
        },
        if (content != null) 'content': content,
      });

  Future<void> toggleLikeLiveSnowComment(String commentId, String userName) async {
    try {
      final docRef = _firestore.collection('live_snow_comments').doc(commentId);
      final doc = await docRef.get();
      if (!doc.exists) return;
      final data = doc.data()!;
      List<String> likedUsers = List<String>.from(data['likedUserNames'] ?? []);
      int currentLikes = (data['likes'] ?? 0) as int;
      if (likedUsers.contains(userName)) {
        likedUsers.remove(userName);
        currentLikes = (currentLikes - 1).clamp(0, 99999);
      } else {
        likedUsers.add(userName);
        currentLikes += 1;
      }
      await docRef.update({
        'likedUserNames': likedUsers,
        'likes': currentLikes,
      });
    } catch (e) {
      debugPrint('Firebase toggleLikeLiveSnowComment error: $e');
    }
  }

  // -------------------------------------------------------------
  // 🗑️ 후기 및 한줄평 삭제 기능
  // -------------------------------------------------------------
  Future<void> deleteRideReview(String reviewId) async {
    try {
      final docRef = _firestore.collection('reviews').doc(reviewId);
      await docRef.delete();
      debugPrint('Firebase deleteRideReview success for: $reviewId');
    } catch (e) {
      debugPrint('Firebase deleteRideReview error: $e');
    }
  }

  /// 오늘 설질 취소: 내가 남긴 것을 한꺼번에 삭제 (하나라도 실패하면 전부 그대로)
  Future<void> deleteMyLiveSnowComments(List<String> ids) {
    final batch = _firestore.batch();
    for (final id in ids) {
      batch.delete(_firestore.collection('live_snow_comments').doc(id));
    }
    return batch.commit();
  }

  Future<void> deleteLiveSnowComment(String commentId) async {
    try {
      final docRef = _firestore.collection('live_snow_comments').doc(commentId);
      await docRef.delete();
      debugPrint('Firebase deleteLiveSnowComment success for: $commentId');
    } catch (e) {
      debugPrint('Firebase deleteLiveSnowComment error: $e');
    }
  }

  Future<void> seedInitialDataIfEmpty(dynamic posts, dynamic reviews) async {
    // No-op or seed if needed
  }

  // -------------------------------------------------------------
  // 📨 1:1 고객지원 및 불량 유저 제보 (Firestore 저장 → 서버가 운영자에게 메일 발송)
  // -------------------------------------------------------------
  Future<bool> submitInquiry({
    required String category,
    required String title,
    required String content,
    String? replyEmail,
  }) async {
    bool firestoreOk = false;
    try {
      await _firestore.collection('inquiries').add({
        'category': category,
        'title': title,
        'content': content,
        'replyEmail': replyEmail ?? '',
        'senderUid': currentUid,
        'senderNickname': gCurrentUser?.nickname ?? '익명',
        'createdAt': FieldValue.serverTimestamp(),
        'appVersion': gAppVersion.value,
        'status': 'pending',
        'mailVia': 'server',
      });
      firestoreOk = true;
      debugPrint('📨 [Inquiry] Firestore inquiries 컬렉션 저장 성공');
    } catch (e) {
      debugPrint('📨 [Inquiry] Firestore 저장 실패: $e');
    }

    // 📮 운영자 메일은 서버(onInquiryCreated)가 발송 — 앱에는 메일 주소를 두지 않음
    return firestoreOk;
  }

  // -------------------------------------------------------------
  // 💬 자유게시판 (사진 최대 3장 + 실시간 댓글/대댓글 + UGC 신고/블라인드)
  // -------------------------------------------------------------
  Stream<List<FreePost>> streamFreePosts({int limit = 100}) {
    return _firestore
        .collection('free_posts')
        .orderBy('createdAt', descending: true)
        .limit(limit)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        DateTime createdAt = DateTime.now();
        if (data['createdAt'] is Timestamp) {
          createdAt = (data['createdAt'] as Timestamp).toDate();
        }
        return FreePost(
          id: doc.id,
          authorUid: data['authorUid'] as String? ?? '',
          authorName: data['authorName'] as String? ?? '라이더',
          isAnonymous: data['isAnonymous'] as bool? ?? false,
          title: data['title'] as String? ?? '',
          content: data['content'] as String? ?? '',
          imageUrls: List<String>.from(data['imageUrls'] ?? const []),
          commentCount: (data['commentCount'] as num?)?.toInt() ?? 0,
          viewCount: (data['viewCount'] as num?)?.toInt() ?? 0,
          likeCount: (data['likeCount'] as num?)?.toInt() ?? 0,
          likedUserIds: List<String>.from(data['likedUserIds'] ?? const []),
          reportCount: (data['reportCount'] as num?)?.toInt() ?? 0,
          isBlinded: data['isBlinded'] as bool? ?? false,
          reportedUserIds: List<String>.from(data['reportedUserIds'] ?? const []),
          createdAt: createdAt,
        );
      }).toList();
    });
  }

  Future<FreePost?> getFreePostById(String postId) async {
    if (postId.isEmpty) return null;
    try {
      final doc = await _firestore.collection('free_posts').doc(postId).get();
      if (!doc.exists || doc.data() == null) return null;
      final data = doc.data()!;
      DateTime createdAt = DateTime.now();
      if (data['createdAt'] is Timestamp) {
        createdAt = (data['createdAt'] as Timestamp).toDate();
      }
      return FreePost(
        id: doc.id,
        authorUid: data['authorUid'] as String? ?? '',
        authorName: data['authorName'] as String? ?? '라이더',
        isAnonymous: data['isAnonymous'] as bool? ?? false,
        title: data['title'] as String? ?? '',
        content: data['content'] as String? ?? '',
        imageUrls: List<String>.from(data['imageUrls'] ?? const []),
        commentCount: (data['commentCount'] as num?)?.toInt() ?? 0,
        viewCount: (data['viewCount'] as num?)?.toInt() ?? 0,
        likeCount: (data['likeCount'] as num?)?.toInt() ?? 0,
        likedUserIds: List<String>.from(data['likedUserIds'] ?? const []),
        reportCount: (data['reportCount'] as num?)?.toInt() ?? 0,
        isBlinded: data['isBlinded'] as bool? ?? false,
        reportedUserIds: List<String>.from(data['reportedUserIds'] ?? const []),
        createdAt: createdAt,
      );
    } catch (e) {
      debugPrint('Firebase getFreePostById error: $e');
      return null;
    }
  }

  Future<String> createFreePost({
    required String title,
    required String content,
    required List<String> imageUrls,
    required bool isAnonymous,
  }) async {
    final uid = gCurrentUser?.id ?? currentUid;
    final authorName = gCurrentUser?.nickname ?? '라이더';
    final docRef = await _firestore.collection('free_posts').add({
      'authorUid': uid,
      'authorName': authorName,
      'isAnonymous': isAnonymous,
      'title': title,
      'content': content,
      'imageUrls': imageUrls.take(3).toList(),
      'commentCount': 0,
      'viewCount': 0,
      'likeCount': 0,
      'likedUserIds': const [],
      'reportCount': 0,
      'isBlinded': false,
      'reportedUserIds': const [],
      'createdAt': FieldValue.serverTimestamp(),
    });
    return docRef.id;
  }

  /// 👀 게시글 조회수 +1 (읽기 없이 증가만 하므로 비용 최소)
  Future<void> incrementFreePostView(String postId) async {
    if (postId.isEmpty) return;
    try {
      await _firestore.collection('free_posts').doc(postId).update({
        'viewCount': FieldValue.increment(1),
      });
    } catch (e) {
      debugPrint('Firebase incrementFreePostView error: $e');
    }
  }

  /// ❤️ 좋아요 토글 (1인 1회, 동시에 눌러도 개수가 어긋나지 않도록 트랜잭션 처리)
  /// 성공 시 (최종 좋아요 여부, 최종 좋아요 수), 실패 시 null
  Future<({bool liked, int likeCount})?> toggleFreePostLike(String postId) async {
    final uid = gCurrentUser?.id ?? currentUid;
    if (postId.isEmpty || uid.isEmpty) return null;
    final docRef = _firestore.collection('free_posts').doc(postId);
    try {
      return await _firestore.runTransaction((tx) async {
        final snap = await tx.get(docRef);
        if (!snap.exists || snap.data() == null) {
          throw StateError('post not found');
        }
        final likedUserIds = List<String>.from(snap.data()!['likedUserIds'] ?? const []);
        final nowLiked = !likedUserIds.contains(uid);
        if (nowLiked) {
          likedUserIds.add(uid);
        } else {
          likedUserIds.remove(uid);
        }
        tx.update(docRef, {
          'likedUserIds': likedUserIds,
          'likeCount': likedUserIds.length,
        });
        return (liked: nowLiked, likeCount: likedUserIds.length);
      });
    } catch (e) {
      debugPrint('Firebase toggleFreePostLike error: $e');
      return null;
    }
  }

  Future<void> deleteFreePost(String postId) async {
    if (postId.isEmpty) return;
    await _firestore.collection('free_posts').doc(postId).delete();
  }

  /// 이미 신고한 경우 true, 신규 신고 접수 시 false 반환 (3회 누적 시 자동 블라인드)
  Future<bool> reportFreePost({
    required String postId,
    required String reporterUid,
    required String reason,
  }) async {
    final docRef = _firestore.collection('free_posts').doc(postId);
    final doc = await docRef.get();
    if (!doc.exists || doc.data() == null) return false;

    final data = doc.data()!;
    final reported = List<String>.from(data['reportedUserIds'] ?? const []);
    if (reported.contains(reporterUid)) {
      return true;
    }
    reported.add(reporterUid);
    final newCount = reported.length;
    await docRef.update({
      'reportedUserIds': reported,
      'reportCount': newCount,
      'isBlinded': newCount >= 3,
    });

    await _firestore.collection('reports').add({
      'targetType': 'free_post',
      'targetId': postId,
      'reporterUid': reporterUid,
      'reason': reason,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return false;
  }

  Stream<List<FreeComment>> streamFreeComments(String postId) {
    if (postId.isEmpty) return Stream.value(const []);
    return _firestore
        .collection('free_posts')
        .doc(postId)
        .collection('comments')
        .orderBy('createdAt', descending: false)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        DateTime createdAt = DateTime.now();
        if (data['createdAt'] is Timestamp) {
          createdAt = (data['createdAt'] as Timestamp).toDate();
        }
        return FreeComment(
          id: doc.id,
          authorUid: data['authorUid'] as String? ?? '',
          authorName: data['authorName'] as String? ?? '라이더',
          isAnonymous: data['isAnonymous'] as bool? ?? false,
          content: data['content'] as String? ?? '',
          parentCommentId: data['parentCommentId'] as String?,
          replyToAuthorName: data['replyToAuthorName'] as String?,
          isDeleted: data['isDeleted'] as bool? ?? false,
          reportCount: (data['reportCount'] as num?)?.toInt() ?? 0,
          isBlinded: data['isBlinded'] as bool? ?? false,
          reportedUserIds: List<String>.from(data['reportedUserIds'] ?? const []),
          createdAt: createdAt,
        );
      }).toList();
    });
  }

  Future<void> addFreeComment({
    required String postId,
    required String postTitle,
    required String postAuthorUid,
    required String content,
    required bool isAnonymous,
    String? parentCommentId,
    String? replyToAuthorUid,
    String? replyToAuthorName,
  }) async {
    final uid = gCurrentUser?.id ?? currentUid;
    final authorName = gCurrentUser?.nickname ?? '라이더';
    final postRef = _firestore.collection('free_posts').doc(postId);
    final normalizedParentId =
        (parentCommentId != null && parentCommentId.trim().isNotEmpty) ? parentCommentId.trim() : null;
    final normalizedReplyToName =
        (replyToAuthorName != null && replyToAuthorName.trim().isNotEmpty) ? replyToAuthorName.trim() : null;

    await postRef.collection('comments').add({
      'authorUid': uid,
      'authorName': authorName,
      'isAnonymous': isAnonymous,
      'content': content,
      'parentCommentId': ?normalizedParentId,
      'replyToAuthorName': ?normalizedReplyToName,
      'isDeleted': false,
      'reportCount': 0,
      'isBlinded': false,
      'reportedUserIds': const [],
      'createdAt': FieldValue.serverTimestamp(),
    });

    await postRef.update({
      'commentCount': FieldValue.increment(1),
    });

    // 🔔 게시글 작성자 및 대댓글 원댓글 작성자에게 알림 발송 (본인 제외, 중복 제거)
    final targetUids = <String>{};
    if (postAuthorUid.isNotEmpty && postAuthorUid != uid) {
      targetUids.add(postAuthorUid);
    }
    if (replyToAuthorUid != null && replyToAuthorUid.isNotEmpty && replyToAuthorUid != uid) {
      targetUids.add(replyToAuthorUid);
    }

    if (targetUids.isNotEmpty) {
      try {
        final display = isAnonymous ? '익명의라이더' : authorName;
        final isReply = normalizedParentId != null;
        await _firestore.collection('notifications').add({
          'type': 'free_comment',
          'postId': postId,
          'senderUid': uid,
          'targetUids': targetUids.toList(),
          'title': isReply ? '↳ [$postTitle] 새 답글이 달렸어요' : '💬 [$postTitle] 새 댓글이 달렸어요',
          'body': '$display: $content',
          'createdAt': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        debugPrint('Firebase addFreeComment notification error: $e');
      }
    }
  }

  Future<void> deleteFreeComment(String postId, String commentId) async {
    if (postId.isEmpty || commentId.isEmpty) return;
    final postRef = _firestore.collection('free_posts').doc(postId);
    final commentsCol = postRef.collection('comments');
    final targetRef = commentsCol.doc(commentId);
    final targetSnap = await targetRef.get();
    if (!targetSnap.exists) return;

    final data = targetSnap.data() ?? const <String, dynamic>{};
    if (data['isDeleted'] == true) return;

    final parentId = data['parentCommentId'] as String?;
    final isTopLevel = parentId == null || parentId.isEmpty;

    if (isTopLevel) {
      final childSnap = await commentsCol
          .where('parentCommentId', isEqualTo: commentId)
          .limit(1)
          .get();
      if (childSnap.docs.isNotEmpty) {
        // 대댓글이 남아있는 원댓글은 스레드 보존을 위해 소프트 삭제 처리
        await targetRef.update({
          'isDeleted': true,
          'content': '삭제된 댓글입니다.',
        });
        await postRef.update({
          'commentCount': FieldValue.increment(-1),
        });
        return;
      }
    }

    await targetRef.delete();
    await postRef.update({
      'commentCount': FieldValue.increment(-1),
    });

    // 마지막 대댓글이 삭제되었을 때 이미 소프트 삭제된 원댓글도 깔끔하게 정리
    if (!isTopLevel) {
      try {
        final remaining = await commentsCol
            .where('parentCommentId', isEqualTo: parentId)
            .limit(1)
            .get();
        if (remaining.docs.isEmpty) {
          final parentSnap = await commentsCol.doc(parentId).get();
          if (parentSnap.exists && parentSnap.data()?['isDeleted'] == true) {
            await commentsCol.doc(parentId).delete();
          }
        }
      } catch (e) {
        debugPrint('Firebase deleteFreeComment parent cleanup skipped: $e');
      }
    }
  }
}

