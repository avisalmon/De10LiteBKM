window.LESSON = {
  id: 3,
  IMG: {
    proj: { src: "media/quartus_project.png", w: 1400, h: 1000, alt: "Quartus with the project count open" },
    done: { src: "media/quartus_compiled.png", w: 1400, h: 1000, alt: "Quartus after a successful compile" },
    edit: { src: "media/quartus_editor.png", w: 1400, h: 1000, alt: "counter.sv open in Quartus's editor, the hierarchy open" },
    pgm: { src: "media/quartus_programmer.png", w: 1200, h: 705, alt: "The Programmer with count.sof" }
  },
  TOURS: {
    burn: { title: ["Compile and program", "קימפול וצריבה"], steps: [
      { img: "proj", r: [550, 62, 28, 26], en: "Start Compilation (the blue ▶, or Ctrl+L).", he: "Start Compilation (ה-▶ הכחול, או Ctrl+L)." },
      { img: "done", r: [560, 330, 566, 44], en: "<b>48 logic elements</b> and <b>30 registers</b>: most of them (26) count clocks for the tick: the 26-bit counter of chapter 3.", he: "<b>48 אלמנטים לוגיים</b> ו-<b>30 רגיסטרים</b>: רובם (26) סופרים שעונים בשביל התקתוק: המונה בן 26 הביטים מפרק 3." },
      { img: "done", r: [318, 398, 184, 22], en: "TimeQuest is <b>red</b>: only a warning that the switch and LED pins have no timing rules (they don't need any). The clock itself meets timing.", he: "TimeQuest <b>אדום</b>: רק אזהרה שלרגלי המתגים והנורות אין כללי תזמון (הם לא צריכים). השעון עצמו עומד בתזמון." },
      { img: "done", r: [34, 882, 1340, 24], en: "<b>Full Compilation was successful</b>.", he: "<b>Full Compilation was successful</b>." },
      { img: "done", r: [64, 750, 230, 26], en: "Double-click <b>Program Device</b>.", he: "לחיצה כפולה על <b>Program Device</b>." },
      { img: "pgm", r: [18, 185, 102, 28], en: "count.sof is ticked, the USB-Blaster is there: <b>Start</b>. Then look at LEDR0 and HEX0.", he: "count.sof מסומן, ה-USB-Blaster שם: <b>Start</b>. ואז הסתכלו על LEDR0 ועל HEX0." } ] },
    task1: { title: ["Find TODO 1", "מוצאים את TODO 1"], steps: [
      { img: "edit", r: [10, 175, 20, 20], en: "Open the hierarchy: the arrow next to <b>count_top</b>. The three copies appear.", he: "פתחו את ההיררכיה: החץ ליד <b>count_top</b>. שלושת העותקים מופיעים." },
      { img: "edit", r: [48, 221, 246, 20], en: "Double-click <b>counter:ones_counter</b>: counter.sv opens.", he: "לחיצה כפולה על <b>counter:ones_counter</b>: counter.sv נפתח." },
      { img: "edit", r: [352, 324, 300, 84], en: "The register: at every edge, if reset go to 0, else if en (the tick) take one step.", he: "הרגיסטר: בכל עלייה, אם reset הולכים ל-0, אחרת אם en (התקתוק) עושים צעד." },
      { img: "edit", r: [355, 376, 650, 16], en: "<b>TODO 1</b>: this line always adds 1. Change it: 0 when value is MAX, else value + 1.", he: "<b>TODO 1</b>: השורה הזאת תמיד מוסיפה 1. שנו אותה: 0 כש-value הוא MAX, אחרת value + 1." },
      { img: "edit", r: [355, 415, 760, 16], en: "TODO 2 is for task 2; leave it for now.", he: "TODO 2 שייך למשימה 2; השאירו אותו בינתיים." },
      { img: "edit", r: [550, 62, 28, 26], en: "Save (<b>Ctrl+S</b>), compile, program. Does it go 8, 9, 0?", he: "שמרו (<b>Ctrl+S</b>), קמפלו, צרבו. זה הולך 8, 9, 0?" } ] }
  },
  init: function (C) {
    var $ = C.$, T = C.T, HEXON = C.HEXON;

    /* chapter 1: a slow clock */
    var svg = $("#clk-svg"), edges = 0, phase = 0, hist = [];
    function drawClk() {
      var d = "M0 70", x = 0, w = 40;
      for (var i = 0; i < 16; i++) { var hi = hist[i]; d += "H" + x + "V" + (hi ? 20 : 70); x += w; d += "H" + x; }
      var marks = "";
      for (var j = 1; j < 16; j++) if (hist[j] && !hist[j - 1]) marks += "<path d='M" + (j * 40) + " 46l-6 8h12z' fill='var(--warm)'/>";
      svg.innerHTML = "<path d='" + d + "' fill='none' stroke='var(--accent)' stroke-width='3'/>" + marks +
        "<text x='4' y='14' style='font:12px Consolas;fill:var(--muted)'>MAX10_CLK1_50</text>";
      $("#clk-n").textContent = edges;
      $("#clk-txt").textContent = T("Slowed down 50 million times: here one beat is 1 second. On the board, 50,000,000 beats fit in that second.",
                                    "מואט פי 50 מיליון: כאן פעימה אחת היא שנייה. על הלוח, 50,000,000 פעימות נכנסות בשנייה הזאת.");
    }
    for (var i = 0; i < 16; i++) hist.push(i % 2);
    setInterval(function () { phase ^= 1; hist.shift(); hist.push(phase); if (phase) edges++; drawClk(); }, 500);

    /* chapter 2: a flip-flop */
    var d = 0, q = 0, ffmsg = "";
    function drawFF() {
      $("#ff-d").textContent = T("D = " + d + " (click to change)", "D = " + d + " (לחצו לשנות)");
      $("#ff-dv").textContent = d; $("#ff-qv").textContent = q;
      $("#ff-txt").textContent = ffmsg || T("Change D a few times: Q does not move. Then press the clock edge.", "שנו את D כמה פעמים: Q לא זז. ואז לחצו על עליית השעון.");
    }
    $("#ff-d").addEventListener("click", function () { d ^= 1; ffmsg = d === q ? "" : T("D changed, Q still holds " + q + ". It waits for the edge.", "D השתנה, Q עדיין מחזיק " + q + ". הוא מחכה לעלייה."); drawFF(); });
    $("#ff-clk").addEventListener("click", function () { var old = q; q = d; ffmsg = old === q ? T("Edge: Q copied D, the same value. Held.", "עלייה: Q העתיק את D, אותו ערך. מוחזק.") : T("Edge! Q copied D and is now " + q + ".", "עלייה! Q העתיק את D ועכשיו הוא " + q + "."); drawFF(); });

    /* chapter 3: bits to count a second */
    function drawBits() {
      var n = +$("#bits-r").value, max = Math.pow(2, n) - 1;
      $("#bits-o").textContent = n + " bits → 0 .. " + max.toLocaleString("en-US");
      var ok = max >= 49999999;
      $("#bits-txt").innerHTML = ok ? (n === 26 ? T("✓ <b>26 bits</b> is the smallest that reaches 49,999,999. That is what tick_gen uses ($clog2).", "✓ <b>26 ביט</b> הוא הקטן ביותר שמגיע ל-49,999,999. בזה tick_gen משתמש ($clog2).")
                                                 : T("Enough, but more than needed. Can you go lower?", "מספיק, אבל יותר מהנדרש. אפשר פחות?"))
                                    : T("Too few: it would wrap around after " + (max / 5e7 * 1000).toFixed(max < 5e4 ? 4 : 1) + " ms.", "מעט מדי: הוא היה חוזר להתחלה אחרי " + (max / 5e7 * 1000).toFixed(max < 5e4 ? 4 : 1) + " אלפיות שנייה.");
      if (n === 26) { C.state.won.bits = 1; C.save(); }
    }
    $("#bits-r").addEventListener("input", drawBits);

    /* chapter 4: clickable blocks */
    var INFO = {
      tick: ["<b>tick_gen</b> (tick_gen.sv, complete): counts clocks 0 .. TICKS-1 and makes <code>tick</code> 1 for one clock each time it starts again. With TICKS = 50,000,000: one tick a second.",
             "<b>tick_gen</b> (tick_gen.sv, גמור): סופר שעונים 0 .. TICKS-1 ומעלה את <code>tick</code> ל-1 לשעון אחד בכל פעם שהוא מתחיל מחדש. עם TICKS = 50,000,000: תקתוק אחד בשנייה."],
      counter: ["<b>counter</b> (counter.sv, half done: your tasks): counts one step each time <code>en</code> is 1, 0 .. MAX, and says so on <code>carry</code> when it goes around.",
                "<b>counter</b> (counter.sv, גמור בחצי: המשימות שלכם): סופר צעד אחד בכל פעם ש-<code>en</code> הוא 1, 0 .. MAX, ומודיע ב-<code>carry</code> כשהוא חוזר להתחלה."],
      hex: ["<b>hex7seg</b> (hex7seg.sv): your decoder from lesson 2, bug fixed. Reused as it is: that is the point of blocks.",
            "<b>hex7seg</b> (hex7seg.sv): המפענח שלכם משיעור 2, עם הבאג מתוקן. משתמשים בו כמו שהוא: זה הרעיון של בלוקים."]
    };
    var sel = "tick";
    function drawBlk() {
      C.$$(".blk", $("#blk-svg")).forEach(function (b) { b.classList.toggle("sel", b.getAttribute("data-b") === sel); });
      $("#blk-info").innerHTML = T(INFO[sel][0], INFO[sel][1]);
    }
    C.$$(".blk", $("#blk-svg")).forEach(function (b) { b.addEventListener("click", function () { sel = b.getAttribute("data-b"); drawBlk(); }); });

    /* chapters 5 and 8: virtual boards that run in time */
    function runner(root, btn, hexN, wrap) {
      var n = 0, blink = 0, fast = false, held = false, b;
      b = C.virtualBoard(root, { hex: hexN, keys: true, sws: [], logic: function (sw, key) {
        held = !key[0];
        var ones = wrap ? n % 10 : n % 16, tens = Math.floor(n / 10) % 6;
        return { ledr: [blink, 0, 0, 0, 0, 0, 0, 0, 0, 0], hex: hexN === 2 ? [HEXON[ones], HEXON[tens]] : [HEXON[ones]] };
      } });
      function label() { btn.textContent = fast ? T("Speed: 10× (click for real time)", "מהירות: פי 10 (לחצו לזמן אמת)") : T("Speed: real time (click for 10×)", "מהירות: זמן אמת (לחצו לפי 10)"); }
      btn.addEventListener("click", function () { fast = !fast; label(); });
      var t = 0;
      setInterval(function () {
        t++;
        if (held) { n = 0; blink = 0; b.paint(); return; }
        if (fast || t % 10 === 0) { n = wrap ? (n + 1) % 60 : (n + 1) % 16; blink ^= 1; b.paint(); }
      }, 100);
      C.onLang(label);
    }
    runner($("#vb1"), $("#vb1-fast"), 1, false);
    runner($("#vb2"), $("#vb2-fast"), 2, true);

    C.onLang(function () { drawClk(); drawFF(); drawBits(); drawBlk(); });
  }
};
