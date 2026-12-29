#!/usr/bin/env python3
"""
같이타요 (EatSleepRide) — 전국 스키장 공식 실시간 슬로프 운영현황 수집기
- 각 스키장 공식 홈페이지의 공개 슬로프 운영현황 페이지/API를 조회해
  docs/live_slopes.json 정적 파일로 생성합니다 (Firestore 읽기 0건 / $0).
- Python 3 표준 라이브러리만 사용합니다 (외부 패키지 불필요).
"""

from __future__ import annotations

import concurrent.futures
import datetime
import html as html_lib
import json
import os
import re
import ssl
import sys
import urllib.request
from pathlib import Path

KST = datetime.timezone(datetime.timedelta(hours=9))
USER_AGENT = "EatSleepRide-SlopeStatusBot/1.0 (+https://github.com/tlskals/eatSleepRide)"
TIMEOUT_SEC = 12


def _make_ssl_ctx() -> ssl.SSLContext:
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    return ctx


SSL_CTX = _make_ssl_ctx()


def fetch_text(url: str, encodings=("utf-8", "euc-kr", "cp949"), timeout: int = TIMEOUT_SEC) -> str:
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": USER_AGENT,
            "Accept": "application/json, text/html, */*;q=0.8",
        },
    )
    with urllib.request.urlopen(req, timeout=timeout, context=SSL_CTX) as resp:
        raw = resp.read()
    for enc in encodings:
        try:
            return raw.decode(enc)
        except Exception:
            continue
    return raw.decode("utf-8", errors="ignore")


def strip_tags(fragment: str) -> str:
    no_comments = re.sub(r"<!--.*?-->", " ", fragment, flags=re.S)
    no_tags = re.sub(r"<[^>]+>", " ", no_comments)
    return re.sub(r"\s+", " ", html_lib.unescape(no_tags)).strip()


def is_open_text(val: str) -> bool:
    u = val.strip().upper()
    if not u:
        return False
    if any(neg in u for neg in ("CLOSE", "미운영", "폐쇄", "휴장", "마감", "대기", "종료", "임시", "운휴", "중단", "중지", "보류", "점검", "STOP", "HOLD")):
        return False
    if any(pos in u for pos in ("OPEN", "운영", "오픈", "정상", "개장")):
        return True
    if u in ("O", "Y", "●"):
        return True
    # 시간 범위가 직접 적혀 있는 경우 (예: 09:00~16:00)
    if re.search(r"\d{1,2}:\d{2}", u):
        return True
    return False


def build_resort_payload(
    source_url: str,
    slopes: list,
    *,
    day_hours: str = "",
    night_hours: str = "",
    day_open: bool | None = None,
    night_open: bool | None = None,
    late_open: bool | None = None,
    note: str = "",
) -> dict:
    deduped = []
    seen = set()
    for s in slopes:
        name = s["name"].strip()
        if not name or name in seen:
            continue
        seen.add(name)
        deduped.append(
            {
                "name": name,
                "day": bool(s.get("day", False)),
                "night": bool(s.get("night", False)),
                "late": bool(s.get("late", False)),
            }
        )

    open_count = sum(1 for s in deduped if s["day"] or s["night"] or s["late"])
    payload = {
        "status": "ok",
        "sourceUrl": source_url,
        "openCount": open_count,
        "totalCount": len(deduped),
        "dayOpen": day_open if day_open is not None else any(s["day"] for s in deduped),
        "nightOpen": night_open if night_open is not None else any(s["night"] for s in deduped),
        "lateOpen": late_open if late_open is not None else any(s["late"] for s in deduped),
        "slopes": deduped,
    }
    if day_hours:
        payload["dayHours"] = day_hours
    if night_hours:
        payload["nightHours"] = night_hours
    if note:
        payload["note"] = note
    return payload


# ---------------------------------------------------------------------------
# 1. 곤지암리조트 (gonjiam)
# ---------------------------------------------------------------------------
def gonjiam_opening_date(notice_html: str) -> datetime.date | None:
    """공지 목록의 '26/27 시즌 개장 안내 (12/26)' 제목에서 개장일을 찾는다. 없으면 None."""
    m = re.search(r"(\d{2})/(\d{2})\s*시즌\s*(?:스키장\s*)?개장\s*안내\s*\((\d{1,2})/(\d{1,2})\)", notice_html)
    if not m:
        return None
    month, day = int(m.group(3)), int(m.group(4))
    try:
        return datetime.date(2000 + int(m.group(1) if month >= 7 else m.group(2)), month, day)
    except ValueError:
        return None


def parse_gonjiam() -> dict:
    url = "https://www.konjiamresort.co.kr/ski/slopeOpenClose.dev"
    html = fetch_text(url)
    tables = re.findall(r"<table[^>]*>(.*?)</table>", html, re.S | re.I)
    slopes = []
    if tables:
        rows = re.findall(r"<tr[^>]*>(.*?)</tr>", tables[0], re.S | re.I)
        for r in rows[1:]:
            cells = [strip_tags(c) for c in re.findall(r"<t[hd][^>]*>(.*?)</t[hd]>", r, re.S | re.I)]
            if len(cells) < 4:
                continue
            # 셀 텍스트에서 구 명칭/주석 제거 후 앞부분 이름 추출
            raw_name = cells[0].split("-->")[0].strip()
            raw_name = re.sub(r"\([^)]*\)", "", raw_name).strip()
            # '휘센 U+ WHY NOT ...' 같이 드롭다운 텍스트가 붙은 경우 첫 구간명만 취함
            if len(raw_name) > 18:
                raw_name = raw_name.split()[0]
            if not raw_name or raw_name == "슬로프":
                continue
            day = is_open_text(cells[2])
            night = is_open_text(cells[3])
            late = is_open_text(cells[4]) if len(cells) >= 5 else False
            slopes.append({"name": raw_name, "day": day, "night": night, "late": late})

    # 열린 슬로프가 하나도 없으면 공지에서 개장일을 확인해 '개장 전'임을 알린다 (공지 조회 실패는 무시)
    note = ""
    if slopes and not any(s["day"] or s["night"] or s["late"] for s in slopes):
        try:
            opening = gonjiam_opening_date(fetch_text("https://www.konjiamresort.co.kr/contact/notice.dev"))
        except Exception:
            opening = None
        if opening and datetime.datetime.now(KST).date() < opening:
            note = f"오픈 준비중 · {opening.month}/{opening.day} 개장"
    return build_resort_payload(url, slopes, note=note)


# ---------------------------------------------------------------------------
# 2. 비발디파크 (vivaldi) — 공식 statusSki/detail JSON API (11개 슬로프 개별 오픈)
# ---------------------------------------------------------------------------
def parse_vivaldi() -> dict:
    source_url = "https://www.sonohotelsresorts.com/skiboard/status"
    today_ymd = datetime.datetime.now(KST).strftime("%Y%m%d")
    api_url = (
        "https://www.sonohotelsresorts.com/api/hms/user/management/statusSki/detail"
        f"?statusSeq=1&statusYmd={today_ymd}"
    )
    payload = json.loads(fetch_text(api_url))
    body = payload.get("body") or {}

    def fmt_hhmm(hhmm: str) -> str:
        s = str(hhmm or "").strip()
        return f"{s[:2]}:{s[2:4]}" if len(s) >= 4 else s

    day_open = False
    night_open = False
    late_open = False
    day_hours = ""
    night_hours = ""
    slopes = []
    seen = set()

    for tz in body.get("dateTimezoneList") or []:
        if not isinstance(tz, dict):
            continue
        cd = str(tz.get("statusTimezoneCd") or "").upper()
        is_tz_open = str(tz.get("openYn") or "").upper() == "Y"
        bgn = fmt_hhmm(tz.get("bgnTime", ""))
        end = fmt_hhmm(tz.get("endTime", ""))
        span = f"{bgn}~{end}" if bgn and end else ""
        if cd == "DAY":
            day_open = is_tz_open
            if span:
                day_hours = span
        elif cd == "NIGHT":
            night_open = is_tz_open
            if span:
                night_hours = span
        elif cd in ("ALL_NIGHT", "LATE"):
            late_open = is_tz_open

        for course in tz.get("courseList") or []:
            if not isinstance(course, dict):
                continue
            cname = str(course.get("courseNm") or "").strip()
            if not cname or cname in seen:
                continue
            seen.add(cname)
            c_day = False
            c_night = False
            c_late = False
            for ct in course.get("dateCourseTimezoneList") or []:
                if not isinstance(ct, dict):
                    continue
                icon = str(ct.get("iconPath") or "").lower()
                opened = str(ct.get("openCd") or "").upper() == "OPEN" or str(ct.get("openCdNm") or "").strip() == "운영"
                if "sun" in icon:
                    c_day = opened
                elif "moon" in icon:
                    c_night = opened
                elif "allnight" in icon or "late" in icon:
                    c_late = opened
            slopes.append({"name": cname, "day": c_day, "night": c_night, "late": c_late})

    return build_resort_payload(
        source_url,
        slopes,
        day_hours=day_hours,
        night_hours=night_hours,
        day_open=day_open or any(s["day"] for s in slopes),
        night_open=night_open or any(s["night"] for s in slopes),
        late_open=late_open or any(s["late"] for s in slopes),
    )


# ---------------------------------------------------------------------------
# 3. 모나용평 (yongpyong)
# ---------------------------------------------------------------------------
def parse_yongpyong() -> dict:
    url = "https://www.yongpyong.co.kr/kor/skiNboard/slope/openStatusBoard.do"
    html = fetch_text(url)
    tables = re.findall(r"<table[^>]*>(.*?)</table>", html, re.S | re.I)
    slopes = []
    day_hours = ""
    night_hours = ""
    if tables:
        rows = re.findall(r"<tr[^>]*>(.*?)</tr>", tables[0], re.S | re.I)
        for r in rows:
            cells = [strip_tags(c) for c in re.findall(r"<t[hd][^>]*>(.*?)</t[hd]>", r, re.S | re.I)]
            if not cells:
                continue
            if len(cells) == 2 and ":" in cells[0]:
                day_hours = cells[0]
                night_hours = cells[1]
                continue
            if cells[0] == "난이도":
                continue
            # rowspan 때문에 첫 칸이 난이도인 행과 아닌 행이 섞임
            diff_labels = {"초급", "초중급", "중급", "중상급", "상급", "최상급", "익스트림"}
            if cells[0] in diff_labels and len(cells) >= 4:
                name, day_s, night_s = cells[1], cells[2], cells[3]
                late_s = cells[4] if len(cells) >= 5 else ""
            elif len(cells) >= 3:
                name, day_s, night_s = cells[0], cells[1], cells[2]
                late_s = cells[3] if len(cells) >= 4 else ""
            else:
                continue
            if not name or name in diff_labels:
                continue
            slopes.append(
                {
                    "name": name,
                    "day": is_open_text(day_s),
                    "night": is_open_text(night_s),
                    "late": is_open_text(late_s),
                }
            )
    return build_resort_payload(url, slopes, day_hours=day_hours, night_hours=night_hours)


# ---------------------------------------------------------------------------
# 4. 휘닉스 평창 (phoenix) — 공식 JSON API
# ---------------------------------------------------------------------------
def parse_phoenix() -> dict:
    source_url = "https://phoenixhnr.co.kr/static/pyeongchang/snowpark/slope-lift"
    # 해외(GitHub Actions) 망에서 간헐적으로 응답이 늦어 호스트 2곳 × 재시도, 넉넉한 타임아웃 적용
    raw = ""
    last_exc: Exception | None = None
    for api_url in (
        "https://phoenixhnr.co.kr/api/snowpark/slope",
        "https://www.phoenixhnr.co.kr/api/snowpark/slope",
    ):
        for _ in range(2):
            try:
                raw = fetch_text(api_url, timeout=30)
                break
            except Exception as exc:  # noqa: BLE001
                last_exc = exc
        if raw:
            break
    if not raw:
        raise RuntimeError(f"phoenix api unreachable: {last_exc}")
    items = json.loads(raw)
    slope_map: dict[str, dict] = {}
    day_hours = ""
    night_hours = ""
    if isinstance(items, list):
        for it in items:
            if not isinstance(it, dict):
                continue
            name = str(it.get("slopeNm") or "").strip()
            if not name:
                continue
            div = str(it.get("slopeOpenDivNm") or "").strip()
            opened = str(it.get("slopeOpenYn") or "").upper() == "Y"
            time_str = str(it.get("slopeOpenTime") or "").strip()
            entry = slope_map.setdefault(name, {"name": name, "day": False, "night": False, "late": False})
            if "주간" in div:
                entry["day"] = opened
                if opened and time_str and not day_hours:
                    day_hours = time_str
            elif "심야" in div or "백야" in div:
                entry["late"] = opened
            elif "야간" in div:
                entry["night"] = opened
                if opened and time_str and not night_hours:
                    night_hours = time_str
    return build_resort_payload(
        source_url,
        list(slope_map.values()),
        day_hours=day_hours,
        night_hours=night_hours,
    )


# ---------------------------------------------------------------------------
# 5. 하이원리조트 (high1)
# ---------------------------------------------------------------------------
def parse_high1() -> dict:
    url = "https://www.high1.com/ski/slopeView.do?key=748&mode=p"
    html = fetch_text(url)
    tables = re.findall(r"<table[^>]*>(.*?)</table>", html, re.S | re.I)
    slopes = []
    roman_pairs = [
        ("Ⅲ", "3"),
        ("Ⅱ", "2"),
        ("Ⅰ", "1"),
        ("Ⅳ", "4"),
        ("Ⅴ", "5"),
        ("Ⅵ", "6"),
    ]
    if tables:
        rows = re.findall(r"<tr[^>]*>(.*?)</tr>", tables[0], re.S | re.I)
        current_group = ""
        for r in rows:
            cells = [strip_tags(c) for c in re.findall(r"<t[hd][^>]*>(.*?)</t[hd]>", r, re.S | re.I)]
            if len(cells) < 4 or cells[0] in ("슬로프명", "평균"):
                continue
            # 그룹명(rowspan)이 있는 행 vs 번호만 있는 행 판별
            first = cells[0]
            if "(" in first or any(k in first for k in ("제우스", "아테나", "빅토리아", "헤라", "아폴로")):
                current_group = re.sub(r"\([^)]*\)", "", first).strip()
                sub = cells[1].strip()
                day_s, night_s = cells[2], cells[3]
                late_s = cells[4] if len(cells) >= 5 and cells[4].upper() in ("OPEN", "CLOSE") else ""
            else:
                sub = first.strip()
                day_s, night_s = cells[1], cells[2]
                late_s = cells[3] if len(cells) >= 4 and cells[3].upper() in ("OPEN", "CLOSE") else ""

            sub_norm = sub
            for rom, dig in roman_pairs:
                sub_norm = sub_norm.replace(rom, dig)
            full_name = f"{current_group}{sub_norm}" if current_group and sub_norm else (current_group or sub_norm)

            if not full_name:
                continue
            # 운영 상태 칸이 없는 행(예: 이번 시즌 미운영 '아테나 Ⅰ')은 슬로프 수에서 제외
            if day_s.strip().upper() not in ("OPEN", "CLOSE") and night_s.strip().upper() not in ("OPEN", "CLOSE"):
                continue
            slopes.append(
                {
                    "name": full_name,
                    "day": is_open_text(day_s),
                    "night": is_open_text(night_s),
                    "late": is_open_text(late_s),
                }
            )
    return build_resort_payload(url, slopes)


# ---------------------------------------------------------------------------
# 6. 지산포레스트리조트 (jisan)
# ---------------------------------------------------------------------------
def jisan_opening_date(html: str) -> datetime.date | None:
    """'2026년 12월 24일 26/27시즌 개장' 안내에서 개장일을 찾는다. 없으면 None."""
    m = re.search(r"(\d{4})년\s*(\d{1,2})월\s*(\d{1,2})일\s*\d{2}/\d{2}\s*시즌\s*개장", html)
    return datetime.date(int(m.group(1)), int(m.group(2)), int(m.group(3))) if m else None


def parse_jisan() -> dict:
    url = "https://www.jisanresort.co.kr/w/ski/slopes/info.asp"
    html = fetch_text(url)
    tables = re.findall(r"<table[^>]*>(.*?)</table>", html, re.S | re.I)
    slopes = []
    day_hours = ""
    night_hours = ""
    if tables:
        rows = re.findall(r"<tr[^>]*>(.*?)</tr>", tables[0], re.S | re.I)
        if len(rows) >= 4:
            header_cells = [strip_tags(c) for c in re.findall(r"<t[hd][^>]*>(.*?)</t[hd]>", rows[0], re.S | re.I)]
            slope_names = header_cells[1:]

            def row_open_flags(row_html: str) -> tuple[str, list[bool]]:
                tds = re.findall(r"<t[hd][^>]*>(.*?)</t[hd]>", row_html, re.S | re.I)
                label = strip_tags(tds[0]) if tds else ""
                flags = []
                for cell in tds[1:]:
                    low = cell.lower()
                    opened = ("slope_open" in low or "icon_open" in low) and "close" not in low
                    if not opened:
                        opened = is_open_text(strip_tags(cell))
                    flags.append(opened)
                return label, flags

            day_flags = [False] * len(slope_names)
            night_flags = [False] * len(slope_names)
            late_flags = [False] * len(slope_names)

            for r in rows[2:]:
                label, flags = row_open_flags(r)
                m_time = re.search(r"\(([^)]+)\)", label)
                if "주간" in label:
                    day_flags = flags
                    if m_time:
                        day_hours = m_time.group(1)
                elif "야간" in label:
                    night_flags = flags
                    if m_time:
                        night_hours = m_time.group(1)
                elif "심야" in label:
                    late_flags = flags

            for idx, sname in enumerate(slope_names):
                clean = re.sub(r"\([^)]*\)", "", sname).strip()
                if not clean:
                    continue
                # 앱에 등록된 이름('1번 슬로프')과 맞춤 — 이미 설치된 버전에서도 바로 매칭되도록 수집 단계에서 변환
                if re.fullmatch(r"\d+(-\d+)?", clean):
                    clean = f"{clean}번 슬로프"
                slopes.append(
                    {
                        "name": clean,
                        "day": day_flags[idx] if idx < len(day_flags) else False,
                        "night": night_flags[idx] if idx < len(night_flags) else False,
                        "late": late_flags[idx] if idx < len(late_flags) else False,
                    }
                )
    # 개장 전에는 공식 표에 '개장일 예정' 상태가 미리 올라오므로, 개장일 전이면 전 슬로프 미운영으로 처리
    note = ""
    opening = jisan_opening_date(html)
    if opening and datetime.datetime.now(KST).date() < opening:
        note = f"오픈 준비중 · {opening.month}/{opening.day} 개장"
        for sl in slopes:
            sl["day"] = sl["night"] = sl["late"] = False
    return build_resort_payload(url, slopes, day_hours=day_hours, night_hours=night_hours, note=note)


# ---------------------------------------------------------------------------
# 7. 오투리조트 (o2)
# ---------------------------------------------------------------------------
def parse_o2() -> dict:
    url = "https://www.o2resort.com/SKI/slopeOpen.jsp"
    html = fetch_text(url)
    tables = re.findall(r"<table[^>]*>(.*?)</table>", html, re.S | re.I)
    slopes = []
    if len(tables) >= 2:
        # Table 0: 슬로프명 목록
        name_rows = re.findall(r"<tr[^>]*>(.*?)</tr>", tables[0], re.S | re.I)
        names = []
        for r in name_rows[1:]:
            cells = [strip_tags(c) for c in re.findall(r"<t[hd][^>]*>(.*?)</t[hd]>", r, re.S | re.I)]
            if len(cells) < 3:
                continue
            # 난이도 rowspan 있는 행은 cells[2]가 슬로프명, 없는 행은 cells[1]이 슬로프명
            cand = cells[2] if cells[0] in ("초급", "중급", "상급", "최상급", "보드") else cells[1]
            clean = re.sub(r"\([^)]*\)", "", cand).strip()
            if clean and not clean.isdigit():
                names.append(clean)

        # Table 1: 각 행별 주간/야간/(심야) 오픈 아이콘
        stat_rows = re.findall(r"<tr[^>]*>(.*?)</tr>", tables[1], re.S | re.I)
        status_list = []
        for r in stat_rows[2:]:
            tds = re.findall(r"<td[^>]*>(.*?)</td>", r, re.S | re.I)
            if not tds:
                continue
            flags = [
                ("open" in td.lower() and "closed" not in td.lower() and "close" not in td.lower())
                for td in tds
            ]
            status_list.append(flags)

        for idx, name in enumerate(names):
            flags = status_list[idx] if idx < len(status_list) else []
            slopes.append(
                {
                    "name": name,
                    "day": flags[0] if len(flags) >= 1 else False,
                    "night": flags[1] if len(flags) >= 2 else False,
                    "late": flags[2] if len(flags) >= 3 else False,
                }
            )
    return build_resort_payload(url, slopes)


# ---------------------------------------------------------------------------
# 8. 웰리힐리파크 (wellihilli) — Nuxt SSR window.__NUXT__ slopeStatus
# ---------------------------------------------------------------------------
def parse_wellihilli() -> dict:
    url = "https://www.wellihillipark.com/snowpark/ski-school/schedule/open-slope"
    html = fetch_text(url)

    m_fn = re.search(r"window\.__NUXT__=\(function\(([^)]+)\)\{", html)
    m_args = re.search(r"\}\(([^<]+)\)\);</script>", html)
    var_map: dict[str, str] = {}
    if m_fn and m_args:
        params = [p.strip() for p in m_fn.group(1).split(",")]
        # JSON 배열로 안전하게 파싱 (JS 문자열/null/숫자/불리언)
        raw_args = m_args.group(1).strip()
        try:
            arg_vals = json.loads(f"[{raw_args}]")
            for k, v in zip(params, arg_vals):
                var_map[k] = "" if v is None else str(v)
        except Exception:
            pass

    def resolve_token(tok: str) -> str:
        t = tok.strip()
        if t.startswith('"') and t.endswith('"'):
            return t[1:-1]
        return var_map.get(t, t)

    idx = html.find("slopeStatus:{")
    if idx < 0:
        raise RuntimeError("Wellihilli slopeStatus block not found")
    end_idx = html.find("liftStatus:", idx)
    block = html[idx : end_idx if end_idx > idx else idx + 10000]

    slopes = []
    day_hours = ""
    night_hours = ""
    # 각 슬로프 엔트리 {...,dtlTp:"D1",mng:b,aftn:l,nght:b,mngt:b,angt:b,...} 추출
    pattern = re.compile(
        r'dtlTp:("[^"]+"|[a-zA-Z_$][\w$]*),mng:("[^"]+"|[a-zA-Z_$][\w$]*),'
        r'aftn:("[^"]+"|[a-zA-Z_$][\w$]*),nght:("[^"]+"|[a-zA-Z_$][\w$]*),'
        r'mngt:("[^"]+"|[a-zA-Z_$][\w$]*),angt:("[^"]+"|[a-zA-Z_$][\w$]*)'
    )
    for m in pattern.finditer(block):
        name = resolve_token(m.group(1)).strip()
        mng = resolve_token(m.group(2)).upper() == "Y"
        aftn = resolve_token(m.group(3)).upper() == "Y"
        nght = resolve_token(m.group(4)).upper() == "Y"
        mngt = resolve_token(m.group(5)).upper() == "Y"
        angt = resolve_token(m.group(6)).upper() == "Y"
        if not name:
            continue
        slopes.append(
            {
                "name": name,
                "day": mng or aftn,
                "night": nght,
                "late": mngt or angt,
            }
        )

    # 대표 주간 운영시간 추출 (mngStrt / aftnEnd)
    m_time = re.search(
        r'mngStrt:("[^"]+"|[a-zA-Z_$][\w$]*),mngEnd:("[^"]+"|[a-zA-Z_$][\w$]*),'
        r'aftnStrt:("[^"]+"|[a-zA-Z_$][\w$]*),aftnEnd:("[^"]+"|[a-zA-Z_$][\w$]*)',
        block,
    )
    if m_time:
        st = resolve_token(m_time.group(1))
        ed = resolve_token(m_time.group(4))
        if ":" in st and ":" in ed:
            day_hours = f"{st}~{ed}"

    return build_resort_payload(url, slopes, day_hours=day_hours, night_hours=night_hours)


# ---------------------------------------------------------------------------
# 9. 오크밸리 (oakvalley) — 공식 REST JSON API
# ---------------------------------------------------------------------------
def parse_oakvalley() -> dict:
    source_url = "https://oakvalley.co.kr/ski/introduction/slope"
    api_url = "https://api.oakvalley.co.kr/api/v1/skis/slopes"
    raw = fetch_text(api_url)
    payload = json.loads(raw)
    data = payload.get("data") or {}

    day_open = bool(data.get("open1") or data.get("open2"))
    night_open = bool(data.get("open4") or data.get("open5"))
    st1 = str(data.get("startTime1") or "").strip()
    ed2 = str(data.get("endTime2") or "").strip()
    st4 = str(data.get("startTime4") or "").strip()
    ed4 = str(data.get("endTime4") or "").strip()
    day_hours = f"{st1}~{ed2}" if st1 and ed2 else ""
    night_hours = f"{st4}~{ed4}" if st4 and ed4 else ""

    slopes = []
    for grp in data.get("groups") or []:
        if not isinstance(grp, dict):
            continue
        for item in grp.get("items") or []:
            if not isinstance(item, dict):
                continue
            name = str(item.get("name") or "").strip()
            if not name:
                continue
            is_open = bool(item.get("open"))
            item_day = bool(item.get("open1") or item.get("open2")) or (is_open and day_open)
            item_night = bool(item.get("open4") or item.get("open5")) or (is_open and night_open)
            slopes.append(
                {
                    "name": name,
                    "day": item_day,
                    "night": item_night,
                    "late": False,
                }
            )

    # 개장 전에는 API가 지난 시즌 기본값(일부 OPEN)을 그대로 돌려주므로,
    # 공식 공지의 '스키장 개장 목표일'이 오늘 이후면 전 슬로프 미운영 + '오픈 준비중'으로 표기
    opening = _oakvalley_opening_date()
    today = datetime.datetime.now(KST).date()
    if opening and today < opening:
        for sl in slopes:
            sl["day"] = sl["night"] = sl["late"] = False
        return build_resort_payload(
            source_url,
            slopes,
            day_hours=day_hours,
            night_hours=night_hours,
            day_open=False,
            night_open=False,
            note=f"오픈 준비중 · {opening.month}/{opening.day} 개장 목표",
        )

    return build_resort_payload(
        source_url,
        slopes,
        day_hours=day_hours,
        night_hours=night_hours,
        day_open=day_open,
        night_open=night_open,
    )


def _oakvalley_opening_date() -> datetime.date | None:
    """오크밸리 공식 공지에서 이번 시즌 '스키장 개장(오픈) 목표/예정일'을 찾는다. 없으면 None."""
    try:
        listing = json.loads(fetch_text("https://api.oakvalley.co.kr/api/v1/notices"))
        items = listing.get("data") or []
        if isinstance(items, dict):
            items = items.get("content") or items.get("items") or []
        now = datetime.datetime.now(KST)
        for it in items[:15]:
            title = str(it.get("title") or "")
            if "스키" not in title or not re.search(r"오픈|개장", title):
                continue
            created = str(it.get("createdDate") or "")[:10]
            try:
                if (now.date() - datetime.date.fromisoformat(created)).days > 120:
                    continue
            except ValueError:
                continue
            detail = json.loads(fetch_text(f"https://api.oakvalley.co.kr/api/v1/notices/{it.get('id')}"))
            body = strip_tags(str((detail.get("data") or {}).get("contents") or ""))
            m = re.search(r"스키장\s*(\d{4})년\s*(\d{1,2})월\s*(\d{1,2})일", body)
            if m:
                return datetime.date(int(m.group(1)), int(m.group(2)), int(m.group(3)))
    except Exception:
        return None
    return None


# ---------------------------------------------------------------------------
# 10. 엘리시안강촌 (elysian) — 공식 REST JSON API
# ---------------------------------------------------------------------------
def parse_elysian() -> dict:
    source_url = "https://www.elysian.co.kr/about-gangchon/ski"
    api_url = "https://api.elysian.co.kr/api/v1/resort-Intro/slope-list"
    today = datetime.datetime.now(KST).strftime("%Y-%m-%d")
    req = urllib.request.Request(
        api_url,
        data=json.dumps({"ASLOPE_DATE": today}).encode("utf-8"),
        headers={
            "User-Agent": USER_AGENT,
            "Content-Type": "application/json",
            "Accept": "application/json",
            "Accept-Language": "ko",
            "Origin": "https://www.elysian.co.kr",
            "Referer": "https://www.elysian.co.kr/",
            "x-api-key": "7Ji067mE64OQIOuCmOyLnOuCmOuniA==",
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=TIMEOUT_SEC, context=SSL_CTX) as resp:
        payload = json.loads(resp.read().decode("utf-8", errors="ignore"))

    slopes = []
    for item in payload.get("data") or []:
        if not isinstance(item, dict):
            continue
        name = str(item.get("SLOPE") or "").strip()
        if not name:
            continue
        day = str(item.get("WEEKLY") or "0").strip() == "1"
        night = str(item.get("NIGHT_TIME") or "0").strip() == "1"
        late = (
            str(item.get("LATE_AT_NIGHT") or "0").strip() == "1"
            or str(item.get("EARLY_DAWN") or "0").strip() == "1"
        )
        slopes.append({"name": name, "day": day, "night": night, "late": late})

    return build_resort_payload(source_url, slopes)


# ---------------------------------------------------------------------------
# 11. 알펜시아 (alpensia) — 공식 slope-now.do 내장 일정 JSON
# ---------------------------------------------------------------------------
def parse_alpensia() -> dict:
    url = "https://www.alpensia.com/ski/slope-now.do"
    html = fetch_text(url)
    m = re.search(r"(?:JSON\.parse|\$\.parseJSON)\('(\[\{\"ski700ConditionStatusSeq\".*?\])'\)", html, re.S)
    if not m:
        raise RuntimeError("Alpensia slope JSON payload not found")
    records = json.loads(m.group(1))

    today = datetime.datetime.now(KST).strftime("%Y-%m-%d")
    schedule: dict[str, dict[str, str]] = {}
    for rec in records:
        if not isinstance(rec, dict):
            continue
        title = str(rec.get("ski700ConditionStatusTitle") or "").strip()
        val = str(rec.get("ski700ConditionStatusData") or "").strip()
        parts = [p.strip() for p in title.split("-")]
        if len(parts) < 3:
            continue
        slope_name, period, bound = parts[0], parts[1], parts[2]
        # '구분 - 난이도 - 주간/야간'은 운영시간 안내용 헤더 행 (슬로프 아님)
        if slope_name in ("눈썰매장", "구분"):
            continue
        entry = schedule.setdefault(slope_name, {})
        if period == "주간" and "오픈" in bound:
            entry["day_start"] = val
        elif period == "주간" and "종료" in bound:
            entry["day_end"] = val
        elif period == "야간" and "오픈" in bound:
            entry["night_start"] = val
        elif period == "야간" and "종료" in bound:
            entry["night_end"] = val

    def in_range(s: str, e: str) -> bool:
        return bool(s and e and len(s) == 10 and len(e) == 10 and s <= today <= e)

    slopes = []
    for name, rng in schedule.items():
        slopes.append(
            {
                "name": name,
                "day": in_range(rng.get("day_start", ""), rng.get("day_end", "")),
                "night": in_range(rng.get("night_start", ""), rng.get("night_end", "")),
                "late": False,
            }
        )

    return build_resort_payload(url, slopes)


# ---------------------------------------------------------------------------
# 12. 무주덕유산리조트 (muju) — 공식 convert_main_slope_221207.asp
# ---------------------------------------------------------------------------
def parse_muju() -> dict:
    url = "https://www.mdysresort.com/convert_main_slope_221207.asp"
    html = fetch_text(url)

    day_hours = ""
    night_hours = ""
    m_day = re.search(r"주간\s*(\d{2}:\d{2}~\d{2}:\d{2})", html)
    m_night = re.search(r"야간\s*(\d{2}:\d{2}~\d{2}:\d{2})", html)
    if m_day:
        day_hours = m_day.group(1)
    if m_night:
        night_hours = m_night.group(1)

    idx = html.find('class="course_list"')
    end = html.find("</section>", idx) if idx >= 0 else -1
    section = html[idx:end] if idx >= 0 and end > idx else html

    slopes = []
    for m in re.finditer(
        r"<p>([^<]+)</p>\s*<ul[^>]*class=[\"']color_check[\"'][^>]*>(.*?)</ul>",
        section,
        re.S | re.I,
    ):
        name = strip_tags(m.group(1))
        if not name or "강습장" in name:
            continue
        # 5칸 순서: [새벽, 오전, 오후, 야간, 자정] — 오픈 시 li에 class 속성 부여됨
        lis = re.findall(r"<li([^>]*)>", m.group(2), re.I)
        flags = [bool(re.search(r'class=["\'][^"\']+["\']', attrs)) for attrs in lis]
        day = (flags[1] if len(flags) > 1 else False) or (flags[2] if len(flags) > 2 else False)
        night = flags[3] if len(flags) > 3 else False
        late = (flags[0] if len(flags) > 0 else False) or (flags[4] if len(flags) > 4 else False)
        slopes.append({"name": name, "day": day, "night": night, "late": late})

    return build_resort_payload(url, slopes, day_hours=day_hours, night_hours=night_hours)


# ---------------------------------------------------------------------------
# 13. 에덴밸리 (edenvalley) — 실시간 현황판이 없어 직영 스키학교의 '슬로프 운영시간' 공지 일정으로 계산
#     (예: "12월 30일(수) 오전 10시에 베이직 슬로프와 눈썰매장이 먼저 열려요. 우라누스 슬로프는 1월 1일(금), …")
#     note 가 '공지 일정 기준'으로 시작하면 앱이 실시간이 아님을 함께 표시
# ---------------------------------------------------------------------------
EDEN_SLOPES = {"베이직": "베이직", "우라누스": "우라누스", "주피터": "쥬피터", "쥬피터": "쥬피터", "메인": "메인", "머큐리": "머큐리", "비너스": "비너스"}


def eden_schedule(text: str, now: datetime.datetime) -> dict[str, datetime.date | bool]:
    """공지 문장 → {슬로프: 오픈일 | True(운영 중) | False(닫힘)}. 알 수 없는 문장은 건너뜀"""
    season_year = now.year if now.month >= 8 else now.year - 1
    out: dict[str, datetime.date | bool] = {}
    for clause in re.split(r"[,.!\n]|이고", text):
        names = [app for word, app in EDEN_SLOPES.items() if word in clause]
        if not names:
            continue
        m = re.search(r"(\d{1,2})월\s*(\d{1,2})일", clause)
        state: datetime.date | bool
        if re.search(r"중단|휴장|폐쇄|닫|미운영|운휴|마감|종료", clause):
            state = False
        elif m:
            month, day = int(m.group(1)), int(m.group(2))
            state = datetime.date(season_year if month >= 8 else season_year + 1, month, day)
        elif re.search(r"운영 ?중|오픈했|열었|열려 ?있", clause):
            state = True
        else:
            continue
        for name in names:
            out[name] = state
    return out


def eden_payload(html: str, now: datetime.datetime) -> dict:
    url = "https://edenvalley-skischool.pages.dev/"
    m = re.search(r'class="hours-bn-head".*?<p>(.*?)</p>', html, re.S)
    if not m or 4 <= now.month <= 10:
        raise RuntimeError("Eden Valley slope schedule not found")
    schedule = eden_schedule(strip_tags(m.group(1)), now)
    if not schedule:
        raise RuntimeError("Eden Valley slope schedule not readable")

    def hours(label: str) -> str:
        h = re.search(rf"<span>{label}</span>\s*<b>\s*(\d{{1,2}}:\d{{2}})\s*[–~-]\s*(\d{{1,2}}:\d{{2}})", html)
        return f"{h.group(1)}~{h.group(2)}" if h else ""

    day_hours, night_hours = hours("주간"), hours("야간")
    # 개장일에는 주간 시작 시각부터 열린 것으로 봄
    start = datetime.time(*map(int, (day_hours.split("~")[0] or "09:00").split(":")))

    def opened(state: datetime.date | bool) -> bool:
        if isinstance(state, bool):
            return state
        return now >= datetime.datetime.combine(state, start, tzinfo=KST)

    slopes = [{"name": n, "day": opened(s), "night": opened(s) and bool(night_hours)} for n, s in schedule.items()]
    coming = [(s, n) for n, s in schedule.items() if not isinstance(s, bool) and not opened(s)]
    note = "공지 일정 기준"
    if coming and not any(s["day"] for s in slopes):
        first = min(coming)[0]
        note += f" · 오픈 준비중 · {first.month}/{first.day} 개장"
    elif coming:
        note += " · " + ", ".join(f"{n} {d.month}/{d.day}" for d, n in sorted(coming)) + " 오픈 예정"
    return build_resort_payload(url, slopes, day_hours=day_hours, night_hours=night_hours, note=note)


def parse_edenvalley() -> dict:
    return eden_payload(fetch_text("https://edenvalley-skischool.pages.dev/"), datetime.datetime.now(KST))


PARSERS = {
    "gonjiam": parse_gonjiam,
    "vivaldi": parse_vivaldi,
    "yongpyong": parse_yongpyong,
    "phoenix": parse_phoenix,
    "high1": parse_high1,
    "wellihilli": parse_wellihilli,
    "jisan": parse_jisan,
    "o2": parse_o2,
    "elysian": parse_elysian,
    "muju": parse_muju,
    "alpensia": parse_alpensia,
    "oakvalley": parse_oakvalley,
    "edenvalley": parse_edenvalley,
}


CARRY_MAX = datetime.timedelta(hours=3)


def carry_forward(results: dict, prev: dict, now: datetime.datetime) -> None:
    """이번 수집이 실패했거나 슬로프가 비어 있으면, 3시간 이내의 직전 정상값을 유지한다."""
    for rid, info in results.items():
        if info["status"] == "ok" and info["slopes"]:
            continue
        old = (prev.get("resorts") or {}).get(rid) or {}
        if old.get("status") != "ok" or not old.get("slopes"):
            continue
        since = old.get("carriedSince") or prev.get("updatedAt")
        try:
            fresh = now - datetime.datetime.fromisoformat(since) <= CARRY_MAX
        except (TypeError, ValueError):
            continue
        if fresh:
            results[rid] = {**old, "carriedSince": since}


def collect_all(prev: dict | None = None) -> dict:
    results = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=len(PARSERS)) as ex:
        future_map = {ex.submit(fn): rid for rid, fn in PARSERS.items()}
        for fut in concurrent.futures.as_completed(future_map):
            rid = future_map[fut]
            try:
                results[rid] = fut.result()
            except Exception as exc:
                results[rid] = {
                    "status": "error",
                    "error": str(exc)[:120],
                    "openCount": 0,
                    "totalCount": 0,
                    "dayOpen": False,
                    "nightOpen": False,
                    "lateOpen": False,
                    "slopes": [],
                }

    carry_forward(results, prev or {}, datetime.datetime.now(KST))
    ordered = {k: results[k] for k in PARSERS.keys() if k in results}
    return {
        "version": 1,
        "updatedAt": datetime.datetime.now(KST).isoformat(timespec="seconds"),
        "resorts": ordered,
    }


def main() -> int:
    repo_root = Path(__file__).resolve().parent.parent
    out_path = repo_root / "docs" / "live_slopes.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)

    try:
        prev = json.loads(out_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        prev = {}
    data = collect_all(prev)
    out_path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    print(f"[live_slopes] updatedAt={data['updatedAt']} -> {out_path}")
    for rid, info in data["resorts"].items():
        print(
            f"  - {rid:10s}: status={info['status']:5s} "
            f"open={info['openCount']:2d}/{info['totalCount']:2d} "
            f"day={info['dayOpen']} night={info['nightOpen']}"
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
