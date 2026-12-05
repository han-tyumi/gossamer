//// BCP 47 locale-identifier parsing and manipulation via the
//// JavaScript `Intl.Locale`. Parse a tag with optional extension
//// subtags, query its components via [`info`](#info), list the
//// calendars or collations the locale supports, and convert between
//// maximal and minimal canonical forms.

import gleam/option.{type Option, None, Some}
import gossamer/intl.{type CaseFirst, type HourCycle}
import gossamer/time_extra.{type Weekday}

/// A parsed BCP 47 locale identifier with optional extension subtags.
///
/// See [Intl.Locale](https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Intl/Locale) on MDN.
///
@external(javascript, "./locale.type.ts", "Locale$")
pub type Locale

/// The dominant writing direction of a locale's primary script.
/// Returned by [`text_direction`](#text_direction).
///
pub type TextDirection {
  /// Left-to-right (Latin, Cyrillic, etc.).
  Ltr

  /// Right-to-left (Arabic, Hebrew, etc.).
  Rtl
}

/// Locale-specific calendar-week information, returned by
/// [`week_info`](#week_info). `first_day` and entries of `weekend`
/// use ISO 8601 day-of-week numbering — Monday is `1`, Sunday is
/// `7`.
///
pub type WeekInfo {
  WeekInfo(first_day: Int, weekend: List(Int))
}

/// A snapshot of a locale's parsed components, returned by
/// [`info`](#info). Components with no value for the locale are
/// `None`.
///
pub type Info {
  Info(
    /// The BCP 47 base name — the language, script (if any), and
    /// region (if any) joined with hyphens, without extension
    /// subtags. For `"en-US-u-ca-gregory"`, this is `"en-US"`.
    base_name: String,
    /// The language subtag (e.g., `"en"`).
    language: String,
    /// The script subtag (e.g., `"Latn"`, `"Hans"`).
    script: Option(String),
    /// The region subtag (e.g., `"US"`, `"CN"`).
    region: Option(String),
    /// The preferred calendar identifier (e.g., `"gregory"`,
    /// `"chinese"`).
    calendar: Option(String),
    /// The preferred case-first ordering.
    case_first: Option(CaseFirst),
    /// The preferred collation identifier (e.g., `"phonebk"`,
    /// `"pinyin"`).
    collation: Option(String),
    /// The preferred first day of the week. `None` when the locale
    /// carries no `-u-fw-` extension; the locale's default is then
    /// available from [`week_info`](#week_info).
    first_day_of_week: Option(Weekday),
    /// The preferred hour cycle.
    hour_cycle: Option(HourCycle),
    /// The preferred numbering-system identifier (e.g., `"latn"`,
    /// `"arab"`).
    numbering_system: Option(String),
    /// Whether numeric collation is preferred — digit runs compared
    /// as numbers rather than character by character.
    numeric: Bool,
  )
}

/// The configuration for a [`Locale`](#Locale). Constructed from a
/// BCP 47 tag with optional per-component overrides.
///
pub opaque type Builder {
  Builder(
    tag: String,
    calendar: Option(String),
    case_first: Option(CaseFirst),
    collation: Option(String),
    first_day_of_week: Option(Weekday),
    hour_cycle: Option(HourCycle),
    language: Option(String),
    numbering_system: Option(String),
    numeric: Option(Bool),
    region: Option(String),
    script: Option(String),
  )
}

/// Creates a `Builder` for the given BCP 47 locale tag (e.g.,
/// `"en-US"`, `"zh-Hans-CN"`).
///
pub fn new(tag: String) -> Builder {
  Builder(
    tag:,
    calendar: None,
    case_first: None,
    collation: None,
    first_day_of_week: None,
    hour_cycle: None,
    language: None,
    numbering_system: None,
    numeric: None,
    region: None,
    script: None,
  )
}

/// Overrides the calendar identifier (e.g., `"gregory"`,
/// `"chinese"`).
///
pub fn with_calendar(builder: Builder, calendar: String) -> Builder {
  Builder(..builder, calendar: Some(calendar))
}

/// Overrides the case-first preference.
///
pub fn with_case_first(builder: Builder, case_first: CaseFirst) -> Builder {
  Builder(..builder, case_first: Some(case_first))
}

/// Overrides the collation identifier (e.g., `"phonebk"`,
/// `"pinyin"`).
///
pub fn with_collation(builder: Builder, collation: String) -> Builder {
  Builder(..builder, collation: Some(collation))
}

/// Overrides the preferred first day of the week (the `-u-fw-`
/// extension).
///
pub fn with_first_day_of_week(
  builder: Builder,
  first_day_of_week: Weekday,
) -> Builder {
  Builder(..builder, first_day_of_week: Some(first_day_of_week))
}

/// Overrides the preferred hour cycle.
///
pub fn with_hour_cycle(builder: Builder, hour_cycle: HourCycle) -> Builder {
  Builder(..builder, hour_cycle: Some(hour_cycle))
}

/// Overrides the language subtag (e.g., `"en"`, `"fr"`).
///
pub fn with_language(builder: Builder, language: String) -> Builder {
  Builder(..builder, language: Some(language))
}

/// Overrides the numbering-system identifier (e.g., `"latn"`,
/// `"arab"`).
///
pub fn with_numbering_system(
  builder: Builder,
  numbering_system: String,
) -> Builder {
  Builder(..builder, numbering_system: Some(numbering_system))
}

/// Overrides whether numeric collation is preferred (digit runs
/// compared as numbers rather than character by character).
///
pub fn with_numeric(builder: Builder, numeric: Bool) -> Builder {
  Builder(..builder, numeric: Some(numeric))
}

/// Overrides the region subtag (e.g., `"US"`, `"CN"`).
///
pub fn with_region(builder: Builder, region: String) -> Builder {
  Builder(..builder, region: Some(region))
}

/// Overrides the script subtag (e.g., `"Latn"`, `"Hans"`).
///
pub fn with_script(builder: Builder, script: String) -> Builder {
  Builder(..builder, script: Some(script))
}

/// Constructs a [`Locale`](#Locale) from the configured builder.
/// Returns `Error(Nil)` if the tag or any override is structurally
/// invalid.
///
pub fn build(builder: Builder) -> Result(Locale, Nil) {
  do_build(
    builder.tag,
    builder.calendar,
    builder.case_first,
    builder.collation,
    builder.first_day_of_week,
    builder.hour_cycle,
    builder.language,
    builder.numbering_system,
    builder.numeric,
    builder.region,
    builder.script,
  )
}

@external(javascript, "./locale.ffi.mjs", "build")
@internal
pub fn do_build(
  tag: String,
  calendar: Option(String),
  case_first: Option(CaseFirst),
  collation: Option(String),
  first_day_of_week: Option(Weekday),
  hour_cycle: Option(HourCycle),
  language: Option(String),
  numbering_system: Option(String),
  numeric: Option(Bool),
  region: Option(String),
  script: Option(String),
) -> Result(Locale, Nil)

/// Returns a snapshot of the locale's parsed components. See
/// [`Info`](#Info).
///
@external(javascript, "./locale.ffi.mjs", "info")
pub fn info(locale: Locale) -> Info

/// The calendars supported by the locale, in preference order.
///
@external(javascript, "./locale.ffi.mjs", "calendars")
pub fn calendars(locale: Locale) -> List(String)

/// The collations supported by the locale, in preference order.
///
@external(javascript, "./locale.ffi.mjs", "collations")
pub fn collations(locale: Locale) -> List(String)

/// The hour cycles supported by the locale, in preference order.
///
@external(javascript, "./locale.ffi.mjs", "hour_cycles")
pub fn hour_cycles(locale: Locale) -> List(HourCycle)

/// The numbering systems supported by the locale, in preference
/// order.
///
@external(javascript, "./locale.ffi.mjs", "numbering_systems")
pub fn numbering_systems(locale: Locale) -> List(String)

/// The IANA time zones associated with the locale's region. Returns
/// `Error(Nil)` when the locale has no region subtag.
///
@external(javascript, "./locale.ffi.mjs", "time_zones")
pub fn time_zones(locale: Locale) -> Result(List(String), Nil)

/// The dominant writing direction of the locale's primary script.
///
@external(javascript, "./locale.ffi.mjs", "text_direction")
pub fn text_direction(locale: Locale) -> TextDirection

/// Locale-specific calendar-week information.
///
@external(javascript, "./locale.ffi.mjs", "week_info")
pub fn week_info(locale: Locale) -> WeekInfo

/// Returns a locale with all subtags filled in to canonical maximal
/// form per the Unicode Likely Subtags algorithm (e.g., `"en"`
/// becomes `"en-Latn-US"`).
///
@external(javascript, "./locale.ffi.mjs", "maximize")
pub fn maximize(locale: Locale) -> Locale

/// Returns a locale with redundant subtags removed per the Unicode
/// Likely Subtags algorithm (e.g., `"en-Latn-US"` becomes `"en"`).
///
@external(javascript, "./locale.ffi.mjs", "minimize")
pub fn minimize(locale: Locale) -> Locale

/// The canonical BCP 47 string representation of the locale,
/// including any extension subtags.
///
@external(javascript, "./locale.ffi.mjs", "to_string")
pub fn to_string(locale: Locale) -> String
