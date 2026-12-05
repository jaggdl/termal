require "test_helper"

class NutritionEval::MetricsTest < ActiveSupport::TestCase
  test "mae averages absolute error" do
    metrics = NutritionEval::Metrics.new
    metrics.add(:calories, pred: 100, gt: 80)
    metrics.add(:calories, pred: 60, gt: 60)

    assert_in_delta 10.0, metrics.mae(:calories)
    assert_equal 2, metrics.count(:calories)
  end

  test "mape averages percentage error and skips zero ground truth" do
    metrics = NutritionEval::Metrics.new
    metrics.add(:fats, pred: 100, gt: 80) # 25%
    metrics.add(:fats, pred: 60, gt: 60)  # 0%
    metrics.add(:fats, pred: 5, gt: 0)    # skipped

    assert_in_delta 12.5, metrics.mape(:fats)
    assert_in_delta 12.5, metrics.median_mape(:fats)
    assert_equal 3, metrics.count(:fats)
  end

  test "returns nil for a nutrient with no samples" do
    assert_nil NutritionEval::Metrics.new.mae(:carbs)
  end
end
