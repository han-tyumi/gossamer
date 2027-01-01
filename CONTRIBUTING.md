# Contributing

## Prerequisites

Tool versions are pinned in [`mise.toml`](./mise.toml), with download checksums
locked in `mise.lock`. With [mise](https://mise.jdx.dev/getting-started.html)
installed:

```sh
mise install
```

Or install each tool manually at the pinned version:

- [Bun](https://bun.sh/docs/installation)
- [Deno](https://docs.deno.com/runtime/getting_started/installation/)
- [Erlang](https://www.erlang.org/downloads)
- [Gleam](https://gleam.run/install/)
- [Just](https://just.systems/man/en/installation.html)
- [Lefthook](https://lefthook.dev/#how-to-install-lefthook)
- [Node.js](https://nodejs.org/en/download)
- [Rebar3](https://rebar3.org/docs/getting-started/)
- [Watchexec](https://github.com/watchexec/watchexec#install)

## Initial setup

```sh
just
```

## Development

```sh
just watch build test
```

## Commits and releases

Commits use [Conventional Commits](https://www.conventionalcommits.org/) —
[knope](https://knope.tech/) reads them to generate the changelog section and
bump the version.

Pull requests are squash-merged, so each lands on `main` as one commit whose
message is the PR title. Write the title as a Conventional Commit: it becomes
the changelog entry and decides the bump (`fix:` patch, `feat:` minor, `!` or a
`BREAKING CHANGE:` footer major; `build:`, `ci:`, `docs:`, `test:` and `chore:`
none). Commits inside the branch don't reach the changelog.

Use `fix:` and `feat:` only for changes a package user would notice. A fix to
the build, tests, scripts or CI is `build:`, `test:`, `chore:` or `ci:`, even
when it fixes a bug, so that it stays out of the changelog.

Releases are cut by a maintainer, either through
[GitHub Actions](#releasing-from-github-actions) or locally from a clean `main`:

```sh
just release
```

The recipe sources a fresh GitHub token from `gh auth token`, validates
credentials before the gate runs, and hands off to knope, which gates (branch,
clean tree, `just gate`, README badge sync), prepares the release commit
(changelog + version + example lock), tags, creates the GitHub release, and
publishes — see `knope.toml` for the workflow.

Hex authentication uses the `gleam hex authenticate` login by default. To
publish with an API key instead on macOS, store one in the Keychain once —
`security add-generic-password -a "$USER" -s hexpm-gossamer-publish -w` — and
the recipe picks it up and validates it automatically; delete the entry to
return to the OAuth login.

For a release whose changelog entry is hand-curated (like 10.0.0), commit the
`CHANGELOG.md` section and `gleam.toml` version by hand and drop the
`PrepareRelease` step for that run. This applies to the local `just release`
path; the bot builds its release PR from commits and change files.

### Releasing from GitHub Actions

Releases can also be cut without a local checkout, through
[Knope Bot](https://knope.tech/reference/knope-bot-github-app/features/), a
GitHub App configured by the `[bot]` section of `knope.toml`.

- **PR check.** The bot checks that each pull request is documented by a
  Conventional Commit (the PR title, given squash merging) or a change file.
- **Release PR.** The bot keeps a standing pull request open from
  `knope/release`, titled `chore: prepare release <version>`. Its body previews
  the changelog, which maintainers can edit. It bumps `gleam.toml`,
  `examples/basic/manifest.toml` and `CHANGELOG.md`. For entries that need
  prose, add a [change file](https://knope.tech/reference/concepts/change-file/)
  to a pull request.
- **Release.** Merging the release PR creates the git tag and the GitHub
  release. That triggers the `release` workflow, which runs `just gate` and
  publishes to Hex with the `HEXPM_API_KEY` secret rather than a local login.
  Merging the release PR is the only approval step. Once published, the workflow
  adds a link to the Hex package to the GitHub release notes.
- **Fallback.** If the workflow didn't start or failed, use Actions tab →
  **release** → **Run workflow** and pick the release's `v*` tag, so what is
  published is exactly what was tagged. `main` is also accepted, but may already
  hold commits newer than the tag. Any other ref is refused.
- **Local releases.** `just release` publishes by itself. The GitHub release it
  creates does not start a second publish: the workflow only acts on releases
  created by Knope Bot.

The bot does not run knope's `[[workflows]]`, so it can't publish to Hex (hence
the workflow), and the README badge check that `just release` performs runs in
the `test` workflow instead.

One-time repository setup, already done for this repository and recorded here
for forks and future maintainers:

1. Install [Knope Bot](https://github.com/marketplace/knope-bot) on this
   repository only.
2. Create a `hex` environment (Settings → Environments) allowed only from `main`
   and `v*` tags, so the Hex key is out of reach of other branches.
3. Create a Hex API key in the package owner's account settings, limited to
   publishing the `gossamer` package (the `gleam` CLI has no command for this),
   and add it to that environment as a `HEXPM_API_KEY` secret.
4. Allow only squash merging (Settings → General), with the pull request title
   as the commit title. The bot's PR check relies on that setting to accept a
   Conventional Commit title.

## Conventions for adding bindings

Detailed conventions live under [`docs/contributing/`](./docs/contributing/).
Each page cross-links to related ones; start anywhere. The user-facing summary
is [`docs/conventions.md`](./docs/conventions.md).

## Handling runtime divergence

Web APIs sometimes diverge across Node.js, Deno, Bun, and browsers — a method
that exists on one runtime is missing on another, a getter returns `undefined`
where the spec defines a value, etc. gossamer handles these with two patterns so
the public Gleam API stays clean and divergence is diagnosable rather than
silent.

Spec-defined throws on **all** runtimes are a different concern — those are
wrapped in `Result` at the binding (typed or `Nil`; see
[Throw detection](./docs/contributing/throw-detection.md#typed-error-variants)).
This section covers the cross-runtime case where the spec works on most runtimes
but not all.

### Decision tree

```
Is the divergence a spec-defined throw on all runtimes?
├── yes → not a runtime gap. Wrap in Result. Stop.
└── no  → continue.

Is the runtime gap fixable upstream (open tracking issue, the runtime
acknowledges it)?
├── no  → consider removing the binding if support isn't majority.
└── yes → continue.

Does the property have a meaningful spec default (a named variant,
`String`, `Bool`, or numeric)?
├── yes → Pattern 1: substitute the spec default in the FFI converter.
└── no  → continue.

Is this a missing method (call would throw `TypeError: undefined is not
a function`)?
└── yes → Pattern 2: diagnostic FFI throw via `ensureMethod`.
```

Either pattern requires a doc note on the Gleam binding (see
[Documenting the divergence](#documenting-the-divergence) below) and an entry in
[`docs/runtime-gaps.md`](./docs/runtime-gaps.md) so the consolidated catalog
stays current.

### Pattern 1 — Spec default at the FFI boundary

When the spec defines a meaningful default for an unset property (a named
variant, `""`, `false`, etc.), the FFI converter substitutes the spec default
when the runtime returns `undefined`. The Gleam binding's type signature stays
clean.

Example: `request.referrer` defaults to `"about:client"` per spec; some runtimes
return `undefined` instead. The FFI substitutes:

```typescript
export const referrer: typeof $request.referrer = (request) => {
  return request.referrer ?? "about:client";
};
```

### Pattern 2 — Diagnostic FFI throw

When a method doesn't exist on a runtime, calling it would throw
`TypeError: undefined is not a function`. gossamer intercepts at the FFI and
throws a more diagnostic error naming the binding, the runtime, and the upstream
issue. The Gleam type signature stays unchanged; consumers know the call may
panic from the doc note.

Illustrative example (historical): Bun before 1.4 lacked `ReadableStream.from`;
the guard looked like this, using the shared `ensureMethod` helper. The real
guard was removed once Bun shipped the method, and the issue URL below is a
placeholder:

```typescript
export const from_yielder: typeof $readableStream.from_yielder = (
  yielder,
) => {
  ensureMethod(
    ReadableStream,
    "from",
    "readable_stream.from_yielder",
    "https://github.com/<owner>/<repo>/issues/<n>",
  );
  return ReadableStream.from(yielder);
};
```

### Documenting the divergence

Lead the Gleam binding's doc comment with the noun-phrase description, then
state the per-runtime observed value (Pattern 1) or panic condition (Pattern 2):

```gleam
/// The cache mode. Always `request_cache.Default` on Deno.
pub fn cache(of request: Request) -> RequestCache

/// Creates a `ReadableStream` from a `Yielder`. Panics on Bun before 1.4 — see
/// https://github.com/<owner>/<repo>/issues/<n>.
pub fn from_yielder(yielder: Yielder(a)) -> ReadableStream(a)
```

Then add a matching entry under the appropriate runtime in
[`docs/runtime-gaps.md`](./docs/runtime-gaps.md) so the consolidated catalog
stays in sync with the per-binding docs.

### Verification process

When applying this policy to a new gap:

1. **Empirically verify** the divergence on every runtime (Deno, Node, Bun) with
   `deno eval` / `node -e` / `bun -e`. Don't trust spec wording or third-party
   docs alone.
2. **Find the upstream tracking issue** (Deno / Bun / Node GitHub repos).
   Confirm it's open and active. If not, consider removing the binding instead.
3. **Pick Pattern 1 or 2** based on whether a meaningful spec default exists.
4. **Add the doc note** on the Gleam binding (see
   [Documenting the divergence](#documenting-the-divergence) above).
5. **Add an entry** in [`docs/runtime-gaps.md`](./docs/runtime-gaps.md) under
   the relevant runtime.
6. **Write a test** that asserts the documented behavior. Pair `skip_on(<bad>)`
   with `only_on(<bad>)` asserting the buggy value so the test fails when the
   upstream fix lands. For Pattern 1, the `only_on` test observes the default;
   for Pattern 2, it asserts the thrown error's message contains the binding
   name.

Runtime behaviour the specs leave undefined (such as whether a pending
`AbortSignal.timeout` keeps the process alive) is not a gap in this sense: no
upstream fix is expected, so it gets a doc note and a
[`docs/runtime-gaps.md`](./docs/runtime-gaps.md) entry under "Process lifetime"
but no divergence test.

### What gossamer doesn't do

- **No `Result` wrap purely for runtime divergence.** That would add unwrap
  noise on every call on every runtime and create a breaking change if the gap
  closes upstream. `Result` is for input-driven spec-defined failures only.
- **No silent fallback for missing methods or non-honest defaults.** A
  capability gap (Pattern 2) or a content-derived field with no meaningful unset
  value fails loudly via the diagnostic throw rather than masking the
  divergence.

## Maintenance

Periodic dependency, tool, and upstream-workaround refreshes follow
[`docs/contributing/maintenance.md`](./docs/contributing/maintenance.md); start
with `just outdated`.

## Runtime targets and floors

Two things bound the runtime versions gossamer supports.

The **target** is the newest version a binding may require: the latest release
of the current Active LTS line of Node.js, and the latest stable release of Deno
and of Bun, which have no comparable release lines. An API that only exists in a
newer Node.js line, or that is missing from any of the three targets, is not
bound yet; see [Handling runtime divergence](#handling-runtime-divergence) for
the exceptions.

The **floor** is the oldest version on which the test suite passes. It is
measured, not chosen: binding an API raises the floor to the first version that
has it, and nothing else does. A floor is not raised just because a newer line
has become LTS.

### Verifying runtime floors

`runtime.toml` records the floors. After source or dep changes, run

```sh
just floors
```

to verify the recorded floors still hold. The script walks forward if the floor
regressed and walks backward if a fix lowered it. Updates to `runtime.toml` are
auto-rendered into the README badges via the `floors-render` lefthook hook.

### Versioning a floor change

A floor change always gets a changelog entry that names the new minimum, written
as a change file; CI fails a pull request that changes a floor in `runtime.toml`
without adding one under `.changeset/`.

| Change                               | Bump  |
| ------------------------------------ | ----- |
| Lowering a floor                     | patch |
| Raising a floor                      | minor |
| Dropping support for a whole runtime | major |

Raising a floor is a minor even when nothing stops working on the old versions:
they are no longer tested, and the bump tells their users so. It stays a minor
when a workaround for the old versions is removed, since those versions are now
below the floor.

These are minimums for the floor change alone. If the same release also changes
gossamer's API or behaviour on supported versions, for example because a runtime
changed an API that gossamer mirrors, that change is breaking in its own right
and makes the release a major through the usual `!` or `BREAKING CHANGE:` route.
