// Keeps the page itself on the phone, so the app opens fast and also without a connection.
// Jobs, CVs and sign-in are never stored here.
const C = 'northlane-2', SHELL = ['index.html', 'manifest.webmanifest', 'img/ocean.jpg', 'img/aurora.jpg', 'icons/192.png'];
addEventListener('install', e => e.waitUntil(caches.open(C).then(c => c.addAll(SHELL)).then(() => skipWaiting())));
addEventListener('activate', e => e.waitUntil(caches.keys().then(k => Promise.all(k.filter(x => x.startsWith('northlane-') && x !== C).map(x => caches.delete(x)))).then(() => clients.claim())));
addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin || !u.href.startsWith(registration.scope)) return;
  const page = e.request.mode === 'navigate', key = page ? 'index.html' : e.request;
  const net = fetch(e.request);
  e.waitUntil(net.then(r => { if (!r.ok || page && !/html/.test(r.headers.get('content-type') || '')) return; const copy = r.clone(); return caches.open(C).then(c => c.put(key, copy)); }).catch(() => {}));
  if (page) { // newest page first, the kept one after 4 seconds or without a connection
    const kept = () => caches.match('index.html');
    e.respondWith(Promise.race([net, new Promise((r, n) => setTimeout(n, 4000))]).catch(async () => (await kept()) || net));
  } else e.respondWith(caches.match(e.request).then(r => r || net));
});
