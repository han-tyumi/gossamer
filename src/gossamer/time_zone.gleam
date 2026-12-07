//// Time zone rules for [`gleam/time`](https://hexdocs.pm/gleam_time/):
//// UTC offsets, converting between an instant and a wall-clock date
//// and time in a zone, resolving a wall-clock time that is
//// ambiguous or skipped around a daylight saving change, and finding
//// the moments the UTC offset changes.
////
//// `gleam/time` has no time zone rules of its own: its `calendar`
//// module only knows UTC and the host's current offset. This module
//// fills that gap with the JavaScript `Temporal` API, on the types
//// `gleam/time` already provides ([`Timestamp`](https://hexdocs.pm/gleam_time/gleam/time/timestamp.html#Timestamp),
//// [`Duration`](https://hexdocs.pm/gleam_time/gleam/time/duration.html#Duration),
//// [`Date`](https://hexdocs.pm/gleam_time/gleam/time/calendar.html#Date) and
//// [`TimeOfDay`](https://hexdocs.pm/gleam_time/gleam/time/calendar.html#TimeOfDay)).
//// No `Temporal` type is exposed. Functions that compute with time
//// zone rules live here; plain data conversions stay in `gleam/time`.
////
//// See [`Temporal`](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Temporal)
//// on MDN.
////
//// ## Time zones
////
//// A time zone is a `String`, and the rules come from the runtime's own
//// time zone database. These are accepted:
////
//// - IANA time zone names, in any letter case: `"Europe/Paris"`,
////   `"europe/paris"`, `"Etc/GMT+5"`.
//// - Aliases and legacy names: `"Asia/Calcutta"`, `"US/Pacific"`,
////   `"EST5EDT"`.
//// - `"UTC"`, in any letter case.
//// - Fixed offsets from UTC: `"+05"`, `"+0530"`, `"+05:30"`, `"-00:00"`.
////
//// Anything else is invalid, including the empty string, `"Z"`, `"UTC+5"`,
//// `"+5"`, offsets with seconds, and date-time strings such as
//// `"2020-01-01T00:00+05:30"`. Use [`is_valid`](#is_valid) to check a name.
//// The string you pass is never normalized or returned.
////
//// [`gossamer/intl.time_zones`](./intl.html#time_zones) lists the names the
//// runtime supports. That list is not the set this module accepts: it
//// never includes fixed offsets, and whether `"UTC"` and a given alias
//// appear depends on the runtime.
////
//// > **Note**: Each runtime bundles its own time zone database, so a
//// > zone's rules can differ between runtimes and between versions of one
//// > runtime. See [runtime gaps](../runtime-gaps.html).
////
//// > **Note**: A zone's offset can include seconds, mostly before the zone
//// > adopted standard time (`"Africa/Monrovia"` kept one until 1972).
//// > `gleam/time`'s `timestamp.to_calendar` and `timestamp.to_rfc3339`
//// > round such an offset to the minute, and RFC 3339 cannot represent
//// > it. Use [`to_calendar`](#to_calendar) for the wall-clock time.

import gleam/option.{type Option}
import gleam/time/calendar.{type Date, type TimeOfDay}
import gleam/time/duration.{type Duration}
import gleam/time/timestamp.{type Timestamp}

/// What a wall-clock date and time resolves to in a time zone. Most
/// wall-clock times happen exactly once; around a change in the zone's
/// UTC offset they can happen twice or not at all.
///
/// See [`from_calendar`](#from_calendar) to get one and
/// [`to_timestamp`](#to_timestamp) to pick a single instant from it.
///
pub type Resolution {
  /// The wall-clock time happened exactly once.
  Unique(Timestamp)

  /// The clocks went back, so the wall-clock time happened twice. For
  /// 01:30 on the night New York leaves daylight saving time, `earlier`
  /// is 01:30 EDT and `later` is 01:30 EST, an hour apart.
  Ambiguous(earlier: Timestamp, later: Timestamp)

  /// The clocks went forward, so the wall-clock time never happened. The
  /// two instants are the requested time shifted back and forward by
  /// the length of the gap. They are not the edges of the gap.
  ///
  /// For 02:30 on the day New York starts daylight saving time, the
  /// clocks skip from 02:00 to 03:00, a gap of one hour. `earlier` is
  /// 01:30 EST (06:30 UTC) and `later` is 03:30 EDT (07:30 UTC). To get a
  /// single instant, use [`to_timestamp`](#to_timestamp). For the moment the
  /// clocks changed, apply [`next_transition`](#next_transition) to
  /// `earlier`.
  Skipped(earlier: Timestamp, later: Timestamp)
}

/// The host's time zone name. If the host reports a name this module does
/// not accept (Node.js and Deno report `"Etc/Unknown"` when the `TZ`
/// environment variable is empty), returns `"UTC"`. The result is always
/// valid for [`is_valid`](#is_valid).
///
/// Equivalent to JavaScript's `Temporal.Now.timeZoneId`.
///
/// > **Note**: The name is whatever the host reports and is not guaranteed
/// > to be canonical. One runtime can return an alias such as
/// > `"Asia/Calcutta"` or `"EST5EDT"` where another returns the canonical
/// > name. See [runtime gaps](../runtime-gaps.html).
///
/// ## Examples
///
/// ```gleam
/// time_zone.local()
/// // -> "Europe/Paris"
/// ```
///
@external(javascript, "./time_zone.ffi.mjs", "local")
pub fn local() -> String

/// Checks whether `time_zone` is a time zone this module accepts; see the
/// module documentation for the accepted forms. This is exactly the
/// condition under which the other functions don't fail because of the
/// time zone.
///
/// ## Examples
///
/// ```gleam
/// assert time_zone.is_valid("Europe/Paris") == True
/// assert time_zone.is_valid("+05:30") == True
/// assert time_zone.is_valid("Mars/Phobos") == False
/// ```
///
@external(javascript, "./time_zone.ffi.mjs", "is_valid")
pub fn is_valid(time_zone: String) -> Bool

/// The UTC offset of `time_zone` at `timestamp`. The sign follows
/// `gleam/time`'s `calendar.local_offset`: positive east of UTC, so
/// `Asia/Tokyo` is `duration.hours(9)` and `America/New_York` is
/// negative. The offset can include seconds, mostly for dates before the
/// zone adopted standard time. It never has a fractional second.
///
/// Returns an error if `time_zone` is invalid or `timestamp` is outside the
/// range `Temporal` supports (8,640,000,000,000 seconds either side of the
/// Unix epoch).
///
/// > **Note**: `gleam/time` 1.12's `timestamp.to_rfc3339` prints the wrong
/// > hour for a negative offset that isn't a whole number of hours, such
/// > as `"America/St_Johns"` (`-03:30` comes out as `-04:30`). The date
/// > and time it prints are right; only the offset suffix is off.
///
/// ## Examples
///
/// ```gleam
/// assert time_zone.offset(timestamp.from_unix_seconds(0), in: "Asia/Tokyo")
///   == Ok(duration.hours(9))
/// ```
///
@external(javascript, "./time_zone.ffi.mjs", "offset")
pub fn offset(
  timestamp: Timestamp,
  in time_zone: String,
) -> Result(Duration, Nil)

/// The wall-clock date and time (in the ISO calendar) of `timestamp` in
/// `time_zone`.
///
/// Prefer this over combining [`offset`](#offset) with
/// `timestamp.to_calendar`, which rounds an offset with seconds to the
/// minute and so gives the wrong time where the offset has seconds.
///
/// Returns an error if `time_zone` is invalid or `timestamp` is outside the
/// range `Temporal` supports (8,640,000,000,000 seconds either side of the
/// Unix epoch).
///
/// ## Examples
///
/// ```gleam
/// let epoch = timestamp.from_unix_seconds(0)
/// assert time_zone.to_calendar(epoch, in: "Asia/Tokyo")
///   == Ok(#(
///     calendar.Date(1970, calendar.January, 1),
///     calendar.TimeOfDay(9, 0, 0, 0),
///   ))
/// ```
///
@external(javascript, "./time_zone.ffi.mjs", "to_calendar")
pub fn to_calendar(
  timestamp: Timestamp,
  in time_zone: String,
) -> Result(#(Date, TimeOfDay), Nil)

/// Resolves the wall-clock `date` and `time` in `time_zone` to the instant or
/// instants it denotes. See [`Resolution`](#Resolution) for the three
/// outcomes.
///
/// Returns an error if `time_zone` is invalid, `date` or `time` isn't a real
/// calendar date or time of day (February 30, day `0`, hour `24`, minute
/// `60`, second `60`, or nanoseconds outside `0`–`999_999_999`), or the
/// result is outside the range `Temporal` supports (8,640,000,000,000
/// seconds either side of the Unix epoch).
///
/// ## Examples
///
/// ```gleam
/// // 02:30 never happened in New York on 2026-03-08.
/// let assert Ok(time_zone.Skipped(earlier:, later:)) =
///   time_zone.from_calendar(
///     date: calendar.Date(2026, calendar.March, 8),
///     time: calendar.TimeOfDay(2, 30, 0, 0),
///     in: "America/New_York",
///   )
/// // 01:30 EST and 03:30 EDT
/// assert timestamp.to_rfc3339(earlier, calendar.utc_offset)
///   == "2026-03-08T06:30:00Z"
/// assert timestamp.to_rfc3339(later, calendar.utc_offset)
///   == "2026-03-08T07:30:00Z"
/// ```
///
@external(javascript, "./time_zone.ffi.mjs", "from_calendar")
pub fn from_calendar(
  date date: Date,
  time time: TimeOfDay,
  in time_zone: String,
) -> Result(Resolution, Nil)

/// Picks one instant from a [`Resolution`](#Resolution): the instant itself
/// for `Unique`, the first occurrence (`earlier`) for `Ambiguous`, and
/// `later` for `Skipped`, which moves the clock forward past the gap. This
/// is the default behavior of JavaScript's `Temporal` ("compatible"
/// disambiguation).
///
/// ## Examples
///
/// ```gleam
/// let earlier = timestamp.from_unix_seconds(1_000)
/// let later = timestamp.from_unix_seconds(4_600)
/// assert time_zone.to_timestamp(time_zone.Ambiguous(earlier:, later:))
///   == earlier
/// assert time_zone.to_timestamp(time_zone.Skipped(earlier:, later:))
///   == later
/// ```
///
pub fn to_timestamp(resolution: Resolution) -> Timestamp {
  case resolution {
    Unique(timestamp) -> timestamp
    Ambiguous(earlier:, ..) -> earlier
    Skipped(later:, ..) -> later
  }
}

/// The first moment after `timestamp` at which the UTC offset of
/// `time_zone` changes. A `timestamp` that is itself a transition returns
/// the following one. The [`offset`](#offset) at the returned instant is
/// the new offset.
///
/// Returns `Ok(None)` if the zone has no later transition that `Temporal`
/// can represent: fixed offsets, `"UTC"` and zones whose rules have ended,
/// such as `Asia/Tokyo`. Returns an error if `time_zone` is invalid or
/// `timestamp` is outside the range `Temporal` supports
/// (8,640,000,000,000 seconds either side of the Unix epoch).
///
/// Equivalent to JavaScript's `Temporal.ZonedDateTime.getTimeZoneTransition`
/// with direction `"next"`.
///
/// > **Note**: Transitions come from the runtime's own time zone database
/// > and can differ between runtimes for some zones. See
/// > [runtime gaps](../runtime-gaps.html).
///
/// ## Examples
///
/// ```gleam
/// // New York starts daylight saving time on 2026-03-08.
/// let assert Ok(start) = timestamp.parse_rfc3339("2026-01-01T00:00:00Z")
/// time_zone.next_transition(start, in: "America/New_York")
/// // -> Ok(Some(2026-03-08T07:00:00Z))
/// ```
///
@external(javascript, "./time_zone.ffi.mjs", "next_transition")
pub fn next_transition(
  timestamp: Timestamp,
  in time_zone: String,
) -> Result(Option(Timestamp), Nil)

/// The last moment before `timestamp` at which the UTC offset of
/// `time_zone` changed. A `timestamp` that is itself a transition returns
/// the preceding one. The [`offset`](#offset) at the returned instant is
/// the new offset.
///
/// Returns `Ok(None)` if the zone has no earlier transition that `Temporal`
/// can represent: fixed offsets, `"UTC"` and any instant before the zone's
/// first transition. Returns an error if
/// `time_zone` is invalid or `timestamp` is outside the range `Temporal`
/// supports (8,640,000,000,000 seconds either side of the Unix epoch).
///
/// Equivalent to JavaScript's `Temporal.ZonedDateTime.getTimeZoneTransition`
/// with direction `"previous"`.
///
/// > **Note**: Transitions come from the runtime's own time zone database
/// > and can differ between runtimes for some zones. See
/// > [runtime gaps](../runtime-gaps.html).
///
/// ## Examples
///
/// ```gleam
/// // New York left daylight saving time on 2025-11-02.
/// let assert Ok(start) = timestamp.parse_rfc3339("2026-01-01T00:00:00Z")
/// time_zone.previous_transition(start, in: "America/New_York")
/// // -> Ok(Some(2025-11-02T06:00:00Z))
/// ```
///
@external(javascript, "./time_zone.ffi.mjs", "previous_transition")
pub fn previous_transition(
  timestamp: Timestamp,
  in time_zone: String,
) -> Result(Option(Timestamp), Nil)
