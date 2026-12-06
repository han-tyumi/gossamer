---
default: patch
---

# Raise the Bun floor to 1.4.0

Bun 1.4 fixed three gaps that gossamer worked around: `subtle.derive_bits` with
a zero length, the legacy `TextDecoder` encodings, and `ReadableStream.from`.
The workarounds and their Bun-specific errors are gone, so these now behave the
same on every supported runtime. Bun versions older than 1.4.0 are no longer
supported.
