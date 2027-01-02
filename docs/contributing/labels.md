# Labels

Label every parameter on multi-arg functions. The function call is a sentence —
labels are the grammatical connectors. The right label often falls out of
parsing the function name: find the English preposition or conjunction that
links the parameter to the action.

## When to skip labels

- **Any single-arg function.** The official ecosystem (`gleam_stdlib`,
  `gleam_http`, `gleam_javascript`, `gleam_fetch`) leaves single-arg parameters
  unlabelled, including noun getters. `string.length(string:)`,
  `request.path_segments(request:)`,
  `gleam/javascript/symbol.description(symbol:)`. Match the dominant ecosystem
  pattern.
- **Verbs where the sentence is complete:** `release_lock(reader)`,
  `reverse(list)`, `close(stream)`.
- **Predicates:** `is_locked(stream)`, `is_aborted(signal)`.
- **Constructors and static methods:** `resolve(value)`, `new(uri)`.
- **Record-field setters** (record-builder shape): positional, no labels.
  `set_host(req: Request(body), host: String)` mirrors `gleam_http`.

## Label patterns for multi-arg functions

| Pattern                         | Label                    | Example                                                               |
| ------------------------------- | ------------------------ | --------------------------------------------------------------------- |
| Idiomatic noun                  | varies                   | `dict.insert(into dict:, for key:, insert value:)`                    |
| Collection append               | `to`                     | `async_yielder.append(to first:, suffix second:)`                     |
| Collection get / delete         | `from`                   | `map.get(from map:, key key:)`                                        |
| Collection has / set            | `in`                     | `map.has(in map:, key key:)`                                          |
| Transform callback              | `with`                   | `async_yielder.map(over yielder:, with fun:)`                         |
| Sort / compare callback         | `by`                     | `list.sort(list:, by compare:)`                                       |
| Filter predicate                | `keeping`                | `async_yielder.filter(yielder:, keeping predicate:)`                  |
| All / any test                  | `satisfying`             | `async_yielder.all(in yielder:, satisfying predicate:)`               |
| Find predicate                  | `one_that`               | `async_yielder.find(in haystack:, one_that is_desired:)`              |
| Continuation callback           | `apply`                  | `result.try(result:, apply fun:)`                                     |
| Fold / reduce                   | `over` / `from` / `with` | `async_yielder.fold(over yielder:, from initial:, with fun:)`         |
| Range start / end               | `from` / `to`            | `blob.slice(blob:, from start:, to end:, content_type content_type:)` |
| Upper bound (when `to` is used) | `up_to`                  | `async_yielder.take(from yielder:, up_to desired:)`                   |
| Positional index                | `at_index`               | `segmenter.containing(segmenter:, in input:, at_index index:)`        |
| Base URL                        | `relative_to`            | `url_pattern.parse(pattern:, relative_to base:)`                      |
| Pattern matching                | `against`                | `url_pattern.matches(pattern:, against input:)`                       |
| File / exception name           | `named`                  | `file.from_strings(parts:, named name:)`                              |
| Assertion condition             | `that`                   | `console.log_if_false(that condition:, log data:)`                    |
| Assertion data                  | `log`                    | `console.log_if_false(that condition:, log data:)`                    |
| High-arity attributes           | self-labels              | `encrypt(algorithm algorithm:, key key:, data data:)`                 |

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
