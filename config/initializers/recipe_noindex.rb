if (host = ENV["RECIPE_NOINDEX_HOST"].presence)
  require_relative "../../lib/recipe_noindex"
  Rails.application.config.middleware.insert_before 0, RecipeNoindex, host
end
