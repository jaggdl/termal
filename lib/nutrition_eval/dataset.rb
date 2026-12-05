require "csv"
require "open-uri"
require "fileutils"

module NutritionEval
  # Loads the committed manifest + ground truth and resolves a local image path
  # per dish, downloading and caching the public overhead RGB image on demand.
  class Dataset
    Case = Struct.new(:dish_id, :image_path, :truth, keyword_init: true)

    def initialize(manifest: ROOT.join("manifest.csv"),
                   ground_truth: ROOT.join("ground_truth.csv"),
                   cache: CACHE, limit: nil,
                   imagery_base_url: IMAGERY_BASE_URL)
      @manifest = manifest
      @ground_truth = ground_truth
      @cache = Pathname.new(cache.to_s)
      @limit = limit
      @imagery_base_url = imagery_base_url
    end

    def each_case
      return enum_for(:each_case) unless block_given?

      truth = load_truth
      ids.each do |dish_id|
        yield Case.new(dish_id:, image_path: image_path(dish_id), truth: truth.fetch(dish_id))
      end
    end

    def ids
      all = CSV.read(@manifest, headers: true).map { |row| row["dish_id"] }
      @limit ? all.first(@limit) : all
    end

    def image_path(dish_id)
      FileUtils.mkdir_p(@cache)
      path = @cache.join("#{dish_id}.png")
      download(dish_id, path) unless File.exist?(path)
      path.to_s
    end

    private

    def download(dish_id, path)
      URI.open("#{@imagery_base_url}/#{dish_id}/rgb.png") do |remote|
        File.binwrite(path, remote.read)
      end
    end

    def load_truth
      CSV.read(@ground_truth, headers: true).to_h do |row|
        [ row["dish_id"], {
          total_calories: row["total_calories"].to_f,
          total_fat: row["total_fat"].to_f,
          total_carb: row["total_carb"].to_f,
          total_protein: row["total_protein"].to_f
        } ]
      end
    end
  end
end
