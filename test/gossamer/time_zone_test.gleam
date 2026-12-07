import gleam/list
import gleam/option.{None, Some}
import gleam/time/calendar.{Date, TimeOfDay}
import gleam/time/duration
import gleam/time/timestamp.{type Timestamp}
import gleeunit/should
import gossamer/time_zone.{Ambiguous, Skipped, Unique}

fn at(rfc3339: String) -> Timestamp {
  let assert Ok(timestamp) = timestamp.parse_rfc3339(rfc3339)
  timestamp
}

const max_seconds = 8_640_000_000_000

const valid_zones = [
  "America/New_York", "Europe/Paris", "Europe/London", "Asia/Tokyo",
  "Asia/Kolkata", "Australia/Lord_Howe", "Pacific/Apia", "UTC", "utc", "Utc",
  "europe/paris", "EUROPE/PARIS", "Asia/Calcutta", "US/Pacific", "EST5EDT",
  "Etc/GMT+5", "GMT0", "W-SU", "+05", "+0530", "+05:30", "-00:00", "-05:00",
]

const invalid_zones = [
  "", " UTC", "Z", "z", "UTC+5", "EST5", "+5", "+24:00", "+05:30:15", "[UTC]",
  "T12:00+05:30", "T00:00Z", "2020-01-01T00:00Z", "2020-01-01T00:00+05:30",
  "2020-01-01T00:00[Europe/Paris]", "Mars/Phobos",
]

// Validation

pub fn is_valid_accepts_test() {
  list.each(valid_zones, fn(zone) {
    assert time_zone.is_valid(zone) == True
  })
}

pub fn is_valid_rejects_test() {
  list.each(invalid_zones, fn(zone) {
    assert time_zone.is_valid(zone) == False
  })
}

pub fn invalid_zone_fails_every_function_test() {
  let now = timestamp.from_unix_seconds(0)
  let date = Date(2026, calendar.June, 1)
  let time = TimeOfDay(12, 0, 0, 0)
  list.each(invalid_zones, fn(zone) {
    time_zone.offset(now, in: zone) |> should.be_error
    time_zone.to_calendar(now, in: zone) |> should.be_error
    time_zone.from_calendar(date:, time:, in: zone) |> should.be_error
  })
}

pub fn valid_zone_works_in_every_function_test() {
  let now = timestamp.from_unix_seconds(0)
  let date = Date(2026, calendar.June, 1)
  let time = TimeOfDay(12, 0, 0, 0)
  list.each(valid_zones, fn(zone) {
    time_zone.offset(now, in: zone) |> should.be_ok
    time_zone.to_calendar(now, in: zone) |> should.be_ok
    time_zone.from_calendar(date:, time:, in: zone) |> should.be_ok
  })
}

pub fn from_calendar_date_time_string_zone_regression_test() {
  time_zone.from_calendar(
    date: Date(2026, calendar.June, 1),
    time: TimeOfDay(12, 0, 0, 0),
    in: "T12:00+05:30",
  )
  |> should.equal(Error(Nil))
}

pub fn zone_case_is_ignored_test() {
  time_zone.offset(timestamp.from_unix_seconds(0), in: "asia/tokyo")
  |> should.equal(Ok(duration.hours(9)))
}

pub fn alias_and_legacy_zone_offsets_test() {
  let epoch = timestamp.from_unix_seconds(0)
  time_zone.offset(epoch, in: "Asia/Calcutta")
  |> should.equal(Ok(duration.minutes(330)))
  time_zone.offset(epoch, in: "US/Pacific")
  |> should.equal(Ok(duration.hours(-8)))
  time_zone.offset(epoch, in: "Etc/GMT+5")
  |> should.equal(Ok(duration.hours(-5)))
  time_zone.offset(epoch, in: "EST5EDT")
  |> should.equal(Ok(duration.hours(-5)))
  time_zone.offset(epoch, in: "ASIA/TOKYO")
  |> should.equal(Ok(duration.hours(9)))
}

// local

@external(javascript, "./time_zone_test.ffi.mjs", "with_tz")
fn with_tz(value: String, body: fn() -> a) -> a

pub fn local_follows_the_host_zone_test() {
  use <- with_tz("Asia/Tokyo")
  assert time_zone.local() == "Asia/Tokyo"
}

pub fn local_falls_back_to_utc_test() {
  // Node.js and Deno report "Etc/Unknown" for an empty TZ; Bun reports
  // "UTC" itself.
  use <- with_tz("")
  assert time_zone.local() == "UTC"
}

pub fn local_is_valid_test() {
  assert time_zone.is_valid(time_zone.local()) == True
}

pub fn local_to_calendar_test() {
  time_zone.to_calendar(timestamp.system_time(), in: time_zone.local())
  |> should.be_ok
}

// offset

pub fn offset_test() {
  let summer = at("2026-07-01T12:00:00Z")
  let winter = at("2026-01-01T12:00:00Z")
  time_zone.offset(summer, in: "America/New_York")
  |> should.equal(Ok(duration.hours(-4)))
  time_zone.offset(winter, in: "America/New_York")
  |> should.equal(Ok(duration.hours(-5)))
  time_zone.offset(summer, in: "Europe/Paris")
  |> should.equal(Ok(duration.hours(2)))
  time_zone.offset(summer, in: "Europe/London")
  |> should.equal(Ok(duration.hours(1)))
  time_zone.offset(summer, in: "Asia/Tokyo")
  |> should.equal(Ok(duration.hours(9)))
  time_zone.offset(summer, in: "Asia/Kolkata")
  |> should.equal(Ok(duration.minutes(330)))
  time_zone.offset(winter, in: "Australia/Lord_Howe")
  |> should.equal(Ok(duration.minutes(660)))
  time_zone.offset(summer, in: "Australia/Lord_Howe")
  |> should.equal(Ok(duration.minutes(630)))
  time_zone.offset(summer, in: "UTC") |> should.equal(Ok(duration.seconds(0)))
}

pub fn offset_fixed_offsets_test() {
  let now = timestamp.from_unix_seconds(0)
  time_zone.offset(now, in: "+05:30")
  |> should.equal(Ok(duration.minutes(330)))
  time_zone.offset(now, in: "+0530")
  |> should.equal(Ok(duration.minutes(330)))
  time_zone.offset(now, in: "+05") |> should.equal(Ok(duration.hours(5)))
  time_zone.offset(now, in: "-05:00") |> should.equal(Ok(duration.hours(-5)))
  time_zone.offset(now, in: "-00:00")
  |> should.equal(Ok(duration.seconds(0)))
}

pub fn offset_is_positive_east_of_utc_test() {
  let assert Ok(east) =
    time_zone.offset(timestamp.from_unix_seconds(0), in: "Asia/Tokyo")
  let assert Ok(west) =
    time_zone.offset(timestamp.from_unix_seconds(0), in: "America/New_York")
  assert duration.to_seconds(east) == 32_400.0
  assert duration.to_seconds(west) == -18_000.0
}

pub fn offset_with_seconds_test() {
  // New York's local mean time before 1883.
  time_zone.offset(
    timestamp.from_unix_seconds(-5_000_000_000),
    in: "America/New_York",
  )
  |> should.equal(Ok(duration.seconds(-17_762)))
}

pub fn offset_ignores_nanoseconds_of_timestamp_test() {
  time_zone.offset(
    timestamp.from_unix_seconds_and_nanoseconds(0, 999_999_999),
    in: "Asia/Tokyo",
  )
  |> should.equal(Ok(duration.hours(9)))
}

pub fn offset_range_test() {
  time_zone.offset(timestamp.from_unix_seconds(max_seconds), in: "UTC")
  |> should.equal(Ok(duration.seconds(0)))
  time_zone.offset(timestamp.from_unix_seconds(-max_seconds), in: "UTC")
  |> should.equal(Ok(duration.seconds(0)))
  time_zone.offset(
    timestamp.from_unix_seconds_and_nanoseconds(max_seconds, 1),
    in: "UTC",
  )
  |> should.be_error
  time_zone.offset(timestamp.from_unix_seconds(-max_seconds - 1), in: "UTC")
  |> should.be_error
  time_zone.offset(
    timestamp.from_unix_seconds(9_000_000_000_000_000),
    in: "UTC",
  )
  |> should.be_error
}

// to_calendar

pub fn to_calendar_test() {
  time_zone.to_calendar(at("2026-07-01T12:34:56.789Z"), in: "Asia/Tokyo")
  |> should.equal(
    Ok(#(Date(2026, calendar.July, 1), TimeOfDay(21, 34, 56, 789_000_000))),
  )
  time_zone.to_calendar(at("2026-07-01T01:00:00Z"), in: "America/New_York")
  |> should.equal(Ok(#(Date(2026, calendar.June, 30), TimeOfDay(21, 0, 0, 0))))
  time_zone.to_calendar(at("2026-07-01T00:00:00Z"), in: "Asia/Kolkata")
  |> should.equal(Ok(#(Date(2026, calendar.July, 1), TimeOfDay(5, 30, 0, 0))))
  time_zone.to_calendar(at("2026-07-01T00:00:00Z"), in: "+05:30")
  |> should.equal(Ok(#(Date(2026, calendar.July, 1), TimeOfDay(5, 30, 0, 0))))
}

pub fn to_calendar_keeps_nanoseconds_test() {
  time_zone.to_calendar(
    timestamp.from_unix_seconds_and_nanoseconds(0, 123_456_789),
    in: "UTC",
  )
  |> should.equal(
    Ok(#(Date(1970, calendar.January, 1), TimeOfDay(0, 0, 0, 123_456_789))),
  )
}

pub fn to_calendar_offset_with_seconds_test() {
  let instant = timestamp.from_unix_seconds(-5_000_000_000)
  time_zone.to_calendar(instant, in: "America/New_York")
  |> should.equal(
    Ok(#(Date(1811, calendar.July, 23), TimeOfDay(10, 10, 38, 0))),
  )
  // Round trip from the wall-clock time back to the same instant.
  time_zone.from_calendar(
    date: Date(1811, calendar.July, 23),
    time: TimeOfDay(10, 10, 38, 0),
    in: "America/New_York",
  )
  |> should.equal(Ok(Unique(instant)))
}

pub fn to_calendar_negative_timestamp_with_nanoseconds_test() {
  let instant = timestamp.from_unix_seconds_and_nanoseconds(-1, 500_000_000)
  time_zone.to_calendar(instant, in: "UTC")
  |> should.equal(
    Ok(#(Date(1969, calendar.December, 31), TimeOfDay(23, 59, 59, 500_000_000))),
  )
}

pub fn to_calendar_range_test() {
  time_zone.to_calendar(timestamp.from_unix_seconds(max_seconds), in: "UTC")
  |> should.equal(
    Ok(#(Date(275_760, calendar.September, 13), TimeOfDay(0, 0, 0, 0))),
  )
  time_zone.to_calendar(timestamp.from_unix_seconds(-max_seconds), in: "UTC")
  |> should.equal(
    Ok(#(Date(-271_821, calendar.April, 20), TimeOfDay(0, 0, 0, 0))),
  )
  time_zone.to_calendar(
    timestamp.from_unix_seconds_and_nanoseconds(max_seconds, 1),
    in: "UTC",
  )
  |> should.be_error
  time_zone.to_calendar(
    timestamp.from_unix_seconds(-max_seconds - 1),
    in: "UTC",
  )
  |> should.be_error
}

// from_calendar

pub fn from_calendar_unique_test() {
  time_zone.from_calendar(
    date: Date(2026, calendar.June, 1),
    time: TimeOfDay(12, 0, 0, 0),
    in: "America/New_York",
  )
  |> should.equal(Ok(Unique(at("2026-06-01T16:00:00Z"))))
  time_zone.from_calendar(
    date: Date(2026, calendar.June, 1),
    time: TimeOfDay(12, 0, 0, 0),
    in: "+05:30",
  )
  |> should.equal(Ok(Unique(at("2026-06-01T06:30:00Z"))))
}

pub fn from_calendar_skipped_test() {
  // The clocks in New York went from 02:00 to 03:00; 02:30 never happened.
  // `earlier` reads 01:30 and `later` reads 03:30: the requested time
  // shifted by the one-hour gap, not the edges of the gap.
  time_zone.from_calendar(
    date: Date(2026, calendar.March, 8),
    time: TimeOfDay(2, 30, 0, 0),
    in: "America/New_York",
  )
  |> should.equal(
    Ok(Skipped(
      earlier: at("2026-03-08T06:30:00Z"),
      later: at("2026-03-08T07:30:00Z"),
    )),
  )
}

pub fn from_calendar_skipped_instants_read_shifted_wall_time_test() {
  let assert Ok(Skipped(earlier:, later:)) =
    time_zone.from_calendar(
      date: Date(2026, calendar.March, 8),
      time: TimeOfDay(2, 30, 0, 0),
      in: "America/New_York",
    )
  time_zone.to_calendar(earlier, in: "America/New_York")
  |> should.equal(Ok(#(Date(2026, calendar.March, 8), TimeOfDay(1, 30, 0, 0))))
  time_zone.to_calendar(later, in: "America/New_York")
  |> should.equal(Ok(#(Date(2026, calendar.March, 8), TimeOfDay(3, 30, 0, 0))))
}

pub fn from_calendar_ambiguous_test() {
  // The clocks in New York went from 02:00 back to 01:00; 01:30 happened twice.
  time_zone.from_calendar(
    date: Date(2026, calendar.November, 1),
    time: TimeOfDay(1, 30, 0, 0),
    in: "America/New_York",
  )
  |> should.equal(
    Ok(Ambiguous(
      earlier: at("2026-11-01T05:30:00Z"),
      later: at("2026-11-01T06:30:00Z"),
    )),
  )
}

pub fn from_calendar_just_outside_transition_is_unique_test() {
  time_zone.from_calendar(
    date: Date(2026, calendar.March, 8),
    time: TimeOfDay(3, 0, 0, 0),
    in: "America/New_York",
  )
  |> should.equal(Ok(Unique(at("2026-03-08T07:00:00Z"))))
  time_zone.from_calendar(
    date: Date(2026, calendar.March, 8),
    time: TimeOfDay(1, 59, 59, 999_999_999),
    in: "America/New_York",
  )
  |> should.equal(
    Ok(
      Unique(timestamp.add(
        at("2026-03-08T06:59:59Z"),
        duration.nanoseconds(999_999_999),
      )),
    ),
  )
  time_zone.from_calendar(
    date: Date(2026, calendar.November, 1),
    time: TimeOfDay(2, 0, 0, 0),
    in: "America/New_York",
  )
  |> should.equal(Ok(Unique(at("2026-11-01T07:00:00Z"))))
}

pub fn from_calendar_thirty_minute_shift_test() {
  // Lord Howe Island shifts by 30 minutes, not an hour.
  time_zone.from_calendar(
    date: Date(2026, calendar.April, 5),
    time: TimeOfDay(1, 45, 0, 0),
    in: "Australia/Lord_Howe",
  )
  |> should.equal(
    Ok(Ambiguous(
      earlier: at("2026-04-04T14:45:00Z"),
      later: at("2026-04-04T15:15:00Z"),
    )),
  )
  time_zone.from_calendar(
    date: Date(2026, calendar.October, 4),
    time: TimeOfDay(2, 15, 0, 0),
    in: "Australia/Lord_Howe",
  )
  |> should.equal(
    Ok(Skipped(
      earlier: at("2026-10-03T15:15:00Z"),
      later: at("2026-10-03T15:45:00Z"),
    )),
  )
}

pub fn from_calendar_skipped_whole_day_test() {
  // Samoa skipped 2011-12-30 entirely, moving across the date line.
  let assert Ok(Skipped(earlier:, later:)) =
    time_zone.from_calendar(
      date: Date(2011, calendar.December, 30),
      time: TimeOfDay(12, 0, 0, 0),
      in: "Pacific/Apia",
    )
  assert earlier == at("2011-12-29T22:00:00Z")
  assert later == at("2011-12-30T22:00:00Z")
  assert timestamp.difference(earlier, later) == duration.seconds(86_400)
}

pub fn from_calendar_keeps_nanoseconds_test() {
  time_zone.from_calendar(
    date: Date(1970, calendar.January, 1),
    time: TimeOfDay(0, 0, 0, 123_456_789),
    in: "UTC",
  )
  |> should.equal(
    Ok(Unique(timestamp.from_unix_seconds_and_nanoseconds(0, 123_456_789))),
  )
}

pub fn from_calendar_negative_timestamp_round_trip_test() {
  let instant = timestamp.from_unix_seconds_and_nanoseconds(-1_234_567, 7)
  let assert Ok(#(date, time)) =
    time_zone.to_calendar(instant, in: "Asia/Tokyo")
  time_zone.from_calendar(date:, time:, in: "Asia/Tokyo")
  |> should.equal(Ok(Unique(instant)))
}

pub fn from_calendar_invalid_date_test() {
  let time = TimeOfDay(12, 0, 0, 0)
  let invalid = [
    Date(2026, calendar.February, 30),
    Date(2026, calendar.February, 29),
    Date(2026, calendar.June, 0),
    Date(2026, calendar.June, 31),
    Date(2026, calendar.June, -1),
    Date(2026, calendar.June, 32),
  ]
  list.each(invalid, fn(date) {
    time_zone.from_calendar(date:, time:, in: "UTC") |> should.be_error
  })
  // A leap day is valid.
  time_zone.from_calendar(
    date: Date(2028, calendar.February, 29),
    time:,
    in: "UTC",
  )
  |> should.be_ok
}

pub fn from_calendar_invalid_time_test() {
  let date = Date(2026, calendar.June, 1)
  let invalid = [
    TimeOfDay(24, 0, 0, 0),
    TimeOfDay(-1, 0, 0, 0),
    TimeOfDay(0, 60, 0, 0),
    TimeOfDay(0, -1, 0, 0),
    TimeOfDay(0, 0, 60, 0),
    TimeOfDay(0, 0, -1, 0),
    TimeOfDay(0, 0, 0, -1),
    TimeOfDay(0, 0, 0, 1_000_000_000),
  ]
  list.each(invalid, fn(time) {
    time_zone.from_calendar(date:, time:, in: "UTC") |> should.be_error
  })
  time_zone.from_calendar(
    date:,
    time: TimeOfDay(23, 59, 59, 999_999_999),
    in: "UTC",
  )
  |> should.be_ok
}

pub fn from_calendar_range_test() {
  time_zone.from_calendar(
    date: Date(275_760, calendar.September, 13),
    time: TimeOfDay(0, 0, 0, 0),
    in: "UTC",
  )
  |> should.equal(Ok(Unique(timestamp.from_unix_seconds(max_seconds))))
  time_zone.from_calendar(
    date: Date(275_760, calendar.September, 13),
    time: TimeOfDay(0, 0, 0, 1),
    in: "UTC",
  )
  |> should.be_error
  time_zone.from_calendar(
    date: Date(-271_821, calendar.April, 20),
    time: TimeOfDay(0, 0, 0, 0),
    in: "UTC",
  )
  |> should.equal(Ok(Unique(timestamp.from_unix_seconds(-max_seconds))))
  time_zone.from_calendar(
    date: Date(-271_821, calendar.April, 19),
    time: TimeOfDay(23, 59, 59, 999_999_999),
    in: "UTC",
  )
  |> should.be_error
  time_zone.from_calendar(
    date: Date(1_000_000, calendar.January, 1),
    time: TimeOfDay(0, 0, 0, 0),
    in: "UTC",
  )
  |> should.be_error
}

pub fn from_calendar_range_edge_with_offset_test() {
  // 275760-09-13T00:00 in +01:00 is an hour before the end of the range;
  // 275760-09-13T00:30 in -01:00 is past it.
  time_zone.from_calendar(
    date: Date(275_760, calendar.September, 13),
    time: TimeOfDay(0, 0, 0, 0),
    in: "+01:00",
  )
  |> should.equal(Ok(Unique(timestamp.from_unix_seconds(max_seconds - 3600))))
  time_zone.from_calendar(
    date: Date(275_760, calendar.September, 13),
    time: TimeOfDay(0, 30, 0, 0),
    in: "-01:00",
  )
  |> should.be_error
}

// to_timestamp

pub fn to_timestamp_unique_test() {
  let instant = at("2026-06-01T16:00:00Z")
  time_zone.to_timestamp(Unique(instant)) |> should.equal(instant)
}

pub fn to_timestamp_ambiguous_test() {
  let earlier = at("2026-11-01T05:30:00Z")
  let later = at("2026-11-01T06:30:00Z")
  time_zone.to_timestamp(Ambiguous(earlier:, later:)) |> should.equal(earlier)
}

pub fn to_timestamp_skipped_test() {
  let earlier = at("2026-03-08T06:30:00Z")
  let later = at("2026-03-08T07:30:00Z")
  time_zone.to_timestamp(Skipped(earlier:, later:)) |> should.equal(later)
}

pub fn to_timestamp_from_calendar_test() {
  let assert Ok(skipped) =
    time_zone.from_calendar(
      date: Date(2026, calendar.March, 8),
      time: TimeOfDay(2, 30, 0, 0),
      in: "America/New_York",
    )
  time_zone.to_timestamp(skipped) |> should.equal(at("2026-03-08T07:30:00Z"))
}

// Transitions

const new_york = "America/New_York"

pub fn next_transition_test() {
  time_zone.next_transition(at("2026-01-01T00:00:00Z"), in: new_york)
  |> should.equal(Ok(Some(at("2026-03-08T07:00:00Z"))))
}

pub fn next_transition_at_transition_returns_following_test() {
  time_zone.next_transition(at("2026-03-08T07:00:00Z"), in: new_york)
  |> should.equal(Ok(Some(at("2026-11-01T06:00:00Z"))))
}

pub fn next_transition_just_before_transition_test() {
  let before =
    timestamp.add(at("2026-03-08T07:00:00Z"), duration.nanoseconds(-1))
  time_zone.next_transition(before, in: new_york)
  |> should.equal(Ok(Some(at("2026-03-08T07:00:00Z"))))
}

pub fn previous_transition_at_transition_returns_preceding_test() {
  time_zone.previous_transition(at("2026-03-08T07:00:00Z"), in: new_york)
  |> should.equal(Ok(Some(at("2025-11-02T06:00:00Z"))))
}

pub fn previous_transition_just_after_transition_test() {
  let after = timestamp.add(at("2026-03-08T07:00:00Z"), duration.nanoseconds(1))
  time_zone.previous_transition(after, in: new_york)
  |> should.equal(Ok(Some(at("2026-03-08T07:00:00Z"))))
}

pub fn transition_changes_offset_test() {
  let assert Ok(Some(next)) =
    time_zone.next_transition(at("2026-01-01T00:00:00Z"), in: new_york)
  let assert Ok(Some(previous)) =
    time_zone.previous_transition(at("2026-01-01T00:00:00Z"), in: new_york)
  list.each([next, previous], fn(transition) {
    let before = timestamp.add(transition, duration.nanoseconds(-1))
    let assert Ok(offset_before) = time_zone.offset(before, in: new_york)
    let assert Ok(offset_at) = time_zone.offset(transition, in: new_york)
    assert offset_before != offset_at
  })
  assert time_zone.offset(next, in: new_york) == Ok(duration.hours(-4))
  assert time_zone.offset(previous, in: new_york) == Ok(duration.hours(-5))
}

pub fn transition_without_transitions_test() {
  let now = at("2026-01-01T00:00:00Z")
  list.each(["UTC", "+05:30"], fn(zone) {
    time_zone.next_transition(now, in: zone) |> should.equal(Ok(None))
    time_zone.previous_transition(now, in: zone) |> should.equal(Ok(None))
  })
}

pub fn transition_ended_rules_test() {
  let now = at("2026-01-01T00:00:00Z")
  list.each(["Asia/Tokyo", "Asia/Kolkata"], fn(zone) {
    time_zone.next_transition(now, in: zone) |> should.equal(Ok(None))
    let assert Ok(Some(_)) = time_zone.previous_transition(now, in: zone)
  })
}

pub fn transition_invalid_zone_test() {
  let now = timestamp.from_unix_seconds(0)
  list.each(invalid_zones, fn(zone) {
    time_zone.next_transition(now, in: zone) |> should.be_error
    time_zone.previous_transition(now, in: zone) |> should.be_error
  })
}

pub fn transition_out_of_range_test() {
  let beyond = timestamp.from_unix_seconds(max_seconds + 1)
  let below = timestamp.from_unix_seconds(-max_seconds - 1)
  list.each([beyond, below], fn(instant) {
    time_zone.next_transition(instant, in: new_york) |> should.be_error
    time_zone.previous_transition(instant, in: new_york) |> should.be_error
  })
}

pub fn transition_range_edges_test() {
  let top = timestamp.from_unix_seconds(max_seconds)
  let bottom = timestamp.from_unix_seconds(-max_seconds)
  // Nothing later can be represented, and nothing precedes a zone's first
  // transition.
  assert time_zone.next_transition(top, in: new_york) == Ok(None)
  assert time_zone.previous_transition(bottom, in: new_york) == Ok(None)
  time_zone.previous_transition(top, in: new_york) |> should.be_ok
  time_zone.next_transition(bottom, in: new_york) |> should.be_ok
}

pub fn transition_after_skipped_earlier_test() {
  let assert Ok(Skipped(earlier:, ..)) =
    time_zone.from_calendar(
      date: Date(2026, calendar.March, 8),
      time: TimeOfDay(2, 30, 0, 0),
      in: new_york,
    )
  time_zone.next_transition(earlier, in: new_york)
  |> should.equal(Ok(Some(at("2026-03-08T07:00:00Z"))))
}
