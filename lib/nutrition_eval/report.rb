module NutritionEval
  # Immutable aggregate result of one eval run.
  class Report
    Row = Struct.new(:dish_id, :truth, :prediction, :ok, :error, :cost, :seconds, keyword_init: true)

    # Prediction key -> ground-truth column.
    COLUMN = { calories: :total_calories, fats: :total_fat,
               proteins: :total_protein, carbs: :total_carb }.freeze

    attr_reader :rows, :model, :harness, :started_at

    def initialize(rows:, model:, harness:, started_at:)
      @rows = rows
      @model = model
      @harness = harness
      @started_at = started_at
    end

    def successful = rows.select(&:ok)
    def failures = rows.reject(&:ok)

    def metrics
      @metrics ||= begin
        accumulator = Metrics.new
        successful.each do |row|
          Metrics::NUTRIENTS.each do |nutrient|
            pred = prediction_value(row.prediction, nutrient)
            gt = row.truth[COLUMN[nutrient]]
            accumulator.add(nutrient, pred:, gt:) unless pred.nil? || gt.nil?
          end
        end
        accumulator
      end
    end

    def cost_total = rows.sum { |row| row.cost.to_f }

    def mean_seconds
      return nil if successful.empty?

      successful.sum { |row| row.seconds.to_f } / successful.size
    end

    def to_h
      {
        model: model, harness: harness, started_at: started_at.utc.iso8601,
        cases: rows.size, failures: failures.size,
        cost_total: cost_total, mean_seconds: mean_seconds,
        nutrients: Metrics::NUTRIENTS.to_h do |nutrient|
          [ nutrient, { mae: metrics.mae(nutrient), mape: metrics.mape(nutrient),
                        median_mape: metrics.median_mape(nutrient), n: metrics.count(nutrient) } ]
        end,
        rows: rows.map do |row|
          { dish_id: row.dish_id, ok: row.ok, error: row.error,
            truth: row.truth, prediction: row.prediction, cost: row.cost, seconds: row.seconds }
        end
      }
    end

    def to_json(*_args)
      JSON.pretty_generate(to_h)
    end

    def to_markdown
      lines = []
      lines << "# Nutrition5k eval — harness=#{harness} model=#{model}"
      lines << ""
      lines << "cases=#{rows.size} failures=#{failures.size} " \
               "cost=$#{format('%.4f', cost_total)} " \
               "mean_latency=#{mean_seconds ? format('%.2f', mean_seconds) : 'n/a'}s"
      lines << ""
      lines << "| nutrient | MAE | MAPE | median MAPE | n |"
      lines << "|---|---|---|---|---|"
      Metrics::NUTRIENTS.each do |nutrient|
        lines << format("| %s | %s | %s | %s | %d |", nutrient,
                        decimal(metrics.mae(nutrient)), percent(metrics.mape(nutrient)),
                        percent(metrics.median_mape(nutrient)), metrics.count(nutrient))
      end
      lines.join("\n")
    end

    private

    def prediction_value(prediction, nutrient)
      return nil if prediction.nil?

      prediction[nutrient.to_s] || prediction[nutrient.to_sym]
    end

    def decimal(value) = value.nil? ? "n/a" : format("%.2f", value)
    def percent(value) = value.nil? ? "n/a" : format("%.1f%%", value)
  end
end
