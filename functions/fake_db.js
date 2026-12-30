// 서버 테스트용 메모리 DB (배포되는 함수에서는 쓰지 않음)
const assert = require("assert");

function fakeDb() {
  const store = new Map();
  const put = (path, v, merge) => {
    const next = merge ? { ...(store.get(path) || {}) } : {};
    for (const [k, x] of Object.entries(v)) if (x && x.del) delete next[k]; else next[k] = x && x.inc ? (next[k] || 0) + x.inc : x;
    store.set(path, next);
  };
  const doc = (path) => {
    const ref = {
      path, id: path.split("/").pop(),
      collection: (n) => col(`${path}/${n}`),
      get: async () => snap(ref),
      set: async (v, o) => put(path, v, o && o.merge),
      update: async (v) => { assert(store.has(path), path); put(path, v, true); },
      delete: async () => void store.delete(path),
    };
    return ref;
  };
  const snap = (ref) => ({ id: ref.id, ref, exists: store.has(ref.path), data: () => (store.has(ref.path) ? { ...store.get(ref.path) } : undefined) });
  const cmp = { "==": (a, b) => a === b, ">": (a, b) => +a > +b, "<": (a, b) => a < b, "array-contains": (a, b) => (a || []).includes(b) };
  const col = (path, test = () => true, shape = (docs) => docs) => ({
    doc: (id) => doc(`${path}/${id}`),
    where: (f, op, v) => col(path, (d) => d[f] !== undefined && cmp[op](d[f], v)),
    orderBy: (f, dir) => col(path, (d) => test(d) && d[f] !== undefined, (docs) => shape(docs).sort((a, b) => (dir === "desc" ? -1 : 1) * (a.data()[f] - b.data()[f]))),
    limit: (n) => col(path, test, (docs) => shape(docs).slice(0, n)),
    select: () => col(path, test, shape),
    count: () => ({ get: async () => { const { docs } = await col(path, test, shape).get(); return { data: () => ({ count: docs.length }) }; } }),
    get: async () => ({
      docs: shape([...store.keys()].filter((k) => k.startsWith(`${path}/`) && !k.slice(path.length + 1).includes("/") && test(store.get(k))).map((k) => snap(doc(k)))),
    }),
  });
  const batch = () => {
    const ops = [];
    const add = (m) => (ref, ...a) => void ops.push(() => ref[m](...a));
    return { set: add("set"), update: add("update"), delete: add("delete"), commit: async () => { for (const o of ops) await o(); } };
  };
  return { store, collection: (n) => col(n), batch, runTransaction: async (fn) => { const b = batch(); const r = await fn({ ...b, getAll: async (...rs) => rs.map(snap) }); await b.commit(); return r; } };
}

module.exports = { fakeDb };
