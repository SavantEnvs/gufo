/* gufo_ws_reader_next (Rust src/core/websocket): RFC 6455 frames a client sends on the realtime
   audio/voice WebSockets: masking, fragmentation, control frames. Reads events until end/close/error,
   as src/cli/serve/websocket.cpp's loop does. */
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#include "gufo/websocket.h"

struct Source { const uint8_t* data; size_t size, pos; };

static int read_fn(void* ctx, uint8_t* out, size_t len) {
  struct Source* s = (struct Source*)ctx;
  if (s->size - s->pos < len) return 0;
  memcpy(out, s->data + s->pos, len);
  s->pos += len;
  return 1;
}

int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  GufoWsReader* reader = gufo_ws_reader_new(1 << 16);
  if (!reader) return 0;
  struct Source src = {data, size, 0};
  for (int i = 0; i < 4096; i++) {
    GufoWsEvent ev;
    memset(&ev, 0, sizeof ev);
    gufo_ws_reader_next(reader, read_fn, &src, &ev);
    if (ev.kind != GUFO_WS_MESSAGE && ev.kind != GUFO_WS_PING) break;
  }
  gufo_ws_reader_free(reader);
  return 0;
}
