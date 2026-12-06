#!/usr/bin/env -S deno run -A
// Renders runtime-floor badges into README.md from runtime.toml.
//
// Replaces the content between the marker comments (each on its own line):
//   <!-- floors-badges:start --> ... <!-- floors-badges:end -->
// Idempotent, so it is safe to run repeatedly. Lefthook runs it when
// runtime.toml changes, and CI and the release workflow run it to catch drift.
//
// Usage: scripts/render-runtime-floors.ts [--root <dir>]
//   --root  repository root to read and write (default: this checkout)

import { dirname, fromFileUrl, join } from "@std/path";

const START = "<!-- floors-badges:start -->";
const END = "<!-- floors-badges:end -->";

function rootDir(): string {
  const i = Deno.args.indexOf("--root");
  if (i >= 0 && Deno.args[i + 1]) return Deno.args[i + 1];
  return join(dirname(fromFileUrl(import.meta.url)), "..");
}

/** Reads one runtime's floor from runtime.toml's `[floors]` table. */
function readFloor(toml: string, runtime: string): string {
  const m = toml.match(new RegExp(`^${runtime} *= *"([^"]*)"`, "m"));
  if (!m) throw new Error(`no ${runtime} floor in runtime.toml`);
  return m[1];
}

// Shields.io split-style badges to match the Hex badges above: default
// dark-grey label on the left, brand-color value on the right. Each badge
// links to its runtime homepage.
function renderBadges(toml: string): string[] {
  const node = readFloor(toml, "nodejs");
  const deno = readFloor(toml, "deno");
  const bun = readFloor(toml, "bun");
  return [
    `[![Node.js](https://img.shields.io/badge/Node.js-%3E%3D%20${node}-339933?logo=nodedotjs&logoColor=fff)](https://nodejs.org/)`,
    `[![Deno](https://img.shields.io/badge/Deno-%3E%3D%20${deno}-70ffaf?logo=deno&logoColor=fff)](https://deno.com/)`,
    `[![Bun](https://img.shields.io/badge/Bun-%3E%3D%20${bun}-fbf0df?logo=bun&logoColor=fff)](https://bun.sh/)`,
  ];
}

/** Replaces the lines between the markers, leaving everything else alone. */
function replaceBetween(readme: string, content: string[]): string {
  const out: string[] = [];
  let skipping = false;
  let sawStart = false;
  let sawEnd = false;
  for (const line of readme.split("\n")) {
    if (line.includes(START)) {
      out.push(line, ...content);
      skipping = true;
      sawStart = true;
    } else if (line.includes(END)) {
      out.push(line);
      skipping = false;
      sawEnd = true;
    } else if (!skipping) {
      out.push(line);
    }
  }
  // A missing end marker would silently delete the rest of the README.
  if (!sawStart || !sawEnd) {
    throw new Error(`README.md needs both ${START} and ${END} markers`);
  }
  return out.join("\n");
}

const root = rootDir();
const toml = await Deno.readTextFile(join(root, "runtime.toml"));
const readmePath = join(root, "README.md");
const readme = await Deno.readTextFile(readmePath);
await Deno.writeTextFile(
  readmePath,
  replaceBetween(readme, renderBadges(toml)),
);

// Canonicalize the rewritten Markdown so spacing matches deno fmt, which
// avoids a race with the parallel deno-format lefthook hook. Best effort:
// the render itself already succeeded.
await new Deno.Command(Deno.execPath(), {
  args: ["fmt", "-q", readmePath],
  stdout: "null",
  stderr: "null",
}).output().catch(() => {});

console.log("Rendered floors -> README.md");
