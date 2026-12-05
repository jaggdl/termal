module NutritionEval
  # Model pinned for reproducible evals, independent of the DB-backed GlobalSetting.
  DEFAULT_MODEL = "deepseek/deepseek-v4.1-flash-1017"

  # Fixed seed and sample size for the curated benchmark subset.
  SUBSET_SEED = 20_261_205
  SUBSET_SIZE = 100

  ROOT = Rails.root.join("eval/nutrition5k")
  CACHE = Rails.root.join("tmp/nutrition5k")

  # Public Nutrition5k objects (no auth).
  IMAGERY_BASE_URL = "https://storage.googleapis.com/nutrition5k_dataset/nutrition5k_dataset/imagery/realsense_overhead"
  METADATA_BASE_URL = "https://storage.googleapis.com/nutrition5k_dataset/nutrition5k_dataset/metadata"
  SPLITS_BASE_URL = "https://storage.googleapis.com/nutrition5k_dataset/nutrition5k_dataset/dish_ids/splits"
end
