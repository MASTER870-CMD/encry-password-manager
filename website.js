// Mobile menu
const menuBtn = document.getElementById('menuBtn');
const navMenu = document.getElementById('navMenu');
if (menuBtn && navMenu) {
  menuBtn.addEventListener('click', () => navMenu.classList.toggle('open'));
}

// Screenshot switcher
const shotImg = document.getElementById('shotImg');
const shotTitle = document.getElementById('shotTitle');
document.querySelectorAll('.shot-btn').forEach((btn) => {
  btn.addEventListener('click', () => {
    document.querySelectorAll('.shot-btn').forEach((b) => b.classList.remove('active'));
    btn.classList.add('active');
    shotImg.style.opacity = '0.3';
    setTimeout(() => {
      shotImg.src = btn.dataset.img;
      shotTitle.textContent = btn.dataset.title;
      shotImg.style.opacity = '1';
    }, 120);
  });
});

// Hub tabs (zero deep scrolling)
function activateTab(tabName) {
  document.querySelectorAll('.hub-tab').forEach((t) => {
    t.classList.toggle('active', t.dataset.tab === tabName);
  });
  document.querySelectorAll('.hub-panel').forEach((p) => {
    p.classList.toggle('active', p.id === `tab-${tabName}`);
  });
}

document.querySelectorAll('.hub-tab').forEach((tab) => {
  tab.addEventListener('click', () => activateTab(tab.dataset.tab));
});

// Auto-close Bootstrap mobile navbar on link click
const mainNav = document.getElementById('mainNav');
document.querySelectorAll('[data-jump-tab]').forEach((link) => {
  link.addEventListener('click', () => {
    activateTab(link.dataset.jumpTab);
    if (mainNav && mainNav.classList.contains('show') && window.bootstrap) {
      bootstrap.Collapse.getOrCreateInstance(mainNav).hide();
    }
  });
});

// Password Lab (browser-local CSPRNG)
const labPassword = document.getElementById('labPassword');
const labBadge = document.getElementById('labBadge');
const labLength = document.getElementById('labLength');
const labLengthVal = document.getElementById('labLengthVal');
const chkUpper = document.getElementById('chkUpper');
const chkLower = document.getElementById('chkLower');
const chkNum = document.getElementById('chkNum');
const chkSym = document.getElementById('chkSym');

function unbiasedInt(max) {
  const arr = new Uint32Array(1);
  const limit = 0x100000000 - (0x100000000 % max);
  while (true) {
    window.crypto.getRandomValues(arr);
    if (arr[0] < limit) return arr[0] % max;
  }
}

function generatePassword() {
  const pools = [];
  if (chkUpper.checked) pools.push('ABCDEFGHIJKLMNOPQRSTUVWXYZ');
  if (chkLower.checked) pools.push('abcdefghijklmnopqrstuvwxyz');
  if (chkNum.checked) pools.push('0123456789');
  if (chkSym.checked) pools.push('!@#$%^&*()-_=+[]{}|;:,.<>?');

  if (pools.length === 0) {
    chkLower.checked = true;
    pools.push('abcdefghijklmnopqrstuvwxyz');
  }

  const len = parseInt(labLength.value, 10);
  labLengthVal.textContent = String(len);

  const combined = pools.join('');
  const chars = pools.map((p) => p[unbiasedInt(p.length)]);
  while (chars.length < len) {
    chars.push(combined[unbiasedInt(combined.length)]);
  }
  for (let i = chars.length - 1; i > 0; i--) {
    const j = unbiasedInt(i + 1);
    [chars[i], chars[j]] = [chars[j], chars[i]];
  }

  labPassword.textContent = chars.join('');
  const bits = Math.round(len * Math.log2(combined.length));
  labBadge.textContent = bits >= 110
    ? `Unbreakable · ${bits} bits`
    : bits >= 80
    ? `Very Strong · ${bits} bits`
    : `Strong · ${bits} bits`;
}

[labLength, chkUpper, chkLower, chkNum, chkSym].forEach((el) => {
  if (el) el.addEventListener('input', generatePassword);
});

const labRegen = document.getElementById('labRegen');
if (labRegen) labRegen.addEventListener('click', generatePassword);

const labCopy = document.getElementById('labCopy');
const webToast = document.getElementById('webToast');
if (labCopy) {
  labCopy.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(labPassword.textContent);
      webToast.textContent = 'Copied to clipboard';
      webToast.classList.add('show');
      setTimeout(() => webToast.classList.remove('show'), 2000);
    } catch (_) {}
  });
}

generatePassword();

// Subtle desktop cursor spotlight (non-intrusive, pointer devices only)
if (window.matchMedia('(pointer: fine)').matches) {
  const glow = document.createElement('div');
  glow.className = 'cursor-glow';
  document.body.appendChild(glow);

  window.addEventListener('mousemove', (e) => {
    glow.style.left = `${e.clientX}px`;
    glow.style.top = `${e.clientY}px`;
    glow.style.opacity = '1';
  }, { passive: true });

  document.addEventListener('mouseleave', () => {
    glow.style.opacity = '0';
  });
}
