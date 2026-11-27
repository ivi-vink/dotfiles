// See index.html. Uses Vikunja's v1 API with a login token: the one the
// Vikunja web app keeps in localStorage ("token"), or one this page gets by
// logging in through Vikunja's OpenID provider with this page as the
// redirect URL. The latter is kept in memory only; it lasts about 10 minutes.
"use strict";

const TITLE = "Assistant key (MCP)";
const PAGE = location.origin + "/mcp-token/";
const $ = (id) => document.getElementById(id);
let pageLogin = null;

function loginToken() {
  return fresh(pageLogin) || fresh(localStorage.getItem("token"));
}

function fresh(jwt) {
  if (!jwt) return null;
  try {
    const claims = JSON.parse(atob(jwt.split(".")[1].replace(/-/g, "+").replace(/_/g, "/")));
    // A minute of slack so a request does not race the expiry.
    return claims.exp * 1000 > Date.now() + 60_000 ? jwt : null;
  } catch {
    return null;
  }
}

class LoggedOut extends Error {}

async function api(method, path, body) {
  const jwt = loginToken();
  if (!jwt) throw new LoggedOut();
  const resp = await fetch("/api/v1" + path, {
    method,
    headers: { Authorization: "Bearer " + jwt, ...(body && { "Content-Type": "application/json" }) },
    body: body && JSON.stringify(body),
  });
  if (resp.status === 401) throw new LoggedOut();
  const data = resp.status === 204 ? null : await resp.json().catch(() => null);
  if (!resp.ok) throw new Error((data && (data.message || data.detail)) || `Vikunja said ${resp.status}`);
  return data;
}

function showError(e) {
  if (e instanceof LoggedOut) return showLogin();
  $("error").textContent = "Something went wrong: " + e.message;
  $("error").hidden = false;
}

function showLogin() {
  $("app").hidden = true;
  $("login").hidden = false;
}

const day = (iso) => new Date(iso).toLocaleDateString();

async function listTokens() {
  const tokens = (await api("GET", "/tokens")).filter((t) => t.title === TITLE);
  const rows = $("tokens");
  rows.replaceChildren();
  $("none").hidden = tokens.length > 0;
  for (const t of tokens) {
    const row = rows.insertRow();
    row.insertCell().textContent = `Made ${day(t.created)}, valid until ${day(t.expires_at)}`;
    const del = document.createElement("button");
    del.textContent = "Delete";
    del.onclick = () => run(async () => {
      if (!confirm("Delete this key? Assistants using it stop working.")) return;
      await api("DELETE", "/tokens/" + t.id);
      await listTokens();
    });
    row.insertCell().append(del);
  }
  return tokens;
}

async function createToken() {
  const old = await listTokens();
  // Everything the user can do except managing API tokens.
  const routes = await api("GET", "/routes");
  const permissions = Object.fromEntries(
    Object.entries(routes).filter(([group]) => group !== "tokens").map(([group, perms]) => [group, Object.keys(perms)]),
  );
  const expires = new Date(Date.now() + Number($("days").value) * 86_400_000);
  const created = await api("PUT", "/tokens", {
    title: TITLE,
    permissions,
    expires_at: expires.toISOString().replace(/\.\d+Z$/, "Z"),
  });
  if ($("replace").checked) {
    for (const t of old) await api("DELETE", "/tokens/" + t.id);
  }
  showResult(created.token);
  await listTokens();
}

function showResult(token) {
  const url = location.origin + "/api/v2/mcp";
  $("token").textContent = token;
  // The remove makes this also work to swap in a new key; it only complains if
  // there is nothing to remove. User scope: the new one works in every folder.
  $("claude").textContent =
    `claude mcp remove vikunja; ` +
    `claude mcp add --scope user --transport http vikunja ${url} --header "Authorization: Bearer ${token}"`;
  $("other").textContent = `URL: ${url}\nHeader: Authorization: Bearer ${token}`;
  $("result").hidden = false;
  $("result").scrollIntoView({ behavior: "smooth" });
}

async function run(action) {
  $("error").hidden = true;
  document.querySelectorAll("button").forEach((b) => (b.disabled = true));
  try {
    await action();
  } catch (e) {
    showError(e);
  } finally {
    document.querySelectorAll("button").forEach((b) => (b.disabled = false));
  }
}

async function provider() {
  const info = await (await fetch("/api/v1/info")).json();
  const p = info.auth?.openid_connect?.providers?.[0];
  if (!p) throw new Error("Vikunja has no login provider configured");
  return p;
}

// Same request as Vikunja's own "log in with" button, but back to this page.
async function signIn() {
  const p = await provider();
  const state = crypto.randomUUID();
  sessionStorage.setItem("mcp-token-state", state);
  location.assign(p.auth_url + "?" + new URLSearchParams({
    client_id: p.client_id,
    redirect_uri: PAGE,
    response_type: "code",
    scope: p.scope,
    state,
  }));
}

// Back from the provider: trade the code for a Vikunja login token.
async function finishSignIn(params) {
  history.replaceState(null, "", PAGE); // drop ?code= from the address bar
  const expected = sessionStorage.getItem("mcp-token-state");
  sessionStorage.removeItem("mcp-token-state");
  if (params.get("error")) throw new Error(params.get("error_description") || params.get("error"));
  if (!expected || params.get("state") !== expected) throw new Error("the login did not start on this page; try again");
  const p = await provider();
  const resp = await fetch(`/api/v1/auth/openid/${p.key}/callback`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ code: params.get("code"), redirect_url: PAGE }),
  });
  const data = await resp.json().catch(() => null);
  if (!resp.ok || !data?.token) throw new Error(data?.message || `Vikunja said ${resp.status}`);
  pageLogin = data.token;
}

async function start() {
  const params = new URLSearchParams(location.search);
  if (params.has("code") || params.has("error")) {
    try {
      await finishSignIn(params);
    } catch (e) {
      showLogin();
      return showError(e);
    }
  }
  if (!loginToken()) return showLogin();
  await run(async () => {
    const user = await api("GET", "/user");
    $("user").textContent = user.name || user.username;
    await listTokens();
    $("login").hidden = true;
    $("app").hidden = false;
  });
}

$("create").onclick = () => run(createToken);
$("signin").onclick = () => run(signIn);
document.querySelectorAll("[data-copy]").forEach((b) => {
  b.onclick = async () => {
    await navigator.clipboard.writeText($(b.dataset.copy).textContent);
    const label = b.textContent;
    b.textContent = "Copied";
    setTimeout(() => (b.textContent = label), 1500);
  };
});
start();
