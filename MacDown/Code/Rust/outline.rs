// Work on the same UTF-8 snapshot as Hoedown. The preview owns the displayed
// labels (including inline formatting). Only source locations cross the ABI.
use core::{ffi::c_void, slice};

type Emit = extern "C" fn(*mut c_void, usize, u8);

/// # Safety
/// The input is a borrowed UTF-8 buffer valid for length bytes. The callback
/// must accept context for the duration of this call and must not unwind.
/// A zero level denotes a standalone image used for synchronized scrolling.
#[no_mangle]
pub unsafe extern "C" fn mp_markdown_references(
    data: *const u8,
    length: usize,
    fenced: bool,
    context: *mut c_void,
    emit: Emit,
) {
    if data.is_null() || length == 0 {
        return;
    }
    let bytes = unsafe { slice::from_raw_parts(data, length) };
    scan(bytes, fenced, |offset, level| emit(context, offset, level));
}

fn fence(line: &[u8]) -> Option<(&[u8], &[u8])> {
    let spaces = line.iter().take_while(|&&c| c == b' ').count();
    if spaces > 3 {
        return None;
    }
    let rest = line.get(spaces..)?;
    let &marker = rest.first()?;
    if !matches!(marker, b'~' | b'`') {
        return None;
    }
    let width = rest.iter().take_while(|&&c| c == marker).count();
    if width < 3 {
        return None;
    }
    line.split_at_checked(spaces + width)
}

fn image(line: &[u8]) -> bool {
    let Some(alt) = line.strip_prefix(b"![") else {
        return false;
    };
    let Some(end) = alt.iter().position(|&c| c == b']') else {
        return false;
    };
    matches!(alt.get(end..), Some([b']', b'(', _, .., b')']))
}

fn scan(bytes: &[u8], fenced: bool, mut emit: impl FnMut(usize, u8)) {
    let mut active = None;
    let mut prior = None;
    let mut offset = 0;
    let mut cr = false;
    for raw in bytes.split_inclusive(|&c| c == b'\r' || c == b'\n') {
        let start = offset;
        // One UTF-16 unit per leading byte, plus one for supplementary scalars.
        offset += raw
            .iter()
            .map(|&c| match c {
                0x80..=0xbf => 0usize,
                0xf0..=0xff => 2,
                _ => 1,
            })
            .sum::<usize>();
        let paired = cr && raw == b"\n";
        cr = raw.ends_with(b"\r");
        if paired {
            continue;
        }
        let line = raw.trim_ascii_end();
        let previous = prior.take();
        if fenced {
            if let Some((marker, tail)) = fence(line) {
                if let Some(open) = active {
                    if open == marker && tail.is_empty() {
                        active = None;
                    }
                } else if !tail.windows(3).any(|s| marker.ends_with(s)) {
                    active = Some(marker);
                }
                continue;
            }
            if active.is_some() {
                continue;
            }
        }
        match line.first() {
            None => {}
            Some(b'#') => {
                let level = line.iter().take_while(|&&c| c == b'#').count();
                if level <= 6 && line.iter().any(|c| !matches!(c, b'#' | b' ' | b'\t')) {
                    emit(start, level as u8);
                }
            }
            Some(b'-' | b'=') if line.iter().all(|c| Some(c) == line.first()) => {
                if let Some(position) = previous {
                    emit(position, if line.starts_with(b"=") { 1 } else { 2 });
                }
            }
            _ => {
                if image(line) {
                    emit(start, 0);
                }
                prior = Some(start);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn positions(text: &str, fenced: bool) -> Vec<(usize, u8)> {
        let mut found = Vec::new();
        scan(text.as_bytes(), fenced, |i, level| found.push((i, level)));
        found
    }
    #[test]
    fn counts_utf16_and_ignores_fenced_content() {
        let text = "😀中\r\n===\r\n~~~sh\n# hidden\n~~~\n## visible\rLast\n---";
        assert_eq!(positions(text, true), [(0, 1), (29, 2), (40, 2)]);
        assert_eq!(positions(text, false).len(), 4);
    }
    #[test]
    fn distinguishes_images_rules_and_escaped_headings() {
        let text = "----\n\n![x](url)\n\n\\# ignored\n\n---\n###### 見出し\n";
        assert_eq!(positions(text, true), [(6, 0), (33, 6)]);
        assert!(positions("  ~~~\n~~~\n# hidden\n  ~~~\n\n---", true).is_empty());
        assert!(positions("", true).is_empty());
    }
}
