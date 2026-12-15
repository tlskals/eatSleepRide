import 'dart:async';
import 'dart:convert';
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
      await saveUserProfile(profile);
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

      // 🔍 1. 기존에 Firestore에 등록된 유저인지 먼저 확인 (닉네임/설정 유지!)
      final existingProfile = await fetchUserProfile(targetUid);
      if (existingProfile != null) {
        gCurrentUser = existingProfile;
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
      await saveUserProfile(profile);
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
      await saveUserProfile(profile);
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
      if (docSnapshot.exists && docSnapshot.data() != null) {
        final data = docSnapshot.data()!;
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

  Future<void> _syncSkipCooldownFromUserDoc(Map<String, dynamic> data, String uid) async {
    try {
      if (data['partySkipCooldownUntil'] is Timestamp) {
        final serverUntil = (data['partySkipCooldownUntil'] as Timestamp).toDate();
        if (serverUntil.isAfter(DateTime.now())) {
          if (gPartySkipCooldownUntil == null || serverUntil.isAfter(gPartySkipCooldownUntil!)) {
            gPartySkipCooldownUntil = serverUntil;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setInt('party_skip_cooldown_until_ms', serverUntil.millisecondsSinceEpoch);
            await prefs.setInt('party_skip_cooldown_until_$uid', serverUntil.millisecondsSinceEpoch);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> savePartySkipCooldown(String uid, DateTime until) async {
    if (uid.isEmpty) return;
    try {
      await _firestore.collection('users').doc(uid).set(
        {'partySkipCooldownUntil': Timestamp.fromDate(until)},
        SetOptions(merge: true),
      );
    } catch (e) {
      debugPrint('savePartySkipCooldown error: $e');
    }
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
          debugPrint('Auto-login restored from local storage: ${restored.nickname} (${restored.id})');

          // 백그라운드에서 Firestore 최신 데이터 및 FCM 토큰 동기화 (네트워크 가능 시)
          unawaited(_syncProfileFromFirestore(restored.id));
          unawaited(checkAndAwardDailyAttendance());
          unawaited(NotificationService.instance.syncTokenForUser(restored.id));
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
          gCurrentUser!.sanctionCount = data['sanctionCount'] ?? gCurrentUser!.sanctionCount;
          gCurrentUser!.sanctionUntil = (data['sanctionUntil'] is Timestamp)
              ? (data['sanctionUntil'] as Timestamp).toDate()
              : gCurrentUser!.sanctionUntil;
          gCurrentUser!.isPermanentlyBanned = data['isPermanentlyBanned'] ?? gCurrentUser!.isPermanentlyBanned;
          gCurrentUser!.sanctionReason = data['sanctionReason'] ?? gCurrentUser!.sanctionReason;
          gCurrentUser!.snowPoints = data['snowPoints'] ?? gCurrentUser!.snowPoints;
          gCurrentUser!.completedRidesCount = data['completedRidesCount'] ?? gCurrentUser!.completedRidesCount;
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
          await _syncSkipCooldownFromUserDoc(data, uid);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString('saved_user_profile_json', jsonEncode(gCurrentUser!.toJson()));
          notifyCurrentUserChanged();
        }
      }
    } catch (_) {}
  }

  /// 🔄 사용자 프로필 강제 최신화 (Firestore -> 로컬 캐시 & UI 즉시 갱신)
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
          gCurrentUser!.sanctionCount = data['sanctionCount'] ?? gCurrentUser!.sanctionCount;
          gCurrentUser!.sanctionUntil = (data['sanctionUntil'] is Timestamp)
              ? (data['sanctionUntil'] as Timestamp).toDate()
              : gCurrentUser!.sanctionUntil;
          gCurrentUser!.isPermanentlyBanned = data['isPermanentlyBanned'] ?? gCurrentUser!.isPermanentlyBanned;
          gCurrentUser!.sanctionReason = data['sanctionReason'] ?? gCurrentUser!.sanctionReason;
          gCurrentUser!.snowPoints = data['snowPoints'] ?? gCurrentUser!.snowPoints;
          gCurrentUser!.completedRidesCount = data['completedRidesCount'] ?? gCurrentUser!.completedRidesCount;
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

          await _syncSkipCooldownFromUserDoc(data, uid);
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

    user.snowPoints += 10;
    user.lastAttendanceDate = now;
    await saveUserProfile(user);
    notifyCurrentUserChanged();
    debugPrint('🎉 [출석체크] +10P 적립 성공! 총 보유: ${user.snowPoints}P');
    return true;
  }

  Future<void> saveUserProfile(UserProfile profile) async {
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
        'completedRidesCount': profile.completedRidesCount,
        'taggedReviewsCount': profile.taggedReviewsCount,
        'snowPoints': profile.snowPoints,
        'riderTitle': profile.riderTitle,
        'blockedUsers': profile.blockedUsers,
        'matchNotification': profile.matchNotification,
        'chatNotification': profile.chatNotification,
        'baseResortNotification': profile.baseResortNotification,
        'eventNotification': profile.eventNotification,
        'eventConsentDate': profile.eventConsentDate != null ? Timestamp.fromDate(profile.eventConsentDate!) : null,
        'lastSnowPointDate': profile.lastSnowPointDate != null ? Timestamp.fromDate(profile.lastSnowPointDate!) : null,
        'lastAttendanceDate': profile.lastAttendanceDate != null ? Timestamp.fromDate(profile.lastAttendanceDate!) : null,
        'sanctionCount': profile.sanctionCount,
        'sanctionUntil': profile.sanctionUntil != null ? Timestamp.fromDate(profile.sanctionUntil!) : null,
        'isPermanentlyBanned': profile.isPermanentlyBanned,
        'sanctionReason': profile.sanctionReason,
        'updatedAt': FieldValue.serverTimestamp(),
      };

      final token = NotificationService.instance.fcmToken;
      if (token != null && token.isNotEmpty) {
        data['fcmToken'] = token;
        data['lastTokenUpdated'] = FieldValue.serverTimestamp();
      }

      await _firestore.collection('users').doc(uid).set(data, SetOptions(merge: true));
      notifyCurrentUserChanged();
    } catch (e) {
      debugPrint('Firebase saveUserProfile error: $e');
    }
  }

  /// 🚪 로그아웃 (로컬 저장소 및 인증 세션 초기화)
  Future<void> signOut() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('saved_user_profile_json');
      await NotificationService.instance.clearBaseResortTopicSubscription();
      gCurrentUser = null;
      try {
        await _auth.signOut();
      } catch (_) {}
      debugPrint('User signed out and local session cleared.');
    } catch (e) {
      debugPrint('SignOut error: $e');
    }
  }

  /// 🔒 Apple App Store 심사 필수 준수: 회원탈퇴 (계정 영구 삭제 및 클라우드 데이터 즉시 파기)
  Future<void> deleteUserAccount(String uid) async {
    try {
      final targetUid = uid.isEmpty ? currentUid : uid;
      
      // 1. 로컬 저장소 세션 삭제
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('saved_user_profile_json');
      gCurrentUser = null;

      // 2. Firestore 유저 문서 삭제
      await _firestore.collection('users').doc(targetUid).delete();

      // 3. Firebase Auth 인증 해제 및 로그아웃
      try {
        await _auth.signOut();
      } catch (_) {}

      // 4. FCM 푸시 알림 토픽 구독 해제
      try {
        await FirebaseMessaging.instance.unsubscribeFromTopic('all_users');
        await FirebaseMessaging.instance.unsubscribeFromTopic('events');
      } catch (_) {}

      debugPrint('User account and personal data deleted successfully for: $targetUid');
    } catch (e) {
      debugPrint('Firebase deleteUserAccount error: $e');
    }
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

  Stream<List<RidePost>> streamRidePosts() {
    return _firestore
        .collection('gatherings')
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final currentUserName = gCurrentUser?.nickname ?? '';
        final myUid = gCurrentUser?.id ?? '';
        final participants = List<String>.from(data['participantNames'] ?? []);
        final participantUids = List<String>.from(data['participantUids'] ?? []);
        final author = data['authorName'] ?? '익명';
        final authorUid = data['authorUid'] ?? '';
        final isAnonymous = data['isAnonymous'] as bool? ?? true;
        final hasMemberLeft = data['hasMemberLeft'] as bool? ?? false;
        final isRandom = (data['purpose'] as String? ?? '').contains('랜덤');
        final isAuthor = !isRandom && myUid.isNotEmpty && (authorUid == myUid || (author.isNotEmpty && author == currentUserName));
        final isJoined = (myUid.isNotEmpty && participantUids.contains(myUid)) || (currentUserName.isNotEmpty && participants.contains(currentUserName)) || isAuthor;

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
          lastMessageText: data['lastMessageText'] as String?,
          lastMessageSender: data['lastMessageSender'] as String?,
          lastMessageAt: lastMessageAt,
        );
      }).toList();
    });
  }

  Future<List<RidePost>> getRidePostsOnce() async {
    try {
      final snapshot = await _firestore.collection('gatherings').get();
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final currentUserName = gCurrentUser?.nickname ?? '';
        final myUid = gCurrentUser?.id ?? '';
        final participants = List<String>.from(data['participantNames'] ?? []);
        final participantUids = List<String>.from(data['participantUids'] ?? []);
        final author = data['authorName'] ?? '익명';
        final authorUid = data['authorUid'] ?? '';
        final isAnonymous = data['isAnonymous'] as bool? ?? true;
        final hasMemberLeft = data['hasMemberLeft'] as bool? ?? false;
        final isRandom = (data['purpose'] as String? ?? '').contains('랜덤');
        final isAuthor = !isRandom && myUid.isNotEmpty && (authorUid == myUid || (author.isNotEmpty && author == currentUserName));
        final isJoined = (myUid.isNotEmpty && participantUids.contains(myUid)) || (currentUserName.isNotEmpty && participants.contains(currentUserName)) || isAuthor;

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
          lastMessageText: data['lastMessageText'] as String?,
          lastMessageSender: data['lastMessageSender'] as String?,
          lastMessageAt: lastMessageAt,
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
      final currentUserName = gCurrentUser?.nickname ?? '';
      final myUid = gCurrentUser?.id ?? '';
      final participants = List<String>.from(data['participantNames'] ?? []);
      final participantUids = List<String>.from(data['participantUids'] ?? []);
      final author = data['authorName'] ?? '익명';
      final authorUid = data['authorUid'] ?? '';
      final isAnonymous = data['isAnonymous'] as bool? ?? true;
      final hasMemberLeft = data['hasMemberLeft'] as bool? ?? false;
      final isRandom = (data['purpose'] as String? ?? '').contains('랜덤');
      final isAuthor = !isRandom && myUid.isNotEmpty && (authorUid == myUid || (author.isNotEmpty && author == currentUserName));
      final isJoined = (myUid.isNotEmpty && participantUids.contains(myUid)) || (currentUserName.isNotEmpty && participants.contains(currentUserName)) || isAuthor;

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
        lastMessageText: data['lastMessageText'] as String?,
        lastMessageSender: data['lastMessageSender'] as String?,
        lastMessageAt: lastMessageAt,
      );
    } catch (e) {
      debugPrint('Firebase getRidePostById error: $e');
      return null;
    }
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
      if (gCurrentUser != null) {
        gCurrentUser!.snowPoints += 50;
        await saveUserProfile(gCurrentUser!);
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

  Future<void> submitNewbieApplication({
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

    await appRef.set({
      'applicantUid': applicantUid,
      'applicantName': applicantName,
      'discipline': discipline,
      'ability': ability,
      'message': message,
      'status': 'pending',
      'createdAt': FieldValue.serverTimestamp(),
    });

    await _syncPendingApplicationCount(postId);

    // 🔔 글 작성자에게 실시간 FCM 푸시 알림 발송 (기존 Cloud Function sendPushOnNotification 활용)
    try {
      final postDoc = await _firestore.collection('gatherings').doc(postId).get();
      final postData = postDoc.data();
      final authorUid = postData?['authorUid'] as String? ?? '';
      final postTitle = postData?['title'] as String? ?? '뉴비존 모집글';
      if (authorUid.isNotEmpty && authorUid != applicantUid) {
        await _firestore.collection('notifications').add({
          'type': 'newbie_application',
          'postId': postId,
          'senderUid': applicantUid,
          'targetUids': [authorUid],
          'title': '🌱 새 뉴비존 참여 신청서가 도착했어요!',
          'body': '[$postTitle] $discipline · $ability — 신청서를 확인하고 수락 여부를 선택해 주세요.',
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
    } catch (e) {
      debugPrint('Firebase submitNewbieApplication notification error: $e');
    }
  }

  Future<void> cancelNewbieApplication({
    required String postId,
    required String applicantUid,
  }) async {
    await _firestore
        .collection('gatherings')
        .doc(postId)
        .collection('applications')
        .doc(applicantUid)
        .delete();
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

      String displayName;
      if (isAnonymous) {
        const letters = ['A', 'B', 'C', 'D', 'E', 'F'];
        displayName = '익명의라이더 ${letters[participants.length % letters.length]}';
      } else {
        displayName = app.applicantName;
      }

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
        final postTitle = data['title'] as String? ?? '뉴비존 동행';
        if (app.applicantUid.isNotEmpty && app.applicantUid != authorUid) {
          await _firestore.collection('notifications').add({
            'type': 'newbie_accepted',
            'postId': postId,
            'senderUid': authorUid,
            'targetUids': [app.applicantUid],
            'title': '🎉 뉴비존 참여 신청이 수락되었습니다!',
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

  Future<void> rejectNewbieApplication({
    required String postId,
    required String applicantUid,
  }) async {
    await _firestore
        .collection('gatherings')
        .doc(postId)
        .collection('applications')
        .doc(applicantUid)
        .update({
      'status': 'rejected',
      'rejectedAt': FieldValue.serverTimestamp(),
    });
    await _syncPendingApplicationCount(postId);
  }

  Future<void> toggleJoinRidePost(String postId, String userName) async {
    try {
      final docRef = _firestore.collection('gatherings').doc(postId);
      final doc = await docRef.get();
      if (!doc.exists) return;

      final data = doc.data()!;
      List<String> participants = List<String>.from(data['participantNames'] ?? []);
      List<String> participantUids = List<String>.from(data['participantUids'] ?? []);
      final maxMembers = (data['maxMembers'] ?? 3) as int;
      final myUid = gCurrentUser?.id ?? currentUid;

      if (participants.contains(userName) || (myUid.isNotEmpty && participantUids.contains(myUid))) {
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
        await docRef.update(updateData);
        // 🌱 뉴비존 승인제 글에서 퇴장한 경우 신청서 상태도 'left'로 정리
        if ((data['isNewbiePost'] as bool? ?? false) && myUid.isNotEmpty) {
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
        await docRef.collection('messages').add({
          'sender': '시스템',
          'text': '👋 [$userName]님이 방에서 나갔습니다.',
          'time': FieldValue.serverTimestamp(),
          'isMe': false,
          'isSystem': true,
        });
      } else {
        // 새로 참여
        if (participants.length < maxMembers + 1) {
          participants.add(userName);
          if (myUid.isNotEmpty && !participantUids.contains(myUid)) {
            participantUids.add(myUid);
          }
          await docRef.update({
            'participantNames': participants,
            'participantUids': participantUids,
            'currentMembers': participants.length,
          });
          await docRef.collection('messages').add({
            'sender': '시스템',
            'text': '🏂 [$userName]님이 슬로프 동행에 참여했습니다! 반갑게 인사해주세요.',
            'time': FieldValue.serverTimestamp(),
            'isMe': false,
            'isSystem': true,
          });
        }
      }
    } catch (e) {
      debugPrint('Firebase toggleJoinRidePost error: $e');
      rethrow;
    }
  }

  Future<void> leaveRidePost(String postId, String userId) async {
    try {
      final docRef = _firestore.collection('gatherings').doc(postId);
      final doc = await docRef.get();
      if (!doc.exists) return;
      final data = doc.data()!;
      List<String> participants = List<String>.from(data['participantNames'] ?? []);
      List<String> participantUids = List<String>.from(data['participantUids'] ?? []);
      final uidIdx = participantUids.indexOf(userId);
      if (uidIdx != -1) {
        participantUids.removeAt(uidIdx);
        if (uidIdx < participants.length) {
          participants.removeAt(uidIdx);
        }
      }
      final updateData = <String, dynamic>{
        'participantNames': participants,
        'participantUids': participantUids,
        'currentMembers': participants.length,
      };
      if (data['authorUid'] == userId && participantUids.isNotEmpty) {
        updateData['authorUid'] = participantUids.first;
        updateData['authorName'] = participants.isNotEmpty ? participants.first : '익명';
      }
      await docRef.update(updateData);
    } catch (e) {
      debugPrint('leaveRidePost error: $e');
    }
  }

  // -------------------------------------------------------------
  // ⚡ 4인 실시간 랜덤 매칭 큐 (`random_match_queues/{resortId}/riders`)
  // -------------------------------------------------------------
  Stream<List<Map<String, dynamic>>> streamMatchQueue(String resortId) {
    return _firestore
        .collection('random_match_queues')
        .doc(resortId)
        .collection('riders')
        .orderBy('joinedAt', descending: false)
        .snapshots()
        .map((snapshot) {
      final now = DateTime.now();
      return snapshot.docs
          .map((d) => {'id': d.id, ...d.data()})
          .where((r) {
            final joinedAt = (r['joinedAt'] as Timestamp?)?.toDate();
            if (joinedAt == null) return true;
            // 15분 이상 지난 방치 세션은 대기열에서 자동 제외
            return now.difference(joinedAt).inMinutes < 15;
          })
          .toList();
    });
  }

  Stream<Map<String, dynamic>?> streamUserMatchStatus(String uid) {
    return _firestore
        .collection('user_match_status')
        .doc(uid)
        .snapshots()
        .map((doc) => doc.data());
  }

  Future<void> requestRandomMatchRefill(String postId, bool enabled) async {
    try {
      await _firestore.collection('gatherings').doc(postId).update({
        'needsRefill': enabled,
      });
      if (enabled) {
        await _firestore.collection('gatherings').doc(postId).collection('messages').add({
          'sender': '시스템',
          'text': '⚡ [실시간 충원 요청] 빈자리 충원 대기열에 등록되었습니다. 새로운 라이더가 매칭을 시작하면 자동으로 방에 합류합니다.',
          'time': FieldValue.serverTimestamp(),
          'isMe': false,
          'isSystem': true,
        });
      }
    } catch (e) {
      debugPrint('requestRandomMatchRefill error: $e');
    }
  }

  bool _areRidersCompatible(Map<String, dynamic> a, Map<String, dynamic> b) {
    // 1. a의 필터 조건이 b에게 부합하는가?
    final aFilterDisc = (a['filterDiscipline'] as String?) ?? '상관없음';
    final bDisc = (b['discipline'] as String?) ?? '';
    if (aFilterDisc != '상관없음') {
      if (aFilterDisc == '스키' && !bDisc.contains('스키')) return false;
      if (aFilterDisc == '보드' && !bDisc.contains('보드')) return false;
    }

    final aFilterLevels = List<String>.from(a['filterLevels'] ?? ['상관없음']);
    final bLevel = (b['level'] as String?) ?? '중급';
    if (!aFilterLevels.contains('상관없음') && !aFilterLevels.contains(bLevel)) {
      return false;
    }

    final aFilterStyles = List<String>.from(a['filterStyles'] ?? ['상관없음']);
    final bStyle = (b['style'] as String?) ?? '';
    if (!aFilterStyles.contains('상관없음') && bStyle.isNotEmpty && !aFilterStyles.contains(bStyle)) {
      return false;
    }

    final aFilterAges = List<String>.from(a['filterAgeGroups'] ?? ['상관없음']);
    final bAge = (b['ageGroup'] as String?) ?? '20대';
    if (!aFilterAges.contains('상관없음') && !aFilterAges.contains(bAge)) {
      return false;
    }

    // 2. b의 필터 조건이 a에게 부합하는가?
    final bFilterDisc = (b['filterDiscipline'] as String?) ?? '상관없음';
    final aDisc = (a['discipline'] as String?) ?? '';
    if (bFilterDisc != '상관없음') {
      if (bFilterDisc == '스키' && !aDisc.contains('스키')) return false;
      if (bFilterDisc == '보드' && !aDisc.contains('보드')) return false;
    }

    final bFilterLevels = List<String>.from(b['filterLevels'] ?? ['상관없음']);
    final aLevel = (a['level'] as String?) ?? '중급';
    if (!bFilterLevels.contains('상관없음') && !bFilterLevels.contains(aLevel)) {
      return false;
    }

    final bFilterStyles = List<String>.from(b['filterStyles'] ?? ['상관없음']);
    final aStyle = (a['style'] as String?) ?? '';
    if (!bFilterStyles.contains('상관없음') && aStyle.isNotEmpty && !bFilterStyles.contains(aStyle)) {
      return false;
    }

    final bFilterAges = List<String>.from(b['filterAgeGroups'] ?? ['상관없음']);
    final aAge = (a['ageGroup'] as String?) ?? '20대';
    if (!bFilterAges.contains('상관없음') && !bFilterAges.contains(aAge)) {
      return false;
    }

    return true;
  }

  Future<void> joinMatchQueue({
    required String resortId,
    required String resortName,
    required String shortName,
    required String uid,
    required String nickname,
    String discipline = '스노보드',
    String style = '자유 라이딩',
    String level = '중급',
    String ageGroup = '20대',
    bool isCustomMatch = false,
    String filterDiscipline = '상관없음',
    List<String> filterStyles = const ['상관없음'],
    List<String> filterLevels = const ['상관없음'],
    List<String> filterAgeGroups = const ['상관없음'],
  }) async {
    try {
      // 0-0. ⚡️ 15분 이상 경과한 유령 대기자(비정상 종료 등) 자동 정리
      try {
        final existingQueue = await _firestore
            .collection('random_match_queues')
            .doc(resortId)
            .collection('riders')
            .get();
        final now = DateTime.now();
        for (final doc in existingQueue.docs) {
          final joined = (doc.data()['joinedAt'] as Timestamp?)?.toDate();
          if (joined != null && now.difference(joined).inMinutes >= 15) {
            await doc.reference.delete();
          }
        }
      } catch (e) {
        debugPrint('stale queue cleanup error: $e');
      }
      // 0. ⚡️ 충원을 기다리는 기존 4인 매칭 방이 있는지 먼저 확인 (빈자리 우선 배정)
      final refillSnap = await _firestore
          .collection('gatherings')
          .where('resortName', isEqualTo: resortName)
          .where('needsRefill', isEqualTo: true)
          .where('isBlinded', isEqualTo: false)
          .limit(1)
          .get();

      if (refillSnap.docs.isNotEmpty) {
        final targetDoc = refillSnap.docs.first;
        final targetData = targetDoc.data();
        final currentParticipants = List<String>.from(targetData['participantNames'] ?? []);
        final currentUids = List<String>.from(targetData['participantUids'] ?? []);
        final isRoomCustom = targetData['isCustomMatch'] as bool? ?? false;
        final roomAgeFilters = List<String>.from(targetData['matchFilterAgeGroups'] ?? []);

        bool canRefill = true;
        if (isRoomCustom && roomAgeFilters.isNotEmpty && !roomAgeFilters.contains('상관없음')) {
          if (!roomAgeFilters.contains(ageGroup)) {
            canRefill = false;
          }
        }
        if (isCustomMatch && filterAgeGroups.isNotEmpty && !filterAgeGroups.contains('상관없음')) {
          if (!isRoomCustom) canRefill = false;
        }

        if (canRefill && !currentUids.contains(uid)) {
          currentParticipants.add(nickname);
          currentUids.add(uid);
          final newCount = currentParticipants.length;
          final isFullNow = newCount >= 4;

          await targetDoc.reference.update({
            'participantNames': currentParticipants,
            'participantUids': currentUids,
            'currentMembers': newCount,
            'needsRefill': !isFullNow,
          });

          await targetDoc.reference.collection('messages').add({
            'sender': '시스템',
            'text': '🎉 [실시간 충원 완료] 새로운 슬로프 메이트 [$nickname]님이 합류하셨습니다! 다시 4인이 완성되었습니다 ⛷️🏂',
            'time': FieldValue.serverTimestamp(),
            'isMe': false,
            'isSystem': true,
          });

          await _firestore.collection('user_match_status').doc(uid).set({
            'status': 'matched',
            'matchedPostId': targetDoc.id,
            'matchedAt': FieldValue.serverTimestamp(),
          });

          NotificationService.instance.notifyRider(
            senderNickname: '시스템',
            targetAuthorName: targetData['authorName'] ?? '익명',
            targetParticipants: currentParticipants,
            targetUids: currentUids,
            title: '⚡️ 슬로프 메이트 충원 완료!',
            body: '[$shortName] 새로운 메이트가 합류하여 4인이 완성되었습니다!',
            type: 'random_match_refill',
            postId: targetDoc.id,
          );
          return;
        }
      }

      // 1. 유저 매칭 상태 초기화
      await _firestore.collection('user_match_status').doc(uid).set({
        'status': 'waiting',
        'resortId': resortId,
        'matchedPostId': null,
        'joinedAt': FieldValue.serverTimestamp(),
      });

      // 2. 해당 스키장 큐에 등록
      final riderRef = _firestore
          .collection('random_match_queues')
          .doc(resortId)
          .collection('riders')
          .doc(uid);

      await riderRef.set({
        'uid': uid,
        'nickname': nickname,
        'discipline': discipline,
        'style': style,
        'level': level,
        'ageGroup': ageGroup,
        'isCustomMatch': isCustomMatch,
        'filterDiscipline': filterDiscipline,
        'filterStyles': filterStyles,
        'filterLevels': filterLevels,
        'filterAgeGroups': filterAgeGroups,
        'joinedAt': FieldValue.serverTimestamp(),
      });

      // 3. 큐에 모인 인원 확인 (상호 호환되는 4인이 모이면 매칭 성사 처리)
      final queueSnap = await _firestore
          .collection('random_match_queues')
          .doc(resortId)
          .collection('riders')
          .orderBy('joinedAt', descending: false)
          .get();

      final allRiders = queueSnap.docs.map((d) => {...d.data(), '_ref': d.reference}).toList();

      List<Map<String, dynamic>>? matchedParty;

      // 4인 상호 호환 그룹 탐색 (FIFO 우선순위)
      for (int i = 0; i < allRiders.length; i++) {
        final group = [allRiders[i]];
        for (int j = i + 1; j < allRiders.length; j++) {
          final candidate = allRiders[j];
          final compatibleWithAll = group.every((member) => _areRidersCompatible(member, candidate));
          if (compatibleWithAll) {
            group.add(candidate);
            if (group.length == 4) {
              matchedParty = group;
              break;
            }
          }
        }
        if (matchedParty != null) break;
      }

      if (matchedParty != null && matchedParty.length == 4) {
        final participantUids = matchedParty.map((d) => d['uid'] as String).toList();
        final participantNames = matchedParty.map((d) => d['nickname'] as String).toList();
        final hasCustom = matchedParty.any((d) => d['isCustomMatch'] == true);
        final ageFilters = <String>{};
        for (final d in matchedParty) {
          final ages = List<String>.from(d['filterAgeGroups'] ?? []);
          if (!ages.contains('상관없음')) ageFilters.addAll(ages);
        }

        if (participantUids.contains(uid)) {
          final now = DateTime.now();
          final postId = 'random_match_${now.millisecondsSinceEpoch}';
          final newPost = RidePost(
            id: postId,
            title: hasCustom
                ? '[🎯 맞춤 4인 파티] $shortName 실시간 번개'
                : '[⚡️ 4인 슬로프파티] $shortName 실시간 번개',
            content: '$resortName 실시간 4인 슬로프 메이트 대화방입니다. 슬로프에서 만나요!',
            resortName: resortName,
            slopes: ['전체 슬로프 (자유)'],
            discipline: '스키/보드 혼합',
            style: '자유 라이딩',
            skillLevel: '무관',
            purpose: '슬로프 파티 매칭',
            dateText: '오늘 실시간',
            timeSlot: '실시간 즉시',
            maxMembers: 3,
            currentMembers: 4,
            authorName: participantNames.first,
            authorUid: participantUids.first,
            participantNames: participantNames,
            participantUids: participantUids,
            isJoined: true,
            isAuthor: participantUids.first == uid,
            isCustomMatch: hasCustom,
            matchFilterAgeGroups: ageFilters.toList(),
            chatMessages: [
              ChatMessage(
                sender: '시스템',
                text: '🎉 [$shortName] 4인 실시간 슬로프 파티 매칭이 성사되었습니다!\n함께할 메이트들과 반갑게 인사하고 슬로프 약속을 정해보세요 ⛷️🏂',
                time: now,
                isSystem: true,
              ),
            ],
          );

          // 1) 모집글 생성
          await createRidePost(newPost);

          // 2) 4명 유저의 매칭 상태를 'matched'로 변경 및 큐에서 제거
          final batch = _firestore.batch();
          for (final d in matchedParty) {
            final riderUid = d['uid'] as String;
            final ref = d['_ref'] as DocumentReference;
            batch.delete(ref);
            batch.set(_firestore.collection('user_match_status').doc(riderUid), {
              'status': 'matched',
              'matchedPostId': postId,
              'matchedAt': FieldValue.serverTimestamp(),
            });
          }
          await batch.commit();

          // 3) 알림 전송
          NotificationService.instance.notifyRider(
            senderNickname: '시스템',
            targetAuthorName: participantNames.first,
            targetParticipants: participantNames,
            targetUids: participantUids,
            title: '⚡️ 4인 슬로프 매칭 완료!',
            body: '[$shortName] 4인 매칭이 성사되었습니다! 지금 대화방에 입장하세요 ⛷️🏂',
            type: 'random_match_success',
            postId: postId,
          );
        }
      }
    } catch (e) {
      debugPrint('joinMatchQueue error: $e');
    }
  }

  Future<void> leaveMatchQueue(String resortId, String uid) async {
    try {
      await _firestore
          .collection('random_match_queues')
          .doc(resortId)
          .collection('riders')
          .doc(uid)
          .delete();

      await _firestore.collection('user_match_status').doc(uid).delete();
    } catch (e) {
      debugPrint('leaveMatchQueue error: $e');
    }
  }

  /// 🌙 새벽 03:00 심야 세션 종료: 전국 모든 스키장 대기열 문서 일괄 강제 삭제 (Batch Flush)
  Future<void> flushAllMatchQueues() async {
    const resortIds = ['gonjiam', 'vivaldi', 'yongpyong'];
    try {
      for (final id in resortIds) {
        final ridersSnap = await _firestore
            .collection('random_match_queues')
            .doc(id)
            .collection('riders')
            .get();
        if (ridersSnap.docs.isNotEmpty) {
          final batch = _firestore.batch();
          for (final doc in ridersSnap.docs) {
            batch.delete(doc.reference);
          }
          await batch.commit();
        }
      }
      debugPrint('🌙 [03:00 세션종료] 전국 스키장 랜덤 매칭 대기열 일괄 플러시 완료');
    } catch (e) {
      debugPrint('flushAllMatchQueues error: $e');
    }
  }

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
      final now = DateTime.now();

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

      // 4. 피신고자(targetUid)의 누적 신고 및 제재 판정
      if (safeTargetUid.isNotEmpty && safeTargetUid != 'me' && safeTargetUid != reporterUid) {
        final userRef = _firestore.collection('users').doc(safeTargetUid);
        final userSnap = await userRef.get();

        // 과거 해당 카테고리 신고 이력 조회 (다수 신고자 누적 판정)
        final pastReportsSnap = await _firestore
            .collection('reports')
            .where('targetUid', isEqualTo: safeTargetUid)
            .where('category', isEqualTo: category)
            .get();

        final uniqueReporters = pastReportsSnap.docs
            .map((d) => d.data()['reporterUid'] as String?)
            .whereType<String>()
            .toSet();

        // 1,2번 카테고리: 1회 기준 (자동 검증 완료 시 즉시 1회, 미검증 시 2인 이상 시 1회)
        // 3,4번 카테고리: 3회 기준 (3인 이상 누적 시 1회)
        bool triggerSanction = false;
        if (category == 'profanity' || category == 'ad_spam') {
          if (isVerified || uniqueReporters.length >= 2) {
            triggerSanction = true;
          }
        } else if (category == 'no_show' || category == 'fraud_other') {
          if (uniqueReporters.length >= 3) {
            triggerSanction = true;
          }
        }

        if (triggerSanction && userSnap.exists) {
          final userData = userSnap.data() ?? {};
          final currentSanctionCount = (userData['sanctionCount'] as int?) ?? 0;
          final newSanctionCount = currentSanctionCount + 1;

          DateTime? newSanctionUntil;
          bool isPermanentlyBanned = false;

          // 1회: 24시간 / 2회: 72시간 / 3회: 144시간 / 4회: 영구 정지
          if (newSanctionCount == 1) {
            newSanctionUntil = now.add(const Duration(hours: 24));
          } else if (newSanctionCount == 2) {
            newSanctionUntil = now.add(const Duration(hours: 72));
          } else if (newSanctionCount == 3) {
            newSanctionUntil = now.add(const Duration(hours: 144));
          } else {
            isPermanentlyBanned = true;
          }

          await userRef.update({
            'sanctionCount': newSanctionCount,
            'sanctionUntil': newSanctionUntil != null ? Timestamp.fromDate(newSanctionUntil) : null,
            'isPermanentlyBanned': isPermanentlyBanned,
            'sanctionReason': '$categoryName ($newSanctionCount차 제재)',
            'lastSanctionedAt': FieldValue.serverTimestamp(),
          });

          // 대상자가 현재 로그인 유저인 경우 즉시 반영
          if (gCurrentUser != null && gCurrentUser!.id == targetUid) {
            gCurrentUser!.sanctionCount = newSanctionCount;
            gCurrentUser!.sanctionUntil = newSanctionUntil;
            gCurrentUser!.isPermanentlyBanned = isPermanentlyBanned;
            gCurrentUser!.sanctionReason = '$categoryName ($newSanctionCount차 제재)';
            notifyCurrentUserChanged();
          }

          return {
            'success': true,
            'isVerified': isVerified,
            'sanctionApplied': true,
            'sanctionCount': newSanctionCount,
          };
        }
      }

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
  Stream<List<ChatMessage>> streamChatMessages(String postId) {
    return _firestore
        .collection('gatherings')
        .doc(postId)
        .collection('messages')
        .orderBy('time', descending: false)
        .snapshots()
        .map((snapshot) {
      final currentUserName = gCurrentUser?.nickname ?? '';
      final currentUserId = gCurrentUser?.id ?? '';
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final sender = data['sender'] ?? '';
        final senderUid = data['senderUid'] as String?;
        final realSenderName = data['realSenderName'] as String?;
        final isSystem = data['isSystem'] ?? false;
        final isMe = (!isSystem) &&
            ((senderUid != null && currentUserId.isNotEmpty && senderUid == currentUserId) ||
                (sender == currentUserName) ||
                (realSenderName != null && currentUserName.isNotEmpty && realSenderName == currentUserName));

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
      });

      // 💬 카카오톡형 대화방 목록 미리보기/최신순 정렬을 위해 부모 문서 메타데이터 갱신 (추가 읽기 0건)
      try {
        await _firestore.collection('gatherings').doc(postId).set({
          'lastMessageText': message.text,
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
  Stream<List<RideReview>> streamReviews() {
    return _firestore
        .collection('reviews')
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) {
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final myUid = gCurrentUser?.id ?? '';
        final authorUid = data['authorUid'] ?? '';
        final isAuthor = myUid.isNotEmpty && (authorUid == myUid || (data['authorName'] == gCurrentUser?.nickname));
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
          .get();
      return snapshot.docs.map((doc) {
        final data = doc.data();
        final myUid = gCurrentUser?.id ?? '';
        final authorUid = data['authorUid'] ?? '';
        final isAuthor = myUid.isNotEmpty && (authorUid == myUid || (data['authorName'] == gCurrentUser?.nickname));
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
        gCurrentUser!.snowPoints += 100;
        gCurrentUser!.taggedReviewsCount += 1;
        await saveUserProfile(gCurrentUser!);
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

  Stream<List<LiveSnowComment>> streamLiveSnowComments({String? resortId}) {
    return _firestore
        .collection('live_snow_comments')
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
        if (comment.createdAt.isBefore(cutoffTime)) {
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
              gCurrentUser!.isUserBlocked(comment.authorUid!, uid: comment.authorUid)) {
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
          gCurrentUser!.snowPoints += 50;
          gCurrentUser!.lastSnowPointDate = DateTime.now();
          await saveUserProfile(gCurrentUser!);
          awardedPoint = true;
        }
      }
      return awardedPoint;
    } catch (e) {
      debugPrint('Firebase addLiveSnowComment error: $e');
      rethrow;
    }
  }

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
  // 📨 1:1 고객지원 및 불량 유저 제보 (Firestore 저장 + 메일 발송)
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
        'appVersion': '1.0.0',
        'status': 'pending',
      });
      firestoreOk = true;
      debugPrint('📨 [Inquiry] Firestore inquiries 컬렉션 저장 성공');
    } catch (e) {
      debugPrint('📨 [Inquiry] Firestore 저장 실패: $e');
    }

    bool emailOk = false;
    try {
      final response = await http.post(
        Uri.parse('https://formsubmit.co/ajax/ridetogetherrr@gmail.com'),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          'Origin': 'https://formsubmit.co',
          'Referer': 'https://formsubmit.co/',
        },
        body: jsonEncode({
          '_subject': '[같이타요 문의] [$category] $title',
          '카테고리': category,
          '제목': title,
          '내용': content,
          '회신받을이메일': (replyEmail != null && replyEmail.isNotEmpty) ? replyEmail : '미기재',
          '보낸유저': gCurrentUser?.nickname ?? '익명',
          '보낸유저ID': currentUid,
          '_captcha': 'false',
          '_template': 'table',
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        emailOk = true;
        debugPrint('📨 [Inquiry] FormSubmit 메일 발송 성공: ${response.body}');
      } else {
        debugPrint('📨 [Inquiry] FormSubmit 응답 코드: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('📨 [Inquiry] FormSubmit 발송 예외: $e');
    }

    return firestoreOk || emailOk;
  }

  // -------------------------------------------------------------
  // 💬 자유게시판 (사진 최대 3장 + 실시간 댓글 + UGC 신고/블라인드)
  // -------------------------------------------------------------
  Stream<List<FreePost>> streamFreePosts() {
    return _firestore
        .collection('free_posts')
        .orderBy('createdAt', descending: true)
        .limit(100)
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
      'reportCount': 0,
      'isBlinded': false,
      'reportedUserIds': const [],
      'createdAt': FieldValue.serverTimestamp(),
    });
    return docRef.id;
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
  }) async {
    final uid = gCurrentUser?.id ?? currentUid;
    final authorName = gCurrentUser?.nickname ?? '라이더';
    final postRef = _firestore.collection('free_posts').doc(postId);

    await postRef.collection('comments').add({
      'authorUid': uid,
      'authorName': authorName,
      'isAnonymous': isAnonymous,
      'content': content,
      'reportCount': 0,
      'isBlinded': false,
      'reportedUserIds': const [],
      'createdAt': FieldValue.serverTimestamp(),
    });

    await postRef.update({
      'commentCount': FieldValue.increment(1),
    });

    // 🔔 게시글 작성자에게 댓글 알림 발송 (본인 댓글 제외)
    if (postAuthorUid.isNotEmpty && postAuthorUid != uid) {
      try {
        final display = isAnonymous ? '익명의라이더' : authorName;
        await _firestore.collection('notifications').add({
          'type': 'free_comment',
          'postId': postId,
          'senderUid': uid,
          'targetUids': [postAuthorUid],
          'title': '💬 [$postTitle] 새 댓글이 달렸어요',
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
    await postRef.collection('comments').doc(commentId).delete();
    await postRef.update({
      'commentCount': FieldValue.increment(-1),
    });
  }
}

