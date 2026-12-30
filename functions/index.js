const functions = require("firebase-functions/v1");
const logger = require("firebase-functions/logger");
const admin = require("firebase-admin");
const { FieldValue, Timestamp } = require("firebase-admin/firestore");
const { groupChatPush } = require("./chat_push");
const { isLatestTokenOwner } = require("./push_token");
const rideCountsLib = require("./ride_counts");
const sanctionKeepLib = require("./sanction_keep");
const nicknameSyncLib = require("./nickname_sync");

admin.initializeApp();
const db = admin.firestore();
const rideCounts = rideCountsLib.create({ db, FieldValue, Timestamp });
const sanctionKeep = sanctionKeepLib.create({ db, Timestamp });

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
      await snap.ref.set({ serverProcessed: true, processedAt: FieldValue.serverTimestamp() }, { merge: true });
      logger.info("[Push Trigger v2] 헬스체크 정상 처리 완료");
      return;
    }

    // 🏔️ 내 베이스 스키장 새 글 알림 (같이타요 · 뉴비존 대상, 4인 파티/랜덤 매칭 제외)
    // FCM 토픽 방식(resort_<id>)으로 단 1회 발송 -> Firestore users 읽기 0건, 비용 $0 (요금 폭탄 원천 차단!)
    if (type === "base_resort_post") {
      const resolveResortTopic = (s) => {
        const norm = String(s || "")
          .replace(/\([^)]*\)/g, "")
          .replace(/\s+/g, "")
          .replace(/(리조트|파크|스키장)/g, "")
          .trim()
          .toLowerCase();
        if (!norm) return "";
        if (norm.includes("곤지암") || norm === "gonjiam") return "resort_gonjiam";
        if (norm.includes("비발디") || norm === "vivaldi") return "resort_vivaldi";
        if (norm.includes("용평") || norm === "yongpyong") return "resort_yongpyong";
        if (norm.includes("휘닉스") || norm === "phoenix") return "resort_phoenix";
        if (norm.includes("하이원") || norm === "high1") return "resort_high1";
        if (norm.includes("웰리힐리") || norm === "wellihilli") return "resort_wellihilli";
        if (norm.includes("지산") || norm === "jisan") return "resort_jisan";
        if (norm.includes("오투") || norm === "o2") return "resort_o2";
        if (norm.includes("엘리시안") || norm === "elysian") return "resort_elysian";
        if (norm.includes("무주") || norm === "muju") return "resort_muju";
        if (norm.includes("알펜시아") || norm === "alpensia") return "resort_alpensia";
        if (norm.includes("오크밸리") || norm === "oakvalley") return "resort_oakvalley";
        if (norm.includes("에덴밸리") || norm === "edenvalley") return "resort_edenvalley";
        return "";
      };

      const resortTopic =
        (typeof data.resortTopic === "string" && data.resortTopic.startsWith("resort_"))
          ? data.resortTopic
          : resolveResortTopic(data.resortName);

      if (!resortTopic) {
        logger.info(`[Base Resort Topic] 유효한 토픽 없음: resortName="${data.resortName || ""}"`);
        return;
      }

      const topicMessage = {
        topic: resortTopic,
        notification: {
          title: title,
          body: body,
        },
        // clickAction은 넣지 않음: 앱에 같은 이름의 intent-filter가 없으면 알림을 눌러도 앱이 열리지 않음
        android: {
          priority: "high",
          notification: {
            channelId: "eatsleepride_high_channel",
            sound: "default",
            defaultSound: true,
            defaultVibrateTimings: true,
            notificationCount: 1,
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
          type: "base_resort_post",
          resortName: String(data.resortName || ""),
          resortTopic: String(resortTopic),
          senderUid: String(senderUid),
          title: String(title),
          body: String(body),
          click_action: "FLUTTER_NOTIFICATION_CLICK",
        },
      };

      try {
        const messageId = await admin.messaging().send(topicMessage);
        logger.info(`[Base Resort Topic] 토픽 발송 성공: topic="${resortTopic}", messageId=${messageId} (Firestore users 읽기 0건)`);
      } catch (err) {
        logger.error(`[Base Resort Topic Error] 토픽 발송 실패: topic="${resortTopic}"`, err);
      }
      return;
    }

    // 🚪 승인제 글에는 바로 참여가 없음. 구버전 앱은 참여가 서버에서 막혀도 '참가했습니다' 알림을 보내므로 걸러냄
    if (type === "ride_join" && postId) {
      const g = (await db.collection("gatherings").doc(postId).get()).data() || {};
      if ((g.requiresApproval ?? g.isNewbiePost ?? false) === true) {
        logger.info(`[Push Trigger] 승인제 글의 참가 알림 생략: postId="${postId}"`);
        return;
      }
    }

    // 수신자 UID 목록이 비어있는 경우 (1) postId가 있으면 gatherings 문서에서 참가자/방장 UID 직접 조회
    if (type !== "base_resort_post" && targetUids.length === 0 && postId) {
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
    if (type !== "base_resort_post" && targetUids.length === 0) {
      const targetParticipants = Array.isArray(data.targetParticipants)
        ? data.targetParticipants
        : data.targetAuthor
        ? [data.targetAuthor]
        : [];

      for (const nick of targetParticipants) {
        if (!nick) continue;
        const userQuery = await db.collection("users").where("nickname", "==", nick).get();
        // 닉네임이 겹치면 누구에게 온 알림인지 알 수 없으므로 보내지 않음
        if (userQuery.size !== 1) continue;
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
        if ((type === "chat_message" || type === "free_comment") && userData?.chatNotification === false) {
          logger.info(`[Push Skip] 채팅/댓글 알림 OFF 유저 제외: uid=${uid}, type=${type}`);
          continue;
        }
        if (
          type !== "chat_message" &&
          type !== "free_comment" &&
          type !== "event" &&
          type !== "base_resort_post" &&
          type !== "operator_inquiry" &&
          type !== "operator_report" &&
          userData?.matchNotification === false
        ) {
          logger.info(`[Push Skip] 매칭·뉴비존 알림 OFF 유저 제외: uid=${uid}, type=${type}`);
          continue;
        }
        const fcmToken = userData?.fcmToken;
        if (fcmToken && typeof fcmToken === "string" && fcmToken.length > 10) {
          // 📴 같은 기기에서 다른 계정으로 다시 로그인했으면 이전 계정으로는 보내지 않음
          const sameDevice = await db.collection("users").where("fcmToken", "==", fcmToken).limit(10).get();
          if (!isLatestTokenOwner(uid, sameDevice.docs)) {
            logger.info(`[Push Skip] 다른 계정으로 바뀐 기기 제외: uid=${uid}`);
            continue;
          }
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
      // 💬 같은 대화방 알림은 한 묶음으로 정리
      const response = await admin.messaging().sendEachForMulticast(groupChatPush(message, { type, postId }));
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
              { fcmToken: FieldValue.delete() },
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

/**
 * ⛷️ 실시간 슬로프·웹캠 수집 깨우기 (30분 간격)
 * GitHub Actions 자체 예약(schedule)은 부하 시 지연·누락이 잦아, Cloud Scheduler가 정해진 시각에
 * GitHub 워크플로(update-slope-status.yml)를 workflow_dispatch로 직접 실행시킵니다.
 * - 토큰: Firebase 비밀값 GITHUB_DISPATCH_TOKEN (이 저장소 Actions 쓰기 권한만 가진 fine-grained PAT)
 * - 스키 시즌(11~3월)에만 동작, 이미 실행 중이거나 대기 중인 수집이 있으면 건너뜀
 */
const { onSchedule } = require("firebase-functions/v2/scheduler");
const { defineSecret, defineString } = require("firebase-functions/params");

const GITHUB_DISPATCH_TOKEN = defineSecret("GITHUB_DISPATCH_TOKEN");
const SLOPE_WORKFLOW_API =
  "https://api.github.com/repos/tlskals/eatSleepRide/actions/workflows/update-slope-status.yml";

exports.triggerSlopeStatusUpdate = onSchedule(
  {
    schedule: "7,37 * * * *",
    timeZone: "Asia/Seoul",
    region: "asia-northeast3",
    secrets: [GITHUB_DISPATCH_TOKEN],
    retryCount: 1,
    timeoutSeconds: 60,
    memory: "256MiB",
  },
  async () => {
    const month = new Date().getMonth() + 1;
    if (![11, 12, 1, 2, 3].includes(month)) {
      logger.info("[SlopeTrigger] 스키 시즌이 아니라 건너뜀");
      return;
    }

    const headers = {
      Authorization: `Bearer ${GITHUB_DISPATCH_TOKEN.value().trim()}`,
      Accept: "application/vnd.github+json",
      "X-GitHub-Api-Version": "2022-11-28",
      "User-Agent": "eatsleepride-slope-trigger",
    };

    // 이미 대기·실행 중인 수집이 있으면 중복 실행하지 않음
    for (const status of ["queued", "in_progress"]) {
      const res = await fetch(`${SLOPE_WORKFLOW_API}/runs?status=${status}&per_page=1`, { headers });
      if (res.ok) {
        const body = await res.json();
        if ((body.total_count || 0) > 0) {
          logger.info(`[SlopeTrigger] 수집이 이미 ${status} 상태라 건너뜀`);
          return;
        }
      }
    }

    const res = await fetch(`${SLOPE_WORKFLOW_API}/dispatches`, {
      method: "POST",
      headers: { ...headers, "Content-Type": "application/json" },
      body: JSON.stringify({ ref: "main" }),
    });
    if (res.status !== 204) {
      const text = await res.text();
      throw new Error(`[SlopeTrigger] GitHub 실행 요청 실패 ${res.status}: ${text.slice(0, 300)}`);
    }
    logger.info("[SlopeTrigger] GitHub 슬로프 수집 실행 요청 완료");
  }
);

/**
 * 🔐 카카오 로그인 → Firebase 인증 연결
 * 앱이 받은 카카오 액세스 토큰을 카카오 서버에서 직접 검증한 뒤,
 * 기존 회원 ID와 같은 uid(kakao_{카카오 회원번호})로 Firebase 커스텀 토큰을 발급합니다.
 * → 카카오 사용자도 Firestore 보안 규칙에서 request.auth.uid로 본인 확인이 가능해짐
 * - KAKAO_APP_ID(카카오 개발자 콘솔의 숫자 앱 ID)를 설정하면 다른 앱에서 발급된 토큰은 거부
 */
const { onRequest } = require("firebase-functions/v2/https");


const KAKAO_APP_ID = defineString("KAKAO_APP_ID", { default: "" });

exports.kakaoAuth = onRequest(
  {
    region: "asia-northeast3",
    serviceAccount: "239117471945-compute@developer.gserviceaccount.com",
    timeoutSeconds: 20,
    memory: "256MiB",
    maxInstances: 10,
  },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({ error: "method_not_allowed" });
      return;
    }
    const accessToken = (req.body && typeof req.body.accessToken === "string") ? req.body.accessToken.trim() : "";
    if (!accessToken || accessToken.length > 4096) {
      res.status(400).json({ error: "missing_token" });
      return;
    }
    const kakaoHeaders = { Authorization: `Bearer ${accessToken}` };

    try {
      // 1) 토큰 자체 검증 (만료·위조 시 401) + 우리 앱에서 발급된 토큰인지 확인
      const infoRes = await fetch("https://kapi.kakao.com/v1/user/access_token_info", { headers: kakaoHeaders });
      if (!infoRes.ok) {
        res.status(401).json({ error: "invalid_kakao_token" });
        return;
      }
      const info = await infoRes.json();
      const expectedAppId = KAKAO_APP_ID.value();
      if (expectedAppId && String(info.app_id) !== String(expectedAppId)) {
        logger.warn(`[kakaoAuth] 다른 앱의 토큰 거부: app_id=${info.app_id}`);
        res.status(401).json({ error: "foreign_app_token" });
        return;
      }
      if (!info.id) {
        res.status(401).json({ error: "invalid_kakao_token" });
        return;
      }

      // 2) 기존 회원 ID 체계와 동일한 uid로 커스텀 토큰 발급
      const uid = `kakao_${info.id}`;
      const token = await admin.auth().createCustomToken(uid, { provider: "kakao" });
      res.status(200).json({ token, uid });
    } catch (e) {
      logger.error("[kakaoAuth] 처리 실패", e);
      res.status(500).json({ error: "internal" });
    }
  }
);

/**
 * 🚨 신고 접수 시 피신고자 누적 제재 판정 (기존 앱 로직을 서버로 이전)
 * - 비속어/광고(profanity, ad_spam): 자동 검출 확정 1회 또는 서로 다른 신고자 2명 이상 → 제재 1단계
 * - 노쇼/사기 등(no_show, fraud_other): 서로 다른 신고자 3명 이상 → 제재 1단계
 * - 1차 24시간 / 2차 72시간 / 3차 144시간 / 4차 영구 정지
 * 클라이언트는 users 문서의 제재 필드를 쓸 수 없고(보안 규칙), 이 함수만 기록합니다.
 */

/**
 * 📮 운영자 메일 발송 (FormSubmit). 수신 주소는 functions/.env 의 OPERATOR_EMAIL (앱 코드에는 두지 않음)
 * 에뮬레이터 테스트 시 OPERATOR_MAIL_URL 로 발송 주소를 바꿀 수 있음
 */
const OPERATOR_EMAIL = defineString("OPERATOR_EMAIL", { default: "" });
const REPORT_CONSOLE_URL = "https://console.firebase.google.com/project/eatsleepride-bdd5f/firestore/databases/-default-/data/~2F";

async function sendOperatorMail(subject, fields) {
  const to = OPERATOR_EMAIL.value();
  const url = process.env.OPERATOR_MAIL_URL || (to ? `https://formsubmit.co/ajax/${to}` : "");
  if (!url) {
    logger.warn("[OperatorMail] OPERATOR_EMAIL 미설정 — 메일 생략");
    return false;
  }
  try {
    const resp = await fetch(url, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Accept": "application/json",
        "Origin": "https://formsubmit.co",
        "Referer": "https://formsubmit.co/",
      },
      body: JSON.stringify({ _subject: subject, ...fields, _captcha: "false", _template: "table" }),
      signal: AbortSignal.timeout(15000),
    });
    const text = await resp.text();
    const ok = resp.ok && !/"success"\s*:\s*"?false/.test(text);
    if (!ok) logger.error(`[OperatorMail] 발송 실패 ${resp.status}: ${text.slice(0, 300)}`);
    return ok;
  } catch (e) {
    logger.error("[OperatorMail] 발송 예외", e);
    return false;
  }
}

const OPERATOR_UID = "nvh8H0dTi6cCp4pqoVH6K5PqVnh1"; // 앱의 kOperatorUid · firestore.rules 와 같은 계정

/** 🔔 운영자 폰으로 푸시 (notifications 문서 → sendPushOnNotification 이 발송). 외부 메일 서비스가 멈춰도 알 수 있게 함 */
async function notifyOperator(type, postId, title, body) {
  await db.collection("notifications").add({
    type,
    postId,
    senderUid: "",
    targetUids: [OPERATOR_UID],
    title: title.slice(0, 80),
    body: body.slice(0, 150),
    createdAt: FieldValue.serverTimestamp(),
  }).catch((e) => logger.error("[Operator] 운영자 알림 생성 실패", e));
}

/** 📮 최근 3일 안에 발송 실패한 신고·문의 메일 재발송. 메일 서비스가 아직 멈춰 있으면 첫 실패에서 중단 */
async function retryOperatorMails() {
  let sentCount = 0;
  for (const [col, label] of [["reports", "신고"], ["inquiries", "문의"]]) {
    const snap = await db.collection(col).where("operatorNotified", "==", false).limit(100).get();
    for (const doc of snap.docs) {
      const d = doc.data();
      if (d.status === "done" || Date.now() - doc.createTime.toMillis() > 3 * 24 * 3600 * 1000) continue;
      const sent = await sendOperatorMail(`[같이타요 ${label}·재발송] ${d.title || d.categoryName || d.category || "기타"}`, {
        "종류": d.categoryName || d.category || "",
        "내용": d.content || d.contentSnippet || "-",
        "추가 설명": d.additionalDetails || "-",
        "처리 결과": d.autoResult || "-",
        "보낸유저": `${d.senderNickname || d.reporterNickname || "익명"} (${d.senderUid || d.reporterUid || "-"})`,
        "콘솔에서 보기": `${REPORT_CONSOLE_URL}${col}~2F${doc.id}`,
      });
      if (!sent) return sentCount;
      await doc.ref.update({ operatorNotified: true });
      sentCount++;
    }
  }
  return sentCount;
}

async function applyReportSanction(report) {
    const targetUid = report.targetUid || "";
    const reporterUid = report.reporterUid || "";
    const category = report.category || "";
    if (!targetUid || targetUid === "me" || targetUid === reporterUid || !category) return { note: "대상 사용자 없음(콘텐츠 신고)" };

    // 같은 사람·같은 유형으로 이미 제재된 신고는 다시 세지 않도록, 마지막 제재 이후 신고만 집계
    const userRef = db.collection("users").doc(targetUid);
    const userSnap = await userRef.get();
    if (!userSnap.exists) return { note: "대상 사용자 문서 없음(탈퇴 등)" };
    const user = userSnap.data() || {};
    const lastSanctionedAt = user.lastSanctionedAt && user.lastSanctionedAt.toDate ? user.lastSanctionedAt.toDate() : null;

    const pastSnap = await db.collection("reports")
      .where("targetUid", "==", targetUid)
      .where("category", "==", category)
      .get();
    const reporters = new Set();
    let anyVerified = false;
    pastSnap.docs.forEach((d) => {
      const r = d.data();
      const createdAt = r.createdAt && r.createdAt.toDate ? r.createdAt.toDate() : null;
      if (lastSanctionedAt && createdAt && createdAt <= lastSanctionedAt) return;
      if (r.reporterUid) reporters.add(r.reporterUid);
      if (r.isVerified === true) anyVerified = true;
    });

    let trigger = false;
    if (category === "profanity" || category === "ad_spam") {
      trigger = anyVerified || reporters.size >= 2;
    } else if (category === "no_show" || category === "fraud_other") {
      trigger = reporters.size >= 3;
    }
    if (!trigger) return { reporters: reporters.size, note: "자동 제재 기준 미달" };

    const count = (typeof user.sanctionCount === "number" ? user.sanctionCount : 0) + 1;
    const hours = count === 1 ? 24 : count === 2 ? 72 : count === 3 ? 144 : null;
    const until = hours ? Timestamp.fromMillis(Date.now() + hours * 3600 * 1000) : null;
    const categoryName = report.categoryName || category;

    await userRef.update({
      sanctionCount: count,
      sanctionUntil: until,
      isPermanentlyBanned: hours === null,
      sanctionReason: `${categoryName} (${count}차 제재)`,
      lastSanctionedAt: FieldValue.serverTimestamp(),
    });
    logger.info(`[onReportCreated] ${targetUid} 제재 ${count}차 적용 (${category}, 신고자 ${reporters.size}명)`);
    return { reporters: reporters.size, note: `자동 제재 ${count}차 적용 (${hours ? hours + "시간" : "영구 정지"})` };
}

exports.onReportCreated = functions
  .region("asia-northeast3")
  .runWith({
    serviceAccount: "239117471945-compute@developer.gserviceaccount.com",
  })
  .firestore.document("reports/{reportId}")
  .onCreate(async (snap, context) => {
    const report = snap.data() || {};
    let result;
    try {
      result = await applyReportSanction(report);
    } catch (e) {
      logger.error("[onReportCreated] 제재 처리 실패", e);
      result = { note: "자동 제재 처리 중 오류 — 직접 확인 필요" };
    }

    // 📮 모든 신고를 운영자에게 메일로 알림 (24시간 내 검토 약속 이행용)
    const reportId = context.params.reportId;
    // postId를 비워 두면 알림을 눌렀을 때 앱만 열림 (신고 상세는 콘솔에서 확인)
    await notifyOperator(
      "operator_report",
      "",
      `새 신고: ${report.categoryName || report.category || "기타"} · ${report.targetNickname || "콘텐츠"}`,
      result.note || report.contentSnippet || "Firebase 콘솔에서 확인해 주세요."
    );
    const sent = await sendOperatorMail(
      `[같이타요 신고] ${report.categoryName || report.category || "기타"} · ${report.targetNickname || "콘텐츠"}`,
      {
        "신고 유형": report.categoryName || report.category || "",
        "처리 결과": result.note || "",
        "누적 신고자(같은 유형)": result.reporters != null ? `${result.reporters}명` : "-",
        "자동 검출": report.isVerified ? `예 — ${report.verificationNote || ""}` : "아니오",
        "신고 대상": `${report.targetNickname || "-"} (${report.targetUid || "-"})`,
        "대상 종류/ID": `${report.targetType || "-"} / ${report.targetId || "-"}`,
        "문제 내용": report.contentSnippet || "-",
        "추가 설명": report.additionalDetails || "-",
        "신고자": `${report.reporterNickname || "-"} (${report.reporterUid || "-"})`,
        "콘솔에서 보기": `${REPORT_CONSOLE_URL}reports~2F${reportId}`,
      }
    );
    await snap.ref.update({ operatorNotified: sent, autoResult: result.note || "" }).catch(() => {});
  });

/**
 * 🗑️ 회원탈퇴: 사용자의 모든 개인 데이터·파일·계정을 서버에서 일괄 삭제
 * (App Store 가이드라인 5.1.1(v), 개인정보보호법 파기 의무)
 * 요청: POST, Authorization: Bearer {Firebase ID 토큰} — 토큰의 uid 본인 데이터만 삭제
 *
 * 삭제 범위
 *  - users/{uid} 프로필, user_match_status, 랜덤 매칭 대기열
 *  - 내가 만든 모집글(대화·신청서·첨부 미디어 포함 전체), 남의 모집글 참여 기록에서 나를 제거
 *  - 내가 보낸 대화 메시지와 첨부 미디어, 내 뉴비존 신청서
 *  - 자유게시판 글(댓글 포함)·사진, 댓글(답글 구조 유지를 위해 '탈퇴한 라이더'의 삭제된 댓글로 비움), 좋아요
 *  - 설질 후기·사진, 실시간 설질 한줄평, 내가 보내거나 받은 알림
 *  - Firebase 인증 계정
 * 보존: 제재·신고를 받은 회원은 재가입 확인용 기록(sanction_keep)을 1년 보관
 *       신고 기록(reports)은 운영·분쟁 대응 목적으로 남기되 신고자 닉네임은 지움
 */
async function deleteInChunks(docs, onDoc) {
  for (let i = 0; i < docs.length; i += 400) {
    const batch = db.batch();
    docs.slice(i, i + 400).forEach((d) => onDoc(batch, d));
    await batch.commit();
  }
}

function storagePathFromUrl(url) {
  try {
    const m = /\/o\/([^?]+)/.exec(url || "");
    return m ? decodeURIComponent(m[1]) : null;
  } catch (_) {
    return null;
  }
}

/** 로그인 계정 정보. 이미 삭제된 계정이면 null */
async function getAuthUser(uid) {
  return admin.auth().getUser(uid).catch((e) => {
    if (e.code === "auth/user-not-found") return null;
    throw e;
  });
}

async function deleteUserData(uid) {
  const bucket = admin.storage().bucket();
  const userSnap = await db.collection("users").doc(uid).get();
  const nickname = userSnap.exists ? (userSnap.data().nickname || "") : "";
  const mediaPaths = new Set();
  const summary = {};

  // 0) 제재·신고를 받은 회원만: 다시 가입했을 때 이어갈 최소 기록 (탈퇴로 제재를 피하지 못하게)
  summary.sanctionKept = await sanctionKeep.saveOnWithdrawal(uid, userSnap.data(), await getAuthUser(uid));

  // 1) 내가 만든 모집글: 함께 있던 사람이 있으면 이름을 지우고 24시간 뒤 삭제, 아니면 바로 통째로 삭제
  const myPosts = await db.collection("gatherings").where("authorUid", "==", uid).get();
  summary.closedRooms = 0;
  for (const doc of myPosts.docs) {
    if (await rideCounts.closeRoomForWithdrawal(uid, doc)) {
      await bucket.deleteFiles({ prefix: `chat_media/${doc.id}/${uid}_` }).catch(() => {});
      summary.closedRooms++;
      continue;
    }
    await db.recursiveDelete(doc.ref);
    await bucket.deleteFiles({ prefix: `chat_media/${doc.id}/` }).catch(() => {});
  }
  summary.gatherings = myPosts.size;

  // 2) 남의 모집글 참여 기록에서 나 제거 (이름 목록은 같은 위치의 항목을 함께 제거)
  const joined = await db.collection("gatherings").where("participantUids", "array-contains", uid).get();
  for (const doc of joined.docs) {
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(doc.ref);
      if (!snap.exists) return;
      const data = snap.data();
      const uids = Array.isArray(data.participantUids) ? [...data.participantUids] : [];
      const names = Array.isArray(data.participantNames) ? [...data.participantNames] : [];
      const idx = uids.indexOf(uid);
      if (idx === -1) return;
      uids.splice(idx, 1);
      if (idx < names.length) names.splice(idx, 1);
      tx.update(doc.ref, {
        participantUids: uids,
        participantNames: names,
        currentMembers: Math.max(names.length, uids.length),
        hasMemberLeft: true,
      });
    });
  }
  summary.leftGatherings = joined.size;

  // 3) 내가 보낸 대화 메시지 (첨부 미디어 경로 수집 후 삭제)
  const myMessages = await db.collectionGroup("messages").where("senderUid", "==", uid).get();
  myMessages.docs.forEach((d) => {
    const p = storagePathFromUrl(d.data().mediaUrl);
    if (p) mediaPaths.add(p);
  });
  await deleteInChunks(myMessages.docs, (b, d) => b.delete(d.ref));
  summary.messages = myMessages.size;

  // 4) 내 뉴비존 신청서
  const myApps = await db.collectionGroup("applications").where("applicantUid", "==", uid).get();
  await deleteInChunks(myApps.docs, (b, d) => b.delete(d.ref));
  summary.applications = myApps.size;

  // 5) 자유게시판 글(댓글 포함)
  const myFreePosts = await db.collection("free_posts").where("authorUid", "==", uid).get();
  for (const doc of myFreePosts.docs) await db.recursiveDelete(doc.ref);
  summary.freePosts = myFreePosts.size;

  // 6) 남의 글에 단 댓글: 답글 구조가 깨지지 않도록 내용과 작성자 정보만 비움
  const myComments = await db.collectionGroup("comments").where("authorUid", "==", uid).get();
  await deleteInChunks(myComments.docs, (b, d) => b.update(d.ref, {
    content: "",
    isDeleted: true,
    authorUid: "",
    authorName: "탈퇴한 라이더",
    isAnonymous: true,
  }));
  summary.comments = myComments.size;

  // 7) 자유게시판 좋아요 취소
  const liked = await db.collection("free_posts").where("likedUserIds", "array-contains", uid).get();
  for (const doc of liked.docs) {
    await db.runTransaction(async (tx) => {
      const snap = await tx.get(doc.ref);
      if (!snap.exists) return;
      const ids = (snap.data().likedUserIds || []).filter((x) => x !== uid);
      tx.update(doc.ref, { likedUserIds: ids, likeCount: ids.length });
    });
  }

  // 8) 설질 후기 · 실시간 한줄평
  const myReviews = await db.collection("reviews").where("authorUid", "==", uid).get();
  await deleteInChunks(myReviews.docs, (b, d) => b.delete(d.ref));
  const mySnow = await db.collection("live_snow_comments").where("authorUid", "==", uid).get();
  await deleteInChunks(mySnow.docs, (b, d) => b.delete(d.ref));
  summary.reviews = myReviews.size;
  summary.snowComments = mySnow.size;
  if (nickname) {
    const snowLiked = await db.collection("live_snow_comments").where("likedUserNames", "array-contains", nickname).get();
    await deleteInChunks(snowLiked.docs, (b, d) => b.update(d.ref, {
      likedUserNames: FieldValue.arrayRemove(nickname),
      likes: FieldValue.increment(-1),
    }));
  }

  // 9) 알림 (내가 보낸 것 + 나에게 온 것)
  const sentNoti = await db.collection("notifications").where("senderUid", "==", uid).get();
  const recvNoti = await db.collection("notifications").where("targetUids", "array-contains", uid).get();
  const notiRefs = new Map();
  [...sentNoti.docs, ...recvNoti.docs].forEach((d) => notiRefs.set(d.id, d));
  await deleteInChunks([...notiRefs.values()], (b, d) => b.delete(d.ref));
  summary.notifications = notiRefs.size;

  // 10) 랜덤 매칭 대기열 · 상태
  const queueDocs = await db.collectionGroup("riders").where("uid", "==", uid).get();
  await deleteInChunks(queueDocs.docs, (b, d) => b.delete(d.ref));
  await db.collection("user_match_status").doc(uid).delete().catch(() => {});
  const applyEvents = await db.collection("match_applications").listDocuments();
  for (const ev of applyEvents) await db.recursiveDelete(ev.collection("users").doc(uid)).catch(() => {});

  // 11) 신고 기록은 보존하되 내 닉네임은 지움 (운영·분쟁 대응)
  const myReports = await db.collection("reports").where("reporterUid", "==", uid).get();
  await deleteInChunks(myReports.docs, (b, d) => b.update(d.ref, { reporterNickname: "탈퇴한 라이더" }));

  // 12) 업로드 파일
  await bucket.deleteFiles({ prefix: `review_photos/${uid}/` }).catch(() => {});
  await bucket.deleteFiles({ prefix: `free_board_photos/${uid}/` }).catch(() => {});
  await bucket.deleteFiles({ prefix: `profile_photos/${uid}/` }).catch(() => {});
  for (const p of mediaPaths) {
    await bucket.file(p).delete().catch(() => {});
  }
  summary.mediaFiles = mediaPaths.size;

  // 13) 프로필 문서(하위 컬렉션 포함) → 인증 계정
  await db.collection("public_profiles").doc(uid).delete();
  await rideCounts.deleteRideRecords(uid);
  await db.recursiveDelete(db.collection("users").doc(uid));
  await admin.auth().deleteUser(uid).catch((e) => {
    if (e.code !== "auth/user-not-found") throw e;
  });
  return summary;
}

/** ⚖️ 새 회원 가입: 탈퇴 전에 받은 제재·신고가 있으면 이어감 */
exports.onUserCreated = functions
  .region("asia-northeast3")
  .runWith({ serviceAccount: "239117471945-compute@developer.gserviceaccount.com", failurePolicy: true })
  .firestore.document("users/{uid}")
  .onCreate(async (snap, context) => {
    // 오래 실패한 이벤트는 재시도를 멈춤
    if (Date.now() - Date.parse(context.timestamp) > 60 * 60 * 1000) return;
    if (!(await snap.ref.get()).exists) return; // 그사이 다시 탈퇴함
    const uid = context.params.uid;
    const restored = await sanctionKeep.restoreOnSignup(uid, await getAuthUser(uid));
    if (restored) logger.info(`[onUserCreated] ${uid} 탈퇴 전 제재·신고 이어감 (제재 ${restored.sanctionCount || 0}회)`);
  });

/** 🪪 닉네임이 바뀌면 참여 중인 대화방의 이름도 맞춤 */
exports.onNicknameChanged = functions
  .region("asia-northeast3")
  .runWith({ serviceAccount: "239117471945-compute@developer.gserviceaccount.com", failurePolicy: true })
  .firestore.document("users/{uid}")
  .onUpdate(async (change, context) => {
    if (change.before.data().nickname === change.after.data().nickname) return;
    if (Date.now() - Date.parse(context.timestamp) > 60 * 60 * 1000) return;
    const done = await nicknameSyncLib.create({ db: admin.firestore() }).syncNickname(context.params.uid);
    logger.info(`[onNicknameChanged] ${context.params.uid} 대화방 ${done.rooms}개, 신청서 ${done.applications}개`);
  });

exports.deleteAccount = onRequest(
  {
    region: "asia-northeast3",
    serviceAccount: "239117471945-compute@developer.gserviceaccount.com",
    timeoutSeconds: 300,
    memory: "512MiB",
    maxInstances: 5,
  },
  async (req, res) => {
    if (req.method !== "POST") {
      res.status(405).json({ error: "method_not_allowed" });
      return;
    }
    const header = req.get("Authorization") || "";
    const idToken = header.startsWith("Bearer ") ? header.slice(7).trim() : "";
    if (!idToken) {
      res.status(401).json({ error: "missing_token" });
      return;
    }
    let uid;
    try {
      // 최근 로그인 세션만 허용 (토큰 해지 여부까지 확인)
      const decoded = await admin.auth().verifyIdToken(idToken, true);
      uid = decoded.uid;
    } catch (e) {
      res.status(401).json({ error: "invalid_token" });
      return;
    }
    try {
      const summary = await deleteUserData(uid);
      logger.info(`[deleteAccount] ${uid} 탈퇴 처리 완료`, summary);
      res.status(200).json({ ok: true, summary });
    } catch (e) {
      logger.error(`[deleteAccount] ${uid} 탈퇴 처리 실패`, e);
      res.status(500).json({ error: "internal" });
    }
  }
);

/**
 * 📨 1:1 문의 → 운영자 메일 (예전 앱은 앱에서 직접 메일을 보내므로 mailVia == "server" 인 문의만 발송)
 */
exports.onInquiryCreated = functions
  .region("asia-northeast3")
  .runWith({ serviceAccount: "239117471945-compute@developer.gserviceaccount.com" })
  .firestore.document("inquiries/{inquiryId}")
  .onCreate(async (snap, context) => {
    const q = snap.data() || {};
    await notifyOperator(
      "operator_inquiry",
      context.params.inquiryId,
      `새 문의: [${q.category || "기타"}] ${q.title || ""}`,
      `${q.senderNickname || "익명"}: ${q.content || ""}`
    );
    if (q.mailVia !== "server") return;
    const sent = await sendOperatorMail(`[같이타요 문의] [${q.category || "기타"}] ${q.title || ""}`, {
      "카테고리": q.category || "",
      "제목": q.title || "",
      "내용": q.content || "",
      "회신받을이메일": q.replyEmail || "미기재",
      "보낸유저": `${q.senderNickname || "익명"} (${q.senderUid || "-"})`,
      "앱 버전": q.appVersion || "-",
      "콘솔에서 보기": `${REPORT_CONSOLE_URL}inquiries~2F${context.params.inquiryId}`,
    });
    await snap.ref.update({ operatorNotified: sent }).catch(() => {});
  });

/**
 * 🧹 매일 새벽 오래된 데이터 정리 (저장 비용·읽기 비용 절감)
 *  - 모집글: 작성 30일 지난 글(대화·신청서·대화방 사진/영상 포함). 앱은 최근 10일 글만 보여주므로 화면 영향 없음
 *  - 알림: 30일 지난 알림 (앱은 최근 2분 알림만 실시간 수신)
 */
const CLEANUP_DAYS = 30;

async function cleanupOldData() {
  const cutoff = Timestamp.fromMillis(Date.now() - CLEANUP_DAYS * 24 * 3600 * 1000);
  const bucket = admin.storage().bucket();
  const summary = { gatherings: 0, notifications: 0 };
  summary.expiredSanctionKeep = await sanctionKeep.deleteExpired();

  for (;;) {
    const snap = await db.collection("gatherings").where("createdAt", "<", cutoff).limit(100).get();
    if (snap.empty) break;
    for (const doc of snap.docs) {
      await db.recursiveDelete(doc.ref);
      await bucket.deleteFiles({ prefix: `chat_media/${doc.id}/` }).catch(() => {});
      summary.gatherings++;
    }
    if (summary.gatherings >= 2000) break; // 한 번 실행에 너무 오래 걸리지 않도록
  }

  // 🕯️ 방장이 종료한 모집글: 24시간 열람 유예가 지나면 대화방째 삭제
  const closedCutoff = Timestamp.fromMillis(Date.now() - 24 * 3600 * 1000);
  summary.closedGatherings = 0;
  for (;;) {
    const snap = await db.collection("gatherings").where("closedAt", "<", closedCutoff).limit(100).get();
    if (snap.empty) break;
    for (const doc of snap.docs) {
      await db.recursiveDelete(doc.ref);
      await bucket.deleteFiles({ prefix: `chat_media/${doc.id}/` }).catch(() => {});
      summary.closedGatherings++;
    }
    if (summary.closedGatherings >= 2000) break;
  }

  for (;;) {
    const snap = await db.collection("notifications").where("createdAt", "<", cutoff).limit(400).get();
    if (snap.empty) break;
    const batch = db.batch();
    snap.docs.forEach((d) => batch.delete(d.ref));
    await batch.commit();
    summary.notifications += snap.size;
    if (summary.notifications >= 20000) break;
  }
  return summary;
}

exports.cleanupOldData = onSchedule(
  {
    schedule: "30 4 * * *",
    timeZone: "Asia/Seoul",
    region: "asia-northeast3",
    serviceAccount: "239117471945-compute@developer.gserviceaccount.com",
    timeoutSeconds: 540,
    memory: "512MiB",
  },
  async () => {
    const summary = await cleanupOldData();
    logger.info("[cleanupOldData] 오래된 데이터 정리 완료", summary);
    const resent = await retryOperatorMails();
    if (resent) logger.info(`[OperatorMail] 실패했던 메일 ${resent}건 재발송`);
  }
);
if (process.env.FUNCTIONS_EMULATOR === "true") {
  exports.cleanupOldDataForTest = onRequest({ region: "asia-northeast3" }, async (req, res) => {
    res.json(await cleanupOldData());
  });
}

/** 🤝 매일 03:30 전날까지 탄 방의 동행 횟수 집계 (기준은 ride_counts.js) — 04:30 방 정리보다 먼저 */
exports.countRides = onSchedule(
  {
    schedule: "30 3 * * *",
    timeZone: "Asia/Seoul",
    region: "asia-northeast3",
    serviceAccount: "239117471945-compute@developer.gserviceaccount.com",
    timeoutSeconds: 540,
    memory: "256MiB",
    maxInstances: 1,
  },
  async () => {
    const summary = await rideCounts.countFinishedRides();
    logger.info("[countRides] 동행 횟수 집계 완료", summary);
  }
);

/**
 * 🌙 매일 03:00 랜덤 매칭 대기열 일괄 정리 (모든 스키장 — 리조트 목록을 코드에 고정하지 않음)
 * 예전에는 앱이 3개 스키장만 지웠으나, 서버가 전체 대기열(riders)을 정리
 */
async function flushMatchQueues() {
  let total = 0;
  for (;;) {
    const snap = await db.collectionGroup("riders").limit(400).get();
    const docs = snap.docs.filter((d) => d.ref.parent.parent && d.ref.parent.parent.parent.id === "random_match_queues");
    if (docs.length === 0) break;
    const batch = db.batch();
    docs.forEach((d) => batch.delete(d.ref));
    await batch.commit();
    total += docs.length;
    if (snap.size < 400) break;
  }
  return total;
}

exports.flushMatchQueues = onSchedule(
  {
    schedule: "0 3 * * *",
    timeZone: "Asia/Seoul",
    region: "asia-northeast3",
    serviceAccount: "239117471945-compute@developer.gserviceaccount.com",
    memory: "256MiB",
  },
  async () => {
    const total = await flushMatchQueues();
    logger.info(`[flushMatchQueues] 03:00 랜덤 매칭 대기열 ${total}건 정리`);
  }
);
if (process.env.FUNCTIONS_EMULATOR === "true") {
  exports.flushMatchQueuesForTest = onRequest({ region: "asia-northeast3" }, async (req, res) => {
    res.json({ total: await flushMatchQueues() });
  });
}

/**
 * 🎉 신청형 이벤트 매칭: 매일 21:00, 23:00(재매칭)에 깨어나 설정된 회차일 때만 한 번에 매칭 (match_apply.js)
 */
const matchApplyLib = require("./match_apply");
const matchApply = matchApplyLib.create({ db, FieldValue, Timestamp, logger });

exports.runMatchApply = onSchedule(
  {
    schedule: "0 20-23 * * *", // 상시 매칭 8시·10시, 새해 이벤트 9시·11시 (회차가 아니면 아무것도 하지 않음)
    timeZone: "Asia/Seoul",
    region: "asia-northeast3",
    serviceAccount: "239117471945-compute@developer.gserviceaccount.com",
    timeoutSeconds: 540,
    memory: "512MiB",
    retryCount: 3,
    maxInstances: 1,
  },
  async () => {
    const now = Date.now();
    // 기간 이벤트와 상시 매칭을 차례로 실행. 하나가 실패해도 나머지는 진행하고, 끝나면 재시도하도록 오류를 알림
    // (이미 끝난 회차는 재시도 때 건너뜀)
    const failed = [];
    for (const load of [() => matchApply.loadEvent(), () => matchApplyLib.dailyEvent(now)]) {
      try {
        const event = await load();
        const round = event ? matchApplyLib.dueRound(event, now) : -1;
        if (round >= 0) await matchApply.runRound(event, round);
      } catch (e) {
        logger.error("[matchApply] 회차 실패", e);
        failed.push(e);
      }
    }
    if (failed.length) throw failed[0];
  }
);

// 신청·취소 때 공개용 인원 수 갱신 (수정은 인원이 그대로라 건너뜀)
exports.onMatchApplyWritten = functions
  .region("asia-northeast3")
  .runWith({ serviceAccount: "239117471945-compute@developer.gserviceaccount.com" })
  .firestore.document("match_applications/{eventId}/users/{uid}")
  .onWrite(async (change, context) => {
    if (change.before.exists === change.after.exists) return;
    await matchApply.updateCount(context.params.eventId);
  });

/**
 * 🆕 30분마다 두 스토어에 나온 버전을 확인해 새 버전 안내를 자동으로 켬 (store_version.js)
 */
const storeVersion = require("./store_version");

exports.checkStoreVersions = onSchedule(
  {
    schedule: "every 30 minutes",
    timeZone: "Asia/Seoul",
    region: "asia-northeast3",
    serviceAccount: "239117471945-compute@developer.gserviceaccount.com",
    timeoutSeconds: 60,
    memory: "256MiB",
    maxInstances: 1,
  },
  async () => {
    await storeVersion.checkStores({ db, FieldValue, logger });
  }
);
