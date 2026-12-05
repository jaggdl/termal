module MealExtraction
  # Raised when a model result cannot be turned into a valid meal.
  class InvalidResult < StandardError; end

  HARNESSES = {
    "v1" => "MealExtraction::V1",
    "v2" => "MealExtraction::V2"
  }.freeze

  # The shipping harness. Flip this (e.g. back to V1) to honor the eval's
  # acceptance fallback without touching callers.
  def self.current
    V2
  end

  def self.resolve(name)
    class_name = HARNESSES[name.to_s.downcase]
    raise ArgumentError, "Unknown harness: #{name.inspect}" unless class_name

    class_name.constantize
  end
end
