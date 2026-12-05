require "image_processing/vips"

class MealExtraction::V2 < MealExtraction::Base
  INSTRUCTIONS = <<~PROMPT.squish
    You are a nutrition estimation assistant. Identify every distinct visible food
    component in the meal photo and list one entry per ingredient. For each ingredient,
    estimate the portion mass in grams using the plate, bowl, utensils, and other objects
    for scale, then apply conservative USDA-style nutrition values. Do not invent
    ingredients that are not visible, and do not overestimate portion sizes. Also give the
    meal a short name and a description of at most 15 words.
  PROMPT

  def self.instructions = INSTRUCTIONS
  def self.instruction_role = :system
  def self.schema = Schema::Meal

  # Normalize each local image to a bounded PNG before it is sent.
  def self.prepare_image_sources(sources)
    Array(sources).filter_map do |source|
      next if source.blank?

      ImageProcessing::Vips
        .source(source.to_s)
        .resize_to_limit(1000, 1000)
        .convert("png")
        .call
    end
  end

  # Sum the per-ingredient macros into the meal totals the app persists.
  def self.normalize(parsed)
    data = parsed.transform_keys(&:to_s)
    ingredients = Array(data["ingredients"])
    raise MealExtraction::InvalidResult, "model returned no ingredients" if ingredients.empty?

    totals = ingredients.reduce({ calories: 0.0, fats: 0.0, proteins: 0.0, carbs: 0.0 }) do |acc, ingredient|
      row = ingredient.transform_keys(&:to_s)
      acc[:calories] += row["calories"].to_f
      acc[:fats] += row["fats"].to_f
      acc[:proteins] += row["proteins"].to_f
      acc[:carbs] += row["carbs"].to_f
      acc
    end

    {
      "meal_name" => data["meal_name"],
      "description" => data["description"],
      "calories" => totals[:calories].round,
      "fats" => totals[:fats].round(1),
      "proteins" => totals[:proteins].round(1),
      "carbs" => totals[:carbs].round(1)
    }
  end
end
