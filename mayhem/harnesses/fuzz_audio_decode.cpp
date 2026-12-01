// gufo::core::DecodeAudio (src/core/audio.cpp, the Rust audio decoders: WAV, FLAC, MPEG, Ogg
// Vorbis/Opus via libopus, WebM): audio uploads to the transcription endpoints. The first byte
// picks the accepted formats as the serve and ASR paths do; the decoded audio is then downmixed and
// resampled to 16 kHz as transcription does.
#include <cstddef>
#include <cstdint>
#include <exception>
#include <span>

#include "src/core/audio.hpp"

using namespace gufo::core;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  if (size < 1) return -1;
  AudioLimits limits;
  limits.formats = (data[0] & 1) ? AudioFormats::kAll : AudioFormats::kPcmWav;
  limits.downmix_mono = data[0] & 2;
  limits.max_pcm_bits = (data[0] & 4) ? 32 : 16;
  limits.max_seconds = 5;
  const std::span<const std::byte> bytes(reinterpret_cast<const std::byte*>(data + 1), size - 1);
  DecodedAudio audio;
  try {
    audio = DecodeAudio(bytes, limits);
  } catch (const std::exception&) {
    return 0;
  }
  try {
    auto mono = DownmixMono(audio.samples, audio.channels);
    (void)Resample(mono, audio.sample_rate, 16000);
  } catch (const std::exception&) {
  }
  return 0;
}
