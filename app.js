/* bloody-metal landing page — progressive enhancement */
(() => {
  "use strict";

  const reducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  /* 1. Sticky hero scroll progress (--p: 0 -> 1) + nav background toggle */
  const hero = document.querySelector(".hero");
  const nav = document.querySelector(".site-nav");
  const heroVideo = document.querySelector(".hero-video");

  if (heroVideo && reducedMotion) {
    heroVideo.pause();
  }

  let ticking = false;
  function updateScroll() {
    ticking = false;
    const y = window.scrollY || window.pageYOffset || 0;

    if (nav) {
      nav.classList.toggle("is-scrolled", y > 24);
    }

    if (hero && !reducedMotion) {
      const scrollable = Math.max(hero.offsetHeight - window.innerHeight, 1);
      const rectTop = hero.getBoundingClientRect().top;
      const progress = Math.min(1, Math.max(0, -rectTop / scrollable));
      hero.style.setProperty("--p", progress.toFixed(4));
    }
  }

  function onScroll() {
    if (!ticking) {
      ticking = true;
      window.requestAnimationFrame(updateScroll);
    }
  }

  updateScroll();
  window.addEventListener("scroll", onScroll, { passive: true });
  window.addEventListener("resize", onScroll, { passive: true });

  /* 2. Code & Output Explorer tabs (ARIA + keyboard Left/Right/Home/End) */
  const tablist = document.querySelector('[role="tablist"]');
  if (tablist) {
    const tabs = Array.from(tablist.querySelectorAll('[role="tab"]'));
    const panels = tabs
      .map((tab) => document.getElementById(tab.getAttribute("aria-controls") || ""))
      .filter(Boolean);

    function activateTab(nextTab, moveFocus) {
      tabs.forEach((tab, idx) => {
        const selected = tab === nextTab;
        tab.setAttribute("aria-selected", String(selected));
        tab.setAttribute("tabindex", selected ? "0" : "-1");
        if (panels[idx]) {
          panels[idx].hidden = !selected;
        }
      });
      if (moveFocus) {
        nextTab.focus();
      }
    }

    tabs.forEach((tab, idx) => {
      tab.addEventListener("click", () => activateTab(tab, false));
      tab.addEventListener("keydown", (event) => {
        let nextIdx = idx;
        if (event.key === "ArrowRight") {
          nextIdx = (idx + 1) % tabs.length;
        } else if (event.key === "ArrowLeft") {
          nextIdx = (idx - 1 + tabs.length) % tabs.length;
        } else if (event.key === "Home") {
          nextIdx = 0;
        } else if (event.key === "End") {
          nextIdx = tabs.length - 1;
        } else {
          return;
        }
        event.preventDefault();
        activateTab(tabs[nextIdx], true);
      });
    });
  }

  /* 3. Copy-to-clipboard buttons with accessible live feedback */
  const liveStatus = document.getElementById("copy-status");
  const copyButtons = document.querySelectorAll(".copy-btn");

  async function writeClipboard(text) {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(text);
      return;
    }
    const ta = document.createElement("textarea");
    ta.value = text;
    ta.setAttribute("readonly", "");
    ta.style.position = "fixed";
    ta.style.top = "-9999px";
    document.body.appendChild(ta);
    ta.select();
    try {
      document.execCommand("copy");
    } finally {
      document.body.removeChild(ta);
    }
  }

  copyButtons.forEach((btn) => {
    const label = btn.querySelector(".copy-label");
    const defaultText = label ? label.textContent : "Copy";
    let timerId = 0;

    btn.addEventListener("click", async () => {
      const targetId = btn.getAttribute("data-copy-target");
      const targetEl = targetId ? document.getElementById(targetId) : null;
      if (!targetEl) return;

      const text = (targetEl.textContent || "").trim();
      try {
        await writeClipboard(text);
        btn.classList.add("is-copied");
        if (label) label.textContent = "Copied";
        if (liveStatus) liveStatus.textContent = "Snippet copied to clipboard.";
        window.clearTimeout(timerId);
        timerId = window.setTimeout(() => {
          btn.classList.remove("is-copied");
          if (label) label.textContent = defaultText;
          if (liveStatus) liveStatus.textContent = "";
        }, 1800);
      } catch {
        if (label) label.textContent = "Select text";
        if (liveStatus) liveStatus.textContent = "Clipboard unavailable; please copy manually.";
        window.clearTimeout(timerId);
        timerId = window.setTimeout(() => {
          if (label) label.textContent = defaultText;
        }, 2000);
      }
    });
  });
})();
