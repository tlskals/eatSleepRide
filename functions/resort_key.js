/** 스키장 이름 → 고정 이름 (예전 이름·띄어쓰기·지역 표기가 달라도 같은 스키장으로 봄). 모르는 이름은 "" */
const RESORTS = [
  ["gonjiam", "곤지암"], ["vivaldi", "비발디"], ["yongpyong", "용평"], ["phoenix", "휘닉스"], ["high1", "하이원"],
  ["wellihilli", "웰리힐리"], ["jisan", "지산"], ["o2", "오투"], ["elysian", "엘리시안"], ["muju", "무주"],
  ["alpensia", "알펜시아"], ["oakvalley", "오크밸리"], ["edenvalley", "에덴밸리"],
];

function resortKey(name) {
  const norm = String(name || "")
    .replace(/\([^)]*\)/g, "")
    .replace(/\s+/g, "")
    .replace(/(리조트|파크|스키장)/g, "")
    .trim()
    .toLowerCase();
  const hit = norm && RESORTS.find(([key, ko]) => norm === key || norm.includes(ko));
  return hit ? hit[0] : "";
}

module.exports = { resortKey, RESORTS };
