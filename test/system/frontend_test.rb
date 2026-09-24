require "application_system_test_case"

class FrontendTest < ApplicationSystemTestCase
  test "Bootstrap and Stimulus work on the public homepage" do
    visit root_url
    assert_selector "h1", text: "svlrails"

    # Exercise the real ES modules without adding demo controls to the homepage.
    page.execute_script <<~JS
      const fixture = document.createElement("div")
      fixture.innerHTML = '<div data-controller="hello"></div><button class="btn btn-primary" data-bs-toggle="collapse" data-bs-target="#bootstrap-check">Toggle Bootstrap</button><div id="bootstrap-check" class="collapse">Bootstrap works</div>'
      document.querySelector("main").appendChild(fixture)
    JS
    assert_selector '[data-controller="hello"]', text: "Hello World!"
    assert_equal "rgb(13, 110, 253)", page.evaluate_script('getComputedStyle(document.querySelector(".btn-primary")).backgroundColor')
    click_button "Toggle Bootstrap"
    assert_selector "#bootstrap-check.show", text: "Bootstrap works"
  end
end
