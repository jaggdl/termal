# Regenerates the committed Nutrition5k benchmark subset.
#
#   bin/rails runner eval/nutrition5k/regenerate.rb
#
# Sources (public, no auth):
#   - dish metadata (no header): dish_id, total_calories, total_mass, total_fat, total_carb, total_protein, <per-ingredient...>
#   - the official overhead test split
#
# Outputs (committed): manifest.csv, ground_truth.csv
require "csv"
require "open-uri"

SEED = 20_261_205
SIZE = 100
METADATA_URLS = [
  "https://storage.googleapis.com/nutrition5k_dataset/nutrition5k_dataset/metadata/dish_metadata_cafe1.csv",
  "https://storage.googleapis.com/nutrition5k_dataset/nutrition5k_dataset/metadata/dish_metadata_cafe2.csv"
].freeze
SPLIT_URL = "https://storage.googleapis.com/nutrition5k_dataset/nutrition5k_dataset/dish_ids/splits/depth_test_ids.txt"

EXPECTED_ROWS = [ 4768, 238 ].freeze
EXPECTED_TEST_IDS = 507

def fetch(url) = URI.open(url, &:read)

truth = {}
row_counts = METADATA_URLS.map do |url|
  count = 0
  fetch(url).each_line do |line|
    # Strip any BOM/CR and split; there is no header row.
    columns = line.sub(/\A\xEF\xBB\xBF/, "").strip.split(",")
    next if columns.size < 6 || !columns[0].to_s.start_with?("dish_")

    dish_id, calories, _mass, fat, carb, protein = columns
    truth[dish_id] = [ calories, fat, carb, protein ]
    count += 1
  end
  count
end

unless row_counts == EXPECTED_ROWS
  raise "metadata row counts changed: expected #{EXPECTED_ROWS.inspect}, got #{row_counts.inspect}. " \
        "The upstream Nutrition5k metadata may have changed; update this script deliberately."
end

test_ids = fetch(SPLIT_URL).split("\n").map(&:strip).reject(&:empty?)
unless test_ids.size == EXPECTED_TEST_IDS
  raise "test split changed: expected #{EXPECTED_TEST_IDS}, got #{test_ids.size}"
end

missing = test_ids.reject { |id| truth.key?(id) }
raise "test ids missing from metadata: #{missing.first(5).inspect}" if missing.any?

manifest_ids = test_ids.shuffle(random: Random.new(SEED)).first(SIZE).sort
raise "sample too small" unless manifest_ids.size == SIZE

root = Rails.root.join("eval/nutrition5k")
CSV.open(root.join("manifest.csv"), "w") do |csv|
  csv << [ "dish_id" ]
  manifest_ids.each { |id| csv << [ id ] }
end

CSV.open(root.join("ground_truth.csv"), "w") do |csv|
  csv << %w[dish_id total_calories total_fat total_carb total_protein]
  manifest_ids.each { |id| csv << [ id, *truth.fetch(id) ] }
end

puts "Wrote #{manifest_ids.size} dishes to #{root}"
