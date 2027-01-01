# Runtime gaps

Known cross-runtime gaps in gossamer's bindings. Per-binding doc comments flag
these inline; this page is the consolidated view.

The minimum runtime versions where gossamer's test suite passes are visible as
badges on the [README](https://github.com/han-tyumi/gossamer#gossamer-). Older
versions than those are considered unsupported.

## Bun

- **`fetch_extra.response_type`** — before Bun 1.5, returns `ResponseDefault`
  for responses fetched from synthetic sources (e.g. a fetched `data:` URL)
  where the Fetch spec, Node, and Deno return `ResponseBasic`.
- **`plural_rules.resolved_options`** — its `locale` field keeps full input tags
  like `"en-US"`. Node and Deno normalize the same input to `"en"`. Other Intl
  formatters (`number_format`, etc.) keep `"en-US"` across all three.
- **`date_time_format.format_to_parts`** for the Chinese calendar
  (`zh-u-ca-chinese`) with year-only options — on macOS, omits the `RelatedYear`
  segment that every other runtime/OS pairing emits before `YearName` (Bun's
  JavaScriptCore links the system ICU on macOS and bundles its own on Linux).
  Option sets that include a month or day emit `RelatedYear` everywhere.
- **`date_time_format.with_year`** — from Bun 1.5, outside macOS, some locales
  including `en-US` can write a `TwoDigit` year as `’25` when it stands alone or
  beside a short or narrow month name, where Node and Deno write `25`.
- **`date_time_format.format_range`** — uses regular U+0020 spaces around the en
  dash. Node and Deno use thin (U+2009) spaces. Assert via substring rather than
  strict equality if you compare formatted output across runtimes.
- **`web_socket.info`** for sockets built from `http:`/`https:` URLs — the `url`
  field keeps the original scheme where Node and Deno report the normalized
  `ws:`/`wss:` URL.

## Deno

- **`blob.revoke_object_url`** — Deno throws on unparseable URL strings where
  the spec, Node, and Bun silently no-op. The FFI catches the throw, so the
  binding is a silent no-op on every runtime.

## Node.js

- **`abort_signal.timeout(duration)`** — panics with
  `RangeError: The value of "delay" is out of range` for durations longer than
  `4_294_967_295` ms (~49.7 days, the u32 max). Deno and Bun accept values up to
  `Int`'s safe range.

## Process lifetime

Not a spec divergence: the Web specs don't define what keeps a process alive, so
no upstream fix is expected and no divergence test tracks this.

- **`abort_signal.timeout(duration)`** — on Node.js and Bun the timer does not
  keep the process alive, so a program waiting only on the signal (including via
  `abort_signal.any` and `abort_signal.on_abort`) exits with code 0 before it
  aborts. Deno stays alive until the signal fires. Hold a timer or other pending
  work while waiting.

## Time zones

Not a spec divergence: the host decides its own time zone name and each runtime
bundles its own time zone database, so no upstream fix is expected.

- **`time_zone.local`** — returns whatever time zone name the host reports,
  which is not guaranteed canonical: an alias such as `"Asia/Calcutta"` or
  `"EST5EDT"` may come back on one runtime where another returns the canonical
  name. When the host reports a name the module does not accept (Node.js and
  Deno report `"Etc/Unknown"` when the `TZ` environment variable is empty),
  `local` returns `"UTC"`, so `time_zone.is_valid(local())` always holds.
  Compare zones by their rules, not their names.
- **`time_zone` rules** — a zone's offsets can differ between runtimes, and
  between versions of one runtime, for zones whose rules changed recently or are
  contested. Today the runtimes disagree for about a dozen zones: Node.js
  carries newer data than Deno and Bun for some (for example
  `America/Vancouver`, `America/Edmonton`, `America/Winnipeg`, and
  `Africa/Casablanca`), and Deno differs from the other two for a few (for
  example `Europe/Chisinau`). The functions return what the running runtime
  knows; newer runtime versions carry newer data.

## All three runtimes

- **`plural_rules.select` with `BigInt`** — all three runtimes throw `TypeError`
  despite the ES2023 spec allowing `BigInt` inputs. gossamer doesn't expose the
  `BigInt` overload of `select`; convert via
  [`big_int.to_int`](./gossamer/big_int.html#to_int) first when the value fits
  in `Int`'s safe range.

## Browsers

gossamer's source targets the current evergreen baseline (Chromium, Firefox,
Safari). Browser-specific gaps would be noted here as they're encountered. CI
verifies against Node.js, Deno, and Bun only.

## See also

- [Conventions](./conventions.html) — gossamer's API patterns.
- [Coverage](./coverage.html) — what gossamer wraps.
- [Contributing](https://github.com/han-tyumi/gossamer/blob/main/CONTRIBUTING.md)
  — how gossamer's FFI handles divergence (Pattern 1: spec default at the FFI
  boundary; Pattern 2: diagnostic FFI throw).
