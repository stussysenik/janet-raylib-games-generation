// Prompt To Game — marketplace frontend.
// Vanilla JS, no build step. Talks to the Janet HTTP API.

(function () {
  "use strict";

  var $ = function (sel) { return document.querySelector(sel); };
  var el = function (tag, attrs) {
    var n = document.createElement(tag);
    if (attrs) for (var k in attrs) {
      if (k === "class") n.className = attrs[k];
      else if (k === "text") n.textContent = attrs[k];
      else if (k === "html") n.innerHTML = attrs[k];
      else if (k.slice(0, 2) === "on" && typeof attrs[k] === "function") {
        n.addEventListener(k.slice(2).toLowerCase(), attrs[k]);
      } else if (attrs[k] != null) n.setAttribute(k, attrs[k]);
    }
    return n;
  };

  var API = "";

  // --- escaping ---
  function esc(s) {
    return String(s == null ? "" : s)
      .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;");
  }

  function priceTag(t) {
    var cls = t.price === 0 ? "tag free" : "tag price";
    var label = t.price === 0 ? "FREE" : ("$" + t.price);
    return '<span class="' + cls + '">' + label + "</span>";
  }

  // --- template thumbnails (inline SVG) ---
  function thumbHtml(t) {
    var art = {
      pong: function () {
        return '<svg viewBox="0 0 320 200" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Pong">' +
          '<defs><linearGradient id="pong-bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#1e293b"/><stop offset="100%" stop-color="#0f172a"/></linearGradient></defs>' +
          '<rect width="320" height="200" fill="url(#pong-bg)"/>' +
          '<rect x="20" y="65" width="12" height="70" rx="4" fill="#818cf8"/>' +
          '<rect x="288" y="85" width="12" height="70" rx="4" fill="#22d3ee"/>' +
          '<circle cx="160" cy="100" r="9" fill="#fbbf24"/>' +
          '<g stroke="#334155" stroke-width="2" stroke-dasharray="8 12" stroke-linecap="round"><line x1="160" y1="16" x2="160" y2="184"/></g>' +
          '<text x="60" y="50" fill="#818cf8" font-size="14" font-family="monospace" font-weight="600">2</text>' +
          '<text x="250" y="50" fill="#22d3ee" font-size="14" font-family="monospace" font-weight="600">3</text>' +
          "</svg>";
      },
      snake: function () {
        var cells = [[36, 100], [52, 100], [68, 100], [84, 100], [100, 84], [116, 68], [132, 68], [148, 52]];
        var segs = cells.map(function (c, i) {
          var opacity = 0.5 + (i / cells.length) * 0.5;
          return '<rect x="' + c[0] + '" y="' + c[1] + '" width="14" height="14" rx="3" fill="#10b981" opacity="' + opacity.toFixed(2) + '"/>';
        }).join("");
        return '<svg viewBox="0 0 320 200" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Snake">' +
          '<defs><linearGradient id="snake-bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0%" stop-color="#0f172a"/><stop offset="100%" stop-color="#1a1a2e"/></linearGradient></defs>' +
          '<rect width="320" height="200" fill="url(#snake-bg)"/>' +
          segs +
          '<circle cx="43" cy="107" r="3" fill="#fff"/>' +
          '<circle cx="43" cy="107" r="6" fill="none" stroke="#10b981" stroke-width="1" opacity="0.3"/>' +
          '<rect x="240" y="40" width="14" height="14" rx="3" fill="#ef4444"/>' +
          '<circle cx="247" cy="47" r="3" fill="#fbbf24"/>' +
          '<text x="160" y="185" fill="#64748b" font-size="10" text-anchor="middle" font-family="monospace" letter-spacing="4">SNAKE</text>' +
          "</svg>";
      },
      dodger: function () {
        var drops = [];
        for (var i = 0; i < 18; i++) {
          var x = 24 + (i % 9) * 32 + (i * 17) % 23;
          var y = 16 + (i * 41) % 148;
          var op = 0.4 + (i % 5) * 0.12;
          drops.push('<rect x="' + x + '" y="' + y + '" width="10" height="16" rx="3" fill="#ef4444" opacity="' + op.toFixed(2) + '"/>');
        }
        return '<svg viewBox="0 0 320 200" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Dodger">' +
          '<defs><linearGradient id="dodger-bg" x1="0" y1="1" x2="0" y2="0"><stop offset="0%" stop-color="#0c0a09"/><stop offset="100%" stop-color="#1c1917"/></linearGradient></defs>' +
          '<rect width="320" height="200" fill="url(#dodger-bg)"/>' +
          drops.join("") +
          '<rect x="146" y="158" width="28" height="28" rx="6" fill="#fbbf24"/>' +
          '<rect x="152" y="164" width="6" height="6" rx="1" fill="#0c0a09"/>' +
          '<rect x="162" y="164" width="6" height="6" rx="1" fill="#0c0a09"/>' +
          '<text x="160" y="185" fill="#78716c" font-size="10" text-anchor="middle" font-family="monospace" letter-spacing="4">DODGER</text>' +
          "</svg>";
      },
      platformer: function () {
        return '<svg viewBox="0 0 320 200" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Platformer">' +
          '<defs><linearGradient id="plat-bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0%" stop-color="#0b1020"/><stop offset="100%" stop-color="#1e1b4b"/></linearGradient></defs>' +
          '<rect width="320" height="200" fill="url(#plat-bg)"/>' +
          '<rect x="16" y="160" width="100" height="18" rx="3" fill="#334155"/>' +
          '<rect x="130" y="128" width="80" height="18" rx="3" fill="#334155"/>' +
          '<rect x="230" y="94" width="70" height="18" rx="3" fill="#334155"/>' +
          '<circle cx="50" y="86" r="8" fill="#fbbf24"/>' +
          '<circle cx="170" y="56" r="8" fill="#fbbf24"/>' +
          '<circle cx="260" y="30" r="8" fill="#fbbf24"/>' +
          '<rect x="86" y="126" width="28" height="38" rx="6" fill="#8b5cf6"/>' +
          '<rect x="94" y="132" width="5" height="5" rx="1" fill="#fff"/>' +
          '<rect x="104" y="132" width="5" height="5" rx="1" fill="#fff"/>' +
          '<text x="160" y="185" fill="#64748b" font-size="10" text-anchor="middle" font-family="monospace" letter-spacing="3">PLATFORMER</text>' +
          "</svg>";
      }
    };
    return (art[t.id] || function () {
      return '<svg viewBox="0 0 320 200" xmlns="http://www.w3.org/2000/svg"><rect width="320" height="200" fill="var(--bg-subtle)"/><text x="160" y="105" fill="var(--ink-faint)" font-size="14" text-anchor="middle" font-family="sans-serif">' + esc(t.name) + "</text></svg>";
    })();
  }

  function cardHtml(t) {
    var d = el("div", { class: "card" });
    d.appendChild(el("div", { class: "thumb", html: thumbHtml(t) }));
    var body = el("div", { class: "body" });
    body.appendChild(el("div", { class: "name", html: esc(t.name) + " " + priceTag(t) }));
    body.appendChild(el("p", { class: "tagline", text: t.tagline }));
    body.appendChild(el("p", { class: "desc", text: t.description }));
    var meta = el("div", { class: "meta" });
    (t.genres || []).slice(0, 3).forEach(function (g) {
      meta.appendChild(el("span", { class: "tag", text: g }));
    });
    body.appendChild(meta);
    d.appendChild(body);
    return d;
  }

  // --- API calls ---
  function api(method, path, body) {
    var opts = { method: method, headers: {} };
    if (body !== undefined) {
      opts.headers["content-type"] = "text/plain";
      opts.body = typeof body === "string" ? body : JSON.stringify(body);
    }
    return fetch(API + path, opts).then(function (res) {
      var ct = res.headers.get("content-type") || "";
      var p = ct.indexOf("json") >= 0 ? res.json() : res.text();
      return p.then(function (data) { return { ok: res.ok, status: res.status, data: data }; });
    });
  }

  // --- theme toggle ---
  function initTheme() {
    var saved = localStorage.getItem("ptg-theme");
    var prefersDark = window.matchMedia("(prefers-color-scheme: dark)").matches;
    var theme = saved || (prefersDark ? "dark" : "light");
    document.documentElement.setAttribute("data-theme", theme);

    $("#theme-toggle").addEventListener("click", function () {
      var current = document.documentElement.getAttribute("data-theme");
      var next = current === "dark" ? "light" : "dark";
      document.documentElement.setAttribute("data-theme", next);
      localStorage.setItem("ptg-theme", next);
    });
  }

  // --- status ---
  function refreshStatus() {
    api("GET", "/api/health").then(function (r) {
      var dot = $("#status-dot");
      var txt = $("#status-text");
      var fs = $("#footer-status");
      if (r.ok && r.data && r.data.status === "ok") {
        dot.className = "dot ok";
        txt.textContent = "online · " + (r.data.templates || 0) + " templates";
        if (fs) fs.textContent = "Janet " + (r.data.janet || "") + (r.data.llm ? " · LLM on" : "");
      } else {
        dot.className = "dot bad";
        txt.textContent = "degraded";
      }
    }).catch(function () {
      $("#status-dot").className = "dot bad";
      $("#status-text").textContent = "offline";
    });
  }

  // --- catalog ---
  var catalogData = [];
  function loadCatalog(q) {
    var path = "/api/templates" + (q ? "?q=" + encodeURIComponent(q) : "");
    return api("GET", path).then(function (r) {
      catalogData = (r.data && r.data.templates) || [];
      renderCatalog();
    }).catch(function () {
      $("#catalog-grid").innerHTML = '<p class="empty">Could not load templates.<br><span style="font-size:12px">Is the API running?</span></p>';
    });
  }
  function renderCatalog() {
    var grid = $("#catalog-grid");
    grid.innerHTML = "";
    if (!catalogData.length) {
      grid.innerHTML = '<p class="empty">No templates match your search.</p>';
      return;
    }
    catalogData.forEach(function (t) { grid.appendChild(cardHtml(t)); });
  }

  // --- recent games ---
  function loadRecent() {
    return api("GET", "/api/games").then(function (r) {
      renderRecent((r.data && r.data.games) || []);
    }).catch(function () {
      $("#recent-grid").innerHTML = '<p class="empty">Could not load games.</p>';
    });
  }
  function renderRecent(games) {
    var grid = $("#recent-grid");
    grid.innerHTML = "";
    if (!games.length) {
      grid.innerHTML = '<p class="empty">No games yet — generate one above to see it here.</p>';
      return;
    }
    games.forEach(function (g) {
      var card = el("div", { class: "card" });
      var body = el("div", { class: "body" });
      body.appendChild(el("div", { class: "name", text: g.templateName || g.template }));
      body.appendChild(el("p", { class: "tagline", text: (g.prompt || "").slice(0, 80) }));
      var meta = el("div", { class: "meta" });
      var statusTag = el("span", { class: "tag", text: g.status });
      if (g.status === "ready") statusTag.classList.add("free");
      meta.appendChild(statusTag);
      meta.appendChild(el("span", { class: "tag", text: g.template }));
      body.appendChild(meta);
      var linkWrap = el("div", { style: "margin-top:4px" });
      var a = el("a", { href: "/api/games/" + encodeURIComponent(g.id) + "/source", class: "desc", text: "View source →" });
      a.setAttribute("target", "_blank");
      linkWrap.appendChild(a);
      body.appendChild(linkWrap);
      card.appendChild(body);
      grid.appendChild(card);
    });
  }

  // --- generation ---
  function runGeneration(prompt) {
    var go = $("#prompt-go");
    var result = $("#result");
    var goText = $(".go-text");
    go.disabled = true;
    if (goText) goText.textContent = "Generating…";
    result.hidden = true;
    result.className = "result";
    result.innerHTML = "";

    // Animate demo code while generating
    var demoCode = $("#demo-code");
    var originalDemo = demoCode ? demoCode.innerHTML : "";

    return api("POST", "/api/generate", prompt).then(function (r) {
      go.disabled = false;
      if (goText) goText.textContent = "Generate";
      if (r.ok && r.data && r.data.id) {
        var d = r.data;
        result.className = "result ok";
        var genres = (d.matchedGenres || d["matched-genres"] || []).join(", ") || "—";
        var mechs = (d.matchedMechanics || d["matched-mechanics"] || []).join(", ") || "—";
        var srcPath = d["source-path"] || ((d.build && d.build.native) + ".janet");
        result.innerHTML =
          '<div class="row"><strong>' + esc(d.templateName || d.template) + '</strong>' +
          '<span class="muted">' + esc(d.id) + '</span></div>' +
          '<div class="row muted" style="margin-top:6px">' +
          '<span>genres: ' + esc(genres) + '</span>' +
          '<span>mechanics: ' + esc(mechs) + '</span>' +
          (d.enhanced ? '<span>LLM-enhanced</span>' : "") +
          "</div>" +
          '<div style="margin-top:10px"><a href="/api/games/' + esc(d.id) + '/source" target="_blank">View generated source →</a>' +
          '<span class="muted" style="margin-left:12px"><code>' + esc(srcPath) + "</code></span></div>";
        result.hidden = false;
        loadRecent();
      } else {
        throw new Error((r.data && (r.data.error || r.data.message)) || ("HTTP " + r.status));
      }
    }).catch(function (err) {
      go.disabled = false;
      if (goText) goText.textContent = "Generate";
      result.className = "result err";
      result.textContent = "Generation failed: " + (err.message || err);
      result.hidden = false;
    });
  }

  // --- wire up ---
  function init() {
    initTheme();
    refreshStatus();
    loadCatalog();
    loadRecent();

    // Refresh status periodically
    setInterval(refreshStatus, 30000);

    $("#prompt-form").addEventListener("submit", function (e) {
      e.preventDefault();
      var v = ($("#prompt-input").value || "").trim();
      if (!v) return;
      runGeneration(v);
    });

    document.querySelectorAll(".chip").forEach(function (chip) {
      chip.addEventListener("click", function () {
        var p = chip.getAttribute("data-prompt");
        $("#prompt-input").value = p;
        $("#prompt-input").focus();
        runGeneration(p);
      });
    });

    var search = $("#catalog-search");
    var searchTimer = null;
    search.addEventListener("input", function () {
      var v = search.value.trim();
      clearTimeout(searchTimer);
      searchTimer = setTimeout(function () { loadCatalog(v); }, 200);
    });

    $("#recent-refresh").addEventListener("click", loadRecent);

    // Smooth scroll for anchor links
    document.querySelectorAll('a[href^="#"]').forEach(function (a) {
      a.addEventListener("click", function (e) {
        var target = document.querySelector(a.getAttribute("href"));
        if (target) {
          e.preventDefault();
          target.scrollIntoView({ behavior: "smooth", block: "start" });
        }
      });
    });
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", init);
  } else {
    init();
  }
})();
