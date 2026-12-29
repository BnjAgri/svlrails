const endpoint = "https://gateway.umami.is/api/send"
const products = ["SVL-PAIL-S100", "SVL-PAIL-P250", "SVL-COMP-100", "SVL-SPIRATHLON-110"]
const campaigns = {
  utm_source: ["newsletter", "qr", "facebook", "instagram", "google", "flyer", "marche"],
  utm_medium: ["email", "qr", "print", "social", "organic"],
  utm_campaign: ["boutique", "ferme", "marche", "noel", "printemps", "ete", "automne", "hiver"]
}

let pending = Promise.resolve()

function send(payload) {
  const screen = `${window.screen.width}x${window.screen.height}`
  const body = JSON.stringify({ type: "event", payload: { ...payload, screen } })

  // Keep the observed order of funnel steps within the current Turbo document.
  pending = pending.then(() => fetch(endpoint, {
    method: "POST", credentials: "omit", referrerPolicy: "no-referrer", keepalive: true,
    signal: AbortSignal.timeout(3000),
    headers: { "Content-Type": "application/json" },
    body
  })).catch(() => {})
}

let firstLoad = true
let visitAction
let previousPath
let shipping
let homeShopObserver

function trackingDisabled() {
  try {
    return Boolean(localStorage.getItem("umami.disabled"))
  } catch {
    return false
  }
}

function pageContext() {
  const page = document.querySelector("[data-umami-site]")
  if (!page || trackingDisabled()) return

  return { website: page.dataset.umamiSite, hostname: location.hostname, url: page.dataset.path, tag: "browser" }
}

document.addEventListener("turbo:visit", event => { visitAction = event.detail.action })

document.addEventListener("turbo:load", () => {
  homeShopObserver?.disconnect()
  const page = document.querySelector("[data-umami-site]")
  const base = pageContext()
  const initial = firstLoad
  const navigationType = initial && performance.getEntriesByType("navigation")[0]?.type
  const restored = visitAction === "restore" || ["reload", "back_forward"].includes(navigationType)
  const samePage = previousPath === base?.url
  previousPath = base?.url
  visitAction = undefined
  firstLoad = false
  if (!samePage) shipping = undefined
  if (!base) return

  const { added, referrer, event, product } = page.dataset
  if (added) {
    const data = JSON.parse(added)
    if (!products.includes(data.product)) delete data.product
    send({ ...base, name: "add_to_cart", data })
    page.removeAttribute("data-added")
  }
  if (restored || samePage) return

  const url = new URL(base.url, location.origin)
  const query = new URLSearchParams(location.search)
  for (const [key, values] of Object.entries(campaigns)) {
    if (values.includes(query.get(key))) url.searchParams.set(key, query.get(key))
  }
  const view = { ...base, url: url.pathname + url.search }
  if (initial && referrer) view.referrer = referrer
  send(view)
  if (event) {
    const data = products.includes(product) ? { product } : undefined
    send({ ...base, name: event, data })
  }

  const shop = document.querySelector('[data-home-shop="true"]')
  if (shop) {
    homeShopObserver = new IntersectionObserver((entries, observer) => {
      if (!entries.some(entry => entry.isIntersecting && entry.intersectionRect.height > 0) || !shop.isConnected) return

      observer.disconnect()
      if (!trackingDisabled()) send({ ...base, name: "home_shop_view" })
    })
    homeShopObserver.observe(shop)
  }
})

document.addEventListener("click", event => {
  if (!event.target.closest("[data-home-shop-click]")) return

  const base = pageContext()
  if (base?.url === "/") send({ ...base, name: "home_shop_click" })
})

document.addEventListener("svl:shipping", event => {
  const base = pageContext()
  const mode = event.detail === "relay" ? "pickup" : event.detail
  if (base?.url !== "/commande" || shipping === mode || !["home", "pickup"].includes(mode)) return

  shipping = mode
  send({ ...base, name: "select_shipping", data: { mode } })
})

document.addEventListener("svl:pickup", event => {
  const base = pageContext()
  const mode = event.detail
  if (base?.url !== "/commande" || !["relay", "locker"].includes(mode)) return

  send({ ...base, name: "select_pickup_point", data: { mode } })
})
