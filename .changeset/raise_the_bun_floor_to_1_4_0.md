---
default: patch
---

# Raise the Bun floor to 1.4.0

Bun 1.4 fixes the three Bun divergences gossamer documented:
`subtle.derive_bits` with a zero length resolved with the full shared secret, 16
legacy `TextDecoder` encodings were rejected, and `readable_stream.from_yielder`
and `from_async_yielder` panicked because `ReadableStream.from` was missing. All
three now behave as they do on Node.js and Deno, and the Bun notes and guard are
removed. Bun versions older than 1.4.0 are no longer supported.
