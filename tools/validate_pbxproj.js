// Minimal OpenStep plist parser + referential integrity check for project.pbxproj
const fs = require('fs');
const path = process.argv[2] || 'BznWater.xcodeproj/project.pbxproj';
const src = fs.readFileSync(path, 'utf8');

let i = 0;
function skipWs() {
  for (;;) {
    while (i < src.length && /\s/.test(src[i])) i++;
    if (src.startsWith('/*', i)) {
      const end = src.indexOf('*/', i + 2);
      if (end < 0) throw new Error('unterminated comment at ' + i);
      i = end + 2;
      continue;
    }
    if (src.startsWith('//', i)) {
      const end = src.indexOf('\n', i);
      i = end < 0 ? src.length : end + 1;
      continue;
    }
    break;
  }
}
function parseString() {
  skipWs();
  if (src[i] === '"') {
    i++;
    let out = '';
    while (src[i] !== '"') {
      if (src[i] === '\\') { out += src[i + 1]; i += 2; }
      else out += src[i++];
    }
    i++;
    return out;
  }
  if (src[i] === '<') {
    const end = src.indexOf('>', i);
    const out = src.slice(i, end + 1);
    i = end + 1;
    return out;
  }
  let start = i;
  while (i < src.length && !/[\s=;,){}]/.test(src[i])) i++;
  return src.slice(start, i);
}
function parseValue() {
  skipWs();
  if (src[i] === '{') return parseDict();
  if (src[i] === '(') return parseArray();
  return parseString();
}
function parseDict() {
  skipWs();
  if (src[i] !== '{') throw new Error('expected { at ' + i);
  i++;
  const obj = {};
  for (;;) {
    skipWs();
    if (src[i] === '}') { i++; return obj; }
    const key = parseString();
    skipWs();
    if (src[i] !== '=') throw new Error('expected = after ' + key + ' at ' + i);
    i++;
    obj[key] = parseValue();
    skipWs();
    if (src[i] === ';') i++;
    else throw new Error('expected ; after ' + key + ' at ' + i);
  }
}
function parseArray() {
  skipWs();
  if (src[i] !== '(') throw new Error('expected ( at ' + i);
  i++;
  const arr = [];
  for (;;) {
    skipWs();
    if (src[i] === ')') { i++; return arr; }
    arr.push(parseValue());
    skipWs();
    if (src[i] === ',') i++;
    else if (src[i] !== ')') throw new Error('expected , at ' + i);
  }
}

const root = parseDict();
skipWs();
if (i < src.length) throw new Error('trailing data at ' + i + ': ' + JSON.stringify(src.slice(i, i + 40)));

const objs = root.objects;
const errors = [];
const ids = new Set(Object.keys(objs));
const ref = (id, where) => { if (!ids.has(id)) errors.push(`${where}: missing object ${id}`); };

if (!ids.has(root.rootObject)) errors.push('rootObject missing');
for (const [id, o] of Object.entries(objs)) {
  if (o.isa === 'PBXBuildFile') ref(o.fileRef, `${id} fileRef`);
  if (o.buildPhases) o.buildPhases.forEach(p => ref(p, `${id} buildPhase`));
  if (o.children) o.children.forEach(c => ref(c, `${id} child`));
  if (o.files) o.files.forEach(f => ref(f, `${id} file`));
  if (o.dependencies) o.dependencies.forEach(d => ref(d, `${id} dependency`));
  if (o.productReference) ref(o.productReference, `${id} product`);
  if (o.buildConfigurationList) ref(o.buildConfigurationList, `${id} configList`);
  if (o.buildConfigurations) o.buildConfigurations.forEach(c => ref(c, `${id} config`));
  if (o.targetProxy) ref(o.targetProxy, `${id} proxy`);
  if (o.containerPortal) ref(o.containerPortal, `${id} portal`);
  if (o.remoteGlobalIDString) ref(o.remoteGlobalIDString, `${id} remoteTarget`);
  if (o.target) ref(o.target, `${id} target`);
  if (o.mainGroup) ref(o.mainGroup, 'mainGroup');
  if (o.productRefGroup) ref(o.productRefGroup, 'productRefGroup');
  if (o.targets) o.targets.forEach(t => ref(t, 'project target'));
}

// Every PBXFileReference must be reachable from a group.
const reachable = new Set();
(function walk(id) {
  if (!ids.has(id) || reachable.has(id)) return;
  reachable.add(id);
  const o = objs[id];
  if (o && o.children) o.children.forEach(walk);
})(objs[root.rootObject].mainGroup);
for (const [id, o] of Object.entries(objs)) {
  if (o.isa === 'PBXFileReference' && !reachable.has(id)) errors.push(`file reference not in project tree: ${id} ${o.path}`);
}

// Build phases need a matching target and vice versa.
for (const [id, o] of Object.entries(objs)) {
  if (o.isa === 'PBXNativeTarget') {
    if (!o.buildConfigurationList) errors.push(`${id} without configuration list`);
    if (!objs[o.productReference]) errors.push(`${id} bad product`);
  }
}

if (errors.length) {
  console.error('FAIL');
  errors.forEach(e => console.error(' - ' + e));
  process.exit(1);
}
console.log(`OK: ${ids.size} objects, ${Object.values(objs).filter(o => o.isa === 'PBXNativeTarget').length} targets`);
for (const [id, o] of Object.entries(objs)) {
  if (o.isa === 'PBXNativeTarget') {
    const phases = o.buildPhases.map(p => objs[p].isa.replace('PBX', '').replace('BuildPhase', '')).join(', ');
    console.log(` - ${o.name}: ${phases}`);
  }
}
