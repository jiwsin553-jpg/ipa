// Lightweight Swift sanity check: balanced braces/brackets/parens outside
// strings and comments. Complements check_swift_braces.js.
const fs = require("fs");
const path = require("path");

function walk(dir) {
  return fs.readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const p = path.join(dir, e.name);
    return e.isDirectory() ? walk(p) : [p];
  });
}

const roots = ["BznWater", "BznWaterWidget", "BznWaterTests"];
const files = roots
  .filter((r) => fs.existsSync(r))
  .flatMap((r) => walk(r))
  .filter((f) => f.endsWith(".swift"));

let problems = 0;
for (const file of files) {
  const src = fs.readFileSync(file, "utf8");
  const stack = [];
  let line = 1;
  let i = 0;
  let state = "code"; // code | line | block | string | multi
  while (i < src.length) {
    const c = src[i];
    const n = src[i + 1];
    if (c === "\n") line++;

    if (state === "line") {
      if (c === "\n") state = "code";
      i++;
      continue;
    }
    if (state === "block") {
      if (c === "*" && n === "/") {
        state = "code";
        i += 2;
      } else i++;
      continue;
    }
    if (state === "multi") {
      if (c === '"' && src.startsWith('"""', i)) {
        state = "code";
        i += 3;
      } else i++;
      continue;
    }
    if (state === "string") {
      if (c === "\\") {
        i += 2;
        continue;
      }
      if (c === '"') state = "code";
      i++;
      continue;
    }

    // code state
    if (c === "/" && n === "/") {
      state = "line";
      i += 2;
      continue;
    }
    if (c === "/" && n === "*") {
      state = "block";
      i += 2;
      continue;
    }
    if (c === '"' && src.startsWith('"""', i)) {
      state = "multi";
      i += 3;
      continue;
    }
    if (c === '"') {
      state = "string";
      i++;
      continue;
    }
    if (c === "(" || c === "[" || c === "{") stack.push({ c, line });
    if (c === ")" || c === "]" || c === "}") {
      const open = stack.pop();
      const pair = { ")": "(", "]": "[", "}": "{" }[c];
      if (!open || open.c !== pair) {
        console.log(`MISMATCH ${file}:${line} expected ${open ? open.c : "none"}`);
        problems++;
        break;
      }
    }
    i++;
  }
  if (state === "string" || state === "multi" || state === "block") {
    console.log(`UNTERMINATED ${state} in ${file}`);
    problems++;
  }
  if (stack.length) {
    console.log(`UNCLOSED ${stack.length} in ${file} (line ${stack[0].line})`);
    problems++;
  }
}

if (problems === 0) {
  console.log(`All ${files.length} Swift files have balanced delimiters.`);
} else {
  console.log(`${problems} problem(s) found.`);
  process.exitCode = 1;
}
