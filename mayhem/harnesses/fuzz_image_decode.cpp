// gufo::core::DecodeImage / DecodeImageRgba (src/core/image.cpp, png.cpp, the Rust PNG and JPEG
// decoders, libwebp): images clients send base64-encoded in chat and image requests.
#include <cstddef>
#include <cstdint>
#include <exception>
#include <span>

#include "src/core/image.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  const std::span<const uint8_t> bytes(data, size);
  try {
    (void)gufo::core::DecodeImage(bytes);
  } catch (const std::exception&) {
  }
  try {
    (void)gufo::core::DecodeImageRgba(bytes);
  } catch (const std::exception&) {
  }
  return 0;
}
