#!/usr/bin/env -S deno run
// CI check: a pull request that changes a floor in runtime.toml must also add
// a change file under .changeset/, because a floor change always needs a
// changelog entry (see "Versioning a floor change" in CONTRIBUTING.md).
//
// Usage: <changed files as JSON lines> | scripts/check-floor-changeset.ts
// Each line is `{"filename": "...", "patch": "..."}` as returned by GitHub's
// "list pull request files" API. Exits 1 when a floor changed without a
// .changeset/*.md file.

export type ChangedFile = { filename: string; patch?: string };

/** True when the patch adds or removes a floor line, not just a comment. */
function touchesFloor(file: ChangedFile): boolean {
  if (file.filename !== "runtime.toml") return false;
  // GitHub omits the patch for very large diffs; assume the worst.
  if (file.patch === undefined) return true;
  return /^[+-](nodejs|deno|bun) *=/m.test(file.patch);
}

/** Returns an error message, or undefined when the changed files are fine. */
export function check(files: ChangedFile[]): string | undefined {
  const floorChanged = files.some(touchesFloor);
  const hasChangeFile = files.some((f) =>
    /^\.changeset\/[^/]+\.md$/.test(f.filename)
  );
  if (floorChanged && !hasChangeFile) {
    return "A runtime floor in runtime.toml changed but no change file was " +
      "added under .changeset/. A floor change needs a changelog entry that " +
      'names the new minimum; see "Versioning a floor change" in ' +
      "CONTRIBUTING.md.";
  }
  return undefined;
}

if (import.meta.main) {
  const input = await new Response(Deno.stdin.readable).text();
  const files = input.split("\n").map((l) => l.trim()).filter(Boolean)
    .map((l) => JSON.parse(l) as ChangedFile);
  const error = check(files);
  if (error) {
    console.error(`error: ${error}`);
    Deno.exit(1);
  }
  console.log("Runtime-floor change file check passed.");
}
