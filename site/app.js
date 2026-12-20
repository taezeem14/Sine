/* ==========================================================================
   SINE — Brutalist Website Interactions (Zero Dependencies)
   Handles: Scroll reveal, copy-to-clipboard toast, brutalist modals,
            and interactive 6-Band Hardware EQ Preview with -1.5 dB headroom.
   ========================================================================== */

(() => {
  'use strict';

  // 1. Toast Notification
  const toastEl = document.getElementById('brutal-toast');
  let toastTimer = null;

  function showToast(message) {
    if (!toastEl) return;
    toastEl.textContent = message;
    toastEl.hidden = false;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => {
      toastEl.hidden = true;
    }, 2200);
  }

  // 2. Copy-to-Clipboard Controls (Swatches & ADB Install)
  document.addEventListener('click', (event) => {
    const btn = event.target.closest('[data-copy]');
    if (!btn) return;
    const text = btn.getAttribute('data-copy') || '';
    const label = btn.getAttribute('data-copy-label') || `Copied: ${text}`;
    if (!text) return;

    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text).then(
        () => showToast(label),
        () => fallbackCopy(text, label),
      );
    } else {
      fallbackCopy(text, label);
    }
  });

  function fallbackCopy(text, label) {
    const ta = document.createElement('textarea');
    ta.value = text;
    ta.style.position = 'fixed';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    try {
      document.execCommand('copy');
      showToast(label);
    } catch (_) {
      showToast('Copy failed — select manually');
    }
    document.body.removeChild(ta);
  }

  // 3. Brutalist Modals (Changelog, Install/ADB, 6-Band EQ Preview)
  function openModal(id) {
    const modal = document.getElementById(id);
    if (!modal) return;
    document.querySelectorAll('.brutal-modal').forEach((m) => {
      m.hidden = true;
    });
    modal.hidden = false;
    document.body.style.overflow = 'hidden';
    if (id === 'modal-eq') {
      renderEq();
    }
  }

  function closeAllModals() {
    document.querySelectorAll('.brutal-modal').forEach((m) => {
      m.hidden = true;
    });
    document.body.style.overflow = '';
  }

  document.addEventListener('click', (event) => {
    const opener = event.target.closest('[data-open-modal]');
    if (opener) {
      openModal(opener.getAttribute('data-open-modal'));
      return;
    }
    if (event.target.closest('[data-close-modal]')) {
      closeAllModals();
    }
  });

  document.addEventListener('keydown', (event) => {
    if (event.key === 'Escape') {
      closeAllModals();
    }
  });

  // 4. Scroll Reveal Choreography
  const revealEls = document.querySelectorAll('.reveal');
  if ('IntersectionObserver' in window) {
    const observer = new IntersectionObserver(
      (entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add('is-visible');
            observer.unobserve(entry.target);
          }
        });
      },
      { threshold: 0.12, rootMargin: '0px 0px -30px 0px' },
    );
    revealEls.forEach((el) => observer.observe(el));
  } else {
    revealEls.forEach((el) => el.classList.add('is-visible'));
  }

  // 5. Interactive 6-Band EQ Preview (matches Sine v1.5.5 true per-band peak headroom!)
  const PRESETS = {
    hearth: [4.5, 3.5, 0.5, 3.0, 2.5, 2.0],
    deep: [7.0, 5.0, 0.5, -0.5, 0.5, 1.0],
    vocal: [-1.0, 0.0, 2.5, 5.5, 4.0, 2.0],
    air: [1.5, 0.5, 0.0, 2.5, 4.5, 6.0],
    flat: [0.0, 0.0, 0.0, 0.0, 0.0, 0.0],
  };

  let bands = [...PRESETS.hearth];

  function renderEq() {
    const line = document.getElementById('eq-line');
    const fill = document.getElementById('eq-fill');
    const nodesGroup = document.getElementById('eq-nodes');
    const peakEl = document.getElementById('eq-peak');
    const headroomEl = document.getElementById('eq-headroom');
    if (!line || !fill || !nodesGroup) return;

    const w = 600;
    const h = 180;
    const padX = 32;
    const usableW = w - padX * 2;
    const pts = bands.map((db, i) => {
      const x = padX + (usableW / (bands.length - 1)) * i;
      const clamped = Math.max(-10, Math.min(10, db));
      const y = h / 2 - (clamped / 10) * 68;
      return { x, y, db: clamped };
    });

    // Smooth cubic bezier curve
    let d = `M ${pts[0].x.toFixed(1)} ${pts[0].y.toFixed(1)}`;
    for (let i = 0; i < pts.length - 1; i++) {
      const p0 = pts[i];
      const p1 = pts[i + 1];
      const cx = (p0.x + p1.x) / 2;
      d += ` C ${cx.toFixed(1)} ${p0.y.toFixed(1)}, ${cx.toFixed(1)} ${p1.y.toFixed(1)}, ${p1.x.toFixed(1)} ${p1.y.toFixed(1)}`;
    }
    line.setAttribute('d', d);
    fill.setAttribute(
      'd',
      `${d} L ${pts[pts.length - 1].x.toFixed(1)} ${h} L ${pts[0].x.toFixed(1)} ${h} Z`,
    );

    nodesGroup.innerHTML = '';
    pts.forEach((p) => {
      const rect = document.createElementNS('http://www.w3.org/2000/svg', 'rect');
      rect.setAttribute('x', (p.x - 5).toFixed(1));
      rect.setAttribute('y', (p.y - 5).toFixed(1));
      rect.setAttribute('width', '10');
      rect.setAttribute('height', '10');
      rect.setAttribute('fill', '#050505');
      rect.setAttribute('stroke', '#FF4D88');
      rect.setAttribute('stroke-width', '2.5');
      nodesGroup.appendChild(rect);
    });

    document.querySelectorAll('#eq-sliders input[type="range"]').forEach((input) => {
      const idx = Number(input.getAttribute('data-band'));
      input.value = String(bands[idx]);
      const dbLabel = document.querySelector(`[data-db="${idx}"]`);
      if (dbLabel) {
        const val = bands[idx];
        dbLabel.textContent = `${val > 0 ? '+' : ''}${val.toFixed(1)}`;
      }
    });

    // Compute Sine v1.5.5 true peak headroom (max -1.5 dB / 0.84x)
    const peak = Math.max(...bands, 0);
    let attenDb = 0;
    if (peak > 4.0) {
      const excess = Math.min(10.0, Math.max(0, peak - 4.0));
      attenDb = Math.min(1.5, excess * 0.15);
    }
    const factor = Math.max(0.82, Math.pow(10, -attenDb / 20));
    if (peakEl) peakEl.textContent = `+${peak.toFixed(1)} dB`;
    if (headroomEl) headroomEl.textContent = `-${attenDb.toFixed(2)} dB (${factor.toFixed(2)}×)`;
  }

  document.querySelectorAll('#eq-sliders input[type="range"]').forEach((input) => {
    input.addEventListener('input', () => {
      const idx = Number(input.getAttribute('data-band'));
      bands[idx] = Number(input.value);
      document.querySelectorAll('.eq-preset-btn').forEach((b) => b.classList.remove('is-active'));
      renderEq();
    });
  });

  document.querySelectorAll('.eq-preset-btn').forEach((btn) => {
    btn.addEventListener('click', () => {
      const key = btn.getAttribute('data-preset');
      if (!PRESETS[key]) return;
      bands = [...PRESETS[key]];
      document.querySelectorAll('.eq-preset-btn').forEach((b) => b.classList.remove('is-active'));
      btn.classList.add('is-active');
      renderEq();
    });
  });

  renderEq();
})();
