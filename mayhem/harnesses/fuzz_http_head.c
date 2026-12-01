/* gufo_http_parse_head (Rust src/core/http, the server's request-head parser), then query
   parameters and header token lists from the parsed head, as src/cli/serve/http_server.cpp does. */
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#include "gufo/http.h"

static void sink(void* ctx, const uint8_t* d, size_t n) { (void)ctx; (void)d; (void)n; }

static int field(void* ctx, const uint8_t* name, size_t name_len, const uint8_t* value,
                 size_t value_len) {
  (void)ctx; (void)name; (void)name_len;
  (void)gufo_http_has_token(value, value_len, (const uint8_t*)"upgrade", 7);
  (void)gufo_http_has_token(value, value_len, (const uint8_t*)"websocket", 9);
  return 0;
}

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  GufoHttpHead head;
  memset(&head, 0, sizeof head);
  /* Parse once in two steps (as a socket read in halves would), then whole. */
  size_t half = size / 2;
  GufoHttpParse r = gufo_http_parse_head(data, half, 0, &head, field, NULL);
  if (r == GUFO_HTTP_PARTIAL) r = gufo_http_parse_head(data, size, half, &head, field, NULL);
  if (r != GUFO_HTTP_COMPLETE) return 0;
  static const char* keys[] = {"model", "stream", "language", "voice"};
  for (size_t i = 0; i < sizeof keys / sizeof *keys; i++)
    (void)gufo_http_query_param(head.query.data, head.query.len, (const uint8_t*)keys[i],
                                strlen(keys[i]), sink, NULL);
  return 0;
}
