# API mapping

How JavaScript surfaces map to Gleam in gossamer. Detail-level reference for
binding authors. The user-facing summary lives in
[Conventions](../conventions.md).

## Constructors

| JS pattern              | Gleam pattern                           | Example                                 |
| ----------------------- | --------------------------------------- | --------------------------------------- |
| `new Foo()`             | `foo.new()`                             | `blob.new()`                            |
| `new Foo(arg)`          | `foo.new(arg)`                          | `text_decoder.new(label)`               |
| `new Foo(arg, options)` | `foo.new(arg) \|> foo.set_<field>(...)` | `mark.new(name) \|> mark.set_detail(…)` |
| `Foo.from(x)`           | `foo.from_<type>(value)`                | `uint8_array.from_list(…)`              |

See [Typed variants](./typed-variants.md) for the full constructor-naming
catalog.

## Read-only properties (getters)

| JS pattern                | Gleam pattern               | Example                               |
| ------------------------- | --------------------------- | ------------------------------------- |
| `obj.prop` (non-boolean)  | `module.prop(obj)`          | `blob.size(blob)`                     |
| `obj.aborted` (boolean)   | `module.is_aborted(obj)`    | `abort_signal.is_aborted(signal)`     |
| `obj.locked` (boolean)    | `module.is_locked(obj)`     | `readable_stream.is_locked(stream)`   |
| `obj.ignoreBOM` (boolean) | `module.is_ignore_bom(obj)` | `text_decoder.is_ignore_bom(decoder)` |

Boolean properties always get the `is_` prefix. Non-boolean properties use the
property name directly. Subject is always the first argument.

## Mutable properties (getter + setter)

| JS pattern      | Gleam pattern             | Example       |
| --------------- | ------------------------- | ------------- |
| `jwk.alg` (get) | `jwk.alg`                 | Direct name   |
| `jwk.alg = "x"` | `jwk.set_alg(jwk, value)` | `set_` prefix |

FFI bindings present pure-functional semantics on the Gleam side, even when the
underlying JS object is mutable (`URL`, `Headers`, `FormData`, etc.). The FFI
clones the JS object before mutating, returning the clone — matching
`gleam_fetch/form_data`'s pattern.

## Instance methods

| JS pattern                  | Gleam pattern                                   | Example                     |
| --------------------------- | ----------------------------------------------- | --------------------------- |
| `channel.postMessage(data)` | `broadcast_channel.post_message(channel, data)` | Subject first               |
| `reader.releaseLock()`      | `reader.release_lock(reader)`                   | No-arg methods become 1-arg |
| `collator.compare(a, b)`    | `collator.compare(collator, a, b)`              | Web-faithful name           |

Instance methods become module functions with the subject as the first argument.
Use the Web API method name, `snake_cased`.

## Static methods

| JS pattern                 | Gleam pattern                          | Example                   |
| -------------------------- | -------------------------------------- | ------------------------- |
| `AbortSignal.any(signals)` | `abort_signal.any(signals)`            | Direct name               |
| `AbortSignal.timeout(ms)`  | `abort_signal.timeout(duration)`       | Direct name               |
| `URL.canParse(str)`        | `url.is_valid(str, relative_to: None)` | Boolean gets `is_` prefix |

Static methods become module functions. No subject argument.

## Reserved words

| JS name | Gleam function                         | FFI export |
| ------- | -------------------------------------- | ---------- |
| `new`   | `blob.new()`                           | `new_`     |
| `type`  | `lustre/attribute.type_(control_type)` | —          |
| `use`   | `jwk.set_use(jwk, use_)`               | —          |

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

Well-defined sets of JavaScript string values become Gleam variant types in
their own module (see [Module organization](./module-organization.md)).

```gleam
pub type CompressionFormat {
  Deflate
  DeflateRaw
  Gzip
  Brotli
}

compression.Gzip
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

| JS behavior             | Gleam return type                 | Example                                                           |
| ----------------------- | --------------------------------- | ----------------------------------------------------------------- |
| Returns value           | Direct return                     | `blob.mime_type(blob) -> String`                                  |
| Returns nullable        | `Result(a, Nil)`                  | `map.get(map, key) -> Result(value, Nil)`                         |
| Optional param / field  | `Option(a)`                       | `url.parse(…, relative_to: Option(String))`                       |
| Throws (input-driven)   | `Result(a, ModuleError)`          | `web_socket.build(builder) -> Result(WebSocket, WebSocketError)`  |
| Promise resolves (safe) | `Promise(a)`                      | Can't reject by design                                            |
| Promise can reject      | `Promise(Result(a, ModuleError))` | `reader.read(reader) -> Promise(Result(_, StreamLifecycleError))` |

Per-binding typed error variants. See [Throw detection](./throw-detection.md).

## Gleam-friendly helpers (additive)

Helpers that bridge Gleam types are additive alongside the spec-faithful API:

| Pattern                | Naming            | Example                                   |
| ---------------------- | ----------------- | ----------------------------------------- |
| Convert to Gleam type  | `to_list`, etc.   | `uint8_array.to_list(array) -> List(Int)` |
| Bridge from Gleam type | `from_dict`, etc. | `map.from_dict(dict)`                     |

## See also

- [Builder patterns](./builder-patterns.md)
- [Typed variants](./typed-variants.md)
- [Module organization](./module-organization.md)
- [Throw detection](./throw-detection.md)
- [Labels](./labels.md)
- [Doc comments](./doc-comments.md)
- [FFI architecture](./ffi-architecture.md)
