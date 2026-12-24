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
let delivery

document.addEventListener("turbo:load", () => {
  const page = document.querySelector("[data-umami-site]")
  const initial = firstLoad
  firstLoad = false
  delivery = null
  if (!page) return

  const { umamiSite: website, path, added, referrer } = page.dataset
  const url = new URL(path, location.origin)
  const query = new URLSearchParams(location.search)
  for (const [key, values] of Object.entries(campaigns)) {
    if (values.includes(query.get(key))) url.searchParams.set(key, query.get(key))
  }
  const base = { website, hostname: location.hostname, url: path, tag: "browser" }
  const view = { ...base, url: url.pathname + url.search }
  if (initial && referrer) view.referrer = referrer
  if (added) {
    send({ ...base, name: "add_to_cart", data: { product: products.includes(added) ? added : "product" } })
    page.removeAttribute("data-added")
  }
  send(view)
})

document.addEventListener("svl:delivery", event => {
  const page = document.querySelector("[data-umami-site]")
  const mode = event.detail
  if (page?.dataset.path !== "/commande" || delivery === mode || !["home", "relay", "locker"].includes(mode)) return

  delivery = mode
  send({ website: page.dataset.umamiSite, hostname: location.hostname, url: "/commande",
    tag: "browser", name: "select_delivery", data: { mode } })
})
