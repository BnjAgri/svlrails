require "test_helper"

class ConsumptionTest < ActionDispatch::IntegrationTest
  test "historical consumption URL serves the public page with safe markup and local responsive assets" do
    assert_equal "/comment-la-consommer/", consumption_path
    get consumption_path
    assert_response :success
    assert_select "body.svl-public"
    assert_select "header.svl-header nav a[href=?][aria-current=page]", consumption_path
    assert_select "footer.svl-footer"
    assert_select "h1", count: 1, text: "Comment la consommer ?"
    assert_select ".svl-consumption h3", count: 0
    assert_select ".svl-consumption-subtitle", text: "N'oubliez pas, une cuillère par jour"
    assert_select ".svl-consumption h2", count: 2
    assert_select ".svl-consumption-recommendations li", count: 5
    assert_select ".svl-consumption-recommendations li strong", count: 5
    assert_select ".svl-consumption .svl-composition-card__body strong", text: "une cuillère à café bien remplie"
    assert_select ".svl-consumption .svl-composition-card__body strong", text: "démarrer sa cure à demi dose,"
    assert_select ".svl-consumption a[href=?]", composition_path(anchor: "cible-spirathlon")
    assert_select ".svl-consumption a[href=?]", root_path(anchor: "boutique"), text: "Commander"
    assert_select ".svl-consumption a[href=?]", questions_path, text: "Des questions ?"
    assert_select "title", text: "Comment la consommer ? | Spiruline Ventoux Luberon"
    assert_select "meta[name=description]", count: 1
    assert_select "link[rel=canonical]", count: 1
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/comment-la-consommer/']"
    assert_no_match(/\[\/?et_pb_|<o:p/, response.body)

    asset_path = ActionController::Base.helpers.method(:asset_path)
    assert_select ".svl-consumption img", count: 3
    assert_select "picture source[srcset=?][media='(max-width: 991.98px)'][width='270'][height='158']", asset_path.call("legacy/spiru_conso_compote_tablet.jpg")
    assert_select "picture img[src=?][width='270'][height='353']", asset_path.call("legacy/spiru_conso_compote.jpg")
    css_select(".svl-consumption img").each { |image| assert image["alt"].present? }
    %w[morning.png spiru_conso_compote.jpg spiru_conso_compote_tablet.jpg conso_verre.png].each do |filename|
      get asset_path.call("legacy/#{filename}")
      assert_response :success
      assert_equal filename.end_with?(".png") ? "image/png" : "image/jpeg", response.media_type
    end
  end

  test "composition links to consumption and keeps its own canonical" do
    get composition_path
    assert_response :success
    assert_select ".svl-composition-actions a[href=?]", consumption_path, text: "COMMENT LA CONSOMMER ?"
    assert_select "link[rel=canonical]", count: 1
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/composition/']"
    get "/comment-la-consommer"
    assert_response :success
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/comment-la-consommer/']", count: 1
    get root_path
    assert_select "link[rel=canonical]", count: 1
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/']", count: 1
  end
end
