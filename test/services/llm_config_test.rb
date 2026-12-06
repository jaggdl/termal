require "test_helper"
require "minitest/mock"

class LlmConfigTest < ActiveSupport::TestCase
  test "recommended? matches the curated list" do
    assert LlmConfig.recommended?("google/gemini-3.8-flash")
    assert LlmConfig.recommended?("openai/gpt-6-luna")
    refute LlmConfig.recommended?("o4-mini")
    refute LlmConfig.recommended?("openai/gpt-4o")
  end

  test "default model is the recommended gemini model" do
    assert_equal "google/gemini-3.8-flash", LlmConfig::DEFAULT_MODEL
    assert LlmConfig.recommended?(LlmConfig::DEFAULT_MODEL)
  end

  test "models_for_select tags each option with provider and recommended flag" do
    recommended = Struct.new(:id, :provider).new("google/gemini-3.8-flash", "openrouter")
    other = Struct.new(:id, :provider).new("openai/gpt-4o", "openai")

    LlmConfig.stub(:configurable_models, [ recommended, other ]) do
      options = LlmConfig.models_for_select.flat_map { |_label, opts, _group_html| opts }
      by_id = options.to_h { |text, _value, html| [ text, html[:data] ] }

      assert_equal({ provider: "openrouter", recommended: true }, by_id["google/gemini-3.8-flash"])
      assert_equal({ provider: "openai", recommended: false }, by_id["openai/gpt-4o"])
    end
  end
end
