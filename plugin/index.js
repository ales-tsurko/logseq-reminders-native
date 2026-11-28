const DASHBOARD_HTML = "<!doctype html>\n<html lang=\"en\">\n<head>\n  <meta charset=\"utf-8\">\n  <meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n  <title>Logseq Reminders</title>\n  <link rel=\"stylesheet\" href=\"style.css\">\n</head>\n<body>\n  <div id=\"lrn-root\" class=\"lrn-hidden\">\n    <div class=\"lrn-backdrop\" data-lrn-close></div>\n    <section class=\"lrn-panel\" role=\"dialog\" aria-modal=\"true\" aria-labelledby=\"lrn-title\">\n      <header class=\"lrn-header\">\n        <div>\n          <h1 id=\"lrn-title\">Logseq Reminders</h1>\n          <p id=\"lrn-subtitle\">Connecting to the background agent\u2026</p>\n        </div>\n        <button class=\"lrn-icon-button\" data-lrn-close aria-label=\"Close\">\u00d7</button>\n      </header>\n\n      <div id=\"lrn-status\" class=\"lrn-status\"></div>\n\n      <div class=\"lrn-columns\">\n        <section class=\"lrn-column\">\n          <h2>Upcoming <span id=\"lrn-upcoming-count\" class=\"lrn-count\"></span></h2>\n          <div id=\"lrn-upcoming\" class=\"lrn-list\"></div>\n        </section>\n        <section class=\"lrn-column\">\n          <h2>Missed <span id=\"lrn-missed-count\" class=\"lrn-count\"></span></h2>\n          <div id=\"lrn-missed\" class=\"lrn-list\"></div>\n        </section>\n      </div>\n\n      <details class=\"lrn-settings\">\n        <summary>Settings</summary>\n        <form id=\"lrn-settings-form\">\n          <div class=\"lrn-fields\">\n            <label>Graph\n              <input name=\"graph\" type=\"text\" autocomplete=\"off\" spellcheck=\"false\">\n            </label>\n            <label>All-day time\n              <input name=\"allDayTime\" type=\"time\">\n            </label>\n            <label>Poll interval (seconds)\n              <input name=\"pollIntervalSeconds\" type=\"number\" min=\"15\" max=\"600\">\n            </label>\n            <label>Catch-up window (hours)\n              <input name=\"catchUpHours\" type=\"number\" min=\"1\" max=\"72\">\n            </label>\n          </div>\n          <label class=\"lrn-check\">\n            <input name=\"paused\" type=\"checkbox\">\n            Pause reminders\n          </label>\n          <div class=\"lrn-actions\">\n            <button type=\"submit\" class=\"lrn-primary\">Save</button>\n            <button type=\"button\" id=\"lrn-sync\">Sync now</button>\n            <button type=\"button\" id=\"lrn-test\">Test notification</button>\n            <button type=\"button\" id=\"lrn-permission\">Notification settings</button>\n          </div>\n          <p class=\"lrn-hint\" id=\"lrn-hint\"></p>\n        </form>\n      </details>\n\n      <footer class=\"lrn-footer\">\n        <span id=\"lrn-backend\"></span>\n        <span id=\"lrn-logpath\"></span>\n      </footer>\n    </section>\n  </div>\n  <script src=\"index.js\"></script>\n</body>\n</html>\n";
const DASHBOARD_CSS = ":root {\n  color-scheme: dark;\n\n  /* iA Writer dark \u2014 the theme this plugin is designed against. */\n  --lrn-app: #1a1a1a;\n  --lrn-panel: #212121;\n  --lrn-row: #1a1a1a;\n  --lrn-row-hover: #262626;\n  --lrn-surface: #262626;\n  --lrn-surface-hover: #2e2e2e;\n  --lrn-line: #2e2e2e;\n  --lrn-line-strong: #454545;\n  --lrn-ink: #d0d0d0;\n  --lrn-ink-strong: #e6e6e6;\n  --lrn-muted: #a0a0a0;\n  --lrn-faint: #6e6e6e;\n  --lrn-accent: #9aa6ad;\n  --lrn-amber: #c2b27a;\n  --lrn-danger: #c98b8b;\n  --lrn-focus: rgba(180, 200, 215, 0.35);\n  --lrn-overlay: rgba(0, 0, 0, 0.55);\n  --lrn-shadow: 0 20px 70px rgba(0, 0, 0, 0.45);\n  --lrn-font: -apple-system, BlinkMacSystemFont, \"Segoe UI\", sans-serif;\n  --lrn-radius: 10px;\n  --lrn-radius-sm: 6px;\n}\n\nhtml[data-lrn-theme=\"light\"] {\n  color-scheme: light;\n\n  /* iA Writer light \u2014 same structure, paper palette. */\n  --lrn-app: #f7f7f7;\n  --lrn-panel: #ffffff;\n  --lrn-row: #f7f7f7;\n  --lrn-row-hover: #efefef;\n  --lrn-surface: #efefef;\n  --lrn-surface-hover: #e6e6e6;\n  --lrn-line: #e6e6e6;\n  --lrn-line-strong: #d6d6d6;\n  --lrn-ink: #222222;\n  --lrn-ink-strong: #111111;\n  --lrn-muted: #6e6e6e;\n  --lrn-faint: #9b9b9b;\n  --lrn-accent: #5e696f;\n  --lrn-amber: #8a6d3b;\n  --lrn-danger: #a55757;\n  --lrn-focus: rgba(40, 60, 80, 0.3);\n  --lrn-overlay: rgba(34, 34, 34, 0.28);\n  --lrn-shadow: 0 20px 70px rgba(34, 34, 34, 0.16);\n}\n\n* {\n  box-sizing: border-box;\n}\n\nhtml,\nbody {\n  margin: 0;\n  padding: 0;\n  width: 100%;\n  height: 100%;\n  background: transparent;\n  font-family: var(--lrn-font);\n  color: var(--lrn-ink);\n}\n\n.lrn-hidden {\n  display: none !important;\n}\n\n#lrn-root {\n  position: fixed;\n  inset: 0;\n  display: flex;\n  align-items: center;\n  justify-content: center;\n  padding: 24px;\n}\n\n.lrn-backdrop {\n  position: absolute;\n  inset: 0;\n  background: var(--lrn-overlay);\n}\n\n.lrn-panel {\n  position: relative;\n  width: min(980px, 100%);\n  max-height: min(84vh, 760px);\n  overflow: auto;\n  background: var(--lrn-panel);\n  border: 1px solid var(--lrn-line);\n  border-radius: var(--lrn-radius);\n  box-shadow: var(--lrn-shadow);\n  padding: 20px 22px 16px;\n  scrollbar-color: var(--lrn-line-strong) transparent;\n  scrollbar-width: thin;\n}\n\n.lrn-header {\n  display: flex;\n  align-items: flex-start;\n  justify-content: space-between;\n  gap: 16px;\n  margin-bottom: 12px;\n}\n\n.lrn-header h1 {\n  margin: 0;\n  font-size: 18px;\n  font-weight: 600;\n  line-height: 1.25;\n  letter-spacing: -0.01em;\n  color: var(--lrn-ink-strong);\n}\n\n.lrn-header p {\n  margin: 4px 0 0;\n  font-size: 12px;\n  line-height: 1.4;\n  color: var(--lrn-muted);\n}\n\n.lrn-icon-button {\n  appearance: none;\n  border: 0;\n  background: transparent;\n  color: var(--lrn-faint);\n  font-size: 22px;\n  line-height: 1;\n  cursor: pointer;\n  padding: 2px 6px;\n  border-radius: var(--lrn-radius-sm);\n  transition: background-color 120ms ease, color 120ms ease;\n}\n\n.lrn-icon-button:hover {\n  background: var(--lrn-surface);\n  color: var(--lrn-ink);\n}\n\n.lrn-status {\n  display: flex;\n  flex-wrap: wrap;\n  gap: 8px;\n  align-items: center;\n  margin-bottom: 16px;\n  font-size: 11px;\n  line-height: 1.4;\n  color: var(--lrn-muted);\n}\n\n.lrn-status .lrn-badge {\n  border: 1px solid var(--lrn-line);\n  border-radius: 999px;\n  padding: 2px 8px;\n  color: var(--lrn-muted);\n  background: transparent;\n}\n\n.lrn-status .lrn-badge.lrn-warn {\n  color: var(--lrn-amber);\n  border-color: color-mix(in srgb, var(--lrn-amber) 45%, transparent);\n}\n\n.lrn-columns {\n  display: grid;\n  grid-template-columns: 1fr 1fr;\n  gap: 24px;\n}\n\n.lrn-column h2 {\n  margin: 0 0 8px;\n  font-size: 12px;\n  font-weight: 600;\n  line-height: 1.3;\n  color: var(--lrn-muted);\n}\n\n.lrn-count {\n  color: var(--lrn-faint);\n  font-weight: 400;\n}\n\n.lrn-list {\n  display: grid;\n  gap: 4px;\n}\n\n.lrn-empty {\n  margin: 2px 0 12px;\n  color: var(--lrn-faint);\n  font-size: 11px;\n  line-height: 1.4;\n}\n\n.lrn-item {\n  display: grid;\n  grid-template-columns: 88px 1fr auto;\n  gap: 10px;\n  align-items: start;\n  padding: 8px 9px;\n  border: 1px solid var(--lrn-line);\n  border-radius: var(--lrn-radius-sm);\n  background: var(--lrn-row);\n  transition: background-color 120ms ease, border-color 120ms ease;\n}\n\n.lrn-item:hover {\n  background: var(--lrn-row-hover);\n  border-color: var(--lrn-line-strong);\n}\n\n.lrn-when {\n  font-size: 10.5px;\n  line-height: 1.4;\n  color: var(--lrn-faint);\n  white-space: pre-line;\n  font-variant-numeric: tabular-nums;\n}\n\n.lrn-body {\n  min-width: 0;\n}\n\n.lrn-title {\n  font-size: 13px;\n  font-weight: 550;\n  line-height: 1.3;\n  color: var(--lrn-ink);\n  overflow: hidden;\n  text-overflow: ellipsis;\n  white-space: nowrap;\n}\n\n.lrn-meta {\n  display: flex;\n  flex-wrap: wrap;\n  gap: 6px;\n  margin-top: 3px;\n  font-size: 10.5px;\n  line-height: 1.4;\n  color: var(--lrn-faint);\n}\n\n.lrn-type {\n  border: 1px solid var(--lrn-line);\n  border-radius: 3px;\n  padding: 0 4px;\n  color: var(--lrn-muted);\n  background: transparent;\n}\n\n.lrn-type.lrn-deadline {\n  color: var(--lrn-amber);\n  border-color: color-mix(in srgb, var(--lrn-amber) 35%, var(--lrn-line));\n}\n\n.lrn-row-actions {\n  display: flex;\n  gap: 4px;\n}\n\n.lrn-small {\n  appearance: none;\n  border: 1px solid var(--lrn-line);\n  background: transparent;\n  color: var(--lrn-muted);\n  border-radius: var(--lrn-radius-sm);\n  padding: 4px 7px;\n  font-size: 10.5px;\n  line-height: 1.2;\n  cursor: pointer;\n  transition: background-color 120ms ease, border-color 120ms ease, color 120ms ease, transform 120ms ease;\n}\n\n.lrn-small:hover {\n  background: var(--lrn-surface);\n  border-color: var(--lrn-line-strong);\n  color: var(--lrn-ink);\n}\n\n.lrn-small:active {\n  transform: translateY(1px);\n}\n\n.lrn-small.lrn-done {\n  color: var(--lrn-ink);\n  border-color: var(--lrn-line-strong);\n}\n\n.lrn-small.lrn-done:hover {\n  background: var(--lrn-surface-hover);\n}\n\n.lrn-settings {\n  margin-top: 16px;\n  border-top: 1px solid var(--lrn-line);\n  padding-top: 10px;\n}\n\n.lrn-settings summary {\n  cursor: pointer;\n  font-size: 11.5px;\n  line-height: 1.4;\n  color: var(--lrn-muted);\n  user-select: none;\n}\n\n.lrn-settings summary:hover {\n  color: var(--lrn-ink);\n}\n\n.lrn-fields {\n  display: grid;\n  grid-template-columns: 1fr 1fr;\n  gap: 10px 16px;\n  margin: 12px 0;\n}\n\n.lrn-fields label,\n.lrn-settings label {\n  display: grid;\n  gap: 5px;\n  font-size: 11px;\n  line-height: 1.4;\n  color: var(--lrn-muted);\n}\n\n.lrn-fields input,\n.lrn-settings input[type=\"text\"],\n.lrn-settings input[type=\"time\"],\n.lrn-settings input[type=\"number\"] {\n  width: 100%;\n  border: 1px solid var(--lrn-line);\n  background: var(--lrn-row);\n  color: var(--lrn-ink);\n  border-radius: var(--lrn-radius-sm);\n  padding: 6px 8px;\n  font-size: 12px;\n  font-family: inherit;\n  font-variant-numeric: tabular-nums;\n  transition: border-color 120ms ease, background-color 120ms ease;\n}\n\n.lrn-fields input:hover,\n.lrn-settings input[type=\"text\"]:hover,\n.lrn-settings input[type=\"time\"]:hover,\n.lrn-settings input[type=\"number\"]:hover {\n  border-color: var(--lrn-line-strong);\n}\n\n.lrn-check {\n  display: flex !important;\n  align-items: center;\n  gap: 7px;\n  margin: 4px 0 12px;\n  font-size: 11.5px;\n}\n\n.lrn-actions {\n  display: flex;\n  flex-wrap: wrap;\n  gap: 6px;\n}\n\n.lrn-actions button {\n  appearance: none;\n  border: 1px solid var(--lrn-line);\n  background: transparent;\n  color: var(--lrn-muted);\n  border-radius: var(--lrn-radius-sm);\n  padding: 5px 9px;\n  font-size: 11.5px;\n  line-height: 1.3;\n  cursor: pointer;\n  transition: background-color 120ms ease, border-color 120ms ease, color 120ms ease, transform 120ms ease;\n}\n\n.lrn-actions button:hover {\n  background: var(--lrn-surface);\n  border-color: var(--lrn-line-strong);\n  color: var(--lrn-ink);\n}\n\n.lrn-actions button:active {\n  transform: translateY(1px);\n}\n\n.lrn-actions .lrn-primary {\n  background: var(--lrn-ink);\n  border-color: var(--lrn-ink);\n  color: var(--lrn-app);\n  font-weight: 600;\n}\n\n.lrn-actions .lrn-primary:hover {\n  background: var(--lrn-ink-strong);\n  border-color: var(--lrn-ink-strong);\n  color: var(--lrn-app);\n}\n\n.lrn-hint {\n  min-height: 15px;\n  margin: 9px 0 0;\n  font-size: 10.5px;\n  line-height: 1.4;\n  color: var(--lrn-faint);\n}\n\n.lrn-footer {\n  display: flex;\n  flex-wrap: wrap;\n  justify-content: space-between;\n  gap: 8px 16px;\n  margin-top: 14px;\n  padding-top: 9px;\n  border-top: 1px solid var(--lrn-line);\n  font-size: 10px;\n  line-height: 1.4;\n  color: var(--lrn-faint);\n}\n\n#lrn-logpath {\n  max-width: 58%;\n  overflow: hidden;\n  text-overflow: ellipsis;\n  white-space: nowrap;\n}\n\n.lrn-small:focus-visible,\n.lrn-actions button:focus-visible,\n.lrn-icon-button:focus-visible,\n.lrn-fields input:focus-visible,\n.lrn-settings input:focus-visible,\n.lrn-settings summary:focus-visible {\n  outline: 2px solid var(--lrn-focus);\n  outline-offset: 2px;\n}\n\n.lrn-fields input:focus,\n.lrn-settings input:focus {\n  border-color: var(--lrn-accent);\n}\n\n@media (max-width: 700px) {\n  #lrn-root {\n    padding: 12px;\n  }\n\n  .lrn-panel {\n    padding: 16px 14px 12px;\n    max-height: 92vh;\n  }\n\n  .lrn-columns,\n  .lrn-fields {\n    grid-template-columns: 1fr;\n  }\n\n  .lrn-item {\n    grid-template-columns: 76px 1fr;\n  }\n\n  .lrn-row-actions {\n    grid-column: 1 / -1;\n    justify-content: flex-end;\n  }\n\n  #lrn-logpath {\n    max-width: 100%;\n  }\n}\n\n@media (prefers-reduced-motion: reduce) {\n  *,\n  *::before,\n  *::after {\n    transition: none !important;\n  }\n}\n";

const DEFAULT_AGENT_URL = "http://127.0.0.1:47823";
let pollTimer = null;
let isOpen = false;

function agentUrl() {
  return (logseq.settings?.agentUrl || DEFAULT_AGENT_URL).replace(/\/+$/, "");
}

async function request(path, options = {}) {
  const response = await fetch(agentUrl() + path, {
    headers: { "Content-Type": "application/json" },
    ...options
  });
  if (!response.ok) {
    const text = await response.text();
    throw new Error(text || `HTTP ${response.status}`);
  }
  return response.json();
}

function $(id) {
  return document.getElementById(id);
}

function el(tag, className, text) {
  const node = document.createElement(tag);
  if (className) node.className = className;
  if (text !== undefined && text !== null) node.textContent = text;
  return node;
}

function setHint(text, isError = false) {
  const hint = $("lrn-hint");
  hint.textContent = text || "";
  hint.style.color = isError ? "var(--lrn-danger)" : "";
}

function showDashboard() {
  isOpen = true;
  $("lrn-root").classList.remove("lrn-hidden");
  logseq.showMainUI();
  refresh();
  startPolling();
}

function hideDashboard() {
  isOpen = false;
  $("lrn-root").classList.add("lrn-hidden");
  logseq.hideMainUI();
  stopPolling();
}

function startPolling() {
  stopPolling();
  pollTimer = setInterval(refresh, 5000);
}

function stopPolling() {
  if (pollTimer) clearInterval(pollTimer);
  pollTimer = null;
}

async function refresh() {
  if (!isOpen) return;
  try {
    render(await request("/api/status"));
  } catch (error) {
    renderOffline(error);
  }
}

function renderOffline(error) {
  $("lrn-subtitle").textContent = "Background agent is not reachable.";
  const status = $("lrn-status");
  status.replaceChildren();
  status.append(
    el("span", "lrn-badge lrn-warn", "Agent offline"),
    el("span", "", "Open /Applications/Logseq Reminders.app once.")
  );
  $("lrn-upcoming-count").textContent = "";
  $("lrn-missed-count").textContent = "";
  $("lrn-upcoming").replaceChildren(el("p", "lrn-empty", "The background agent is not running."));
  $("lrn-missed").replaceChildren(el("p", "lrn-empty", "Start the app and reopen this panel."));
  $("lrn-backend").textContent = "";
  $("lrn-logpath").textContent = "";
  setHint(String(error?.message || error), true);
}

function render(status) {
  const permission = status.notificationPermission || "unknown";
  $("lrn-subtitle").textContent = `Graph: ${status.graph} · ${status.paused ? "paused" : "active"}`;

  const statusEl = $("lrn-status");
  statusEl.replaceChildren();
  statusEl.append(el(
    "span",
    "lrn-badge" + (permission === "authorized" ? "" : " lrn-warn"),
    `Notifications: ${permission}`
  ));
  if (status.paused) statusEl.append(el("span", "lrn-badge lrn-warn", "Paused"));
  if (status.lastError) statusEl.append(el("span", "lrn-badge lrn-warn", status.lastError));
  const lastPoll = status.lastPoll ? new Date(status.lastPoll).toLocaleTimeString() : "never";
  statusEl.append(el("span", "", `Last sync: ${lastPoll}`));

  renderList("lrn-upcoming", status.upcoming || [], "Nothing upcoming.", false);
  renderList("lrn-missed", status.missed || [], "No missed reminders.", true);
  $("lrn-upcoming-count").textContent = `(${(status.upcoming || []).length})`;
  $("lrn-missed-count").textContent = `(${(status.missed || []).length})`;

  const form = $("lrn-settings-form");
  if (document.activeElement?.tagName !== "INPUT") {
    form.graph.value = status.config.graph;
    form.allDayTime.value = status.config.allDayTime;
    form.pollIntervalSeconds.value = status.config.pollIntervalSeconds;
    form.catchUpHours.value = status.config.catchUpHours;
    form.paused.checked = status.paused;
  }

  $("lrn-backend").textContent = `v${status.version} · ${status.notificationPermission}`;
  const logPath = $("lrn-logpath");
  logPath.textContent = status.logPath || "";
  logPath.title = status.logPath || "";
}

function renderList(id, items, emptyText, isMissed) {
  const container = $(id);
  container.replaceChildren();
  if (!items.length) {
    container.append(el("p", "lrn-empty", emptyText));
    return;
  }

  for (const item of items) {
    const row = el("div", "lrn-item");
    const when = el("div", "lrn-when", item.dueLocal || "");
    const body = el("div", "lrn-body");
    const title = el("div", "lrn-title", item.title || "Untitled");
    title.title = item.title || "";
    const meta = el("div", "lrn-meta");
    meta.append(el(
      "span",
      "lrn-type" + (item.type === "deadline" ? " lrn-deadline" : ""),
      item.type === "deadline" ? "Deadline" : "Scheduled"
    ));
    if (item.page) meta.append(el("span", "", item.page));
    if (isMissed) meta.append(el("span", "", "missed"));
    body.append(title, meta);

    const actions = el("div", "lrn-row-actions");
    const done = el("button", "lrn-small lrn-done", "Done");
    done.addEventListener("click", () => markDone(item));
    const open = el("button", "lrn-small", "Open");
    open.addEventListener("click", () => openItem(item));
    actions.append(done, open);

    row.append(when, body, actions);
    container.append(row);
  }
}

async function markDone(item) {
  try {
    await request("/api/done", {
      method: "POST",
      body: JSON.stringify({ uuid: item.uuid, key: item.key })
    });
    logseq.App.showMsg(`Marked done: ${item.title}`, "success");
    setTimeout(refresh, 800);
  } catch (error) {
    logseq.App.showMsg(`Could not mark done: ${error.message}`, "error");
  }
}

async function openItem(item) {
  try {
    await request("/api/open", {
      method: "POST",
      body: JSON.stringify({ uuid: item.uuid })
    });
  } catch (error) {
    logseq.App.showMsg(`Could not open: ${error.message}`, "error");
  }
}

function bind() {
  document.querySelectorAll("[data-lrn-close]").forEach(node => {
    node.addEventListener("click", hideDashboard);
  });
  document.addEventListener("keydown", event => {
    if (event.key === "Escape") hideDashboard();
  });

  $("lrn-settings-form").addEventListener("submit", async event => {
    event.preventDefault();
    const form = event.currentTarget;
    try {
      await request("/api/config", {
        method: "POST",
        body: JSON.stringify({
          graph: form.graph.value.trim(),
          allDayTime: form.allDayTime.value,
          pollIntervalSeconds: Number(form.pollIntervalSeconds.value),
          catchUpHours: Number(form.catchUpHours.value),
          paused: form.paused.checked
        })
      });
      setHint("Saved.");
      logseq.App.showMsg("Reminder settings saved", "success");
      refresh();
    } catch (error) {
      setHint(error.message, true);
    }
  });

  $("lrn-sync").addEventListener("click", async () => {
    try {
      await request("/api/sync", { method: "POST", body: "{}" });
      setHint("Sync requested.");
      setTimeout(refresh, 800);
    } catch (error) {
      setHint(error.message, true);
    }
  });

  $("lrn-test").addEventListener("click", async () => {
    try {
      await request("/api/test", { method: "POST", body: "{}" });
      setHint("Test notification sent.");
    } catch (error) {
      setHint(error.message, true);
    }
  });

  $("lrn-permission").addEventListener("click", async () => {
    try {
      await request("/api/open-notification-settings", { method: "POST", body: "{}" });
    } catch (error) {
      setHint(error.message, true);
    }
  });
}

function resolvedThemeMode(preferred, systemDark) {
  if (preferred === "light") return "light";
  if (preferred === "dark") return "dark";
  return systemDark ? "dark" : "light";
}

async function applyTheme() {
  try {
    const configs = await logseq.App.getUserConfigs();
    const systemDark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
    document.documentElement.dataset.lrnTheme = resolvedThemeMode(configs?.preferredThemeMode, systemDark);
  } catch (_) {
    document.documentElement.dataset.lrnTheme = "dark";
  }
}

async function main() {
  await applyTheme();
  if (logseq.App.onThemeModeChanged) {
    logseq.App.onThemeModeChanged(({ mode }) => {
      if (mode === "light" || mode === "dark") document.documentElement.dataset.lrnTheme = mode;
    });
  }

  logseq.useSettingsSchema([{
    key: "agentUrl",
    type: "string",
    default: DEFAULT_AGENT_URL,
    title: "Background agent URL",
    description: "Local URL of the Logseq Reminders background agent."
  }]);

  logseq.provideModel({ openDashboard: showDashboard });

  logseq.App.registerCommandPalette({
    key: "logseq-reminders-open",
    label: "Reminders: Open dashboard",
    keybinding: {
      mode: "global",
      binding: "mod+shift+r"
    }
  }, showDashboard);

  logseq.Editor.registerSlashCommand("reminders", showDashboard);

  logseq.App.registerUIItem("toolbar", {
    key: "logseq-reminders-native",
    template: `<a data-on-click="openDashboard" class="button" title="Logseq Reminders">
      <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" style="vertical-align:-3px">
        <path d="M6 9a6 6 0 1 1 12 0c0 6 2 7 2 7H4s2-1 2-7"/>
        <path d="M9.5 21a2.5 2.5 0 0 0 5 0"/>
      </svg>
    </a>`
  });

  logseq.on("ui:visible:changed", ({ visible }) => {
    if (visible) {
      isOpen = true;
      refresh();
      startPolling();
    } else {
      isOpen = false;
      stopPolling();
    }
  });

  bind();
  isOpen = false;
  $("lrn-root").classList.add("lrn-hidden");
}

async function boot() {
  const parsed = new DOMParser().parseFromString(DASHBOARD_HTML, "text/html");
  parsed.querySelectorAll("script").forEach(node => node.remove());
  parsed.querySelectorAll('link[rel="stylesheet"]').forEach(node => node.remove());
  document.body.innerHTML = parsed.body.innerHTML;

  const style = document.createElement("style");
  style.textContent = DASHBOARD_CSS;
  document.head.append(style);

  await main();
}

logseq.ready(boot).catch(error => {
  console.error(error);
  document.body.textContent = `Logseq Reminders failed to load: ${error.message}`;
});