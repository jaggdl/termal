module NutritionEval
  # Accumulates per-nutrient absolute and percentage errors and derives MAE / MAPE.
  class Metrics
    NUTRIENTS = %i[calories fats proteins carbs].freeze

    def initialize
      @absolute = Hash.new { |hash, key| hash[key] = [] }
      @percentage = Hash.new { |hash, key| hash[key] = [] }
    end

    def add(nutrient, pred:, gt:)
      pred = pred.to_f
      gt = gt.to_f
      @absolute[nutrient] << (pred - gt).abs
      @percentage[nutrient] << ((pred - gt).abs / gt * 100) if gt.positive?
      self
    end

    def mae(nutrient)
      mean(@absolute[nutrient])
    end

    def mape(nutrient)
      mean(@percentage[nutrient])
    end

    def median_mape(nutrient)
      values = @percentage[nutrient].sort
      return nil if values.empty?

      mid = values.size / 2
      values.size.odd? ? values[mid] : (values[mid - 1] + values[mid]) / 2.0
    end

    def count(nutrient)
      @absolute[nutrient].size
    end

    private

    def mean(values)
      values.empty? ? nil : values.sum / values.size
    end
  end
end
