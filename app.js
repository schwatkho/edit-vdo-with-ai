(function () {
  const root = document.documentElement;
  const THEME_KEY = "edit-vdo-theme";

  function systemTheme() {
    return window.matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
  }
  function applyTheme(mode) {
    if (mode === "dark") root.classList.remove("light");
    else root.classList.add("light");
    const btn = document.getElementById("theme-toggle");
    if (btn) {
      const isLight = root.classList.contains("light");
      btn.setAttribute("aria-label", isLight ? "สลับเป็นโหมดมืด" : "สลับเป็นโหมดสว่าง");
      btn.setAttribute("title", isLight ? "โหมดมืด" : "โหมดสว่าง");
    }
  }
  const saved = localStorage.getItem(THEME_KEY);
  applyTheme(saved || systemTheme());

  document.getElementById("theme-toggle")?.addEventListener("click", () => {
    const next = root.classList.contains("light") ? "dark" : "light";
    localStorage.setItem(THEME_KEY, next);
    applyTheme(next);
  });

  // Copy buttons
  document.querySelectorAll(".copy-btn").forEach((btn) => {
    btn.addEventListener("click", async () => {
      const pre = btn.closest(".codeblock")?.querySelector("pre");
      const text = pre ? pre.innerText : "";
      try {
        await navigator.clipboard.writeText(text);
      } catch {
        const ta = document.createElement("textarea");
        ta.value = text;
        document.body.appendChild(ta);
        ta.select();
        document.execCommand("copy");
        ta.remove();
      }
      const prev = btn.textContent;
      btn.textContent = "คัดลอกแล้ว";
      btn.classList.add("is-copied");
      setTimeout(() => {
        btn.textContent = prev;
        btn.classList.remove("is-copied");
      }, 1600);
    });
  });

  // Mobile TOC
  const toc = document.getElementById("toc");
  const tocBtn = document.getElementById("toc-toggle");
  const backdrop = document.getElementById("toc-backdrop");
  function setToc(open) {
    document.body.classList.toggle("toc-open", open);
    tocBtn?.setAttribute("aria-expanded", String(open));
  }
  tocBtn?.addEventListener("click", () => setToc(!document.body.classList.contains("toc-open")));
  backdrop?.addEventListener("click", () => setToc(false));
  toc?.querySelectorAll("a").forEach((a) => a.addEventListener("click", () => setToc(false)));
  document.addEventListener("keydown", (e) => {
    if (e.key === "Escape") setToc(false);
  });

  // Active TOC item
  const links = Array.from(document.querySelectorAll("#toc a[href^='#']"));
  const sections = links
    .map((a) => document.getElementById(decodeURIComponent(a.getAttribute("href").slice(1))))
    .filter(Boolean);

  function setActive() {
    const y = window.scrollY + 96;
    let current = sections[0];
    for (const sec of sections) {
      if (sec.offsetTop <= y) current = sec;
    }
    links.forEach((a) => {
      const id = decodeURIComponent(a.getAttribute("href").slice(1));
      a.classList.toggle("is-active", current && id === current.id);
    });
  }
  setActive();
  window.addEventListener("scroll", setActive, { passive: true });

  // Open the Terminal fallback if someone follows #terminal-fallback
  function openFallbackFromHash() {
    if (location.hash !== "#terminal-fallback") return;
    const details = document.querySelector("#terminal-fallback details");
    if (details) details.open = true;
  }
  window.addEventListener("hashchange", openFallbackFromHash);
  openFallbackFromHash();
})();
