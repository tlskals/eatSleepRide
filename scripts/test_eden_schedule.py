"""에덴밸리 공지 일정 해석 검증: python3 scripts/test_eden_schedule.py"""
import datetime

from fetch_slope_status import KST, eden_payload

HTML = """<div class="hours-bn-head"><h2>슬로프 운영시간</h2><p>%s</p></div>
<li><span>주간</span><b>10:00 – 16:30</b></li><li><span>야간</span><b>18:00 – 22:00</b></li>"""
NOTICE = ("12월 30일(수) 오전 10시에 베이직 슬로프와 눈썰매장이 먼저 열려요. 우라누스 슬로프는 1월 1일(금), "
          "주피터 슬로프는 1월 8일(금) 오픈 예정이고, 예정일은 기상과 제설 상황에 따라 바뀔 수 있어요.")


def run(when, text=NOTICE):
    p = eden_payload(HTML % text, datetime.datetime.fromisoformat(when + "+09:00"))
    return [s["name"] for s in p["slopes"] if s["day"]], p


def fails(when, text):
    try:
        run(when, text)
    except RuntimeError:
        return True
    return False


names, p = run("2026-12-30T09:59:00")
assert names == [] and p["totalCount"] == 3 and p["note"] == "공지 일정 기준 · 오픈 준비중 · 12/30 개장", p
assert (p["dayHours"], p["nightHours"]) == ("10:00~16:30", "18:00~22:00")
names, p = run("2026-12-30T10:00:00")
assert names == ["베이직"] and p["note"] == "공지 일정 기준 · 우라누스 1/1, 쥬피터 1/8 오픈 예정", p
assert run("2027-01-01T10:00:00")[0] == ["베이직", "우라누스"]
names, p = run("2027-01-08T12:00:00")
assert len(names) == 3 and p["note"] == "공지 일정 기준"
names, p = run("2027-01-09T12:00:00", "베이직 슬로프는 운영 중이에요. 우라누스 슬로프는 강풍으로 운영을 중단했어요.")
assert names == ["베이직"] and p["totalCount"] == 2, p
assert fails("2027-01-09T12:00:00", "즐거운 겨울 보내세요."), "알 수 없는 공지는 표시하지 않음"
assert fails("2027-05-01T12:00:00", NOTICE), "시즌이 끝나면 표시하지 않음"
print("eden schedule ok")
