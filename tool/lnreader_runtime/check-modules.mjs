// Fails when a published LNReader plugin uses a module, or a member of an
// `@libs/*` module, that the built runtime does not provide. Needs no npm install.
//
//   node check-modules.mjs
import fs from 'node:fs';
import vm from 'node:vm';

const MANIFEST = 'https://raw.githubusercontent.com/lnreader/lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json';
const runtime = fs.readFileSync(new URL('../../assets/lnreader/runtime.js', import.meta.url), 'utf8');

const get = async url => {
  const res = await fetch(url, { signal: AbortSignal.timeout(30000) });
  if (!res.ok) throw new Error(`HTTP ${res.status} ${url}`);
  return res.text();
};

const plugins = JSON.parse(await get(MANIFEST));
const users = new Map(); // module name -> plugin ids
const members = new Map(); // "module member" -> plugin ids
const add = (map, key, id) => {
  if (!map.has(key)) map.set(key, new Set());
  map.get(key).add(id);
};
// Exported values (the rest of the exports are functions, seen as `(0,x.name)(`).
const VALUES = 'NovelStatus|FilterTypes|PluginError|storage|localStorage|sessionStorage|defaultCover';
/** Members of `@libs/*` modules that minified plugin [code] reads. */
const scanMembers = (code, id) => {
  for (const [, variable, module] of code.matchAll(/\b([\w$]+)=require\("(@libs\/[^"]+)"\)/g)) {
    const v = variable.replace(/\$/g, '\\$');
    const uses = new RegExp(`\\(0,${v}\\.(\\w+)\\)\\(|(?<![\\w$.])${v}\\.(${VALUES})\\b`, 'g');
    for (const [, fn, value] of code.matchAll(uses)) add(members, `${module} ${fn || value}`, id);
  }
};
let next = 0;
let unread = 0;
await Promise.all(
  Array.from({ length: 12 }, async () => {
    while (next < plugins.length) {
      const plugin = plugins[next++];
      try {
        const code = await get(plugin.url);
        for (const [, name] of code.matchAll(/\brequire\("([^"]+)"\)/g)) add(users, name, plugin.id);
        scanMembers(code, plugin.id);
      } catch (e) {
        unread++;
        console.warn(`skip ${plugin.id}: ${e.message}`);
      }
    }
  }),
);

// Ask the runtime itself what each module exports: a probe plugin reports it.
const context = vm.createContext({ __host: () => null });
vm.runInContext(runtime, context);
const probe = `const out = {};
for (const m of ${JSON.stringify([...users.keys()])}) {
  try { out[m] = Object.keys(require(m)); } catch (_) { out[m] = null; }
}
exports.default = { name: out, popularNovels() {} };`;
context.probe = probe;
const provided = JSON.parse(vm.runInContext("__lnr.load('probe', probe)", context)).name;

const missing = [
  ...[...users].filter(([name]) => !provided[name]),
  ...[...members].filter(([key]) => {
    const [module, member] = key.split(' ');
    return provided[module] && !provided[module].includes(member);
  }),
];
for (const [name, ids] of missing) {
  console.error(`MISSING ${name}: ${ids.size} plugin(s), e.g. ${[...ids].slice(0, 5).join(', ')}`);
}
console.log(`${plugins.length} plugins, ${users.size} modules, ${missing.length} missing, ${unread} unread`);
// Too many failed downloads means the result proves nothing.
if (missing.length || unread > plugins.length / 10) process.exit(1);
