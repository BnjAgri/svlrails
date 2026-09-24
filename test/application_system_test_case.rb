require "test_helper"
require "selenium/webdriver"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # Rails preloads the driver path but does not retain Selenium's browser path.
  chrome = Selenium::WebDriver::Chrome
  finder = Selenium::WebDriver::DriverFinder.new(chrome::Options.new, chrome::Service.new)
  chrome.path = finder.browser_path if finder.browser_path?

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ]
end
