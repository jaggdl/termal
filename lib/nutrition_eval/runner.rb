module NutritionEval
  # Runs every case through the production extraction core and aggregates a Report.
  # Dishes are processed concurrently (one model request per worker).
  class Runner
    DEFAULT_WORKERS = Integer(ENV.fetch("WORKERS", 8))

    def initialize(harness:, model: DEFAULT_MODEL, limit: nil, dataset: nil, workers: nil)
      @harness = harness
      @model = model
      @dataset = dataset || Dataset.new(limit:)
      @workers = workers || DEFAULT_WORKERS
    end

    def run
      started_at = Time.now
      cases = @dataset.each_case.to_a # downloads/validates image paths before fan-out
      rows = process(cases)
      Report.new(rows:, model: @model, harness: harness_name, started_at:)
    end

    private

    def process(cases)
      return cases.map { |test_case| run_case(test_case) } if @workers <= 1 || cases.size <= 1

      results = Array.new(cases.size)
      queue = Queue.new
      cases.each_with_index { |test_case, index| queue << [ index, test_case ] }

      [ @workers, cases.size ].min.times.map do
        Thread.new do
          loop do
            job = begin
              queue.pop(true)
            rescue ThreadError
              break
            end
            index, test_case = job
            results[index] = run_case(test_case)
          end
        end
      end.each(&:join)

      results
    end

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
