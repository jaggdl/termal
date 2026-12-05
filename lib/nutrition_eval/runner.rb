module NutritionEval
  # Runs every case through the production extraction core and aggregates a Report.
  class Runner
    def initialize(harness:, model: DEFAULT_MODEL, limit: nil, dataset: nil)
      @harness = harness
      @model = model
      @dataset = dataset || Dataset.new(limit:)
    end

    def run
      started_at = Time.now
      rows = @dataset.each_case.map { |test_case| run_case(test_case) }
      Report.new(rows:, model: @model, harness: harness_name, started_at:)
    end

    private

    def run_case(test_case)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      service = LlmService.new(model: @model)
      prediction = service.extract_meal(image_sources: [ test_case.image_path ], harness: @harness)
      Report::Row.new(dish_id: test_case.dish_id, truth: test_case.truth, prediction:,
                      ok: true, error: nil, cost: service.last_cost, seconds: elapsed(started))
    rescue => e
      Report::Row.new(dish_id: test_case.dish_id, truth: test_case.truth, prediction: nil,
                      ok: false, error: "#{e.class}: #{e.message}", cost: nil, seconds: elapsed(started))
    end

    def elapsed(started)
      Process.clock_gettime(Process::CLOCK_MONOTONIC) - started
    end

    def harness_name
      @harness.name.to_s.split("::").last.downcase
    end
  end
end
