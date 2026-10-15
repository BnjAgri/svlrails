namespace :catalogue do
  desc "Preview the four-reference catalogue (optional CATALOGUE_MAPPING JSON file); no database writes"
  task plan: :environment do
    mapping = ENV["CATALOGUE_MAPPING"].present? ? JSON.parse(File.read(ENV.fetch("CATALOGUE_MAPPING"))) : {}
    puts JSON.pretty_generate(CatalogueImport.new.preview(mapping: mapping))
  end

  desc "Apply a reviewed CATALOGUE_PLAN JSON file explicitly; refuses conflicts and stale data"
  task apply: :environment do
    plan = JSON.parse(File.read(ENV.fetch("CATALOGUE_PLAN")))
    CatalogueImport.new.apply!(plan)
    puts "Catalogue plan applied. Existing order lines and totals were not modified."
  end
end
