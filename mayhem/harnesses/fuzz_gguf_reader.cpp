// gufo::core::GgufReader::OpenMemory (src/core/gguf_reader.cpp + the Rust GGUF header parser): model
// files (.gguf) the server loads. Opens the bytes, then walks metadata and tensor descriptors.
#include <cstddef>
#include <cstdint>
#include <string>

#include "src/core/gguf_reader.hpp"

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  std::string error;
  auto reader = gufo::core::GgufReader::OpenMemory(data, size, &error);
  if (!reader) return 0;
  (void)reader->GetMetadataString("general.architecture");
  (void)reader->GetMetadataUint32("general.alignment");
  (void)reader->GetMetadataUint64("general.file_type");
  (void)reader->GetMetadataFloat32("general.rope_scale");
  (void)reader->GetMetadataBool("general.bool");
  try {
    (void)reader->GetMetadataStringArray("tokenizer.ggml.tokens");
  } catch (...) {
  }
  for (const auto& tensor : reader->GetTensors()) (void)reader->FindTensor(tensor.name);
  return 0;
}
