# Nutrition5k Eval Harness + Meal-Extraction Harness Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship a committed, reproducible Nutrition5k eval and use it to iteratively improve Termal's meal-extraction harness.

**Architecture:** A versioned `MealExtraction` harness (prompt role + schema + image prep + normalize) drives both the app and a `NutritionEval` runner that scores the pinned OpenRouter `deepseek/deepseek-v4.1-flash-1017` model against a frozen 100-dish manifest with MAE/%MAPE.

**Tech Stack:** Rails 8.1, Ruby 4.0, Minitest, RubyLLM 2.2.3, Schematist 1.1, sqlite3, vips (ImageProcessing).

**Spec:** `docs/superpowers/specs/2026-12-05-nutrition5k-eval-harness-design.md`

---

## File Structure

- `lib/nutrition_eval.rb` — module, `DEFAULT_MODEL`, `SUBSET_SEED`, helpers.
- `lib/nutrition_eval/metrics.rb` — pure MAE/MAPE math.
- `lib/nutrition_eval/dataset.rb` — load manifest + ground truth; per-dish image cache/download.
- `lib/nutrition_eval/report.rb` — aggregate result object + JSON/markdown rendering.
- `lib/nutrition_eval/runner.rb` — orchestrate cases through `LlmService`.
- `lib/tasks/nutrition_eval.rake` — `bin/rails nutrition:eval[...]`.
- `app/services/meal_extraction.rb` — `current`, `resolve`, `InvalidResult`.
- `app/services/meal_extraction/base.rb`, `v1.rb`, `v2.rb`.
- `app/services/schema/meal.rb` (V2), `app/services/schema/meal_v1.rb`.
- `app/services/llm_service.rb` — refactor to `extract_meal`.
- `eval/nutrition5k/{manifest.csv,ground_truth.csv,regenerate.rb,README.md,results/}`.
- `test/services/nutrition_eval/*`, `test/services/meal_extraction/*`.
- Modify `.gitignore` (cache dir) and `README.md` (eval section).

---

### Task 1: `NutritionEval::Metrics` (pure)

**Files:** Create `lib/nutrition_eval/metrics.rb`; Test `test/services/nutrition_eval/metrics_test.rb`

- [ ] **Step 1: Failing test**

```ruby
require "test_helper"
require "nutrition_eval/metrics"

class NutritionEval::MetricsTest < ActiveSupport::TestCase
  test "mae and mape over pairs" do
    m = NutritionEval::Metrics.new
    m.add(:calories, pred: 100, gt: 80)
    m.add(:calories, pred: 60, gt: 60)
    assert_in_delta 20.0, m.mae(:calories)
    assert_in_delta 25.0, m.mape(:calories) # (100-80)/80=25%, then 0 -> mean 12.5? see impl
  end

  test "skips zero ground truth in mape but not mae" do
    m = NutritionEval::Metrics.new
    m.add(:fats, pred: 5, gt: 0)
    assert_equal 5.0, m.mae(:fats)
    assert_nil m.mape(:fats)
  end
end
```

- [ ] **Step 2: Run — fail** (`bin/rails test test/services/nutrition_eval/metrics_test.rb`)
- [ ] **Step 3: Implement**

```ruby
module NutritionEval
  class Metrics
    NUTRIENTS = %i[calories fats proteins carbs].freeze

    def initialize
      @abs = Hash.new { |h, k| h[k] = [] }
      @pct = Hash.new { |h, k| h[k] = [] }
    end

    def add(nutrient, pred:, gt:)
      pred = pred.to_f
      gt = gt.to_f
      @abs[nutrient] << (pred - gt).abs
      @pct[nutrient] << ((pred - gt).abs / gt * 100) if gt.positive?
    end

    def mae(nutrient)  = mean(@abs[nutrient])
    def mape(nutrient) = mean(@pct[nutrient])
    def median_mape(nutrient)
      values = @pct[nutrient].sort
      return nil if values.empty?
      mid = values.size / 2
      values.size.odd? ? values[mid] : (values[mid - 1] + values[mid]) / 2.0
    end
    def count(nutrient) = @abs[nutrient].size

    private

    def mean(values) = values.empty? ? nil : values.sum / values.size
  end
end
```

Note: correct the test expectation for the 2-value MAPE mean (12.5, not 25).

- [ ] **Step 4: Run — pass**
- [ ] **Step 5: Commit** — `feat(eval): add Nutrition5k metrics`

---

### Task 2: `NutritionEval` module

**Files:** Create `lib/nutrition_eval.rb`; Test `test/services/nutrition_eval/module_test.rb`

- [ ] **Step 1: Test** that `NutritionEval::DEFAULT_MODEL == "deepseek/deepseek-v4.1-flash-1017"` and `SUBSET_SEED` is an Integer.
- [ ] **Step 2: Implement** `module NutritionEval; DEFAULT_MODEL = "deepseek/deepseek-v4.1-flash-1017"; SUBSET_SEED = 20261205; ROOT = Rails.root.join("eval/nutrition5k"); CACHE = Rails.root.join("tmp/nutrition5k"); end`
- [ ] **Step 3: Test + Commit** — `feat(eval): add NutritionEval module constants`

---

### Task 3: `NutritionEval::Dataset`

**Files:** Create `lib/nutrition_eval/dataset.rb`; Test `test/services/nutrition_eval/dataset_test.rb`

- [ ] **Step 1: Test** using a temp dir with tiny `manifest.csv`/`ground_truth.csv`; assert `#each_case` yields `(dish_id, image_path, truth_hash)` and that a missing image triggers a single download call (stub `Dataset#download`).
- [ ] **Step 2: Implement**: parse CSVs with `CSV`; `#download(dish_id)` fetches `#{BASE_URL}/#{dish_id}/rgb.png` to `CACHE` (mkdir_p) unless present; `truth` = `{total_calories:, total_fat:, total_carb:, total_protein:}`.
- [ ] **Step 3: Test + Commit** — `feat(eval): add Nutrition5k dataset loader`

---

### Task 4: Committed benchmark data

**Files:** Create `eval/nutrition5k/regenerate.rb`, then run it to produce `manifest.csv`, `ground_truth.csv`; create `README.md`; modify `.gitignore`.

- [ ] **Step 1: Write `regenerate.rb`**: fetch `dish_metadata_cafe1.csv`, `dish_metadata_cafe2.csv`, `dish_ids/splits/depth_test_ids.txt` (public GCS URLs, `URI.open`); assert `507` test ids and `4767`/`237` metadata rows (raise otherwise); map `dish_id => [cal, fat, carb, protein]` from columns `[0,1,3,4,5]`; sample 100 deterministically with `Random.new(SUBSET_SEED)`, sort by dish_id; write both CSVs.
- [ ] **Step 2: Run** `bin/rails runner eval/nutrition5k/regenerate.rb`; verify 100 rows each and all IDs present in metadata.
- [ ] **Step 3: `.gitignore`** add `tmp/nutrition5k/`.
- [ ] **Step 4: `README.md`**: provenance, pinned model, CC BY 4.0 attribution + citation, regenerate/run instructions.
- [ ] **Step 5: Commit** — `feat(eval): commit Nutrition5k 100-dish benchmark data`

---

### Task 5: `NutritionEval::Report`

**Files:** Create `lib/nutrition_eval/report.rb`; Test `test/services/nutrition_eval/report_test.rb`

- [ ] **Step 1: Test** `to_h` includes per-nutrient `mae`/`mape`/`median_mape`, `failures`, `cost_total`, `model_id`; `to_markdown` includes a `calories` row.
- [ ] **Step 2: Implement** a value object wrapping rows (each `{dish_id, truth, prediction, ok, error, tokens, cost, seconds}`) + aggregates; `#to_json`, `#to_markdown`.
- [ ] **Step 3: Test + Commit** — `feat(eval): add eval report rendering`

---

### Task 6: `MealExtraction` harnesses + schemas

**Files:** Create `app/services/meal_extraction.rb`, `.../base.rb`, `.../v1.rb`, `.../v2.rb`, `app/services/schema/meal_v1.rb`; modify `app/services/schema/meal.rb`; Test `test/services/meal_extraction/*`.

- [ ] **Step 1: Test V2 normalize** sums ingredient macros and coerces to meal columns; raises `MealExtraction::InvalidResult` on empty ingredients.
- [ ] **Step 2: Test V1 normalize** is identity (returns parsed unchanged) and `instruction_role == :user`.
- [ ] **Step 3: Test** `MealExtraction.resolve("v1"/"v2")` and `MealExtraction.current`.
- [ ] **Step 4: Implement**
  - `meal_extraction.rb`: `module MealExtraction; class InvalidResult < StandardError; end; def self.current = V2; def self.resolve(n) = {"v1"=>V1,"v2"=>V2}.fetch(n.to_s.downcase) { raise ArgumentError }; end`
  - `base.rb`: `instructions`, `instruction_role` (default `:system`), `schema`, `prepare_image_sources` (identity), `normalize` (raises NotImplementedError).
  - `v1.rb`: `V1_INSTRUCTIONS` = current literal; `instruction_role :user`; `schema Schema::MealV1`; `normalize(parsed) = parsed`.
  - `v2.rb`: new system instructions (role; per-ingredient ID; gram estimates from plate/utensil cues; conservative USDA-style per-100g values; no invented items); `schema Schema::Meal`; `prepare_image_sources` resizes each local path to a bounded PNG Tempfile (vips `ImageProcessing::Vips.source(path).resize_to_limit(1000,1000).convert("png").call`); `normalize` sums `ingredients` and raises `InvalidResult` if none.
  - `Schema::MealV1` = old flat schema; `Schema::Meal` = per-ingredient `array :ingredients do object do ... end end`.
- [ ] **Step 5: Test + Commit** — `feat(meals): add versioned extraction harness (V1/V2)`

---

### Task 7: `LlmService#extract_meal`

**Files:** Modify `app/services/llm_service.rb`; Test `test/services/llm_service_test.rb`

- [ ] **Step 1: Test with `RubyLLM::TestHelper`** `stub_replies` (flat V1 hash and V2 ingredients) that `extract_meal` applies the harness's instruction role, uses a fresh chat per call, and defaults prompt to `"Analyze this meal:"`.
- [ ] **Step 2: Implement**

```ruby
def extract_meal(image_sources:, prompt: nil, harness: MealExtraction.current)
  chat = RubyLLM.chat(model: @model)                 # fresh per call
  chat.with_schema(harness.schema)
  if harness.instruction_role == :system
    chat.with_instructions(harness.instructions)
  else
    chat.add_message role: :user, content: harness.instructions
  end
  user_message = prompt.presence || "Analyze this meal:"
  response = chat.ask(user_message, with: harness.prepare_image_sources(image_sources))
  harness.normalize(response.parsed)
end

def analyze_meal(meal)
  extract_meal(image_sources: meal.image_paths, prompt: meal.prompt)
end
```

Remove the old memoized `chat`/`with_schema` lines.

- [ ] **Step 3: Test + Commit** — `refactor(llm): extract versioned meal extraction core`

---

### Task 8: Runner + rake task

**Files:** Create `lib/nutrition_eval/runner.rb`; `lib/tasks/nutrition_eval.rake`; Test `test/services/nutrition_eval/runner_test.rb`.

- [ ] **Step 1: Test** with a stubbed `LlmService` returning a hash and one raising `InvalidResult`; assert failures counted, MAE computed, cost summed.
- [ ] **Step 2: Implement Runner**: for each case build `LlmService.new(model:)`, time it, `extract_meal(image_sources: [image_path], prompt: nil, harness:)`; record prediction/tokens/cost; rescue `=> e` as failure; build `Report`.
- [ ] **Step 3: Rake task** `nutrition:eval[harness,limit,model]` reading `HARNESS/LIMIT/MODEL/SEED`; resolve harness, default model `NutritionEval::DEFAULT_MODEL`; verify provider key (via `LlmConfig.provider_for`) else abort with a clear message; run; print `report.to_markdown`; write `tmp/nutrition_eval/<utc-timestamp>-<harness>.json`; append ledger line when `LEDGER=1`.
- [ ] **Step 4: Test + Commit** — `feat(eval): add runner and nutrition:eval rake task`

---

### Task 9: Baseline calibration

- [ ] **Step 1:** `LEDGER=1 bin/rails nutrition:eval[v1,30]` → record V1 metrics; promote to `eval/nutrition5k/results/v1-baseline-30.json`.
- [ ] **Step 2:** `LEDGER=1 bin/rails nutrition:eval[v2,30]` → record V2 metrics; promote.
- [ ] **Step 3:** Full runs at 100 for whichever wins; compare; update `MealExtraction.current` per the acceptance fallback.
- [ ] **Step 4: Commit** results + ledger — `test(eval): record V1/V2 baseline on Nutrition5k`

---

### Task 10: Iteration loop (subagent-driven)

- [ ] For each round, dispatch a subagent that: reads the current winning harness + latest report + remaining budget; proposes one targeted change; runs `nutrition:eval[<candidate>,30]`; returns diff + metric delta + cost. Keep/revert per round; stop at ≤ $3 total or < 3% relative calories-MAPE gain for two consecutive rounds. Record in `results/ledger.md`. Final: set `MealExtraction.current` to the winner, run the 100-dish milestone, commit.

---

## Self-review notes

- Deterministic manifest makes V1/V2 comparable; cost is tracked per run and in the ledger.
- Eval never runs in `bin/rails test`; paid runs are explicit rake tasks.
- `Schema::Meal` swap is safe (only the harness references it).
