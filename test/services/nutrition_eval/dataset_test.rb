require "test_helper"
require "tmpdir"

class NutritionEval::DatasetTest < ActiveSupport::TestCase
  test "yields dish id, cached image path, and truth" do
    Dir.mktmpdir do |dir|
      manifest = File.join(dir, "manifest.csv")
      ground_truth = File.join(dir, "ground_truth.csv")
      File.write(manifest, "dish_id\ndish_1\ndish_2\n")
      File.write(ground_truth,
                 "dish_id,total_calories,total_fat,total_carb,total_protein\n" \
                 "dish_1,100,1,2,3\ndish_2,200,4,5,6\n")

      dataset = dataset_for(manifest, ground_truth, cache: File.join(dir, "cache"))
      dataset.define_singleton_method(:download) { |_id, path| File.write(path, "x") }

      cases = dataset.each_case.to_a
      assert_equal %w[dish_1 dish_2], cases.map(&:dish_id)
      assert_equal 100.0, cases.first.truth[:total_calories]
      assert_equal 6.0, cases.last.truth[:total_protein]
      assert File.exist?(cases.first.image_path)
    end
  end

  test "limit returns the first n ids" do
    Dir.mktmpdir do |dir|
      manifest = File.join(dir, "manifest.csv")
      ground_truth = File.join(dir, "ground_truth.csv")
      File.write(manifest, "dish_id\ndish_1\ndish_2\ndish_3\n")
      File.write(ground_truth, "dish_id,total_calories,total_fat,total_carb,total_protein\n")

      dataset = dataset_for(manifest, ground_truth, cache: File.join(dir, "cache"), limit: 2)
      assert_equal %w[dish_1 dish_2], dataset.ids
    end
  end

  private

  def dataset_for(manifest, ground_truth, cache:, limit: nil)
    NutritionEval::Dataset.new(manifest:, ground_truth:, cache:, limit:)
  end
end
