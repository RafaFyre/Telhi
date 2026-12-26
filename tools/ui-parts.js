// Draws the UI's machine parts (gears, bolts, rails, claws, pulley, chains, ropes, belts, billboards, bullet holes, scratches, burns), each in a grey and a black finish: SVGs shot with
// headless Chrome onto one transparent sheet and cut into PNGs by ffmpeg, like ability-icons.js. All at one scale.
// The style is cut metal, sharp and precise: hard facets and hairlines, never an outline round a shape.
// Usage: node tools/ui-parts.js   ->  assets/ui/<finish>/<part>.png, assets/ui/preview.html (all of them, moving),
//   and assets/ui/spritesheet.png (all of them, still) with each one's place on it in spritesheet.json
//
// To animate them in Roblox, where Rotation always turns a GuiObject about its centre:
// - Gears share one tooth size, so any two mesh when their centres are (teeth + teeth) * MODULE / 2 apart.
// - Claw digits and the pulley wheel are centred on their pivot. The offsets are in CLAW and PULLEY below.
// - Rails and racks tile sideways and chains, ropes, cables and belts tile downwards (ScaleType.Tile), with no seam.
// - billboard-texture tiles both ways; billboard-border-texture, framed top and bottom, sideways only.
const fs = require("fs"), os = require("os"), path = require("path");
const { execFileSync } = require("child_process");
const { pathToFileURL } = require("url");
const OUT = path.join(path.dirname(__dirname), "assets", "ui");
const BROWSER = "C:/Program Files/Google/Chrome/Application/chrome.exe";

const FINISHES = {
	grey: { hi: "#f2f5f7", light: "#bcc3c8", base: "#8d959b", dark: "#5b6268", deep: "#2d3135", cut: "#131517" },
	black: { hi: "#a3abb2", light: "#4d5359", base: "#2e3236", dark: "#1d2023", deep: "#111315", cut: "#050606" },
};
const MODULE = 24, GEARS = { "gear-small": 16, "gear-medium": 26, "gear-large": 40 };
const CLAW = { two: [84, 96], three: [74, 84], middle: [0, 104] }; // knuckles from the base's centre; left is mirrored
const RACK = { width: 377, teeth: 5, pitch: 26 }; // a gear rolls on a rack with its centre teeth * MODULE / 2 above this pitch line, from the top
const PULLEY = { cable: 150 }; // the cables hang this far either side of the axle

const TAU = 2 * Math.PI;
const n = (v) => +v.toFixed(2);
const p = (d, fill, more = "") => `<path d="${d}" fill="${fill}" ${more}/>`;
const poly = (points, fill) => p("M" + points.map((q) => q.map(n).join(",")).join("L") + "Z", fill);
const hair = (d, color, w = 2) => `<path d="${d}" fill="none" stroke="${color}" stroke-width="${w}"/>`;
const c = (x, y, r, fill) => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}"/>`;
const ring = (r, color, w = 2, more = "") => `<circle r="${r}" fill="none" stroke="${color}" stroke-width="${w}" ${more}/>`;
const ticks = (r, count, long, color, w = 2) => ring(r, color, long, `stroke-dasharray="${w} ${(TAU * r) / count - w}"`);
const r = (x, y, w, h, fill) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${fill}"/>`;
const at = (x, y, body, rot = 0) => `<g transform="translate(${x} ${y}) rotate(${rot})">${body}</g>`;
const mirror = (body) => `<g transform="scale(-1 1)">${body}</g>`;
const both = (body) => body + mirror(body);
const times = (count, f) => Array.from({ length: count }, (_, i) => f(i)).join("");
const around = (count, body, turn = 0) => times(count, (i) => at(0, 0, body, turn + (i * 360) / count));
const xy = (a, d) => [d * Math.cos(a), d * Math.sin(a)];
const polar = (a, d) => xy(a, d).map(n).join(",");
const hole = (d, x = 0, y = 0) => `M${x - d},${y}a${d},${d} 0 1 0 ${2 * d},0a${d},${d} 0 1 0 ${-2 * d},0Z`;
const HOLES = 'fill-rule="evenodd"';
// Openings from radius a to b between `count` spokes, which are wa wide at a and wb at b.
const windows = (count, a, b, wa, wb) => Array.from({ length: count }, (_, i) => {
	const from = (i * TAU) / count, to = ((i + 1) * TAU) / count, ia = wa / 2 / a, ib = wb / 2 / b;
	return `M${polar(from + ia, a)}L${polar(from + ib, b)}A${b},${b} 0 0 1 ${polar(to - ib, b)}L${polar(to - ia, a)}A${a},${a} 0 0 0 ${polar(from + ia, a)}Z`;
}).join("");
// The shaded half of each of those spokes.
const spokes = (P, count, a, b, wa, wb) => around(count, poly([[a - 1, 0], [b + 1, 0], [b + 1, wb / 2], [a - 1, wa / 2]], P.dark) + hair(`M${a},0L${b},0`, P.hi, 1.5));
// A half shape right of x = 0, and its mirror: the left side lit, the right in shade, meeting in a hard ridge.
const cut = (points, left, right) => mirror(poly([...points, [-0.5, points.at(-1)[1]], [-0.5, points[0][1]]], left)) + poly(points, right);
// A bar seen from the side, lit from above (or from the left, stood up).
const bar = (P, x, y, w, h) => r(x, y, w, h, P.base) + r(x, y + h * 0.55, w, h * 0.45, P.dark) + r(x, y, w, Math.max(2, h * 0.14), P.hi);
const post = (P, x, y, w, h) => r(x, y, w, h, P.base) + r(x + w * 0.55, y, w * 0.45, h, P.dark) + r(x, y, Math.max(2, w * 0.14), h, P.hi);
// The tone of a slope facing `angle`, with the light at the top left.
const lit = (P, angle) => { const away = Math.cos(angle + (3 * Math.PI) / 4); return away > 0.8 ? P.hi : away > 0.3 ? P.light : away > -0.3 ? P.base : away > -0.8 ? P.dark : P.deep; };
// A turned edge from radius b in to a: eight flats, brightest at the top left.
const bevel = (P, b, a, sides = 8, turn = 0) => times(sides, (i) => {
	const from = turn + (i * TAU) / sides, to = from + TAU / sides, tone = lit(P, (from + to) / 2);
	return sides === 6 ? poly([xy(from, b), xy(to, b), xy(to, a), xy(from, a)], tone) : p(`M${polar(from, b)}A${b},${b} 0 0 1 ${polar(to, b)}L${polar(to, a)}A${a},${a} 0 0 0 ${polar(from, a)}Z`, tone);
});
const hexagon = (d) => Array.from({ length: 6 }, (_, i) => xy((i * TAU) / 6, d));

// Small pieces reused on the big ones, centred on 0,0.
const pin = (P, s = 22) => c(0, 0, s, P.cut) + ring(s - 3, P.light, 2) + c(0, 0, s * 0.62, P.dark) + p(`M${-s * 0.62},0A${s * 0.62},${s * 0.62} 0 0 1 ${s * 0.62},0Z`, P.light) + c(0, 0, s * 0.2, P.cut);
const dot = (P, s = 6) => c(0, 0, s, P.cut) + c(0, 0, s * 0.55, P.hi);
const eye = (P) => p(hole(30) + hole(20), P.base, HOLES) + p("M0,-30A30,30 0 0 1 0,30L0,20A20,20 0 0 0 0,-20Z", P.dark) + ring(29, P.hi, 1.5);

// The same all the way round, so a spinning gear's light doesn't spin with it.
const gearRoot = (teeth) => (teeth / 2 - 1.15) * MODULE;
function gearBody(P, teeth, open) {
	const root = gearRoot(teeth), tip = (teeth / 2 + 0.9) * MODULE, step = TAU / teeth;
	const rim = "M" + Array.from({ length: teeth }, (_, i) => [[-0.33, root], [-0.09, tip], [0.09, tip], [0.33, root]].map(([a, d]) => polar((i + a) * step, d)).join("L")).join("L") + "Z";
	return p(rim + open, P.base, HOLES) + around(teeth, poly([[root - 6, 0], [tip, 0], xy(0.09 * step, tip), xy(0.33 * step, root)], P.dark) + hair(`M${root - 6},0L${tip},0`, P.hi, 1.5));
}
const gearHub = (P, hub) => c(0, 0, hub, P.dark) + ring(hub - 1, P.hi) + ring(hub * 0.8, P.cut, hub * 0.14) + ticks(hub * 0.8, 36, hub * 0.08, P.base)
	+ around(6, poly([[0, 0], xy(0, hub * 0.6), xy(TAU / 12, hub * 0.6 * Math.cos(TAU / 12))], P.light) + poly([[0, 0], xy(TAU / 12, hub * 0.6 * Math.cos(TAU / 12)), xy(TAU / 6, hub * 0.6)], P.base))
	+ c(0, 0, hub * 0.24, P.cut) + ring(hub * 0.24, P.hi, 1.5);
function gear(P, teeth) {
	const root = gearRoot(teeth);
	const [hub, inner, count, wa, wb] = { 16: [62, root - 34, 5, 26, 12], 26: [84, root - 42, 6, 38, 14], 40: [112, 262, 6, 58, 26] }[teeth];
	const large = teeth === 40, outer = [288, root - 46, 18, 16, 9];
	const open = windows(count, hub, inner, wa, wb) + (large ? windows(outer[2], outer[0], outer[1], outer[3], outer[4]) : "");
	const band = large ? outer[1] : inner;
	return gearBody(P, teeth, open)
		+ ring((root + band) / 2 - 2, P.deep, root - band - 14) + ring(root - 4, P.hi) + ring(band + 3, P.light) + ticks(root - 15, teeth * 4, 10, P.light, 1.5) + ticks(root - 18, teeth, 16, P.hi, 2.5)
		+ spokes(P, count, hub, inner, wa, wb) + (large ? spokes(P, ...[outer[2], ...outer.slice(0, 2), ...outer.slice(3)]) + ring(275, P.dark, 18) + ring(286, P.hi) + ring(264, P.hi) + ticks(275, 72, 8, P.light) : "")
		+ gearHub(P, hub);
}
// The same teeth on a thick rim: two bevelled bands meeting in a ridge, bolted together in segments.
function heavyGear(P, teeth) {
	const root = gearRoot(teeth), [hub, inner, count, wa, wb, plates, bolt] = { 16: [48, 94, 5, 26, 20, 8, 5], 26: [74, 178, 6, 44, 28, 13, 7], 40: [112, 306, 6, 74, 42, 20, 9] }[teeth];
	const outer = root - 22, ridge = inner + (outer - inner) * 0.42, bolts = (ridge + outer) / 2, half = 180 / plates;
	return gearBody(P, teeth, windows(count, hub, inner, wa, wb)) + ring(root - 4, P.hi) + ring(root - 13, P.deep, 14) + ticks(root - 11, teeth * 4, 10, P.light, 1.5) + ticks(root - 13, teeth, 14, P.hi, 2.5)
		+ ring((ridge + outer) / 2, P.light, outer - ridge) + ring((inner + ridge) / 2, P.dark, ridge - inner) + ring(ridge, P.hi) + ring(outer, P.hi, 1.5) + ring(inner + 1, P.hi) + ring(inner + 7, P.deep, 3)
		+ around(plates, hair(`M${inner + 9},0L${outer},0`, P.cut, 2.5) + at(0, 0, at(n(bolts), 0, dot(P, bolt)), half))
		+ spokes(P, count, hub, inner, wa, wb) + gearHub(P, hub);
}

// A threaded shank down from y0 to y1, `w` half wide, then to a needle point at tipY when given.
function shank(P, w, y0, y1, tipY) {
	const half = (y) => (tipY && y > y1 ? (w * (tipY - y)) / (tipY - y1) : w);
	const strip = (a, b, tone) => poly([[a * w, y0], [b * w, y0], [b * w, y1], ...(tipY ? [[0, tipY]] : [[b * w * 0.86, y1 + 8], [a * w * 0.86, y1 + 8]]), [a * w, y1]], tone);
	let threads = "";
	for (let y = y0 + 34; y < (tipY || y1) - 14; y += 13) {
		const b = half(y), o = b + 9;
		threads += poly([[-o, y + 4], [-b, y - 1], [b, y - 9], [o, y - 4]], P.light) + poly([[-o, y + 4], [o, y - 4], [b, y + 1], [-b, y + 9]], P.deep) + hair(`M${n(-o)},${n(y + 4)}L0,${n(y)}`, P.hi, 1.5);
	}
	return strip(-1, -0.55, P.light) + strip(-0.55, 0.25, P.base) + strip(0.25, 1, P.dark) + threads;
}
const threadHole = (P, d) => ring(d, P.cut, 7) + ring(d + 5, P.hi, 1.5);
const face = (P, d) => c(0, 0, d, P.base) + p(`M${polar(-Math.PI / 4, d)}A${d},${d} 0 0 1 ${polar((3 * Math.PI) / 4, d)}Z`, P.dark) + [0.94, 0.82, 0.7].map((s) => ring(d * s, P.light, 1)).join("");

// Right-hand digits, hung from their knuckle at 0,0. A bright outer blade and a shaded inner one.
const digit2 = (P) => poly([[-22, -14], [8, -32], [34, -24], [120, 78], [122, 128], [64, 232], [-68, 274], [38, 214], [94, 124], [90, 90], [6, -4]], P.light)
	+ poly([[-22, -14], [6, -4], [90, 90], [94, 124], [38, 214], [-68, 274], [-60, 246], ...Array.from({ length: 5 }, (_, i) => [[-54 + i * 16, 226 - i * 7], [-44 + i * 16, 239 - i * 7]]).flat(), [30, 188], [70, 121], [66, 100], [-20, 22]], P.dark)
	+ hair("M8,-31L34,-23L119,78L121,128L64,231L-66,273", P.hi) + poly([[28, 4], [38, 4], [98, 78], [92, 82]], P.cut) + hair("M100,140L56,220", P.base, 3) + at(96, 106, pin(P, 13));
const digit3 = (P) => p("M-20,-22C90,-40 152,48 142,140C132,212 70,258 -68,280C54,240 110,202 118,140C124,64 72,-6 -6,0Z", P.light)
	+ p("M-20,-22L-6,0C72,-6 124,64 118,140C110,202 54,240 -68,280C36,226 92,188 96,138C100,80 48,22 -20,22Z", P.dark)
	+ hair("M-20,-21C90,-39 151,48 141,140C131,212 70,257 -66,279", P.hi) + hair("M72,28L97,12M100,120L136,117M86,195L115,199", P.cut, 4) + at(108, 66, dot(P, 5)) + at(119, 158, dot(P, 5));
const digitMiddle = (P) => cut([[0, -30], [24, -6], [22, 112], [0, 262]], P.light, P.dark) + hair("M0,-30L-24,-6L-22,112L0,262", P.hi) + hair("M-24,108L0,122L24,108", P.cut, 4) + poly([[-3, 30], [0, 24], [3, 30], [3, 92], [0, 98], [-3, 92]], P.cut) + pin(P, 17);
const knuckles = (P, [x, y]) => both(at(x, y, pin(P, 24)));
const rod = (P) => at(0, -284, eye(P)) + poly([[-14, -256], [14, -256], [9, -240], [-9, -240]], P.light) + post(P, -9, -242, 18, 100) + [-226, -218, -210].map((y) => r(-14, y, 28, 3, P.light)).join("");
const base2 = (P) => rod(P) + cut([[0, -160], [44, -160], [70, -128], [70, -20], [0, -20]], P.base, P.dark) + hair("M-70,-20L-70,-128L-44,-160L44,-160", P.hi)
	+ times(6, (i) => both(poly([[14, -122 + i * 13], [54, -122 + i * 13], [50, -117 + i * 13], [14, -117 + i * 13]], P.cut))) + r(-1, -160, 2, 140, P.hi) + jaw2(P);
// Its lower half alone, with no motor housing or rod, to fix straight on an arm.
const jaw2 = (P) => cut([[0, -26], [84, -26], [136, 78], [116, 128], [62, 128], [34, 84], [0, 84]], P.light, P.base) + hair("M-116,127L-135,78L-84,-25L84,-25L135,78", P.hi)
	+ cut([[0, -8], [66, -8], [90, 42], [22, 42], [12, 60], [0, 60]], P.deep, P.cut) + hair("M-86,34L86,34", P.base, 1.5) + ticksLine(P, -60, 60, 34, 10) + at(0, 8, dot(P, 7)) + knuckles(P, CLAW.two);
const base3 = (P) => rod(P) + cut([[0, -156], [34, -156], [40, -138], [0, -138]], P.light, P.dark)
	+ cut([[0, -140], [40, -140], [92, -84], [112, 4], [0, 4]], P.base, P.dark) + poly([[-40, -140], [0, -140], [-34, 4], [-112, 4], [-92, -84]], P.light) + poly([[0, -140], [34, 4], [-34, 4]], P.base) + hair("M-112,4L-92,-84L-40,-140L40,-140L92,-84L112,4M0,-140L-34,4M0,-140L34,4", P.hi, 1.5)
	+ r(-102, -34, 204, 5, P.cut) + r(-108, -18, 216, 2, P.hi)
	+ cut([[0, 4], [124, 4], [116, 58], [96, 112], [52, 112], [36, 70], [0, 70]], P.base, P.dark) + r(-124, 4, 248, 3, P.hi) + ticksLine(P, -96, 96, 24, 12) + knuckles(P, CLAW.three);
function ticksLine(P, from, to, y, gap) {
	let d = "";
	for (let x = from; x <= to; x += gap) d += `M${x},${y - 5}L${x},${y + 5}`;
	return hair(d, P.light, 1.5);
}
const claw = (base, digit, [x, y]) => at(x, y, digit) + mirror(at(x, y, digit)) + base;

const mount = (P) => both(poly([[70, -222], [128, -222], [20, 22], [0, 30], [0, 0]], P.dark) + poly([[70, -222], [96, -222], [8, 12], [0, 14], [0, 0]], P.light) + hair("M71,-222L0,-2", P.hi) + hair("M74,-126L0,-126", P.base, 6) + hair("M74,-129L0,-129", P.hi, 1.5))
	+ bar(P, -196, -246, 392, 20) + both(poly([[128, -226], [178, -226], [112, -186]], P.dark) + at(180, -236, dot(P, 5)) + at(156, -236, dot(P, 5))) + ticksLine(P, -110, 110, -231, 10) + c(0, 0, 34, P.deep);
const wheel = (P) => p(hole(176) + windows(6, 50, 122, 26, 12), P.base, HOLES) + ring(151, P.deep, 34) + ring(174, P.hi) + ring(169, P.light, 5) + ring(150, P.cut, 12) + ring(133, P.light) + ring(123, P.hi, 1.5) + ticks(161, 72, 6, P.base) + ticks(139, 36, 6, P.light)
	+ spokes(P, 6, 50, 122, 26, 12) + c(0, 0, 50, P.dark) + ring(49, P.hi) + ticks(40, 24, 7, P.light) + around(6, poly([[0, 0], xy(0, 28), xy(TAU / 12, 24.2)], P.light) + poly([[0, 0], xy(TAU / 12, 24.2), xy(TAU / 6, 28)], P.base)) + c(0, 0, 9, P.cut);
// `turns` 16px twists of cable down from y = 0.
const cable = (P, turns) => r(-7, 0, 14, turns * 16, P.dark) + times(turns, (i) => poly([[-7, i * 16 + 8], [7, i * 16], [7, i * 16 + 6], [-7, i * 16 + 14]], P.light) + hair(`M-7,${i * 16 + 8}L7,${i * 16}`, P.hi, 1.5));
const car = (P) => at(224, 32, eye(P)) + at(224, 0, both(poly([[0, 60], [8, 60], [200, 126], [200, 134], [172, 134], [0, 76]], P.dark) + hair("M0,60L8,60L200,126", P.hi) + hair("M96,130L96,94M144,130L44,76", P.base, 3)) + r(-3, 60, 6, 74, P.light))
	+ bar(P, 14, 130, 420, 22) + [24, 408].map((x) => post(P, x, 152, 16, 420)).join("")
	+ at(224, 0, both(poly([[184, 152], [184, 214], [122, 152]], P.dark) + poly([[184, 572], [184, 510], [122, 572]], P.dark) + hair("M122,152L184,214M122,572L184,510", P.hi, 1.5) + at(172, 164, dot(P, 4)) + at(172, 560, dot(P, 4)) + hair("M184,362L176,354L176,370Z", P.hi, 1.5)))
	+ bar(P, 10, 572, 428, 18) + times(13, (i) => poly([[22 + i * 32, 612], [38 + i * 32, 592], [46 + i * 32, 592], [30 + i * 32, 612]], P.light)) + r(18, 590, 412, 2, P.cut) + poly([[18, 612], [430, 612], [414, 620], [34, 620]], P.dark) + r(18, 611, 412, 1.5, P.hi);
const weight = (P) => at(66, 32, eye(P)) + poly([[60, 58], [72, 58], [116, 84], [16, 84]], P.dark) + hair("M16,84L60,58L72,58L116,84", P.hi) + times(9, (i) => bar(P, i % 2 ? 22 : 18, 86 + i * 22, i % 2 ? 88 : 96, 20)) + [18, 106].map((x) => r(x, 84, 8, 204, P.deep) + r(x, 84, 1.5, 204, P.hi)).join("") + poly([[14, 286], [118, 286], [104, 302], [28, 302]], P.base) + r(14, 285, 104, 2, P.hi);

// Mine sleepers: hand-hewn, so no two alike, with split ends.
const plank = (P, x, w, top, bottom, tilt) => at(x, 128, poly([[-w / 2, top + 8], [-w / 6, top], [-w / 10, top + 16], [w / 12, top + 2], [w / 2, top + 10], [w / 2 - 3, bottom - 6], [w / 5, bottom], [w / 9, bottom - 20], [0, bottom - 3], [-w / 2 + 2, bottom - 9]], P.dark)
	+ poly([[-w / 2, top + 8], [-w / 6, top], [-w / 5, bottom - 6], [-w / 2 + 2, bottom - 9]], P.base) + hair(`M${-w / 2 + 1},${top + 8}L${-w / 2 + 3},${bottom - 9}`, P.hi)
	+ hair(`M${-w / 10},${top + 16}L${-w / 14},${bottom - 40}M${w / 9},${bottom - 20}L${w / 7},${top + 50}M${w / 3},${top + 22}L${w / 3.2},${bottom - 60}`, P.cut), tilt);

// Chain, rope, steel cable and belt hang from y = 0 and repeat every LENGTH, so each one's pitch must divide it.
const LENGTH = 192;
const every = (pitch, f) => times(LENGTH / pitch + 8, (i) => f((i - 4) * pitch));
const oct = (w, h, k) => [[-w + k, -h], [w - k, -h], [w, -h + k], [w, h - k], [w - k, h], [-w + k, h], [-w, h - k], [-w, -h + k]];
// Links of wire `t` thick, by turns face on and edge on; the edge-on ones pass in front.
function chain(P, t) {
	const rims = [oct(1.7 * t, 2.5 * t, 0.9 * t), oct(1.2 * t, 2 * t, 0.68 * t), oct(0.7 * t, 1.5 * t, 0.45 * t)];
	const tones = [P.light, P.base, P.dark, P.deep, P.deep, P.dark, P.light, P.hi]; // top, then clockwise
	const face = times(8, (i) => { const j = (i + 1) % 8, [a, b, d] = rims; return poly([a[i], a[j], b[j], b[i]], tones[i]) + poly([b[i], b[j], d[j], d[i]], tones[(i + 4) % 8]); })
		+ r(-0.68 * t, -2.5 * t, 1.36 * t, t, P.cut) + r(-0.68 * t, 1.5 * t, 1.36 * t, t, P.cut);
	const edge = cut([[0, -2.5 * t], [0.28 * t, -2.5 * t], [0.55 * t, -2 * t], [0.55 * t, 2 * t], [0.28 * t, 2.5 * t], [0, 2.5 * t]], P.light, P.dark) + hair(`M0,${-2.5 * t}L0,${2.5 * t}`, P.hi, Math.max(1.5, t / 12));
	return every(6 * t, (y) => at(0, y + 1.5 * t, face)) + every(6 * t, (y) => at(0, y + 4.5 * t, edge));
}
// Fat matte strands, bulging at the edges, with loose fibres. `h` is half its width.
function rope(P, h) {
	const pitch = h * 1.5, up = h * 0.8, w = h * 0.84, fibre = Math.max(1, h / 22);
	return every(pitch, (y) => poly([[-w, y + up], [w, y - up], [h, y - up + pitch * 0.45], [-h, y + up + pitch * 0.55]], P.base) + poly([[-h, y + up + pitch * 0.55], [h, y - up + pitch * 0.45], [w, y - up + pitch], [-w, y + up + pitch]], P.dark)
		+ [0.22, 0.4, 0.58, 0.76].map((k, i) => hair(`M${n(-w * (0.9 - i * 0.12))},${n(y + up * (0.9 - i * 0.12) + pitch * k)}L${n(w * (0.5 + i * 0.13))},${n(y - up * (0.5 + i * 0.13) + pitch * k)}`, i < 2 ? P.light : P.deep, fibre)).join("")
		+ hair(`M${-w},${n(y + up)}L${w},${n(y - up)}`, P.cut, Math.max(1.5, h / 11)))
		+ every(LENGTH / 2, (y) => hair(`M${n(h * 0.8)},${y + 20}L${n(h * 1.22)},${n(y + 20 - h * 0.5)}M${n(-h * 0.8)},${y + 66}L${n(-h * 1.2)},${n(y + 66 + h * 0.55)}`, P.base, fibre));
}
// Tight bright strands of fine wire, dead straight at the edges.
function steelCable(P, h, pitch) {
	const up = h * 1.1, wire = Math.max(1, pitch / 18);
	return r(-h, 0, 2 * h, LENGTH, P.base) + every(pitch, (y) => poly([[-h, y + up + pitch * 0.55], [h, y - up + pitch * 0.55], [h, y - up + pitch], [-h, y + up + pitch]], P.dark)
		+ [0.2, 0.4, 0.62, 0.8].map((k, i) => (pitch > 10 ? hair(`M${-h},${n(y + up + pitch * k)}L${h},${n(y - up + pitch * k)}`, i < 2 ? P.light : P.base, wire) : "")).join("") + hair(`M${1 - h},${n(y + up)}L${h - 1},${n(y - up)}`, P.cut, Math.max(1.5, pitch / 10)))
		+ p(`M${h * 0.35},0L${h},0L${h},${LENGTH}L${h * 0.35},${LENGTH}Z`, P.cut, 'opacity="0.45"') + p(`M${-h * 0.7},0L${-h * 0.35},0L${-h * 0.35},${LENGTH}L${-h * 0.7},${LENGTH}Z`, P.hi, 'opacity="0.5"') + r(-h, 0, Math.max(1, h / 16), LENGTH, P.light);
}

// A flat belt seen face on: chevron grip, stitched edges and one row of steel lacing. `h` is half its width.
function belt(P, h, pitch) {
	const e = h * 0.76, rise = h * 0.42, thin = Math.max(1, h / 28), plates = h > 20 ? 6 : 4, w = (2 * e) / plates;
	return r(-h, 0, 2 * h, LENGTH, P.dark) + every(pitch, (y) => cut([[0, y - rise], [e, y], [e, y + pitch * 0.42], [0, y - rise + pitch * 0.42]], P.base, P.deep) + hair(`M${-e},${y}L0,${n(y - rise)}L${e},${y}`, P.light, thin))
		+ r(-h, 0, h - e, LENGTH, P.base) + r(e, 0, h - e, LENGTH, P.deep) + [-e, e].map((x) => r(x - thin, 0, 2 * thin, LENGTH, P.cut)).join("") + r(-h, 0, Math.max(1.5, h / 28), LENGTH, P.hi)
		+ every(12, (y) => both(r((h + e) / 2 - thin / 2, y + 3, thin, 6, P.light)))
		+ r(-h, 95, 2 * h, 2.5, P.cut) + times(plates, (i) => at(-e + (i + 0.5) * w, 96, poly([[-w * 0.36, -h * 0.2 - 4], [w * 0.36, -h * 0.2 - 4], [w * 0.36, h * 0.2 + 4], [-w * 0.36, h * 0.2 + 4]], P.light) + r(0, -h * 0.2 - 4, w * 0.36, h * 0.4 + 8, P.base) + r(-w * 0.36, -h * 0.2 - 4, w * 0.72, thin, P.hi)));
}
// A straight gear, teeth up, over a bar `deep` thick. RACK.width is five teeth, to 1/100 px.
function rack(P, deep) {
	const { width, teeth, pitch } = RACK, step = width / teeth, tip = pitch - 0.9 * MODULE, root = pitch + 1.15 * MODULE, end = root + deep;
	const each = (f) => times(teeth, (i) => at(n((i + 0.5) * step), 0, f));
	const slots = Array.from({ length: teeth }, (_, i) => { const x = (i + 0.5) * step, a = root + 22, b = end - 10; return deep > 60 ? `M${x - 30},${b}L${x - 4},${a}L${x + 4},${a}L${x + 30},${b}Z` : ""; }).join("");
	return each(poly([[-0.33 * step, root + 1], [-0.09 * step, tip], [0, tip], [0, root + 1]], P.base) + poly([[0, root + 1], [0, tip], [0.09 * step, tip], [0.33 * step, root + 1]], P.dark) + hair(`M0,${root}L0,${tip}`, P.hi, 1.5))
		+ p(`M0,${root}L${width},${root}L${width},${end}L0,${end}Z${slots}`, P.base, HOLES) + r(0, root, width, 2, P.hi) + r(0, root + 5, width, 11, P.deep) + times(teeth * 4, (i) => r(n((i + 0.5) * step / 4) - 0.75, root + 5, 1.5, i % 4 ? 5 : 11, i % 4 ? P.light : P.hi))
		+ (deep > 60 ? each(hair(`M-30,${end - 10}L-4,${root + 22}L4,${root + 22}L30,${end - 10}Z`, P.hi, 1.5)) + times(teeth + 1, (i) => at(n(i * step), root + 34, dot(P, 6))) : deep > 30 ? each(poly([[-22, root + 28], [-17, root + 23], [17, root + 23], [22, root + 28], [17, root + 33], [-17, root + 33]], P.cut)) + times(teeth + 1, (i) => at(n(i * step), root + 28, dot(P, 5))) : "")
		+ r(0, end - 6, width, 6, P.dark) + r(0, end - 7, width, 1.5, P.light);
}

// A lattice girder, open between its two chords, to run sideways to any length: a bay is 256 px.
function girder(P, h, t) {
	const brace = (x0, y0, x1, y1) => at(x0, y0, bar(P, 0, -9, n(Math.hypot(x1 - x0, y1 - y0)), 18), n((Math.atan2(y1 - y0, x1 - x0) * 360) / TAU));
	const gusset = (x, y) => strap(P, x - 34, y, 68, t) + [-20, 0, 20].map((k) => at(x + k, y + t / 2, hexBolt(P, 6))).join("");
	return [-128, 128, 384].map((x) => brace(x, t / 2, x + 128, h - t / 2) + brace(x + 128, h - t / 2, x + 256, t / 2)).join("")
		+ [0, h - t].map((y) => beam(P, 0, y, 512, t, [[40, 88], [168, 216], [296, 344], [424, 472]])).join("") + [128, 384].map((x) => gusset(x, 0)).join("") + [0, 256, 512].map((x) => gusset(x, h - t)).join("");
}

// Billboards: one slab of dark brushed metal, clear in the middle for lettering, square-cornered and built like a machine.
// Earlier versions, with the script that drew each: assets/ui/old (riveted plates), assets/ui/slanted (cut corners, thin frames).
const dice = (seed) => () => (seed = (seed * 16807) % 2147483647) / 2147483647; // random, but the same on every run
// Brushing over w x h from 0,0 that repeats both ways: hairs of random length, the same on every run.
function brushed(P, w, h) {
	const random = dice(7), much = P.rough ? 1.3 : 1;
	const tones = [[P.light, 0.05], [P.light, 0.09], [P.hi, 0.06], [P.cut, 0.06], [P.cut, 0.11], [P.deep, 0.16]], strokes = tones.map(() => "");
	for (let i = 0; i < (w * h) / 420; i++) {
		const x = Math.round(random() * w), y = Math.floor(random() * h) + 0.5, long = Math.round(30 + random() ** 3 * w * 0.8), k = Math.floor(random() * tones.length);
		strokes[k] += `M${x},${y}h${long}` + (x + long > w ? `M${x - w},${y}h${long}` : "");
	}
	return r(0, 0, w, h, P.dark) + strokes.map((d, i) => `<path d="${d}" stroke="${tones[i][0]}" stroke-opacity="${n(tones[i][1] * much)}" fill="none"/>`).join("");
}
const FALL = '<linearGradient id="fall" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.38"/></linearGradient>';
const clipped = (id, shape, body) => `<clipPath id="${id}">${shape}</clipPath><g clip-path="url(#${id})">${body}</g>`;
const shade = (x, y, w, h, much) => `<rect x="${n(x)}" y="${n(y)}" width="${n(w)}" height="${n(h)}" fill="#000" opacity="${much}"/>`;
const slab = (P, w, h) => FALL + at(-w / 2, -h / 2, brushed(P, w, h) + r(0, 0, w, h, "url(#fall)"));
function hexBolt(P, s) {
	if (P.rough && P.rough() < 0.16) return c(0.5, 1.5, s * 0.62, P.light) + c(0, 0, s * 0.6, P.cut); // fallen out
	return c(0, n(s * 0.14), n(s * 1.08), P.cut) + c(0, 0, s, P.dark) + `<circle r="${n(s - 0.75)}" fill="none" stroke="${P.light}" stroke-width="1.5"/>` + at(0, 0, poly(hexagon(s * 0.74), P.base) + poly(hexagon(s * 0.74).slice(0, 4), P.deep), P.rough ? n(P.rough() * 60) : 0) + c(0, 0, n(s * 0.5), P.light);
}
const roundRivet = (P, s) => c(0, n(s * 0.2), n(s * 1.1), P.cut) + c(0, 0, s, P.base) + c(n(-s * 0.25), n(-s * 0.3), n(s * 0.42), P.hi);
// A steel plate from x, y, its top and left edges lit, throwing a little shadow.
const strap = (P, x, y, w, h) => shade(x + 2, y + 3, w, h, 0.45) + [r(n(x), n(y), n(w), n(h), P.base), r(n(x), n(y + h - 2), n(w), 2, P.cut), r(n(x + w - 2), n(y), 2, n(h), P.dark), r(n(x), n(y), n(w), 1.5, P.hi), r(n(x), n(y), 1.5, n(h), P.hi)].join("");
// Points about `gap` apart, evenly between two ends.
const spread = (from, to, gap) => { const count = Math.max(1, Math.round((to - from) / gap)); return Array.from({ length: count }, (_, i) => from + ((i + 0.5) * (to - from)) / count); };
// A channel beam `t` deep and `long` long from x, y, rightwards or down: two lips with a web sunk between, riveted along each
// of its open `bays`, [from, to], clear of the plates bolted over the rest.
function beam(P, x, y, long, t, bays, down) {
	const strip = (from, thick, tone) => (down ? r(n(x + from * t), n(y), n(thick * t), n(long), tone) : r(n(x), n(y + from * t), n(long), n(thick * t), tone)), line = (from, tone) => strip(from, 1.5 / t, tone);
	return strip(0, 1, P.dark) + strip(0, 0.26, P.light) + strip(0.26, 0.12, P.cut) + strip(0.74, 0.26, P.base) + line(0, P.hi) + line(0.74, P.hi) + strip(0.95, 0.05, P.deep)
		+ bays.flatMap(([from, to]) => spread(from, to, t * 2.4)).map((q) => { const a = q % long; return at(n(x + (down ? t * 0.56 : a)), n(y + (down ? a : t * 0.56)), roundRivet(P, n(t * 0.09))); }).join("");
}
// A plain board is a machine's nameplate: a pressed groove all round and a bolt in each corner.
function nameplate(P, w, h, t) {
	const X = w / 2, Y = h / 2, m = t * 0.95, mids = Math.round(w / 260) - 1, sides = Math.round(h / 260) - 1;
	const box = (d, color, width) => hair(`M${n(-X + d)},${n(-Y + d)}H${n(X - d)}V${n(Y - d)}H${n(-X + d)}Z`, color, width);
	const bolt = (x, y) => at(n(x), n(y), hexBolt(P, n(t * 0.22)));
	return slab(P, w, h) + r(-X, -Y, w, 2, P.hi) + r(-X, -Y, 2, h, P.light) + r(-X, Y - 3, w, 3, P.cut) + r(X - 2, -Y, 2, h, P.deep)
		+ box(m, P.cut, 3) + box(m + 2.25, P.base, 1.5) + [-1, 1].map((a) => [-1, 1].map((b) => bolt(a * (X - m / 2), b * (Y - m / 2))).join("")
			+ times(mids, (i) => bolt(((i + 1) / (mids + 1) - 0.5) * w, a * (Y - m / 2))) + times(sides, (i) => bolt(a * (X - m / 2), ((i + 1) / (sides + 1) - 0.5) * h))).join("");
}
// The bordered one is built from beams: uprights full height, the others butted between them, strapped at the corners.
function beamed(P, w, h, t) {
	const X = w / 2, Y = h / 2, arm = t * 2.3, s = n(t * 0.2);
	const bays = (long, end, jointed) => (jointed ? [[end, long / 2 - t * 0.8], [long / 2 + t * 0.8, long - end]] : [[end, long - end]]);
	const corner = (a, b) => {
		const L = a < 0 ? (b < 0 ? [[-X, -Y], [-X + arm, -Y], [-X + arm, -Y + t], [-X + t, -Y + t], [-X + t, -Y + arm], [-X, -Y + arm]] : [[-X, Y - arm], [-X + t, Y - arm], [-X + t, Y - t], [-X + arm, Y - t], [-X + arm, Y], [-X, Y]])
			: b < 0 ? [[X - arm, -Y], [X, -Y], [X, -Y + arm], [X - t, -Y + arm], [X - t, -Y + t], [X - arm, -Y + t]] : [[X - t, Y - arm], [X, Y - arm], [X, Y], [X - arm, Y], [X - arm, Y - t], [X - t, Y - t]];
		return at(1, 3, poly(L, "#000").replace("/>", ' opacity="0.45"/>')) + poly(L, P.base) + L.map(([x0, y0], i) => { const [x1, y1] = L[(i + 1) % 6]; return hair(`M${n(x0)},${n(y0)}L${n(x1)},${n(y1)}`, x1 > x0 || y1 < y0 ? P.hi : y1 > y0 ? P.dark : P.cut, 2); }).join("") // clockwise: tops and left sides are lit
			+ [[0.5, 0.5], [1.75, 0.5], [0.5, 1.75]].map(([i, j]) => at(n(a * (X - i * t)), n(b * (Y - j * t)), hexBolt(P, s))).join(""); };
	const joint = (x, y, down) => askew(P, down ? x + t / 2 : x, down ? y : y + t / 2, (down ? strap(P, x, y - t * 0.8, t, t * 1.6) : strap(P, x - t * 0.8, y, t * 1.6, t)) + [-0.45, 0.45].map((k) => at(n(down ? x + t / 2 : x + k * t), n(down ? y + k * t : y + t / 2), hexBolt(P, s))).join(""));
	return slab(P, w, h) + shade(-X, -Y + t, w, t * 0.28, 0.4) + shade(-X + t, -Y, t * 0.16, h, 0.3) + [-Y, Y - t].map((y) => beam(P, -X + t, y, w - 2 * t, t, bays(w - 2 * t, arm - t, w > t * 12))).join("") + [-X, X - t].map((x) => beam(P, x, -Y, h, t, bays(h, arm, h > t * 12), true)).join("")
		+ (w > t * 12 ? joint(0, -Y) + joint(0, Y - t) : "") + (h > t * 12 ? joint(-X, 0, true) + joint(X - t, 0, true) : "") + [-1, 1].map((a) => corner(a, -1) + corner(a, 1)).join("");
}
const roundSlab = (P, d) => clipped(`disc-${n(d)}`, c(0, 0, d, "#000"), slab(P, 2 * d, 2 * d));
const arc = (d, from, to, color, w = 1.5) => hair(`M${polar((from * TAU) / 360, d)}A${d},${d} 0 ${to - from > 180 ? 1 : 0} 1 ${polar((to * TAU) / 360, d)}`, color, w);
const circled = (count, d, body, turn = 0) => times(count, (i) => { const [x, y] = xy(((i * 360) / count + turn) * TAU / 360, d); return at(n(x), n(y), body()); }); // kept upright, so all are lit alike
const roundPlate = (P, d, t) => roundSlab(P, d) + arc(d - 0.75, 135, 315, P.light) + arc(d - 1.5, -45, 135, P.cut, 3) + ring(d - t * 0.95, P.cut, 3) + ring(d - t * 0.95 - 2.25, P.base, 1.5) + circled(d > 200 ? 12 : 8, d - t * 0.47, () => hexBolt(P, n(t * 0.22)), 15);
// A pipe flange: the same beam bent into a ring, in quarters joined by bolted plates.
function flange(P, d, t) {
	const lip = d - t * 0.13, half = ((t * 0.8) / d) * (360 / TAU);
	const plate = (a) => { const q = (v) => ((a + v) * TAU) / 360, edge = `M${polar(q(-half), d)}A${d},${d} 0 0 1 ${polar(q(half), d)}L${polar(q(half), d - t)}A${d - t},${d - t} 0 0 0 ${polar(q(-half), d - t)}Z`;
		return p(edge, P.base) + hair(edge, P.cut, 2) + arc(d - 1, a - half, a + half, a === 90 ? P.dark : P.hi, 1.5) + [-0.45, 0.45].map((k) => { const [x, y] = xy(((a + (k / 0.8) * half) * TAU) / 360, d - t / 2); return at(n(x), n(y), hexBolt(P, n(t * 0.2))); }).join(""); };
	return roundSlab(P, d - 1) + `<circle cy="${n(t * 0.2)}" r="${n(d - t)}" fill="none" stroke="#000" stroke-opacity="0.4" stroke-width="${n(t * 0.3)}"/>` + ring(d - t / 2, P.dark, t) + ring(lip, P.light, t * 0.26) + ring(d - t * 0.32, P.cut, t * 0.12) + ring(d - t * 0.87, P.base, t * 0.26) + arc(d - 0.75, 150, 390, P.hi) + ring(d - t * 0.74, P.hi, 1.5) + ring(d - t, P.cut, 2.5)
		+ spread(half, 90 - half, half * 3).map((a) => circled(4, d - t * 0.56, () => roundRivet(P, n(t * 0.09)), a)).join("") + [0, 90, 180, 270].map(plate).join("");
}
// The slab between two beams, to run sideways to any length.
const beamedTexture = (P, t) => at(0, 128, at(0, -128, brushed(P, 512, 256)) + shade(0, -128 + t, 512, t * 0.28, 0.4) + [-128, 128 - t].map((y) => beam(P, 0, y, 512, t, [[256 + t * 0.8, 768 - t * 0.8]])).join("")
	+ [-128, 128 - t].map((y) => strap(P, 256 - t * 0.8, y, t * 1.6, t) + [-0.45, 0.45].map((k) => at(n(256 + k * t), n(y + t / 2), hexBolt(P, n(t * 0.2)))).join("")).join(""));
const BOARDS = { small: [256, 20, [384, 128], 15], medium: [512, 32, [768, 256], 26], large: [768, 42, [960, 320], 32] }; // square and circle, 3:1 rectangle, and how deep their beams are
const boards = (kind, draw, drawRound) => Object.fromEntries(Object.entries(BOARDS).flatMap(([size, [s, u, [w, h], v]]) => [
	[`${kind}-square-${size}`, [s, s, (P) => draw(P, s, s, u), true]],
	[`${kind}-rectangle-${size}`, [w, h, (P) => draw(P, w, h, v), true]],
	[`${kind}-circle-${size}`, [s, s, (P) => drawRound(P, s / 2, u), true]],
]));

// Battered billboards: the same boards with P.rough, a dice, set. It loosens bolts and plates as they're drawn, then wear goes on top.
const askew = (P, x, y, body) => (P.rough ? `<g transform="rotate(${n(P.rough() * 5 - 2.5)} ${n(x)} ${n(y)})">${body}</g>` : body);
const blob = (random, x, y, size, flat = 1) => { const sides = 7 + Math.floor(random() * 5); return Array.from({ length: sides }, (_, i) => { const [a, b] = xy(((i + random() * 0.6) * TAU) / sides, size * (0.5 + random() * 0.5)); return [x + a, y + b * flat]; }); };
const moved = (points, x, y) => points.map(([a, b]) => [a + x, b + y]);
const faint = (points, fill, much) => poly(points, fill).replace("/>", `opacity="${n(much)}"/>`);
// Soot is the one soft thing here.
const SOOT = '<radialGradient id="soot"><stop offset="0.25" stop-color="#000"/><stop offset="1" stop-color="#000" stop-opacity="0"/></radialGradient>';
const soot = (x, y, rx, ry, much) => `<ellipse cx="${n(x)}" cy="${n(y)}" rx="${n(rx)}" ry="${n(ry)}" fill="url(#soot)" opacity="${n(much)}"/>`;
// A scratch, widest a third of the way along, with its raised edge catching the light.
const scratch = (P, x, y, angle, long, wide) => at(n(x), n(y), faint([[0, 0], [long * 0.3, wide / 2], [long, 0], [long * 0.3, -wide / 2]], P.cut, 0.75) + faint([[0, wide * 0.4], [long * 0.3, wide * 1.1], [long, wide * 0.4], [long * 0.3, wide / 2]], P.light, 0.7), n(angle));
// `rim` picks a spot near an edge (or anywhere, on a texture); `top` is where the soot starts to run at x, if it does.
function wear(P, random, w, h, t, rim, top) {
	const area = (w * h) / (512 * 512), some = (count, f) => times(Math.round(count), f), across = () => (random() - 0.5) * w, down = () => (random() - 0.5) * h;
	return SOOT + some(3 + 7 * area, () => { const size = 50 + random() * 130; return soot(across(), down(), size, size * (0.35 + random() * 0.4), 0.12 + random() * 0.2); })
		+ (top ? some(w / 26, () => { const x = across(), y = top(x), wide = 1.5 + random() * t * 0.22, long = h * (0.06 + random() ** 2 * 0.4); return faint([[x - wide / 2, y], [x + wide / 2, y], [x + wide * 0.2, y + long * 0.6], [x, y + long]], "#000", 0.12 + random() * 0.2); }) : "")
		+ some(7 + 26 * area, () => scratch(P, across(), down(), (random() < 0.5 ? 180 : 0) + random() * 70 - 35, 14 + random() ** 2 * 130, 0.8 + random() * 1.4))
		+ some(1 + 3 * area, () => scratch(P, across(), down(), random() * 360, 30 + random() * 50, 3 + random() * 2.5))
		+ some(1 + 4 * area, () => { const dent = blob(random, across(), down(), 4 + random() * 9, 0.8); return faint(moved(dent, 1.5, 2), P.light, 0.8) + poly(dent, P.deep) + faint(moved(dent, -1, -1.5), P.cut, 0.35); })
		+ some(top ? (w + h) / (t * 0.9) : 30, () => { const [x, y] = rim(), chip = blob(random, x, y, 1.5 + random() ** 2 * t * 0.3, 0.7); return random() < 0.6 ? faint(moved(chip, 1, 1.5), P.light, 0.8) + poly(chip, P.deep) : faint(moved(chip, 0.5, 1.5), P.cut, 0.8) + poly(chip, P.light); });
}
// An edge `long` px long as [along, how deep it's worn], both ends whole.
function chipped(random, long, t) {
	const edge = [[0, 0]];
	for (let a = 6; a < long - t; a += 7 + random() * 20) {
		if (random() < 0.14) { const d = t * (0.1 + random() * 0.24); edge.push([a, 0.3], [a + d * 0.5, d], [a + d * 1.3, d * 0.65], [a + d * 2, 0.3]); a += d * 2; } else edge.push([a, random() * 1.4]);
	}
	return edge;
}
const roughly = (kind, draw, round) => (P, w, h, t) => {
	const [W, H, T] = round ? [2 * w, 2 * w, h] : [w, h, t], X = W / 2, Y = H / 2, random = dice(W * 31 + H * 7 + T), Q = { ...P, rough: random };
	const shape = round ? chipped(random, TAU * X, T).map(([a, d]) => xy(a / X, X - d))
		: [...chipped(random, W, T).map(([a, d]) => [a - X, d - Y]), ...chipped(random, H, T).map(([a, d]) => [X - d, a - Y]), ...chipped(random, W, T).map(([a, d]) => [X - a, Y - d]), ...chipped(random, H, T).map(([a, d]) => [d - X, Y - a])];
	const rim = () => { const d = random() ** 1.5 * T * 1.5; if (round) return xy(random() * TAU, X - d); const s = random() < 0.5 ? -1 : 1; return random() * (W + H) < W ? [(random() - 0.5) * W, s * (Y - d)] : [s * (X - d), (random() - 0.5) * H]; };
	const top = (x) => (round ? -Math.sqrt(Math.max(0, (X - T) ** 2 - x * x)) : T - Y);
	return clipped(`rough-${kind}-${W}-${H}`, poly(shape, "#000"), draw(Q, w, h, t) + wear(Q, random, W, H, T, rim, top));
};
// Marks that run over a tile's side come back in at the other one.
const wrapped = (body, down) => (down ? [-512, 0, 512] : [0]).map((y) => [-512, 0, 512].map((x) => at(x, y, body)).join("")).join("");
const roughTexture = (P) => { const random = dice(11), Q = { ...P, rough: random }; return brushed(Q, 512, 512) + at(256, 256, wrapped(wear(Q, random, 512, 512, 32, () => [(random() - 0.5) * 512, (random() - 0.5) * 512]), true)); };
function roughBeamedTexture(P, t) {
	const random = dice(23), Q = { ...P, rough: random }, side = () => [...chipped(random, 512, t), [512, 0]];
	const shape = [...side().map(([a, d]) => [a, d]), ...side().map(([a, d]) => [512 - a, 256 - d])];
	const rim = () => [(random() - 0.5) * 512, (random() < 0.5 ? -1 : 1) * (128 - random() ** 1.5 * t * 1.5)];
	return clipped("rough-beamed-texture", poly(shape, "#000"), beamedTexture(Q, t) + at(256, 128, wrapped(wear(Q, random, 512, 256, t, rim, () => t - 128))));
}

// Bullet holes to stamp on metal: black right through, since an image can't cut the one under it. `d` is the hole's radius.
const jagged = (random, d, sides, loose) => Array.from({ length: sides }, (_, i) => xy(((i + (random() - 0.5) * 0.5) * TAU) / sides, d * (1 - loose / 2 + random() * loose)));
const cracks = (P, random, d, count, reach) => times(count, () => { const a = random() * 360; return `<g transform="rotate(${n(a)})">${scratch(P, d, 0, random() * 14 - 7, d * (0.4 + random() * reach), Math.max(1, d * 0.09))}</g>`; });
function bulletHole(P, d, seed) {
	const random = dice(seed), sides = 9 + (seed % 4), hole = jagged(random, d, sides, 0.3);
	// the lip: metal torn into petals and folded back, each creased down its middle
	const petals = hole.map((a, i) => { const b = hole[(i + 1) % sides], mid = Math.atan2(a[1] + b[1], a[0] + b[0]), tip = xy(mid + (random() - 0.5) * 0.3, d * (1.25 + random() * 0.6)), root = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
		return faint(moved([a, tip, b], d * 0.06, d * 0.1), "#000", 0.5) + poly([a, tip, root], lit(P, mid - 0.45)) + poly([root, tip, b], lit(P, mid + 0.45)); }).join("");
	return cracks(P, random, d * 1.1, 5 + (seed % 3), 1.3) + poly(jagged(random, d * 1.32, 15, 0.2), P.base) + petals + poly(hole, P.dark) + poly(moved(hole.map(([x, y]) => [x * 0.88, y * 0.88]), -d * 0.05, -d * 0.07), "#020303");
}
// One that didn't go through: a crater, lit on the far side, with the bullet's smear at the bottom.
function bulletDent(P, d, seed) {
	const random = dice(seed), rings = [1.5, 1.05, 0.5].map((s) => jagged(random, d * s, 11, 0.16));
	return cracks(P, random, d * 1.4, 5, 0.7) + [0, 1].map((k) => rings[k].map((a, i) => { const j = (i + 1) % 11, b = rings[k][j]; return poly([a, b, rings[k + 1][j], rings[k + 1][i]], lit(P, Math.atan2(a[1] + b[1], a[0] + b[0]) + (k ? Math.PI : 0))); }).join("")).join("")
		+ poly(rings[2], P.deep) + poly(jagged(random, d * 0.3, 8, 0.6), P.light);
}
// One that skidded off, left to right.
function bulletGraze(P, seed) {
	const random = dice(seed), along = (k) => -96 + k * 178, half = (k) => 10 * Math.sin(Math.PI * k ** 0.62) ** 0.9;
	const edge = (side) => Array.from({ length: 15 }, (_, i) => [along(i / 14), side * half(i / 14) * (0.8 + random() * 0.35) - i * 0.35]), groove = [...edge(-1), ...edge(1).reverse().slice(1, -1)];
	const burr = (k, long, rise) => { const x = along(k), y = -k * 5; return poly([[x, y - 5], [x + long, y + rise], [x + 5, y + 1]], P.light) + poly([[x + 5, y + 1], [x + long, y + rise], [x + 2, y + 6]], P.deep); };
	return times(7, () => scratch(P, -10 + random() * 70, (random() - 0.5) * 30, random() * 8 - 6, 24 + random() * 34, 1 + random())) + poly(moved(groove, 1, 2.5), P.hi) + poly(groove, P.dark) + faint(moved(groove, 0, -2).map(([x, y]) => [x * 0.95, y * 0.55]), P.cut, 0.8)
		+ times(6, (i) => scratch(P, -74 + i * 13 + random() * 8, -5 + i * 1.7, -1.6, 60 + random() * 50, 1.4)) + burr(0.86, 30, -8) + burr(0.92, 24, 3) + burr(0.8, 26, 9);
}
// A gouge along x, centred: the wall away from the light in shadow, the other one lit, and a bright lip under it.
function gouge(P, random, long, wide) {
	const count = Math.max(8, Math.round(long / 14)), bow = (random() - 0.5) * long * 0.06;
	const mid = Array.from({ length: count + 1 }, (_, i) => { const k = i / count; return [(k - 0.5) * long, bow * Math.sin(Math.PI * k) + (random() - 0.5) * wide * 0.12, (wide / 2) * Math.sin(Math.PI * k ** 0.6) ** 0.8 * (0.75 + random() * 0.5)]; });
	const edge = (side) => mid.map(([x, y, half]) => [x, y + side * half]), spine = mid.map(([x, y]) => [x, y]), groove = (side) => [...edge(side), ...spine.slice(1, -1).reverse()];
	return poly(moved(groove(1), 0, Math.max(1, wide * 0.16)), P.hi) + poly(groove(-1), P.cut) + poly(groove(1), P.dark) + poly(groove(-1).map(([x, y], i) => (i <= count ? [x, y] : [x, y + wide * 0.12])), P.cut);
}
// One deep cut with finer ones beside it, `long` px end to end.
function scratches(P, long, seed) {
	const random = dice(seed), wide = long * 0.045 + 2;
	return times(6, () => { const l = long * (0.25 + random() * 0.4); return scratch(P, (random() - 0.5) * (long - l) - l / 2, (random() - 0.5) * long * 0.2, random() * 10 - 5, l, 1 + long * 0.006); })
		+ at(n(long * 0.12), n(long * 0.07), gouge(P, random, long * 0.5, wide * 0.5), n(random() * 6 - 3)) + gouge(P, random, long * 0.94, wide);
}
const clawMarks = (P) => { const random = dice(61); return at(0, 0, times(4, (i) => at(n((random() - 0.5) * 24), (i - 1.5) * 44, gouge(P, random, [170, 226, 216, 150][i], [11, 15, 14, 10][i]))), -62); };
const scuff = (P) => { const random = dice(77); return times(46, () => { const l = 24 + random() ** 2 * 90, [x, y] = xy(random() * TAU, Math.sqrt(random())); return scratch(P, x * 72 - l / 2, y * 42, random() * 50 - 25, l, 1 + random() * 1.8); }); };

// Burns: soft soot with sharp blast streaks and a few flakes of blistered metal. `d` is the radius it all stays inside.
const flakes = (P, random, count, place) => times(count, () => { const [x, y, size] = place(), flake = blob(random, x, y, size, 0.7); return faint(moved(flake, 0.6, 1), P.light, 0.55) + poly(flake, P.cut); });
function burn(P, d, seed) {
	const random = dice(seed);
	return SOOT + soot(0, 0, d * 0.8, d * 0.8, 0.7) + times(8, (i) => { const [x, y] = xy(((i + random()) * TAU) / 8, d * (0.25 + random() * 0.25)), size = d * (0.3 + random() * 0.18); return soot(x, y, size, size, 0.4); })
		+ times(22, (i) => { const a = ((i + random() * 0.9) * TAU) / 22, end = d * (0.5 + random() * 0.46), w = 0.03 + random() * 0.05; return faint([xy(a - w, d * 0.3), xy(a, end), xy(a + w, d * 0.3)], "#000", 0.2 + random() * 0.25); })
		+ soot(0, 0, d * 0.45, d * 0.45, 0.85) + flakes(P, random, 12, () => [...xy(random() * TAU, d * (0.15 + random() * 0.4)), d * (0.012 + random() * 0.03)]);
}
// Flame that swept left to right.
function burnStreak(P) {
	const random = dice(35);
	return SOOT + times(9, (i) => { const k = i / 8; return soot(-170 + k * 290, (random() - 0.5) * 24, 74 + k * 50, 34 + k * 38, 0.62 - k * 0.42); })
		+ times(26, () => { const x = -190 + random() * 150, y = (random() - 0.5) * 46, long = 90 + random() * 190; return faint([[x, y], [x + long * 0.3, y * 1.15 - 2 - random() * 3], [x + long, y * 1.6], [x + long * 0.3, y * 1.15 + 2 + random() * 3]], "#000", 0.14 + random() * 0.2); })
		+ flakes(P, random, 11, () => [-190 + random() * 170, (random() - 0.5) * 44, 1.5 + random() * 3]);
}
// Soot run down from an edge: hang it by its flat top.
const burnRuns = () => { const random = dice(52); return times(24, () => { const x = 14 + random() * 228, wide = 2 + random() * 8, long = 50 + random() ** 1.6 * 200; return faint([[x - wide / 2, 0], [x + wide / 2, 0], [x + wide * 0.2, long * 0.6], [x, long]], "#000", 0.2 + random() * 0.3); }); };

// name: [width, height, drawing, true when 0,0 is the middle]
const PARTS = {
	...Object.fromEntries(Object.entries(GEARS).map(([name, teeth]) => { const s = Math.ceil(((teeth + 1.8) * MODULE + 4) / 4) * 4; return [name, [s, s, (P) => gear(P, teeth), true]]; })),
	...Object.fromEntries(Object.entries(GEARS).map(([name, teeth]) => { const s = Math.ceil(((teeth + 1.8) * MODULE + 4) / 4) * 4; return [name.replace("gear", "gear-heavy"), [s, s, (P) => heavyGear(P, teeth), true]]; })),
	"bolt-head": [256, 256, (P) => bevel(P, 120, 98, 6) + poly(hexagon(98), P.base) + poly(hexagon(98).slice(0, 4), P.dark) + face(P, 74) + ring(75, P.hi) + around(3, hair("M26,0L52,0", P.hi, 3) + hair("M26,4L52,4", P.cut, 3), 30) + ring(14, P.light, 1.5), true],
	"bolt-side": [256, 448, (P) => at(128, 0, shank(P, 34, 96, 430) + poly([[-92, 84], [92, 84], [84, 98], [-84, 98]], P.dark) + r(-92, 84, 184, 2.5, P.hi) + poly([[-86, 24], [-68, 10], [68, 10], [86, 24], [86, 82], [-86, 82]], P.base) + poly([[-86, 24], [-68, 10], [-44, 24], [-44, 82], [-86, 82]], P.light) + poly([[44, 24], [68, 10], [86, 24], [86, 82], [44, 82]], P.deep) + hair("M-86,24L-68,11L68,11L86,24M-44,82L-44,24", P.hi) + hair("M-44,24Q0,12 44,24", P.light))],
	"screw-phillips": [256, 256, (P) => bevel(P, 118, 100) + face(P, 100) + ring(101, P.hi, 1.5) + around(4, poly([[0, 0], [64, -9], [64, 0]], P.deep) + poly([[0, 0], [64, 0], [64, 9]], P.cut) + hair("M12,10L64,9L64,-9", P.hi, 1.5)) + poly([[-20, 0], [0, -20], [20, 0], [0, 20]], P.cut) + hair("M-20,0L0,-20L20,0L0,20ZM-20,0L20,0M0,-20L0,20", P.base, 1.5), true],
	"screw-slotted": [256, 256, (P) => bevel(P, 118, 100) + face(P, 100) + ring(101, P.hi, 1.5) + at(0, 0, r(-99, -10, 198, 10, P.cut) + r(-99, 0, 198, 10, P.deep) + r(-98, 10, 196, 2, P.hi), -35), true],
	"screw-side": [224, 448, (P) => at(112, 0, shank(P, 24, 74, 330, 440) + poly([[-92, 26], [92, 26], [26, 84], [-26, 84]], P.base) + poly([[-92, 26], [-40, 26], [-12, 84], [-26, 84]], P.light) + poly([[34, 26], [92, 26], [26, 84], [10, 84]], P.deep) + poly([[-92, 26], [-70, 12], [70, 12], [92, 26]], P.dark) + hair("M-92,26L-70,13L70,13L92,26Z", P.hi) + poly([[-10, 12], [10, 12], [6, 24], [-6, 24]], P.cut))],
	"nut": [256, 256, (P) => `<mask id="nut" maskUnits="userSpaceOnUse" x="-128" y="-128" width="256" height="256"><rect x="-128" y="-128" width="256" height="256" fill="#fff"/><circle r="50" fill="#000"/></mask><g mask="url(#nut)">` + bevel(P, 120, 98, 6) + poly(hexagon(98), P.base) + poly(hexagon(98).slice(0, 4), P.dark) + ring(84, P.hi, 1.5) + ring(76, P.light, 1) + bevel(P, 66, 50, 8, Math.PI) + `</g>` + threadHole(P, 54), true],
	"washer": [256, 256, (P) => bevel(P, 116, 106) + p(hole(107) + hole(54), P.base, HOLES) + p(`M${polar(-Math.PI / 4, 106)}A106,106 0 0 1 ${polar((3 * Math.PI) / 4, 106)}L${polar((3 * Math.PI) / 4, 54)}A54,54 0 0 0 ${polar(-Math.PI / 4, 54)}Z`, P.dark) + [98, 88, 78, 68].map((d) => ring(d, P.light, 1)).join("") + ring(55, P.hi), true],
	"rivet": [256, 256, (P) => c(0, 0, 116, P.deep) + ring(115, P.hi, 1.5) + ticks(104, 48, 10, P.base) + bevel(P, 90, 56) + bevel(P, 56, 26, 8) + c(0, 0, 27, P.light) + ring(90, P.hi, 1.5), true],
	"wing-nut": [320, 256, (P) => at(160, 128, both(poly([[26, 52], [58, 6], [74, -96], [128, -112], [150, -70], [96, 40], [28, 84]], P.base) + poly([[26, 52], [58, 6], [74, -96], [100, -104], [74, 22], [28, 70]], P.light) + hair("M26,52L58,6L74,-96L128,-112L150,-70", P.hi)) + cut([[0, -34], [40, -34], [62, 96], [0, 96]], P.base, P.dark) + poly([[-40, -34], [-20, -34], [-30, 96], [-62, 96]], P.light) + hair("M-62,96L-40,-34L40,-34", P.hi) + poly([[-40, -34], [-28, -42], [28, -42], [40, -34], [28, -26], [-28, -26]], P.light) + poly([[-22, -34], [0, -39], [22, -34], [0, -29]], P.cut) + r(-62, 90, 124, 2, P.hi))],
	"rail-walkway": [512, 384, (P) => times(4, (i) => at(i * 128, 0, poly([[0, 318], [8, 318], [68, 362], [60, 362]], P.dark) + poly([[128, 318], [120, 318], [60, 362], [68, 362]], P.base) + hair("M120,318L60,362", P.hi, 1.5) + poly([[48, 366], [54, 354], [74, 354], [80, 366]], P.light) + at(64, 361, dot(P, 4))))
		+ bar(P, 0, 296, 512, 22) + bar(P, 0, 362, 512, 12) + times(32, (i) => poly([[i * 16 + 3, 312], [i * 16 + 8, 302], [i * 16 + 11, 302], [i * 16 + 6, 312]], P.light))
		+ [118, 206].map((y) => bar(P, 0, y, 512, 7)).join("") + r(0, 272, 512, 24, P.deep) + r(0, 272, 512, 2, P.hi) + times(16, (i) => r(i * 32 + 15, 280, 2, 8, P.base))
		+ poly([[244, 30], [256, 30], [256, 296], [234, 296]], P.light) + poly([[256, 30], [268, 30], [278, 296], [256, 296]], P.dark) + hair("M244,40L234,296M256,40L256,296", P.hi, 1.5) + poly([[278, 296], [277, 250], [306, 296]], P.base) + poly([[234, 296], [235, 250], [206, 296]], P.light)
		+ bar(P, 0, 18, 512, 16) + r(0, 38, 512, 3, P.base) + poly([[232, 12], [280, 12], [272, 46], [240, 46]], P.base) + poly([[256, 12], [280, 12], [272, 46], [256, 46]], P.dark) + hair("M240,46L232,12L280,12", P.hi) + [121.5, 209.5].map((y) => at(256, y, poly([[-20, 0], [0, -11], [20, 0], [0, 11]], P.deep) + hair("M-20,0L0,-11L20,0", P.hi, 1.5) + dot(P, 4))).join("") + at(256, 27, dot(P, 5))],
	"rail-railroad": [512, 320, (P) => times(4, (i) => at(i * 128 + 64, 0, poly([[-26, 20], [-20, 10], [20, 10], [26, 20], [26, 300], [20, 310], [-20, 310], [-26, 300]], P.dark) + poly([[-26, 20], [-20, 10], [-12, 20], [-12, 300], [-20, 310], [-26, 300]], P.base) + hair("M-25,300L-25,20L-20,11L20,11", P.hi, 1.5) + r(8, 124, 2, 72, P.cut) + r(14, 136, 2, 48, P.cut)))
		+ [82, 238].map((y) => times(4, (i) => at(i * 128 + 64, y, poly([[-36, -30], [-30, -36], [30, -36], [36, -30], [36, 30], [30, 36], [-30, 36], [-36, 30]], P.deep) + hair("M-36,30L-36,-30L-30,-36L30,-36", P.light, 1.5) + [[-26, -27], [26, 27], [26, -27], [-26, 27]].map(([a, b]) => at(a, b, dot(P, 5))).join("")))
			+ r(0, y - 18, 512, 36, P.dark) + r(0, y - 18, 512, 2, P.hi) + r(0, y + 16, 512, 2, P.cut) + r(0, y - 9, 512, 18, P.light) + r(0, y + 2, 512, 7, P.base) + r(0, y - 9, 512, 2, P.hi) + r(0, y + 9, 512, 3, P.cut)
			+ at(256, y, poly([[-26, -22], [26, -22], [22, -12], [-22, -12]], P.base) + poly([[-22, 12], [22, 12], [26, 22], [-26, 22]], P.base) + hair("M-26,-22L26,-22M-22,12L22,12", P.hi, 1.5) + r(-1, -9, 2, 18, P.cut) + [-14, 14].map((x) => at(x, -17, dot(P, 3)) + at(x, 17, dot(P, 3))).join(""))).join("")],
	"rail-minecart": [512, 256, (P) => plank(P, 62, 62, -114, 106, -3) + plank(P, 190, 48, -102, 114, 4) + plank(P, 316, 70, -116, 104, 1) + plank(P, 446, 54, -104, 112, -5)
		+ [76, 180].map((y) => [62, 190, 316, 446].map((x) => poly([[x - 16, y - 18], [x + 12, y - 18], [x + 16, y + 18], [x - 12, y + 18]], P.deep) + hair(`M${x - 12},${y + 18}L${x - 16},${y - 18}L${x + 12},${y - 18}`, P.light, 1.5)).join("") + bar(P, 0, y - 8, 512, 16) + r(0, y + 8, 512, 2, P.cut)
			+ [62, 190, 316, 446].map((x) => at(x, y, poly([[-9, -14], [0, -18], [9, -14], [5, 0], [-5, 0]], P.light) + poly([[0, -18], [9, -14], [5, 0], [0, 0]], P.dark))).join("")).join("")],
	"claw-2": [424, 704, (P) => at(212, 320, claw(base2(P), digit2(P), CLAW.two))],
	"claw-2-base": [288, 636, base2, true],
	"claw-2-base-short": [288, 288, jaw2, true],
	"claw-2-digit-right": [256, 564, digit2, true],
	"claw-2-digit-left": [256, 564, (P) => mirror(digit2(P)), true],
	"claw-3": [448, 704, (P) => at(224, 320, claw(base3(P), digit3(P), CLAW.three) + at(...CLAW.middle, digitMiddle(P)))],
	"claw-3-base": [264, 636, base3, true],
	"claw-3-digit-right": [300, 568, digit3, true],
	"claw-3-digit-left": [300, 568, (P) => mirror(digit3(P)), true],
	"claw-3-digit-middle": [56, 532, digitMiddle, true],
	"pulley": [768, 1024, (P) => at(384, 256, mount(P) + at(-PULLEY.cable, 0, cable(P, 10)) + at(PULLEY.cable, 0, cable(P, 24)) + wheel(P)) + at(384 - PULLEY.cable - 224, 390, car(P)) + at(384 + PULLEY.cable - 66, 620, weight(P))],
	"pulley-mount": [400, 500, mount, true],
	"pulley-wheel": [384, 384, wheel, true],
	"pulley-cable": [48, 128, (P) => at(24, 0, cable(P, 8))],
	"pulley-car": [448, 640, car],
	"pulley-counterweight": [132, 312, weight],
	"chain-thin": [32, LENGTH, (P) => at(16, 0, chain(P, 8))],
	"chain-thick": [64, LENGTH, (P) => at(32, 0, chain(P, 16))],
	"chain-very-thick": [120, LENGTH, (P) => at(60, 0, chain(P, 32))],
	"rope-thin": [24, LENGTH, (P) => at(12, 0, rope(P, 8))],
	"rope-thick": [48, LENGTH, (P) => at(24, 0, rope(P, 16))],
	"rope-very-thick": [88, LENGTH, (P) => at(44, 0, rope(P, 32))],
	"steel-cable-thin": [16, LENGTH, (P) => at(8, 0, steelCable(P, 5, 8))],
	"steel-cable-thick": [32, LENGTH, (P) => at(16, 0, steelCable(P, 12, 16))],
	"steel-cable-very-thick": [64, LENGTH, (P) => at(32, 0, steelCable(P, 26, 32))],
	"belt-thin": [32, LENGTH, (P) => at(16, 0, belt(P, 14, 16))],
	"belt-thick": [60, LENGTH, (P) => at(30, 0, belt(P, 28, 32))],
	"belt-very-thick": [116, LENGTH, (P) => at(58, 0, belt(P, 56, 48))],
	"rack-thin": [RACK.width, 76, (P) => rack(P, 22)],
	"rack-thick": [RACK.width, 100, (P) => rack(P, 46)],
	"rack-very-thick": [RACK.width, 144, (P) => rack(P, 90)],
	"billboard-texture": [512, 512, (P) => brushed(P, 512, 512)],
	...boards("billboard", nameplate, roundPlate),
	"billboard-border-texture": [512, 256, (P) => beamedTexture(P, 32)],
	...boards("billboard-border", beamed, flange),
	"billboard-rough-texture": [512, 512, roughTexture],
	...boards("billboard-rough", roughly("plate", nameplate), roughly("round-plate", roundPlate, true)),
	"billboard-rough-border-texture": [512, 256, (P) => roughBeamedTexture(P, 32)],
	...boards("billboard-rough-border", roughly("beamed", beamed), roughly("flange", flange, true)),
	...Object.fromEntries(Object.entries({ small: 64, medium: 128, large: 256 }).flatMap(([size, s]) => [1, 2, 3].map((k) => [`bullet-hole-${size}-${k}`, [s, s, (P) => bulletHole(P, s / 6.4, 40 + k * 7 + s), true]]))),
	"bullet-dent": [128, 128, (P) => bulletDent(P, 20, 91), true],
	"bullet-graze": [256, 96, (P) => bulletGraze(P, 17), true],
	...Object.fromEntries(Object.entries({ small: 96, medium: 192, large: 384 }).flatMap(([size, s]) => [1, 2, 3].map((k) => [`scratch-${size}-${k}`, [s, s / 3, (P) => scratches(P, s, 20 + k * 9 + s), true]]))),
	"scratch-claws": [256, 256, clawMarks, true],
	"scratch-scuff": [256, 128, scuff, true],
	...Object.fromEntries(Object.entries({ small: 96, medium: 192, large: 384 }).flatMap(([size, s]) => [1, 2, 3].map((k) => [`burn-${size}-${k}`, [s, s, (P) => burn(P, s / 2, 30 + k * 11 + s), true]]))),
	"burn-streak": [512, 192, burnStreak, true],
	"burn-runs": [256, 256, burnRuns],
	"girder": [512, 176, (P) => girder(P, 176, 36)],
	"pole": [128, 40, (P) => bar(P, 0, 0, 128, 40) + r(0, 9, 128, 5, P.light) + r(0, 37, 128, 3, P.deep)],
	// The main menu's boards. The wear is seeded by the size, so a few pixels' difference gives each its own damage.
	"menu-title": [1020, 396, (P) => roughly("beamed", beamed)(P, 1020, 396, 38), true],
	...Object.fromEntries([1, 2, 3, 4, 5].map((k) => { const w = 808 + k * 4; return [`menu-board-${k}`, [w, 200, (P) => roughly("beamed", beamed)(P, w, 200, 24), true]]; })),
};

// The spritesheet: a column per finish, tallest pieces first, with a gap so that neighbours never bleed in.
const COLUMN = 2048, GAP = 4, tmp = fs.mkdtempSync(path.join(os.tmpdir(), "ui-parts-")), sheet = path.join(OUT, "spritesheet.png"), page = path.join(tmp, "sheet.html");
let html = "<style>*{margin:0}svg{position:absolute}</style>", H = 0, x = 0, y = 0;
const crops = [], rects = Object.fromEntries(Object.keys(FINISHES).map((finish) => [finish, {}]));
for (const [name, [w, h, draw, middle]] of Object.entries(PARTS).sort((a, b) => b[1][1] - a[1][1])) {
	if (w > 1024 || h > 1024) throw new Error(`${name} is ${w} x ${h}: Roblox shrinks images over 1024`);
	if (x + w > COLUMN) [x, y] = [0, H + GAP];
	Object.entries(FINISHES).forEach(([finish, P], i) => {
		html += `<svg style="left:${i * COLUMN + x}px;top:${y}px" width="${w}" height="${h}" viewBox="${middle ? `${-w / 2} ${-h / 2}` : "0 0"} ${w} ${h}">${draw(P)}</svg>`;
		crops.push({ file: path.join(OUT, finish, name + ".png"), at: `${w}:${h}:${i * COLUMN + x}:${y}` });
		rects[finish][name] = { x: i * COLUMN + x, y, w, h };
	});
	x += w + GAP;
	H = Math.max(H, y + h);
}
// shortcut: one sheet for everything, past Roblox's 4096 px; split it if the game is to load a sheet, not the separate PNGs.
if (H > 16384) throw new Error(`the spritesheet is ${H} px tall: Chrome's screenshots stop at 16384`);
fs.writeFileSync(page, html);
fs.writeFileSync(path.join(OUT, "spritesheet.json"), JSON.stringify(rects, null, "\t"));
execFileSync(BROWSER, ["--headless", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1", "--default-background-color=00000000",
	`--user-data-dir=${path.join(tmp, "profile")}`, `--window-size=${COLUMN * 2},${H}`, `--screenshot=${sheet}`, pathToFileURL(page).href], { stdio: "ignore" });
for (const finish of Object.keys(FINISHES)) fs.mkdirSync(path.join(OUT, finish), { recursive: true });
for (let from = 0; from < crops.length; from += 80) { // in batches: Windows cuts command lines off at 32767 characters
	const some = crops.slice(from, from + 80);
	execFileSync("ffmpeg", ["-v", "error", "-y", "-i", sheet, "-filter_complex",
		`[0]split=${some.length}${some.map((_, i) => `[s${i}]`).join("")};` + some.map((k, i) => `[s${i}]crop=${k.at}[o${i}]`).join(";"),
		...some.flatMap((k, i) => ["-map", `[o${i}]`, "-frames:v", "1", "-update", "1", k.file])]);
}

// What src/client/MenuArt.luau needs, in one folder for Studio's Bulk Import.
const MENU = ["menu-title", ...[1, 2, 3, 4, 5].map((k) => `menu-board-${k}`), "girder", "pole", "steel-cable-very-thick", "steel-cable-thick", "screw-phillips", "gear-heavy-small", "claw-2-base-short", "claw-2-digit-left", "claw-2-digit-right", "billboard-square-small", "billboard-rough-border-rectangle-small"];
fs.mkdirSync(path.join(OUT, "upload-menu"), { recursive: true });
for (const name of MENU) fs.copyFileSync(path.join(OUT, "grey", name + ".png"), path.join(OUT, "upload-menu", name + ".png"));

// The preview: the PNGs themselves, moved the way the game would move them. S is its scale.
const S = 0.42, px = (v) => `${n(v * S)}px`;
const preview = (finish) => {
	const src = (name) => `data:image/png;base64,${fs.readFileSync(path.join(OUT, finish, name + ".png")).toString("base64")}`;
	const img = (name, x, y, style = "") => { const [w, h] = PARTS[name]; return `<img alt="" src="${src(name)}" style="left:${px(x - w / 2)};top:${px(y - h / 2)};width:${px(w)};${style}">`; };
	const box = (title, w, h, body) => `<figure><div class="box" style="width:${px(w)};height:${px(h)}">${body}</div><figcaption>${title}</figcaption></figure>`;
	const spin = (teeth, way, start = 0) => `--from:${start}deg;--to:${start + way * 360}deg;animation:spin ${teeth * 0.5}s linear infinite`;
	const far = (a, b) => ((GEARS[a] + GEARS[b]) * MODULE) / 2;
	const L = [520, 520], M = [520 + far("gear-large", "gear-medium"), 520], lean = 75, T = xy((lean / 360) * TAU, far("gear-medium", "gear-small")).map((v, i) => v + M[i]);
	// The small gear starts turned so that its gap meets the medium one's tooth.
	const mesh = lean + 180 - (360 / 16) * (0.5 - (lean - 180 / 26) / (360 / 26));
	const gears = (kind) => img(kind + "-large", ...L, spin(40, 1)) + img(kind + "-medium", ...M, spin(26, -1, 180 / 26)) + img(kind + "-small", ...T, spin(16, 1, mesh));
	const swing = (name, [x, y], open, side) => img(name, 400 + side * x, 330 + y, `--from:0deg;--to:${-side * open}deg;animation:spin 1.6s ease-in-out infinite alternate`);
	const claws = box("claw-2 (opens at the knuckles)", 800, 740, swing("claw-2-digit-left", CLAW.two, 34, -1) + swing("claw-2-digit-right", CLAW.two, 34, 1) + img("claw-2-base", 400, 330))
		+ box("claw-3", 800, 740, swing("claw-3-digit-left", CLAW.three, 34, -1) + swing("claw-3-digit-right", CLAW.three, 34, 1) + img("claw-3-base", 400, 330) + img("claw-3-digit-middle", 400, 330 + CLAW.middle[1], "animation:reach 1.6s ease-in-out infinite alternate"));
	const cableX = (side) => 384 + side * PULLEY.cable, travel = 150;
	const hang = (name, side, y, move) => { const [w, h] = PARTS[name]; return `<div class="hang" style="--move:${px(move)}"><i style="left:${px(cableX(side) - 24)};width:${px(48)};top:${px(y - 1024)};height:${px(1024 + 20)};background:url(${src("pulley-cable")}) 0 100%/100% auto"></i><img alt="" src="${src(name)}" style="left:${px(cableX(side) - w / 2)};top:${px(y)};width:${px(w)}"></div>`; };
	const lift = box("pulley (wheel turns as the car rises)", 768, 1240, img("pulley-mount", 384, 260) + `<div class="shaft" style="top:${px(260)};height:${px(980)}">${hang("pulley-car", -1, 330, -travel)}${hang("pulley-counterweight", 1, 300, travel)}</div>`
		+ img("pulley-wheel", 384, 260, `--from:0deg;--to:${n((travel / PULLEY.cable) * 57.296)}deg;animation:spin 3s ease-in-out infinite alternate`));
	const rails = ["rail-walkway", "rail-railroad", "rail-minecart"].map((name) => { const [w, h] = PARTS[name]; return box(name, 1700, h, `<i class="slide" style="inset:0;--move:${px(-w)};background:url(${src(name)}) 0 0/${px(w)} auto"></i>`); }).join("");
	const small = Object.keys(PARTS).filter((k) => /^(bolt|screw|nut|washer|rivet|wing)/.test(k)).map((name) => { const [w, h] = PARTS[name]; return box(name, w, 448, img(name, w / 2, 224, /head|phillips|slotted|^nut/.test(name) ? "--from:0deg;--to:180deg;animation:spin 2.4s ease-in-out infinite alternate" : "")); }).join("");
	const roll = (GEARS["gear-small"] * MODULE) / 2, above = 220 + roll - RACK.pitch;
	const racks = ["rack-thin", "rack-thick", "rack-very-thick"].map((name, i) => { const [w, h] = PARTS[name], top = i ? 0 : above; return box(name + (i ? "" : " (the gear rolls along it)"), 1700, h + top, `<i class="slide" style="left:0;right:0;bottom:0;height:${px(h)};--move:${px(-w)};animation-duration:${(8 * RACK.teeth) / GEARS["gear-small"]}s;background:url(${src(name)}) 0 0/${px(w)} auto"></i>` + (i ? "" : img("gear-small", (w / RACK.teeth) * 8, 220, spin(16, 1)))); }).join("");
	const lines = Object.keys(PARTS).filter((k) => /^(chain|rope|steel|belt)/.test(k)).map((name) => { const [w] = PARTS[name]; return box(name, 380, 760, `<i class="slide down" style="top:0;bottom:0;left:0;width:${w}px;background:url(${src(name)})"></i>`); }).join("");
	const signs = ["billboard", "billboard-border", "billboard-rough", "billboard-rough-border"].map((kind) => box(kind + "-texture (repeated)", 1700, PARTS[kind + "-texture"][1], `<i style="inset:0;background:url(${src(kind + "-texture")}) 0 0/${px(512)} auto"></i>`)
		+ ["square", "rectangle", "circle"].map((shape) => `<div class="row">${Object.keys(BOARDS).map((size) => { const name = `${kind}-${shape}-${size}`, [w, h] = PARTS[name]; return box(name, w, h, img(name, w / 2, h / 2)); }).join("")}</div>`).join("")).join("");
	const stamps = { "burn-large-1": [250, 240], "burn-medium-2": [590, 180], "burn-streak": [470, 610], "burn-runs": [600, 170], "scratch-claws": [560, 400], "scratch-large-1": [270, 470], "scratch-medium-2": [430, 110], "scratch-scuff": [190, 640], "bullet-hole-large-1": [250, 240], "bullet-hole-medium-2": [590, 180], "bullet-hole-small-1": [390, 330], "bullet-hole-small-3": [130, 390], "bullet-graze": [400, 560] };
	const marks = (kind) => `<div class="row">${Object.keys(PARTS).filter((k) => k.startsWith(kind + "-")).map((name) => { const [w, h] = PARTS[name]; return box(name, Math.max(w, 330), h, img(name, w / 2, h / 2)); }).join("")}</div>`;
	const shot = box("the marks below, stamped on a clean board", 768, 768, img("billboard-border-square-large", 384, 384) + Object.entries(stamps).map(([name, spot]) => img(name, ...spot)).join("")) + ["bullet", "scratch", "burn"].map(marks).join("");
	return `<section class="${finish}"><h2>${finish}</h2>${box("gear-large, gear-medium, gear-small (one tooth size, so they mesh)", 1730, 1240, gears("gear"))}${box("gear-heavy-large, gear-heavy-medium, gear-heavy-small (they mesh with the others too)", 1730, 1240, gears("gear-heavy"))}<div class="row">${small}</div>${rails}${racks}<div class="row">${claws}</div>${lift}<h3>Chains, ropes, cables and belts, full size</h3><div class="row">${lines}</div><h3>Billboards</h3>${signs}<h3>Bullet holes, scratches and burns</h3>${shot}</section>`;
};
fs.writeFileSync(path.join(OUT, "preview.html"), `<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width"><title>Telhi UI parts</title><style>
body{margin:0;padding:24px;background:#15181b;color:#dde2e6;font:14px system-ui,sans-serif}.grey,body:has(#swap:checked) .black{background:#1f2428;color:#dde2e6}.black,body:has(#swap:checked) .grey{background:#cfd5d9;color:#15181b}
main{display:flex;flex-wrap:wrap;gap:40px}section{width:${px(1730)};max-width:calc(100% - 48px);padding:8px 24px}h2{margin:16px 0;font-size:20px;text-transform:capitalize}.row{display:flex;flex-wrap:wrap;gap:12px}
figure{margin:0 0 24px}figcaption{margin-top:6px}.box{position:relative;overflow:hidden;max-width:100%}.box img,.box i{position:absolute}label{margin-right:16px}
.shaft{position:absolute;left:0;right:0;overflow:hidden}.hang{position:absolute;inset:0;animation:move 3s ease-in-out infinite alternate}.box .slide{animation:slide 4s linear infinite}.box .down{animation-name:down}
@keyframes spin{from{rotate:var(--from)}to{rotate:var(--to)}}@keyframes reach{to{scale:1 .72}}@keyframes move{to{translate:0 var(--move)}}@keyframes down{to{background-position-y:${LENGTH}px}}@keyframes slide{to{background-position-x:var(--move)}}
@media(prefers-reduced-motion){*{animation-play-state:paused!important}}
</style><h1>UI parts</h1><label><input type="checkbox" id="swap"> swap the backgrounds</label>
<main>${Object.keys(FINISHES).map(preview).join("")}</main></html>`);
console.log(`${crops.length} images, preview.html and a spritesheet ${COLUMN * 2} x ${H} in ${OUT}`);
