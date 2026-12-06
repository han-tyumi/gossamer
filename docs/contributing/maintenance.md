# Maintenance

Periodic refresh of tools, dependencies, and upstream workarounds. Most of it is
mechanical and driven by a read-only report; the rest needs judgement.

## 1. Take stock

```sh
just outdated
```

Prints a Markdown report to stdout and changes nothing: tool pins, locked Gleam
packages (with a `diff.hex.pm` link and a flag when the latest falls outside the
`gleam.toml` constraint), Deno packages, GitHub Actions pins, upstream issues
referenced from the repo, and the Gleam compiler pin. `just outdated --check`
exits 1 if anything is outdated, a tracked issue is closed, or any section could
not be fully checked (a failed lookup, an unknown issue state, or a GitHub
Actions pin whose version can't be parsed), so an incomplete report never
passes. Sections that can't reach the network degrade to a "Could not check"
note; issue lookups try `gh` first and fall back to the anonymous GitHub API.

The same report runs monthly in GitHub Actions (the `outdated` workflow). A
failed run means there is drift, or that a section could not be checked; open
the run's summary to read the report. To get a fresh report at any time, start
the workflow by hand from the Actions tab (Run workflow).

[Renovate](https://docs.renovatebot.com/) (`renovate.json`) opens the routine
bumps itself: one grouped pull request a month for non-major updates to tools,
Gleam packages, Deno imports and Action pins, and a separate pull request for
each major. Its titles are `chore(deps):`, so they never cut a release. The
report still matters for what Renovate does not judge: upstream issues, compiler
release notes and runtime floors.

## 2. Bump

```sh
mise upgrade --bump                  # tool pins in mise.toml and mise.lock
gleam deps update                    # run in the root and in each examples/*
deno outdated --update               # add --latest to cross major versions
```

Bump GitHub Actions by hand, keeping the `@<sha> # vX.Y.Z` pin format.

## 3. Gate

```sh
just gate
```

Every runtime must print its `N passed, no failures` summary. A failing
`only_on(<runtime>)` divergence test means the upstream bug was fixed: follow
[Verification process](../../CONTRIBUTING.md#verification-process) in reverse —
drop the guard and the `skip_on` pair, remove the doc note and the entry in
[`docs/runtime-gaps.md`](../runtime-gaps.md), and simplify any diagnostic FFI
throw.

## 4. Clean up closed upstream issues

For each closed or merged issue in the report, remove the workaround it
justified (a recipe flag, an FFI guard, a test skip) and the reference to it.

## 5. Re-verify floors

```sh
just floors
```

See [Verifying runtime floors](../../CONTRIBUTING.md#verifying-runtime-floors).
A pass requires gleeunit's summary line, not just exit code 0.

## 6. Judgement steps

A script can't do these:

- Read the
  [Gleam changelog](https://github.com/gleam-lang/gleam/blob/main/CHANGELOG.md)
  and the Node.js, Deno, and Bun release notes for the range you moved across.
  Look for new compiler warnings, deprecations, and features worth adopting.
- Review [`docs/coverage.md`](../coverage.md) against Web APIs that have become
  available on all three runtimes, and bind or un-exclude them. Presence on the
  runtimes is not enough: check browser support in
  [MDN's compatibility data](https://github.com/mdn/browser-compat-data) too,
  and leave anything still experimental in Chromium, Firefox, or Safari unbound.
