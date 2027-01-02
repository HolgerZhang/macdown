#![cfg_attr(not(test), no_std)]

use core::slice;
mod outline;

/// Collect the positions immediately following NSString line terminators.
///
/// # Safety
/// The caller supplies disjoint input and output buffers, each valid for
/// `length` elements. The block must not end between a CR and its LF.
#[no_mangle]
pub unsafe extern "C" fn mp_line_breaks(
    text: *const u16,
    length: usize,
    base: usize,
    offsets: *mut usize,
) -> usize {
    if length == 0 || text.is_null() || offsets.is_null() || base.checked_add(length).is_none() {
        return 0;
    }
    let units = unsafe { slice::from_raw_parts(text, length) };
    let mut written = 0;
    for (i, &unit) in units.iter().enumerate() {
        match unit {
            0x0d if units.get(i + 1) == Some(&0x0a) => continue,
            0x0a | 0x0d | 0x85 | 0x2028 | 0x2029 => {
                // At most one offset per input unit. Never read uninitialized output.
                unsafe { offsets.add(written).write(base + i + 1) };
                written += 1;
            }
            _ => {}
        }
    }
    written
}

#[cfg(test)]
mod tests {
    use super::*;

    fn check(input: &[u16], base: usize, expected: &[usize]) {
        let mut out = vec![usize::MAX; input.len() + 1];
        let n = unsafe { mp_line_breaks(input.as_ptr(), input.len(), base, out.as_mut_ptr()) };
        assert_eq!(&out[..n], expected);
        assert!(out[n..].iter().all(|&v| v == usize::MAX));
    }

    #[test]
    fn mixed_endings_and_supplementary_characters() {
        let units: Vec<_> = "一😀\r\n\r\n\u{85}\u{2028}\u{2029}\r"
            .encode_utf16()
            .collect();
        check(&units, 10, &[15, 17, 18, 19, 20, 21]);
        check(&[0, 11, 12, 0xd800, 0x0a, 0xdc00], 0, &[5]);
    }

    #[test]
    fn empty_dense_and_invalid_inputs() {
        check(&[], 0, &[]);
        check(&[13, 13, 133, 10], 0, &[1, 2, 3, 4]);
        check(&[10], usize::MAX, &[]);
        let mut out = 42;
        unsafe {
            assert_eq!(mp_line_breaks(std::ptr::null(), 1, 0, &mut out), 0);
            assert_eq!(mp_line_breaks(&10, 1, 0, std::ptr::null_mut()), 0);
        }
        assert_eq!(out, 42);
    }
}
