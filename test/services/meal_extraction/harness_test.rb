require "test_helper"

class MealExtraction::HarnessTest < ActiveSupport::TestCase
  test "v1 is an identity baseline using the user instruction role" do
    parsed = { "calories" => 1, "fats" => 2, "proteins" => 3, "carbs" => 4 }

    assert_equal :user, MealExtraction::V1.instruction_role
    assert_equal parsed, MealExtraction::V1.normalize(parsed)
    assert_equal Schema::MealV1, MealExtraction::V1.schema
  end

  test "v2 sums per-ingredient macros into totals" do
    parsed = {
      "meal_name" => "Plate",
      "description" => "small plate",
      "ingredients" => [
        { "name" => "a", "calories" => 100, "fats" => 1.5, "proteins" => 2.0, "carbs" => 3.0 },
        { "name" => "b", "calories" => 50, "fats" => 0.5, "proteins" => 1.0, "carbs" => 2.0 }
      ]
    }

    result = MealExtraction::V2.normalize(parsed)

    assert_equal 150, result["calories"]
    assert_in_delta 2.0, result["fats"]
    assert_in_delta 3.0, result["proteins"]
    assert_in_delta 5.0, result["carbs"]
    assert_equal "Plate", result["meal_name"]
  end

  test "v2 raises InvalidResult when there are no ingredients" do
    assert_raises(MealExtraction::InvalidResult) do
      MealExtraction::V2.normalize({ "ingredients" => [] })
    end
  end

  test "resolve and current" do
    assert_equal MealExtraction::V1, MealExtraction.resolve("v1")
    assert_equal MealExtraction::V2, MealExtraction.resolve("V2")
    assert_raises(ArgumentError) { MealExtraction.resolve("nope") }
    assert_equal MealExtraction::V2, MealExtraction.current
  end
end
