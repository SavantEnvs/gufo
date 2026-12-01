/* gufo_multipart_parse (Rust src/core/http): multipart/form-data bodies of the audio and image upload
   endpoints. Input: the Content-Type value, a newline, then the body. */
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#include "gufo/http.h"

static int on_field(void* ctx, const GufoMultipartField* f) {
  (void)ctx;
  volatile uint8_t x = 0;
  if (f->name.len) x ^= f->name.data[f->name.len - 1];
  if (f->content.len) x ^= f->content.data[f->content.len - 1];
  return 0;
}
static void on_error(void* ctx, const uint8_t* d, size_t n) { (void)ctx; (void)d; (void)n; }

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  const uint8_t* nl = memchr(data, '\n', size);
  if (!nl) return -1;
  size_t ct_len = (size_t)(nl - data);
  (void)gufo_multipart_parse(data, ct_len, nl + 1, size - ct_len - 1, 64, (ct_len & 1), on_field,
                             on_error, NULL);
  return 0;
}
