const tokenInput = document.getElementById('tokenInput');
const saveBtn = document.getElementById('saveBtn');
const autoDetectCheckbox = document.getElementById('autoDetectCheckbox');
const statusBox = document.getElementById('statusBox');

async function refreshStatus() {
  chrome.runtime.sendMessage({ type: 'CHECK_STATUS' }, (resp) => {
    if (resp && resp.ok && resp.unlocked) {
      statusBox.textContent = 'Connected: ENCRY vault is unlocked';
      statusBox.style.color = '#2ecc71';
    } else if (resp && resp.ok && resp.standby) {
      const extra = resp.pendingCount > 0 ? ` (${resp.pendingCount} pending sync)` : '';
      statusBox.textContent = `Standby (ENCRY closed) · AutoFill ready${extra}`;
      statusBox.style.color = '#d4af37';
    } else {
      statusBox.textContent = resp?.error || 'Open ENCRY app to connect';
      statusBox.style.color = '#e67e22';
    }
  });
}

chrome.storage.local.get(['encryToken', 'encryAutoDetect'], ({ encryToken, encryAutoDetect }) => {
  if (encryToken) tokenInput.value = encryToken;
  autoDetectCheckbox.checked = encryAutoDetect !== false;
  refreshStatus();
});

saveBtn.addEventListener('click', async () => {
  await chrome.storage.local.set({
    encryToken: tokenInput.value.trim(),
    encryPairedOnce: false
  });
  refreshStatus();
});

autoDetectCheckbox.addEventListener('change', async () => {
  await chrome.storage.local.set({ encryAutoDetect: autoDetectCheckbox.checked });
});
