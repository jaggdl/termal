# Nutrition5k Eval Harness + Meal-Extraction Harness Improvements

Date: 2026-12-05
Status: Approved (design), pending spec review
Owner: ja

## Goal

Improve the accuracy of Termal's meal macronutrient extraction (the "harness": system
prompt, output schema, image handling, and the `LlmService` code around them), and ship a
committed, reproducible eval that measures that accuracy against a fixed subset of the
public Nutrition5k dataset using the OpenRouter `deepseek/deepseek-v4.1-flash-1017`
model, pinned in the eval (independent of the DB-backed configured model).

Success criteria:
- `bin/rails nutrition:eval[...]` reproduces a benchmark run from a committed manifest + ground truth.
- The improved harness (`V2`) measurably lowers calories MAPE (headline) and the macro MAEs
  versus the frozen baseline (`V1`) on the same subset.
- No regression in the app's extraction path (same `meals` columns written, same job flow).

Non-goals:
- Changing the user-facing data model (no new persisted ingredient tables).
- Switching models/providers or adding provider fallbacks.
- Using OpenRouter batch (ruled out: image batches fail at the provider).
- LLM-as-judge grading (we need numeric regression metrics).

## Dataset (Nutrition5k)

Public GCS bucket, no auth:
- Overhead RGB image per dish: `https://storage.googleapis.com/nutrition5k_dataset/nutrition5k_dataset/imagery/realsense_overhead/<dish_id>/rgb.png` (~280 KB, 640x480).
- Dish metadata: `.../metadata/dish_metadata_cafe1.csv` (4767 rows) and `dish_metadata_cafe2.csv` (237 rows). **No header row**; columns are `dish_id, total_calories, total_mass, total_fat, total_carb, total_protein, <per-ingredient fields>`.
- Splits: `.../dish_ids/splits/depth_test_ids.txt` (507 IDs, all have overhead images).

Subset: a deterministic (fixed seed) sample of **100** dish IDs from `depth_test_ids.txt`,
frozen into `eval/nutrition5k/manifest.csv`. Iteration runs use a committed/derived 30-dish
sub-list for speed; milestone runs use all 100.

Committed files (small, text only):
- `eval/nutrition5k/manifest.csv` — `dish_id`.
- `eval/nutrition5k/ground_truth.csv` — `dish_id,total_calories,total_fat,total_carb,total_protein`.
- `eval/nutrition5k/regenerate.rb` — rebuilds manifest + ground truth from the public sources (idempotent; writes files).
- `eval/nutrition5k/README.md` — provenance, pinned model id, license/attribution (CC BY 4.0), usage.
- `eval/nutrition5k/results/<label>.json` — committed report snapshots.
- `eval/nutrition5k/results/ledger.md` — running spend/iteration log.

Images are never committed. They are cached at `tmp/nutrition5k/<dish_id>.png` (gitignored).

## Eval runner

Location: `lib/nutrition_eval/` (autoloaded via `config.autoload_lib`), invoked by
`lib/tasks/nutrition_eval.rake`.

Components:
- `NutritionEval::Dataset` — loads manifest + ground truth; resolves/downloads the cached
  image path per dish via the public URL; `#each_case` yields `(dish_id, image_path, truth)`.
- `NutritionEval::Metrics` — pure functions: per-nutrient `mae` and `mape` (skip `gt == 0`),
  `median_mape`, and a `summarize(pairs)` that returns a struct.
- `NutritionEval::Runner` — for each case builds a **fresh** `LlmService`, calls the extraction
  core, rescues/records failures (including `InvalidResult`), aggregates via `Metrics`, and returns
  a `Report` (per-dish rows + aggregates + token/cost totals + wall time).
- `Report#to_json` / `#to_markdown` (summary table for the terminal + file).

Rake interface:
- `NutritionEval::DEFAULT_MODEL = "deepseek/deepseek-v4.1-flash-1017"`, defined in
  `lib/nutrition_eval.rb` — the eval pins the model in a committed constant so a fresh clone
  reproduces the benchmark without depending on the DB-backed `GlobalSetting` (which otherwise
  defaults to `o4-mini`). The model is intentional and documented in `eval/nutrition5k/README.md`.
- `bin/rails nutrition:eval` — defaults: `harness=v2 limit=0(all) model=NutritionEval::DEFAULT_MODEL`.
- `bin/rails nutrition:eval[harness,limit,model]` — e.g. `nutrition:eval[v1,30]`.
- Env overrides: `HARNESS`, `LIMIT`, `MODEL`, `SEED`. `MODEL` overrides the pinned default for
  ad-hoc cross-model comparisons.
- The runner refuses to start (clear error) if the pinned model's provider API key is absent in
  the DB, so a misconfigured clone fails loudly rather than silently using another model.
- Writes `tmp/nutrition_eval/<timestamp>-<harness>.json`; prints a summary table with MAE/MAPE
  per nutrient, failure count, mean latency, and total cost.
- **Promotion:** a milestone report is committed by copying it to
  `eval/nutrition5k/results/<label>.json` (e.g. `v1-baseline-30.json`) and adding a matching line
  to `results/ledger.md`. Promotion is an explicit, reviewed step — `tmp/` is never committed.

Cost guard: the runner prints the accumulated cost for the run and appends a line to
`eval/nutrition5k/results/ledger.md` only when `LEDGER=1` is set (milestone runs), so per-iteration
runs do not dirty the repo.

## Metrics

For each nutrient over successful cases, the prediction key maps to a ground-truth column:
`calories -> total_calories`, `fats -> total_fat`, `proteins -> total_protein`,
`carbs -> total_carb`.
- absolute error `|pred - gt|`; MAE = mean.
- percentage error `|pred - gt| / gt * 100` (skip `gt == 0`); MAPE = mean; also median.
- Headline metric: **calories MAPE**.

Failures (exception, `MealExtraction::InvalidResult`, missing/!numeric output) are counted and
reported, and excluded from the means (never scored as 0). `calories` is compared as-is (the
ground truth is total kcal for the scanned dish).

## Harness abstraction

Introduce `MealExtraction` (app/services) as the versioned harness. The contract must express
*everything* that differs between baseline and improvement — instruction text **and its role**,
schema, image preparation, and result normalization — so `V1` is a true frozen baseline:
- `MealExtraction::Base` — declares the contract:
  - `#instructions` (String) — the instruction text.
  - `#instruction_role` — `:user` (V1: the current behavior, instruction added as a user message)
    or `:system` (V2: sent via `with_instructions`).
  - `#schema` — the `Schematist::Schema` subclass.
  - `#prepare_image_sources(sources)` — returns the sources handed to the chat. V1: identity
    (raw originals, current behavior). V2: read/resize each local source to a bounded PNG via the
    existing vips helper.
  - `#normalize(parsed)` — returns the meal hash `meal_name, description, calories, fats,
    proteins, carbs`; raises `MealExtraction::InvalidResult` when the result cannot be turned into
    a valid meal (see fallback decision below).
- `MealExtraction::V1` — **exact current behavior**, frozen (documented as baseline). Its
  `#normalize` is an identity pass-through of `response.parsed` (the current path does no
  validation), `#instruction_role` is `:user`, and `#prepare_image_sources` is the identity.
- `MealExtraction::V2` — improved (system instruction + per-ingredient schema + image prep +
  normalization).
- `MealExtraction.current` — method returning the shipping harness (single source of truth;
  returns `V2` initially). The acceptance fallback (below) is honored by switching this method's
  return value to `V1`. A method rather than a constant avoids a stale reference under development
  reloading. `LlmService` uses `MealExtraction.current`.
- `MealExtraction::InvalidResult < StandardError` — so `ProcessMealImageJob`'s bare
  `rescue => e` catches it and records `server_error`.
- `MealExtraction.resolve(name)` — `"v1"`/`"v2"` → class; used by the eval and `LlmService`.

Schemas:
- `Schema::MealV1` — current flat fields (baseline).
- `Schema::Meal` — improved per-ingredient schema. `Schema::Meal` is referenced only by
  `LlmService`/the harnesses (no other callers), so swapping its contents for V2 is safe; the
  baseline uses `Schema::MealV1`:
  ```ruby
  class Schema::Meal < Schematist::Schema
    string :meal_name, description: "..."
    string :description, description: "..."
    array :ingredients, description: "Each distinct ingredient with its estimated portion and macros" do
      object do
        string :name
        number :grams
        integer :calories
        number :fats
        number :proteins
        number :carbs
      end
    end
  end
  ```

`LlmService` refactor (keeps callers working):
- Add `LlmService#extract_meal(image_sources:, prompt: nil, harness: MealExtraction.current)` that
  runs the chat using `harness.instruction_role` (system → `with_instructions`; user →
  `add_message role: :user`), `harness.schema`, the prompt, and
  `harness.prepare_image_sources(image_sources)`, then returns `harness.normalize(response.parsed)`
  — a hash with exactly `meal_name, description, calories, fats, proteins, carbs`.
- **Fresh chat per call.** `extract_meal` must run on a fresh chat (build a new chat for the call,
  or reset the memoized `@chat`), never append to a chat from a previous call. The current job
  creates one `LlmService` per meal, so this matches production and prevents cross-case context
  contamination in the eval.
- **Prompt default.** `prompt` defaults to the current behavior's literal `"Analyze this meal:"`
  when nil/blank, so V1 remains a byte-for-byte baseline.
- `LlmService#analyze_meal(meal)` delegates: `extract_meal(image_sources: meal.image_paths, prompt: meal.prompt, harness: MealExtraction.current)`.
- V2 normalization sums the ingredients' macros into the totals and coerces to the meal column
  types.
- **Empty/invalid result decision:** if V2 normalization finds no usable ingredients, it raises
  `MealExtraction::InvalidResult` rather than returning zero totals, so a real photo never
  silently persists a 0-calorie meal. `ProcessMealImageJob`'s existing `rescue` catches it and
  records `server_error`, preserving current failure semantics. The eval counts these as failures
  (excluded from the means) rather than scoring them as 0.

The eval uses `extract_meal` with the V1 or V2 harness on the same image sources, so it measures
the real production path.

## Harness improvements (V2)

1. **Prompt.** Move the instruction from a user message to a system message
   (`instruction_role: :system`, sent via `with_instructions`), stating the role; requiring
   identification of each distinct ingredient; estimating portion mass in grams using plate/utensil
   scale cues; applying conservative, USDA-style per-100g values; and forbidding invented
   ingredients. Keep `meal_name` and a ≤15-word `description`.
2. **Schema.** Per-ingredient breakdown (above); totals computed in Ruby. This is the
   chain-of-thought lever to reduce the systematic overestimation already observed
   (e.g. rice 205 vs 97 kcal, cantaloupe 40 vs 20 kcal).
3. **Image preprocessing.** Send a normalized bounded PNG instead of raw originals. The existing
   `MealImage#resize_and_convert_image_for` is private and attachment-bound, so V2 gets its own
   small path-based helper (same vips `resize_to_limit(1000,1000).convert("png")`), returning an
   IO/Tempfile RubyLLM accepts as an attachment source. For Nutrition5k (already 640x480 PNG) this
   is effectively a no-op, so the eval will not isolate its effect; it is still included because it
   standardizes real user photos.

## Testing

- Pure-Ruby Minitest (no API):
  - `NutritionEval::Metrics` — MAE/MAPE/median, `gt == 0` handling, empty input.
  - `NutritionEval::Dataset` — parses committed manifest + ground truth; builds correct cache path.
  - `MealExtraction::V2#normalize` — sums ingredients; coerces types; empty-ingredients fallback.
  - `MealExtraction.resolve` — name mapping.
- The paid eval is **not** part of `bin/rails test`; it is a rake task. (Matches "keep graded
  evals out of the default test run".)
- App path smoke: `ProcessMealImageJob` still writes `meal_name, description, calories, fats,
  proteins, carbs` (existing job tests, if any; otherwise a focused model/service test using a
  stubbed reply via `RubyLLM::TestHelper`).

## Iteration & budget protocol

- Calibration subset: `LIMIT=30` (~$0.02/run). Milestones: full 100 (~$0.05-0.20/run).
- Sequential, subagent-driven loop. Each iteration subagent:
  1. Reads the current `V{n}` harness, the latest report, and remaining budget.
  2. Proposes one targeted change (prompt wording, schema shape, or preprocessing) as `V{n+1}`.
  3. Runs `bin/rails nutrition:eval[v{n+1},30]` and reports calories MAPE, macro MAEs, cost, latency.
  4. Returns: diff summary, metrics delta vs previous best, cost.
- Main agent decides keep/revert per round; only the winner becomes `MealExtraction::V2`
  (i.e., V2 is final after the loop; intermediate variants may be discarded).
- Stop rule: cumulative spend >= $3.00, OR calories-MAPE relative improvement < 3% across two
  consecutive kept rounds. Record the stop reason in the ledger.
- **Acceptance fallback:** the shipping `LlmService` uses the best-measured harness. If no variant
  beats `V1` on both the 30-dish calibration and the full 100-dish milestone, the app stays on
  `V1` and the report/ledger records that the experiments did not improve accuracy (V2 becomes an
  open follow-up) — we do not ship a regression.
- Each report records the resolved `model_id` (from the response) alongside the configured model,
  so runs are reproducible even if global settings change.

## File manifest (new/changed)

- New: `eval/nutrition5k/{manifest.csv,ground_truth.csv,regenerate.rb,README.md,results/...}`
- New: `lib/nutrition_eval.rb`, `lib/nutrition_eval/{dataset.rb,metrics.rb,runner.rb,report.rb}`
- New: `lib/tasks/nutrition_eval.rake`
- New: `app/services/meal_extraction/{base.rb,v1.rb,v2.rb}.rb`, `app/services/schema/meal_v1.rb`
- Changed: `app/services/schema/meal.rb`, `app/services/llm_service.rb`
- New tests: `test/services/nutrition_eval/*`, `test/services/meal_extraction/*`
- New: `docs/superpowers/specs/2026-12-05-nutrition5k-eval-harness-design.md` (this file)

## Risks / open items

- `RGB.png` frames are 640x480 and already PNG, so image-preprocessing effects are unmeasured here.
- The model's reasoning makes output tokens (and cost) variable; MAPE comparisons use the same
  deterministic manifest to stay fair, and we report cost/latency alongside accuracy.
- OpenRouter's reported pricing for this model differs from RubyLLM's registry; the runner uses
  the provider-reported `usage.cost` where available.
