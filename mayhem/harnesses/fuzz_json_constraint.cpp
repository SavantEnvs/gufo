// gufo::JsonConstraint (src/core/json_constraint.cpp, json_schema_lexeme.cpp, json_schema_regex.cpp):
// compiles the JSON schemas requests carry in response_format and tool definitions, then runs the
// compiled grammar over text. Input: <flags byte><schema JSON>\0<text to advance>.
#include <cstddef>
#include <cstdint>
#include <cstring>
#include <exception>
#include <memory>
#include <string_view>

#include "src/core/json.hpp"
#include "src/core/json_constraint.hpp"

using gufo::sampling::JsonConstraint;

extern "C" int LLVMFuzzerTestOneInput(const uint8_t* data, size_t size) {
  if (size < 1) return -1;
  const uint8_t flags = data[0];
  std::string_view rest(reinterpret_cast<const char*>(data + 1), size - 1);
  std::string_view schema_text = rest, text;
  if (const auto nul = rest.find('\0'); nul != std::string_view::npos) {
    schema_text = rest.substr(0, nul);
    text = rest.substr(nul + 1);
  }
  gufo::json::Value schema;
  try {
    schema = gufo::json::parse(schema_text);
  } catch (const std::exception&) {
    return 0;
  }
  const bool strict = flags & 1;
  std::shared_ptr<const JsonConstraint> grammar;
  try {
    switch ((flags >> 1) & 3) {
      case 0: grammar = JsonConstraint::Compile(schema, strict, flags & 8); break;
      case 1: {
        const auto format = static_cast<JsonConstraint::ToolFormat>(((flags >> 4) & 3) % 3);
        auto args = JsonConstraint::ToolParameters(schema, strict, format);
        grammar = JsonConstraint::WithTools(JsonConstraint::Object(), {{"tool", args}},
                                            flags & 64, flags & 128, format);
        break;
      }
      case 2: grammar = JsonConstraint::WithReasoning(JsonConstraint::Compile(schema, strict)); break;
      default:
        grammar = JsonConstraint::ToolParameters(
            schema, strict, static_cast<JsonConstraint::ToolFormat>(((flags >> 4) & 3) % 3));
        break;
    }
  } catch (const std::exception&) {
    return 0;
  }
  if (!grammar) return 0;
  try {
    auto state = grammar->Start();
    for (unsigned char c : text) {
      state = grammar->Advance(state, c);
      if (state.empty()) break;
    }
    (void)grammar->Complete(state);
  } catch (const std::exception&) {
  }
  return 0;
}
