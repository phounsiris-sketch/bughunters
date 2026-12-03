/* Run: node tests/date-tile-v288.test.js — v288 calendar page date tile: month + year strip, day, weekday, aria-label; CSS min-width + theme accent. */
var fs = require("fs"), vm = require("vm"), assert = require("assert");
var lang = "en";
var ctx = { console: console, Date: Date, isNaN: isNaN, t: function (k) { return k; }, icon: function () { return ""; }, escapeHtml: String };
ctx.window = ctx; vm.createContext(ctx);
var run = function (c) { return vm.runInContext(c, ctx); };
vm.runInContext(fs.readFileSync("js/ui.js", "utf8"), ctx, { filename: "js/ui.js" });
var M = { en: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"], la: ["ມັງກອນ", "ກຸມພາ", "ມີນາ", "ເມສາ", "ພຶດສະພາ", "ມິຖຸນາ", "ກໍລະກົດ", "ສິງຫາ", "ກັນຍາ", "ຕຸລາ", "ພະຈິກ", "ທັນວາ"] };
ctx.monthShort = function (m) { return lang === "la" ? M.la[m] : M.en[m].slice(0, 3); };
ctx.weekdayShort = function (d) { return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][d]; };
ctx.fmtDate = function (iso) { var d = new Date(iso + "T00:00:00"); return d.getDate() + " " + ctx.monthShort(d.getMonth()) + " " + d.getFullYear(); };

var h = run('dateBlockHtml("2026-12-17")');
assert.ok(/class="date-block cal-page"/.test(h), "date-block keeps its class");
assert.ok(/<i class="cal-mon">Dec 2026<\/i><b>17<\/b><span>Thu<\/span>/.test(h), "strip, day, weekday in order: " + h);
assert.ok(/role="img" aria-label="Thu 17 Dec 2026"/.test(h), "full date aria-label");
lang = "la";
assert.ok(/<i class="cal-mon">ທັນວາ 2026<\/i>/.test(run('dateBlockHtml("2026-12-17")')), "Lao: full month name + year");
assert.strictEqual(run('dateBlockHtml("junk")'), "", "bad date gives nothing");
assert.ok(/class="home-next-date cal-page"/.test(run('calPageHtml("2026-01-05", "home-next-date")')), "home card class");
assert.ok(/<i class="cal-mon">Jan 2027<\/i>/.test((lang = "en", run('calPageHtml("2027-01-05", "date-block")'))), "year always shown");

var home = fs.readFileSync("js/home.js", "utf8"), css = fs.readFileSync("css/styles.css", "utf8");
assert.ok(/calPageHtml\(g\.date, "home-next-date"\)/.test(home), "Home next game uses the calendar page");
assert.ok(/\.date-block \{[^}]*min-width: 48px[^}]*overflow: hidden/.test(css) && !/\.date-block \{[^}]*[^-]width: 48px/.test(css), "date-block: min-width, overflow hidden");
assert.ok(/\.home-next-date \{ min-width: 56px/.test(css) && /\.home-next-date \{ min-width: 48px/.test(css), "home date: min-width 56 / 48 mobile");
assert.ok(/\.cal-page \.cal-mon \{[^}]*white-space: nowrap[^}]*var\(--primary\)[^}]*#fff/.test(css), "strip uses the theme primary, white text, nowrap");
var ver = fs.readFileSync("js/app.js", "utf8").match(/APP_VERSION = "(v\d+)"/)[1], sw = fs.readFileSync("sw.js", "utf8").match(/godsmash-(v\d+)/)[1];
assert.strictEqual(ver, sw, "APP_VERSION and CACHE_NAME in step");
console.log("date-tile-v288: all passed");
