/* Loaded release identifier. Update together with pubspec.yaml each release. */
(function () {
  'use strict';
  const localBuild = 31;
  const localVersion = '3.2.0';
  const base = new URL(document.baseURI);
  let checking = false;
  let banner;
  async function refreshApp() {
    // Never clear localStorage, cookies or authentication data.
    try {
      if ('serviceWorker' in navigator) {
        const registrations = await navigator.serviceWorker.getRegistrations();
        await Promise.all(registrations.filter(r => r.scope === base.href && [r.active, r.waiting, r.installing].some(w => w && new URL(w.scriptURL).pathname.endsWith('/flutter_service_worker.js'))).map(r => r.unregister()));
      }
      if ('caches' in window) {
        const keys = await caches.keys();
        await Promise.all(keys.filter(k => ['flutter-app-cache', 'flutter-temp-cache', 'flutter-app-manifest'].includes(k)).map(k => caches.delete(k)));
      }
    } catch (e) { console.warn('KadroKurucu cache refresh:', e); }
    const url = new URL(location.href);
    url.searchParams.set('_kadro_update', String(Date.now()));
    location.replace(url.href);
  }
  function showUpdate(data) {
    if (banner) return;
    banner = document.createElement('aside');
    banner.setAttribute('role', 'status');
    banner.style.cssText = 'position:fixed;z-index:2147483647;bottom:calc(16px + env(safe-area-inset-bottom,0px));left:50%;transform:translateX(-50%);width:min(92vw,440px);box-sizing:border-box;padding:16px;background:#173b2c;color:#fff;border:1px solid #73b38c;border-radius:16px;box-shadow:0 8px 30px #0005;font:14px system-ui,sans-serif';
    const title = document.createElement('strong'); title.textContent = 'Yeni KadroKurucu sürümü hazır';
    const message = document.createElement('p'); message.textContent = 'v' + localVersion + ' → v' + data.version + ' (Build ' + data.build_number + '). Devam etmeden önce açık işlemlerini kaydet.';
    const update = document.createElement('button'); update.textContent = 'Güncelle'; update.style.cssText = 'background:#a4e0b3;color:#143b22;border:0;border-radius:8px;padding:10px 16px;font-weight:700;cursor:pointer';
    update.onclick = () => { if (!window.confirm('Kaydedilmemiş değişiklikler varsa kaybolabilir. Şimdi güncellensin mi?')) return; update.disabled = true; void refreshApp(); };
    const later = document.createElement('button'); later.textContent = 'Daha sonra'; later.style.cssText = 'margin-left:8px;background:transparent;color:white;border:1px solid #a4e0b3;border-radius:8px;padding:9px 12px;cursor:pointer';
    later.onclick = () => { banner.remove(); banner = undefined; snoozeUntil = Date.now() + 15 * 60 * 1000; };
    banner.append(title, message, update, later); document.body.append(banner);
  }
  let snoozeUntil = 0;
  async function check() {
    if (checking || document.hidden || Date.now() < snoozeUntil) return;
    checking = true;
    const abort = new AbortController();
    const timeout = setTimeout(() => abort.abort(), 10000);
    try {
      const url = new URL('version.json', base); url.searchParams.set('_check', String(Date.now()));
      const response = await fetch(url, {cache:'no-store', credentials:'same-origin', signal:abort.signal});
      if (!response.ok) return;
      const data = await response.json();
      const build = Number(data.build_number);
      if (data.app_name === 'kadro_kurucu_app' && typeof data.version === 'string' && /^\d+\.\d+\.\d+(?:[-+][\w.-]+)?$/.test(data.version) && Number.isSafeInteger(build) && build > localBuild) showUpdate(data);
    } catch (_) { /* Offline or rolling deploy: next check retries. */ }
    finally { clearTimeout(timeout); checking = false; }
  }
  setTimeout(check, 4000);
  setInterval(check, 120000);
  window.addEventListener('focus', check);
  document.addEventListener('visibilitychange', check);
})();
