#pragma once
#include <stddef.h>
#include <stdint.h>

// Input and output are borrowed for the call. Both buffers have length elements.
// The caller keeps CRLF together. Returns the number of UTF-16 offsets written.
size_t mp_line_breaks(const uint16_t *text, size_t length, size_t base, size_t *offsets);
