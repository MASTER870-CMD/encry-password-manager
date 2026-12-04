const BRIDGE_URL = 'http://127.0.0.1:47892';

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

  if (message.type === 'CHECK_STATUS') {
    checkStatus()
      .then((res) => sendResponse(res))
      .catch((err) => sendResponse({ ok: false, error: err.message }));
    return true;
  }
});

async function getToken() {
  const { encryToken } = await chrome.storage.local.get(['encryToken']);
  return (encryToken || '').trim();
}

async function checkStatus() {
  const token = await getToken();
  if (!token) return { ok: false, error: 'No pairing token configured' };

  const resp = await fetch(`${BRIDGE_URL}/status`, {
    method: 'GET',
    headers: { 'X-Encry-Token': token }
  });
  return await resp.json();
}

async function handleGetCredentials(domain) {
  const token = await getToken();
  if (!token) return { ok: false, items: [], error: 'Not paired' };

  const resp = await fetch(`${BRIDGE_URL}/credentials?domain=${encodeURIComponent(domain)}`, {
    method: 'GET',
    headers: { 'X-Encry-Token': token }
  });
  return await resp.json();
}

async function handleSaveCredential(payload) {
  const token = await getToken();
  if (!token) {
    return { ok: false, error: 'Open ENCRY Settings -> Copy Browser Extension Token first.' };
  }

  const resp = await fetch(`${BRIDGE_URL}/save-credential`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'X-Encry-Token': token
    },
    body: JSON.stringify(payload)
  });
  return await resp.json();
}
