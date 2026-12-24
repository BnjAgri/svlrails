require "minitest/mock"

module UmamiBrowser
  def simulate_umami
    browser = page.driver.browser
    script = browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)
      const originalFetch = window.fetch
      window.metrics = []
      window.fetch = (url, options) => {
        if (String(url).startsWith("https://gateway.umami.is/")) {
          const payload = JSON.parse(options.body).payload
          window.metrics.push(payload)
          if (payload.name === "add_to_cart" && window.holdCartEvent) {
            return new Promise(resolve => { window.releaseCartEvent = resolve })
          }
          return Promise.reject(new Error("offline"))
        }
        return originalFetch(url, options)
      }
    JS
    UmamiJob.stub(:website, "fixture") { yield }
  ensure
    browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]) if script
  end
end
