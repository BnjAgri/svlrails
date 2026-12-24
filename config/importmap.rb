# Pin npm packages by running ./bin/importmap

pin "application"
pin "storefront_network"
pin "umami"
pin "@hotwired/turbo-rails", to: "turbo.min.js"
pin "@hotwired/stimulus", to: "stimulus.min.js"
pin "@hotwired/stimulus-loading", to: "stimulus-loading.js"
pin_all_from "app/javascript/controllers", under: "controllers"

# Bootstrap ESM and its Popper dependency, served locally by Propshaft.
pin "bootstrap", to: "bootstrap.js"
pin "@popperjs/core", to: "popper.js"
