// 서버 테스트용 메모리 DB (배포되는 함수에서는 쓰지 않음)
const assert = require("assert");

function fakeDb() {
  const store = new Map();
  const put = (path, v, merge) => {
    const next = merge ? { ...(store.get(path) || {}) } : {};
    for (const [k, x] of Object.entries(v)) next[k] = x && x.inc ? (next[k] || 0) + x.inc : x;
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
  const col = (path, test = () => true) => ({
    doc: (id) => doc(`${path}/${id}`),
    where: (f, op, v) => col(path, (d) => d[f] !== undefined && cmp[op](d[f], v)),
    get: async () => ({
      docs: [...store.keys()].filter((k) => k.startsWith(`${path}/`) && !k.slice(path.length + 1).includes("/") && test(store.get(k))).map((k) => snap(doc(k))),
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
