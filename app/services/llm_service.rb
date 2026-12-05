class LlmService
  # Serializes global RubyLLM configuration so concurrent extraction workers
  # (see NutritionEval::Runner) do not race on the shared config object.
  CONFIG_MUTEX = Mutex.new

  def initialize(model: nil)
    @model = model || LlmConfig.meal_analysis_model

    unless LlmConfig.api_key_for(@model)
      provider = LlmConfig.provider_for(@model)
      provider = LlmConfig.provider_label(provider) if provider
      raise StandardError, "#{provider || 'Provider'} API key is not set. Please set it in the global settings."
    end

    CONFIG_MUTEX.synchronize do
      RubyLLM.configure do |config|
        config.max_retries = 0
        LlmConfig.api_key_providers.each do |provider|
          config.send("#{provider}_api_key=", LlmConfig.provider_api_key(provider))
        end
      end
    end
  end

  def embedding(input)
    response = RubyLLM.embed(input)

    response.vector
  end

  attr_reader :last_cost, :last_tokens, :last_model_id

  def extract_meal(image_sources:, prompt: nil, harness: MealExtraction.current)
    chat = RubyLLM.chat(model: @model)
    chat.with_schema(harness.schema)

    if harness.instruction_role == :system
      chat.with_instructions(harness.instructions)
    else
      chat.add_message role: :user, content: harness.instructions
    end

    harness.configure_chat(chat)

    user_message = prompt.presence || "Analyze this meal:"
    response = chat.ask(user_message, with: harness.prepare_image_sources(image_sources))

    # chat.cost totals every tool round; response.cost covers only the final
    # message. Prefer the chat total so tool-using harnesses report full spend.
    @last_cost = chat.cost&.total || response.cost&.total
    @last_tokens = response.tokens
    @last_model_id = response.model_id

    harness.normalize(response.parsed)
  end

  def analyze_meal(meal)
    extract_meal(image_sources: meal.image_paths, prompt: meal.prompt)
  end
end
