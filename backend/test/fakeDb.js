// A tiny in-memory stand-in for the admin database (no network), shared by
// the tests. It understands ServerValue.increment ({".sv": {increment}}).
export function fakeDb(data) {
  const root = structuredClone(data);
  const keys = (path) => path.split('/').filter(Boolean);
  const read = (path) => keys(path).reduce((node, k) => node?.[k], root) ?? null;
  const write = (path, value) => {
    const increment = value?.['.sv']?.increment;
    if (increment !== undefined) value = (read(path) ?? 0) + increment;
    const ks = keys(path);
    let node = root;
    for (const k of ks.slice(0, -1)) node = node[k] ??= {};
    if (value == null) delete node[ks.at(-1)];
    else node[ks.at(-1)] = structuredClone(value);
  };
  const snapshot = (v) => ({ val: () => structuredClone(v), exists: () => v != null });
  return {
    root,
    ref: (path = '') => ({
      get: async () => snapshot(read(path)),
      set: async (value) => write(path, value),
      remove: async () => write(path, null),
      update: async (map) => {
        for (const [k, v] of Object.entries(map)) write(path ? `${path}/${k}` : k, v);
      },
      transaction: async (fn) => {
        const next = fn(read(path));
        if (next === undefined) return { committed: false, snapshot: snapshot(read(path)) };
        write(path, next);
        return { committed: true, snapshot: snapshot(next) };
      },
    }),
  };
}
