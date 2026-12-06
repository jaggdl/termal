class LlmConfig
  DEFAULT_MODEL = "google/gemini-3.8-flash"

  # Curated models shown by default in the global settings picker. Every other
  # vision model stays hidden behind the "show all models" toggle.
  RECOMMENDED_MODELS = %w[
    google/gemini-3.8-flash
    deepseek/deepseek-v4.1-flash-1017
    openai/gpt-5.4-mini
    openai/gpt-6-luna
  ].freeze

  PROVIDER_LABELS = {
    "openai" => "OpenAI",
    "anthropic" => "Anthropic",
    "gemini" => "Gemini",
    "cohere" => "Cohere",
    "deepseek" => "DeepSeek",
    "hetzner" => "Hetzner",
    "mistral" => "Mistral",
    "ollama_cloud" => "Ollama Cloud",
    "openrouter" => "OpenRouter",
    "perplexity" => "Perplexity",
    "xai" => "xAI"
  }.freeze

  class << self
    def vision_models
      @vision_models ||= RubyLLM.models.chat_models.to_a.select { |model| model.supports?(:vision) }
    end

    def api_key_providers
      vision_models.map(&:provider).uniq.select do |provider|
        provider_class = RubyLLM::Provider.providers[provider.to_sym]
        provider_class&.configuration_requirements == [ :"#{provider}_api_key" ]
      end
    end

    def configurable_models
      vision_models.select { |model| api_key_providers.include?(model.provider) }
    end

    def available_models
      configurable_models.map(&:id)
    end

    def recommended?(model_id)
      RECOMMENDED_MODELS.include?(model_id)
    end

    def models_for_select
      # A model id can be listed under several providers in the registry (e.g.
      # "google/gemini-3.8-flash" under both openrouter and perplexity). If it
      # appears twice, `grouped_options_for_select` marks both options selected
      # and the browser cannot restore the saved value. Keep the first provider,
      # matching `provider_for`.
      configurable_models.uniq(&:id).group_by(&:provider).sort_by(&:first).map do |provider, models|
        [ provider_label(provider),
          models.map { |model| [ model.id, model.id, { data: { provider: provider, recommended: recommended?(model.id) } } ] },
          { data: { provider: provider } } ]
      end
    end

    def providers_for_select
      api_key_providers.map { |provider| [ provider_label(provider), provider ] }
    end

    def provider_for(model)
      configurable_models.find { |m| m.id == model }&.provider
    end

    def provider_label(provider)
      PROVIDER_LABELS.fetch(provider.to_s, provider.to_s.titleize)
    end

    def meal_analysis_model
      GlobalSetting.get(:meal_analysis_model).presence || DEFAULT_MODEL
    end

    def provider_api_key(provider)
      GlobalSetting.get("#{provider}_api_key")
    end

    def api_key_for(model)
      provider = provider_for(model)
      return nil unless provider

      provider_api_key(provider)
    end

    def api_key_set_for?(model)
      api_key_for(model).present?
    end

    def current_meal_analysis_api_key
      api_key_for(meal_analysis_model)
    end

    def current_meal_analysis_api_key_set?
      current_meal_analysis_api_key.present?
    end
  end
end
