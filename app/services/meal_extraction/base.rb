class MealExtraction::Base
  def self.instructions
    raise NotImplementedError
  end

  def self.instruction_role = :system

  def self.schema
    raise NotImplementedError
  end

  # Given image sources (paths/attachments), returns what the chat should receive.
  def self.prepare_image_sources(sources)
    sources
  end

  def self.normalize(_parsed)
    raise NotImplementedError
  end
end
