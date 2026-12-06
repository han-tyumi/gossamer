#!/usr/bin/env -S deno run
// CI check: a pull request that changes runtime.toml must also add a change
// file under .changeset/, because a floor change always needs a changelog
// entry (see "Versioning a floor change" in CONTRIBUTING.md).
//
// Usage: <list of changed paths, one per line> | scripts/check-floor-changeset.ts
// Exits 1 when runtime.toml changed without a .changeset/*.md file.

/** Returns an error message, or undefined when the changed paths are fine. */
export function check(paths: string[]): string | undefined {
  const floorChanged = paths.includes("runtime.toml");
  const hasChangeFile = paths.some((p) => /^\.changeset\/[^/]+\.md$/.test(p));
  if (floorChanged && !hasChangeFile) {
    return "runtime.toml changed but no change file was added under " +
      ".changeset/. A floor change needs a changelog entry that names the " +
      'new minimum; see "Versioning a floor change" in CONTRIBUTING.md.';
  }
  return undefined;
}

if (import.meta.main) {
  const input = await new Response(Deno.stdin.readable).text();
  const paths = input.split("\n").map((l) => l.trim()).filter(Boolean);
  const error = check(paths);
  if (error) {
    console.error(`error: ${error}`);
    Deno.exit(1);
  }
  console.log("Runtime-floor change file check passed.");
}
