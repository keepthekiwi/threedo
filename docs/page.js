// Address of the donation page. While it is empty, the page does not mention donations.
const SUPPORT_URL = "";

const root = document.documentElement;
const calm = matchMedia("(prefers-reduced-motion: reduce)").matches;
const $ = (id) => document.getElementById(id);
const words = {
  en: {
    todos: ["Finish the proposal", "Pay the invoice", "Walk for 20 minutes"], extra: "Call the dentist", heading: "Extra", add: "New to-do",
    done: "All done", open: (n) => `${n} still open`, again: "Start the day again",
    hint: ["Try it: check off a to-do.", "There is room for one more. Or finish your three.", "The list is full. Finish something first.", "Keep going until your three are done.", "Your three are done. That was the day."],
    about: document.querySelector("meta[name=description]").content,
    title: "ThreeDo: three things a day, on your Mac", field: "Many triangles, three of them stand out",
  },
  de: {
    todos: ["Angebot fertig schreiben", "Rechnung überweisen", "20 Minuten spazieren"], extra: "Zahnarzt anrufen", heading: "Zusatz", add: "Neues Todo",
    done: "Alles geschafft", open: (n) => `Noch ${n} offen`, again: "Tag neu beginnen",
    hint: ["Probier es aus: Hak ein Todo ab.", "Jetzt ist Platz für ein neues. Oder schaff deine drei.", "Die Liste ist voll. Erledige erst etwas.", "Weiter, bis deine drei geschafft sind.", "Deine drei sind geschafft. Das war der Tag."],
    about: "ThreeDo ist ein kleines, kostenloses Fokus-Werkzeug für den Mac. Du wählst drei Todos für heute, ein neues passt erst dazu, wenn eins erledigt ist. Kein Konto, kein Netzwerk, quelloffen.",
    title: "ThreeDo: drei Dinge am Tag, auf deinem Mac", field: "Viele Dreiecke, drei davon stechen hervor",
  },
};
let lang = "en", done = [false, false, false], extra = null, timers = [];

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

function render(focus) {
  const w = words[lang], list = $("rows"), open = done.filter((d) => !d).length + (extra === false ? 1 : 0);
  const all = done.every(Boolean);
  list.replaceChildren(...w.todos.map((t, i) => row(t, done[i], () => {
    done[i] = !done[i];
    render(i);
    if (done[i] && done.every(Boolean)) finale();
  })));
  if (extra !== null || open < 3) {
    const h = document.createElement("li");
    h.className = "extra";
    h.textContent = w.heading;
    list.append(h, extra === null ? row(w.add, false, () => { extra = false; render(3); }, true) : row(w.extra, extra, () => {
      if (extra && open >= 3) return;
      extra = !extra;
      render(3);
    }));
  }
  $("state").textContent = open === 0 ? w.done : open < 3 ? w.open(open) : "";
  const hint = $("hint");
  hint.textContent = w.hint[all ? 4 : extra === null ? (open < 3 ? 1 : 0) : open >= 3 ? 2 : 3];
  if (all) {
    const b = document.createElement("button");
    b.type = "button";
    b.className = "again";
    b.textContent = w.again;
    b.addEventListener("click", () => { reset(); render(0); });
    hint.append(" ", b);
  }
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
  render();
}
for (const b of document.querySelectorAll("[data-set]")) b.addEventListener("click", () => setLanguage(b.dataset.set));
if (SUPPORT_URL) {
  $("support").hidden = false;
  for (const a of document.querySelectorAll("[data-support]")) a.href = SUPPORT_URL;
}
setLanguage(new URLSearchParams(location.search).get("lang") === "de" ? "de" : "en");
