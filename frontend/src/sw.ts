/// <reference lib="webworker" />

declare const self: ServiceWorkerGlobalScope & {
  __WB_MANIFEST: Array<{ url: string; revision: string | null }>
}

const CACHE_NAME = 'chapyar-offline-v3'
const SHARE_DB_NAME = 'printserver-share-db'
const SHARE_STORE_NAME = 'shared-files'

// Manifest entries injected by vite-plugin-pwa (all JS, CSS, HTML, fonts, icons)
const precacheEntries = self.__WB_MANIFEST || []

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches
      .open(CACHE_NAME)
      .then(async (cache) => {
        const urls = Array.from(new Set(['/', '/index.html', ...precacheEntries.map((e) => e.url)]))
        await Promise.all(
          urls.map((u) =>
            cache.add(u).catch(() => {
              // Ignore individual precache failures so install never aborts
            })
          )
        )
      })
      .then(() => self.skipWaiting())
  )
})

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(keys.filter((k) => k !== CACHE_NAME).map((k) => caches.delete(k)))
      )
      .then(() => self.clients.claim())
  )
})

function openShareDb(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open(SHARE_DB_NAME, 1)
    req.onupgradeneeded = () => {
      const db = req.result
      if (!db.objectStoreNames.contains(SHARE_STORE_NAME)) {
        db.createObjectStore(SHARE_STORE_NAME, { autoIncrement: true })
      }
    }
    req.onsuccess = () => resolve(req.result)
    req.onerror = () => reject(req.error)
  })
}

async function saveSharedFiles(files: File[]): Promise<void> {
  const db = await openShareDb()
  await new Promise<void>((resolve, reject) => {
    const tx = db.transaction(SHARE_STORE_NAME, 'readwrite')
    const store = tx.objectStore(SHARE_STORE_NAME)
    for (const f of files) {
      store.add(f)
    }
    tx.oncomplete = () => resolve()
    tx.onerror = () => reject(tx.error)
  })
  db.close()
}

self.addEventListener('fetch', (event) => {
  const url = new URL(event.request.url)

  // Intercept Web Share Target POST (from WhatsApp, Telegram, Gallery, File Manager)
  if (event.request.method === 'POST' && url.pathname === '/share-target') {
    event.respondWith(
      (async () => {
        try {
          const formData = await event.request.formData()
          const incoming = formData.getAll('files').filter((x): x is File => x instanceof File && x.size > 0)

          if (incoming.length === 0) {
            const title = formData.get('title')?.toString() || ''
            const text = formData.get('text')?.toString() || ''
            const sharedUrl = formData.get('url')?.toString() || ''
            const combined = [title, text, sharedUrl].filter(Boolean).join('\n\n').trim()
            if (combined) {
              const txtFile = new File([combined], `shared-text-${Date.now()}.txt`, {
                type: 'text/plain; charset=utf-8'
              })
              incoming.push(txtFile)
            }
          }

          if (incoming.length > 0) {
            await saveSharedFiles(incoming)
          }
        } catch {
          // Ignore malformed share payloads
        }
        return Response.redirect('/?shared=1', 303)
      })()
    )
    return
  }

  // Never cache API or SignalR requests
  if (url.pathname.startsWith('/api') || url.pathname.startsWith('/hubs') || event.request.method !== 'GET') {
    return
  }

  // Only handle same-origin app shell & assets
  if (url.origin !== self.location.origin) {
    return
  }

  // Navigation requests: network-first, fallback to cached index.html when offline
  if (event.request.mode === 'navigate') {
    event.respondWith(
      fetch(event.request)
        .then((response) => {
          const copy = response.clone()
          caches.open(CACHE_NAME).then((cache) => cache.put('/index.html', copy))
          return response
        })
        .catch(async () => {
          const cached = (await caches.match('/index.html')) || (await caches.match('/'))
          return cached || new Response('آفلاین', { status: 503 })
        })
    )
    return
  }

  // Static assets (JS, CSS, fonts, SVG, manifest): cache-first with runtime caching
  event.respondWith(
    caches.match(event.request).then((cached) => {
      if (cached) return cached
      return fetch(event.request).then((response) => {
        if (response.ok) {
          const copy = response.clone()
          caches.open(CACHE_NAME).then((cache) => cache.put(event.request, copy))
        }
        return response
      })
    })
  )
})
