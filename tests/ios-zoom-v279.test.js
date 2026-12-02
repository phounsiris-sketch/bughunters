// v279: iPhone zoom fix
var assert = require("assert");
var fs = require("fs");
var css = fs.readFileSync("css/styles.css", "utf8");
var app = fs.readFileSync("js/app.js", "utf8");
var ls = fs.readFileSync("js/livescore.js", "utf8");
var html = fs.readFileSync("index.html", "utf8");
var m = css.match(/@media \(pointer: coarse\) \{[^@]*?font-size: 16px;[^@]*?\}\s*\}/);
assert.ok(m, "coarse-pointer 16px block");
["input", "select", "textarea", ".form-input", ".form-select", ".vis-select", ".filter-bar .form-select", ".ma-sel .form-select"].forEach(function (s) { assert.ok(m[0].indexOf(s) >= 0, "16px covers " + s); });
assert.ok(/html \{[^}]*touch-action: manipulation/.test(css), "touch-action on html");
assert.ok(/html \{[^}]*text-size-adjust: 100%/.test(css), "text-size-adjust");
assert.ok(/pointer: coarse[^;]*;[\s\S]{0,200}"#modalBody button"/.test(app), "openModal skips fields on touch");
assert.ok(ls.indexOf('if (q && !(typeof matchMedia === "function" && matchMedia("(pointer: coarse)").matches)) q.focus()') >= 0, "lsAddQ focus guarded");
var vp = html.match(/<meta name="viewport"[^>]*>/)[0];
assert.ok(!/maximum-scale|user-scalable/.test(vp), "viewport allows pinch-zoom");
console.log("ios zoom v279 OK");
