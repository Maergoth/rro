"use strict";

const $ = id => document.getElementById(id);
const worldButtons = [...$("world-actions").querySelectorAll("button")];
const views = [...$("views").querySelectorAll("button")];
const scopes = [...$("scope").querySelectorAll("button")];
const usd = new Intl.NumberFormat("en-US", {style:"currency", currency:"USD"});
const currency = cents => usd.format(cents / 100);
const nameOf = player => player.name || "Character setup";
const keyOf = player => JSON.stringify([player.accountId, player.id]);
const age = time => {
  const seconds = Math.max(0, Math.floor((Date.now() - time) / 1000));
  if (seconds < 60) return seconds + "s ago";
  if (seconds < 3600) return Math.floor(seconds / 60) + "m ago";
  return new Date(time).toLocaleString();
};
function node(tag, text, css) {
  const el = document.createElement(tag);
  if (css) el.className = css;
  if (text != null) el.textContent = text;
  return el;
}
function message(id, text) {
  const el = $(id);
  el.textContent = text || "";
  el.hidden = !text;
}
let toastTimer;
function notify(text) {
  message("toast", text);
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => message("toast"), 6000);
}

let world, lastUpdate = 0, deadline = 0, stale = true, sending = false;
let view = "players", scope = "players", page = 0, hasMore = false;
let roster = [], rosterTime = 0, rosterError = false, searchTimer;
let selected = null, operation = "", reviewed = null;
const readers = new Map();

const browserLogin = document.documentElement.hasAttribute("data-browser-login");
let session = null;
async function post(path, body, signal, token, active = false) {
  const headers = {"Content-Type":"application/json", "X-RRO-Admin":"1"};
  // Cookies would also go to the public game on the same hostname.
  if (token) headers.Authorization = "Bearer " + token;
  if (active) headers["X-RRO-Active"] = "1";
  const response = await fetch(path, {
    method:"POST", headers, body:JSON.stringify(body), signal, keepalive:path === "/logout",
    cache:"no-store", credentials:"omit", redirect:"error"
  });
  const data = await response.json().catch(() => null);
  if (response.status === 401 && path === "/api" && session?.token === token && browserLogin)
    signOut(restarting() || world?.checkingLauncher ? "The launcher restarted. Sign in again." : "Session ended. Sign in again.");
  if (!response.ok || data?.error) throw new Error(data?.error || "Request failed (HTTP " + response.status + ").");
  if (!data || typeof data !== "object") throw new Error("The server returned an invalid response.");
  return data;
}

function signOut(reason, leaving = false) {
  if (!session) return;
  const token = session.token;
  session = null;
  for (const channel of [...readers.keys()]) cancelRead(channel);
  sheet.close();
  document.documentElement.removeAttribute("data-signed-in");
  $("logout").hidden = true;
  message("toast");
  // Clear the local session even if the laptop has gone offline. A new
  // document also removes any prior roster, log contents and pending edits.
  post("/logout", {}, undefined, token).catch(() => {});
  if (!leaving) {
    history.replaceState({reason}, "");
    location.reload();
  }
}
function signedIn() {
  if (!browserLogin) return true;
  if (session && (Date.now() >= session.until || Date.now() - session.last >= session.idleMs))
    signOut("Session expired. Sign in again.");
  return !!session;
}
async function request(body, signal) {
  if (!signedIn()) throw new Error("Sign in to continue.");
  const active = session?.active;
  if (session) session.active = false;
  return post("/api",body,signal,session?.token,active);
}
function passwordVisible(visible) {
  $("password").type = visible ? "text" : "password";
  $("show-password").textContent = visible ? "Hide" : "Show";
}

if (browserLogin) {
  $("login").hidden = false;
  if (history.state?.reason) {
    message("login-error",history.state.reason);
    history.replaceState(null,"");
  }
  $("logout").onclick = () => signOut();
  $("show-password").onclick = () => passwordVisible($("password").type === "password");
  $("login").onsubmit = async event => {
    event.preventDefault();
    const button = $("sign-in");
    if (button.disabled || session) return;
    button.disabled = true;
    button.textContent = "Signing in…";
    message("login-error");
    const controller = new AbortController();
    const timeout = setTimeout(() => controller.abort(),15000);
    try {
      const {token,idleMs,lifetimeMs} = await post("/login",{
        username:$("username").value.trim(), password:$("password").value
      },controller.signal);
      if (!token || !(idleMs > 0) || !(lifetimeMs > 0)) throw new Error("Sign-in unavailable.");
      session = {token,idleMs,until:Date.now()+lifetimeMs,last:Date.now(),active:false};
      $("login").hidden = true;
      $("logout").hidden = false;
      document.documentElement.setAttribute("data-signed-in","");
      refresh(true);
    } catch (error) {
      message("login-error",controller.signal.aborted || error instanceof TypeError ?
        "Couldn’t reach the server. Check your connection and try again." : error.message);
      $("password").focus();
    } finally {
      clearTimeout(timeout);
      $("password").value = "";
      passwordVisible(false);
      button.disabled = false;
      button.textContent = "Sign in";
    }
  };
  // Background polling alone must never extend a login.
  for (const type of ["pointerdown","keydown","wheel","touchmove"]) {
    document.addEventListener(type, event => {
      if (event.isTrusted && signedIn()) {
        session.last = Date.now();
        session.active = true;
      }
    },{passive:true});
  }
  window.addEventListener("pagehide", () => signOut("", true));
  window.addEventListener("pageshow", event => { if (event.persisted) location.reload(); });
}

// Only the newest read for a view may update it. Never retry a change.
function cancelRead(channel) {
  readers.get(channel)?.abort();
  readers.delete(channel);
}
async function read(channel, body, apply, failed) {
  if (sending) return;
  cancelRead(channel);
  const controller = new AbortController();
  readers.set(channel, controller);
  const timeout = setTimeout(() => controller.abort(), 10000);
  try {
    const data = await request(body, controller.signal);
    if (readers.get(channel) === controller) apply(data);
  } catch (error) {
    if (readers.get(channel) === controller) failed(controller.signal.aborted ? "Request timed out." : error.message);
  } finally {
    clearTimeout(timeout);
    if (readers.get(channel) === controller) readers.delete(channel);
  }
}
const restarting = () => Boolean(world?.restartPending || world?.restartSeconds > 0);
const connected = () => world && !stale && Date.now() - lastUpdate < 20000;
function currentPlayer(player) {
  if (!player?.accountId || rosterError || !rosterTime || Date.now() - rosterTime > 30000) return;
  const latest = roster.find(row => keyOf(row) === keyOf(player));
  if (latest && latest.banned === player.banned) return latest;
}
function permitted(action, player = null) {
  if (!connected() || world.busy || sending) return false;
  if (action === "start") return !world.running && !world.starting && !restarting();
  if (action === "stop") return (world.running || world.starting) && !restarting();
  if (!world.running) return false;
  if (action === "restart") return !restarting() && !world.starting;
  if (action === "cancel-restart") return restarting() && deadline > Date.now();
  if (action === "announce") return true;
  const latest = currentPlayer(player);
  if (!latest) return false;
  switch (action) {
    case "money": return true;
    case "skills": return Boolean(latest.id);
    case "respawn": return latest.id && latest.online && !latest.banned && !latest.respawnPending;
    case "kick": return latest.online;
    case "ban": return !latest.banned;
    case "unban": return latest.banned;
    default: return false;
  }
}
function controls() {
  const stopped = world && !world.running && !world.starting && !restarting();
  for (const button of worldButtons) {
    const action = button.dataset.world;
    button.hidden = action === "start" ? !stopped :
      action === "cancel-restart" ? !restarting() : stopped || (action === "restart" && restarting());
    button.disabled = !permitted(action);
  }
  for (const button of $("details").querySelectorAll("button")) button.disabled = !permitted(button.dataset.operation, selected);
  $("refresh").disabled = sending;
  $("copy").disabled = !/^https?:\/\//i.test(world?.address || "") || !connected();
  $("back").disabled = $("close-sheet").disabled = sending;
  $("submit").disabled = !permitted(operation, selected);
  $("previous").disabled = !page || !rosterTime;
  $("next").disabled = !hasMore || !rosterTime;
  const unavailable = operation ? $("submit").disabled : selected && !currentPlayer(selected);
  message("unavailable", unavailable && $("sheet").open && !sending ?
    "This action is unavailable. Check the latest server and player status." : "");
}
function clock() {
  if (!signedIn()) return;
  if (lastUpdate) $("stamp").textContent = stale ? "Out of date" : "Updated " + age(lastUpdate);
  if (restarting()) {
    const left = Math.max(0, Math.ceil((deadline - Date.now()) / 1000));
    const remaining = Math.floor(left / 60) + ":" + String(left % 60).padStart(2,"0");
    message("countdown", left ? "Restart in " + remaining : "Waiting for restart…");
    if (!left) controls();
  } else message("countdown");
}
function buildLabel(version) {
  return version?.split("+build.").pop() || "Unknown";
}
function showStatus(data) {
  const prior = world;
  if (!browserLogin && prior?.launcherVersion && prior.launcherVersion !== data.launcherVersion) {
    location.reload();
    return;
  }
  world = data;
  lastUpdate = Date.now();
  deadline = lastUpdate + Math.max(0, Number(data.restartSeconds) || 0) * 1000;
  stale = false;
  message("connection");
  const label = data.checkingLauncher ? "Updating…" : data.starting ? "Starting" : data.busy ? "Working…" : data.running ? "Online" : "Stopped";
  $("state").textContent = label;
  document.body.dataset.status = data.busy || data.starting ? "waiting" : data.running ? "online" : "offline";
  $("version").textContent = data.launcherVersion ?
    (data.running ? "World " : "Installed ") + buildLabel(data.version) + "\nLauncher " + buildLabel(data.launcherVersion) :
    data.version || "Rush & Revenue Online";
  message("launcher-warning",data.launcherWarning);
  if ($("address").value !== data.address) $("address").value = data.address || "";
  message("notice", data.checkingLauncher ? "Checking for a new server launcher…" : data.notice);
  message("health", typeof data.metrics === "string" ? data.metrics : "");
  if (prior?.running !== data.running) resetRoster();
  clock();
  controls();
}
async function refresh(force = false) {
  if (!signedIn() || sending || document.hidden || (!force && readers.has("status"))) return;
  $("refresh").setAttribute("aria-busy", "true");
  await read("status", {action:"status"}, data => {
    if (typeof data.running !== "boolean") throw new Error("No server status available.");
    const wasStale = stale;
    showStatus(data);
    updateView(force || wasStale);
  }, error => {
    stale = true;
    document.body.dataset.status = "waiting";
    const switching = (restarting() || world?.checkingLauncher) && Date.now() - Math.max(deadline,lastUpdate) < 90000;
    $("state").textContent = switching ? "Reconnecting…" : "Unavailable";
    message("connection", switching ? "Waiting for the launcher to reconnect. This page will retry automatically." : error + " Showing the last known state. Changes are paused until the next refresh.");
    controls();
    clock();
  });
  if (!readers.has("status")) $("refresh").removeAttribute("aria-busy");
}

function updateView(force = false) {
  if (stale || sending) return;
  if (view === "players") {
    if (!world.running) return message("empty", "Start the server to view players and accounts.");
    if (force || (!readers.has("players") && Date.now() - rosterTime > (scope === "players" ? 4000 : 15000))) loadPlayers();
  }
  if (view === "logs" && (force || !readers.has("logs"))) loadLogs();
  if (view === "performance") performancePanel();
}
for (const button of views) button.onclick = () => {
  if (view === button.dataset.view) return;
  cancelRead(view);
  view = button.dataset.view;
  for (const item of views) {
    const current = item.dataset.view === view;
    $(item.dataset.view).hidden = !current;
    if (current) item.setAttribute("aria-current","page");
    else item.removeAttribute("aria-current");
  }
  updateView(true);
};
$("refresh").onclick = () => refresh(true);
$("copy").onclick = async () => {
  try {
    await navigator.clipboard.writeText($("address").value);
    notify("Public address copied.");
  } catch {
    $("address").focus();
    $("address").select();
    notify("Address selected. Use your device’s Copy command.");
  }
};

function resetRoster() {
  cancelRead("players");
  rosterTime = 0;
  rosterError = false;
  roster = [];
  hasMore = false;
  $("count").textContent = "";
  $("roster").replaceChildren();
  message("players-error");
  message("empty", world?.running ? "Loading players…" : "Start the server to view players and accounts.");
  $("pager").hidden = true;
}
function loadPlayers() {
  clearTimeout(searchTimer);
  if (view !== "players" || !world?.running || stale) return;
  const body = scope === "accounts" ? {action:"accounts", search:$("query").value.trim(), page} : {action:"players"};
  return read("players", body, data => {
    if (!Array.isArray(data.players)) throw new Error("Player data is unavailable.");
    roster = data.players;
    hasMore = Boolean(data.hasMore);
    rosterTime = Date.now();
    rosterError = false;
    message("players-error");
    renderRoster();
    const current = currentPlayer(selected);
    if (current && sheet.open && !operation) $("details").querySelector("dl").replaceWith(playerFacts(current));
    controls();
  }, error => {
    rosterError = true;
    message("players-error", error + (rosterTime ? " Last player update " + age(rosterTime) + "." : ""));
    if (!rosterTime) message("empty", "Refresh to try again.");
    controls();
  });
}
function renderRoster() {
  if (!world?.running || !rosterTime) return;
  const needle = $("query").value.trim().toLowerCase();
  const rows = scope === "accounts" || !needle ? roster :
    roster.filter(p => [nameOf(p),p.username].some(s => s.toLowerCase().includes(needle)));
  const list = $("roster");
  const focused = document.activeElement?.dataset.player;
  const fragment = document.createDocumentFragment();
  let refocus;
  for (const player of rows) {
    const button = node("button",null,"plain player " + (player.banned ? "banned" : player.online ? "online" : "offline"));
    button.dataset.player = keyOf(player);
    button.onclick = () => openPlayer(player);
    if (button.dataset.player === focused) refocus = button;
    const initials = (player.name || player.username).trim().split(/\s+/).slice(0,2).map(word => Array.from(word)[0]).join("").toUpperCase();
    const avatar = node("span", initials, "avatar");
    avatar.setAttribute("aria-hidden","true");
    const identity = node("span",null,"identity");
    const location = player.banned ? "Banned" : player.location + (player.respawnPending ? " · Return queued" : "");
    identity.append(node("strong", nameOf(player)), node("small","@" + player.username), node("span", location, "place"));
    const wallet = node("span",null,"wallet");
    wallet.append(node("b", currency(player.cashCents)), node("small",player.id ? player.skillPoints + " skill points" : "Account only"));
    const arrow = document.createElementNS("http://www.w3.org/2000/svg","svg");
    arrow.setAttribute("class","icon");
    arrow.setAttribute("aria-hidden","true");
    const use = document.createElementNS(arrow.namespaceURI,"use");
    use.setAttribute("href","#arrow-icon");
    arrow.append(use);
    button.append(avatar,identity,wallet,arrow);
    fragment.append(button);
  }
  list.replaceChildren(fragment);
  if (refocus && !$("sheet").open) refocus.focus({preventScroll:true});
  $("count").textContent = scope === "players" ? roster.length : "";
  message("empty", rows.length ? "" : needle ? "No matching players found." :
    scope === "accounts" ? "No accounts on this page." : "No players connected. Check All accounts for offline players.");
  $("pager").hidden = scope !== "accounts" || (!page && !hasMore);
  $("page").textContent = "Page " + (page + 1);
}
function getPage(next) {
  page = next;
  resetRoster();
  loadPlayers();
}
for (const button of scopes) button.onclick = () => {
  if (scope === button.dataset.scope) return;
  scope = button.dataset.scope;
  for (const item of scopes) item.setAttribute("aria-pressed",String(item === button));
  getPage(0);
};
$("query").oninput = () => {
  if (scope === "players") return renderRoster();
  clearTimeout(searchTimer);
  resetRoster();
  page = 0;
  searchTimer = setTimeout(loadPlayers, 320);
};
$("search-form").onsubmit = event => {
  event.preventDefault();
  if (scope === "accounts") getPage(0);
  else renderRoster();
};
$("previous").onclick = () => getPage(page - 1);
$("next").onclick = () => getPage(page + 1);

function latestLine() {
  const log = $("lines");
  if ($("follow").checked) log.scrollTop = log.scrollHeight;
}
function loadLogs() {
  read("logs", {action:"logs",kind:$("kind").value}, data => {
    message("logs-error");
    const log = $("lines");
    const content = data.text || "No entries in this log yet.";
    if (content !== log.textContent) {
      const position = log.scrollTop;
      log.textContent = content;
      log.scrollTop = position;
      latestLine();
    }
  }, error => message("logs-error", error + " Recent entries could not be refreshed."));
}
$("kind").onchange = () => {
  $("lines").textContent = "";
  $("follow").checked = true;
  loadLogs();
};
$("follow").onchange = latestLine;

// The launcher supplies up to thirty minutes of samples from the current process.
function plot(title, samples, lines, floor, unit) {
  const chart = node("div",null,"chart");
  const top = node("div",null,"row"), key = node("div",null,"row");
  const maximum = Math.max(floor, ...samples.flatMap(s => lines.map(([field]) => s[field])));
  top.append(node("h3",title), node("span",Math.ceil(maximum) + unit + " scale"));
  const svg = document.createElementNS("http://www.w3.org/2000/svg","svg");
  svg.setAttribute("viewBox","0 0 600 120");
  svg.setAttribute("preserveAspectRatio","none");
  svg.setAttribute("aria-label",title + ", most recent sample at right");
  svg.setAttribute("role","img");
  function trace(points, color, width) {
    const line = document.createElementNS(svg.namespaceURI,"polyline");
    line.setAttribute("points",points);
    line.setAttribute("fill","none");
    line.setAttribute("stroke",color);
    line.setAttribute("stroke-width",width);
    line.setAttribute("stroke-linejoin","round");
    line.setAttribute("vector-effect","non-scaling-stroke");
    svg.append(line);
  }
  for (const y of [30,60,90]) trace("0," + y + " 600," + y,"#233e4b",1);
  const start = Date.parse(samples[0].at), span = Math.max(1,Date.parse(samples.at(-1).at) - start);
  lines.forEach(([field,label],i) => {
    trace(samples.map(s => {
      const x = 6 + (Date.parse(s.at) - start) / span * 588;
      return x + "," + (112 - s[field] * 104 / maximum);
    }).join(" "), i ? "#ffd38c" : "#6ce8c5",2.5);
    key.append(node("span",label,i ? "alt" : "key"));
  });
  key.append(node("span",Math.max(1, Math.round(span / 60000)) + " min"));
  chart.append(top,svg,key);
  return chart;
}
function performancePanel() {
  const samples = Array.isArray(world.samples) ? world.samples : [];
  const last = samples.at(-1);
  const at = last && Date.parse(last.at);
  const current = world.running && at && Date.now() - at < 90000;
  message("sample-time", at && world.running ? "Sampled " + age(at) : "");
  message("sample-note", !world.running ? "Performance sampling resumes when the server starts." :
    !last ? "Waiting for the first performance sample." : !current ? "Readings are delayed. The charts show the last available samples." : "");
  const metrics = $("metrics");
  metrics.replaceChildren();
  const chart = $("history");
  chart.replaceChildren();
  if (!world.running || !last) return;
  if (current) {
    const card = (label,value,note,css) => {
      const block = node("div",null,"metric");
      block.append(node("span",label,"eyebrow"),node("strong",value,css),node("small",note));
      metrics.append(block);
    };
    card("Players", last.players, last.venues + " venues · " + last.guests + " guests");
    card("Server CPU", last.cpu.toFixed(1) + "%", "100% per logical core");
    card("Memory", last.ram >= 1024 ? (last.ram/1024).toFixed(1) + " GiB" : Math.round(last.ram) + " MiB", "Resident memory");
    card("Worst stall", Math.round(last.worst) + " ms", "Target under 40 ms",last.worst >= 100 ? "high" : last.worst >= 40 ? "slow" : "");
    card("Tick p95", last.tick.toFixed(1) + " ms", "95th percentile");
    card("Upload", Math.round(last.upload) + " KB/s", "Outbound transfer");
  }
  if (samples.length > 1) {
    chart.append(plot("Response time",samples,[["worst","Worst stall"],["tick","Tick p95"]],40," ms"),
      plot("Server CPU",samples,[["cpu","% of one core"]],100,"%"));
  }
}

const loginReminder = browserLogin ? " A launcher update will ask you to sign in again." : "";
const titles = {
  start:"Start server",stop:"Stop server",restart:"Restart & update","cancel-restart":"Cancel restart",
  announce:"Announce",money:"Grant money",skills:"Grant skill points",respawn:"Return home",
  kick:"Kick",ban:"Ban account",unban:"Unban account"
};
const destructive = action => ["stop","kick","ban"].includes(action);
const sheet = $("sheet");
function showSheet(title, detail) {
  $("dialog-title").textContent = title;
  $("details").hidden = !detail;
  $("command").hidden = detail;
  message("dialog-error");
  if (!sheet.open) sheet.showModal();
  sheet.scrollTop = 0;
  controls();
}
function playerFacts(player) {
  const list = node("dl");
  const field = (label,text) => list.append(node("dt",label),node("dd",text));
  field("Account","@" + player.username);
  field("Status",player.banned ? "Banned" : player.online ? "Online" : "Offline");
  if (player.online) {
    field("Location",player.location);
    if (player.lastSeen) field("Last seen",age(player.lastSeen));
    if (player.respawnPending) field("Return home","Queued");
  }
  if (player.banned) {
    if (player.bannedAt) field("Banned",new Date(player.bannedAt).toLocaleString());
    field("Reason",player.banReason || "No reason provided");
  }
  field("Wallet",currency(player.cashCents));
  if (player.id) field("Skill points",player.skillPoints);
  return list;
}
function openPlayer(player) {
  selected = player;
  operation = "";
  const actions = node("div",null,"actions");
  for (const id of ["money","skills","respawn","kick",player.banned ? "unban" : "ban"]) {
    const button = node("button",titles[id],destructive(id) ? "danger" : "");
    if (id === "ban" || id === "unban") button.classList.add("wide");
    button.dataset.operation = id;
    button.onclick = () => edit(id, player);
    actions.append(button);
  }
  $("details").replaceChildren(playerFacts(currentPlayer(player) || player),actions);
  showSheet(nameOf(player), true);
}
function impact(action, player) {
  const account = player && "@" + player.username;
  const name = player && nameOf(player) + " (" + account + ")";
  return {
    start:"Update the launcher and game, then start the world." + loginReminder,
    stop:"Save the world and stop the server now. Connected players will be disconnected.",
    restart:"Notify players and save the world. Update the launcher and game, then restart." + loginReminder,
    "cancel-restart":"Keep the world running and notify players that the countdown was cancelled.",
    announce:"Send a message to every connected player.",
    money:"Add funds to the shared account wallet for " + account + ".",
    skills:"Add skill points to " + name + ".",
    respawn:"End the current activity and send " + name + " home.",
    kick:"Sign " + account + " out of every session. They can sign in again.",
    ban:"Sign " + account + " out and block sign-in until an administrator removes the ban.",
    unban:"Allow " + account + " to sign in again."
  }[action];
}
function field(id, title, hint, options = {}) {
  const label = node("label",title);
  label.htmlFor = id;
  const entry = node(options.inputMode ? "input" : "textarea");
  Object.assign(entry,{id,required:true},options);
  const help = node("small",hint);
  help.id = id + "-hint";
  entry.setAttribute("aria-describedby",help.id);
  entry.oninput = () => entry.setCustomValidity("");
  $("fields").append(label,entry,help);
}
function edit(action, player = null) {
  if (!permitted(action,player)) return;
  selected = player;
  operation = action;
  reviewed = null;
  $("impact").textContent = impact(action,player);
  $("fields").replaceChildren();
  if (action === "announce") field("message","Announcement","Up to 240 characters.",{maxLength:240});
  if (action === "restart") field("seconds","Countdown in seconds","Choose 30 to 600 seconds.",{inputMode:"numeric",value:"60"});
  if (action === "money") field("amount","Amount in dollars","Enter $0.01 to $1,000,000.00.",{inputMode:"decimal"});
  if (action === "skills") field("amount","Skill points","Enter 1 to 10,000 whole points.",{inputMode:"numeric"});
  if (["restart","ban","kick"].includes(action)) {
    const restart = action === "restart";
    const hint = restart ? "Visible to all players. Up to 160 characters." :
      action === "ban" ? "The player can see this reason. Up to 240 characters." : "Up to 240 characters.";
    field("reason","Reason",hint,{maxLength:restart ? 160 : 240,value:restart ? "Server maintenance" : ""});
  }
  showSheet(titles[action],false);
  if (!$("fields").childElementCount) review();
  else drafting();
}
for (const button of worldButtons) button.onclick = () => edit(button.dataset.world);
function drafting() {
  reviewed = null;
  $("fields").hidden = false;
  message("review");
  message("dialog-error");
  $("submit").textContent = "Review";
  $("submit").className = "primary";
  $("back").textContent = selected ? "Back" : "Cancel";
  $("fields").querySelector("input,textarea")?.focus();
}
function invalid(id,text) {
  $(id).setCustomValidity(text);
  $(id).reportValidity();
}
function review() {
  const body = selected ? {action:"player-action",operation,id:selected.id || "",accountId:selected.accountId} : {action:operation};
  const lines = [];
  if ($("amount")) {
    const value = $("amount").value.trim();
    if (operation === "money") {
      if (!/^\d{1,7}(?:\.\d{1,2})?$/.test(value)) return invalid("amount","Enter dollars and up to two decimal places.");
      const [whole,fraction = ""] = value.split(".");
      body.amount = Number(whole)*100 + Number(fraction.padEnd(2,"0"));
      if (body.amount < 1 || body.amount > 100000000) return invalid("amount","Choose an amount from $0.01 to $1,000,000.00.");
      lines.push("Grant " + currency(body.amount) + " to @" + selected.username);
    } else {
      if (!/^\d+$/.test(value) || Number(value)<1 || Number(value)>10000) return invalid("amount","Enter 1 to 10,000 whole points.");
      body.amount = Number(value);
      lines.push("Grant " + body.amount + " skill points to " + nameOf(selected));
    }
  }
  if ($("seconds")) {
    const value = $("seconds").value.trim();
    if (!/^\d+$/.test(value) || Number(value)<30 || Number(value)>600) return invalid("seconds","Choose 30 to 600 whole seconds.");
    body.seconds = Number(value);
    lines.push("Restart after " + value + " seconds");
  }
  for (const key of ["message","reason"]) {
    if (!$(key)) continue;
    const value = $(key).value.replace(/[\u0000-\u001f\u007f]/g," ").trim();
    if (!value) return invalid(key,key === "message" ? "Write a message." : "Enter a reason.");
    body[key] = value;
    lines.push(key === "reason" ? "Reason\n" + value : value);
  }
  reviewed = body;
  $("fields").hidden = true;
  message("review",lines.join("\n\n"));
  $("submit").className = destructive(operation) ? "danger" : "primary";
  $("submit").textContent = operation === "announce" ? "Send announcement" : operation === "restart" ? "Schedule restart" : titles[operation];
  $("back").textContent = lines.length ? "Edit" : "Back";
  $("back").focus();
}
$("back").onclick = () => {
  if (sending) return;
  if (reviewed && $("fields").childElementCount) drafting();
  else if (selected) openPlayer(selected);
  else sheet.close();
};
$("close-sheet").onclick = () => sheet.close();
sheet.oncancel = event => { if (sending) event.preventDefault(); };
sheet.onclose = () => {
  const key = selected && keyOf(selected);
  selected = reviewed = null;
  operation = "";
  $("details").replaceChildren();
  $("fields").replaceChildren();
  if (key) [...$("roster").children].find(button => button.dataset.player === key)?.focus({preventScroll:true});
};
$("command").onsubmit = async event => {
  event.preventDefault();
  if (sending || !permitted(operation,selected)) return;
  if (!reviewed) return review();
  const body = reviewed;
  sending = true;
  for (const channel of [...readers.keys()]) cancelRead(channel);
  controls();
  message("dialog-error");
  $("submit").textContent = "Sending…";
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 60000);
  try {
    const result = await request(body,controller.signal);
    sheet.close();
    notify(result.message || "Request completed.");
  } catch (error) {
    if (controller.signal.aborted || error instanceof TypeError) {
      sheet.close();
      notify("No confirmation received. Check the latest state before trying again.");
    } else {
      if ($("fields").childElementCount) drafting();
      else $("submit").textContent = titles[operation];
      message("dialog-error",error.message);
    }
  } finally {
    clearTimeout(timeout);
    sending = false;
    stale = true;
    await refresh(true);
  }
};

// Pause reads when the page is backgrounded. On return require a fresh
// response before allowing any operation from an older confirmation.
document.addEventListener("visibilitychange", () => {
  if (document.hidden) {
    for (const channel of [...readers.keys()]) cancelRead(channel);
    stale = true;
    controls();
  } else refresh(true);
});
window.addEventListener("online",() => refresh(true));
setInterval(clock,1000);
setInterval(refresh,5000);
refresh();
