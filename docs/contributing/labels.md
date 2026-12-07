# Labels

On multi-arg functions the subject (first) argument is unlabelled unless the
function mirrors an ecosystem function that labels it (`gleam/yielder`'s
`over`/`in`/`from`, `dict.get(from:)`); label further arguments when a label
makes the call read naturally. The function call is a sentence — labels are the
grammatical connectors. The right label often falls out of parsing the function
name: find the English preposition or conjunction that links the parameter to
the action.

## When to skip labels

- **The subject argument** of a multi-arg function, unless the function mirrors
  an ecosystem function that labels it: `slice(blob, from:, to:, content_type:)`
  in `blob`, `url.parse(url, relative_to:)`. Where the ecosystem does label the
  subject, follow it: `async_yielder.find(in haystack, one_that:)` mirrors
  `gleam/yielder.find`, and `map.get(from map, key key)` mirrors `dict.get`. The
  `crypto/subtle` operations take several attributes and no subject, and label
  them all: `subtle.encrypt(algorithm algorithm:, key key:, data data:)`.
- **Further arguments whose role the name already states, or that mirror a
  positional ecosystem function:** `time_extra.day_of_week(timestamp, offset)`,
  `string_extra.normalize_to(string, form)`, `big_int.add(a, b)` and
  `big_int.base_parse(string, base)` (mirroring `gleam/int`), and
  `float_extra.atan2(y, x)` (the conventional argument order). Label them when
  the role would otherwise be ambiguous and no ecosystem function fixes the
  order (ranges, base URLs).
- **Any single-arg function.** The official ecosystem (`gleam_stdlib`,
  `gleam_http`, `gleam_javascript`, `gleam_fetch`) leaves single-arg parameters
  unlabelled, including noun getters. `string.length(string:)`,
  `request.path_segments(request:)`, `symbol.description(symbol:)`. Match the
  dominant ecosystem pattern.
- **Verbs where the sentence is complete:** `clone(request)`, `reverse(array)`,
  `close(stream)`.
- **Predicates:** `is_locked(stream)`, `is_aborted(signal)`.
- **Constructors and static methods:** `resolve(value)`, `new(url)`.
- **Record-field setters** (record-builder shape): positional, no labels.
  `set_host(req: Request(body), host: String)` mirrors `gleam_http`.

## Label patterns for multi-arg functions

| Pattern                        | Label                    | Example                                                                   |
| ------------------------------ | ------------------------ | ------------------------------------------------------------------------- |
| Idiomatic noun                 | varies                   | `scan(with regexp:, content string:)`                                     |
| Collection append              | `to`                     | `async_yielder.append(to first:, suffix second:)`                         |
| Collection get / delete        | `from`                   | `map.get(from map:, key key:)`                                            |
| Collection has / set           | `in`                     | `set.has(in values:, value value:)`                                       |
| Transform callback             | `with`                   | `async_yielder.map(over yielder:, with fun:)`                             |
| Sort / compare callback        | `by`                     | `list.sort(list, by compare:)` (`gleam_stdlib`)                           |
| Filter predicate               | `keeping`                | `async_yielder.filter(yielder, keeping predicate:)`                       |
| All / any test                 | `satisfying`             | `async_yielder.all(in yielder:, satisfying predicate:)`                   |
| Find predicate                 | `one_that`               | `async_yielder.find(in haystack:, one_that is_desired:)`                  |
| Continuation callback          | `apply`                  | `option.then(option, apply fun:)` (`gleam_stdlib`)                        |
| Fold / reduce                  | `over` / `from` / `with` | `async_yielder.fold(over yielder:, from initial:, with fun:)`             |
| Range start / end              | `from` / `to`            | `blob.slice(blob, from start:, to end:, content_type content_type:)`      |
| Upper bound                    | `up_to`                  | `async_yielder.take(from yielder:, up_to desired:)`                       |
| Positional index               | `at_index`               | `segmenter.containing(segmenter, in input:, at_index index:)`             |
| Base URL                       | `relative_to`            | `url_pattern.parse(pattern, relative_to base:, ignore_case ignore_case:)` |
| Pattern matching               | `against`                | `url_pattern.matches(pattern, against input:, relative_to base:)`         |
| File name                      | `named`                  | `file.from_blob(blob, named name:)`                                       |
| Assertion condition            | `that`                   | `console.log_if_false(that condition:, log data:)`                        |
| Assertion data                 | `log`                    | `console.log_if_false(that condition:, log data:)`                        |
| Several attributes, no subject | self-labels              | `subtle.encrypt(algorithm algorithm:, key key:, data data:)`              |

Event handlers, stream lifecycle callbacks, and timer callbacks take no label —
they are passed positionally, named for the role they fill (`handler`, `pull`,
`callback`). Tier-1 libraries (`mist`, `lustre`) pass handlers and effects this
way, so a generic `run`/`with` label on a lone handler adds nothing. See
[Event-handler setters](./builder-patterns.md).

## Definition readability

Both call site and definition should read well.

- Avoid label-parameter stutter like `from from_index:` — use `from index:`
  instead.
- Self-labels like `value value:` are acceptable (`gleam_stdlib` does
  `times times:`).
- Long stutters like `derived_key_type derived_key_type:` should use a shorter
  internal name: `derived_key_type type_:`.

## Side-effect callbacks

When a callback's return value is discarded, use a generic return type:
`fn(Int) -> b` not `fn(Int) -> Nil`. This matches `list.each` and avoids forcing
callers to return `Nil`.

## See also

- [Typed variants](./typed-variants.md) — variant naming and the operations
  these labels attach to.
- [Builder patterns](./builder-patterns.md) — `with_<field>` and `set_<field>`
  setters use distinct label conventions.
- [Labelled arguments](https://tour.gleam.run/functions/labelled-arguments/) in
  the Gleam language tour — the language feature this framework applies.
