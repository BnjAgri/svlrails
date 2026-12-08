require "digest"

class PublishApprovedWordpressInterviews < ActiveRecord::Migration[8.1]
  APPROVED_INTERVIEWS = [
    [ "/spiruline-et-trail/", "Spiruline et Trail", Time.utc(2021, 12, 31, 15, 52, 41),
      "9c04eaa09ad46a22fcdde4b8f359fb27b7c07eb30e6d38d530d981b96f09d0ee" ],
    [ "/spiruline-et-cyclisme/", "Spiruline et cyclisme", Time.utc(2021, 12, 31, 16, 4, 10),
      "1702923c95ff099af3e79098cc5f3447ced74761a287fd67d1471b399f6180cc" ]
  ].freeze

  def up
    articles = Class.new(ActiveRecord::Base) { self.table_name = "articles" }
    APPROVED_INTERVIEWS.each do |path, title, date, checksum|
      draft = articles.where(legacy_path: path, title: title, wordpress_published_at: date,
        published_at: nil, html_content: true)
      content = draft.pick(:content)
      next unless content && Digest::SHA256.hexdigest(content) == checksum

      draft.where(content: content).update_all(published_at: date)
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
