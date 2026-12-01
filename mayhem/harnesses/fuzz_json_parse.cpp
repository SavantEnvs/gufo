// gufo::json::parse (src/core/json.cpp over the Rust JSON parser): the parser under every HTTP
// request body. A parsed value must dump and re-parse to the same text.
#include <cstddef>
#include <cstdint>
#include <cstdlib>
#include <exception>
#include <string>
#include <string_view>

#include "src/core/json.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  const std::string_view text(reinterpret_cast<const char*>(data), size);
  gufo::json::Value value;
  try {
    value = gufo::json::parse(text);
  } catch (const std::exception&) {
    return 0;
  }
  const std::string once = value.dump(gufo::json::Value::Numbers::kAsParsed);
  const std::string twice =
      gufo::json::parse(once).dump(gufo::json::Value::Numbers::kAsParsed);
  if (once != twice) abort();  // dump() output must re-parse to itself
  (void)value.dump();
  return 0;
}
