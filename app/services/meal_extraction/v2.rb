require "image_processing/vips"

# Improved harness: system-role instructions with explicit portion/scale
# anchoring, a per-ingredient schema, bounded-PNG image prep, and macro totals
# summed from the ingredients. Wins the Nutrition5k eval.
class MealExtraction::V2 < MealExtraction::Base
  INSTRUCTIONS = <<~PROMPT.squish
    You are a nutrition estimation assistant. The user's message may state a specific
    quantity or portion (for example "one taco", "a single slice", or "200 g"). Honor
    that quantity above all else: estimate only the amount described, even when more
    food is visible in the photo. Only estimate the entire visible plate when the
    message explicitly asks for all of it or gives no quantity or portion.

    Identify every distinct food component in the amount described and list one entry
    per ingredient.

    Overhead photos have no built-in scale reference, so anchor portions deliberately
    before estimating any nutrient values:
    - First reason about total visible food mass, then split it across the ingredients.
    - Use physical references: a standard dinner plate is ~25 cm across, a side/salad
      plate ~20 cm, a bowl ~15 cm, and a fork or spoon is ~18-20 cm long. Compare each
      pile's diameter and height to these to bound its volume.
    - Apply conservative standard portion anchors: a palm-sized serving of cooked
      meat/fish is ~85-115 g, a cupped-hand serving of grains/starches is ~120-150 g,
      a closed-fist serving of vegetables is ~75-100 g, a thumb-sized amount of
      fats/oils/spreads is ~10-15 g, and a scant cup of a cooked side is ~150-180 g.
    - When a food is piled high or spread thin, adjust mass by the observed height or
      thinness rather than assuming a full standard serving.

    Estimate each portion in grams using these anchors, then apply conservative
    USDA-style nutrition values. Do not invent ingredients that are not visible, and do
    not overestimate portion sizes. Also give the meal a short name and a description of
    at most 15 words.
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
