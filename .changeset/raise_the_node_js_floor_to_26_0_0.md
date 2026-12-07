---
default: minor
---

# Raise the Node.js floor to 26.0.0

The minimum tested Node.js version is now 26.0.0, because the new
`gossamer/time_zone` module uses `Temporal`, which Node.js only has from 26. The
Deno and Bun floors are unchanged.

Modules that do not use `Temporal` are no longer tested on Node.js 24 and 25, so
later releases may stop working on them.
