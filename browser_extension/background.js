const BRIDGE_URL = 'http://127.0.0.1:47892';

async function fetchWithTimeout(url, options = {}, timeoutMs = 3000) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    return await fetch(url, { ...options, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}

// Background sync every 30s + instant sync on tab/window focus.
chrome.runtime.onInstalled.addListener(() => {
  chrome.alarms.create('encrySyncAlarm', { periodInMinutes: 0.5 });
});
chrome.runtime.onStartup.addListener(() => {
  chrome.alarms.create('encrySyncAlarm', { periodInMinutes: 0.5 });
});
chrome.alarms.onAlarm.addListener((alarm) => {
  if (alarm.name === 'encrySyncAlarm') {
    checkStatus().catch(() => {});
  }
});
chrome.tabs.onActivated.addListener(() => {
  checkStatus().catch(() => {});
});
chrome.windows.onFocusChanged.addListener((windowId) => {
  if (windowId !== chrome.windows.WINDOW_ID_NONE) {
    checkStatus().catch(() => {});
  }
});

chrome.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  if (message.type === 'SAVE_CREDENTIAL') {
    handleSaveCredential(message.payload)
      .then((res) => sendResponse(res))
      .catch((err) => sendResponse({ ok: false, error: err.message }));
    return true;
  }

  if (message.type === 'GET_CREDENTIALS') {
    handleGetCredentials(message.domain)
      .then((res) => sendResponse(res))
      .catch((err) => sendResponse({ ok: false, items: [], error: err.message }));
    return true;
  }

  if (message.type === 'CHECK_STATUS' || message.type === 'FORCE_SYNC') {
    checkStatus()
      .then((res) => sendResponse(res))
      .catch((err) => sendResponse({ ok: false, error: err.message }));
    return true;
  }

  if (message.type === 'SET_TOKEN') {
    saveToken(message.token)
      .then(() => checkStatus())
      .then((res) => sendResponse(res))
      .catch((err) => sendResponse({ ok: false, error: err.message }));
    return true;
  }

  if (message.type === 'GET_PAIRED_STATE') {
    getToken()
      .then((token) => sendResponse({ hasToken: Boolean(token) }))
      .catch(() => sendResponse({ hasToken: false }));
    return true;
  }
});

function openKeyDb() {
  return new Promise((resolve, reject) => {
    const req = indexedDB.open('encryKeyStore', 1);
    req.onupgradeneeded = () => {
      const db = req.result;
      if (!db.objectStoreNames.contains('keys')) {
        db.createObjectStore('keys');
      }
    };
    req.onsuccess = () => resolve(req.result);
    req.onerror = () => reject(req.error);
  });
}

async function getOrCreateDeviceKey() {
  const db = await openKeyDb();
  const existing = await new Promise((resolve, reject) => {
    const tx = db.transaction('keys', 'readonly');
    const req = tx.objectStore('keys').get('deviceWrapKey');
    req.onsuccess = () => resolve(req.result || null);
    req.onerror = () => reject(req.error);
  });
  if (existing) {
    db.close();
    return existing;
  }

  // Non-extractable AES-256-GCM key: raw bytes can never be exported by JS/DevTools.
  const newKey = await crypto.subtle.generateKey(
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt']
  );
  await new Promise((resolve, reject) => {
    const tx = db.transaction('keys', 'readwrite');
    tx.objectStore('keys').put(newKey, 'deviceWrapKey');
    tx.oncomplete = () => resolve();
    tx.onerror = () => reject(tx.error);
  });
  db.close();
  return newKey;
}

async function saveToken(rawToken) {
  const token = (rawToken || '').trim();
  await chrome.storage.local.remove(['encryToken']);
  if (!token) {
    await chrome.storage.session.remove(['encryToken']);
    await chrome.storage.local.remove(['encryWrappedToken']);
    await chrome.storage.local.set({ encryPairedOnce: false });
    return;
  }

  const deviceKey = await getOrCreateDeviceKey();
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = await crypto.subtle.encrypt(
    { name: 'AES-GCM', iv },
    deviceKey,
    new TextEncoder().encode(token)
  );
  await chrome.storage.session.set({ encryToken: token });
  await chrome.storage.local.set({
    encryWrappedToken: {
      v: 1,
      iv: Array.from(iv),
      ct: Array.from(new Uint8Array(ct))
    }
  });
}

async function getToken() {
  const { encryToken } = await chrome.storage.session.get(['encryToken']);
  if (encryToken && encryToken.trim()) {
    return encryToken.trim();
  }

  // After browser restart, unwrap the persistent AES-256-GCM token using the non-extractable key.
  const { encryWrappedToken } = await chrome.storage.local.get(['encryWrappedToken']);
  if (!encryWrappedToken || !encryWrappedToken.iv || !encryWrappedToken.ct) {
    return '';
  }

  try {
    const deviceKey = await getOrCreateDeviceKey();
    const pt = await crypto.subtle.decrypt(
      { name: 'AES-GCM', iv: new Uint8Array(encryWrappedToken.iv) },
      deviceKey,
      new Uint8Array(encryWrappedToken.ct)
    );
    const token = new TextDecoder().decode(pt).trim();
    if (token) {
      await chrome.storage.session.set({ encryToken: token });
    }
    return token;
  } catch {
    return '';
  }
}

async function deriveWebCryptoKey(token, saltBytes) {
  const keyMaterial = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(token),
    { name: 'PBKDF2' },
    false,
    ['deriveKey']
  );
  return crypto.subtle.deriveKey(
    {
      name: 'PBKDF2',
      salt: saltBytes,
      iterations: 310000,
      hash: 'SHA-256'
    },
    keyMaterial,
    { name: 'AES-GCM', length: 256 },
    false,
    ['encrypt', 'decrypt']
  );
}

async function encryptCacheData(token, obj) {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const key = await deriveWebCryptoKey(token, salt);
  const data = new TextEncoder().encode(JSON.stringify(obj));
  const ct = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, key, data);
  return {
    v: 2,
    salt: Array.from(salt),
    iv: Array.from(iv),
    ct: Array.from(new Uint8Array(ct))
  };
}

async function decryptCacheData(token, payload) {
  if (!payload || !payload.salt || !payload.iv || !payload.ct) return null;
  const salt = new Uint8Array(payload.salt);
  const iv = new Uint8Array(payload.iv);
  const ct = new Uint8Array(payload.ct);
  const key = await deriveWebCryptoKey(token, salt);
  const plain = await crypto.subtle.decrypt({ name: 'AES-GCM', iv }, key, ct);
  return JSON.parse(new TextDecoder().decode(plain));
}

async function loadVaultCache(token) {
  try {
    const { encryVaultCache } = await chrome.storage.local.get(['encryVaultCache']);
    if (!encryVaultCache) return {};
    return (await decryptCacheData(token, encryVaultCache)) || {};
  } catch {
    return {};
  }
}

async function saveVaultCache(token, cacheMap) {
  const encrypted = await encryptCacheData(token, cacheMap);
  await chrome.storage.local.set({ encryVaultCache: encrypted });
}

async function loadPendingQueue(token) {
  try {
    const { encryPendingQueue } = await chrome.storage.local.get(['encryPendingQueue']);
    if (!encryPendingQueue) return [];
    return (await decryptCacheData(token, encryPendingQueue)) || [];
  } catch {
    return [];
  }
}

async function savePendingQueue(token, list) {
  const encrypted = await encryptCacheData(token, list);
  await chrome.storage.local.set({ encryPendingQueue: encrypted });
}

async function flushPendingSaves(token) {
  const queue = await loadPendingQueue(token);
  if (queue.length === 0) return;

  const remaining = [];
  for (const item of queue) {
    try {
      const resp = await fetch(`${BRIDGE_URL}/save-credential`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'X-Encry-Token': token },
        body: JSON.stringify(item)
      });
      if (!resp.ok) remaining.push(item);
    } catch {
      remaining.push(item);
    }
  }
  await savePendingQueue(token, remaining);
}

function normalizeDomain(d) {
  return (d || '').replace(/^www\./, '').toLowerCase();
}

function domainMatches(host, itemDomain) {
  const h = normalizeDomain(host);
  const d = normalizeDomain(itemDomain);
  if (!h || !d) return false;
  return h === d || h.endsWith(`.${d}`) || d.endsWith(`.${h}`);
}

async function syncAllVaultCredentials(token) {
  const resp = await fetch(`${BRIDGE_URL}/all-credentials`, {
    method: 'GET',
    headers: { 'X-Encry-Token': token }
  });
  if (!resp.ok) return;
  const data = await resp.json();
  if (!data.ok || !Array.isArray(data.items)) return;

  const grouped = {};
  const seen = new Set();
  for (const item of data.items) {
    const dom = normalizeDomain(item.domain);
    if (!dom) continue;
    const idKey = ((item.username || item.phone) || '').trim().toLowerCase();
    const dedupeKey = `${dom}|${idKey}`;
    if (seen.has(dedupeKey)) continue;
    seen.add(dedupeKey);
    grouped[dom] = grouped[dom] || [];
    grouped[dom].push(item);
  }
  await saveVaultCache(token, grouped);
  return data.items.length;
}

async function checkStatus() {
  const token = await getToken();
  if (!token) return { ok: false, error: 'No pairing token configured' };

  try {
    const resp = await fetchWithTimeout(`${BRIDGE_URL}/status`, {
      method: 'GET',
      headers: { 'X-Encry-Token': token }
    });
    const data = await resp.json();
    if (resp.status === 401 || data.error === 'Invalid pairing token') {
      return { ok: false, invalidToken: true, error: 'Invalid pairing token' };
    }
    if (data.ok && data.unlocked) {
      await flushPendingSaves(token);
      const itemCount = await syncAllVaultCredentials(token);
      await chrome.storage.local.set({ encryPairedOnce: true });
      return { ok: true, unlocked: true, paired: true, itemCount };
    }
    return data;
  } catch {
    const { encryPairedOnce } = await chrome.storage.local.get(['encryPairedOnce']);
    if (encryPairedOnce) {
      const pending = await loadPendingQueue(token);
      return {
        ok: true,
        standby: true,
        paired: true,
        pendingCount: pending.length
      };
    }
    return { ok: false, error: 'Open & unlock ENCRY app once to pair this token' };
  }
}

async function handleGetCredentials(domain) {
  const token = await getToken();
  if (!token) return { ok: false, items: [], error: 'Not paired' };

  const cleanDomain = normalizeDomain(domain);
  try {
    // Flush any pending offline saves first so ENCRY and Chrome stay 100% in sync.
    await flushPendingSaves(token);
    const resp = await fetchWithTimeout(`${BRIDGE_URL}/credentials?domain=${encodeURIComponent(cleanDomain)}`, {
      method: 'GET',
      headers: { 'X-Encry-Token': token }
    });
    const data = await resp.json();
    if (resp.status === 401 || data.error === 'Invalid pairing token') {
      return { ok: false, items: [], error: 'Invalid pairing token' };
    }
    if (data.ok && Array.isArray(data.items)) {
      await syncAllVaultCredentials(token);
      await chrome.storage.local.set({ encryPairedOnce: true });
      return data;
    }
  } catch {
    // ENCRY app is closed/offline — serve deduplicated items from token-encrypted cache.
    const { encryPairedOnce } = await chrome.storage.local.get(['encryPairedOnce']);
    if (encryPairedOnce) {
      const cache = await loadVaultCache(token);
      const seen = new Set();
      const cachedItems = [];
      const addUnique = (entry) => {
        const key = `${normalizeDomain(entry.domain)}|${((entry.username || entry.phone) || '').trim().toLowerCase()}`;
        if (!seen.has(key)) {
          seen.add(key);
          cachedItems.push(entry);
        }
      };
      for (const [key, list] of Object.entries(cache)) {
        if (domainMatches(cleanDomain, key) && Array.isArray(list)) {
          list.forEach(addUnique);
        }
      }
      const pending = await loadPendingQueue(token);
      for (const p of pending) {
        if (domainMatches(cleanDomain, p.domain)) addUnique(p);
      }
      return { ok: true, standby: true, items: cachedItems };
    }
  }

  return { ok: false, items: [], error: 'Open ENCRY app to connect' };
}

async function handleSaveCredential(payload) {
  const token = await getToken();
  if (!token) {
    return { ok: false, error: 'Open ENCRY Settings -> Copy Browser Extension Token first.' };
  }

  const cleanDomain = normalizeDomain(payload.domain);
  const credId = ((payload.username || payload.phone) || '').trim().toLowerCase();
  const payloadWithTime = {
    ...payload,
    savedAt: payload.savedAt || new Date().toISOString()
  };
  try {
    const resp = await fetchWithTimeout(`${BRIDGE_URL}/save-credential`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Encry-Token': token
      },
      body: JSON.stringify(payloadWithTime)
    });
    const data = await resp.json();
    if (resp.status === 401 || data.error === 'Invalid pairing token') {
      return { ok: false, error: 'Invalid pairing token' };
    }
    if (data.ok) {
      await syncAllVaultCredentials(token);
      await chrome.storage.local.set({ encryPairedOnce: true });
    }
    return data;
  } catch {
    // ENCRY app is closed — store encrypted in pending queue & cache without duplicates.
    const { encryPairedOnce } = await chrome.storage.local.get(['encryPairedOnce']);
    if (!encryPairedOnce) {
      return { ok: false, error: 'Open ENCRY app once to pair first.' };
    }
    const queue = await loadPendingQueue(token);
    const dedupedQueue = queue.filter((q) => {
      const qDom = normalizeDomain(q.domain);
      const qId = ((q.username || q.phone) || '').trim().toLowerCase();
      return !(qDom === cleanDomain && qId === credId);
    });
    dedupedQueue.push(payloadWithTime);
    await savePendingQueue(token, dedupedQueue);

    const cache = await loadVaultCache(token);
    const existingList = Array.isArray(cache[cleanDomain]) ? cache[cleanDomain] : [];
    const dedupedList = existingList.filter((c) => {
      const cId = ((c.username || c.phone) || '').trim().toLowerCase();
      return cId !== credId;
    });
    dedupedList.push(payloadWithTime);
    cache[cleanDomain] = dedupedList;
    await saveVaultCache(token, cache);

    return { ok: true, queued: true };
  }
}
