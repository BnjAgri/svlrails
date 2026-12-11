const serviceWorkerPath = document.querySelector('meta[name="svl-service-worker"]')?.content
const installed = window.matchMedia("(display-mode: standalone)").matches || navigator.standalone === true

if (installed && serviceWorkerPath && "serviceWorker" in navigator && window.isSecureContext) {
  navigator.serviceWorker.register(serviceWorkerPath).catch((error) => {
    console.warn("Le service worker SVL n’a pas pu démarrer.", error)
  })
}

document.addEventListener("turbo:fetch-request-error", (event) => {
  let notice = document.getElementById("network-error")
  if (!notice) {
    notice = document.createElement("div")
    notice.id = "network-error"
    notice.className = "alert alert-warning fixed-bottom mx-3 mx-md-auto mb-3 col-md-8 col-lg-6"
    notice.setAttribute("role", "alert")
    document.body.append(notice)
  }

  notice.textContent = event.detail.request.isSafe
    ? "Cette page n’a pas pu être chargée. Vérifiez votre connexion puis réessayez."
    : "Le résultat de votre action n’a pas pu être vérifié. Rétablissez votre connexion et vérifiez votre panier ou votre suivi de commande avant de recommencer."
})
