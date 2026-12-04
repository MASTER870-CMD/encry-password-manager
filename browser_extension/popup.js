const tokenInput = document.getElementById('tokenInput');
const saveBtn = document.getElementById('saveBtn');
const autoDetectCheckbox = document.getElementById('autoDetectCheckbox');
const statusBox = document.getElementById('statusBox');
const pairSection = document.getElementById('pairSection');
const rePairBtn = document.getElementById('rePairBtn');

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

async function refreshStatus() {
  chrome.runtime.sendMessage({ type: 'CHECK_STATUS' }, (resp) => {
    if (resp && resp.ok && resp.unlocked) {
      forceShowPair = false;
      updatePairVisibility(true);
      statusBox.textContent = 'Connected: ENCRY vault is unlocked & synced';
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

chrome.storage.local.get(['encryToken', 'encryAutoDetect', 'encryPairedOnce'], ({ encryToken, encryAutoDetect, encryPairedOnce }) => {
  if (encryToken) tokenInput.value = encryToken;
  autoDetectCheckbox.checked = encryAutoDetect !== false;
  updatePairVisibility(Boolean(encryPairedOnce));
  refreshStatus();
});

rePairBtn.addEventListener('click', () => {
  forceShowPair = true;
  updatePairVisibility(false);
});

saveBtn.addEventListener('click', async () => {
  forceShowPair = false;
  await chrome.storage.local.set({
    encryToken: tokenInput.value.trim(),
    encryPairedOnce: false
  });
  refreshStatus();
});

autoDetectCheckbox.addEventListener('change', async () => {
  await chrome.storage.local.set({ encryAutoDetect: autoDetectCheckbox.checked });
});
