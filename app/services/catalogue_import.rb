require "yaml"

# Local operator tool: preview first, then explicitly apply the reviewed JSON plan.
class CatalogueImport
  class Conflict < StandardError; end

  ATTRIBUTES = %w[name slug sku net_weight_grams packaging_type description ingredients active price_cents].freeze
  SKUS = %w[SVL-PAIL-S100 SVL-PAIL-P250 SVL-COMP-100 SVL-SPIRATHLON-110].freeze
  REQUIRED = %w[name slug sku net_weight_grams active price_cents].freeze

  def initialize
    @catalogue = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml"))
    unless @catalogue.is_a?(Array) && @catalogue.size == SKUS.size &&
        @catalogue.all? { |row| row.is_a?(Hash) && (row.keys - ATTRIBUTES).empty? &&
          (REQUIRED - row.keys).empty? && row["active"] == false } &&
        @catalogue.pluck("sku").sort == SKUS.sort &&
        @catalogue.pluck("slug").uniq.size == @catalogue.size
      raise Conflict, "Invalid four-reference catalogue."
    end
  end

  def preview(mapping: {})
    raise Conflict, "Unknown mapping SKU." unless mapping.is_a?(Hash) && (mapping.keys - @catalogue.pluck("sku")).empty?

    entries = @catalogue.map do |attributes|
      matches = identifier_matches(attributes)
      choice = mapping[attributes.fetch("sku")]
      product = if choice == "new"
        raise Conflict, "Identifiers already used for #{attributes.fetch('sku')}." if matches.any?
        nil
      elsif choice.is_a?(Integer)
        Product.find(choice)
      elsif choice.nil? && matches.one? && same_identifiers?(matches.first, attributes)
        matches.first
      elsif choice.nil? && !Product.exists?
        nil
      else
        raise Conflict, "Decision required for #{attributes.fetch('sku')}: map SKU to a product ID or explicitly to new."
      end
      if matches.any? { |match| match.id != product&.id }
        raise Conflict, "Conflicting slug/SKU for #{attributes.fetch('sku')}."
      end
      before = product&.attributes&.slice(*attributes.keys)
      candidate = product || Product.new
      candidate.assign_attributes(attributes)
      raise Conflict, candidate.errors.full_messages.join(", ") unless candidate.valid?

      { "product_id" => product&.id, "before" => before, "after" => attributes.deep_dup }
    end
    ids = entries.filter_map { |entry| entry["product_id"] }
    raise Conflict, "A product cannot represent two catalogue references." unless ids.uniq == ids

    context.merge("entries" => entries)
  end

  def apply!(plan)
    unless plan.is_a?(Hash) && plan.slice(*context.keys) == context &&
        plan["entries"].is_a?(Array) && plan["entries"].size == @catalogue.size &&
        plan["entries"].map { |entry| entry["after"] } == @catalogue
      raise Conflict, "Plan does not match the current catalogue, environment or database. Generate a new preview."
    end
    ids = plan["entries"].filter_map { |entry| entry["product_id"] }
    raise Conflict, "Repeated product ID in plan." unless ids.uniq == ids

    Product.transaction do
      # Serialize updates against the checkout's product locks and admin edits.
      Product.order(:id).lock.load
      plan.fetch("entries").each { |entry| apply_entry!(entry) }
    end
  end

  private

  def context
    { "environment" => Rails.env.to_s, "database" => Product.connection_db_config.database }
  end

  def identifier_matches(attributes)
    Product.where(slug: attributes.fetch("slug")).or(Product.where(sku: attributes.fetch("sku"))).to_a
  end

  def same_identifiers?(product, attributes)
    product.slug == attributes.fetch("slug") && product.sku == attributes.fetch("sku")
  end

  def apply_entry!(entry)
    attributes = entry.fetch("after")
    matches = identifier_matches(attributes)
    product = entry["product_id"] ? Product.find(entry["product_id"]) : nil
    if matches.any? { |match| match.id != product&.id }
      # Reapplying a creation plan is a no-op only when the exact imported data remains.
      if product.nil? && matches.one? && same_identifiers?(matches.first, attributes) &&
          matches.first.attributes.slice(*attributes.keys) == attributes && entry["before"].nil?
        return
      end
      raise Conflict, "Identifiers changed since preview for #{attributes.fetch('sku')}."
    end
    current = product&.attributes&.slice(*attributes.keys)
    return if product && current == attributes

    unless current == entry.fetch("before")
      raise Conflict, "Product changed since preview for #{attributes.fetch('sku')}. Review a new plan."
    end
    (product || Product.new).update!(attributes)
  end
end
