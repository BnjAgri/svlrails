self.addEventListener("activate", (event) => {
  event.waitUntil(self.clients.claim())
})

self.addEventListener("fetch", (event) => {
  const request = event.request
  if (request.mode !== "navigate" || new URL(request.url).origin !== self.location.origin) return

  // Keep the original request, including redirects to Stripe. Never replay a form.
  event.respondWith(fetch(request).catch(() => {
    const message = request.method === "GET"
      ? "Cette page n’a pas pu être chargée. Rétablissez votre connexion puis réessayez."
      : "Le résultat de votre action n’a pas pu être vérifié. Rétablissez votre connexion et vérifiez votre panier ou votre suivi de commande avant de recommencer."

    return new Response(`<!doctype html>
      <html lang="fr">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1">
          <title>Connexion indisponible | Spiruline Ventoux Luberon</title>
          <style>
            body { margin: 3rem auto; padding: 0 1rem; max-width: 32rem; font: 1.125rem/1.5 system-ui, sans-serif; color: #004442; }
            a { color: inherit; }
          </style>
        </head>
        <body>
          <main>
            <h1>Connexion indisponible</h1>
            <p>${message}</p>
            <a href="/">Revenir à l’accueil</a>
          </main>
        </body>
      </html>`, {
      status: 503,
      headers: {
        "Content-Type": "text/html; charset=utf-8",
        "Cache-Control": "no-store",
        "Content-Security-Policy": "default-src 'none'; style-src 'unsafe-inline'",
        "X-Robots-Tag": "noindex"
      }
    })
  }))
})
