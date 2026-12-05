module MealExtraction
  # Raised when a model result cannot be turned into a valid meal.
  class InvalidResult < StandardError; end

  HARNESSES = {
    "v2" => "MealExtraction::V2"
  }.freeze

  # The shipping meal-extraction harness.
  def self.current
    V2
  end

  def self.resolve(name)
    key = name.to_s.downcase
    class_name = HARNESSES[key] || "MealExtraction::#{key.upcase}"
    class_name.constantize
  rescue NameError
    raise ArgumentError, "Unknown harness: #{name.inspect}"
  end
end
