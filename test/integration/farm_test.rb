require "test_helper"

class FarmTest < ActionDispatch::IntegrationTest
  test "historical farm URL renders original editorial content in the public layout" do
    assert_equal "/ferme-local/", farm_path
    get farm_path
    assert_response :success
    assert_select "body.svl-public"
    assert_select "nav a[href=?][aria-current=page]", farm_path, text: "Ma ferme"
    assert_select "footer.svl-footer"
    assert_select "h1", count: 1, text: "Ma ferme"
    assert_select ".svl-farm h3", count: 0
    assert_select ".svl-farm .svl-composition-subtitle", text: "100 % locale, pour une qualité optimale"
    assert_equal [ "Description", "Philosophie", "Médias" ], css_select(".svl-farm h2").map(&:text)
    assert_select ".svl-farm .svl-composition-card__body p", count: 3
    assert_select ".svl-farm strong", text: "dix ans d’amélioration continue, d’expérimentations, d’innovation"
    assert_select ".svl-farm strong", text: "une priorité absolue à la qualité sur la quantité"
    assert_no_match(/fruit de de|\[\/?et_pb_|<o:p/, response.body)
    assert_select ".svl-farm a[href=?]", blog_path, text: "Les reportages média"
    assert_select ".svl-farm a[href=?]", root_path(anchor: "boutique"), text: "Commander"
    assert_select ".svl-farm .svl-composition-deferred", text: "Questions fréquentes"
    assert_select ".svl-farm a[href='/questions/']", count: 0
    assert_select "title", text: "Ma ferme | Spiruline Ventoux Luberon"
    assert_select "meta[name=description]", count: 1
    assert_select "link[rel=canonical]", count: 1
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/ferme-local/']"
    assert_select ".ratio-16x9 iframe[src='https://www.youtube.com/embed/Qna81rSlvPQ'][loading=lazy][allowfullscreen]", count: 1
    assert css_select("iframe").first["title"].present?
    assert_select ".svl-farm a[href='https://www.youtube.com/watch?v=Qna81rSlvPQ']", text: "Voir le reportage sur YouTube"

    images = css_select(".svl-farm img")
    assert_equal 3, images.size
    %w[spiru_ferme03.jpg serre02.jpg serre03.jpg].zip(images).each do |filename, image|
      assert_equal ActionController::Base.helpers.asset_path("legacy/#{filename}"), image["src"]
      assert image["alt"].present?
      get image["src"]
      assert_response :success
      assert_equal "image/jpeg", response.media_type
    end
  end

  test "composition links to the farm and canonical tags stay specific to each page" do
    get composition_path
    assert_response :success
    assert_select ".svl-composition-actions a[href=?]", farm_path, text: "le site de production"
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/composition/']", count: 1
    get "/ferme-local"
    assert_response :success
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/ferme-local/']", count: 1
    get consumption_path
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/comment-la-consommer/']", count: 1
  end
end
