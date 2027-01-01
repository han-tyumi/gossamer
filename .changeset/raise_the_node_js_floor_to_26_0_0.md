---
default: minor
---

# Raise the Node.js floor to 26.0.0

The minimum tested Node.js version is now 26.0.0, because the new
`gossamer/time_zone` module uses `Temporal`, which Node.js only has from 26. The
Deno and Bun floors are unchanged.

Node.js versions before 26.0.0 are no longer tested, so later releases may stop
working on them.
