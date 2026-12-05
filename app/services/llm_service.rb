class LlmService
  def initialize(model: nil)
    @model = model || LlmConfig.meal_analysis_model

    unless LlmConfig.api_key_for(@model)
      provider = LlmConfig.provider_for(@model)
      provider = LlmConfig.provider_label(provider) if provider
      raise StandardError, "#{provider || 'Provider'} API key is not set. Please set it in the global settings."
    end

    RubyLLM.configure do |config|
      config.max_retries = 0
      LlmConfig.api_key_providers.each do |provider|
        config.send("#{provider}_api_key=", LlmConfig.provider_api_key(provider))
      end
    end
  end

  def embedding(input)
    response = RubyLLM.embed(input)

    response.vector
  end

  def analyze_meal(meal)
    instruction_text = "Analyze this meal image and provide brief information including nutritional content, meal name, and a very concise description of the meal (max 15 words). Only include the most essential information about the primary ingredients."

    chat.with_schema(Schema::Meal)
    chat.add_message role: :user, content: instruction_text

    user_message = meal.prompt || "Analyze this meal:"

    response = chat.ask(user_message, with: meal.image_paths)

    response.parsed
  end

  private

  def chat
    @chat ||= RubyLLM.chat(model: @model)
  end
end
