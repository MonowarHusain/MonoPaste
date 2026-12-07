(function () {
  const SAMPLE_CLIPS = [
    {
      id: "clip-ocr",
      kind: "images",
      title: "Image 1440×900 · Invoice Screenshot",
      text: "Image 1440×900 (On-Device Vision OCR)",
      ocrText: "Invoice #4092 — Total $1,250.00\nIssued to iMono Studio · Due Net 15",
      app: "Preview",
      bundle: "com.apple.Preview",
      time: "just now",
      pinned: true,
      board: "General"
    },
    {
      id: "clip-json",
      kind: "code",
      lang: "JSON",
      title: "{\"product\":\"MonoPaste\",\"version\":\"2.0.0\",\"fts5\":true}",
      text: "{\"product\":\"MonoPaste\",\"version\":\"2.0.0\",\"fts5\":true,\"ocr\":\"Vision\"}",
      app: "Xcode",
      bundle: "com.apple.dt.Xcode",
      time: "2m ago",
      pinned: true,
      board: "Code"
    },
    {
      id: "clip-color-blue",
      kind: "colors",
      colorHex: "#007AFF",
      title: "#007AFF",
      text: "#007AFF",
      app: "Figma",
      bundle: "com.figma.Desktop",
      time: "5m ago",
      pinned: true,
      board: "General"
    },
    {
      id: "clip-color-emerald",
      kind: "colors",
      colorHex: "#10B981",
      title: "#10B981",
      text: "#10B981",
      app: "Safari",
      bundle: "com.apple.Safari",
      time: "8m ago",
      pinned: false,
      board: "General"
    },
    {
      id: "clip-link-utm",
      kind: "links",
      title: "https://imono.pro.bd/monopaste?utm_source=x&fbclid=demo&ref=2",
      text: "https://imono.pro.bd/monopaste?utm_source=x&fbclid=demo&ref=2",
      app: "Arc",
      bundle: "company.thebrowser.Browser",
      time: "14m ago",
      pinned: true,
      board: "Links"
    },
    {
      id: "clip-sql",
      kind: "code",
      lang: "SQL",
      title: "SELECT id, plain_text, ocr_text FROM clips_fts WHERE clips_fts MATCH 'invoice*';",
      text: "SELECT c.id, c.plain_text, c.ocr_text\nFROM clips c\nINNER JOIN clips_fts ON clips_fts.id = c.id\nWHERE clips_fts MATCH 'invoice*'\nORDER BY c.is_pinned DESC, c.last_used_at DESC;",
      app: "Terminal",
      bundle: "com.apple.Terminal",
      time: "28m ago",
      pinned: true,
      board: "Code"
    },
    {
      id: "clip-prompt",
      kind: "text",
      title: "Summarize release notes concisely in Apple Human Interface style.",
      text: "Summarize release notes concisely in Apple Human Interface style.",
      app: "Notes",
      bundle: "com.apple.Notes",
      time: "1h ago",
      pinned: true,
      board: "Prompts"
    },
    {
      id: "clip-shell",
      kind: "code",
      lang: "Shell",
      title: "shasum -a 256 MonoPaste-v2.0.0-universal.dmg",
      text: "swift test\nmake dmg\nshasum -a 256 dist/MonoPaste-v2.0.0-universal.dmg",
      app: "Terminal",
      bundle: "com.apple.Terminal",
      time: "2h ago",
      pinned: false,
      board: "General"
    }
  ];

  let clips = structuredClone(SAMPLE_CLIPS);
  let activeFilter = "all";
  let activeBoard = "All Pinned";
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
  const boardsBar = document.getElementById("hud-boards");
  const tabButtons = Array.from(document.querySelectorAll(".hud-tab"));
  const boardButtons = Array.from(document.querySelectorAll(".board-pill"));

  const actionsModal = document.getElementById("sim-actions-modal");
  const actionsListEl = document.getElementById("sim-actions-list");
  const quickLookModal = document.getElementById("sim-quicklook-modal");
  const qlTitleEl = document.getElementById("ql-title");
  const qlBodyEl = document.getElementById("ql-body");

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
    }, 2600);
  }

  function filteredClips() {
    const q = searchQuery.trim().toLowerCase();
    return clips
      .filter(function (c) {
        if (activeFilter === "pinned") {
          if (!c.pinned) return false;
          if (activeBoard !== "All Pinned" && c.board !== activeBoard) return false;
        } else if (activeFilter !== "all" && c.kind !== activeFilter) {
          return false;
        }
        if (!q) return true;
        return (
          c.text.toLowerCase().includes(q) ||
          (c.ocrText && c.ocrText.toLowerCase().includes(q)) ||
          c.app.toLowerCase().includes(q)
        );
      })
      .sort(function (a, b) {
        return Number(b.pinned) - Number(a.pinned);
      });
  }

  function escapeHtml(str) {
    return String(str)
      .replaceAll("&", "&amp;")
      .replaceAll("<", "&lt;")
      .replaceAll(">", "&gt;");
  }

  function stripTrackingUrl(raw) {
    try {
      const u = new URL(raw);
      const drop = ["fbclid", "gclid", "si"];
      for (const k of Array.from(u.searchParams.keys())) {
        if (k.startsWith("utm_") || drop.includes(k.toLowerCase())) {
          u.searchParams.delete(k);
        }
      }
      return u.toString();
    } catch {
      return raw;
    }
  }

  function prettyJson(raw) {
    try {
      return JSON.stringify(JSON.parse(raw), null, 2);
    } catch {
      return null;
    }
  }

  function badgeHtml(clip) {
    if (clip.kind === "colors") {
      return '<span class="clip-badge"><span class="color-swatch-dot" style="background:' + escapeHtml(clip.colorHex) + '"></span></span>';
    }
    if (clip.kind === "images") return '<span class="clip-badge mono">▣</span>';
    if (clip.kind === "links") return '<span class="clip-badge mono">↗</span>';
    if (clip.kind === "code") return '<span class="clip-badge mono">&lt;/&gt;</span>';
    return '<span class="clip-badge mono">¶</span>';
  }

  function render() {
    const visible = filteredClips();
    if (!visible.some(function (c) { return c.id === selectedId; })) {
      selectedId = visible.length ? visible[0].id : null;
    }

    countEl.textContent = visible.length + (visible.length === 1 ? " item" : " items");

    tabButtons.forEach(function (btn) {
      const active = btn.dataset.filter === activeFilter;
      btn.classList.toggle("active", active);
      btn.setAttribute("aria-selected", String(active));
    });

    boardsBar.hidden = activeFilter !== "pinned";
    boardButtons.forEach(function (btn) {
      btn.classList.toggle("active", btn.dataset.board === activeBoard);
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
        let extraPill = "";
        if (c.lang) extraPill = '<span class="mini-pill mono">' + escapeHtml(c.lang) + "</span>";
        else if (c.ocrText) extraPill = '<span class="mini-pill mono">OCR</span>';
        return (
          '<button type="button" class="clip-row' + sel + '" data-id="' + c.id + '">' +
            badgeHtml(c) +
            '<span class="clip-meta">' +
              '<span class="clip-title" style="display:block">' + escapeHtml(c.title) + '</span>' +
              '<span class="clip-sub">' +
                '<span>' + escapeHtml(c.app) + '</span>' +
                '<span>·</span>' +
                '<span class="mono">' + escapeHtml(c.time) + '</span>' +
                extraPill +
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
    const kindLabel = (clip.lang || clip.kind).toUpperCase();
    let bodyHtml = "";

    if (clip.kind === "colors") {
      bodyHtml =
        '<div class="color-hero" style="background:' + escapeHtml(clip.colorHex) + '"></div>' +
        '<div style="display:flex;justify-content:space-between;align-items:center">' +
          '<strong class="mono" style="font-size:16px">' + escapeHtml(clip.colorHex) + '</strong>' +
          '<span class="mono" style="font-size:12px;color:var(--muted)">Normalized sRGB Hex</span>' +
        '</div>';
    } else if (clip.kind === "images") {
      bodyHtml =
        '<div style="display:flex;flex-direction:column;align-items:center;gap:8px">' +
          '<svg width="240" height="122" viewBox="0 0 240 122" fill="none" xmlns="http://www.w3.org/2000/svg">' +
            '<rect width="240" height="122" rx="8" fill="#0B0B0D" stroke="rgba(255,255,255,0.14)"/>' +
            '<text x="16" y="34" fill="#FFFFFF" font-family="ui-monospace, monospace" font-size="13" font-weight="700">INVOICE #4092</text>' +
            '<text x="16" y="58" fill="#007AFF" font-family="ui-monospace, monospace" font-size="12">Total: $1,250.00</text>' +
            '<text x="16" y="82" fill="#98989F" font-family="ui-monospace, monospace" font-size="10">iMono Studio · Net 15</text>' +
            '<rect x="16" y="96" width="84" height="8" rx="4" fill="#1F2937"/>' +
          '</svg>' +
          '<div class="ocr-chip-box">' +
            '<div style="display:flex;justify-content:space-between;align-items:center">' +
              '<strong style="color:var(--accent)">Extracted OCR Text</strong>' +
              '<button type="button" class="btn btn-sm btn-secondary" id="sim-copy-ocr">Copy Text from Image</button>' +
            '</div>' +
            '<span class="mono" style="color:var(--muted)">' + escapeHtml(clip.ocrText) + '</span>' +
          '</div>' +
        '</div>';
    } else {
      const style = clip.kind === "links" ? "color:var(--accent);" : "";
      const cls = clip.kind !== "text" ? "mono" : "";
      bodyHtml = '<pre class="' + cls + '" style="' + style + '">' + escapeHtml(clip.text) + '</pre>';
    }

    previewEl.innerHTML =
      '<div class="preview-top">' +
        '<div class="preview-source">' +
          '<strong>' + escapeHtml(clip.app) + '</strong>' +
          '<span class="preview-kind mono">' + escapeHtml(kindLabel) + '</span>' +
          (clip.pinned ? '<span class="mini-pill">' + escapeHtml(clip.board) + '</span>' : '') +
        '</div>' +
        '<div class="preview-actions-top">' +
          '<button type="button" class="btn btn-sm btn-secondary" id="sim-ql-btn">Quick Look</button>' +
          '<button type="button" class="btn btn-sm btn-secondary" id="sim-pin-btn">' + (clip.pinned ? 'Unpin' : 'Pin') + '</button>' +
          '<button type="button" class="btn btn-sm btn-secondary" id="sim-del-btn">Delete</button>' +
        '</div>' +
      '</div>' +
      '<div class="preview-card">' + bodyHtml + '</div>' +
      '<div class="preview-bottom">' +
        '<div class="preview-buttons">' +
          '<button type="button" class="btn btn-sm btn-primary" id="sim-paste-btn">Paste ↵</button>' +
          '<button type="button" class="btn btn-sm btn-secondary" id="sim-actions-btn">Actions ⌘K</button>' +
        '</div>' +
        '<span class="mono" style="font-size:11px;color:var(--muted)">' + escapeHtml(clip.bundle) + '</span>' +
      '</div>';

    document.getElementById("sim-ql-btn").addEventListener("click", function () { openQuickLook(clip); });
    document.getElementById("sim-pin-btn").addEventListener("click", function () { togglePin(clip.id); });
    document.getElementById("sim-del-btn").addEventListener("click", function () { deleteClip(clip.id); });
    document.getElementById("sim-paste-btn").addEventListener("click", function () { showToast("Pasted into active app (⌘V)"); });
    document.getElementById("sim-actions-btn").addEventListener("click", function () { openQuickActions(clip); });
    const ocrBtn = document.getElementById("sim-copy-ocr");
    if (ocrBtn) {
      ocrBtn.addEventListener("click", function () {
        showToast("Copied OCR text from screenshot");
      });
    }
  }

  function openQuickActions(clip) {
    if (!clip) return;
    const actions = [
      { label: "Paste Directly", hint: "↵", fn: function () { showToast("Pasted into active app (⌘V)"); } },
      { label: "Paste as Plain Text", hint: "⌘↵", fn: function () { showToast("Pasted as plain text"); } }
    ];

    if (clip.ocrText) {
      actions.push({ label: "Copy Text from Image (OCR)", hint: "Vision", fn: function () { showToast("Copied OCR text: Invoice #4092"); } });
    }
    if (prettyJson(clip.text)) {
      actions.push({
        label: "Format / Pretty-Print JSON",
        hint: "JSON",
        fn: function () {
          clip.text = prettyJson(clip.text);
          showToast("Formatted JSON & copied");
          render();
        }
      });
    }
    if (clip.kind === "links") {
      actions.push({
        label: "Strip URL Tracking Parameters",
        hint: "utm_*",
        fn: function () {
          clip.text = stripTrackingUrl(clip.text);
          clip.title = clip.text;
          showToast("Stripped tracking params & copied");
          render();
        }
      });
    }
    if (clip.kind === "text" || clip.kind === "code") {
      actions.push({
        label: "Transform Case → UPPERCASE",
        hint: "Case",
        fn: function () {
          clip.text = clip.text.toUpperCase();
          clip.title = clip.text.split("\n")[0];
          showToast("Copied UPPERCASE");
          render();
        }
      });
    }
    actions.push({
      label: "Move to Pin Board: Code",
      hint: "Board",
      fn: function () {
        clip.pinned = true;
        clip.board = "Code";
        showToast("Pinned to Code board");
        render();
      }
    });

    actionsListEl.innerHTML = actions
      .map(function (a, i) {
        return (
          '<button type="button" class="sim-action-btn" data-idx="' + i + '">' +
            '<span>' + escapeHtml(a.label) + '</span>' +
            '<span class="mono" style="font-size:11px;opacity:0.7">' + escapeHtml(a.hint) + '</span>' +
          '</button>'
        );
      })
      .join("");

    actionsListEl.querySelectorAll(".sim-action-btn").forEach(function (btn) {
      btn.addEventListener("click", function () {
        const idx = Number(btn.dataset.idx);
        actionsModal.hidden = true;
        actions[idx].fn();
      });
    });

    actionsModal.hidden = false;
  }

  function openQuickLook(clip) {
    if (!clip) return;
    qlTitleEl.textContent = "Quick Look · " + (clip.lang || clip.kind.toUpperCase());
    if (clip.ocrText) {
      qlBodyEl.innerHTML =
        '<p class="mono" style="margin-top:0;color:var(--muted)">1440×900 PNG · On-Device Vision OCR</p>' +
        '<pre class="mono" style="background:var(--fill);padding:12px;border-radius:8px">' + escapeHtml(clip.ocrText) + '</pre>';
    } else if (clip.kind === "colors") {
      qlBodyEl.innerHTML =
        '<div class="color-hero" style="height:120px;background:' + escapeHtml(clip.colorHex) + '"></div>' +
        '<p class="mono">Hex: ' + escapeHtml(clip.colorHex) + '</p>';
    } else {
      qlBodyEl.innerHTML = '<pre class="mono" style="white-space:pre-wrap;margin:0">' + escapeHtml(clip.text) + '</pre>';
    }
    quickLookModal.hidden = false;
  }

  function togglePin(id) {
    const target = clips.find(function (c) { return c.id === id; });
    if (!target) return;
    target.pinned = !target.pinned;
    showToast(target.pinned ? "Pinned to " + target.board : "Unpinned");
    render();
  }

  function deleteClip(id) {
    clips = clips.filter(function (c) { return c.id !== id; });
    showToast("Deleted clip & orphaned files");
    render();
  }

  document.querySelectorAll("[data-close='actions']").forEach(function (el) {
    el.addEventListener("click", function () { actionsModal.hidden = true; });
  });
  document.querySelectorAll("[data-close='quicklook']").forEach(function (el) {
    el.addEventListener("click", function () { quickLookModal.hidden = true; });
  });

  document.getElementById("sim-actions-trigger").addEventListener("click", function () {
    const clip = filteredClips().find(function (c) { return c.id === selectedId; });
    openQuickActions(clip);
  });
  document.getElementById("sim-quicklook-trigger").addEventListener("click", function () {
    const clip = filteredClips().find(function (c) { return c.id === selectedId; });
    openQuickLook(clip);
  });

  listEl.addEventListener("click", function (e) {
    const row = e.target.closest(".clip-row");
    if (!row) return;
    selectedId = row.dataset.id;
    render();
  });

  tabButtons.forEach(function (btn) {
    btn.addEventListener("click", function () {
      activeFilter = btn.dataset.filter;
      render();
    });
  });

  boardButtons.forEach(function (btn) {
    btn.addEventListener("click", function () {
      activeBoard = btn.dataset.board;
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
    const currentClip = visible[idx] || visible[0];

    if (e.key === "Escape") {
      actionsModal.hidden = true;
      quickLookModal.hidden = true;
      return;
    }
    if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
      e.preventDefault();
      openQuickActions(currentClip);
      return;
    }
    if (e.key === " " && document.activeElement !== searchInput) {
      e.preventDefault();
      if (!quickLookModal.hidden) quickLookModal.hidden = true;
      else openQuickLook(currentClip);
      return;
    }
    if (e.key === "ArrowDown" && visible.length) {
      e.preventDefault();
      selectedId = visible[Math.min(visible.length - 1, Math.max(0, idx) + 1)].id;
      render();
    } else if (e.key === "ArrowUp" && visible.length) {
      e.preventDefault();
      selectedId = visible[Math.max(0, idx - 1)].id;
      render();
    } else if (e.key === "Enter") {
      e.preventDefault();
      showToast(e.metaKey ? "Pasted as plain text (⌘↵)" : "Pasted into active app (⌘V)");
    } else if (document.activeElement !== searchInput && e.key.toLowerCase() === "p" && currentClip) {
      e.preventDefault();
      togglePin(currentClip.id);
    }
  });

  resetBtn.addEventListener("click", function () {
    clips = structuredClone(SAMPLE_CLIPS);
    activeFilter = "all";
    activeBoard = "All Pinned";
    searchQuery = "";
    searchInput.value = "";
    selectedId = clips[0].id;
    actionsModal.hidden = true;
    quickLookModal.hidden = true;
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
