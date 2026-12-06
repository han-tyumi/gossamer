#!/usr/bin/env -S deno run -A
// Verifies or updates the recorded runtime floors in runtime.toml.
//
// Workflow:
//   - Reads the recorded floor for each runtime from runtime.toml.
//   - Verifies the floor: the recorded version should still PASS and the
//     version immediately below it should still FAIL.
//   - If the floor regressed (now fails), walks forward through versions
//     until tests pass and reports the new (higher) floor.
//   - If a fix lowered the floor (the version below now passes), walks
//     backward until tests fail and reports the new (lower) floor.
//
// Usage:
//   scripts/find-runtime-floor.ts                  # verify all three
//   scripts/find-runtime-floor.ts deno             # one runtime
//   scripts/find-runtime-floor.ts deno bun         # subset
//
// Caveat: accuracy is bounded by test coverage. Behavioral bugs only
// surface if the test suite exercises that behavior.

import { dirname, fromFileUrl, join } from "@std/path";

const ROOT = join(dirname(fromFileUrl(import.meta.url)), "..");
const FLOORS_FILE = join(ROOT, "runtime.toml");
const PROBE_TIMEOUT_SECS = 120;

type Runtime = "nodejs" | "deno" | "bun";
type Result = "PASS" | "FAIL" | "INSTALL_FAIL";

const RUNTIMES: Runtime[] = ["nodejs", "deno", "bun"];

const decoder = new TextDecoder();

/** Finds an executable on PATH, or undefined. */
function which(name: string): string | undefined {
  for (const dir of (Deno.env.get("PATH") ?? "").split(":")) {
    if (!dir) continue;
    try {
      if (Deno.statSync(join(dir, name)).isFile) return join(dir, name);
    } catch {
      // Not in this directory.
    }
  }
  return undefined;
}

// Per-version run limit, where a timeout command exists (GNU or Homebrew).
// Deno cannot kill the whole process tree a probe spawns, so the limit is
// delegated to `timeout`, which signals the process group. Without one (stock
// macOS) there is no limit, so a hanging run blocks forever.
const TIMEOUT = which("timeout") ?? which("gtimeout");
if (!TIMEOUT) {
  console.error(
    "warning: neither timeout nor gtimeout found; probes have no time limit and a hang will block (brew install coreutils)",
  );
}

async function run(
  cmd: string,
  args: string[],
): Promise<{ ok: boolean; stdout: string; stderr: string }> {
  try {
    const out = await new Deno.Command(cmd, {
      args,
      cwd: ROOT,
      stdout: "piped",
      stderr: "piped",
    }).output();
    return {
      ok: out.success,
      stdout: decoder.decode(out.stdout),
      stderr: decoder.decode(out.stderr),
    };
  } catch (e) {
    return { ok: false, stdout: "", stderr: String(e) };
  }
}

/** Reads one runtime's recorded floor from runtime.toml's `[floors]` table. */
function recordedFloor(toml: string, runtime: Runtime): string | undefined {
  return toml.match(new RegExp(`^${runtime} *= *"([^"]*)"`, "m"))?.[1];
}

function miseToolFor(runtime: Runtime): string {
  return runtime === "nodejs" ? "node" : runtime;
}

/**
 * Versions available via mise, sorted ascending (oldest first). Node is
 * restricted to majors >= 18 to skip very old EOL versions.
 */
async function availableVersions(runtime: Runtime): Promise<string[]> {
  const out = await run("mise", ["list-all", runtime]);
  if (!out.ok) {
    throw new Error(`mise list-all ${runtime} failed: ${out.stderr.trim()}`);
  }
  const lines = out.stdout.split("\n").map((l) => l.trim()).filter(Boolean);
  switch (runtime) {
    case "nodejs":
      return lines.filter((v) => Number(v.split(".")[0]) >= 18);
    case "deno":
      return lines.filter((v) => /^(1\.4[0-9]|2)/.test(v));
    case "bun":
      return lines.filter((v) => /^1\./.test(v));
  }
}

/**
 * Tests one runtime version. Installs it via mise if not already present.
 * PASS needs exit 0 AND gleeunit's summary: runs that die quietly exit 0.
 * A hang (event loop kept alive past a stuck test) is killed by the timeout
 * and counts as FAIL.
 */
async function testVersion(runtime: Runtime, version: string): Promise<Result> {
  const installed = await run("mise", ["install", `${runtime}@${version}`]);
  if (!installed.ok) return "INSTALL_FAIL";
  const probe = [
    "exec",
    `${miseToolFor(runtime)}@${version}`,
    "--",
    "gleam",
    "test",
    "--runtime",
    runtime,
  ];
  const out = TIMEOUT
    ? await run(TIMEOUT, [String(PROBE_TIMEOUT_SECS), "mise", ...probe])
    : await run("mise", probe);
  const summary = /[0-9]+ passed, no failures/.test(
    out.stdout + "\n" + out.stderr,
  );
  return out.ok && summary ? "PASS" : "FAIL";
}

/**
 * Walks versions from `start` (0-based index) in one direction and returns
 * the index of the first version with the expected result, or undefined.
 */
async function walk(
  runtime: Runtime,
  versions: string[],
  start: number,
  direction: 1 | -1,
  expected: Result,
): Promise<number | undefined> {
  for (let i = start; i >= 0 && i < versions.length; i += direction) {
    // Probes must run one at a time: each is a full test run, and the walk
    // stops at the first hit.
    // deno-lint-ignore no-await-in-loop
    const result = await testVersion(runtime, versions[i]);
    console.log(`    try ${versions[i].padEnd(10)} ... ${result}`);
    if (result === expected) return i;
  }
  return undefined;
}

async function updateFloor(runtime: Runtime, newFloor: string) {
  const toml = await Deno.readTextFile(FLOORS_FILE);
  const next = toml.replace(
    new RegExp(`^${runtime} *= *"[^"]*"`, "m"),
    `${runtime} = "${newFloor}"`,
  );
  await Deno.writeTextFile(FLOORS_FILE, next);
  console.log(`  -> updated ${FLOORS_FILE}: ${runtime} = "${newFloor}"`);
}

async function verifyRuntime(runtime: Runtime) {
  const toml = await Deno.readTextFile(FLOORS_FILE);
  const floor = recordedFloor(toml, runtime);
  if (!floor) {
    console.log(`${runtime}: no recorded floor in ${FLOORS_FILE}`);
    return;
  }

  console.log("");
  console.log(`=== ${runtime} (recorded floor: ${floor}) ===`);

  let versions: string[];
  try {
    versions = await availableVersions(runtime);
  } catch (e) {
    console.log(`  ${(e as Error).message}; skipping`);
    return;
  }
  const floorIdx = versions.indexOf(floor);
  if (floorIdx < 0) {
    console.log(
      `  recorded floor ${floor} not found in mise's available versions; skipping`,
    );
    return;
  }

  const floorResult = await testVersion(runtime, floor);
  console.log(`  floor       ${floor.padEnd(10)} ... ${floorResult}`);

  // An install failure says nothing about the floor, so leave it untouched
  // rather than treating it as a pass.
  if (floorResult === "INSTALL_FAIL") {
    console.log("  -> could not install the floor version; leaving it as is");
    return;
  }

  if (floorResult === "FAIL") {
    // Floor regressed: walk forward to find the new (higher) floor.
    console.log("  -> floor regressed; walking forward to find new floor");
    const idx = await walk(runtime, versions, floorIdx + 1, 1, "PASS");
    if (idx === undefined) {
      console.log(
        `  -> no passing version found through ${
          versions[versions.length - 1]
        }`,
      );
      return;
    }
    console.log(`  -> new floor: ${versions[idx]}`);
    await updateFloor(runtime, versions[idx]);
    return;
  }

  // Floor passes. Check whether a fix lowered it by trying the version below.
  if (floorIdx === 0) {
    console.log(
      "  -> floor is at the oldest available version; no room to go lower",
    );
    return;
  }
  const belowIdx = floorIdx - 1;
  const belowResult = await testVersion(runtime, versions[belowIdx]);
  console.log(
    `  below floor ${versions[belowIdx].padEnd(10)} ... ${belowResult}`,
  );

  if (belowResult === "FAIL") {
    console.log(`  -> floor unchanged: ${floor}`);
    return;
  }
  if (belowResult === "INSTALL_FAIL") {
    console.log("  -> could not install the version below; floor unchanged");
    return;
  }

  // Below the floor passes: walk further back to find the true new floor.
  console.log("  -> fix lowered the floor; walking backward to find new floor");
  const failIdx = await walk(runtime, versions, belowIdx - 1, -1, "FAIL");
  // The floor is the version just above the first FAIL; if every older
  // version passed, the oldest available version is the floor.
  const newFloor = failIdx === undefined ? versions[0] : versions[failIdx + 1];
  console.log(`  -> new floor: ${newFloor}`);
  await updateFloor(runtime, newFloor);
}

const requested = Deno.args.length === 0 ? RUNTIMES : Deno.args;
let unknown = false;
for (const r of requested) {
  if ((RUNTIMES as string[]).includes(r)) {
    // Runtimes are verified sequentially so their output does not interleave.
    // deno-lint-ignore no-await-in-loop
    await verifyRuntime(r as Runtime);
  } else {
    console.error(`Unknown runtime: ${r}`);
    unknown = true;
  }
}
if (unknown) Deno.exit(1);
