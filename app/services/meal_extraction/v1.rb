# Frozen baseline: the exact behavior before the harness refactor. The eval uses
# it to reproduce the before/after comparison, so keep it byte-for-byte.
class MealExtraction::V1 < MealExtraction::Base
  INSTRUCTIONS = "Analyze this meal image and provide brief information including nutritional content, meal name, and a very concise description of the meal (max 15 words). Only include the most essential information about the primary ingredients."

  def self.instructions = INSTRUCTIONS
  def self.instruction_role = :user
  def self.schema = Schema::MealV1

  def self.normalize(parsed) = parsed
end
