#!/usr/bin/env -S deno run -A
// Read-only drift report: prints a Markdown summary of everything that has
// moved upstream. Changes nothing in the repo. Run via `just outdated`.
//
// Usage: scripts/outdated.ts [--check]
//   --check  exit 1 if anything is outdated, a tracked issue is closed, or
//            any section could not be fully checked (a failed lookup or an
//            unknown issue state): an incomplete report must not pass.

import { dirname, fromFileUrl, join } from "@std/path";

const ROOT = join(dirname(fromFileUrl(import.meta.url)), "..");
const CHECK = Deno.args.includes("--check");
const GLEAM_CHANGELOG =
  "https://github.com/gleam-lang/gleam/blob/main/CHANGELOG.md";

/** Number of actionable findings; drives `--check`. */
let actionable = 0;

/** Number of "Could not check" notes; also fails `--check`. */
let unchecked = 0;

// --- helpers ---------------------------------------------------------------

type Run = { ok: boolean; stdout: string; stderr: string };

async function run(cmd: string, args: string[], cwd = ROOT): Promise<Run> {
  try {
    const out = await new Deno.Command(cmd, {
      args,
      cwd,
      stdout: "piped",
      stderr: "piped",
      env: { NO_COLOR: "1" },
    }).output();
    const dec = new TextDecoder();
    return {
      ok: out.success,
      stdout: dec.decode(out.stdout),
      stderr: dec.decode(out.stderr),
    };
  } catch (e) {
    return { ok: false, stdout: "", stderr: String(e) };
  }
}

async function fetchJson(url: string): Promise<unknown> {
  const res = await fetch(url, {
    headers: { "user-agent": "gossamer-outdated", accept: "application/json" },
    signal: AbortSignal.timeout(15_000),
  });
  if (!res.ok) throw new Error(`HTTP ${res.status} for ${url}`);
  return await res.json();
}

type Version = [number, number, number];

function parseVersion(text: string): Version | undefined {
  const m = text.match(/^v?(\d+)\.(\d+)(?:\.(\d+))?$/);
  return m ? [+m[1], +m[2], +(m[3] ?? 0)] : undefined;
}

function compare(a: Version, b: Version): number {
  for (let i = 0; i < 3; i++) if (a[i] !== b[i]) return a[i] - b[i];
  return 0;
}

/** Checks a Gleam/Hex requirement such as `>= 1.0.0 and < 2.0.0`. */
function satisfies(version: string, requirement: string): boolean {
  const v = parseVersion(version);
  if (!v) return true;
  return requirement.split(/\s+or\s+/).some((alt) =>
    alt.split(/\s+and\s+/).every((clause) => {
      const m = clause.trim().match(/^(>=|<=|==|~>|>|<)?\s*(\S+)$/);
      const bound = m && parseVersion(m[2]);
      if (!m || !bound) return true;
      const c = compare(v, bound);
      switch (m[1]) {
        case ">=":
          return c >= 0;
        case "<=":
          return c <= 0;
        case ">":
          return c > 0;
        case "<":
          return c < 0;
        case "~>": {
          const parts = m[2].split(".").length;
          const upper: Version = parts >= 3
            ? [bound[0], bound[1] + 1, 0]
            : [bound[0] + 1, 0, 0];
          return c >= 0 && compare(v, upper) < 0;
        }
        default:
          return c === 0;
      }
    })
  );
}

async function readText(path: string): Promise<string> {
  return await Deno.readTextFile(join(ROOT, path));
}

function table(header: string[], rows: string[][]): string {
  const line = (cells: string[]) => `| ${cells.join(" | ")} |`;
  return [
    line(header),
    line(header.map(() => "---")),
    ...rows.map(line),
  ].join("\n");
}

function note(message: string): string {
  unchecked++;
  return `_Could not check: ${message}_`;
}

// --- 1. tools --------------------------------------------------------------

type MiseOutdated = {
  requested?: string | null;
  current?: string | null;
  bump?: string | null;
  latest?: string | null;
};

/**
 * Whether a `mise outdated --bump` entry is real drift. mise also lists a
 * tool that is pinned at its latest version but not installed (as in CI,
 * where only Deno is installed), with `bump: null` and `latest` equal to the
 * pin; that is not drift.
 */
function drifted(t: MiseOutdated): boolean {
  const target = t.bump ?? t.latest ?? undefined;
  return target !== undefined && target !== (t.requested ?? t.current);
}

async function tools(): Promise<string> {
  const r = await run("mise", ["outdated", "--bump", "--json"]);
  if (!r.ok) return note(`mise outdated failed: ${r.stderr.trim()}`);
  const data = JSON.parse(r.stdout || "{}") as Record<string, MiseOutdated>;
  const rows = Object.entries(data).filter(([, t]) => drifted(t)).map((
    [name, t],
  ) => [
    `\`${name}\``,
    t.requested ?? t.current ?? "?",
    t.bump ?? t.latest ?? "?",
  ]);
  if (rows.length === 0) return "Up to date.";
  actionable += rows.length;
  return table(["Tool", "Pinned", "Latest"], rows);
}

// --- 2. gleam packages -----------------------------------------------------

type Locked = { name: string; version: string; dirs: string[] };

/** Direct-dependency constraints from a gleam.toml. */
function constraints(toml: string): Map<string, string> {
  const out = new Map<string, string>();
  let inDeps = false;
  for (const line of toml.split("\n")) {
    const section = line.match(/^\[(.+)\]\s*$/);
    if (section) inDeps = /^(dev-)?dependencies$/.test(section[1]);
    const m = inDeps && line.match(/^([a-z0-9_]+)\s*=\s*"([^"]+)"/);
    if (m) out.set(m[1], m[2]);
  }
  return out;
}

async function lockedPackages(): Promise<Locked[]> {
  const dirs = ["."];
  for await (const e of Deno.readDir(join(ROOT, "examples"))) {
    if (e.isDirectory) dirs.push(`examples/${e.name}`);
  }
  const byKey = new Map<string, Locked>();
  dirs.sort();
  const manifests = await Promise.all(
    dirs.map((dir) => readText(join(dir, "manifest.toml")).catch(() => "")),
  );
  dirs.forEach((dir, i) => {
    for (
      const m of manifests[i].matchAll(
        /\{ name = "([^"]+)", version = "([^"]+)"[^}]*source = "hex"/g,
      )
    ) {
      const key = `${m[1]}@${m[2]}`;
      const entry = byKey.get(key) ??
        { name: m[1], version: m[2], dirs: [] };
      entry.dirs.push(dir === "." ? "root" : dir);
      byKey.set(key, entry);
    }
  });
  return [...byKey.values()];
}

async function gleamPackages(): Promise<string> {
  const locked = await lockedPackages();
  const reqs = new Map<string, string>();
  for (const f of ["gleam.toml", "examples/basic/gleam.toml"]) {
    for (const [k, v] of constraints(await readText(f).catch(() => ""))) {
      if (!reqs.has(k)) reqs.set(k, v);
    }
  }
  const names = [...new Set(locked.map((p) => p.name))];
  const latest = new Map<string, string | Error>();
  await Promise.all(names.map(async (name) => {
    try {
      const d = await fetchJson(`https://hex.pm/api/packages/${name}`) as {
        latest_stable_version?: string;
        latest_version?: string;
      };
      latest.set(name, d.latest_stable_version ?? d.latest_version ?? "");
    } catch (e) {
      latest.set(name, e as Error);
    }
  }));

  const rows: string[][] = [];
  const failed: string[] = [];
  for (const p of locked) {
    const l = latest.get(p.name);
    if (l instanceof Error || !l) {
      failed.push(p.name);
      continue;
    }
    if (l === p.version) continue;
    const a = parseVersion(p.version);
    const b = parseVersion(l);
    if (a && b && compare(a, b) >= 0) continue;
    const req = reqs.get(p.name);
    const outside = req && !satisfies(l, req)
      ? `**outside** \`${req}\``
      : req
      ? "within constraint"
      : "transitive";
    rows.push([
      `\`${p.name}\``,
      p.version,
      l,
      outside,
      `[diff](https://diff.hex.pm/diff/${p.name}/${p.version}..${l})`,
      p.dirs.join(", "),
    ]);
  }
  actionable += rows.length;
  const parts = [
    rows.length === 0 ? "Up to date." : table(
      ["Package", "Locked", "Latest", "Constraint", "Diff", "In"],
      rows,
    ),
  ];
  if (failed.length > 0) {
    parts.push(
      note(`Hex lookup failed for ${[...new Set(failed)].join(", ")}`),
    );
  }
  return parts.join("\n\n");
}

// --- 3. deno packages ------------------------------------------------------

async function denoPackages(): Promise<string> {
  const r = await run("deno", ["outdated"]);
  if (!r.ok) return note(`deno outdated failed: ${r.stderr.trim()}`);
  const rows: string[][] = [];
  for (const line of r.stdout.split("\n")) {
    const cells = line.split("\u2502").map((c) => c.trim()).filter((c) => c);
    if (cells.length === 4 && cells[0] !== "Package") {
      rows.push([`\`${cells[0]}\``, cells[1], cells[2], cells[3]]);
    }
  }
  if (rows.length === 0) return "Up to date.";
  actionable += rows.length;
  return table(["Package", "Current", "Update", "Latest"], rows);
}

// --- 4. github actions -----------------------------------------------------

/** Full `vX.Y.Z` from the trailing comment, else from the ref itself. */
function actionVersion(
  ref: string,
  comment?: string,
): string | undefined {
  const m = (comment ?? ref).match(/^v?\d+\.\d+\.\d+/);
  return m?.[0];
}

async function githubActions(): Promise<string> {
  const unparsed = new Map<string, Set<string>>();
  const used = new Map<
    string,
    { repo: string; version: string; files: Set<string> }
  >();
  const dir = join(ROOT, ".github/workflows");
  for await (const e of Deno.readDir(dir)) {
    if (!/\.ya?ml$/.test(e.name)) continue;
    const text = await Deno.readTextFile(join(dir, e.name));
    const re =
      /uses:\s*([\w.-]+\/[\w.-]+)(?:\/\S*)?@(\S+)(?:[ \t]+#[ \t]*(\S+))?[ \t]*$/gm;
    for (const m of text.matchAll(re)) {
      const version = actionVersion(m[2], m[3]);
      if (!version) {
        const id = `${m[1]}@${m[2]}${m[3] ? ` # ${m[3]}` : ""}`;
        const files = unparsed.get(id) ?? new Set<string>();
        files.add(e.name);
        unparsed.set(id, files);
        continue;
      }
      const key = `${m[1]}@${version}`;
      const entry = used.get(key) ??
        { repo: m[1], version, files: new Set<string>() };
      entry.files.add(e.name);
      used.set(key, entry);
    }
  }
  const rows: string[][] = [];
  const failed: string[] = [];
  const results = await Promise.all([...used.values()].map(async (u) => {
    const r = await run("git", [
      "ls-remote",
      "--tags",
      "--refs",
      `https://github.com/${u.repo}`,
    ]);
    return { u, r };
  }));
  for (const { u, r } of results) {
    if (!r.ok) {
      failed.push(u.repo);
      continue;
    }
    let best: { tag: string; v: Version } | undefined;
    for (const line of r.stdout.split("\n")) {
      const tag = line.split("refs/tags/")[1];
      const v = tag && /^v?\d+\.\d+\.\d+$/.test(tag)
        ? parseVersion(tag)
        : undefined;
      if (tag && v && (!best || compare(v, best.v) > 0)) best = { tag, v };
    }
    const current = parseVersion(u.version);
    if (!best || !current || compare(best.v, current) <= 0) continue;
    rows.push([
      `\`${u.repo}\``,
      u.version,
      best.tag,
      [...u.files].join(", "),
    ]);
  }
  actionable += rows.length;
  const parts = [
    rows.length === 0 && unparsed.size === 0
      ? "Up to date."
      : rows.length === 0
      ? "No outdated pins among those with a parseable version."
      : table(["Action", "Pinned", "Latest", "In"], rows),
  ];
  if (unparsed.size > 0) {
    parts.push(
      table(
        ["Action pin", "In"],
        [...unparsed].map(([id, f]) => [`\`${id}\``, [...f].sort().join(", ")]),
      ),
      note(
        `version could not be parsed for ${unparsed.size} pin(s); use a ` +
          "full `# vX.Y.Z` comment or a `vX.Y.Z` ref",
      ),
    );
  }
  if (failed.length > 0) {
    parts.push(note(`tag lookup failed for ${failed.join(", ")}`));
  }
  return parts.join("\n\n");
}

// --- 5. upstream issues ----------------------------------------------------

type Ref = { owner: string; repo: string; kind: string; num: string };

async function trackedFiles(): Promise<string[]> {
  const r = await run("git", [
    "ls-files",
    "--",
    "src",
    "test",
    "docs",
    "scripts",
    ".justfile",
    ":(glob)*.md",
  ]);
  if (!r.ok) throw new Error(r.stderr.trim());
  return r.stdout.split("\n").filter((f) =>
    f && f !== "CHANGELOG.md" && !f.endsWith(".ffi.mjs")
  );
}

async function issueState(ref: Ref, haveGh: boolean): Promise<string> {
  const path = `repos/${ref.owner}/${ref.repo}/issues/${ref.num}`;
  let data: { state?: string; pull_request?: { merged_at?: string | null } };
  const gh = haveGh ? await run("gh", ["api", path]) : undefined;
  if (gh?.ok) {
    data = JSON.parse(gh.stdout);
  } else {
    // `gh` missing or its lookup failed (e.g. unauthenticated): go anonymous.
    data = await fetchJson(`https://api.github.com/${path}`) as typeof data;
  }
  if (data.pull_request?.merged_at) return "merged";
  return data.state === "open" || data.state === "closed"
    ? data.state
    : "unknown";
}

async function upstreamIssues(): Promise<string> {
  const files = new Map<string, { ref: Ref; files: Set<string> }>();
  const re =
    /https:\/\/github\.com\/([\w.-]+)\/([\w.-]+)\/(issues|pull)\/(\d+)/g;
  const names = await trackedFiles();
  const texts = await Promise.all(
    names.map((f) => readText(f).catch(() => "")),
  );
  names.forEach((file, i) => {
    const text = texts[i];
    for (const m of text.matchAll(re)) {
      const key = `${m[1]}/${m[2]}#${m[4]}`;
      const entry = files.get(key) ??
        {
          ref: { owner: m[1], repo: m[2], kind: m[3], num: m[4] },
          files: new Set<string>(),
        };
      entry.files.add(file);
      files.set(key, entry);
    }
  });
  const entries = [...files.entries()].sort(([a], [b]) => a.localeCompare(b));
  const haveGh = (await run("gh", ["--version"])).ok;
  const states = await Promise.all(entries.map(async ([, e]) => {
    try {
      return await issueState(e.ref, haveGh);
    } catch {
      return "unknown";
    }
  }));
  const rows = entries.map(([k, { ref, files: f }], i) => {
    const url =
      `https://github.com/${ref.owner}/${ref.repo}/${ref.kind}/${ref.num}`;
    return [`[${k}](${url})`, states[i], [...f].sort().join(", ")];
  });
  const closed = states.filter((s) => s === "closed" || s === "merged").length;
  actionable += closed;
  const unknown = states.filter((s) => s === "unknown").length;
  const parts = [
    rows.length === 0
      ? "No upstream issues referenced."
      : `${closed} closed or merged (actionable), ${
        states.length - closed - unknown
      } open, ${unknown} unknown.\n\n${
        table(["Issue", "State", "Referenced in"], rows)
      }`,
  ];
  if (unknown > 0) {
    parts.push(note(`state lookup failed for ${unknown} issue(s)`));
  }
  return parts.join("\n\n");
}

// --- 6. compiler -----------------------------------------------------------

async function compiler(): Promise<string> {
  const mise = await readText("mise.toml");
  const toml = await readText("gleam.toml");
  const pin = mise.match(/^gleam\s*=\s*"([^"]+)"/m)?.[1];
  const req = toml.match(/^gleam\s*=\s*"([^"]+)"/m)?.[1];
  if (!pin || !req) return note("could not read the Gleam pin or constraint");
  const lines = [`Pinned \`${pin}\`; gleam.toml requires \`${req}\`.`];
  if (!satisfies(pin, req)) {
    actionable++;
    lines.push(`**Pin violates the gleam.toml constraint.**`);
  }
  const r = await run("mise", ["outdated", "--bump", "--json"]);
  if (!r.ok) return [...lines, note("mise outdated failed")].join("\n\n");
  const latest = (JSON.parse(r.stdout || "{}") as Record<
    string,
    MiseOutdated
  >)["gleam"];
  if (latest && drifted(latest)) {
    lines.push(
      `Latest is \`${
        latest.bump ?? latest.latest
      }\`; read the [changelog](${GLEAM_CHANGELOG}) for new warnings, deprecations and features.`,
    );
  } else {
    lines.push("Pin is up to date.");
  }
  return lines.join("\n\n");
}

// --- main ------------------------------------------------------------------

const NEXT_STEPS =
  "Follow [docs/contributing/maintenance.md](./docs/contributing/maintenance.md) to refresh tools and dependencies, then run `just gate`.";

async function section(title: string, fn: () => Promise<string>) {
  let body: string;
  try {
    body = await fn();
  } catch (e) {
    body = note(e instanceof Error ? e.message : String(e));
  }
  console.log(`## ${title}\n\n${body}\n`);
}

console.log("# Outdated report\n");
await section("Tools", tools);
await section("Gleam packages", gleamPackages);
await section("Deno packages", denoPackages);
await section("GitHub Actions", githubActions);
await section("Upstream issues", upstreamIssues);
await section("Compiler", compiler);
console.log(`## Next steps\n\n${NEXT_STEPS}`);

if (CHECK && (actionable > 0 || unchecked > 0)) Deno.exit(1);
