# API mapping

How JavaScript surfaces map to Gleam in gossamer. Detail-level reference for
binding authors. The user-facing summary lives in
[Conventions](../conventions.md).

## Constructors

| JS pattern              | Gleam pattern                           | Example                               |
| ----------------------- | --------------------------------------- | ------------------------------------- |
| `new Foo()`             | `foo.new()`                             | `headers.new()`                       |
| `new Foo(arg)`          | `foo.new(arg)`                          | `text_decoder.new(label)`             |
| `new Foo(arg, options)` | `foo.new(arg) \|> foo.set_<field>(...)` | `response.new(200) \|> set_body(...)` |
| `Foo.from(x)`           | `foo.from_<type>(value)`                | `uint8_array.from_list(…)`            |

See [Typed variants](./typed-variants.md) for the full constructor-naming
catalog.

## Read-only properties (getters)

| JS pattern               | Gleam pattern              | Example                       |
| ------------------------ | -------------------------- | ----------------------------- |
| `obj.prop` (non-boolean) | `module.prop(obj)`         | `response.status(resp)`       |
| `obj.ok` (boolean)       | `module.is_ok(obj)`        | `response.is_ok(resp)`        |
| `obj.locked` (boolean)   | `module.is_locked(obj)`    | `stream.is_locked(stream)`    |
| `obj.bodyUsed` (boolean) | `module.is_body_used(obj)` | `response.is_body_used(resp)` |

Boolean properties always get the `is_` prefix. Non-boolean properties use the
property name directly. Subject is always the first argument.

## Mutating methods

| JS pattern               | Gleam pattern                                  |
| ------------------------ | ---------------------------------------------- |
| `form.set(key, file)`    | `form_data_extra.set_file(form, key, file)`    |
| `form.append(key, file)` | `form_data_extra.append_file(form, key, file)` |

FFI bindings present pure-functional semantics on the Gleam side, even when the
underlying JS object is mutable. The FFI clones the JS object before mutating
and returns the clone, matching `gleam_fetch/form_data`'s pattern. Gleam records
such as `File` use the same shape: `file.set_name(file, name)` returns the
updated record.

## Instance methods

| JS pattern                  | Gleam pattern                  | Example                     |
| --------------------------- | ------------------------------ | --------------------------- |
| `headers.append(name, val)` | `headers.append(h, name, val)` | Subject first               |
| `response.clone()`          | `response.clone(resp)`         | No-arg methods become 1-arg |
| `promise.then(fn)`          | `promise.then(p, fn)`          | Web-faithful name           |

Instance methods become module functions with the subject as the first argument.
Use the Web API method name, `snake_cased`.

Where the ecosystem module a binding parallels (`gleam_stdlib`, `gleam_time`,
`gleam_http`, ...) already names the operation, use that name instead — still
one name per operation, never both, except in the transit modules (`map`, `set`,
`json`), which keep the Web name because they exist to mirror the JS type.
`big_int` mirrors `gleam/int`: `parse`, `negate`, `absolute_value`, `power`,
`compare`, and `bitwise_exclusive_or` rather than names derived from the JS
operators and `BigInt` statics.

## Static methods

| JS pattern             | Gleam pattern                          | Example                   |
| ---------------------- | -------------------------------------- | ------------------------- |
| `Promise.all(list)`    | `promise.all(list)`                    | Direct name               |
| `Promise.resolve(val)` | `promise.resolve(val)`                 | Direct name               |
| `URL.canParse(str)`    | `url.is_valid(str, relative_to: None)` | Boolean gets `is_` prefix |

Static methods become module functions. No subject argument.

## Reserved words

| JS name   | Gleam function | FFI export |
| --------- | -------------- | ---------- |
| `type`    | `type_()`      | `type_`    |
| `catch`   | `catch()`      | `catch_`   |
| `finally` | `finally()`    | `finally_` |

The Gleam function uses `_` suffix only when the name is a Gleam reserved word.
The FFI export always uses `_` suffix for these.

## Overloaded methods and optional parameters

The ecosystem default is **one function with all params required.** No
`_with_<name>` variants for optional extension.

| JS pattern            | Gleam pattern                      | Notes                                |
| --------------------- | ---------------------------------- | ------------------------------------ |
| `slice(start)`        | `slice(obj, start)`                | Base version                         |
| `slice(start, end)`   | `slice(obj, from: start, to: end)` | Single function, positional-required |
| `close()`             | `close(obj)`                       | Base version                         |
| `close(code, reason)` | Builder OR positional-required     | Per binding                          |

For configuration overloads, use the builder pattern (see
[Builder patterns](./builder-patterns.md)). For mandatory positional overloads,
prefer positional-required with sensible defaults (`[]` for empty list, etc.).
When a base `verb -> Nil` would regress to `verb -> Result` on collapse, keep
the `verb` + `verb_with(extra)` pair as a sanctioned exception — currently only
`web_socket.close` and `close_with`.

## Options and configuration

No `*Init` wrapper types. No options-list parameters. JS options objects
(`RequestInit`, `ResponseInit`, `EventInit`, `TextDecoderOption`, etc.) are
replaced by the builder pattern. See [Builder patterns](./builder-patterns.md).

## Closed-set string parameters

Well-defined sets of JavaScript string values become Gleam variant types. The
type lives in its consumer module by default (`string_extra.NormalizationForm`,
`fetch_extra.Mode`) and moves to its own module only under the split conditions
in [Module organization](./module-organization.md).

```gleam
pub type NormalizationForm {
  Nfc
  Nfd
  Nfkc
  Nfkd
}

string_extra.normalize_to(string, string_extra.Nfc)
```

Open-ended string values stay as `String`.

## Callbacks and events

Event-handler setters are explicit setters:

| JS pattern                | Gleam pattern                                              | Form             |
| ------------------------- | ---------------------------------------------------------- | ---------------- |
| `new WS(...)` then config | `web_socket.new(uri) \|> with_on_event(handler) \|> build` | Opaque builder   |
| `port.onmessage = fn`     | `message_port.set_on_message(port, handler)`               | Direct on opaque |

Single-shot async events expose a `Promise`-returning observer rather than a
setter:

| JS pattern                                                | Gleam pattern                              | Form                  |
| --------------------------------------------------------- | ------------------------------------------ | --------------------- |
| `addEventListener("abort", fn, { once: true })` on signal | `abort_signal.on_abort(signal) -> Promise` | Promise of classifier |

The `_on_<event>` segment marks the function as wiring up a JS-side `onevent`
slot. Plain configuration callbacks that aren't event handlers (stream `start`,
`pull`, `cancel`, `write`, `transform`, `flush`) keep the unprefixed
`with_<field>` `Builder` setter.

Callback parameters are always last (for `use` syntax compatibility).

## Error handling

| JS behavior                 | Gleam return type                 | Example                                                              |
| --------------------------- | --------------------------------- | -------------------------------------------------------------------- |
| Returns value               | Direct return                     | `blob.size(blob) -> Int`                                             |
| Returns nullable            | `Result(a, Nil)`                  | `abort_signal.reason(signal) -> Result(AbortReason, Nil)`            |
| Can fail, or have no value  | `Promise(Result(Option(a), E))`   | `reader.read(r) -> Promise(Result(Option(a), StreamLifecycleError))` |
| Optional param / field      | `Option(a)`                       | `fn(Option(next))`, `Done(Option(a))`                                |
| Throws (named modes)        | `Result(a, ModuleError)`          | `web_socket.build(b) -> Result(WebSocket, WebSocketError)`           |
| Throws (one failure class)  | `Result(a, Nil)`                  | `url.parse(url, relative_to:) -> Result(Uri, Nil)`                   |
| Promise resolves (safe)     | `Promise(a)`                      | Can't reject by design                                               |
| Promise can reject          | `Promise(Result(a, ModuleError))` | `subtle.derive_bits(…) -> Promise(Result(BitArray, CryptoError))`    |
| Promise rejects (one class) | `Promise(Result(a, Nil))`         | `blob.text(blob) -> Promise(Result(String, Nil))`                    |

Use a typed error when the spec defines distinguishable failure modes a caller
can act on, and `Nil` when there is one failure class. See
[Throw detection](./throw-detection.md#typed-error-variants).

## Gleam-friendly helpers (additive)

Helpers that bridge Gleam types are additive alongside the spec-faithful API:

| Pattern                | Naming          | Example                         |
| ---------------------- | --------------- | ------------------------------- |
| Convert to Gleam type  | `to_list`, etc. | `headers.to_list(h) -> List(…)` |
| Bridge from Gleam type | `from_result`   | `promise.from_result(result)`   |

## See also

- [Builder patterns](./builder-patterns.md)
- [Typed variants](./typed-variants.md)
- [Module organization](./module-organization.md)
- [Throw detection](./throw-detection.md)
- [Labels](./labels.md)
- [Doc comments](./doc-comments.md)
- [FFI architecture](./ffi-architecture.md)
