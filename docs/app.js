(function () {
  const SAMPLE_CLIPS = [
    {
      id: "clip-1",
      kind: "text",
      title: "SELECT id, content_hash, kind FROM clips WHERE is_pinned = 0 ORDER BY last_used_at DESC;",
      text: "SELECT id, content_hash, kind, plain_text, last_used_at\nFROM clips\nWHERE is_pinned = 0\nORDER BY last_used_at DESC\nLIMIT 200;",
      app: "Xcode",
      bundle: "com.apple.dt.Xcode",
      time: "just now",
      pinned: true
    },
    {
      id: "clip-2",
      kind: "link",
      title: "https://github.com/MonowarHusain/MonoPaste",
      text: "https://github.com/MonowarHusain/MonoPaste",
      app: "Safari",
      bundle: "com.apple.Safari",
      time: "2m ago",
      pinned: true
    },
    {
      id: "clip-3",
      kind: "images",
      title: "Image 1440×900 · HUD Screenshot",
      text: "Image 1440×900 (240px disk thumbnail)",
      app: "Preview",
      bundle: "com.apple.Preview",
      time: "9m ago",
      pinned: false
    },
    {
      id: "clip-4",
      kind: "text",
      title: "swift build -c release --arch arm64 --arch x86_64",
      text: "swift build -c release --arch arm64 --arch x86_64\nshasum -a 256 dist/MonoPaste-v1.0.0-universal.dmg",
      app: "Terminal",
      bundle: "com.apple.Terminal",
      time: "24m ago",
      pinned: false
    },
    {
      id: "clip-5",
      kind: "link",
      title: "https://imono.pro.bd",
      text: "https://imono.pro.bd",
      app: "Arc",
      bundle: "company.thebrowser.Browser",
      time: "1h ago",
      pinned: false
    },
    {
      id: "clip-6",
      kind: "text",
      title: "~/Library/Application Support/MonoPaste/monopaste.sqlite",
      text: "~/Library/Application Support/MonoPaste/monopaste.sqlite",
      app: "Finder",
      bundle: "com.apple.finder",
      time: "3h ago",
      pinned: false
    }
  ];

  let clips = structuredClone(SAMPLE_CLIPS);
  let activeFilter = "all";
  let searchQuery = "";
  let selectedId = clips[0].id;
  let toastTimer = null;

  const root = document.documentElement;
  const themeBtn = document.getElementById("theme-toggle");
  const themeLabel = themeBtn.querySelector(".theme-label");

  const searchInput = document.getElementById("hud-search");
  const countEl = document.getElementById("hud-count");
  const listEl = document.getElementById("hud-list");
  const previewEl = document.getElementById("hud-preview");
  const toastEl = document.getElementById("hud-toast");
  const simEl = document.getElementById("hud-simulator");
  const resetBtn = document.getElementById("sim-reset");
  const tabButtons = Array.from(document.querySelectorAll(".hud-tab"));

  function syncThemeButton() {
    const current = root.dataset.theme || "light";
    themeLabel.textContent = current === "dark" ? "Light" : "Dark";
  }

  themeBtn.addEventListener("click", function () {
    const next = root.dataset.theme === "dark" ? "light" : "dark";
    root.dataset.theme = next;
    localStorage.setItem("monopaste-theme", next);
    syncThemeButton();
  });
  syncThemeButton();

  function showToast(msg) {
    toastEl.textContent = msg;
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () {
      toastEl.textContent = "";
    }, 2400);
  }

  function filteredClips() {
    const q = searchQuery.trim().toLowerCase();
    return clips
      .filter(function (c) {
        if (activeFilter === "pinned" && !c.pinned) return false;
        if (activeFilter === "text" && c.kind !== "text") return false;
        if (activeFilter === "links" && c.kind !== "link") return false;
        if (activeFilter === "images" && c.kind !== "images") return false;
        if (!q) return true;
        return (
          c.text.toLowerCase().includes(q) ||
          c.app.toLowerCase().includes(q)
        );
      })
      .sort(function (a, b) {
        return Number(b.pinned) - Number(a.pinned);
      });
  }

  function badgeGlyph(kind) {
    if (kind === "link") return "↗";
    if (kind === "images") return "▣";
    return "¶";
  }

  function escapeHtml(str) {
    return str
      .replaceAll("&", "&amp;")
      .replaceAll("<", "&lt;")
      .replaceAll(">", "&gt;");
  }

  function render() {
    const visible = filteredClips();
    if (!visible.some(function (c) { return c.id === selectedId; })) {
      selectedId = visible.length ? visible[0].id : null;
    }

    countEl.textContent = visible.length + (visible.length === 1 ? " item" : " items");

    tabButtons.forEach(function (btn) {
      const isActive = btn.dataset.filter === activeFilter;
      btn.classList.toggle("active", isActive);
      btn.setAttribute("aria-selected", String(isActive));
    });

    if (!visible.length) {
      listEl.innerHTML = '<div style="padding:24px;text-align:center;color:var(--muted);font-size:13px;">No matching clips</div>';
      previewEl.innerHTML = '<div style="margin:auto;color:var(--muted);font-size:13px;">Select or reset sample clips</div>';
      return;
    }

    listEl.innerHTML = visible
      .map(function (c) {
        const sel = c.id === selectedId ? " selected" : "";
        const pinHtml = c.pinned ? '<span class="clip-pin-dot" title="Pinned">●</span>' : "";
        return (
          '<button type="button" class="clip-row' + sel + '" data-id="' + c.id + '">' +
            '<span class="clip-badge mono">' + badgeGlyph(c.kind) + '</span>' +
            '<span class="clip-meta">' +
              '<span class="clip-title" style="display:block">' + escapeHtml(c.title) + '</span>' +
              '<span class="clip-sub">' +
                '<span>' + escapeHtml(c.app) + '</span>' +
                '<span>·</span>' +
                '<span class="mono">' + escapeHtml(c.time) + '</span>' +
              '</span>' +
            '</span>' +
            pinHtml +
          '</button>'
        );
      })
      .join("");

    const selected = visible.find(function (c) { return c.id === selectedId; }) || visible[0];
    renderPreview(selected);
  }

  function renderPreview(clip) {
    const kindLabel = clip.kind === "images" ? "IMAGE" : clip.kind.toUpperCase();
    const charCount = clip.text.length;
    const words = clip.text.trim().split(/\s+/).filter(Boolean).length;

    let bodyHtml = "";
    if (clip.kind === "images") {
      bodyHtml =
        '<div class="preview-image-box">' +
          '<svg width="210" height="126" viewBox="0 0 210 126" fill="none" xmlns="http://www.w3.org/2000/svg">' +
            '<rect width="210" height="126" rx="8" fill="#0B0B0D" stroke="rgba(255,255,255,0.14)"/>' +
            '<rect x="14" y="14" width="182" height="16" rx="4" fill="#141417"/>' +
            '<circle cx="24" cy="22" r="3" fill="#007AFF"/>' +
            '<rect x="14" y="38" width="76" height="74" rx="5" fill="#141417"/>' +
            '<rect x="98" y="38" width="98" height="74" rx="5" fill="#007AFF" fill-opacity="0.16" stroke="#007AFF" stroke-opacity="0.6"/>' +
          '</svg>' +
          '<span class="mono" style="font-size:11px;color:var(--muted)">1440×900 PNG · Saved on disk</span>' +
        '</div>';
    } else {
      const colorStyle = clip.kind === "link" ? "color:var(--accent);" : "";
      const fontClass = clip.kind === "link" || clip.text.includes("SELECT") || clip.text.includes("~/") ? "mono" : "";
      bodyHtml = '<pre class="' + fontClass + '" style="' + colorStyle + '">' + escapeHtml(clip.text) + '</pre>';
    }

    previewEl.innerHTML =
      '<div class="preview-top">' +
        '<div class="preview-source">' +
          '<strong>' + escapeHtml(clip.app) + '</strong>' +
          '<span class="preview-kind mono">' + kindLabel + '</span>' +
          '<span class="mono" style="font-size:11px;color:var(--muted)">' + charCount + ' chars · ' + words + ' words</span>' +
        '</div>' +
        '<div class="preview-actions-top">' +
          '<button type="button" class="btn btn-sm btn-secondary" id="sim-pin-btn">' + (clip.pinned ? "Unpin (P)" : "Pin (P)") + '</button>' +
          '<button type="button" class="btn btn-sm btn-secondary" id="sim-del-btn">Delete</button>' +
        '</div>' +
      '</div>' +
      '<div class="preview-card">' + bodyHtml + '</div>' +
      '<div class="preview-bottom">' +
        '<div class="preview-buttons">' +
          '<button type="button" class="btn btn-sm btn-primary" id="sim-paste-btn">Paste ↵</button>' +
          (clip.kind !== "images"
            ? '<button type="button" class="btn btn-sm btn-secondary" id="sim-plain-btn">Plain Text ⌘↵</button>'
            : '') +
        '</div>' +
        '<span class="mono" style="font-size:11px;color:var(--muted)">' + escapeHtml(clip.bundle) + '</span>' +
      '</div>';

    document.getElementById("sim-pin-btn").addEventListener("click", function () {
      togglePin(clip.id);
    });
    document.getElementById("sim-del-btn").addEventListener("click", function () {
      deleteClip(clip.id);
    });
    document.getElementById("sim-paste-btn").addEventListener("click", function () {
      showToast("Pasted into active app (⌘V)");
    });
    const plainBtn = document.getElementById("sim-plain-btn");
    if (plainBtn) {
      plainBtn.addEventListener("click", function () {
        showToast("Pasted as plain text (⌘↵)");
      });
    }
  }

  function togglePin(id) {
    const target = clips.find(function (c) { return c.id === id; });
    if (!target) return;
    target.pinned = !target.pinned;
    showToast(target.pinned ? "Clip pinned" : "Clip unpinned");
    render();
  }

  function deleteClip(id) {
    clips = clips.filter(function (c) { return c.id !== id; });
    showToast("Deleted clip & orphaned files");
    render();
  }

  listEl.addEventListener("click", function (e) {
    const row = e.target.closest(".clip-row");
    if (!row) return;
    selectedId = row.dataset.id;
    render();
  });

  listEl.addEventListener("dblclick", function (e) {
    if (e.target.closest(".clip-row")) {
      showToast("Pasted into active app (⌘V)");
    }
  });

  tabButtons.forEach(function (btn) {
    btn.addEventListener("click", function () {
      activeFilter = btn.dataset.filter;
      render();
    });
  });

  searchInput.addEventListener("input", function (e) {
    searchQuery = e.target.value;
    render();
  });

  simEl.addEventListener("keydown", function (e) {
    const visible = filteredClips();
    const idx = visible.findIndex(function (c) { return c.id === selectedId; });

    if (e.key === "ArrowDown") {
      e.preventDefault();
      if (visible.length) {
        selectedId = visible[Math.min(visible.length - 1, Math.max(0, idx) + 1)].id;
        render();
      }
    } else if (e.key === "ArrowUp") {
      e.preventDefault();
      if (visible.length) {
        selectedId = visible[Math.max(0, idx - 1)].id;
        render();
      }
    } else if (e.key === "Enter") {
      e.preventDefault();
      showToast(e.metaKey ? "Pasted as plain text (⌘↵)" : "Pasted into active app (⌘V)");
    } else if (document.activeElement !== searchInput && e.key.toLowerCase() === "p") {
      e.preventDefault();
      if (selectedId) togglePin(selectedId);
    } else if (document.activeElement !== searchInput && (e.key === "Backspace" || e.key === "Delete")) {
      e.preventDefault();
      if (selectedId) deleteClip(selectedId);
    }
  });

  resetBtn.addEventListener("click", function () {
    clips = structuredClone(SAMPLE_CLIPS);
    activeFilter = "all";
    searchQuery = "";
    searchInput.value = "";
    selectedId = clips[0].id;
    showToast("Sample clips restored");
    render();
  });

  const copyShaBtn = document.getElementById("copy-sha");
  const shaCmdEl = document.getElementById("sha-cmd");
  copyShaBtn.addEventListener("click", function () {
    navigator.clipboard.writeText(shaCmdEl.textContent).then(function () {
      copyShaBtn.textContent = "Copied";
      setTimeout(function () {
        copyShaBtn.textContent = "Copy";
      }, 1600);
    });
  });

  render();
})();
