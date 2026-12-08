// Evaluates the web icon files (js/icons.js, icons-sets.js, icons-solar-bold.js) in a sandbox with a fake document and
// prints one JSON with every pack: node tool/extract_icons.js icons.js icons-sets.js icons-solar-bold.js
const fs = require('fs'), vm = require('vm');
const made = {};
const doc = {
  body: { insertBefore(el) { made[el.id] = el.innerHTML; }, setAttribute() {} },
  getElementById() { return null; },
  createElement() { return { style: {}, setAttribute() {}, set id(v) { this._id = v; }, get id() { return this._id; } }; },
  querySelector() { return null; }, querySelectorAll() { return []; },
};
const ctx = { document: doc, localStorage: { getItem() { return null; }, setItem() {}, removeItem() {} }, console };
vm.createContext(ctx);
const code = process.argv.slice(2).map((f) => fs.readFileSync(f, 'utf8')).join('\n;\n') + `
;this.__x = { SOLAR, SOLAR_BOLD, ICON_SETS, ICON_BOX, ICON_PLAIN, ICON_FIXED, PLATE_GLYPH, CLAY_ART, CLAY_COLORS, STK_COLORS, STICKER_ART, ART_3D, ART_3D_VAR, ICON_3D_MAP, MENU_3D, CLASSIC_TILE, ICON_LOOKS, G3D_DEFS, G3D_VAR_DEFS, G3A_DEFS, NAV_FIT, MENU_NAME, COST_ICON };
try { _clayDefs(); _stickerDefs(); _g3dDefs(); } catch (e) { this.__err = String(e); }`;
vm.runInContext(code, ctx);
if (ctx.__err) console.error('defs error', ctx.__err);
const x = ctx.__x; x.defs = made; x.ICON_SETS = { fill: x.ICON_SETS.fill };
process.stdout.write(JSON.stringify(x));
