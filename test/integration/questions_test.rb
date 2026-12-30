require "test_helper"

class QuestionsTest < ActionDispatch::IntegrationTest
  test "FAQ serves the static editorial and delivery answers" do
    assert_equal "/questions/", questions_path
    get questions_path
    assert_response :success
    assert_select "body.svl-public"
    assert_select "nav a[href=?][aria-current=page]", questions_path, text: "Des questions ?"
    assert_select "footer.svl-footer"
    assert_select "h1", count: 1, text: "Questions - Réponses"
    assert_select ".svl-questions h3", count: 0
    assert_select ".svl-questions .svl-composition-subtitle", text: "Tout savoir sur ma spiruline"
    assert_equal [
      "Combien de temps puis-je conserver ma spiruline ?",
      "Pourquoi deux spirulines de deux fermes différentes n’ont-elles rien à voir ?",
      "Où retrouver vos produits ?",
      "Pourquoi ai-je choisi Mondial Relay ?",
      "Puis-je acheter un pot de spiruline en ligne ?",
      "Pourquoi ne proposez-vous pas de gélules ?",
      "On peut visiter ?"
    ], css_select(".svl-questions h2").map(&:text)
    assert_select ".svl-questions-answer", count: 7
    assert_select "#question-2 + .svl-questions-answer", text: /d’avril à fin septembre/
    assert_select "#question-conservation + .svl-questions-answer p", text: /deux ans après sa récolte.*date de durabilité minimale/
    assert_select "#mondial-relay + .svl-questions-answer", text: /5 jours calendaires.*60 € d’achat après remise.*5,90 €/m
    assert_select "#mondial-relay + .svl-questions-answer p", text: /exactement quatre sachets de paillettes de 100[[:space:]]g.*même avec d’autres produits/
    assert_equal [ "24 h/24 et 7 j/7", "Livraison à 3,50 €", "La livraison en Point Relais ou Locker est offerte dès 60 € d’achat après remise." ],
      css_select("#mondial-relay + .svl-questions-answer strong").map(&:text)
    assert_select "section[aria-labelledby=mondial-relay] a[href=?]", shop_path, text: "Voir la boutique"
    assert_select "#question-1 + .svl-questions-answer", text: /privilégiez toujours la spiruline française en paillettes/
    assert_select ".svl-questions-answer strong", text: "Deux boulangeries ne produiront jamais le même pain."
    assert_select ".svl-questions a[href=?]", composition_path, text: "composition spiruline"
    assert_select ".svl-questions a[href=?]", farm_path, text: "ma ferme"
    assert_select ".svl-questions a[href=?]", shop_path, text: "la boutique de la ferme", count: 2
    assert_select "#question-4 + .svl-questions-answer a[href=?]", stockists_path, text: "Voir les points de vente"
    assert_select "#question-5 + .svl-questions-answer", text: /pot de 250 g.*Duo de la Ferme/
    assert_select ".svl-questions-contact a[href='mailto:spirulineventoux@gmail.com']", text: "spirulineventoux@gmail.com"
    assert_select ".svl-questions .svl-composition-deferred", text: "D'autres questions ?"
    assert_select ".svl-questions details, .svl-questions .collapse, .svl-questions [hidden], .svl-questions [data-controller]", count: 0
    assert_no_match(/Banaste|la-banaste|Tout en Bio|content__hover|data-et-multi-view|\[\/?et_pb_|<o:p/, response.body)
    assert_select "title", text: "Des questions ? | Spiruline Ventoux Luberon"
    assert_select "meta[name=description]", count: 1
    assert_select "link[rel=canonical]", count: 1
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/questions/']"

    images = css_select(".svl-questions img")
    assert_equal 8, images.size
    %w[Q_illust.png conservation-2-ans.webp Q_gout.png Packaging12-228x185-1.png retrait-colis-locker.webp boites.jpg Q_paillettes02.png Q_visite.png].zip(images).each do |filename, image|
      assert_equal ActionController::Base.helpers.asset_path("legacy/#{filename}"), image["src"]
      assert image["alt"].present?
      get image["src"]
      assert_response :success
      assert_equal Rack::Mime.mime_type(File.extname(filename)), response.media_type
    end
  end

  test "deferred FAQ links are activated and canonicals stay specific to each page" do
    [ [ consumption_path, "Des questions ?" ], [ farm_path, "Questions fréquentes" ] ].each do |path, label|
      get path
      assert_response :success
      assert_select ".svl-composition-actions a[href=?]", questions_path, text: label
      assert_select "link[rel=canonical]", count: 1
      assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/questions/']", count: 0
    end
    get "/questions"
    assert_response :success
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/questions/']", count: 1
    get root_path
    assert_select "link[rel=canonical]", count: 1
    assert_select "link[rel=canonical][href='https://www.spiruline-ventoux-luberon.fr/']", count: 1
  end
end
