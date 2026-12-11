namespace :blog do
  desc "Compare the reviewed October 8 WordPress articles with Rails without writing"
  task wordpress_preview: :environment do
    puts WordpressBlogImport.new.preview
  end

  desc "Import the reviewed WordPress articles using the specified ARTICLE_ADMIN_ID"
  task wordpress_import: :environment do
    admin = User.find_by!(id: ENV.fetch("ARTICLE_ADMIN_ID"), admin: true)
    puts WordpressBlogImport.new.import!(admin:)
  end
end
