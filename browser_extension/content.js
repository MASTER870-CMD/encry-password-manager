(() => {
  const BANNER_ID = 'encry-save-prompt-banner';
  const DROPDOWN_ID = 'encry-autofill-dropdown';
  const BADGE_CLASS = 'encry-field-badge';
  const LOGO_URL = chrome.runtime.getURL('icons/icon48.png');
  let lastPromptKey = '';
  let hideTimer = null;

  function setNativeValue(input, value) {
    if (!input) return;
    const setter = Object.getOwnPropertyDescriptor(window.HTMLInputElement.prototype, 'value')?.set;
    if (setter) {
      setter.call(input, value);
    } else {
      input.value = value;
    }
    input.dispatchEvent(new Event('input', { bubbles: true }));
    input.dispatchEvent(new Event('change', { bubbles: true }));
  }

  function isVisibleElement(el) {
    if (!el || !document.body.contains(el)) return false;
    if (el.offsetParent === null) return false;
    const style = window.getComputedStyle(el);
    if (style.display === 'none' || style.visibility === 'hidden' || parseFloat(style.opacity) === 0) {
      return false;
    }
    const r = el.getBoundingClientRect();
    return r.width >= 40 && r.height >= 16 && r.bottom > 0 && r.top < window.innerHeight;
  }

  function isEmailOrLoginInput(el) {
    if (!isVisibleElement(el) || el.tagName !== 'INPUT') return false;
    if (el.disabled || el.readOnly) return false;

    const type = (el.type || 'text').toLowerCase();
    const role = (el.getAttribute('role') || '').toLowerCase();
    const hint = `${el.name} ${el.id} ${el.autocomplete} ${el.placeholder} ${el.getAttribute('aria-label') || ''}`.toLowerCase();


    if (type === 'search' || role === 'searchbox' || role === 'combobox') return false;
    if (/\b(search|filter|query|find|lookup)\b/.test(hint)) return false;

    if (type === 'password' || type === 'email') return true;
    if (!['text', 'tel'].includes(type)) return false;

    const isLoginHint = /\b(email|e-mail|username|user_name|userid|login|account|identifier|phone|mobile)\b/.test(hint);
    if (!isLoginHint) return false;

    // Require either a password field nearby or explicit login/email autocomplete.
    const scope = el.form || document;
    const hasPasswordNearby = Boolean(scope.querySelector('input[type="password"]'));
    const hasLoginAutocomplete = ['username', 'email', 'tel'].includes((el.autocomplete || '').toLowerCase());
    return hasPasswordNearby || hasLoginAutocomplete;
  }

  function removeDropdown() {
    const existing = document.getElementById(DROPDOWN_ID);
    if (existing) existing.remove();
  }

  function showAutofillDropdown(targetInput, badgeEl) {
    clearTimeout(hideTimer);
    const domain = window.location.hostname.replace(/^www\./, '');

    chrome.runtime.sendMessage({ type: 'GET_CREDENTIALS', domain }, (resp) => {
      removeDropdown();
      const rect = targetInput.getBoundingClientRect();
      const dropdown = document.createElement('div');
      dropdown.id = DROPDOWN_ID;
      dropdown.style.cssText = `
        position: fixed;
        top: ${Math.min(rect.bottom + 6, window.innerHeight - 220)}px;
        left: ${Math.max(12, Math.min(rect.left, window.innerWidth - 310))}px;
        width: ${Math.max(260, Math.min(rect.width, 340))}px;
        max-height: 240px;
        overflow-y: auto;
        z-index: 2147483647;
        background: #141418;
        color: #ffffff;
        border: 1px solid #2c2c36;
        border-radius: 12px;
        box-shadow: 0 14px 34px rgba(0,0,0,0.55);
        font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
        padding: 6px;
        animation: encryFadeIn 0.16s ease;
      `;

      const header = document.createElement('div');
      header.style.cssText = 'display:flex;align-items:center;gap:8px;padding:6px 8px;border-bottom:1px solid #24242c;margin-bottom:4px;font-size:11.5px;color:#d4af37;font-weight:600;';
      header.innerHTML = `<img src="${LOGO_URL}" style="width:16px;height:16px;border-radius:4px;" /> <span>ENCRY Accounts (${domain})</span>`;
      dropdown.appendChild(header);

      const items = (resp && resp.ok && Array.isArray(resp.items)) ? resp.items : [];
      if (items.length === 0) {
        const empty = document.createElement('div');
        empty.style.cssText = 'padding:10px 8px;font-size:12px;color:#999;';
        empty.textContent = resp?.ok ? 'No saved accounts for this site yet.' : 'Unlock ENCRY & pair token in extension popup.';
        dropdown.appendChild(empty);
      } else {
        items.forEach((item) => {
          const row = document.createElement('button');
          row.type = 'button';
          row.style.cssText = `
            width: 100%;
            text-align: left;
            background: transparent;
            border: none;
            color: #fff;
            padding: 8px 10px;
            border-radius: 8px;
            cursor: pointer;
            display: flex;
            flex-direction: column;
            gap: 2px;
          `;
          row.innerHTML = `
            <span style="font-size:13px;font-weight:600;">${item.serviceName}</span>
            <span style="font-size:11.5px;color:#a0a0ab;">${item.username || item.phone}</span>
          `;
          row.addEventListener('mouseenter', () => { row.style.background = '#23232c'; });
          row.addEventListener('mouseleave', () => { row.style.background = 'transparent'; });
          row.addEventListener('click', () => {
            const isPasswordField = (targetInput.type || '').toLowerCase() === 'password';
            const scope = targetInput.form || document;

            if (isPasswordField) {
              setNativeValue(targetInput, item.password || '');
              const idField = Array.from(scope.querySelectorAll('input')).find(
                (el) => el !== targetInput && isEmailOrLoginInput(el) && (el.type || '').toLowerCase() !== 'password'
              );
              if (idField && !idField.value) {
                setNativeValue(idField, item.username || item.phone || '');
              }
            } else {
              setNativeValue(targetInput, item.username || item.phone || '');
              const pwInput = scope.querySelector('input[type="password"]');
              if (pwInput) {
                setNativeValue(pwInput, item.password || '');
              }
            }
            removeDropdown();
          });
          dropdown.appendChild(row);
        });
      }

      dropdown.addEventListener('click', (e) => e.stopPropagation());
      document.documentElement.appendChild(dropdown);
    });
  }

  document.addEventListener('click', (e) => {
    const dropdown = document.getElementById(DROPDOWN_ID);
    if (dropdown && !dropdown.contains(e.target) && !e.target.classList?.contains(BADGE_CLASS)) {
      removeDropdown();
    }
  });

  const badgeRefs = [];

  function syncAllBadgePositions() {
    for (let i = badgeRefs.length - 1; i >= 0; i--) {
      const { input, badge } = badgeRefs[i];
      if (!document.body.contains(input)) {
        badge.remove();
        badgeRefs.splice(i, 1);
        continue;
      }
      if (!isVisibleElement(input)) {
        badge.style.display = 'none';
        continue;
      }
      const r = input.getBoundingClientRect();
      badge.style.display = 'block';
      badge.style.top = `${r.top + (r.height - 20) / 2}px`;
      badge.style.left = `${r.right - 28}px`;
    }
  }

  function attachInputBadges() {
    if (!document.getElementById('encry-ext-styles')) {
      const style = document.createElement('style');
      style.id = 'encry-ext-styles';
      style.textContent = `@keyframes encryFadeIn { from { opacity: 0; transform: translateY(4px); } to { opacity: 1; transform: translateY(0); } }`;
      document.head.appendChild(style);
    }

    syncAllBadgePositions();

    document.querySelectorAll('input').forEach((input) => {
      if (input.dataset.encryAttached || !isEmailOrLoginInput(input)) return;
      input.dataset.encryAttached = '1';

      const badge = document.createElement('img');
      badge.src = LOGO_URL;
      badge.className = BADGE_CLASS;
      badge.title = 'ENCRY: Click to auto-fill saved accounts';
      badge.style.cssText = `
        position: fixed;
        width: 20px;
        height: 20px;
        border-radius: 5px;
        cursor: pointer;
        z-index: 2147483646;
        box-shadow: 0 2px 6px rgba(0,0,0,0.35);
        transition: transform 0.15s ease;
      `;

      badgeRefs.push({ input, badge });
      syncAllBadgePositions();

      badge.addEventListener('mouseenter', () => {
        badge.style.transform = 'scale(1.1)';
      });
      badge.addEventListener('mouseleave', () => {
        badge.style.transform = 'scale(1)';
      });
      badge.addEventListener('click', (e) => {
        e.preventDefault();
        e.stopPropagation();
        const existing = document.getElementById(DROPDOWN_ID);
        if (existing) {
          removeDropdown();
        } else {
          showAutofillDropdown(input, badge);
        }
      });

      document.documentElement.appendChild(badge);
    });
  }

  window.addEventListener('scroll', syncAllBadgePositions, { passive: true, capture: true });
  window.addEventListener('resize', syncAllBadgePositions, { passive: true });

  function findIdentifierValue(container, passwordInput) {
    const scope = container || document;
    const candidates = Array.from(
      scope.querySelectorAll('input[type="email"], input[type="tel"], input[type="text"], input:not([type])')
    ).filter((el) => el !== passwordInput && el.offsetParent !== null && el.value.trim().length > 0);

    const priority = candidates.find((el) => {
      const hint = `${el.name} ${el.id} ${el.autocomplete} ${el.placeholder}`.toLowerCase();
      return /email|user|login|account|phone|mobile|tel/.test(hint);
    });
    const chosen = priority || candidates[0];
    if (chosen) return chosen.value.trim();

    // Support 2-step logins (e.g. Google/Microsoft) where email was entered on step 1
    // or shown as a chip/data-email attribute on step 2.
    const emailChip = document.querySelector('[data-email], [data-identifier]');
    if (emailChip) {
      const val = (emailChip.getAttribute('data-email') || emailChip.getAttribute('data-identifier') || '').trim();
      if (val) return val;
    }
    return sessionStorage.getItem('encry_last_identifier') || '';
  }

  function extractCredential(container) {
    const scope = container || document;
    const pwInputs = Array.from(scope.querySelectorAll('input[type="password"]')).filter(
      (el) => el.value && el.value.length >= 4
    );
    if (pwInputs.length === 0) return null;

    const passwordInput = pwInputs[pwInputs.length - 1];
    const rawId = findIdentifierValue(scope, passwordInput);
    if (!rawId) return null;

    const isPhone = /^\+?[0-9\s\-()]{7,16}$/.test(rawId);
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
      background: #141418;
      color: #ffffff;
      border: 1px solid #d4af37;
      border-radius: 14px;
      padding: 16px 18px;
      width: 330px;
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif;
      box-shadow: 0 14px 36px rgba(0,0,0,0.65);
      animation: encryFadeIn 0.2s ease;
    `;

    banner.innerHTML = `
      <div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:8px;">
        <div style="display:flex;align-items:center;gap:8px;">
          <img src="${LOGO_URL}" style="width:20px;height:20px;border-radius:5px;" />
          <strong style="font-size:14px;color:#d4af37;">Save password in ENCRY?</strong>
        </div>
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

  let lastPromptCheckMs = 0;

  function tryPromptFromContainer(container) {
    const now = Date.now();
    if (now - lastPromptCheckMs < 400) return;
    lastPromptCheckMs = now;
    if (document.getElementById(BANNER_ID)) return;

    chrome.storage.local.get(['encryAutoDetect'], ({ encryAutoDetect }) => {
      if (encryAutoDetect === false) return;
      const cred = extractCredential(container);
      if (!cred) return;

      // Never ask to save if this exact account + password is already stored in ENCRY.
      chrome.runtime.sendMessage({ type: 'GET_CREDENTIALS', domain: cred.domain }, (resp) => {
        if (resp && resp.ok && Array.isArray(resp.items)) {
          const credId = (cred.username || cred.phone).toLowerCase();
          const exactMatch = resp.items.some((item) => {
            const itemId = ((item.username || item.phone) || '').toLowerCase();
            return itemId === credId && item.password === cred.password;
          });
          if (exactMatch) return;
        }
        showSavePrompt(cred);
      });
    });
  }

  document.addEventListener('input', (e) => {
    if (e.target?.tagName === 'INPUT' && isEmailOrLoginInput(e.target) && (e.target.type || '').toLowerCase() !== 'password') {
      const v = e.target.value.trim();
      if (v) sessionStorage.setItem('encry_last_identifier', v);
    }
  }, true);

  document.addEventListener('submit', (e) => tryPromptFromContainer(e.target), true);
  document.addEventListener('keydown', (e) => {
    if (e.key === 'Enter' && e.target?.type === 'password') {
      tryPromptFromContainer(e.target.form || document);
    }
  }, true);

  attachInputBadges();
  const domObserver = new MutationObserver(() => attachInputBadges());
  domObserver.observe(document.body, { childList: true, subtree: true });
})();
