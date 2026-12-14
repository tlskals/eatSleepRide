const functions = require("firebase-functions/v1");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();

/**
 * 🔔 실시간 알림(notifications) 문서 생성 시 수신 대상자에게 크로스플랫폼(iOS APNs + Android FCM) 푸시 발송
 */
exports.sendPushOnNotification = functions
  .region("asia-northeast3") // 서울 리전 (Firestore 네이티브 트리거)
  .runWith({
    serviceAccount: "239117471945-compute@developer.gserviceaccount.com",
  })
  .firestore.document("notifications/{docId}")
  .onCreate(async (snap) => {
    if (!snap) return;

    const data = snap.data();
    if (!data) return;

    const senderUid = data.senderUid || "";
    const title = data.title || "같이 타요 알림";
    const body = data.body || "";
    const postId = data.postId || "";
    const type = data.type || "notification";
    let targetUids = Array.isArray(data.targetUids) ? data.targetUids : [];

    logger.info(`[Push Trigger v2] 알림 수신: type="${type}", title="${title}", body="${body}", senderUid="${senderUid}", targetUids=${JSON.stringify(targetUids)}`);

    // 🩺 운영 헬스체크 전용 (실제 사용자에게 푸시를 발송하지 않고 서버 트리거 정상 작동만 회신)
    if (type === "healthcheck") {
      await snap.ref.set({ serverProcessed: true, processedAt: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
      logger.info("[Push Trigger v2] 헬스체크 정상 처리 완료");
      return;
    }

    // 수신자 UID 목록이 비어있는 경우 (1) postId가 있으면 gatherings 문서에서 참가자/방장 UID 직접 조회
    if (targetUids.length === 0 && postId) {
      try {
        const gatheringDoc = await db.collection("gatherings").doc(postId).get();
        if (gatheringDoc.exists) {
          const gData = gatheringDoc.data();
          const pUids = Array.isArray(gData?.participantUids) ? gData.participantUids : [];
          const aUid = gData?.authorUid || "";
          for (const uid of pUids) {
            if (uid && !targetUids.includes(uid)) targetUids.push(uid);
          }
          if (aUid && !targetUids.includes(aUid)) targetUids.push(aUid);
        }
      } catch (err) {
        console.error("[Push Trigger] gatherings 조회 실패:", err);
      }
    }

    // (2) 닉네임 목록(targetParticipants)이 있는 경우 유저 닉네임으로 역조회
    if (targetUids.length === 0) {
      const targetParticipants = Array.isArray(data.targetParticipants)
        ? data.targetParticipants
        : data.targetAuthor
        ? [data.targetAuthor]
        : [];

      for (const nick of targetParticipants) {
        if (!nick) continue;
        const userQuery = await db.collection("users").where("nickname", "==", nick).get();
        userQuery.forEach((doc) => {
          if (doc.id !== senderUid && !targetUids.includes(doc.id)) {
            targetUids.push(doc.id);
          }
        });
      }
    }

    // 발신자 본인은 수신 대상에서 제외
    targetUids = targetUids.filter((uid) => uid && uid !== senderUid);

    if (targetUids.length === 0) {
      logger.info("[Push Trigger] 발송 대상자 UID가 없습니다. (발신자 본인이거나 대상 없음)");
      return;
    }

    // 각 대상자의 FCM 토큰 조회
    const tokens = [];
    const tokenUidMap = new Map();

    for (const uid of targetUids) {
      const userDoc = await db.collection("users").doc(uid).get();
      if (userDoc.exists) {
        const userData = userDoc.data();
        // 🔕 사용자 개인설정 알림 토글 반영 (필드 미존재 시 기본 허용)
        if (type === "chat_message" && userData?.chatNotification === false) {
          logger.info(`[Push Skip] 채팅 알림 OFF 유저 제외: uid=${uid}`);
          continue;
        }
        if (
          type !== "chat_message" &&
          type !== "event" &&
          userData?.matchNotification === false
        ) {
          logger.info(`[Push Skip] 매칭·뉴비존 알림 OFF 유저 제외: uid=${uid}, type=${type}`);
          continue;
        }
        const fcmToken = userData?.fcmToken;
        if (fcmToken && typeof fcmToken === "string" && fcmToken.length > 10) {
          tokens.push(fcmToken);
          tokenUidMap.set(fcmToken, uid);
        }
      }
    }

    if (tokens.length === 0) {
      logger.warn("[Push Trigger] 유효한 FCM 토큰을 가진 수신자가 없습니다.");
      return;
    }

    logger.info(`[Push Trigger] 총 ${tokens.length}개의 기기로 푸시 발송 시작`);

    // 🚀 iOS (APNs) + Android (FCM) 멀티플랫폼 최적화 페이로드 구성
    const message = {
      tokens: tokens,
      notification: {
        title: title,
        body: body,
      },
      android: {
        priority: "high",
        notification: {
          channelId: "eatsleepride_high_channel",
          sound: "default",
          defaultSound: true,
          defaultVibrateTimings: true,
          notificationCount: 1,
          clickAction: "FLUTTER_NOTIFICATION_CLICK",
        },
      },
      apns: {
        headers: {
          "apns-priority": "10",
          "apns-push-type": "alert",
          "apns-topic": "com.tlskals.eatsleepride",
        },
        payload: {
          aps: {
            alert: {
              title: title,
              body: body,
            },
            badge: 1,
            sound: "default",
            "content-available": 1,
            "mutable-content": 1,
          },
        },
      },
      data: {
        postId: String(postId),
        type: String(type),
        title: String(title),
        body: String(body),
        click_action: "FLUTTER_NOTIFICATION_CLICK",
      },
    };

    try {
      const response = await admin.messaging().sendEachForMulticast(message);
      logger.info(`[Push Result] 성공: ${response.successCount}건, 실패: ${response.failureCount}건`);

      // 만료되거나 유효하지 않은 토큰 정리
      if (response.failureCount > 0) {
        const failedTokens = [];
        response.responses.forEach((resp, idx) => {
          if (!resp.success) {
            const error = resp.error;
            const token = tokens[idx];
            logger.error(`[Push Error] 토큰 발송 실패: ${token} - ${error?.message}`);
            if (
              error?.code === "messaging/invalid-registration-token" ||
              error?.code === "messaging/registration-token-not-registered"
            ) {
              failedTokens.push(token);
            }
          }
        });

        for (const token of failedTokens) {
          const uid = tokenUidMap.get(token);
          if (uid) {
            await db.collection("users").doc(uid).set(
              { fcmToken: admin.firestore.FieldValue.delete() },
              { merge: true }
            );
            logger.info(`[Push Cleanup] 만료된 토큰 삭제 완료: user=${uid}`);
          }
        }
      }
    } catch (err) {
      logger.error("[Push Fatal Error] 푸시 전송 중 치명적 오류 발생:", err);
    }
  });
