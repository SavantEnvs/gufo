// gufo::safetensors::Parse (src/core/safetensors.cpp + the Rust header reader): model and LoRA
// weight files.
#include <cstddef>
#include <cstdint>
#include <exception>
#include <span>

#include "src/core/safetensors.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  const std::span<const std::byte> file(reinterpret_cast<const std::byte*>(data), size);
  try {
    (void)gufo::safetensors::Parse(file);
  } catch (const std::exception&) {
  }
  return 0;
}
