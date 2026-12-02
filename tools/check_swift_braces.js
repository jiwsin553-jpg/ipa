const fs = require('fs');
const path = require('path');
function walk(dir, out = []) {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p, out);
    else if (e.name.endsWith('.swift')) out.push(p);
  }
  return out;
}
let bad = 0;
for (const file of walk('BznWater').concat(walk('BznWaterWidget'), walk('BznWaterTests'))) {
  const src = fs.readFileSync(file, 'utf8');
  let i = 0, depth = 0, line = 1, inString = false, inMultiline = false, inLineComment = false, inBlock = false, inChar = false;
  let minDepthLine = 0;
  while (i < src.length) {
    const c = src[i], n = src[i + 1];
    if (c === '\n') line++;
    if (inLineComment) { if (c === '\n') inLineComment = false; i++; continue; }
    if (inBlock) { if (c === '*' && n === '/') { inBlock = false; i += 2; } else i++; continue; }
    if (inMultiline) { if (c === '"' && src.startsWith('"""', i)) { inMultiline = false; i += 3; } else i++; continue; }
    if (inString) {
      if (c === '\\') { i += 2; continue; }
      if (c === '"') inString = false;
      i++; continue;
    }
    if (c === '/' && n === '/') { inLineComment = true; i += 2; continue; }
    if (c === '/' && n === '*') { inBlock = true; i += 2; continue; }
    if (c === '"' && src.startsWith('"""', i)) { inMultiline = true; i += 3; continue; }
    if (c === '"') { inString = true; i++; continue; }
    if (c === '{') depth++;
    if (c === '}') { depth--; if (depth < 0) { console.log(`NEGATIVE ${file}:${line}`); bad++; break; } }
    i++;
  }
  if (depth !== 0) { console.log(`UNBALANCED ${file}: ${depth}`); bad++; }
}
console.log(bad === 0 ? 'All Swift files have balanced braces.' : `${bad} problem(s)`);
