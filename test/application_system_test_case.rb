require "test_helper"
require "selenium/webdriver"
require "capybara/selenium/driver"
require "capybara/selenium/driver_specializations/chrome_driver"

# Remove when the Capybara fix for Chrome 158 ships in a gem release.
# https://github.com/teamcapybara/capybara/pull/2868
module ChromeTestStorageReset
  private

  def execute_cdp(command, params = {})
    return super unless command == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    if params.fetch(:storageTypes).split(",").include?("local_storage")
      origin = Capybara.current_session.server.base_url
      super(command, origin: origin, storageTypes: "local_storage")
    end
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend(ChromeTestStorageReset)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # Rails preloads the driver path but does not retain Selenium's browser path.
  chrome = Selenium::WebDriver::Chrome
  finder = Selenium::WebDriver::DriverFinder.new(chrome::Options.new, chrome::Service.new)
  chrome.path = finder.browser_path if finder.browser_path?

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1000 ]
end
