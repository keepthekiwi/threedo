const root = document.documentElement;
const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
const $ = (id) => document.getElementById(id);
const words = {
  en: {
    todos: ["Finish the proposal", "Pay the invoice", "Walk for 20 minutes"], extra: "Call the dentist", heading: "Extra", add: "New to-do",
    done: "All done", open: (n) => `${n} still open`, again: "Start the day again", watch: "Watch again",
    show: ["Pick three things for today.", "Then do them, one by one.", "All three done. That was the day."],
    hint: ["Try it: check off a to-do.", "There is room for one more. Or finish your three.", "The list is full. Finish something first.", "Keep going until your three are done.", "Your three are done. That was the day."],
    about: document.querySelector("meta[name=description]").content,
    title: "ThreeDo: three things a day, on your Mac", field: "Many triangles, three of them stand out",
  },
  de: {
    todos: ["Angebot fertig schreiben", "Rechnung überweisen", "20 Minuten spazieren"], extra: "Zahnarzt anrufen", heading: "Zusatz", add: "Neues Todo",
    done: "Alles geschafft", open: (n) => `Noch ${n} offen`, again: "Tag neu beginnen", watch: "Noch mal ansehen",
    show: ["Such dir drei Dinge für heute aus.", "Dann eins nach dem anderen.", "Alle drei geschafft. Das war der Tag."],
    hint: ["Probier es aus: Hak ein Todo ab.", "Jetzt ist Platz für ein neues. Oder schaff deine drei.", "Die Liste ist voll. Erledige erst etwas.", "Weiter, bis deine drei geschafft sind.", "Deine drei sind geschafft. Das war der Tag."],
    about: "ThreeDo ist ein kleines, kostenloses Fokus-Werkzeug für den Mac. Du wählst drei Todos für heute, ein neues passt erst dazu, wenn eins erledigt ist. Kein Konto, kein Netzwerk, Open Source.",
    title: "ThreeDo: drei Dinge am Tag, auf deinem Mac", field: "Viele Dreiecke, drei davon stechen hervor",
  },
};
let lang = "en", done = [false, false, false], extra = null, timers = [];
/* While the island shows itself: the caption, how many to-dos are visible, the timers. */
let show = null, shown = 3, steps = [], watched = false;

/* The island: the same rule as in the app. */
function row(text, pressed, onClick, isNew) {
  const li = document.createElement("li"), b = document.createElement("button");
  b.type = "button";
  b.className = isNew ? "row new" : "row";
  if (!isNew) b.setAttribute("aria-pressed", pressed);
  const o = document.createElement("span"), t = document.createElement("span");
  o.className = "o";
  if (isNew) o.textContent = "+";
  else o.innerHTML = '<svg viewBox="0 0 12 12" aria-hidden="true"><path d="M2.5 6.4 5 8.8 9.6 3.4" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>';
  t.className = "t";
  t.textContent = text;
  b.append(o, t);
  b.addEventListener("click", onClick);
  li.append(b);
  return li;
}

function render(focus, pop) {
  const w = words[lang], list = $("rows"), island = $("island"), before = island.offsetHeight, open = done.filter((d) => !d).length + (extra === false ? 1 : 0);
  const all = done.every(Boolean);
  list.replaceChildren(...w.todos.map((t, i) => row(t, done[i], () => {
    done[i] = !done[i];
    render(i);
    if (done[i] && done.every(Boolean)) finale();
  })));
  [...list.children].forEach((li, i) => li.classList.toggle("wait", i >= shown));
  if (pop !== undefined) list.children[pop].firstChild.classList.add("pop");
  document.querySelectorAll("#mark path").forEach((p, i) => p.classList.toggle("ok", done[i]));
  if (show === null && (extra !== null || open < 3)) {
    const h = document.createElement("li");
    h.className = "extra";
    h.textContent = w.heading;
    list.append(h, extra === null ? row(w.add, false, () => { extra = false; render(3); }, true) : row(w.extra, extra, () => {
      if (extra && open >= 3) return;
      extra = !extra;
      render(3);
    }));
  }
  $("state").setAttribute("aria-live", show === null ? "polite" : "off");
  $("state").textContent = open === 0 ? w.done : open < 3 ? w.open(open) : "";
  const hint = $("hint");
  hint.textContent = show !== null ? w.show[show] : w.hint[all ? 4 : extra === null ? (open < 3 ? 1 : 0) : open >= 3 ? 2 : 3];
  const button = (text, onClick) => {
    const b = document.createElement("button");
    b.type = "button";
    b.className = "again";
    b.textContent = text;
    b.addEventListener("click", onClick);
    hint.append(" ", b);
  };
  if (show === null && all) button(w.again, () => { reset(); render(0); });
  else if (show === null && watched && open === 3 && extra === null) button(w.watch, () => play());
  const after = island.offsetHeight;
  if (!calm && before && before !== after) island.animate([{ height: `${before}px` }, { height: `${after}px` }], { duration: 280, easing: "cubic-bezier(.3, .9, .3, 1)" });
  if (focus !== undefined) list.querySelectorAll("button")[focus]?.focus({ preventScroll: true });
}

function reset() {
  done = [false, false, false];
  extra = null;
  timers.forEach(clearTimeout);
  $("stage").className = "stage";
}

/* Triangle number `column` in a row of upward and downward triangles. */
function triangle(x, y, side, up) {
  const h = side * 0.866;
  return up ? `M${x} ${y + h}L${x + side / 2} ${y}L${x + side} ${y + h}Z` : `M${x} ${y}L${x + side / 2} ${y + h}L${x + side} ${y}Z`;
}
function path(d, attributes) {
  const p = document.createElementNS("http://www.w3.org/2000/svg", "path");
  p.setAttribute("d", d);
  for (const [k, v] of Object.entries(attributes)) k === "i" ? p.style.setProperty("--i", v) : p.setAttribute(k, v);
  return p;
}

/* Five rows of small triangles build a big one. */
function finale() {
  const stage = $("stage"), svg = document.createElementNS("http://www.w3.org/2000/svg", "svg"), side = 56, h = side * 0.866 + 5;
  const colors = ["#30d158", "#64b5ff", "#bf5af2"];
  svg.setAttribute("viewBox", "0 0 320 270");
  for (let r = 0; r < 5; r++) for (let i = 0; i <= 2 * r; i++) {
    const c = colors[r % 3];
    svg.append(path(triangle(160 - side / 2 + (i - r) * (side / 2 + 3), r * h, side, i % 2 === 0), { fill: c, stroke: c, class: i % 2 ? "down" : "up", i: 250 + r * 420 + i * 45 }));
  }
  timers.forEach(clearTimeout);
  stage.replaceChildren(svg);
  stage.className = "stage on";
  timers = [setTimeout(() => stage.classList.add("lit"), calm ? 0 : 2900), setTimeout(() => { stage.className = "stage"; }, calm ? 1800 : 4400)];
}

/* The island shows a day by itself, once. Any click or key inside it hands over to the visitor. */
function play() {
  const island = $("island"), pointer = $("pointer");
  const at = (ms, what) => steps.push(setTimeout(what, ms));
  const moveTo = (i) => {
    const box = island.getBoundingClientRect(), o = $("rows").children[i].querySelector(".o").getBoundingClientRect();
    pointer.style.transform = `translate(${o.left - box.left + 9}px, ${o.top - box.top + 9}px)`;
  };
  const check = (i) => {
    pointer.classList.add("down");
    at(130, () => { pointer.classList.remove("down"); done[i] = true; render(undefined, i); });
  };
  endShow();
  reset();
  show = shown = 0;
  island.classList.add("closed");
  render();
  pointer.style.transform = `translate(${island.offsetWidth * 0.7}px, ${island.offsetHeight - 30}px)`;
  at(1100, () => island.classList.remove("closed"));
  for (let i = 1; i <= 3; i++) at(1300 + i * 450, () => { shown = i; $("rows").children[i - 1].classList.remove("wait"); });
  at(4000, () => { show = 1; render(); pointer.classList.add("on"); moveTo(0); });
  at(4900, () => check(0));
  at(5700, () => moveTo(1));
  at(6500, () => check(1));
  at(7300, () => moveTo(2));
  at(8100, () => check(2));
  at(8700, () => { show = 2; render(); pointer.classList.remove("on"); });
  at(9400, finale);
  at(14000, () => island.classList.add("closed"));
  at(16200, () => { endShow(); watched = true; reset(); render(); });
}
function endShow() {
  steps.forEach(clearTimeout);
  steps = [];
  show = null;
  shown = 3;
  $("island").classList.remove("closed");
  $("pointer").classList.remove("on", "down");
  $("rows").querySelectorAll(".wait").forEach((li) => li.classList.remove("wait"));
}
/* The rows stay in place, so the click that ends the show still counts. */
function takeOver() {
  if (show === null) return;
  endShow();
  watched = true;
  timers.forEach(clearTimeout);
  $("stage").className = "stage";
  if (done.every(Boolean)) { reset(); render(); }
  else $("hint").textContent = words[lang].hint[0];
}
for (const type of ["pointerdown", "focusin"]) $("island").addEventListener(type, takeOver, true);
$("island").addEventListener("click", (e) => { if (show === null && !e.target.closest("button")) render(); });

/* Many to-dos, three of them matter. */
const field = $("field"), side = 52, step = side / 2 + 5, picks = [23, 42, 60];
for (let r = 0; r < 7; r++) for (let c = 0; c < 15; c++) {
  const i = r * 15 + c;
  field.append(path(triangle(c * step + 8, r * 54, side, (r + c) % 2 === 0), { class: picks.includes(i) ? "pick" : "", i }));
}
if (!calm && "IntersectionObserver" in window) {
  field.classList.remove("calm");
  new IntersectionObserver((entries, observer) => {
    if (!entries[0].isIntersecting) return;
    observer.disconnect();
    setTimeout(() => field.classList.add("calm"), 500);
  }, { threshold: 0.45 }).observe(field);
}

/* A working day on a Mac. Everything follows from the time `now`, so pausing only means stopping the clock. */
const scene = {
  en: {
    app: "Editor", pause: "Pause", play: "Play",
    captions: ["You work as usual. ThreeDo waits next to the camera.", "Something done? Move the mouse up and check it off.", "Then carry on. The list folds away by itself.", "Three green triangles. That was the day."],
    pages: [
      ["9:41", "Proposal", "Hello everyone,\nthis is the plan for the spring workshop. We start with a short round, then each group picks a topic."],
      ["13:20", "Invoice", "Received on Monday, due on Friday.\nAmount checked, transfer sent. Copy goes into the folder for December."],
      ["16:55", "Ideas", "Notes from the walk:\nShorter introduction. More time for questions. Ask Kim about the room."],
    ],
  },
  de: {
    app: "Editor", pause: "Pause", play: "Abspielen",
    captions: ["Du arbeitest ganz normal. ThreeDo wartet neben der Kamera.", "Etwas erledigt? Mit der Maus nach oben und abhaken.", "Dann geht es weiter. Die Liste klappt von selbst zu.", "Drei grüne Dreiecke. Das war der Tag."],
    pages: [
      ["9:41", "Angebot", "Hallo zusammen,\nhier ist der Plan für den Workshop im Frühling. Wir starten mit einer kurzen Runde, dann wählt jede Gruppe ein Thema."],
      ["13:20", "Rechnung", "Am Montag gekommen, fällig am Freitag.\nBetrag geprüft, Überweisung ist raus. Kopie kommt in den Ordner für Dezember."],
      ["16:55", "Ideen", "Notizen vom Spaziergang:\nKürzere Einleitung. Mehr Zeit für Fragen. Kim nach dem Raum fragen."],
    ],
  },
};
const ROUND = 7600, END = 3 * ROUND + 1200;
let now = 0, clock = null, paused = false, inView = false, spot = "";

function drawMac() {
  const s = scene[lang], over = now >= 3 * ROUND - 700, i = Math.min(2, Math.floor(now / ROUND)), t = now - i * ROUND;
  const open = t >= 3700 && t < 6300, ticked = i + (t >= 5150 ? 1 : 0), [time, name, text] = s.pages[i];
  const set = (id, value) => { if ($(id).textContent !== value) $(id).textContent = value; };
  set("app", s.app);
  set("clock", time);
  set("file", name);
  set("head", name);
  set("typed", text.slice(0, Math.max(0, Math.round((t - 200) / 2800 * text.length))));
  set("caption", s.captions[over ? 3 : open ? 1 : now < 3700 ? 0 : 2]);
  set("pause", paused ? s.play : s.pause);
  $("drop").classList.toggle("closed", !open);
  words[lang].todos.forEach((todo, n) => {
    const li = $("tasks").children[n] ?? $("tasks").appendChild(document.createElement("li"));
    if (li.textContent !== todo) li.textContent = todo;
    li.classList.toggle("ok", n < ticked);
  });
  document.querySelectorAll("#drop .tri path").forEach((p, n) => p.classList.toggle("ok", n < ticked));
  const mouse = $("mouse"), em = parseFloat(getComputedStyle($("mac")).fontSize), drop = $("drop");
  mouse.classList.toggle("down", t >= 5020 && t < 5180);
  const next = t < 2950 || t >= 5900 ? "page" : t < 4200 ? "triangles" : `circle ${i}`;
  if (next === spot) return;
  spot = next;
  const [x, y] = next === "page" ? [$("mac").clientWidth * 0.56, $("mac").clientHeight * 0.7]
    : next === "triangles" ? [drop.offsetLeft + 2 * em, em] : [drop.offsetLeft + 1.75 * em, (2.6 + 2.7 * (i + 0.5)) * em];
  mouse.style.transform = `translate(${x}px, ${y}px)`;
}
function runMac() {
  const go = inView && !paused && !calm;
  if (go && clock === null) clock = setInterval(() => { now = now + 50 >= END + 2200 ? 0 : now + 50; drawMac(); }, 50);
  if (!go && clock !== null) { clearInterval(clock); clock = null; }
  drawMac();
}
if (calm || !("IntersectionObserver" in window)) now = 5600;
else {
  $("pause").hidden = false;
  $("pause").addEventListener("click", () => { paused = !paused; runMac(); });
  new IntersectionObserver((entries) => { inView = entries.at(-1).isIntersecting; runMac(); }, { threshold: 0.3 }).observe($("mac"));
  addEventListener("resize", () => { spot = ""; drawMac(); });
}

/* Language */
function setLanguage(to) {
  lang = to;
  root.lang = root.dataset.lang = to;
  document.title = words[to].title;
  document.querySelector("meta[name=description]").content = words[to].about;
  field.setAttribute("aria-label", words[to].field);
  for (const b of document.querySelectorAll("[data-set]")) b.setAttribute("aria-pressed", b.dataset.set === to);
  for (const img of document.querySelectorAll("[data-img]")) {
    img.dataset.en ??= img.alt;
    img.alt = img.dataset[to];
    const src = `img/${img.dataset.img}-${to}.webp`;
    if (img.getAttribute("src") !== src) img.src = src;
  }
  for (const image of [document.querySelector("#thanks svg"), $("mac")]) {
    image.dataset.en ??= image.getAttribute("aria-label");
    image.setAttribute("aria-label", image.dataset[to]);
  }
  drawMac();
  render();
}
for (const b of document.querySelectorAll("[data-set]")) b.addEventListener("click", () => setLanguage(b.dataset.set));
setLanguage(new URLSearchParams(location.search).get("lang") === "de" ? "de" : "en");
if (!calm && "IntersectionObserver" in window) {
  $("island").classList.add("closed");
  show = shown = 0;
  render();
  new IntersectionObserver((entries, observer) => {
    if (!entries[0].isIntersecting) return;
    observer.disconnect();
    if (show !== null) play();
  }, { threshold: 0.3 }).observe($("island"));
}
