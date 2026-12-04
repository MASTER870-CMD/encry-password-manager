window.addEventListener('load', () => {
  const preloader = document.getElementById('preloader');
  if (preloader) {
    setTimeout(() => preloader.classList.add('hidden'), 260);
  }
});

// Mobile Navigation Toggle
const hamburger = document.getElementById('hamburger');
const navLinks = document.getElementById('navLinks');
if (hamburger && navLinks) {
  hamburger.addEventListener('click', () => navLinks.classList.toggle('open'));
  navLinks.querySelectorAll('a').forEach((link) => {
    link.addEventListener('click', () => navLinks.classList.remove('open'));
  });
}

// Scroll Reveal Animations
const observer = new IntersectionObserver(
  (entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add('visible');
        observer.unobserve(entry.target);
      }
    });
  },
  { threshold: 0.12 }
);
document.querySelectorAll('.reveal').forEach((el) => observer.observe(el));

// Interactive Screenshot Tabs
const showcaseImage = document.getElementById('showcaseImage');
const showcaseCaption = document.getElementById('showcaseCaption');
document.querySelectorAll('.tab-btn').forEach((btn) => {
  btn.addEventListener('click', () => {
    document.querySelectorAll('.tab-btn').forEach((b) => b.classList.remove('active'));
    btn.classList.add('active');
    if (showcaseImage && showcaseCaption) {
      showcaseImage.style.opacity = '0.25';
      setTimeout(() => {
        showcaseImage.src = btn.dataset.img;
        showcaseCaption.textContent = btn.dataset.caption;
        showcaseImage.style.opacity = '1';
      }, 140);
    }
  });
});

// Guide Tabs
document.querySelectorAll('.guide-tab').forEach((tab) => {
  tab.addEventListener('click', () => {
    const target = tab.dataset.guide;
    document.querySelectorAll('.guide-tab').forEach((t) => t.classList.remove('active'));
    document.querySelectorAll('.guide-panel').forEach((p) => p.classList.remove('active'));
    tab.classList.add('active');
    const panel = document.getElementById(`guide-${target}`);
    if (panel) panel.classList.add('active');
  });
});

// Live Cryptographic Password Entropy Lab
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

function generateDemoPassword() {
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
    ? `Unbreakable • ${bits} bits`
    : bits >= 80
    ? `Very Strong • ${bits} bits`
    : `Strong • ${bits} bits`;
}

[labLength, chkUpper, chkLower, chkNum, chkSym].forEach((el) => {
  if (el) el.addEventListener('input', generateDemoPassword);
});

const labRegen = document.getElementById('labRegen');
if (labRegen) labRegen.addEventListener('click', generateDemoPassword);

const labCopy = document.getElementById('labCopy');
const webToast = document.getElementById('webToast');
if (labCopy) {
  labCopy.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(labPassword.textContent);
      webToast.textContent = 'Demo password copied to clipboard';
      webToast.classList.add('show');
      setTimeout(() => webToast.classList.remove('show'), 2200);
    } catch (_) {}
  });
}

generateDemoPassword();
