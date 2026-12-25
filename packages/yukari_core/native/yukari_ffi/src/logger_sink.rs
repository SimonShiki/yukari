use std::time::Duration;

use log::{Level, LevelFilter};

use crate::error::FfiError;

pub(crate) const fn level_rank(level: LevelFilter) -> u8 {
    match level {
        LevelFilter::Off => 0,
        LevelFilter::Error => 1,
        LevelFilter::Warn => 2,
        LevelFilter::Info => 3,
        LevelFilter::Debug => 4,
        LevelFilter::Trace => 5,
    }
}

pub(crate) const fn filter_from_rank(rank: u8) -> LevelFilter {
    match rank {
        0 => LevelFilter::Off,
        1 => LevelFilter::Error,
        2 => LevelFilter::Warn,
        3 => LevelFilter::Info,
        4 => LevelFilter::Debug,
        _ => LevelFilter::Trace,
    }
}

pub(crate) const fn level_filter_name(level: LevelFilter) -> &'static str {
    match level {
        LevelFilter::Off => "off",
        LevelFilter::Error => "error",
        LevelFilter::Warn => "warn",
        LevelFilter::Info => "info",
        LevelFilter::Debug => "debug",
        LevelFilter::Trace => "trace",
    }
}

pub(crate) fn level_name(level: Level) -> &'static str {
    level_filter_name(level.to_level_filter())
}

pub(crate) const fn tracing_level(level: &tracing::Level) -> Level {
    match *level {
        tracing::Level::ERROR => Level::Error,
        tracing::Level::WARN => Level::Warn,
        tracing::Level::INFO => Level::Info,
        tracing::Level::DEBUG => Level::Debug,
        tracing::Level::TRACE => Level::Trace,
    }
}

pub(crate) const fn tracing_level_filter(
    level: LevelFilter,
) -> tracing::level_filters::LevelFilter {
    match level {
        LevelFilter::Off => tracing::level_filters::LevelFilter::OFF,
        LevelFilter::Error => tracing::level_filters::LevelFilter::ERROR,
        LevelFilter::Warn => tracing::level_filters::LevelFilter::WARN,
        LevelFilter::Info => tracing::level_filters::LevelFilter::INFO,
        LevelFilter::Debug => tracing::level_filters::LevelFilter::DEBUG,
        LevelFilter::Trace => tracing::level_filters::LevelFilter::TRACE,
    }
}

pub(crate) fn parse_level_filter(level: &str) -> Result<LevelFilter, FfiError> {
    match level.trim().to_ascii_lowercase().as_str() {
        "off" | "disabled" => Ok(LevelFilter::Off),
        "error" => Ok(LevelFilter::Error),
        "warn" | "warning" => Ok(LevelFilter::Warn),
        "info" => Ok(LevelFilter::Info),
        "debug" => Ok(LevelFilter::Debug),
        "trace" => Ok(LevelFilter::Trace),
        _ => Err(FfiError::invalid_arg(format!("invalid log level: {level:?}"))),
    }
}

#[cfg(target_os = "android")]
unsafe extern "C" {
    fn __android_log_write(
        prio: std::ffi::c_int,
        tag: *const std::ffi::c_char,
        text: *const std::ffi::c_char,
    ) -> std::ffi::c_int;
}

#[cfg(target_os = "android")]
pub(crate) fn write_platform_sink(
    _duration: Duration,
    level: Level,
    target: &str,
    message: &str,
) {
    let prio: std::ffi::c_int = match level {
        Level::Trace => 2,
        Level::Debug => 3,
        Level::Info => 4,
        Level::Warn => 5,
        Level::Error => 6,
    };
    let mut text = format!("{target}: {message}");
    if text.as_bytes().contains(&0) {
        text = text.replace('\0', " ");
    }
    if let Ok(c_text) = std::ffi::CString::new(text) {
        unsafe {
            __android_log_write(prio, c"YukariEasyTier".as_ptr(), c_text.as_ptr());
        }
    }
}

#[cfg(not(target_os = "android"))]
pub(crate) fn write_platform_sink(
    duration: Duration,
    level: Level,
    target: &str,
    message: &str,
) {
    use std::{fmt::Write as _, io::Write as _};

    let timestamp = format_rfc3339_utc(duration);
    let mut line = String::with_capacity(timestamp.len() + target.len() + message.len() + 16);
    let _ = writeln!(line, "{timestamp} {level:<5} {target}: {message}");
    let _ = std::io::stderr().lock().write_all(line.as_bytes());
}

#[cfg(not(target_os = "android"))]
fn format_rfc3339_utc(duration: Duration) -> String {
    let seconds = duration.as_secs();
    let seconds_of_day = seconds % 86_400;
    let (year, month, day) = civil_date_from_unix_days((seconds / 86_400) as i64);
    let hour = seconds_of_day / 3_600;
    let minute = seconds_of_day % 3_600 / 60;
    let second = seconds_of_day % 60;
    format!(
        "{year:04}-{month:02}-{day:02}T{hour:02}:{minute:02}:{second:02}.{:03}Z",
        duration.subsec_millis()
    )
}

#[cfg(not(target_os = "android"))]
fn civil_date_from_unix_days(days: i64) -> (i64, i64, i64) {
    let days = days + 719_468;
    let era = if days >= 0 { days } else { days - 146_096 } / 146_097;
    let day_of_era = days - era * 146_097;
    let year_of_era =
        (day_of_era - day_of_era / 1_460 + day_of_era / 36_524 - day_of_era / 146_096) / 365;
    let mut year = year_of_era + era * 400;
    let day_of_year = day_of_era - (365 * year_of_era + year_of_era / 4 - year_of_era / 100);
    let month_prime = (5 * day_of_year + 2) / 153;
    let day = day_of_year - (153 * month_prime + 2) / 5 + 1;
    let month = month_prime + if month_prime < 10 { 3 } else { -9 };
    year += i64::from(month <= 2);
    (year, month, day)
}

#[cfg(all(test, not(target_os = "android")))]
mod tests {
    use super::*;

    #[test]
    fn format_rfc3339_utc_handles_epoch_leap_and_century_dates() {
        assert_eq!(
            format_rfc3339_utc(Duration::from_millis(0)),
            "1970-01-01T00:00:00.000Z"
        );
        // 2024-02-29T23:59:59.042Z = 1709251199s + 42ms
        assert_eq!(
            format_rfc3339_utc(Duration::from_secs(1_709_251_199) + Duration::from_millis(42)),
            "2024-02-29T23:59:59.042Z"
        );
        // 2100-03-01T00:00:00.000Z (2100 is not a leap year)
        assert_eq!(
            format_rfc3339_utc(Duration::from_secs(4_107_542_400)),
            "2100-03-01T00:00:00.000Z"
        );
    }
}
