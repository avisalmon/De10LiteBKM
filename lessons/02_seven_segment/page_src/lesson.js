window.LESSON = {
  id: 2,
  IMG: {
    proj: { src: "media/quartus_project.png", w: 1400, h: 1000, alt: "Quartus with the project seg open" },
    done: { src: "media/quartus_compiled.png", w: 1400, h: 1000, alt: "Quartus after a successful compile" },
    edit: { src: "media/quartus_editor.png", w: 1400, h: 1000, alt: "hex7seg.sv open in Quartus's editor, the hierarchy open" },
    pgm: { src: "media/quartus_programmer.png", w: 1200, h: 620, alt: "The Programmer with seg.sof" },
    pgmd: { src: "media/quartus_programmed.png", w: 1200, h: 620, alt: "The Programmer: 100% (Successful)" }
  },
  TOURS: {
    burn: { title: ["Compile and program", "קימפול וצריבה"], steps: [
      { img: "proj", r: [550, 62, 28, 26], en: "Start Compilation: the blue ▶, or Ctrl+L.", he: "Start Compilation: ה-▶ הכחול, או Ctrl+L." },
      { img: "done", r: [8, 568, 288, 128], en: "Green ✓ for every step.", he: "✓ ירוק לכל שלב." },
      { img: "done", r: [560, 330, 566, 64], en: "This time: <b>8 logic elements</b> (the decoder's gates) and <b>68 pins</b>: switches, LEDs and six digits of 8 segments.", he: "הפעם: <b>8 אלמנטים לוגיים</b> (השערים של המפענח) ו-<b>68 רגליים</b>: מתגים, נורות ושש ספרות של 8 מקטעים." },
      { img: "done", r: [34, 882, 1340, 24], en: "<b>Full Compilation was successful</b>. Many warnings: fine.", he: "<b>Full Compilation was successful</b>. הרבה אזהרות: בסדר." },
      { img: "done", r: [64, 750, 230, 26], en: "Double-click <b>Program Device</b>.", he: "לחיצה כפולה על <b>Program Device</b>." },
      { img: "pgm", r: [18, 159, 102, 28], en: "USB-Blaster is there, seg.sof is ticked: press <b>Start</b>.", he: "ה-USB-Blaster שם, seg.sof מסומן: לחצו <b>Start</b>." },
      { img: "pgmd", r: [999, 71, 184, 34], en: "<b>100% (Successful)</b>. Now look at HEX0, the rightmost digit.", he: "<b>100% (Successful)</b>. עכשיו הסתכלו על HEX0, הספרה הימנית." } ] },
    fix: { title: ["Fix the row", "מתקנים את השורה"], steps: [
      { img: "edit", r: [10, 175, 20, 20], en: "In the Project Navigator, click the little arrow next to <b>seg_top</b>: the copy inside it appears.", he: "ב-Project Navigator, לחצו על החץ הקטן ליד <b>seg_top</b>: העותק שבתוכו מופיע." },
      { img: "edit", r: [48, 198, 246, 20], en: "<b>hex7seg:digit0</b>: the part hex7seg, copy digit0. Double-click it: <b>hex7seg.sv</b> opens.", he: "<b>hex7seg:digit0</b>: הרכיב hex7seg, העותק digit0. לחיצה כפולה: <b>hex7seg.sv</b> נפתח." },
      { img: "edit", r: [420, 404, 200, 222], en: "The table, one row per value, 0 at the top and F at the bottom. Find the row of the digit you saw wrong.", he: "הטבלה, שורה לכל ערך, 0 למעלה ו-F למטה. מצאו את השורה של הספרה שראיתם שגויה." },
      { img: "edit", r: [530, 402, 72, 14], en: "The bits go <b>g f e d c b a</b>, left to right. Which segment was missing on the board? Which bit is that?", he: "הביטים הולכים <b>g f e d c b a</b>, משמאל לימין. איזה מקטע חסר על הלוח? איזה ביט זה?" },
      { img: "edit", r: [550, 62, 28, 26], en: "Fix the bit, save (<b>Ctrl+S</b>), compile.", he: "תקנו את הביט, שמרו (<b>Ctrl+S</b>), קמפלו." },
      { img: "pgm", r: [18, 159, 102, 28], en: "Program again and look at that digit on the board. Then check all 16 once more.", he: "צרבו שוב והסתכלו על הספרה הזאת על הלוח. ואז בדקו שוב את כל ה-16." } ] }
  },
  init: function (C) {
    var $ = C.$, T = C.T, HEXON = C.HEXON;
    var NAMES = "0123456789AbCdEF";
    /* chapter 1: draw a digit */
    var big = $("#big-seg"); big.innerHTML = C.segSvg("seg-big");
    var svg = $("svg", big), on = [0, 0, 0, 0, 0, 0, 0];
    "abcdefg".split("").forEach(function (s, i) {
      var p = $("[data-s=" + s + "]", svg);
      p.setAttribute("tabindex", "0"); p.setAttribute("role", "button"); p.setAttribute("aria-label", "segment " + s);
      function flip() { on[i] ^= 1; draw(); }
      p.addEventListener("click", flip);
      p.addEventListener("keydown", function (e) { if (e.key === "Enter" || e.key === " ") { e.preventDefault(); flip(); } });
    });
    svg.insertAdjacentHTML("beforeend", "<text x='21' y='3.5' style='font-size:6px'>a</text><text x='40' y='22' style='font-size:6px'>b</text>" +
      "<text x='40' y='60' style='font-size:6px'>c</text><text x='21' y='79.5' style='font-size:6px'>d</text><text x='1' y='60' style='font-size:6px'>e</text>" +
      "<text x='1' y='22' style='font-size:6px'>f</text><text x='21' y='42' style='font-size:6px'>g</text>");
    var CH = [["3", 3], ["7", 7], ["A", 10]];
    function draw() {
      C.paintSeg(svg, on);
      var bits = on.slice().reverse();
      $("#seg-bits").innerHTML = bits.map(function (b) { return "<b class='" + (b ? "one" : "") + "'>" + b + "</b>"; }).join("");
      var k = -1; HEXON.forEach(function (h, j) { if (h.join("") === on.join("")) k = j; });
      $("#seg-name").textContent = k >= 0 ? T("That's a " + NAMES[k], "זה " + NAMES[k]) : T("Not a hex digit (yet)", "עדיין לא ספרת hex");
      CH.forEach(function (c) { if (k === c[1]) { C.state.won["d" + c[0]] = 1; C.save(); } });
      $("#seg-ch").innerHTML = "<span class='challenge'>" + T("Challenges:", "אתגרים:") + "</span>" + CH.map(function (c) {
        var w = C.state.won["d" + c[0]]; return "<span class='challenge" + (w ? " won" : "") + "'>" + (w ? "✓ " : "") + T("draw ", "ציירו ") + c[0] + "</span>"; }).join("");
    }
    /* chapter 2: active low */
    var pin = 1;
    function drawAl() {
      $("#al-seg").classList.toggle("on", pin === 0);
      $("#al-btn").textContent = T("Pin = " + pin + " (click to change)", "רגל = " + pin + " (לחצו לשנות)");
      $("#al-cur").textContent = pin === 0 ? T("current flows ↓", "זרם זורם ↓") : "";
      $("#al-txt").textContent = pin === 0 ? T("Pin at 0: current flows from 3.3 V through the segment into the pin. It lights.", "רגל ב-0: זרם זורם מ-3.3 וולט דרך המקטע לתוך הרגל. הוא נדלק.")
                                          : T("Pin at 1 (3.3 V): both ends at the same voltage, no current. Dark.", "רגל ב-1 (3.3 וולט): שני הקצוות באותו מתח, אין זרם. כבוי.");
    }
    $("#al-btn").addEventListener("click", function () { pin ^= 1; drawAl(); });
    /* chapter 5: the specification card */
    var spec = $("#spec");
    for (var v = 0; v < 16; v++) {
      var d = document.createElement("div"); d.style.textAlign = "center";
      d.innerHTML = "<div style='background:#0d1a12;border-radius:8px;padding:6px'>" + C.segSvg("hex") + "</div><div style='font:700 15px Consolas,monospace'>" + NAMES[v] +
        "</div><div class='muted' style='font:12px Consolas,monospace'>" + ("000" + v.toString(2)).slice(-4) + "</div>";
      spec.appendChild(d); C.paintSeg($("svg", d), HEXON[v]); $("svg", d).style.width = "100%";
    }
    /* chapter 8: the target board */
    C.virtualBoard($("#vb2"), { hex: 2, sws: [0, 1, 2, 3, 4, 5, 6, 7], logic: function (sw) {
      var v0 = sw[0] + 2 * sw[1] + 4 * sw[2] + 8 * sw[3], v1 = sw[4] + 2 * sw[5] + 4 * sw[6] + 8 * sw[7];
      return { ledr: [sw[0], sw[1], sw[2], sw[3], 0, 0, 0, 0, 0, 0], hex: [HEXON[v0], HEXON[v1]] };
    } });
    C.onLang(function () { draw(); drawAl(); });
  }
};
