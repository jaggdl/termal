require "fileutils"

namespace :nutrition do
  desc "Run the Nutrition5k meal-extraction eval (HARNESS, LIMIT, MODEL, SEED, WORKERS, LEDGER)"
  task :eval, [ :harness, :limit, :model ] => :environment do |_task, args|
    harness_name = ENV["HARNESS"].presence || args[:harness].presence || "v2"
    limit = ENV["LIMIT"].presence || args[:limit].presence
    limit = limit ? limit.to_i : nil
    model = ENV["MODEL"].presence || args[:model].presence || NutritionEval::DEFAULT_MODEL
    workers = ENV["WORKERS"].presence&.to_i

    provider = LlmConfig.provider_for(model)
    unless provider && LlmConfig.provider_api_key(provider).present?
      abort "No API key configured for #{model} (provider: #{provider || 'unknown'}). Set it in Global Settings."
    end

    harness = MealExtraction.resolve(harness_name)
    puts "Nutrition5k eval: harness=#{harness_name} model=#{model} limit=#{limit || 'all'} workers=#{workers || NutritionEval::Runner::DEFAULT_WORKERS}"

    report = NutritionEval::Runner.new(harness:, model:, limit:, workers:).run
    puts report.to_markdown

    directory = Rails.root.join("tmp/nutrition_eval")
    FileUtils.mkdir_p(directory)
    path = directory.join("#{report.started_at.utc.strftime('%Y%m%dT%H%M%SZ')}-#{harness_name}.json")
    File.write(path, report.to_json)
    puts "\nReport: #{path}"
    puts "Cost this run: $#{format('%.6f', report.cost_total)}"

    if ENV["LEDGER"] == "1"
      ledger = NutritionEval::ROOT.join("results/ledger.md")
      FileUtils.mkdir_p(ledger.dirname)
      File.open(ledger, "a") do |file|
        file.puts format("| %s | %s | %s | $%.4f | %.1f%% | %d |",
                         report.started_at.utc.iso8601, harness_name, limit || "all",
                         report.cost_total, report.metrics.mape(:calories) || 0, report.failures.size)
      end
    end
  end
end
