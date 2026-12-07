import * as $timeZone from "$/gossamer/gossamer/time_zone.mjs";
import {
  Date$Date,
  Date$Date$day,
  Date$Date$month,
  Date$Date$year,
  month_from_int,
  month_to_int,
  TimeOfDay$TimeOfDay,
  TimeOfDay$TimeOfDay$hours,
  TimeOfDay$TimeOfDay$minutes,
  TimeOfDay$TimeOfDay$nanoseconds,
  TimeOfDay$TimeOfDay$seconds,
} from "$/gleam_time/gleam/time/calendar.mjs";
import { seconds as durationSeconds } from "$/gleam_time/gleam/time/duration.mjs";
import {
  from_unix_seconds_and_nanoseconds,
  type Timestamp$,
  to_unix_seconds_and_nanoseconds,
} from "$/gleam_time/gleam/time/timestamp.mjs";
import { Result$Error, Result$Ok, Result$Ok$0 } from "$/prelude.mjs";
import { mapOption } from "~/utils/option.ffi.ts";

const NANOSECONDS_PER_SECOND = 1_000_000_000n;

// Whether the runtime accepts `timeZone`. Constructing a ZonedDateTime is
// the only validator used: the date-time parsers behind
// `Instant.toZonedDateTimeISO` and `PlainDateTime.toZonedDateTime` also
// accept ISO date-time strings such as "2020-01-01T00:00+05:30" as zones.
function isValidTimeZone(timeZone: string): boolean {
  try {
    new Temporal.ZonedDateTime(0n, timeZone);
    return true;
  } catch {
    return false;
  }
}

// Throws a RangeError for an invalid zone or an instant outside
// Temporal's range, so callers run it inside a try.
function toZonedDateTime(
  timestamp: Timestamp$,
  timeZone: string,
): Temporal.ZonedDateTime {
  if (!isValidTimeZone(timeZone)) throw new RangeError("invalid time zone");
  const [seconds, nanoseconds] = to_unix_seconds_and_nanoseconds(timestamp);
  if (!Number.isSafeInteger(seconds) || !Number.isSafeInteger(nanoseconds)) {
    throw new RangeError("timestamp out of range");
  }
  return new Temporal.ZonedDateTime(
    BigInt(seconds) * NANOSECONDS_PER_SECOND + BigInt(nanoseconds),
    timeZone,
  );
}

function toTimestamp(epochNanoseconds: bigint): Timestamp$ {
  let seconds = epochNanoseconds / NANOSECONDS_PER_SECOND;
  let nanoseconds = epochNanoseconds % NANOSECONDS_PER_SECOND;
  if (nanoseconds < 0n) {
    nanoseconds += NANOSECONDS_PER_SECOND;
    seconds -= 1n;
  }
  return from_unix_seconds_and_nanoseconds(
    Number(seconds),
    Number(nanoseconds),
  );
}

export const local: typeof $timeZone.local = () => {
  const timeZone = Temporal.Now.timeZoneId();
  return isValidTimeZone(timeZone) ? timeZone : "UTC";
};

export const is_valid: typeof $timeZone.is_valid = (timeZone) => {
  return isValidTimeZone(timeZone);
};

export const offset: typeof $timeZone.offset = (timestamp, timeZone) => {
  try {
    const { offsetNanoseconds } = toZonedDateTime(timestamp, timeZone);
    return Result$Ok(
      durationSeconds(Math.round(offsetNanoseconds / 1_000_000_000)),
    );
  } catch {
    return Result$Error(undefined);
  }
};

export const to_calendar: typeof $timeZone.to_calendar = (
  timestamp,
  timeZone,
) => {
  try {
    const zoned = toZonedDateTime(timestamp, timeZone);
    const month = Result$Ok$0(month_from_int(zoned.month));
    if (month === undefined) return Result$Error(undefined);
    return Result$Ok([
      Date$Date(zoned.year, month, zoned.day),
      TimeOfDay$TimeOfDay(
        zoned.hour,
        zoned.minute,
        zoned.second,
        zoned.millisecond * 1_000_000 + zoned.microsecond * 1_000 +
          zoned.nanosecond,
      ),
    ]);
  } catch {
    return Result$Error(undefined);
  }
};

export const from_calendar: typeof $timeZone.from_calendar = (
  date,
  time,
  timeZone,
) => {
  try {
    if (!isValidTimeZone(timeZone)) return Result$Error(undefined);
    const nanoseconds = TimeOfDay$TimeOfDay$nanoseconds(time);
    if (!(nanoseconds >= 0 && nanoseconds < 1_000_000_000)) {
      return Result$Error(undefined);
    }
    // The PlainDateTime constructor rejects out-of-range fields rather
    // than clamping them.
    const wallClock = new Temporal.PlainDateTime(
      Date$Date$year(date),
      month_to_int(Date$Date$month(date)),
      Date$Date$day(date),
      TimeOfDay$TimeOfDay$hours(time),
      TimeOfDay$TimeOfDay$minutes(time),
      TimeOfDay$TimeOfDay$seconds(time),
      Math.floor(nanoseconds / 1_000_000),
      Math.floor(nanoseconds / 1_000) % 1_000,
      nanoseconds % 1_000,
    );
    const earlier = wallClock.toZonedDateTime(timeZone, {
      disambiguation: "earlier",
    });
    const later = wallClock.toZonedDateTime(timeZone, {
      disambiguation: "later",
    });
    const earlierTimestamp = toTimestamp(earlier.epochNanoseconds);
    if (earlier.epochNanoseconds === later.epochNanoseconds) {
      return Result$Ok($timeZone.Resolution$Unique(earlierTimestamp));
    }
    const laterTimestamp = toTimestamp(later.epochNanoseconds);
    // Clocks going back (an overlap) leave the earlier instant at the
    // larger offset; clocks going forward (a gap) at the smaller one.
    return Result$Ok(
      earlier.offsetNanoseconds > later.offsetNanoseconds
        ? $timeZone.Resolution$Ambiguous(earlierTimestamp, laterTimestamp)
        : $timeZone.Resolution$Skipped(earlierTimestamp, laterTimestamp),
    );
  } catch {
    return Result$Error(undefined);
  }
};

function transition(
  timestamp: Timestamp$,
  timeZone: string,
  direction: "next" | "previous",
) {
  try {
    const found = toZonedDateTime(timestamp, timeZone)
      .getTimeZoneTransition(direction);
    return Result$Ok(mapOption(found, (z) => toTimestamp(z.epochNanoseconds)));
  } catch {
    return Result$Error(undefined);
  }
}

export const next_transition: typeof $timeZone.next_transition = (
  timestamp,
  timeZone,
) => transition(timestamp, timeZone, "next");

export const previous_transition: typeof $timeZone.previous_transition = (
  timestamp,
  timeZone,
) => transition(timestamp, timeZone, "previous");
