const tokenInput = document.getElementById('tokenInput');
const saveBtn = document.getElementById('saveBtn');
const autoDetectCheckbox = document.getElementById('autoDetectCheckbox');
const statusBox = document.getElementById('statusBox');
const pairSection = document.getElementById('pairSection');
const rePairBtn = document.getElementById('rePairBtn');
const refreshBtn = document.getElementById('refreshBtn');

let forceShowPair = false;

function updatePairVisibility(isPaired) {
  if (isPaired && !forceShowPair) {
    pairSection.style.display = 'none';
    rePairBtn.style.display = 'inline-flex';
  } else {
    pairSection.style.display = 'block';
    rePairBtn.style.display = 'none';
  }
}

async function refreshStatus(isManual = false) {
  if (isManual) {
    statusBox.textContent = 'Syncing with ENCRY...';
    statusBox.style.color = '#d4af37';
  }
  chrome.runtime.sendMessage({ type: isManual ? 'FORCE_SYNC' : 'CHECK_STATUS' }, (resp) => {
    if (resp && resp.ok && resp.unlocked) {
      forceShowPair = false;
      updatePairVisibility(true);
      const countText = typeof resp.itemCount === 'number' ? ` (${resp.itemCount} items)` : '';
      statusBox.textContent = `Connected: ENCRY vault is unlocked & synced${countText}`;
      statusBox.style.color = '#2ecc71';
    } else if (resp && resp.ok && resp.standby) {
      forceShowPair = false;
      updatePairVisibility(true);
      const extra = resp.pendingCount > 0 ? ` (${resp.pendingCount} pending sync)` : '';
      statusBox.textContent = `Standby (ENCRY closed) · AutoFill & Save ready${extra}`;
      statusBox.style.color = '#d4af37';
    } else {
      updatePairVisibility(false);
      statusBox.textContent = resp?.error || 'Open ENCRY app to connect';
      statusBox.style.color = '#e67e22';
    }
  });
}

refreshBtn.addEventListener('click', () => refreshStatus(true));

// Remove any legacy plaintext token from disk; pairing is wrapped by non-extractable WebCrypto key.
chrome.storage.local.remove(['encryToken']);
Promise.all([
  new Promise((resolve) =>
    chrome.runtime.sendMessage({ type: 'GET_PAIRED_STATE' }, (r) => resolve(r || { hasToken: false }))
  ),
  chrome.storage.local.get(['encryAutoDetect', 'encryPairedOnce'])
]).then(([paired, local]) => {
  autoDetectCheckbox.checked = local.encryAutoDetect !== false;
  updatePairVisibility(Boolean(local.encryPairedOnce && paired.hasToken));
  refreshStatus();
});

rePairBtn.addEventListener('click', () => {
  forceShowPair = true;
  updatePairVisibility(false);
});

saveBtn.addEventListener('click', async () => {
  forceShowPair = false;
  await chrome.storage.local.set({ encryPairedOnce: false });
  chrome.runtime.sendMessage({ type: 'SET_TOKEN', token: tokenInput.value.trim() }, () => {
    tokenInput.value = '';
    refreshStatus();
  });
});

autoDetectCheckbox.addEventListener('change', async () => {
  await chrome.storage.local.set({ encryAutoDetect: autoDetectCheckbox.checked });
});
