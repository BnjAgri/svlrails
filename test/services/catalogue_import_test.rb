require "test_helper"

class CatalogueImportTest < ActiveSupport::TestCase
  setup do
    @importer = CatalogueImport.new
    @catalogue = YAML.safe_load_file(Rails.root.join("db/catalogue_21f.yml"))
  end

  test "catalogue contains exactly the four confirmed references with distinct identifiers" do
    assert_equal [ 1750, 2250, 2500, 3950 ], @catalogue.pluck("price_cents")
    assert_equal [ 100, 100, 110, 250 ], @catalogue.pluck("net_weight_grams")
    %w[slug sku].each { |field| assert_equal 4, @catalogue.pluck(field).uniq.size }
    assert_equal %w[SVL-PAIL-S100 SVL-COMP-100 SVL-SPIRATHLON-110 SVL-PAIL-P250], @catalogue.pluck("sku")
    assert @catalogue.all? { |row| row["active"] == false }
    assert_equal "Pot rigide en PEHD alimentaire", @catalogue.last["packaging_type"]
    assert @catalogue.none? { |row| row.key?("shipping_weight_grams") }
    assert_equal "100 g de spiruline et 10 g d'acérola. Sans autre ingrédient.", @catalogue[2]["ingredients"]
  end

  test "preview is read only and repeated imports do not create duplicates or rewrite timestamps" do
    plan = nil
    assert_no_difference "Product.count" do
      plan = @importer.preview
    end
    assert_difference "Product.count", 4 do
      @importer.apply!(JSON.parse(JSON.generate(plan)))
    end
    original = Product.order(:id).map(&:attributes)
    travel 1.hour do
      assert_no_difference "Product.count" do
        @importer.apply!(plan)
        @importer.apply!(@importer.preview)
      end
    end
    assert_equal original, Product.order(:id).map(&:attributes)
    assert Product.all.none?(&:active?)
  end

  test "unknown existing products require explicit mapping including a new-reference decision" do
    demo = Product.create!(name: "Spiruline 100 g", slug: "spiruline-100g", price_cents: 1750)
    original = demo.attributes
    assert_raises(CatalogueImport::Conflict) { @importer.preview }
    assert_equal original, demo.reload.attributes
    assert_no_difference("Product.count") { @importer.preview(mapping: new_mapping) }
  end

  test "an explicit reviewed update preserves order lines totals and unlisted commercial data" do
    demo = Product.create!(name: "Demo", slug: "demo", price_cents: 100, short_description: "Keep this text")
    order = orders(:guest)
    item = order.order_items.create!(product: demo, quantity: 2, unit_price_cents: 100)
    original_order, original_item = order.attributes, item.attributes
    mapping = new_mapping.merge(@catalogue.first.fetch("sku") => demo.id)
    plan = @importer.preview(mapping: mapping)
    assert_equal 100, plan["entries"].first["before"]["price_cents"]
    assert_equal 1750, plan["entries"].first["after"]["price_cents"]
    assert_equal 100, demo.reload.price_cents
    assert_difference "Product.count", 3 do
      @importer.apply!(plan)
    end
    assert_equal "Keep this text", demo.reload.short_description
    assert_equal @catalogue.first.fetch("description"), demo.description
    assert_equal 1750, demo.price_cents
    assert_equal original_order, order.reload.attributes
    assert_equal original_item, item.reload.attributes
    assert_equal "Demo", item.display_product_name
    before = demo.attributes
    travel 1.hour do
      @importer.apply!(plan)
    end
    assert_equal before, demo.reload.attributes
  end

  test "stale plans roll back all earlier creations" do
    demo = Product.create!(name: "Demo", slug: "demo", price_cents: 100)
    plan = @importer.preview(mapping: new_mapping.merge(@catalogue.last.fetch("sku") => demo.id))
    demo.update!(price_cents: 101)
    assert_no_difference "Product.count" do
      assert_raises(CatalogueImport::Conflict) { @importer.apply!(plan) }
    end
    assert_equal 101, demo.reload.price_cents
  end

  test "split slug and SKU matches cannot be resolved by silently overwriting either product" do
    first = @catalogue.first
    Product.create!(name: "Slug match", slug: first.fetch("slug"), sku: "OTHER", price_cents: 100)
    sku_match = Product.create!(name: "SKU match", slug: "other", sku: first.fetch("sku"), price_cents: 200)
    original = Product.order(:id).map(&:attributes)
    assert_raises(CatalogueImport::Conflict) do
      @importer.preview(mapping: new_mapping.merge(first.fetch("sku") => sku_match.id))
    end
    assert_equal original, Product.order(:id).map(&:attributes)
  end

  test "changed catalogue data or database context in a plan is refused" do
    plan = @importer.preview
    plan["entries"].first["after"]["price_cents"] = 1
    assert_no_difference "Product.count" do
      assert_raises(CatalogueImport::Conflict) { @importer.apply!(plan) }
      plan = @importer.preview.merge("database" => "another_database")
      assert_raises(CatalogueImport::Conflict) { @importer.apply!(plan) }
    end
  end

  test "reapplying creation plan refuses changed imported products" do
    plan = @importer.preview
    @importer.apply!(plan)
    product = Product.find_by!(sku: @catalogue.first.fetch("sku"))
    product.update!(price_cents: 123)
    assert_no_difference "Product.count" do
      assert_raises(CatalogueImport::Conflict) { @importer.apply!(plan) }
    end
    assert_equal 123, product.reload.price_cents
  end

  test "preview maps the existing 100 gram product without altering its ID or order history" do
    product = Product.create!(name: "Spiruline 100 g", slug: "spiruline-100g", price_cents: 1750)
    order = orders(:guest)
    item = order.order_items.create!(product: product, quantity: 2, unit_price_cents: 1750)
    originals = [ product.attributes, order.attributes, item.attributes ]
    plan = nil
    assert_no_difference [ "Product.count", "Order.count", "OrderItem.count" ] do
      plan = @importer.preview(mapping: new_mapping.merge("SVL-PAIL-S100" => product.id))
    end
    assert_equal 4, plan.fetch("entries").size
    assert_equal product.id, plan.fetch("entries").first.fetch("product_id")
    assert_equal 1750, plan.fetch("entries").first.fetch("after").fetch("price_cents")
    assert_equal originals, [ product.reload.attributes, order.reload.attributes, item.reload.attributes ]
  end

  test "obsolete five entry plans are rejected without writing products or orders" do
    plan = @importer.preview
    plan.fetch("entries") << plan.fetch("entries").first.deep_dup
    assert_no_difference [ "Product.count", "Order.count", "OrderItem.count" ] do
      assert_raises(CatalogueImport::Conflict) { @importer.apply!(plan) }
    end
  end

  private

  def new_mapping
    @catalogue.to_h { |row| [ row.fetch("sku"), "new" ] }
  end
end
