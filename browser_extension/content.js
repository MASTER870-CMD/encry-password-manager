(() => {
  const BANNER_ID = 'encry-save-prompt-banner';
  let lastPromptKey = '';

  function findIdentifierInput(container, passwordInput) {
    const scope = container || document;
    const candidates = Array.from(
      scope.querySelectorAll('input[type="email"], input[type="tel"], input[type="text"], input:not([type])')
    ).filter((el) => el !== passwordInput && el.offsetParent !== null && el.value.trim().length > 0);

    const priority = candidates.find((el) => {
      const hint = `${el.name} ${el.id} ${el.autocomplete} ${el.placeholder}`.toLowerCase();
      return /email|user|login|account|phone|mobile|tel/.test(hint);
    });
    return priority || candidates[0] || null;
  }

  function extractCredential(container) {
    const scope = container || document;
    const pwInputs = Array.from(scope.querySelectorAll('input[type="password"]')).filter(
      (el) => el.value && el.value.length >= 4
    );
    if (pwInputs.length === 0) return null;

    const passwordInput = pwInputs[pwInputs.length - 1];
    const idInput = findIdentifierInput(scope, passwordInput);
    if (!idInput) return null;

    const rawId = idInput.value.trim();
    const isPhone = idInput.type === 'tel' || /^\+?[0-9\s\-()]{7,16}$/.test(rawId);
    const domain = window.location.hostname.replace(/^www\./, '');
    const serviceName = domain.split('.')[0]
      ? domain.split('.')[0].charAt(0).toUpperCase() + domain.split('.')[0].slice(1)
      : domain;

    return {
      serviceName,
      domain,
      username: isPhone ? '' : rawId,
      phone: isPhone ? rawId : '',
      password: passwordInput.value,
      notes: `Saved from ${window.location.origin}`
    };
  }

  function showSavePrompt(cred) {
    const key = `${cred.domain}:${cred.username}:${cred.phone}:${cred.password}`;
    if (key === lastPromptKey) return;
    lastPromptKey = key;

    const existing = document.getElementById(BANNER_ID);
    if (existing) existing.remove();

    const banner = document.createElement('div');
    banner.id = BANNER_ID;
    banner.style.cssText = `
      position: fixed;
      top: 18px;
      right: 18px;
      z-index: 2147483647;
      background: #141414;
      color: #ffffff;
      border: 1px solid #d4af37;
      border-radius: 14px;
      padding: 16px 18px;
      width: 330px;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      box-shadow: 0 14px 36px rgba(0,0,0,0.65);
    `;

    banner.innerHTML = `
      <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:8px;">
        <strong style="font-size:14px;color:#d4af37;">Save password in ENCRY?</strong>
        <button id="encry-close-btn" style="background:none;border:none;color:#888;cursor:pointer;font-size:16px;">✕</button>
      </div>
      <div style="font-size:12px;color:#bbb;margin-bottom:12px;word-break:break-all;">
        <div><b>${cred.serviceName}</b> (${cred.domain})</div>
        <div>${cred.username || cred.phone}</div>
      </div>
      <div style="display:flex;gap:8px;justify-content:flex-end;">
        <button id="encry-dismiss-btn" style="background:#242424;color:#ccc;border:1px solid #333;border-radius:8px;padding:7px 12px;cursor:pointer;font-size:12px;">Not now</button>
        <button id="encry-save-btn" style="background:#d4af37;color:#111;border:none;border-radius:8px;padding:7px 14px;cursor:pointer;font-weight:700;font-size:12px;">Save</button>
      </div>
    `;

    document.documentElement.appendChild(banner);

    const removeBanner = () => banner.remove();
    banner.querySelector('#encry-close-btn').addEventListener('click', removeBanner);
    banner.querySelector('#encry-dismiss-btn').addEventListener('click', removeBanner);
    banner.querySelector('#encry-save-btn').addEventListener('click', () => {
      const saveBtn = banner.querySelector('#encry-save-btn');
      saveBtn.textContent = 'Saving...';
      saveBtn.disabled = true;

      chrome.runtime.sendMessage({ type: 'SAVE_CREDENTIAL', payload: cred }, (resp) => {
        if (resp && resp.ok) {
          saveBtn.textContent = 'Saved!';
          saveBtn.style.background = '#2ecc71';
          setTimeout(removeBanner, 1200);
        } else {
          saveBtn.textContent = 'Open ENCRY';
          saveBtn.style.background = '#e74c3c';
          saveBtn.style.color = '#fff';
          saveBtn.disabled = false;
        }
      });
    });
  }

  document.addEventListener(
    'submit',
    (e) => {
      chrome.storage.local.get(['encryAutoDetect'], ({ encryAutoDetect }) => {
        if (encryAutoDetect === false) return;
        const cred = extractCredential(e.target);
        if (cred) showSavePrompt(cred);
      });
    },
    true
  );
})();
