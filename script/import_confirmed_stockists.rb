require "yaml"

entries = YAML.safe_load_file(Rails.root.join("db/stockists_confirmed.yml"))
normalize = ->(value) { I18n.transliterate(value).downcase.gsub(/[^a-z0-9]/, "") }
keys = lambda do |stockist|
  city = normalize.call(stockist.city)
  [ [ city, normalize.call(stockist.name) ], [ city, normalize.call(stockist.address) ] ]
end

results = Stockist.transaction do
  # Serialize imports even when the table is empty.
  Stockist.connection.execute("LOCK TABLE stockists IN SHARE ROW EXCLUSIVE MODE")
  existing = Stockist.order(:id).to_a

  entries.map do |entry|
    stockist = Stockist.new(entry.except("source_url", "reference_url").merge(visible: true))
    name_key, address_key = keys.call(stockist)
    matches = existing.select do |row|
      existing_name, existing_address = keys.call(row)
      existing_name == name_key || existing_address == address_key
    end
    raise "Correspondances multiples pour #{stockist.name}" if matches.size > 1

    if matches.empty?
      stockist.save!
      existing << stockist
      "#{stockist.name} — ajouté"
    else
      "#{stockist.name} — fiche existante conservée (#{matches.first.visible? ? 'visible' : 'masquée'})"
    end
  end
end

puts results
