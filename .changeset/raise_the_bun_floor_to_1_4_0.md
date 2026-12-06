---
default: minor
---

# Raise the Bun floor to 1.4.0

The minimum tested Bun version is now 1.4.0. Nothing changes for older versions
in this release, but they are no longer tested, so later releases may stop
working on them.

Bun 1.4 fixes the three Bun divergences gossamer documented:
`subtle.derive_bits` with a zero length resolved with the full shared secret, 16
legacy `TextDecoder` encodings were rejected, and `readable_stream.from_yielder`
and `from_async_yielder` panicked because `ReadableStream.from` was missing. All
three now behave as they do on Node.js and Deno, and the Bun notes and guard are
removed.
