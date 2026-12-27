/**
 * 🆕 스토어 출시 감지: 앱스토어·플레이스토어에 새 버전이 실제로 나오면
 * app_config/app_update 의 ios_latest / android_latest 를 올려 앱의 새 버전 안내를 켬.
 *  - 올리기만 하고 내리지 않음. 못 읽거나 이상한 값이면 그대로 둠
 *  - ios_min / android_min(필수 업데이트)과 message 는 건드리지 않음
 */
const IOS_URL = "https://itunes.apple.com/lookup?id=6808945020&country=kr";
const PLAY_URL = "https://play.google.com/store/apps/details?id=com.tlskals.eatsleepride&hl=ko&gl=KR";

const parts = (v) => (/^\d{1,3}\.\d{1,3}\.\d{1,3}$/.test(String(v || "").trim()) ? String(v).trim().split(".").map(Number) : null);

/** 저장된 값(current)을 스토어 값(found)으로 올려도 되는지 */
function shouldRaise(current, found) {
  const f = parts(found);
  if (!f) return false;
  if (!String(current || "").trim()) return true;
  const c = parts(current);
  if (!c || f[0] > c[0] + 1) return false; // 엉뚱한 숫자를 읽은 경우 방지
  const i = [0, 1, 2].find((n) => f[n] !== c[n]);
  return i !== undefined && f[i] > c[i];
}

function parseIos(text) {
  const v = JSON.parse(text).results?.[0]?.version;
  return parts(v) ? v : null;
}

/** 공식 조회 방법이 없어 스토어 페이지에서 읽음. 후보가 하나로 정해질 때만 사용 */
function parsePlay(html) {
  const found = new Set([...html.matchAll(/\[\[\["(\d+\.\d+\.\d+)"\]\]/g)].map((m) => m[1]));
  return found.size === 1 ? [...found][0] : null;
}

async function read(url, parse) {
  const res = await fetch(url, { signal: AbortSignal.timeout(20000) });
  if (!res.ok) throw new Error(`HTTP ${res.status}`);
  const v = parse(await res.text());
  if (!v) throw new Error("version not found");
  return v;
}

async function checkStores({ db, FieldValue, logger, readStore = read }) {
  const ref = db.collection("app_config").doc("app_update");
  const stores = [["ios_latest", IOS_URL, parseIos], ["android_latest", PLAY_URL, parsePlay]];
  const found = await Promise.all(stores.map(async ([key, url, parse]) => {
    try {
      return [key, await readStore(url, parse)];
    } catch (e) {
      logger.warn(`[스토어 버전] ${key} 확인 실패: ${e.message}`);
      return [key, null];
    }
  }));
  return db.runTransaction(async (tx) => {
    const now = (await tx.get(ref)).data() || {};
    const raise = Object.fromEntries(found.filter(([key, v]) => v && shouldRaise(now[key], v)));
    if (Object.keys(raise).length) {
      tx.set(ref, { ...raise, updatedAt: FieldValue.serverTimestamp() }, { merge: true });
      logger.info(`[스토어 버전] 새 버전 안내 올림: ${JSON.stringify(raise)}`);
    }
    return raise;
  });
}

module.exports = { shouldRaise, parseIos, parsePlay, read, checkStores, IOS_URL, PLAY_URL };
