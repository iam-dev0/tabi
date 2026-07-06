// =============================================================================
// Simple Subscription Tracker — Admin Panel
// =============================================================================
// Vanilla JS, dependency-free except for the supabase-js UMD global loaded from
// the CDN in index.html (window.supabase) and the credentials from config.js
// (window.SUPABASE_URL / window.SUPABASE_ANON_KEY).
//
// SECURITY MODEL (see supabase/schema.sql):
//   * This panel uses the ANON (publishable) key ONLY. It is safe to embed:
//     Row Level Security — not this client — decides what may be written.
//   * Reading the `services` catalog is allowed for everyone.
//   * INSERT / UPDATE / DELETE are allowed ONLY for users present in
//     public.admins. A signed-in-but-not-admin user (or an anonymous one) will
//     have writes rejected BY THE DATABASE. We surface that as a friendly error.
//   * The service_role / secret key MUST NEVER appear here. We never log keys
//     or tokens.
//
// DOM CONTRACT (ids/classes index.html must provide — kept consistent here):
//   Auth:
//     #auth-section            container shown when signed OUT
//     #app-section             container shown when signed IN
//     #auth-form               <form> wrapping email/password
//     #auth-email              <input type="email">
//     #auth-password           <input type="password">
//     #auth-signin-btn         sign-in submit button
//     #auth-signup-btn         (optional) sign-up button
//     #auth-signout-btn        sign-out button
//     #auth-error              element for auth error/info text
//     #auth-user-email         shows the current user's email when signed in
//     #admin-badge             (optional) element toggled to show admin status
//
//   Catalog list / search:
//     #search-input            client-side (and optional RPC) filter box
//     #refresh-btn             reload button
//     #services-tbody          <tbody> the rows are rendered into
//     #row-count               element showing "N services"
//     #list-error              element for list-level error text
//     #loading-indicator       (optional) shown while loading
//
//   Editor form (add / edit):
//     #service-form            <form> for create/update
//     #form-title              heading text ("Add service" / "Edit …")
//     #new-service-btn         opens the form blank for a new service
//     #f-id                    text input (primary key slug)
//     #f-name                  text input
//     #f-category              <select> of SubscriptionCategory raw values
//     #f-icon-type             <select> of IconType raw values
//     #f-symbol-name           text input (SF Symbol fallback)
//     #f-icon-url              text input (remote logo URL)
//     #f-brand-color-hex       text/color input ("#RRGGBB")
//     #f-website-url           text input (bare domain)
//     #f-popular               checkbox
//     #f-aliases               text input (comma-separated)
//     #icon-preview            <img> live preview of #f-icon-url
//     #icon-preview-fallback   (optional) shown when the image fails to load
//     #save-btn                save (insert/update) button
//     #cancel-btn              cancel/reset button
//     #delete-btn              delete current row button
//     #form-error              element for form-level error text
// =============================================================================

(function () {
  "use strict";

  // ---------------------------------------------------------------------------
  // Constants mirrored from the Swift contract / supabase schema.
  // ---------------------------------------------------------------------------
  // SubscriptionCategory raw values (Models/Subscription.swift).
  const CATEGORIES = [
    "streaming",
    "music",
    "cloud",
    "software",
    "gaming",
    "fitness",
    "food",
    "education",
    "finance",
    "other",
  ];

  // IconType raw values (Models/Subscription.swift).
  const ICON_TYPES = ["symbol", "remote", "monogram"];

  const DEFAULT_BRAND_COLOR = "#5B6CFF";
  const DEFAULT_SYMBOL = "square.grid.2x2.fill";

  // ---------------------------------------------------------------------------
  // Tiny DOM helpers.
  // ---------------------------------------------------------------------------
  const $ = (id) => document.getElementById(id);

  function on(el, event, handler) {
    if (el) el.addEventListener(event, handler);
  }

  function setText(el, text) {
    if (el) el.textContent = text == null ? "" : String(text);
  }

  function show(el, visible) {
    if (!el) return;
    el.hidden = !visible;
    // Also toggle a class so CSS can animate / override if it wants to.
    el.classList.toggle("is-hidden", !visible);
  }

  function escapeHtml(value) {
    if (value == null) return "";
    return String(value)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  function escapeAttr(value) {
    return escapeHtml(value);
  }

  // Turn an unknown error into a short, user-friendly string. Never leaks keys.
  function friendlyError(error, context) {
    if (!error) return "";
    const code = error.code || error.status || "";
    const raw = (error.message || error.error_description || String(error) || "").trim();
    const lower = raw.toLowerCase();

    // RLS rejection of a write by a non-admin (or anon) shows up as a
    // permission / policy violation. PostgREST surfaces code 42501.
    if (
      code === "42501" ||
      code === 401 ||
      code === 403 ||
      lower.includes("row-level security") ||
      lower.includes("row level security") ||
      lower.includes("violates row-level") ||
      lower.includes("permission denied") ||
      lower.includes("not allowed")
    ) {
      return "You don't have permission to make that change. Only admins (users in public.admins) can edit the catalog.";
    }

    if (lower.includes("invalid login credentials")) {
      return "Incorrect email or password.";
    }
    if (lower.includes("email not confirmed")) {
      return "Please confirm your email address before signing in.";
    }
    if (code === "23505" || lower.includes("duplicate key")) {
      return "A service with that id already exists. Use a unique id, or edit the existing one.";
    }
    if (lower.includes("failed to fetch") || lower.includes("networkerror")) {
      return "Network error — check your connection and the Supabase URL in config.js.";
    }

    const prefix = context ? context + ": " : "";
    return prefix + (raw || "Something went wrong.");
  }

  // ---------------------------------------------------------------------------
  // Supabase client.
  // ---------------------------------------------------------------------------
  let client = null;

  function initClient() {
    if (!window.supabase || typeof window.supabase.createClient !== "function") {
      throw new Error(
        "supabase-js failed to load. Check the CDN <script> tag in index.html."
      );
    }
    if (!window.SUPABASE_URL || !window.SUPABASE_ANON_KEY) {
      throw new Error(
        "Missing Supabase credentials. Copy config.example.js to config.js and fill in SUPABASE_URL and SUPABASE_ANON_KEY."
      );
    }
    return window.supabase.createClient(
      window.SUPABASE_URL,
      window.SUPABASE_ANON_KEY
    );
  }

  // ---------------------------------------------------------------------------
  // App state.
  // ---------------------------------------------------------------------------
  const state = {
    user: null,
    isAdmin: false,
    services: [], // full catalog cached from the last load
    editingId: null, // id of the row being edited, or null when creating
    busy: false,
  };

  // ---------------------------------------------------------------------------
  // Auth.
  // ---------------------------------------------------------------------------
  function reflectAuthUI() {
    const signedIn = !!state.user;
    show($("app-section"), signedIn);
    show($("auth-section"), !signedIn);
    setText($("auth-user-email"), state.user ? state.user.email || "" : "");

    const badge = $("admin-badge");
    if (badge) {
      if (signedIn) {
        show(badge, true);
        setText(
          badge,
          state.isAdmin ? "Admin" : "Read-only (not an admin)"
        );
        badge.classList.toggle("is-admin", state.isAdmin);
        badge.classList.toggle("is-readonly", !state.isAdmin);
      } else {
        show(badge, false);
      }
    }
  }

  // Best-effort check of whether the signed-in user is an admin. RLS lets a
  // user read only their OWN public.admins row, so a returned row => admin.
  // This is purely a UX hint; the database remains the real gate on writes.
  async function refreshAdminStatus() {
    state.isAdmin = false;
    if (!state.user) return;
    try {
      const { data, error } = await client
        .from("admins")
        .select("user_id")
        .eq("user_id", state.user.id)
        .maybeSingle();
      if (!error && data) state.isAdmin = true;
    } catch (_) {
      // Non-fatal: leave isAdmin false and let writes be gated by RLS.
    }
  }

  async function handleSignIn(event) {
    if (event) event.preventDefault();
    const email = ($("auth-email")?.value || "").trim();
    const password = $("auth-password")?.value || "";
    setText($("auth-error"), "");

    if (!email || !password) {
      setText($("auth-error"), "Enter both an email and a password.");
      return;
    }

    setAuthBusy(true);
    try {
      const { error } = await client.auth.signInWithPassword({
        email,
        password,
      });
      if (error) {
        setText($("auth-error"), friendlyError(error));
        return;
      }
      // onAuthStateChange will pick up the session and refresh the UI.
      if ($("auth-password")) $("auth-password").value = "";
    } catch (error) {
      setText($("auth-error"), friendlyError(error));
    } finally {
      setAuthBusy(false);
    }
  }

  async function handleSignUp(event) {
    if (event) event.preventDefault();
    const email = ($("auth-email")?.value || "").trim();
    const password = $("auth-password")?.value || "";
    setText($("auth-error"), "");

    if (!email || !password) {
      setText($("auth-error"), "Enter both an email and a password.");
      return;
    }

    setAuthBusy(true);
    try {
      const { data, error } = await client.auth.signUp({ email, password });
      if (error) {
        setText($("auth-error"), friendlyError(error));
        return;
      }
      if (data && data.session) {
        // Auto-confirm is on — we're signed in immediately.
        if ($("auth-password")) $("auth-password").value = "";
      } else {
        // Email confirmation required.
        setText(
          $("auth-error"),
          "Account created. Check your email to confirm, then sign in. " +
            "An admin must add your user id to public.admins before you can edit the catalog."
        );
      }
    } catch (error) {
      setText($("auth-error"), friendlyError(error));
    } finally {
      setAuthBusy(false);
    }
  }

  async function handleSignOut() {
    setText($("auth-error"), "");
    try {
      await client.auth.signOut();
    } catch (error) {
      setText($("auth-error"), friendlyError(error));
    }
    // onAuthStateChange flips the UI back to the auth screen.
  }

  function setAuthBusy(busy) {
    const btn = $("auth-signin-btn");
    const up = $("auth-signup-btn");
    if (btn) btn.disabled = busy;
    if (up) up.disabled = busy;
  }

  // ---------------------------------------------------------------------------
  // Catalog loading + rendering.
  // ---------------------------------------------------------------------------
  async function loadServices() {
    setText($("list-error"), "");
    show($("loading-indicator"), true);
    try {
      const { data, error } = await client
        .from("services")
        .select("*")
        .order("popular", { ascending: false })
        .order("name");
      if (error) {
        setText($("list-error"), friendlyError(error, "Failed to load catalog"));
        return;
      }
      state.services = Array.isArray(data) ? data : [];
      renderRows();
    } catch (error) {
      setText($("list-error"), friendlyError(error, "Failed to load catalog"));
    } finally {
      show($("loading-indicator"), false);
    }
  }

  function currentQuery() {
    return ($("search-input")?.value || "").trim().toLowerCase();
  }

  function matchesQuery(svc, q) {
    if (!q) return true;
    const haystacks = [
      svc.id,
      svc.name,
      svc.category,
      svc.website_url,
      ...(Array.isArray(svc.aliases) ? svc.aliases : []),
    ];
    return haystacks.some((h) => (h || "").toLowerCase().includes(q));
  }

  function renderRows() {
    const tbody = $("services-tbody");
    if (!tbody) return;

    const q = currentQuery();
    const rows = state.services.filter((svc) => matchesQuery(svc, q));

    setText($("row-count"), `${rows.length} service${rows.length === 1 ? "" : "s"}`);

    if (rows.length === 0) {
      tbody.innerHTML =
        '<tr><td colspan="6" class="empty-row">No services match.</td></tr>';
      return;
    }

    tbody.innerHTML = rows
      .map((svc) => {
        const aliases = Array.isArray(svc.aliases) ? svc.aliases.join(", ") : "";
        const color = svc.brand_color_hex || DEFAULT_BRAND_COLOR;
        const iconCell = svc.icon_url
          ? `<img class="row-icon" src="${escapeAttr(svc.icon_url)}" alt="" loading="lazy"
                 onerror="this.style.display='none';this.nextElementSibling.style.display='inline-flex';" />
             <span class="row-icon-fallback" style="display:none;background:${escapeAttr(
               color
             )}">${escapeHtml((svc.name || "?").slice(0, 1).toUpperCase())}</span>`
          : `<span class="row-icon-fallback" style="background:${escapeAttr(
              color
            )}">${escapeHtml((svc.name || "?").slice(0, 1).toUpperCase())}</span>`;

        return `<tr data-id="${escapeAttr(svc.id)}">
          <td class="cell-icon">${iconCell}</td>
          <td class="cell-name">
            <div class="name">${escapeHtml(svc.name)}</div>
            <div class="sub">${escapeHtml(svc.id)}</div>
          </td>
          <td class="cell-category">${escapeHtml(svc.category)}</td>
          <td class="cell-popular">${svc.popular ? "★" : ""}</td>
          <td class="cell-aliases" title="${escapeAttr(aliases)}">${escapeHtml(
          aliases
        )}</td>
          <td class="cell-actions">
            <button type="button" class="btn-edit" data-action="edit" data-id="${escapeAttr(
              svc.id
            )}">Edit</button>
            <button type="button" class="btn-delete" data-action="delete" data-id="${escapeAttr(
              svc.id
            )}">Delete</button>
          </td>
        </tr>`;
      })
      .join("");
  }

  // Optional server-side search via the search_services RPC. Falls back to the
  // client-side filter if the RPC errors. Kept debounced by the caller.
  async function runRpcSearch(query) {
    try {
      const { data, error } = await client.rpc("search_services", { query });
      if (error) {
        // Non-fatal — client-side filtering still works on the cached list.
        renderRows();
        return;
      }
      if (Array.isArray(data)) {
        // Merge RPC results into the cache so Edit still finds full rows.
        const byId = new Map(state.services.map((s) => [s.id, s]));
        for (const row of data) byId.set(row.id, row);
        state.services = Array.from(byId.values()).sort((a, b) => {
          if (a.popular !== b.popular) return a.popular ? -1 : 1;
          return (a.name || "").localeCompare(b.name || "");
        });
      }
    } catch (_) {
      // ignore — fall back to client-side rendering below
    }
    renderRows();
  }

  // ---------------------------------------------------------------------------
  // Editor form.
  // ---------------------------------------------------------------------------
  function populateSelect(selectEl, values, selected) {
    if (!selectEl) return;
    selectEl.innerHTML = values
      .map(
        (v) =>
          `<option value="${escapeAttr(v)}"${
            v === selected ? " selected" : ""
          }>${escapeHtml(v)}</option>`
      )
      .join("");
  }

  function buildCategoryAndIconOptions() {
    populateSelect($("f-category"), CATEGORIES, "other");
    populateSelect($("f-icon-type"), ICON_TYPES, "remote");
  }

  function resetFormForNew() {
    state.editingId = null;
    setText($("form-title"), "Add service");
    setText($("form-error"), "");

    const map = {
      "f-id": "",
      "f-name": "",
      "f-symbol-name": DEFAULT_SYMBOL,
      "f-icon-url": "",
      "f-brand-color-hex": DEFAULT_BRAND_COLOR,
      "f-website-url": "",
      "f-aliases": "",
    };
    for (const [id, val] of Object.entries(map)) {
      const el = $(id);
      if (el) el.value = val;
    }
    populateSelect($("f-category"), CATEGORIES, "other");
    populateSelect($("f-icon-type"), ICON_TYPES, "remote");
    if ($("f-popular")) $("f-popular").checked = false;
    if ($("f-id")) $("f-id").disabled = false; // id is editable when creating

    const del = $("delete-btn");
    if (del) show(del, false);

    updateIconPreview();
    const idEl = $("f-id");
    if (idEl) idEl.focus();
  }

  function fillFormFromService(svc) {
    state.editingId = svc.id;
    setText($("form-title"), `Edit ${svc.name || svc.id}`);
    setText($("form-error"), "");

    const setVal = (id, val) => {
      const el = $(id);
      if (el) el.value = val == null ? "" : String(val);
    };
    setVal("f-id", svc.id);
    setVal("f-name", svc.name);
    setVal("f-symbol-name", svc.symbol_name);
    setVal("f-icon-url", svc.icon_url);
    setVal("f-brand-color-hex", svc.brand_color_hex || DEFAULT_BRAND_COLOR);
    setVal("f-website-url", svc.website_url);
    setVal(
      "f-aliases",
      Array.isArray(svc.aliases) ? svc.aliases.join(", ") : ""
    );
    populateSelect($("f-category"), CATEGORIES, svc.category || "other");
    populateSelect($("f-icon-type"), ICON_TYPES, svc.icon_type || "remote");
    if ($("f-popular")) $("f-popular").checked = !!svc.popular;
    // The id is the primary key — don't let it change during an edit.
    if ($("f-id")) $("f-id").disabled = true;

    const del = $("delete-btn");
    if (del) show(del, true);

    updateIconPreview();
  }

  function openEditor(id) {
    const svc = state.services.find((s) => s.id === id);
    if (svc) {
      fillFormFromService(svc);
    } else {
      resetFormForNew();
    }
    const form = $("service-form");
    if (form) form.scrollIntoView({ behavior: "smooth", block: "start" });
  }

  // Parse "a, b ,c" -> ["a","b","c"] (trimmed, de-duped, empties dropped).
  function parseAliases(raw) {
    if (!raw) return [];
    const seen = new Set();
    const out = [];
    for (const part of String(raw).split(",")) {
      const t = part.trim();
      if (t && !seen.has(t.toLowerCase())) {
        seen.add(t.toLowerCase());
        out.push(t);
      }
    }
    return out;
  }

  function readFormPayload() {
    const id = ($("f-id")?.value || "").trim();
    const name = ($("f-name")?.value || "").trim();
    const category = $("f-category")?.value || "other";
    const iconType = $("f-icon-type")?.value || "remote";
    const symbolName = ($("f-symbol-name")?.value || "").trim();
    const iconURL = ($("f-icon-url")?.value || "").trim();
    let brandColor = ($("f-brand-color-hex")?.value || "").trim();
    const websiteURL = ($("f-website-url")?.value || "").trim();
    const popular = !!$("f-popular")?.checked;
    const aliases = parseAliases($("f-aliases")?.value || "");

    if (!brandColor) brandColor = DEFAULT_BRAND_COLOR;
    if (brandColor && brandColor[0] !== "#") brandColor = "#" + brandColor;

    return {
      id,
      name,
      category,
      icon_type: iconType,
      symbol_name: symbolName || null,
      icon_url: iconURL || null,
      brand_color_hex: brandColor,
      website_url: websiteURL || null,
      popular,
      aliases,
    };
  }

  function validatePayload(p) {
    if (!p.id) return "An id (stable slug) is required.";
    if (!/^[a-z0-9][a-z0-9-]*$/.test(p.id)) {
      return "Id must be a lowercase slug (letters, numbers, hyphens), e.g. \"netflix\" or \"hbo-max\".";
    }
    if (!p.name) return "A display name is required.";
    if (!CATEGORIES.includes(p.category)) return "Pick a valid category.";
    if (!ICON_TYPES.includes(p.icon_type)) return "Pick a valid icon type.";
    if (p.brand_color_hex && !/^#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})$/.test(p.brand_color_hex)) {
      return "Brand color must be a hex value like #E50914.";
    }
    return null;
  }

  async function handleSave(event) {
    if (event) event.preventDefault();
    if (state.busy) return;
    setText($("form-error"), "");

    const payload = readFormPayload();
    const invalid = validatePayload(payload);
    if (invalid) {
      setText($("form-error"), invalid);
      return;
    }

    setFormBusy(true);
    try {
      let error;
      if (state.editingId) {
        // Update by primary key. Don't send the id in the patch (it's locked).
        const patch = { ...payload };
        delete patch.id;
        ({ error } = await client
          .from("services")
          .update(patch)
          .eq("id", state.editingId));
      } else {
        ({ error } = await client.from("services").insert(payload));
      }

      if (error) {
        setText($("form-error"), friendlyError(error, "Save failed"));
        return;
      }

      await loadServices();
      resetFormForNew();
    } catch (error) {
      setText($("form-error"), friendlyError(error, "Save failed"));
    } finally {
      setFormBusy(false);
    }
  }

  async function handleDelete(id, name) {
    if (state.busy) return;
    const label = name || id;
    if (!id) return;
    const ok = window.confirm(
      `Delete "${label}"? This removes it from the shared catalog and cannot be undone.`
    );
    if (!ok) return;

    setText($("form-error"), "");
    setText($("list-error"), "");
    setFormBusy(true);
    try {
      const { error } = await client.from("services").delete().eq("id", id);
      if (error) {
        setText($("list-error"), friendlyError(error, "Delete failed"));
        return;
      }
      await loadServices();
      if (state.editingId === id) resetFormForNew();
    } catch (error) {
      setText($("list-error"), friendlyError(error, "Delete failed"));
    } finally {
      setFormBusy(false);
    }
  }

  function setFormBusy(busy) {
    state.busy = busy;
    const save = $("save-btn");
    const del = $("delete-btn");
    if (save) save.disabled = busy;
    if (del) del.disabled = busy;
  }

  // Live icon <img> preview driven by the icon-url field.
  function updateIconPreview() {
    const url = ($("f-icon-url")?.value || "").trim();
    const img = $("icon-preview");
    const fallback = $("icon-preview-fallback");
    const color =
      ($("f-brand-color-hex")?.value || "").trim() || DEFAULT_BRAND_COLOR;

    if (fallback) {
      fallback.style.background = color;
      const name = ($("f-name")?.value || "?").trim();
      setText(fallback, (name || "?").slice(0, 1).toUpperCase());
    }

    if (!img) return;
    if (url) {
      img.src = url;
      show(img, true);
      show(fallback, false);
      img.onerror = () => {
        show(img, false);
        show(fallback, true);
      };
      img.onload = () => {
        show(img, true);
        show(fallback, false);
      };
    } else {
      show(img, false);
      show(fallback, true);
    }
  }

  // ---------------------------------------------------------------------------
  // Event wiring.
  // ---------------------------------------------------------------------------
  let searchDebounce = null;

  function wireEvents() {
    // Auth
    on($("auth-form"), "submit", handleSignIn);
    on($("auth-signin-btn"), "click", (e) => {
      // If the button isn't a submit inside the form, handle it directly.
      if (!$("auth-form")) handleSignIn(e);
    });
    on($("auth-signup-btn"), "click", handleSignUp);
    on($("auth-signout-btn"), "click", handleSignOut);

    // List / search
    on($("refresh-btn"), "click", () => loadServices());
    on($("search-input"), "input", () => {
      // Always do the instant client-side filter.
      renderRows();
      // Optionally also ask the server for fuzzy matches (debounced).
      const q = currentQuery();
      if (searchDebounce) clearTimeout(searchDebounce);
      if (q.length >= 2) {
        searchDebounce = setTimeout(() => runRpcSearch(q), 300);
      }
    });

    // Delegated row actions (edit / delete).
    const tbody = $("services-tbody");
    on(tbody, "click", (e) => {
      const btn = e.target.closest("button[data-action]");
      if (!btn) return;
      const id = btn.getAttribute("data-id");
      const action = btn.getAttribute("data-action");
      if (action === "edit") {
        openEditor(id);
      } else if (action === "delete") {
        const svc = state.services.find((s) => s.id === id);
        handleDelete(id, svc ? svc.name : id);
      }
    });

    // Editor
    on($("new-service-btn"), "click", () => resetFormForNew());
    on($("service-form"), "submit", handleSave);
    on($("save-btn"), "click", (e) => {
      if (!$("service-form")) handleSave(e);
    });
    on($("cancel-btn"), "click", (e) => {
      e.preventDefault();
      resetFormForNew();
    });
    on($("delete-btn"), "click", (e) => {
      e.preventDefault();
      if (state.editingId) {
        const svc = state.services.find((s) => s.id === state.editingId);
        handleDelete(state.editingId, svc ? svc.name : state.editingId);
      }
    });

    // Live icon preview
    on($("f-icon-url"), "input", updateIconPreview);
    on($("f-brand-color-hex"), "input", updateIconPreview);
    on($("f-name"), "input", updateIconPreview);
  }

  // ---------------------------------------------------------------------------
  // Boot.
  // ---------------------------------------------------------------------------
  async function onAuthChange(session) {
    state.user = session && session.user ? session.user : null;
    if (state.user) {
      await refreshAdminStatus();
      reflectAuthUI();
      // The catalog is world-readable, so load it for anyone signed in.
      await loadServices();
    } else {
      state.isAdmin = false;
      state.services = [];
      reflectAuthUI();
      renderRows();
    }
  }

  async function boot() {
    try {
      client = initClient();
    } catch (error) {
      // Surface the config error in whatever error slots exist.
      const msg = friendlyError(error);
      setText($("auth-error"), msg);
      setText($("list-error"), msg);
      reflectAuthUI();
      return;
    }

    buildCategoryAndIconOptions();
    resetFormForNew();
    wireEvents();

    // Keep UI in sync with auth across tabs / refreshes / token changes.
    client.auth.onAuthStateChange((_event, session) => {
      onAuthChange(session);
    });

    // Pick up any existing session on first load.
    try {
      const { data } = await client.auth.getSession();
      await onAuthChange(data ? data.session : null);
    } catch (error) {
      setText($("auth-error"), friendlyError(error));
      reflectAuthUI();
    }
  }

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", boot);
  } else {
    boot();
  }
})();
