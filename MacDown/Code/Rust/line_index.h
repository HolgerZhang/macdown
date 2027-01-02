#pragma once
#include <stddef.h>
#include <stdint.h>

// Input and output are borrowed for the call. Both buffers have length elements.
// The caller keeps CRLF together. Returns the number of UTF-16 offsets written.
size_t mp_line_breaks(const uint16_t *text, size_t length, size_t base, size_t *offsets);

// Borrow the renderer's UTF-8 input. The callback receives a UTF-16 location
// and the heading level, or zero for a standalone image.
#include <stdbool.h>
void mp_markdown_references(const uint8_t *data, size_t length, bool fenced,
                            void *context, void (*emit)(void *, size_t, uint8_t));
