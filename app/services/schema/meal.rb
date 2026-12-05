class Schema::Meal < Schematist::Schema
  string :meal_name, description: "The name or title of the meal"
  string :description, description: "A very concise description of the meal (max 15 words)"
  array :ingredients, description: "Each distinct visible ingredient with its estimated portion and macronutrients" do
    object do
      string :name, description: "Ingredient name"
      number :grams, description: "Estimated portion mass in grams"
      integer :calories, description: "Calories for this portion"
      number :fats, description: "Grams of fat for this portion"
      number :proteins, description: "Grams of protein for this portion"
      number :carbs, description: "Grams of carbohydrates for this portion"
    end
  end
end
