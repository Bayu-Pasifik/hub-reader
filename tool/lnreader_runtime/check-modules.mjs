// Fails when a published LNReader plugin require()s a module that
// src/runtime.js does not provide. Needs no npm install.
//
//   node check-modules.mjs
import fs from 'node:fs';

const MANIFEST = 'https://raw.githubusercontent.com/lnreader/lnreader-plugins/plugins/v3.0.0/.dist/plugins.min.json';
const runtime = fs.readFileSync(new URL('./src/runtime.js', import.meta.url), 'utf8');

const get = async url => {
  const res = await fetch(url, { signal: AbortSignal.timeout(30000) });
  if (!res.ok) throw new Error(`HTTP ${res.status} ${url}`);
  return res.text();
};

const plugins = JSON.parse(await get(MANIFEST));
const users = new Map(); // module name -> plugin ids
let next = 0;
let unread = 0;
await Promise.all(
  Array.from({ length: 12 }, async () => {
    while (next < plugins.length) {
      const plugin = plugins[next++];
      try {
        for (const [, name] of (await get(plugin.url)).matchAll(/\brequire\("([^"]+)"\)/g)) {
          if (!users.has(name)) users.set(name, new Set());
          users.get(name).add(plugin.id);
        }
      } catch (e) {
        unread++;
        console.warn(`skip ${plugin.id}: ${e.message}`);
      }
    }
  }),
);

const missing = [...users].filter(([name]) => !runtime.includes(`'${name}'`));
for (const [name, ids] of missing) {
  console.error(`MISSING ${name}: ${ids.size} plugin(s), e.g. ${[...ids].slice(0, 5).join(', ')}`);
}
console.log(`${plugins.length} plugins, ${users.size} modules, ${missing.length} missing, ${unread} unread`);
// Too many failed downloads means the result proves nothing.
if (missing.length || unread > plugins.length / 10) process.exit(1);
