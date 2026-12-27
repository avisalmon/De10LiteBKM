/* The shared script of the course's lesson pages (built by scripts/lesson_page/build.py). The lesson's own script
   sets window.LESSON = { id, IMG, TOURS, init(C) } before this runs. localStorage only inside try {}. */
(function () {
  "use strict";
  var L = window.LESSON || { id: 0, IMG: {}, TOURS: {} };
  var KEY = "de10-course-lesson" + L.id;
  var state = { lang: null, seen: {}, won: {} }, hooks = [];
  function load() { try { var s = JSON.parse(localStorage.getItem(KEY) || "{}"); state.lang = s.lang || null; state.seen = s.seen || {}; state.won = s.won || {}; } catch (e) {} }
  function save() { try { localStorage.setItem(KEY, JSON.stringify(state)); } catch (e) {} }
  function $(sel, root) { return (root || document).querySelector(sel); }
  function $$(sel, root) { return Array.prototype.slice.call((root || document).querySelectorAll(sel)); }
  function he() { return document.documentElement.getAttribute("data-lang") === "he"; }
  function T(en, hb) { return he() ? hb : en; }

  /* ---------- language ---------- */
  function setLang(lang) {
    var root = document.documentElement;
    root.setAttribute("data-lang", lang); root.setAttribute("lang", lang); root.setAttribute("dir", lang === "he" ? "rtl" : "ltr");
    $$("[data-set-lang]").forEach(function (b) { b.setAttribute("aria-pressed", String(b.getAttribute("data-set-lang") === lang)); });
    state.lang = lang; save();
    buildRail(); renderTours(); hooks.forEach(function (f) { f(); });
  }
  $$("[data-set-lang]").forEach(function (b) { b.addEventListener("click", function () { setLang(b.getAttribute("data-set-lang")); }); });

  /* ---------- chapter rail and progress ---------- */
  var chapters = $$("main > section[id]");
  function buildRail() {
    var rail = $("#rail"); rail.innerHTML = "";
    chapters.forEach(function (c) {
      var li = document.createElement("li"), a = document.createElement("a");
      a.href = "#" + c.id; a.textContent = c.getAttribute(he() ? "data-he" : "data-en");
      li.appendChild(a); rail.appendChild(li);
    });
    markHere();
  }
  function markHere() {
    var y = window.scrollY + 120, here = chapters[0];
    chapters.forEach(function (c) { if (c.offsetTop <= y) here = c; });
    if (!state.seen[here.id]) { state.seen[here.id] = 1; save(); }
    $$("#rail a").forEach(function (a) {
      var id = a.getAttribute("href").slice(1);
      a.classList.toggle("here", id === here.id); a.classList.toggle("seen", !!state.seen[id]);
    });
    var max = document.documentElement.scrollHeight - window.innerHeight;
    $("#bar").style.width = (max > 0 ? Math.min(100, 100 * window.scrollY / max) : 0) + "%";
  }
  window.addEventListener("scroll", function () { window.requestAnimationFrame(markHere); }, { passive: true });

  /* ---------- step-by-step tours on real screenshots ---------- */
  var tours = [];
  function renderTours() { tours.forEach(function (f) { f(); }); }
  $$(".tour").forEach(function (fig) {
    var t = L.TOURS[fig.getAttribute("data-tour")], k = 0, timer = null;
    fig.innerHTML = "<div class='tour-title'></div><div class='tour-stage'><img alt=''><div class='tour-hot'></div></div>" +
      "<div class='tour-cap'><span class='tour-num'></span><span class='tour-txt'></span></div>" +
      "<div class='tour-nav'><button type='button' class='btn ghost' data-a='prev'></button><span class='tour-dots'></span>" +
      "<button type='button' class='btn ghost' data-a='play'></button><button type='button' class='btn' data-a='next'></button></div>";
    var img = $("img", fig), hot = $(".tour-hot", fig);
    function pct(v, all) { return (100 * v / all) + "%"; }
    function render() {
      var st = t.steps[k], r = st.r, im = L.IMG[st.img];
      if (img.getAttribute("src") !== im.src) { img.src = im.src; img.alt = im.alt; }
      $(".tour-title", fig).textContent = he() ? t.title[1] : t.title[0];
      hot.style.left = pct(r[0], im.w); hot.style.top = pct(r[1], im.h); hot.style.width = pct(r[2], im.w); hot.style.height = pct(r[3], im.h);
      $(".tour-num", fig).textContent = (k + 1) + " / " + t.steps.length;
      $(".tour-txt", fig).innerHTML = he() ? st.he : st.en;
      $(".tour-dots", fig).innerHTML = t.steps.map(function (x, i) { return "<i class='" + (i === k ? "on" : "") + "'></i>"; }).join("");
      $("[data-a=prev]", fig).textContent = T("◀ Back", "הקודם ▶"); $("[data-a=next]", fig).textContent = T("Next ▶", "◀ הבא");
      $("[data-a=play]", fig).textContent = timer ? T("■ Stop", "■ עצור") : T("▶ Play", "▶ נגן");
      $("[data-a=prev]", fig).disabled = k === 0;
    }
    function go(n) { k = Math.max(0, Math.min(t.steps.length - 1, n)); render(); }
    function stop() { clearInterval(timer); timer = null; render(); }
    $("[data-a=prev]", fig).addEventListener("click", function () { stop(); go(k - 1); });
    $("[data-a=next]", fig).addEventListener("click", function () { stop(); go(k + 1 >= t.steps.length ? 0 : k + 1); });
    $("[data-a=play]", fig).addEventListener("click", function () {
      if (timer) { stop(); return; }
      if (k >= t.steps.length - 1) k = 0;
      timer = setInterval(function () { if (k >= t.steps.length - 1) stop(); else go(k + 1); }, 4200); render();
    });
    tours.push(render);
  });

  /* ---------- 7-segment digits: on = [a, b, c, d, e, f, g], 1 = lit ---------- */
  var SEGS = { a: "M10 4h26l-4 6H14z", b: "M38 6l4 4v24l-4 4-4-4V12z", c: "M38 42l4 4v24l-4 4-4-4V48z", d: "M10 76h26l-4-6H14z",
               e: "M8 42l4 4v20l-4 6-4-4V46z", f: "M8 6l4 6v22l-4 4-4-4V10z", g: "M12 40l4-4h14l4 4-4 4H16z" };
  function segSvg(cls) {
    return "<svg viewBox='0 0 46 80' class='" + (cls || "") + "'>" + "abcdefg".split("").map(function (s) {
      return "<path class='sg' data-s='" + s + "' d='" + SEGS[s] + "'/>"; }).join("") + "</svg>";
  }
  function paintSeg(svg, on) { "abcdefg".split("").forEach(function (s, i) { $("[data-s=" + s + "]", svg).classList.toggle("on", !!on[i]); }); }
  /* the right segments for 0-F, a..g */
  var HEXON = ["1111110", "0110000", "1101101", "1111001", "0110011", "1011011", "1011111", "1110000",
               "1111111", "1111011", "1110111", "0011111", "1001110", "0111101", "1001111", "1000111"]
              .map(function (b) { return b.split("").map(Number); });

  /* ---------- a virtual DE10-Lite: switches, keys, LEDs, 7-segment digits ---------- */
  function virtualBoard(root, o) {
    var sw = [0,0,0,0,0,0,0,0,0,0], key = [1, 1], ledEls = [], hexEls = [];
    root.classList.add("board");
    var col = document.createElement("div"); col.className = "board-col"; root.appendChild(col);
    if (o.hex) {
      var hr = document.createElement("div"); hr.className = "hex-row"; col.appendChild(hr);
      for (var h = o.hex - 1; h >= 0; h--) (function (h) {
        var w = document.createElement("div"); w.innerHTML = segSvg("hex") + "<div class='hex-lab'>HEX" + h + "</div>"; hr.appendChild(w); hexEls[h] = $("svg", w);
      })(h);
    }
    if (o.leds !== false) {
      var lr = document.createElement("div"); lr.className = "led-row"; col.appendChild(lr);
      for (var n = 9; n >= 0; n--) (function (n) { var l = document.createElement("div"); l.className = "led"; l.innerHTML = "<i></i>" + n; lr.appendChild(l); ledEls[n] = l; })(n);
    }
    var bottom = document.createElement("div"); bottom.style.display = "flex"; bottom.style.gap = "26px"; bottom.style.alignItems = "center"; bottom.style.direction = "ltr"; col.appendChild(bottom);
    var sr = document.createElement("div"); sr.className = "sw-row"; bottom.appendChild(sr);
    for (var m = 9; m >= 0; m--) (function (m) {
      var b = document.createElement("button"); b.type = "button"; b.className = "sw"; b.setAttribute("aria-pressed", "false");
      b.innerHTML = "<span class='lever'></span><span class='lab'>SW" + m + "</span>";
      if (o.sws && o.sws.indexOf(m) < 0) b.style.opacity = ".35";
      b.addEventListener("click", function () { sw[m] ^= 1; b.setAttribute("aria-pressed", String(!!sw[m])); paint(); });
      sr.appendChild(b);
    })(m);
    if (o.keys) {
      var kr = document.createElement("div"); kr.className = "key-row"; bottom.appendChild(kr);
      [1, 0].forEach(function (k) {
        var b = document.createElement("button"); b.type = "button"; b.className = "keybtn"; b.textContent = "KEY" + k;
        function dn(e) { e.preventDefault(); key[k] = 0; b.classList.add("down"); paint(); if (o.press) o.press(k, sw); paint(); }
        function up() { if (!key[k]) { key[k] = 1; b.classList.remove("down"); paint(); } }
        b.addEventListener("mousedown", dn); b.addEventListener("touchstart", dn); b.addEventListener("mouseup", up);
        b.addEventListener("mouseleave", up); b.addEventListener("touchend", up);
        b.addEventListener("keydown", function (e) { if (e.key === " " || e.key === "Enter") dn(e); });
        b.addEventListener("keyup", up);
        kr.appendChild(b);
      });
    }
    function paint() {
      var out = o.logic(sw, key) || {};
      if (out.ledr) for (var n = 0; n < 10; n++) if (ledEls[n]) ledEls[n].classList.toggle("on", !!out.ledr[n]);
      if (out.hex) for (var h = 0; h < hexEls.length; h++) paintSeg(hexEls[h], out.hex[h] || [0,0,0,0,0,0,0]);
    }
    paint();
    return { paint: paint, sw: sw, key: key };
  }

  /* ---------- start ---------- */
  var C = { $: $, $$: $$, T: T, he: he, state: state, save: save, onLang: function (f) { hooks.push(f); },
            virtualBoard: virtualBoard, segSvg: segSvg, paintSeg: paintSeg, HEXON: HEXON };
  if (L.init) L.init(C);
  $("#reset").addEventListener("click", function () { state.seen = {}; state.won = {}; save(); buildRail(); hooks.forEach(function (f) { f(); }); });
  load();
  var asked = (location.search.match(/[?&]lang=(en|he)/) || [])[1];
  setLang(asked || state.lang || "en");
})();
