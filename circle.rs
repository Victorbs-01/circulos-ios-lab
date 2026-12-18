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

/// Sheet layout (A4 portrait, 210 x 297 mm): 2 columns x 3 rows per page,
/// row-major order, circle diameter 56 mm, centres in mm from the top-left.
const PER_PAGE: u32 = 6;
const COL_X: [f64; 2] = [65.0, 145.0];
const ROW_Y: [f64; 3] = [68.5, 148.5, 228.5];

/// C: `unsigned sheet_pages(unsigned count);`
/// Pages needed for `count` circles; 0 for 0. Never overflows or panics.
#[no_mangle]
pub extern "C" fn sheet_pages(count: u32) -> u32 {
    count.div_ceil(PER_PAGE)
}

/// C: `unsigned sheet_position(unsigned index, double *x_mm, double *y_mm);`
/// Zero-based `index` (any value) returns the zero-based page and writes the
/// circle centre in mm from the page's top-left. Null pointers are skipped.
///
/// # Safety
/// Non-null outputs must point to aligned, writable doubles.
#[no_mangle]
pub unsafe extern "C" fn sheet_position(index: u32, x_mm: *mut f64, y_mm: *mut f64) -> u32 {
    let slot = (index % PER_PAGE) as usize;
    // SAFETY: caller passes null or valid, aligned, writable doubles.
    unsafe {
        if let Some(x) = x_mm.as_mut() {
            *x = COL_X[slot % 2];
        }
        if let Some(y) = y_mm.as_mut() {
            *y = ROW_Y[slot / 2];
        }
    }
    index / PER_PAGE
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pos(i: u32) -> (u32, f64, f64) {
        let (mut x, mut y) = (f64::NAN, f64::NAN);
        (unsafe { sheet_position(i, &mut x, &mut y) }, x, y)
    }

    #[test]
    fn positions_row_major() {
        let want = [
            (65.0, 68.5),
            (145.0, 68.5),
            (65.0, 148.5),
            (145.0, 148.5),
            (65.0, 228.5),
            (145.0, 228.5),
        ];
        for i in 0..9u32 {
            let (p, x, y) = pos(i);
            assert_eq!(p, i / 6);
            assert_eq!((x, y), want[(i % 6) as usize]);
        }
        assert_eq!(pos(u32::MAX).0, u32::MAX / 6);
        assert_eq!(
            unsafe { sheet_position(3, std::ptr::null_mut(), std::ptr::null_mut()) },
            0
        );
    }

    #[test]
    fn fits_margins_without_overlap() {
        let r = 28.0;
        for i in 0..6 {
            let (_, x, y) = pos(i);
            assert!(x - r >= 10.0 && x + r <= 200.0 && y - r >= 10.0 && y + r <= 287.0);
            for j in 0..i {
                let (_, a, b) = pos(j);
                assert!(((x - a).powi(2) + (y - b).powi(2)).sqrt() >= 2.0 * r);
            }
        }
    }

    #[test]
    fn paginates() {
        for (n, p) in [
            (0, 0),
            (1, 1),
            (6, 1),
            (7, 2),
            (9, 2),
            (12, 2),
            (u32::MAX, u32::MAX / 6 + 1),
        ] {
            assert_eq!(sheet_pages(n), p, "count {n}");
        }
    }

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
