require "application_system_test_case"

class AdminBackOfficeTest < ApplicationSystemTestCase
  include Devise::Test::IntegrationHelpers

  test "order pages retain their status filter and the filter form starts from page one" do
    time = Time.zone.parse("2026-12-10 14:30")
    orders(:guest).update!(status: :cancelled, created_at: time - 1.day)
    orders = 26.times.map do |index|
      number = index + 1
      Order.create!(status: :pending, created_at: time, customer_email: "client#{number}@example.test",
        shipping_first_name: "Client", shipping_last_name: "Démo #{number}", shipping_address: "1 rue de Test",
        shipping_postcode: "84210", shipping_city: "Pernes-les-Fontaines", total_cents: 2_500 + number * 100)
    end
    examples = %i[paid sent done cancelled].map do |status|
      Order.create!(orders.last.attributes.except("id", "status", "created_at").merge(status: status, created_at: time + 1.hour))
    end

    sign_in users(:admin)
    visit admin_orders_path
    assert_selector "tbody tr", count: 25
    assert_selector "p", text: "31 commandes trouvées"
    [ "Payée", "Expédiée", "Terminée", "Annulée", "En attente de paiement" ].each do |label|
      assert_selector ".badge.rounded-pill", exact_text: label
    end
    assert_link examples.last.id.to_s, href: admin_order_path(examples.last)
    capture("commandes-ordinateur.png")

    page.current_window.resize_to(390, 844)
    assert_selector "tbody th .badge", exact_text: "En attente de paiement"
    assert page.evaluate_script("document.querySelector('table').getBoundingClientRect().width <= document.querySelector('.table-responsive').clientWidth")
    capture("commandes-mobile.png")

    select "En attente de paiement", from: "Statut"
    click_button "Filtrer"
    assert_selector "tbody tr", count: 25
    assert_text "26 commandes trouvées"
    assert_equal orders.reverse.first(25).map { |order| admin_order_path(order) },
      all("tbody th a").map { |link| URI.parse(link[:href]).path }
    click_link "Suivant"
    assert_current_path admin_orders_path(status: "pending", page: 2)
    assert_selector "tbody tr", count: 1
    assert_selector "[aria-current=page]", exact_text: "2"
    assert_link orders.first.id.to_s, href: admin_order_path(orders.first)
    assert_selector "select#status option:checked", text: "En attente de paiement"
    assert_link "Précédent"
    select "Payée", from: "Statut"
    click_button "Filtrer"
    assert_selector "tbody tr", count: 1
    assert_link examples.first.id.to_s, href: admin_order_path(examples.first)
    assert_nil Rack::Utils.parse_query(URI.parse(current_url).query)["page"]
  ensure
    page.current_window.resize_to(1400, 1000)
  end

  test "article intertitles can be inserted when creating and editing an article" do
    sign_in users(:admin)
    visit new_admin_article_path
    fill_in "article_title", with: "Article de recette"
    fill_in "article_slug", with: "article-de-recette"
    fill_in "article_content", with: "Premier paragraphe & repères.\n\nLa récolte à la ferme\n\nDernier paragraphe."
    page.execute_script(<<~JS, "La récolte à la ferme")
      const field = document.getElementById("article_content")
      const line = arguments[0]
      const start = field.value.indexOf(line)
      field.setSelectionRange(start, start + line.length)
    JS
    click_button "Insérer un intertitre"
    assert_checked_field "article_html_content"
    submit_article
    click_button "Publish now"
    click_link "View public article"
    assert_selector "article h1", text: "Article de recette"
    assert_selector ".article-content h2 strong", exact_text: "La récolte à la ferme"
    assert_selector ".article-content p", exact_text: "Premier paragraphe & repères."
    capture("article-intertitre.png")

    article = Article.find_by!(slug: "article-de-recette")
    visit edit_admin_article_path(article)
    page.execute_script(<<~JS)
      const field = document.getElementById("article_content")
      const start = field.value.indexOf("<p>Dernier paragraphe.")
      field.setSelectionRange(start, start)
    JS
    click_button "Insérer un intertitre"
    find("#article_content").send_keys("Après la récolte")
    submit_article
    click_link "View public article"
    assert_current_path blog_article_path(slug: article.slug)
    assert_selector ".article-content h2 strong", exact_text: "Après la récolte"
    assert_equal [ "La récolte à la ferme", "Après la récolte" ], all(".article-content h2 strong").map(&:text)
    assert_selector ".article-content h2 + p", exact_text: "Dernier paragraphe."
  end

  private

  def submit_article
    find("form.simple_form input[type=submit]").click
  end

  def capture(filename)
    directory = ENV["SVL_ADMIN_REVIEW_SCREENSHOTS"]
    save_screenshot(File.join(directory, filename)) if directory
  end
end
