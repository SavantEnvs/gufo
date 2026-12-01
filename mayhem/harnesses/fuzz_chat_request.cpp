// gufo::server::DecodeChatRequest (src/cli/serve/chat_request.cpp + the Rust chat_request decoder):
// OpenAI chat, Responses and Anthropic Messages request bodies, the server's main untrusted input.
// The first byte picks the API and require_model; the rest is the body. The hooks stand in for the
// backend as tests/cli/chat_request_test.cpp does, with compile_schema calling the real
// JsonConstraint compiler as ChatEnvironment does.
#include <cstddef>
#include <cstdint>
#include <exception>
#include <new>
#include <optional>
#include <string_view>
#include <vector>

#include "src/cli/serve/chat_request.hpp"
#include "src/core/json.hpp"
#include "src/core/json_constraint.hpp"

using namespace gufo;
using gufo::server::ChatApi;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  if (size < 1) return -1;
  const uint8_t sel = data[0];
  const std::string_view body(reinterpret_cast<const char*>(data + 1), size - 1);
  server::ChatDecodeEnvironment env;
  env.model_id = "m";
  env.accepts_images = sel & 4;
  env.sampling_defaults.max_tokens = 64;
  env.serves_model = [](std::string_view name) { return name == "m" || name == "alias"; };
  env.read_image = [](std::string_view url, core::ImageReadBudget& budget) {
    if (!budget.accepts_images) throw std::invalid_argument("model does not support image input");
    return std::vector<std::uint8_t>(url.begin(), url.end());
  };
  env.compile_schema = [](const json::Value& schema) {
    (void)sampling::JsonConstraint::Compile(schema, true);
  };
  server::DecodedChatRequest out;
  try {
    (void)server::DecodeChatRequest(static_cast<ChatApi>((sel & 3) % 3), body, env, sel & 8, &out);
  } catch (const std::exception&) {
  }
  return 0;
}
