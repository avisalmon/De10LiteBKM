window.LESSON = {
  id: 4,
  IMG: {
    stp: { src: "media/signaltap_setup.png", w: 1400, h: 900, alt: "The Signal Tap window with lock.stp: the instance, the JTAG chain, the signals and the trigger" },
    smenu: { src: "media/menu_state_machine.png", w: 1400, h: 900, alt: "Quartus: Tools, Netlist Viewers, State Machine Viewer" },
    smv: { src: "media/state_machine_viewer.png", w: 1400, h: 900, alt: "The State Machine Viewer: IDLE, GOT1, GOT2, OPEN as circles with arrows, and the transition table" }
  },
  TOURS: {
    stp: { title: ["The Signal Tap window", "החלון של Signal Tap"], steps: [
      { img: "stp", r: [10, 168, 980, 22], en: "<b>auto_signaltap_0</b>: the logic analyzer Quartus built into your chip, 506 logic cells and 1152 bits of on-chip memory for the recording.", he: "<b>auto_signaltap_0</b>: הנתח הלוגי ש-Quartus בנה לתוך השבב שלכם, 506 תאים לוגיים ו-1152 ביטים של זיכרון על השבב בשביל ההקלטה." },
      { img: "stp", r: [998, 148, 388, 60], en: "<b>Hardware</b>: the USB-Blaster (the board's cable). <b>Device</b>: your MAX 10. If Hardware is empty, choose USB-Blaster there.", he: "<b>Hardware</b>: ה-USB-Blaster (הכבל של הלוח). <b>Device</b>: ה-MAX 10 שלכם. אם Hardware ריק, בחרו שם USB-Blaster." },
      { img: "stp", r: [234, 117, 724, 20], en: "Yellow <b>Invalid JTAG configuration</b>: the chip does not run this design (with its Signal Tap) yet.", he: "<b>Invalid JTAG configuration</b> צהוב: השבב עוד לא מריץ את התכנון הזה (עם ה-Signal Tap שלו)." },
      { img: "stp", r: [1116, 216, 24, 24], en: "<b>Program Device</b>, right here: it loads output_files/lock.sof. The yellow turns into <b>Ready to acquire</b>.", he: "<b>Program Device</b>, ממש כאן: הוא טוען את output_files/lock.sof. הצהוב הופך ל-<b>Ready to acquire</b>." },
      { img: "stp", r: [24, 336, 572, 90], en: "The signals it records: KEY[1], SW[0..3] and, below them (scroll), the four state bits state.IDLE, GOT1, GOT2, OPEN.", he: "האותות שהוא מקליט: KEY[1], SW[0..3] ומתחתם (גללו) ארבעת ביטי המצב state.IDLE, GOT1, GOT2, OPEN." },
      { img: "stp", r: [486, 336, 108, 18], en: "The trigger: KEY[1] <b>falling edge</b>, the moment you press. The recording is taken around it.", he: "הטריגר: <b>ירידה</b> של KEY[1], הרגע שבו לוחצים. ההקלטה נלקחת סביבו." },
      { img: "stp", r: [976, 300, 380, 90], en: "Clock MAX10_CLK1_50, sample depth 128: one sample per clock, 128 clocks = 2.56 µs of history.", he: "שעון MAX10_CLK1_50, עומק 128: דגימה אחת לכל שעון, 128 שעונים = 2.56 מיקרו-שניות של היסטוריה." },
      { img: "stp", r: [172, 88, 24, 22], en: "<b>Run Analysis</b> (▶, or F5). It waits for the trigger: now press KEY1 on the board.", he: "<b>Run Analysis</b> (▶, או F5). הוא מחכה לטריגר: עכשיו לחצו KEY1 על הלוח." },
      { img: "stp", r: [26, 436, 62, 20], en: "The <b>Data</b> tab opens with the waveforms. Zoom with the mouse wheel; the state bits show where the machine was at every clock.", he: "לשונית <b>Data</b> נפתחת עם צורות הגל. מזום עם גלגלת העכבר; ביטי המצב מראים איפה המכונה הייתה בכל שעון." } ] },
    smv: { title: ["The State Machine Viewer", "ה-State Machine Viewer"], steps: [
      { img: "smenu", r: [340, 259, 268, 20], en: "After compiling: <b>Tools → Netlist Viewers</b>.", he: "אחרי הקימפול: <b>Tools → Netlist Viewers</b>." },
      { img: "smenu", r: [610, 337, 280, 22], en: "<b>State Machine Viewer</b>. (RTL Viewer, above it, is the one from lesson 2.)", he: "<b>State Machine Viewer</b>. (ה-RTL Viewer שמעליו הוא זה משיעור 2.)" },
      { img: "smv", r: [14, 64, 350, 24], en: "Which machine: <b>lock_fsm:fsm|state</b>, the register <code>state</code> inside the instance <code>fsm</code>. A design with several machines lists them all here.", he: "איזו מכונה: <b>lock_fsm:fsm|state</b>, הרגיסטר <code>state</code> בתוך המופע <code>fsm</code>. בתכנון עם כמה מכונות כולן מופיעות כאן." },
      { img: "smv", r: [390, 296, 650, 220], en: "Quartus read your <code>case</code> and drew it: four circles, the reset arrow into IDLE, an arrow forward for each right digit, arrows back to IDLE for a wrong one, and a loop on each circle (no enter: stay). This is the three-digit starter; after task 2 a fifth circle appears.", he: "Quartus קרא את ה-<code>case</code> שלכם וצייר אותו: ארבעה עיגולים, חץ reset אל IDLE, חץ קדימה לכל ספרה נכונה, חצים חזרה ל-IDLE לספרה שגויה, ולולאה על כל עיגול (אין enter: נשארים). זה הקוד ההתחלתי עם שלוש ספרות; אחרי משימה 2 יופיע עיגול חמישי." },
      { img: "smv", r: [36, 655, 1340, 170], en: "The table: every arrow with its condition, in logic. GOT1 → GOT2 when digit is 0001 (bit 0 on, the rest off), enter is 1 and reset is 0: that is <code>digit == C2</code>.", he: "הטבלה: כל חץ עם התנאי שלו, בלוגיקה. GOT1 → GOT2 כש-digit הוא 0001 (ביט 0 דולק, השאר כבויים), enter הוא 1 ו-reset הוא 0: זה <code>digit == C2</code>." }
    ] }
  },
  init: function (C) {
    var $ = C.$, T = C.T;
    var NAMES = ["IDLE", "GOT1", "GOT2", "OPEN"], CODE = [3, 1, 4];
    var state = 0, digit = 0, last = "";

    /* chapter 1: the lock as a clickable state machine */
    var X = [85, 255, 425, 595], Y = 80;
    function drawFsm() {
      var s = "<defs><marker id='arw' viewBox='0 0 10 10' refX='9' refY='5' markerWidth='7' markerHeight='7' orient='auto'><path d='M0 0L10 5L0 10z' fill='var(--muted)'/></marker></defs>";
      for (var i = 0; i < 3; i++) {
        s += "<path class='ar' d='M" + (X[i] + 42) + " " + (Y - 8) + "L" + (X[i + 1] - 44) + " " + (Y - 8) + "'/>";
        s += "<text x='" + ((X[i] + X[i + 1]) / 2 - 18) + "' y='" + (Y - 16) + "'>" + T("digit ", "ספרה ") + CODE[i] + "</text>";
      }
      for (var j = 1; j < 3; j++)
        s += "<path class='ar' d='M" + X[j] + " " + (Y + 42) + "Q" + ((X[0] + X[j]) / 2) + " " + (Y + 70 + 18 * j) + " " + (X[0] + 8) + " " + (Y + 44) + "'/>";
      s += "<text x='" + (X[1] - 20) + "' y='" + (Y + 104) + "' style='fill:var(--muted)'>" + T("wrong digit: back to IDLE", "ספרה שגויה: חזרה ל-IDLE") + "</text>";
      s += "<path class='ar' d='M" + (X[3] + 20) + " " + (Y - 38) + "C" + (X[3] + 70) + " " + (Y - 90) + " " + (X[3] + 90) + " " + (Y - 10) + " " + (X[3] + 42) + " " + (Y - 4) + "'/>";
      for (var k = 0; k < 4; k++) {
        s += "<circle class='st" + (k === state ? " cur" : "") + "' cx='" + X[k] + "' cy='" + Y + "' r='40'/>";
        s += "<text x='" + (X[k] - 20) + "' y='" + (Y + 5) + "'>" + NAMES[k] + "</text>";
      }
      $("#fsm").innerHTML = s;
      C.$$("#digits button").forEach(function (b, n) { b.setAttribute("aria-pressed", String(n === digit)); });
      $("#fsm-txt").innerHTML = (state === 3 ? "🔓 " + T("<b>Open!</b> Only KEY0 locks it again.", "<b>פתוח!</b> רק KEY0 נועל אותו שוב.") : "🔒 " + T("State: <b>" + NAMES[state] + "</b>", "מצב: <b>" + NAMES[state] + "</b>")) + (last ? " · " + last : "");
    }
    for (var n = 0; n < 10; n++) (function (n) {
      var b = document.createElement("button"); b.type = "button"; b.className = "btn ghost digit-btn"; b.textContent = n;
      b.addEventListener("click", function () { digit = n; drawFsm(); }); $("#digits").appendChild(b);
    })(n);
    $("#enter-btn").addEventListener("click", function () {
      var was = state;
      if (state < 3) state = (digit === CODE[state]) ? state + 1 : 0;
      last = T(NAMES[was] + " + digit " + digit + " → " + NAMES[state], NAMES[was] + " + ספרה " + digit + " ← " + NAMES[state]);
      if (state === 3) { C.state.won.open = 1; C.save(); }
      drawFsm();
    });
    $("#reset-btn").addEventListener("click", function () { state = 0; last = ""; drawFsm(); });

    /* chapter 4: the drawn Signal Tap view */
    function drawWave() {
      var N = 20, x0 = 110, w = 29, s = "", rows = ["clk", "KEY[1]", "SW", "state", "state.GOT1"], key = 4;
      rows.forEach(function (r, i) { s += "<text x='4' y='" + (28 + 36 * i) + "' style='font:13px Consolas;fill:var(--ink)'>" + r + "</text>"; });
      var clk = "M" + x0 + " 30", kp = "M" + x0 + " 50", g = "M" + x0 + " 174";
      var st = 0, states = [];
      for (var c = 0; c < N; c++) {
        states.push(st);
        if (c >= key) st = (st === 0) ? 1 : 0;   // IDLE with digit 3 -> GOT1; GOT1 with digit 3 -> IDLE
      }
      for (var c2 = 0; c2 < N; c2++) {
        var xa = x0 + c2 * w;
        clk += "V12H" + (xa + w / 2) + "V30H" + (xa + w);
        kp += (c2 < key ? "V50H" : "V66H") + (xa + w);
        g += (states[c2] === 1 ? "V156H" : "V174H") + (xa + w);
        s += "<path d='M" + xa + " 118l4 -10h" + (w - 8) + "l4 10l-4 10h-" + (w - 8) + "z' fill='" + (states[c2] ? "var(--warm-soft)" : "var(--accent-soft)") + "' stroke='var(--ink)' stroke-width='1'/>";
        s += "<text x='" + (xa + 3) + "' y='" + 122 + "' style='font:9px Consolas;fill:var(--ink)'>" + (states[c2] ? "GOT1" : "IDLE") + "</text>";
      }
      s += "<path d='" + clk + "' fill='none' stroke='var(--muted)' stroke-width='1.5'/>";
      s += "<path d='" + kp + "' fill='none' stroke='var(--accent)' stroke-width='2.5'/>";
      s += "<path d='" + g + "' fill='none' stroke='var(--warm)' stroke-width='2.5'/>";
      s += "<text x='" + x0 + "' y='94' style='font:13px Consolas;fill:var(--ink)'>3</text><path d='M" + x0 + " 82H" + (x0 + N * w) + "M" + x0 + " 98H" + (x0 + N * w) + "' stroke='var(--muted)'/>";
      var tx = x0 + key * w;
      s += "<line x1='" + tx + "' y1='4' x2='" + tx + "' y2='186' stroke='var(--bad)' stroke-dasharray='4 3'/><text x='" + (tx + 4) + "' y='186' style='font:11px Consolas;fill:var(--bad)'>" + T("trigger: KEY1 pressed", "טריגר: KEY1 נלחץ") + "</text>";
      $("#wave").innerHTML = s;
    }

    /* chapter 4: how many steps one press makes */
    function drawHold() {
      var ms = +$("#hold-r").value, clocks = ms * 50000;
      $("#hold-o").innerHTML = T("held " + ms + " ms = " + clocks.toLocaleString("en-US") + " clocks = " + clocks.toLocaleString("en-US") + " steps of the machine",
                                 "מוחזק " + ms + " אלפיות שנייה = " + clocks.toLocaleString("en-US") + " שעונים = " + clocks.toLocaleString("en-US") + " צעדים של המכונה");
    }
    $("#hold-r").addEventListener("input", drawHold);

    C.onLang(function () { drawFsm(); drawWave(); drawHold(); });
  }
};
