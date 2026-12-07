# Labels

Two rules decide every label. Both are mechanical, so a signature can be checked
against them without judgment about how a call "reads".

## Rule 1: counterparts copy their counterpart

A function that has the same name as a function in the ecosystem module its
module parallels copies that function's signature exactly, labels included.
Someone moving between `yielder.fold` and `async_yielder.fold`, or `int.power`
and `big_int.power`, finds the same call.

| gossamer module | Parallels                                                           |
| --------------- | ------------------------------------------------------------------- |
| `async_yielder` | `gleam/yielder`                                                     |
| `big_int`       | `gleam/int`                                                         |
| `<name>_extra`  | the `<name>` module it extends (`gleam/regexp`, `gleam/float`, ...) |

```gleam
// gleam/yielder
pub fn fold(
  over yielder: Yielder(e),
  from initial: acc,
  with f: fn(acc, e) -> acc,
) -> acc

// gossamer/async_yielder
pub fn fold(
  over yielder: AsyncYielder(a),
  from initial: acc,
  with fun: fn(acc, a) -> acc,
) -> Promise(acc)
```

A variant of a counterpart follows it too: `async_yielder.fold_async` keeps
`fold`'s labels. If the ecosystem function changes its labels, gossamer follows
at its next major release.

## Rule 2: everything else

1. **The subject (first) argument is never labelled.** It is usually piped, so a
   label on it is rarely written: `blob.slice(blob, from:, to:, content_type:)`,
   `url.parse(url, relative_to:)`.
2. **A later argument is labelled with its role**, unless the function name
   already states the role or the arguments are interchangeable:
   `file.from_blob(blob, named:)` and
   `url_pattern.matches(pattern, against:,
   relative_to:)` are labelled;
   `time_extra.day_of_week(timestamp, offset)`,
   `string_extra.normalize_to(string, form)`, `float_extra.atan2(y, x)`, and a
   setter's value (`with_pull(builder, pull)`) are not.
3. **A function with no subject and several arguments labels all of them** with
   their own names: `subtle.encrypt(algorithm:, key:, data:)`.
4. **Single-argument functions take no label.**
5. **Once one argument is labelled, every argument after it is labelled.**

This is the practice of the ecosystem's newer libraries (`gleam_time`,
`gleam_otp`, `gleam_erlang`, `gleam_http`, `wisp`):
`actor.call(subject,
waiting:, sending:)`, `process.select(selector, for:)`,
`wisp.file_download(response, named:, from:)`,
`timestamp.from_calendar(date:, time:, offset:)`. The older collection modules
of `gleam_stdlib`, and the packages split out of it (`gleam_yielder`,
`gleam_regexp`), often label the subject with a preposition
(`fold(over list,
...)`); gossamer does that only under Rule 1.

### Choosing the label

Prefer the preposition or participle that links the argument to the action; fall
back to the argument's own name when none reads naturally.

| Role                  | Label         | Example                                                           |
| --------------------- | ------------- | ----------------------------------------------------------------- |
| Range start / end     | `from` / `to` | `blob.slice(blob, from start:, to end:, content_type:)`           |
| Positional index      | `at_index`    | `segmenter.containing(segmenter, in input:, at_index index:)`     |
| Base URL              | `relative_to` | `url_pattern.parse(pattern, relative_to base:, ignore_case:)`     |
| Pattern matching      | `against`     | `url_pattern.matches(pattern, against input:, relative_to base:)` |
| Name                  | `named`       | `file.from_blob(blob, named name:)`                               |
| Own name (no subject) | self-label    | `subtle.encrypt(algorithm algorithm:, key key:, data data:)`      |

Labels that reach gossamer through Rule 1 (`over`, `with`, `keeping`,
`satisfying`, `one_that`, `up_to`, `by`) are the ecosystem module's choice and
are not a vocabulary for new functions.

### Callbacks

Callbacks follow Rule 2 like any other argument. A callback that is the only
thing a function takes besides its subject, and that the function name already
names, takes no label: `web_socket.with_on_event(builder, handler)`,
`readable_stream.with_pull(builder, pull)`,
`performance_observer.observe(entry_kinds, handler)`. The ecosystem does the
same (`actor.on_message(builder, handler)`, `wisp.require_json(request, next)`,
`promise.map(promise, fun)`), and labels a callback when other labelled
arguments precede it (`wisp.serve_static(request, under:, from:, next:)`). See
[Event-handler setters](./builder-patterns.md).

## Known deviations

A few functions label their subject without an ecosystem counterpart
(`map.get(from map, key key)`, `set.has(in values, value value)`, the stream
controllers' `enqueue(in controller, chunk chunk)`, and others). Removing a
label is a breaking change, so they stay until the next major release; see
[#29](https://github.com/han-tyumi/gossamer/issues/29). Don't use them as
precedent.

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
