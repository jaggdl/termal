# Nutrition5k Eval

A committed, reproducible benchmark that measures Termal's meal macronutrient
extraction against a fixed subset of [Nutrition5k](https://github.com/google-research-datasets/Nutrition5k).

## What is committed

- `manifest.csv` — the frozen **100-dish** subset (`dish_id`), a deterministic
  sample (seed `20261205`) of the official overhead test split.
- `ground_truth.csv` — per-dish `total_calories,total_fat,total_carb,total_protein`
  from the public Nutrition5k dish metadata.
- `regenerate.rb` — rebuilds both files from the public sources (asserts upstream
  row counts so silent upstream changes fail loudly).
- `results/` — promoted run snapshots and `ledger.md` (spend/iteration log).

Overhead RGB images are **not** committed. They are downloaded on demand from the
public bucket and cached under `tmp/nutrition5k/` (gitignored):

```
https://storage.googleapis.com/nutrition5k_dataset/nutrition5k_dataset/imagery/realsense_overhead/<dish_id>/rgb.png
```

## Model

The eval pins the model id in code (`NutritionEval::DEFAULT_MODEL`) to
`deepseek/deepseek-v4.1-flash-1017` (OpenRouter) so a fresh clone reproduces the
benchmark independently of the DB-backed configured model. Override with `MODEL=`
for ad-hoc cross-model comparisons. The resolved model id is recorded in each report.

## Running

```bash
# Full 100-dish run on the current harness
bin/rails nutrition:eval

# Explicit harness / subset / model
bin/rails 'nutrition:eval[v2,30]'      # 30-dish calibration
HARNESS=v1 LIMIT=30 bin/rails nutrition:eval
MODEL=openai/gpt-4o bin/rails 'nutrition:eval[v2,30]'

# Append a ledger line (milestone runs)
LEDGER=1 bin/rails 'nutrition:eval[v2,30]'
```

Reports are written to `tmp/nutrition_eval/<timestamp>-<harness>.json`. Promote a
milestone report by copying it to `results/<label>.json` and adding a `ledger.md` line.

## Metrics

Per nutrient (`calories`, `fats`, `proteins`, `carbs`): MAE and mean/median MAPE
against the dish ground truth. Headline metric is **calories MAPE**. Failures are
counted and excluded (never scored as zero).

## Regenerating the data

```bash
bin/rails runner eval/nutrition5k/regenerate.rb
```

## License / attribution

Nutrition5k is released under [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
We commit only derived dish-level numbers, not imagery.

> Thames, Quin, et al. "Nutrition5k: Towards Automatic Nutritional Understanding of
> Generic Food." CVPR 2021.
