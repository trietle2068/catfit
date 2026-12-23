// CatFit service worker: trang chính lấy bản mới từ mạng trước (để không kẹt bản cũ), mất mạng thì dùng bản đã lưu.
const V='catfit-v1';
const CORE=['./','./index.html','./manifest.webmanifest','./icons/icon-192.png','./icons/icon-512.png','./vendor/supabase-2.49.4.js','./vendor/leaflet-1.9.4.js','./vendor/leaflet-1.9.4.css'];
self.addEventListener('install',e=>{e.waitUntil(caches.open(V).then(c=>c.addAll(CORE)).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(caches.keys().then(ks=>Promise.all(ks.filter(k=>k!==V).map(k=>caches.delete(k)))).then(()=>self.clients.claim()))});
self.addEventListener('fetch',e=>{
  const r=e.request,u=new URL(r.url);
  if(r.method!=='GET')return;
  const same=u.origin===location.origin,font=/fonts\.(googleapis|gstatic)\.com$/.test(u.hostname);
  if(!same&&!font)return; // Supabase, bản đồ, tìm đường: luôn đi thẳng ra mạng
  if(same&&/\/meo-xep-khoi\.html$/.test(u.pathname)){ // trò chơi: lưu riêng, không đè lên trang chính
    e.respondWith(fetch(r).then(res=>{if(res.ok){const c=res.clone();caches.open(V).then(x=>x.put('./meo-xep-khoi.html',c))}return res}).catch(()=>caches.match('./meo-xep-khoi.html').then(h=>h||caches.match('./index.html'))));
    return;
  }
  if(r.mode==='navigate'||(same&&/\/(index\.html)?$/.test(u.pathname))){
    e.respondWith(fetch(r).then(res=>{const c=res.clone();caches.open(V).then(x=>x.put('./index.html',c));return res}).catch(()=>caches.match('./index.html')));
    return;
  }
  e.respondWith(caches.match(r).then(hit=>hit||fetch(r).then(res=>{if(res.ok||res.type==='opaque'){const c=res.clone();caches.open(V).then(x=>x.put(r,c))}return res})));
});
