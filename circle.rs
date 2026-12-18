//! Synthetic sample: millimetres to PDF points (1 inch = 25.4 mm = 72 pt).

const PAGE_MM: f64 = 210.0;

/// Returns the PDF point size for `millimeters`, or 0 when the value is not
/// finite, not positive, or wider than a 210 mm page.
#[no_mangle]
pub extern "C" fn circle_points(millimeters: f64) -> f64 {
    if millimeters.is_finite() && millimeters > 0.0 && millimeters <= PAGE_MM {
        millimeters * 72.0 / 25.4
    } else {
        0.0
    }
}

#[cfg(test)]
mod tests {
    use super::circle_points;

    fn close(a: f64, b: f64) -> bool {
        (a - b).abs() < 1e-9
    }

    #[test]
    fn converts_geometry() {
        assert!(close(circle_points(25.4), 72.0));
        assert!(close(circle_points(10.0), 28.346_456_692_913_385));
        assert!(close(circle_points(210.0), 595.275_590_551_181_1));
        assert!(close(circle_points(50.8) / circle_points(25.4), 2.0));
    }

    #[test]
    fn rejects_invalid_and_off_page() {
        for v in [
            0.0,
            -0.0,
            -1.0,
            210.000_001,
            1e9,
            f64::NAN,
            f64::INFINITY,
            f64::NEG_INFINITY,
        ] {
            assert_eq!(circle_points(v), 0.0, "input {v}");
        }
        assert!(circle_points(f64::MIN_POSITIVE) > 0.0);
    }
}
