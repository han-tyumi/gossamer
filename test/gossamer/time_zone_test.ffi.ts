// Runs `body` with the `TZ` environment variable set to `value`, then
// restores it. All three runtimes re-read `TZ` when it changes.
export function with_tz<T>(value: string, body: () => T): T {
  const previous = process.env.TZ;
  process.env.TZ = value;
  try {
    return body();
  } finally {
    if (previous === undefined) delete process.env.TZ;
    else process.env.TZ = previous;
  }
}
