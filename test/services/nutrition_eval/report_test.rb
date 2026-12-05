require "test_helper"

class NutritionEval::ReportTest < ActiveSupport::TestCase
  test "aggregates metrics, failures, and cost" do
    rows = [
      row(dish_id: "a", ok: true,
          truth: { total_calories: 100.0, total_fat: 2.0, total_carb: 10.0, total_protein: 5.0 },
          prediction: { "calories" => 120, "fats" => 2, "proteins" => 5, "carbs" => 10 },
          cost: 0.01, seconds: 1.0),
      row(dish_id: "b", ok: false, truth: { total_calories: 50.0 }, prediction: nil,
          cost: nil, seconds: 0.5, error: "boom")
    ]
    report = NutritionEval::Report.new(rows:, model: "m", harness: "v2", started_at: Time.now)

    assert_equal 1, report.failures.size
    assert_equal 1, report.successful.size
    assert_in_delta 20.0, report.metrics.mae(:calories)
    assert_in_delta 0.01, report.cost_total
    assert_includes report.to_markdown, "calories"
    assert_includes report.to_json, "\"calories\""
  end

  private

  def row(**kwargs)
    NutritionEval::Report::Row.new(**{ error: nil }.merge(kwargs))
  end
end
