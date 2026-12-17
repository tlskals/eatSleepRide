#!/usr/bin/env python3
"""
같이타요 (EatSleepRide) — 전국 스키장 공식 실시간 웹캠 메타데이터 수집기
- 각 스키장 공식 홈페이지의 공개 웹캠 스트림(HLS .m3u8 / YouTube Live) 정보를 수집해
  docs/live_webcams.json 정적 파일로 생성합니다 (Firestore 읽기 0건 / $0).
- Python 3 표준 라이브러리만 사용합니다.
"""

from __future__ import annotations

import concurrent.futures
import datetime
import html as html_lib
import json
import re
import ssl
import sys
import urllib.request
from pathlib import Path

KST = datetime.timezone(datetime.timedelta(hours=9))
USER_AGENT = "EatSleepRide-WebcamBot/1.0 (+https://github.com/tlskals/eatSleepRide)"
TIMEOUT_SEC = 10


def _make_ssl_ctx() -> ssl.SSLContext:
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    return ctx


SSL_CTX = _make_ssl_ctx()


def fetch_text(url: str, headers: dict[str, str] | None = None) -> str:
    h = {"User-Agent": USER_AGENT, "Accept": "application/json, text/html, */*;q=0.8"}
    if headers:
        h.update(headers)
    req = urllib.request.Request(url, headers=h)
    with urllib.request.urlopen(req, timeout=TIMEOUT_SEC, context=SSL_CTX) as resp:
        raw = resp.read()
    for enc in ("utf-8", "euc-kr", "cp949"):
        try:
            return raw.decode(enc)
        except Exception:
            continue
    return raw.decode("utf-8", errors="ignore")


def strip_tags(s: str) -> str:
    return re.sub(r"\s+", " ", html_lib.unescape(re.sub(r"<[^>]+>", " ", s))).strip()


# ---------------------------------------------------------------------------
# 1. 모나용평 (yongpyong) — 공식 HTTPS HLS
# ---------------------------------------------------------------------------
def collect_yongpyong() -> list[dict]:
    url = "https://www.yongpyong.co.kr/kor/guide/realTimeNews/ypResortWebcam.do"
    html = fetch_text(url)
    cams = []
    seen = set()
    for m in re.finditer(
        r"hi_view\(['\"](https?://[^'\"]+\.m3u8[^'\"]*)['\"]\s*,\s*['\"][^'\"]*['\"]\s*,\s*['\"]([^'\"]+)['\"]\)",
        html,
    ):
        stream_url, name = m.group(1).strip(), strip_tags(m.group(2))
        if stream_url in seen:
            continue
        seen.add(stream_url)
        cams.append({"id": f"yp_{len(cams)+1}", "name": name, "type": "hls", "url": stream_url})
    return cams


# ---------------------------------------------------------------------------
# 2. 휘닉스 평창 (phoenix) — 공식 HTTPS HLS JSON API
# ---------------------------------------------------------------------------
def collect_phoenix() -> list[dict]:
    api = "https://phoenixhnr.co.kr/api/guide/operation/sketchMovie/pyeongchang"
    items = json.loads(fetch_text(api))
    cams = []
    seen = set()
    if isinstance(items, list):
        items.sort(key=lambda x: int(x.get("sortOrder") or 999))
        for it in items:
            stream_url = str(it.get("cctvUrlInfo") or "").strip()
            name = str(it.get("vwLoc") or it.get("camLoc") or "").strip()
            if not stream_url.endswith(".m3u8") or stream_url in seen or not name:
                continue
            seen.add(stream_url)
            cams.append({"id": f"ph_{it.get('camNo', len(cams)+1)}", "name": name, "type": "hls", "url": stream_url})
    return cams


# ---------------------------------------------------------------------------
# 3. 웰리힐리파크 (wellihilli) — 공식 HTTPS HLS (Nuxt SSR)
# ---------------------------------------------------------------------------
def collect_wellihilli() -> list[dict]:
    url = "https://www.wellihillipark.com/home/customer/webcam"
    html = fetch_text(url)
    m_fn = re.search(r"window\.__NUXT__=\(function\(([^)]+)\)\{", html)
    m_args = re.search(r"\}\(([^<]+)\)\);</script>", html)
    vmap: dict[str, str] = {}
    if m_fn and m_args:
        params = [p.strip() for p in m_fn.group(1).split(",")]
        try:
            vals = json.loads(f"[{m_args.group(1)}]")
            for k, v in zip(params, vals):
                vmap[k] = "" if v is None else str(v)
        except Exception:
            pass

    def resolve(tok: str) -> str:
        t = tok.strip()
        if t.startswith('"') and t.endswith('"'):
            return t[1:-1].replace("\\u002F", "/")
        return vmap.get(t, t).replace("\\u002F", "/")

    cams = []
    seen = set()
    for m in re.finditer(
        r'nm:("[^"]+"|[a-zA-Z_$][\w$]*),andrUrl:("[^"]+"|[a-zA-Z_$][\w$]*)',
        html,
    ):
        name = resolve(m.group(1)).strip()
        stream_url = resolve(m.group(2)).strip()
        if ".m3u8" not in stream_url or stream_url in seen or not name:
            continue
        seen.add(stream_url)
        cams.append({"id": f"wh_{len(cams)+1}", "name": name, "type": "hls", "url": stream_url})
    return cams


# ---------------------------------------------------------------------------
# 4. 하이원리조트 (high1) — 공식 HTTP HLS 18채널
# ---------------------------------------------------------------------------
def collect_high1() -> list[dict]:
    url = "https://www.high1.com/ski/slopeView.do?key=748&mode=p"
    html = fetch_text(url)
    ch_names: dict[int, str] = {}
    for m in re.finditer(r"winCamOpen\(['\" ]?(\d+)['\" ]?\)[^>]*>(.*?)</a>", html, re.S | re.I):
        ch = int(m.group(1))
        lbl = strip_tags(m.group(2))
        lbl = re.sub(r"^\d+\s*", "", lbl).strip()
        if lbl:
            ch_names[ch] = lbl

    cams = []
    for ch in sorted(ch_names.keys()):
        cams.append(
            {
                "id": f"h1_{ch}",
                "name": ch_names[ch],
                "type": "hls",
                "url": f"http://59.30.12.195:1935/live/ch{ch}.stream/playlist.m3u8",
            }
        )
    return cams


# ---------------------------------------------------------------------------
# 5. 곤지암리조트 (gonjiam) — 공식 HTTP HLS 5채널
# ---------------------------------------------------------------------------
def collect_gonjiam() -> list[dict]:
    url = "https://www.konjiamresort.co.kr/ski/liveCam.dev"
    html = fetch_text(url)
    label_map = {
        "cam01": "정상 휴게소 / 하늬·휘슬 상단",
        "cam02": "중간 광장 / 슬로프 중단",
        "cam03": "씽큐(제타) 상급 슬로프",
        "cam04": "스키하우스 베이스 광장",
        "cam05": "초중급 슬로프 하단",
    }
    cams = []
    seen = set()
    for m in re.finditer(r"(http://konjiam\.live\.cdn\.cloudn\.co\.kr/konjiam/(cam\d+)\.stream/playlist\.m3u8)", html):
        stream_url, cam_key = m.group(1), m.group(2)
        if stream_url in seen:
            continue
        seen.add(stream_url)
        cams.append(
            {
                "id": f"gj_{cam_key}",
                "name": label_map.get(cam_key, cam_key),
                "type": "hls",
                "url": stream_url,
            }
        )
    return cams


# ---------------------------------------------------------------------------
# 6. 지산포레스트리조트 (jisan) — 공식 HTTPS HLS (Ant Media)
# ---------------------------------------------------------------------------
def collect_jisan() -> list[dict]:
    candidates = [
        ("jisan1", "1번 초급 / 베이스"),
        ("jisan2", "2번·뉴오렌지 중급"),
        ("jisan3", "3번 중상급 슬로프"),
        ("jisan5", "5번·6번 상급 슬로프"),
    ]
    cams = []
    for cid, name in candidates:
        stream_url = f"https://ant.livecity.co.kr:5443/jisancam/streams/{cid}.m3u8"
        cams.append({"id": f"js_{cid}", "name": name, "type": "hls", "url": stream_url})
    return cams


# ---------------------------------------------------------------------------
# 7. 엘리시안강촌 (elysian) — 공식 HTTPS HLS REST JSON API
# ---------------------------------------------------------------------------
def collect_elysian() -> list[dict]:
    api = "https://api.elysian.co.kr/api/v1/ski/webcams"
    raw = fetch_text(
        api,
        headers={
            "Origin": "https://www.elysian.co.kr",
            "Referer": "https://www.elysian.co.kr/",
            "x-api-key": "7Ji067mE64OQIOuCmOyLnOuCmOuniA==",
        },
    )
    payload = json.loads(raw)
    cams = []
    items = payload.get("data") or []
    items.sort(key=lambda x: int(x.get("sortOrder") or 999))
    for it in items:
        if str(it.get("useYn") or "Y").upper() != "Y":
            continue
        stream_url = str(it.get("link") or "").strip()
        name = str(it.get("name") or "").strip()
        if ".m3u8" not in stream_url or not name:
            continue
        cams.append({"id": f"el_{it.get('id', len(cams)+1)}", "name": name, "type": "hls", "url": stream_url})
    return cams


# ---------------------------------------------------------------------------
# 8. 무주덕유산리조트 (muju) — 공식 팝업 동적 토큰 HLS
# ---------------------------------------------------------------------------
def collect_muju() -> list[dict]:
    # 무주 HLS URL은 만료 토큰(e, h)이 포함되므로 앱 재생 시점에 resolveUrl에서 최신 m3u8을 즉시 추출합니다.
    cam_defs = [
        ("01", "만선 베이스 / 이스턴"),
        ("02", "만선 하이디하우스"),
        ("03", "만선 루키힐 / 터보"),
        ("04", "설천 베이스 / 스피츠"),
        ("05", "설천 상단 / 실크로드"),
        ("06", "만선봉 정상"),
        ("07", "설천봉 정상"),
    ]
    return [
        {
            "id": f"mj_{num}",
            "name": name,
            "type": "hls_dynamic",
            "resolveUrl": f"https://www.mdysresort.com/guide/webcam_popup_jh.asp?cam_num={num}",
        }
        for num, name in cam_defs
    ]


# ---------------------------------------------------------------------------
# 9. 알펜시아 (alpensia) — 공식 YouTube Live
# ---------------------------------------------------------------------------
def collect_alpensia() -> list[dict]:
    url = "https://www.alpensia.com/guide/web-cam.do"
    html = fetch_text(url)
    ids = list(
        dict.fromkeys(
            re.findall(r"(?:youtube\.com/embed/|youtu\.be/|youtube\.com/watch\?v=)([A-Za-z0-9_-]{11})", html)
        )
    )
    cams = []
    for idx, vid in enumerate(ids, 1):
        cams.append(
            {
                "id": f"ap_{idx}",
                "name": "알펜시아 슬로프 라이브" if idx == 1 else f"알펜시아 라이브 {idx}",
                "type": "youtube",
                "videoId": vid,
                "url": f"https://www.youtube.com/embed/{vid}?playsinline=1&autoplay=1&rel=0",
            }
        )
    return cams


# ---------------------------------------------------------------------------
# 10. 비발디파크 (vivaldi) — 공식 statusCam API + WESP SDK (7채널)
# ---------------------------------------------------------------------------
def collect_vivaldi() -> list[dict]:
    cam_api = "https://www.sonohotelsresorts.com/api/hms/user/management/statusCam/detail/1"
    status_page = "https://www.sonohotelsresorts.com/skiboard/status"
    payload = json.loads(fetch_text(cam_api))
    detail_list = ((payload.get("body") or {}).get("detailList")) or []

    # FacilityStatusCam JS에서 최신 WESP SDK 설정 토큰 동적 추출
    wesp_text = ""
    try:
        page_html = fetch_text(status_page)
        m_js = re.search(r"/_nuxt/FacilityStatusCam[^'\"]+\.js", page_html)
        if m_js:
            cam_js = fetch_text("https://www.sonohotelsresorts.com" + m_js.group(0))
            m_txt = re.search(r'L=\{channel:\d+,serial:"[^"]+",stream:"sub",text:"([^"]+)"\}', cam_js)
            if m_txt:
                wesp_text = m_txt.group(1)
    except Exception:
        pass

    cams = []
    for idx, it in enumerate(detail_list, 1):
        if str(it.get("status") or "").lower() != "on":
            continue
        label = str(it.get("label") or "").strip()
        serial = str(it.get("remark") or "").strip()
        chn = int(it.get("chn") or 0)
        if not label or not serial or chn <= 0 or not wesp_text:
            continue
        cams.append(
            {
                "id": f"vv_{it.get('camDetailSeq', idx)}",
                "name": label,
                "type": "vivaldi_wesp",
                "channel": chn,
                "serial": serial,
                "wespText": wesp_text,
                "url": status_page,
            }
        )
    return cams


# ---------------------------------------------------------------------------
# 11. 오투리조트 (o2) — 공식 리프트 안내 페이지의 웹캠 팝업(streamhls2.jsp) → HTTP HLS
# ---------------------------------------------------------------------------
def collect_o2() -> list[dict]:
    page = fetch_text("https://www.o2resort.com/SKI/liftInfo.jsp")
    # 공식 페이지의 PopupCenter("…/streamhls2.jsp?ch=N","이름", …) 버튼 정의에서 채널·이름 추출
    found = re.findall(
        r'PopupCenter\("(https?://[^"]+/streaming/streamhls2\.jsp\?ch=(\d+))"\s*,\s*"([^"]*)"',
        page,
    )
    cams = []
    seen: set[str] = set()
    name_count: dict[str, int] = {}
    for popup_url, ch, label in found:
        if ch in seen:
            continue
        seen.add(ch)
        try:
            popup = fetch_text(popup_url)
        except Exception:
            continue
        m = re.search(r"(https?://[^\s\"']+\.m3u8)", popup)
        if not m:
            continue
        base = label.strip() or f"슬로프 캠 {int(ch) + 1}"
        name_count[base] = name_count.get(base, 0) + 1
        name = base if name_count[base] == 1 else f"{base} {name_count[base]}"
        cams.append({"id": f"o2_{ch}", "name": name, "type": "hls", "url": m.group(1)})
    return cams


# ---------------------------------------------------------------------------
# 12. 오크밸리 (oakvalley) — 공식 홈페이지(SPA) 번들에 내장된 KT CDN HTTPS HLS
# ---------------------------------------------------------------------------
def collect_oakvalley() -> list[dict]:
    home = fetch_text("https://oakvalley.co.kr/ski")
    bundle_paths = re.findall(r'src="(/assets/index-[^"]+\.js)"', home)
    if not bundle_paths:
        raise RuntimeError("Oakvalley bundle not found")
    js = fetch_text("https://oakvalley.co.kr" + bundle_paths[0])
    urls: list[str] = []
    for u in re.findall(r'https://cctv-oak\d*\.ktcdn\.co\.kr/ch\d+\.stream/playlist\.m3u8', js):
        if u not in urls:
            urls.append(u)
    # 웹캠 컴포넌트의 카메라 이름(…'스키 광장 ↓' 다음에 채널 순서대로 나열됨)
    labels: list[str] = []
    idx = js.find(urls[0]) if urls else -1
    if idx >= 0:
        seg = js[idx : idx + 8000]
        texts = re.findall(r'children:"([^"]{2,30})"', seg)
        arrows = [i for i, t in enumerate(texts) if t.endswith("↓")]
        start = arrows[-1] + 1 if arrows else 0
        labels = [t for t in texts[start:] if "↓" not in t]
    cams = []
    for i, u in enumerate(urls):
        ch = re.search(r"/(ch\d+)\.stream/", u).group(1)
        name = labels[i] if i < len(labels) else f"웹캠 {i + 1}"
        cams.append({"id": f"ok_{ch}", "name": name, "type": "hls", "url": u})
    return cams


COLLECTORS = {
    "gonjiam": collect_gonjiam,
    "vivaldi": collect_vivaldi,
    "yongpyong": collect_yongpyong,
    "phoenix": collect_phoenix,
    "high1": collect_high1,
    "wellihilli": collect_wellihilli,
    "jisan": collect_jisan,
    "elysian": collect_elysian,
    "muju": collect_muju,
    "alpensia": collect_alpensia,
    "o2": collect_o2,
    "oakvalley": collect_oakvalley,
}


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    out_path = repo_root / "docs" / "live_webcams.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)

    resorts_out: dict[str, dict] = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(COLLECTORS)) as ex:
        fmap = {ex.submit(fn): rid for rid, fn in COLLECTORS.items()}
        for fut in concurrent.futures.as_completed(fmap):
            rid = fmap[fut]
            try:
                cams = fut.result()
                resorts_out[rid] = {"status": "ok", "cams": cams}
            except Exception as exc:
                resorts_out[rid] = {"status": "error", "error": str(exc)[:120], "cams": []}

    # 🛟 공식 API가 일시적으로 실패하거나 스트림 주소를 빼고 응답하면(예: 엘리시안 link 누락)
    #    직전 수집본의 카메라 목록을 그대로 유지해 앱 웹캠이 사라지지 않도록 함
    previous: dict = {}
    if out_path.exists():
        try:
            previous = json.loads(out_path.read_text(encoding="utf-8")).get("resorts") or {}
        except Exception:
            previous = {}
    for rid, info in resorts_out.items():
        prev_cams = (previous.get(rid) or {}).get("cams") or []
        if not info["cams"] and prev_cams:
            resorts_out[rid] = {
                "status": "ok",
                "cams": prev_cams,
                "carriedOver": True,
                "reason": info.get("error") or "no stream urls in latest response",
            }

    ordered = {k: resorts_out[k] for k in COLLECTORS.keys() if k in resorts_out}
    payload = {
        "version": 1,
        "updatedAt": datetime.datetime.now(KST).isoformat(timespec="seconds"),
        "resorts": ordered,
    }
    out_path.write_text(json.dumps(payload, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(f"[live_webcams] updatedAt={payload['updatedAt']} -> {out_path}")
    for rid, info in ordered.items():
        carried = " (carried over)" if info.get("carriedOver") else ""
        print(f"  - {rid:10s}: status={info['status']:5s} cams={len(info['cams'])}{carried}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
