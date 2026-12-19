// Draws the ability and passive icons: one SVG per name in src/shared/Heroes.luau (its `art`, else its `name`), shot
// with headless Chrome onto one transparent sheet and cut into 256px PNGs by ffmpeg. No background: the game puts the
// ability's type color (AbilityText.TYPES) behind it.
// Usage: node tools/ability-icons.js   ->  assets/icons/<name>.png   (then see src/shared/AbilityArt.luau)
const fs = require("fs"), os = require("os"), path = require("path");
const { execFileSync } = require("child_process");
const { pathToFileURL } = require("url");
const ROOT = path.dirname(__dirname), OUT = path.join(ROOT, "assets", "icons"), SIZE = 256, COLS = 8;
const BROWSER = "C:/Program Files/Google/Chrome/Application/chrome.exe";

// Everything is drawn on a 100 x 100 square; shapes get a thick ink outline from the sheet's <g>.
const INK = "#281e14", CREAM = "#fff6e0", GOLD = "#ffd23f", ORANGE = "#ff8a2a", STEEL = "#c3ced6", DARK = "#5c6670";
const BROWN = "#9a6538", ANT = "#7a4230", GREEN = "#a6e04a", CYAN = "#9be8ff", RED = "#e2412f", FUR = "#b98a5e";
const p = (d, fill = CREAM, more = "") => `<path d="${d}" fill="${fill}" ${more}/>`;
const line = (d, color = CREAM, w = 5) => `<path d="${d}" fill="none" stroke="${INK}" stroke-width="${w + 5}"/><path d="${d}" fill="none" stroke="${color}" stroke-width="${w}"/>`;
const ink = (d, w = 3) => `<path d="${d}" fill="none" stroke-width="${w}"/>`;
const c = (x, y, r, fill = CREAM, more = "") => `<circle cx="${x}" cy="${y}" r="${r}" fill="${fill}" ${more}/>`;
const e = (x, y, rx, ry, fill = CREAM, rot = 0) => `<ellipse cx="${x}" cy="${y}" rx="${rx}" ry="${ry}" fill="${fill}" transform="rotate(${rot} ${x} ${y})"/>`;
const r = (x, y, w, h, fill = CREAM, rx = 2) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" rx="${rx}" fill="${fill}"/>`;
const at = (x, y, s, rot, body) => `<g transform="translate(${x} ${y}) rotate(${rot}) scale(${s})">${body}</g>`;
const flip = (body) => body + `<g transform="scale(-1 1)">${body}</g>`; // mirrored about x = 0
const star = (x, y, n, out, inn, fill = GOLD) => p("M" + Array.from({ length: n * 2 }, (_, i) => {
	const a = (i * Math.PI) / n - Math.PI / 2, d = i % 2 ? inn : out;
	return `${(x + d * Math.cos(a)).toFixed(1)},${(y + d * Math.sin(a)).toFixed(1)}`;
}).join("L") + "Z", fill);

// Pieces, centred on 0,0.
const antHead = (fill = ANT) => flip(line("M6,-16Q12,-32 25,-30", fill, 3) + p("M5,14Q18,18 14,29Q10,35 2,32Q8,26 3,19Z", CREAM)) + p("M0,-21C17,-21 23,-8 19,5C16,15 9,20 0,20C-9,20 -16,15 -19,5C-23,-8 -17,-21 0,-21Z", fill) + flip(e(10, -3, 5, 7, CREAM, 15) + c(9, -2, 1.5, INK));
const crown = (fill = GOLD) => p("M-22,12L-26,-12L-12,-1L0,-19L12,-1L26,-12L22,12Z", fill) + c(0, 3, 4, RED);
const bee = () => e(-6, -17, 8, 16, CYAN, -25) + e(6, -17, 8, 16, CYAN, 15) + p("M-20,-3L-34,1L-20,7Z", INK) + e(0, 2, 23, 14, GOLD) + p("M-9,-11Q-4,2 -9,15L-2,16Q3,2 -2,-12Z", INK) + p("M6,-11.500Q11,2 6,15L11,13Q16,2 11,-10Z", INK) + c(21, 0, 9, DARK) + c(24, -2, 2.500, CREAM) + ink("M24,-8Q28,-18 35,-16");
const sword = () => p("M-5,18L-5,-34L0,-44L5,-34L5,18Z", STEEL) + ink("M0,-32L0,14", 2) + r(-14, 17, 28, 7, GOLD) + r(-4, 24, 8, 14, BROWN) + c(0, 41, 5, GOLD);
const rifle = () => r(-3, -42, 6, 44, STEEL) + r(-6, -20, 12, 26, BROWN) + p("M-6,4L6,4L11,36L-5,38Z", BROWN) + r(5, -8, 6, 9, DARK);
const flame = (a = ORANGE, b = GOLD) => p("M0,-36C5,-20 22,-12 20,9C19,24 9,30 0,30C-11,30 -21,22 -20,8C-19,-1 -13,-6 -12,-16C-7,-12 -6,-8 -5,-5C0,-13 2,-22 0,-36Z", a) + p("M1,-5C3,4 11,8 10,17C9,24 5,27 0,27C-7,27 -10,22 -10,16C-9,9 -1,6 1,-5Z", b);
const bolt = (fill = CYAN) => p("M8,-44L-20,6L-3,6L-10,44L22,-10L4,-10L20,-44Z", fill);
const fist = (fill = CREAM) => p("M-22,-14Q-22,-24 -12,-24L14,-24Q24,-22 24,-10L24,8Q22,22 8,22L-12,22Q-22,20 -22,8Z", fill) + ink("M24,-11L3,-11M24,0L3,0M22,11L3,11") + p("M-14,-24Q-2,-28 2,-16L3,4Q0,11 -7,8L-9,-4Z", fill);
const shield = (fill = STEEL) => p("M0,-36Q16,-26 32,-27Q34,16 0,38Q-34,16 -32,-27Q-16,-26 0,-36Z", fill);
const shell = (fill = DARK) => p("M-9,14L-9,-6Q-8,-20 0,-28Q8,-20 9,-6L9,14Z", fill) + r(-9, 6, 18, 5, GOLD, 0) + p("M-9,14L-15,25L-4,20L4,20L15,25L9,14Z", RED);
const wing = (fill = CREAM) => p("M4,14C10,-12 28,-32 46,-32C47,-24 44,-18 40,-14C42,-10 39,-4 33,-2C33,4 28,8 22,9C19,15 10,20 4,14Z", fill) + ink("M14,8Q24,-8 37,-19M21,9Q27,2 32,-2", 2.500);
const hammer = () => r(-4, -10, 8, 52, BROWN) + p("M-27,-34L27,-34L30,-29L30,-12L27,-7L-27,-7L-30,-12L-30,-29Z", STEEL) + ink("M-17,-34L-17,-7M17,-34L17,-7");
const speed = (...ys) => ys.map(([y, x0, x1]) => line(`M${x0},${y}L${x1},${y}`)).join("");
const ground = (y = 82, fill = BROWN) => p(`M4,${y + 12}Q8,${y} 26,${y + 2}Q50,${y - 5} 74,${y + 2}Q92,${y} 96,${y + 12}Z`, fill);
const ant = (fill = ANT) => ink("M-5,0L-13,-11M0,0L0,-13M5,0L12,-11M-5,0L-13,11M0,0L0,13M5,0L12,11M18,-3L25,-9M18,3L25,9", 2.500) + e(-13, 0, 10, 7, fill) + c(1, 0, 5, fill) + c(13, 0, 7, fill);

const ART = {
	// Offensive
	"Horn Charge": speed([34, 5, 24], [52, 3, 18], [70, 7, 26]) + p("M30,80Q22,50 42,42Q58,36 66,48Q82,44 80,16Q98,38 86,60Q78,72 69,72Q64,86 46,87Z", "#6ea84a") + p("M62,48Q60,36 68,26Q72,40 70,48Z", "#6ea84a") + c(58, 60, 6) + c(60, 60, 2, INK) + ink("M34,74Q42,62 40,46"),
	"Blade Whirl": [0, 120, 240].map((a) => at(50, 50, 1, a, p("M-4,-8Q-2,-38 34,-38Q44,-24 36,-4Q30,-22 12,-18Q6,-16 4,-4Z", a ? GREEN : CREAM) + ink("M6,-16Q16,-29 33,-28", 2))).join("") + c(50, 50, 9, GOLD),
	"Firefly Flare": [0, 45, 90, 135, 180, 225, 270, 315].map((a) => at(50, 66, 1, a, line("M0,-27L0,-33", GOLD, 4))).join("") + e(32, 40, 10, 22, CYAN, 55) + e(68, 40, 10, 22, CYAN, -55) + ink("M45,16Q40,6 32,7M55,16Q60,6 68,7") + e(50, 66, 16, 21, GOLD) + ink("M36,60Q50,66 64,60M37,73Q50,79 63,73") + e(50, 38, 12, 13, DARK) + c(50, 20, 9, RED) + c(46, 19, 2) + c(54, 19, 2),
	"Dung Roll": line("M10,26Q22,10 42,9", CREAM, 4) + line("M7,44Q9,36 13,33", CREAM, 4) + c(56, 50, 33, BROWN) + ink("M36,40Q44,28 56,30M60,44Q72,42 78,52M42,60Q50,72 64,70M50,48L52,50M70,32L72,34") + p("M4,90Q4,66 20,66Q36,68 36,90Z", DARK) + ink("M20,67L20,89M30,76L40,69M33,84L46,82") + ground(86, GREEN),
	"Acid Bomb": p("M41,12L59,12L59,34Q82,44 80,66Q76,90 50,90Q24,90 20,66Q18,44 41,34Z", CYAN) + p("M24,58Q36,50 50,58Q64,66 77,57Q80,86 50,87Q20,86 24,58Z", GREEN) + r(37, 8, 26, 9, BROWN) + c(40, 72, 5, CREAM) + c(58, 76, 4, CREAM) + c(56, 46, 3.500, GREEN) + c(82, 24, 5, GREEN) + c(16, 32, 6, GREEN),
	"Mandible Sweep": at(50, 60, 1, 0, flip(p("M5,16Q36,12 36,-18Q35,-38 12,-50Q22,-34 18,-28L9,-29L17,-18Q18,-9 13,-8L5,-9L10,0Q8,4 4,4Z", "#b5622f")) + p("M-16,30Q-18,4 0,3Q18,4 16,30Z", "#7c2d22") + flip(c(8, 16, 3.500))) + line("M5,82Q50,106 95,82", CREAM, 4),
	"Barrage": at(27, 34, 0.9, 155, shell(STEEL)) + at(73, 28, 0.9, 155, shell(STEEL)) + at(52, 58, 1.150, 155, shell()) + line("M38,8L41,16M62,4L65,10M86,5L88,9", CREAM, 3) + star(30, 88, 8, 13, 6, ORANGE) + star(78, 84, 8, 15, 7, GOLD),
	"Smash": star(50, 58, 13, 42, 26, ORANGE) + at(54, 42, 0.950, 180, hammer()) + ground(82) + ink("M50,82L44,90L50,95M60,84L70,92M38,84L28,92", 2.500),
	"Load Armor Piercing": p("M60,6L78,6L78,94L60,94L60,64L68,58L60,50L67,42L60,36Z", STEEL) + p("M4,36L36,36Q62,40 92,50Q62,60 36,64L4,64Z", GOLD) + p("M36,36Q62,40 92,50Q62,60 36,64Z", DARK) + ink("M12,36L12,64") + line("M84,30L92,22M86,70L94,78", CREAM, 3),
	"Load High Explosive": star(50, 40, 12, 40, 25, ORANGE) + star(50, 40, 10, 27, 17, GOLD) + p("M34,90L34,50Q35,32 50,24Q65,32 66,50L66,90Z", RED) + r(31, 80, 38, 13, GOLD) + r(34, 54, 32, 8, CREAM, 0),
	"Moonbeam": p("M28,52L72,52L90,96L10,96Z", "#fff1a8", 'opacity="0.9"') + p("M60,6Q30,8 28,36Q30,64 62,64Q76,62 82,52Q56,56 50,36Q48,18 60,6Z", CREAM) + star(76, 24, 4, 12, 4) + star(18, 22, 4, 8, 3) + ink("M40,72L36,90M60,72L64,90", 2.500),
	"Descent": p("M50,96Q22,90 24,64Q26,44 36,34L36,14L46,24L54,4L60,22L70,10L68,34Q78,48 76,66Q76,90 50,96Z", ORANGE) + p("M50,90Q32,86 34,66Q36,52 44,46L50,32L57,46Q66,54 66,66Q66,86 50,90Z", GOLD) + at(50, 68, 0.620, 180, flip(wing(RED)) + e(0, 2, 8, 20, DARK)) + line("M10,40L16,58M90,40L84,58", CREAM, 4),
	"Firebomb": at(70, 23, 0.550, 20, flame()) + line("M56,38Q60,28 67,32", FUR, 3) + c(44, 63, 30, DARK) + at(51, 37, 1, 32, r(-9, -6, 18, 10, STEEL)) + p("M24,62Q26,47 38,43Q30,52 31,64Z", CREAM) + at(47, 68, 0.450, 0, flame()),
	"Burning Wall": at(20, 44, 0.850, 0, flame()) + at(80, 44, 0.850, 0, flame()) + at(50, 40, 1.100, 0, flame()) + r(4, 66, 92, 28, "#8e4a3a") + ink("M4,80L96,80M28,66L28,80M58,66L58,80M84,66L84,80M16,80L16,94M44,80L44,94M72,80L72,94"),
	"Jab": star(72, 42, 10, 27, 14) + p("M2,64L30,46L42,70L12,92Z", GOLD) + ink("M10,60L21,84M20,53L32,78") + at(52, 50, 1.050, -22, fist(DARK)),
	"Rumblebee Special": speed([28, 4, 22], [52, 2, 14], [76, 6, 26]) + star(84, 54, 9, 17, 8, ORANGE) + at(48, 54, 1.150, 0, bee()) + at(80, 66, 0.450, 0, fist(DARK)),
	"Slam": [[50, 60, 0.750, 0], [18, 58, 0.550, 18], [82, 58, 0.550, -18]].map(([x, y, s, a]) => at(x, y, s, a, bolt())).join("") + at(50, 32, 1.050, 90, fist(GOLD)) + ground(84, DARK) + ink("M50,84L44,95M66,85L74,94M32,86L24,94", 2.500),
	"Royal Lariat": line("M8,70Q2,20 50,10Q84,8 94,34", CYAN, 4) + p("M8,88Q12,60 38,58Q44,42 62,44Q72,46 72,60L84,36L96,44L82,82Q74,92 60,88Q36,96 8,88Z", GOLD) + ink("M40,60Q48,64 46,74M70,62Q70,70 62,74") + at(86, 34, 0.550, 24, fist(DARK)) + at(34, 34, 0.500, 20, bolt()),
	"Flying Thunder God": at(50, 46, 1, 0, flip(wing())) + at(50, 52, 1.050, 8, bolt(GOLD)) + star(18, 78, 4, 10, 4, CYAN) + star(84, 76, 4, 12, 4, CYAN),
	"Kingswrath": star(50, 54, 14, 48, 35, ORANGE) + at(50, 62, 1.150, 0, antHead("#4a3150")) + p("M34,50L48,56M66,50L52,56", "none", 'stroke-width="6"') + at(50, 27, 0.850, 0, crown()),
	"Sovereign Gale": line("M34,30Q60,34 74,24Q84,12 72,9Q62,10 66,19", CREAM, 5) + line("M34,50Q66,56 86,46Q97,34 86,30Q78,30 79,38", CYAN, 5) + line("M34,70Q58,68 70,76Q78,88 66,92Q56,90 60,82", CREAM, 5) + at(24, 50, 1, 0, sword()),
	"Fierce Wings": at(50, 54, 1.050, 0, flip(p("M4,16C6,-14 16,-22 24,-42C30,-34 30,-28 30,-24C36,-28 40,-34 41,-40C50,-22 44,-12 40,-6C44,-6 46,-8 47,-9C46,12 22,28 4,16Z", ORANGE) + p("M8,13C12,-4 22,-10 27,-20C30,-12 29,-8 28,-5C34,-8 35,-10 36,-12C36,4 22,16 8,13Z", GOLD)) + e(0, 8, 7, 25, RED) + c(0, -20, 8, DARK)),
	"Brawler": star(50, 40, 9, 24, 11) + at(26, 58, 0.950, 12, fist(GOLD)) + `<g transform="translate(100 0) scale(-1 1)">${at(26, 58, 0.950, 12, fist(CREAM))}</g>` + line("M50,8L50,14M26,16L31,22M74,16L69,22", CREAM, 4),
	"Violent Landing": line("M28,6L28,30M50,2L50,14M72,6L72,30", CREAM, 4) + star(50, 58, 13, 40, 25, ORANGE) + at(50, 46, 0.950, 90, bee()) + p("M2,96Q8,78 24,82L34,90L44,84L56,90L66,82Q90,76 98,96Z", BROWN),
	// Summon
	"Rifle Block": [22, 50, 78].map((x, i) => at(x, i === 1 ? 46 : 54, 1, 0, rifle())).join("") + line("M8,66L92,66", GOLD, 4),
	"Comrades": at(23, 44, 0.750, -8, antHead("#a8643f")) + at(77, 44, 0.750, 8, antHead("#a8643f")) + at(50, 60, 1.150, 0, antHead()),
	"Royal Comrades": at(50, 46, 1.050, 0, antHead("#4a3150")) + p("M4,94Q10,66 30,70Q40,60 52,69Q66,60 74,70Q92,68 96,94Z", BROWN) + p("M20,76Q12,60 22,50Q24,60 32,66L30,78ZM80,76Q88,60 78,50Q76,60 68,66L70,78Z", "#4a3150") + c(14, 40, 4, BROWN) + c(86, 36, 5, BROWN) + c(8, 56, 3, BROWN) + ink("M36,84L40,84M60,80L64,82M50,90L52,90"),
	"Call the Queensguard": at(50, 50, 1, 45, r(-3, -44, 6, 92, BROWN) + p("M0,-58L9,-42L0,-34L-9,-42Z", STEEL)) + at(50, 50, 1, -45, r(-3, -44, 6, 92, BROWN) + p("M0,-58L9,-42L0,-34L-9,-42Z", STEEL)) + at(50, 54, 0.950, 0, shield(GOLD)) + at(50, 52, 0.750, 0, antHead(DARK)),
	"Drone Flight": at(64, 26, 0.720, -12, bee()) + at(30, 54, 0.720, -12, bee()) + at(68, 80, 0.720, -12, bee()),
	"Shake the Fur": p("M2,96Q6,66 14,50Q20,60 23,68Q28,48 38,38Q41,54 42,64Q50,46 62,42Q60,56 61,68Q70,54 82,52Q78,66 80,74Q88,68 96,68Q92,84 98,96Z", FUR) + ink("M24,90Q26,80 30,74M48,90Q49,78 54,70M72,92Q73,84 77,80") + [[20, 26, -20], [52, 16, 10], [82, 30, 25]].map(([x, y, a]) => at(x, y, 0.620, a, e(-5, -11, 5, 11, CYAN, -30) + e(6, -11, 5, 11, CYAN, 25) + e(0, 2, 14, 9, DARK) + c(13, 0, 7, RED))).join(""),
	"Pull the Strings": ink("M16,20L34,62M84,20L66,62M50,18L50,44M36,20L42,84M64,20L58,84", 2) + at(50, 18, 1, 0, r(-40, -5, 80, 10, BROWN) + r(-5, -13, 10, 26, BROWN)) + p("M42,62L30,60L30,68L42,72L40,92L48,92L50,80L52,92L60,92L58,72L70,68L70,60L58,62Z", CREAM) + c(50, 52, 11, CREAM) + ink("M44,49L48,53M48,49L44,53M52,49L56,53M56,49L52,53", 2),
	"Muster the Troopers": c(22, 42, 14, FUR) + c(78, 42, 14, FUR) + c(22, 42, 6, "#f2a79c") + c(78, 42, 6, "#f2a79c") + p("M22,46Q50,30 78,46Q74,70 58,86Q50,94 42,86Q26,70 22,46Z", FUR) + p("M18,46Q18,12 50,12Q82,12 82,46Q50,36 18,46Z", "#7d8f4e") + star(50, 28, 5, 9, 4) + c(38, 56, 4, INK) + c(62, 56, 4, INK) + c(50, 84, 6, "#f2a79c") + ink("M38,76L18,72M38,82L20,86M62,76L82,72M62,82L80,86", 2.500),
	"Ant Hole": p("M4,66Q10,38 50,36Q90,38 96,66Q92,92 50,94Q8,92 4,66Z", BROWN) + e(50, 64, 28, 15, INK) + at(50, 57, 0.720, -90, ant("#b5633f")) + at(20, 26, 0.800, -135, ant("#b5633f")) + at(78, 22, 0.800, -50, ant("#b5633f")) + ink("M16,74L20,76M80,76L84,73M48,87L53,87"),
	"Royal Claim": p("M22,14L78,14L78,82L22,82Z", CREAM) + r(14, 8, 72, 13, FUR, 6) + r(14, 76, 72, 13, FUR, 6) + at(50, 39, 0.700, 0, crown()) + ink("M34,58L66,58M34,66L54,66") + star(68, 72, 10, 15, 11, RED) + c(68, 72, 6, GOLD),
	"Army of Platoons": line("M50,50L50,10", BROWN, 4) + p("M52,8L84,17L52,28Z", GOLD) + [[26, 54], [50, 54], [74, 54], [14, 80], [38, 80], [62, 80], [86, 80]].map(([x, y]) => at(x, y, 1, 0, p("M-10,12Q-10,-2 0,-2Q10,-2 10,12Z", ANT) + p("M-12,2Q-11,-13 0,-13Q11,-13 12,2Z", STEEL))).join(""),
	"Intrepid Guards": at(86, 50, 1, 0, r(-3, -32, 6, 78, BROWN) + p("M0,-48L9,-30L0,-22L-9,-30Z", STEEL)) + at(44, 54, 1.250, 0, flip(line("M8,-18Q14,-32 22,-28", DARK, 3)) + c(0, 4, 24, GOLD) + p("M-19,18Q0,10 19,18Q12,28 0,28Q-12,28 -19,18Z", INK) + flip(e(11, 3, 6, 8, INK, 15) + c(12, 0, 1.500)) + p("M-26,0Q-26,-25 0,-25Q26,-25 26,0L8,-4L0,6L-8,-4Z", STEEL)),
	"Major Escorts": at(50, 44, 1, 0, flip(line("M10,-22Q18,-38 34,-34", ANT, 4) + p("M8,22Q36,20 34,38Q28,54 6,50Q18,42 8,34Z", CREAM)) + p("M0,-28C28,-32 36,-14 33,4C30,20 18,28 0,28C-18,28 -30,20 -33,4C-36,-14 -28,-32 0,-28Z", ANT) + ink("M0,-27L0,-8") + flip(p("M9,-4L24,-11L23,4Q14,6 9,-4Z", GOLD) + c(17, -2, 1.500, INK))),
	// Mobility
	"Reposition": speed([40, 3, 22], [58, 2, 18], [76, 4, 22]) + p("M36,12L64,12L62,50Q66,58 82,62Q96,66 94,82L34,82Z", BROWN) + r(32, 8, 36, 13, FUR) + p("M30,80L96,80L96,91L30,91Z", DARK) + ink("M52,50L64,46M54,60L67,54"),
	"Flight": at(50, 60, 1.050, 0, flip(wing())) + p("M50,8L72,34L59,34L59,88L41,88L41,34L28,34Z", GOLD),
	"Leap": line("M8,76Q12,16 60,18", CREAM, 5) + p("M58,4L84,22L56,34Z", GOLD) + ground(84, GREEN) + at(64, 64, 1, 8, ink("M-6,4L-24,-12L-30,18M2,4L12,18M8,2L22,14", 4) + e(-8, 0, 15, 8, ANT, -12) + c(8, -5, 6, ANT) + c(19, -9, 8, ANT) + c(21, -10, 2)),
	// Support and status effects
	"We Hold Here": line("M34,88L34,8", BROWN, 5) + p("M36,12Q54,4 66,14Q78,22 92,14L88,50Q76,58 64,50Q52,42 36,50Z", "#3f74e0") + star(62, 32, 5, 12, 5) + p("M8,94Q12,76 34,74Q56,76 62,94Z", DARK) + ink("M22,84L28,82M42,86L48,88"),
	"Charge": p("M12,66Q4,52 16,48Q50,50 66,14L88,66Q50,60 30,78Q16,80 12,66Z", GOLD) + e(77, 40, 9, 28, BROWN, -23) + ink("M30,52L38,71") + line("M30,80Q42,98 58,84Q66,74 60,64", RED, 3) + line("M92,24L97,20M95,42L99,42M18,32L24,22L30,32M36,24L42,14L48,24", CREAM, 4),
	"Hunker Down": p("M8,74Q10,30 50,28Q90,30 92,74Z", STEEL) + ink("M28,74Q26,48 36,31M50,74L50,28M72,74Q74,48 64,31M10,62L4,62") + p("M42,4L58,4L58,14L66,14L50,28L34,14L42,14Z", GOLD) + ground(76) + ink("M18,74L14,82M82,74L86,82", 4),
	"Counter": at(40, 54, 1.050, 0, shield()) + at(40, 54, 0.700, 0, shield("#3f74e0")) + line("M96,20Q70,18 62,40Q62,66 86,70", GOLD, 6) + p("M82,56L98,72L78,84Z", GOLD),
	"Royal Will": p("M6,64Q50,24 94,64Q50,102 6,64Z", CREAM) + c(50, 64, 17, "#7b4bd6") + c(50, 64, 8, INK) + c(45, 58, 3) + at(50, 22, 0.750, 0, crown()) + line("M14,42L6,34M86,42L94,34M22,28L17,18M78,28L83,18", GOLD, 4),
	"Weapon Swap": at(34, 48, 0.820, -20, sword()) + at(68, 52, 0.820, 20, rifle()) + line("M26,12Q50,0 72,12", GOLD, 4) + p("M68,3L84,17L65,21Z", GOLD) + line("M74,90Q50,102 28,90", GOLD, 4) + p("M32,81L16,85L34,99Z", GOLD),
	"Mobile Turret": line("M46,60L22,92M50,60L50,94M54,60L78,92", DARK, 5) + [24, 34, 44, 54].map((y) => r(50, y - 4, 46, 8, STEEL)).join("") + r(82, 16, 8, 46, DARK) + p("M10,62Q8,16 40,14L58,14L58,62Z", GREEN) + ink("M24,62Q22,34 32,16M41,62L41,14") + c(50, 39, 5, GOLD),
	"Morale Boost": p("M50,92C8,66 4,44 10,28C18,10 42,10 50,30C58,10 82,10 90,28C96,44 92,66 50,92Z", RED) + p("M43,32L57,32L57,46L71,46L71,60L57,60L57,74L43,74L43,60L29,60L29,46L43,46Z", CREAM),
	"Royal Presence": [-60, -40, -20, 0, 20, 40, 60].map((a) => at(50, 64, 1, a, p("M-4,-40L0,-58L4,-40Z", CREAM))).join("") + at(50, 58, 1.250, 0, crown()) + line("M16,84Q50,98 84,84", GOLD, 4),
};

// Every ability and passive in Heroes.luau is drawn, and nothing else.
const src = fs.readFileSync(path.join(ROOT, "src/shared/Heroes.luau"), "utf8").split("\n").filter((l) => !/^\s*--/.test(l)).join("\n");
const wanted = new Set();
for (const m of src.matchAll(/kind = "\w+", (?:art = "([^"]+)", )?name = "([^"]+)"/g)) wanted.add(m[1] || m[2]);
for (const m of src.matchAll(/\{ name = "([^"]+)", (?:settle|radius|platoons|flight|burn|toughness|escort|crash|leap) =/g)) wanted.add(m[1]);
const names = Object.keys(ART);
const missing = [...wanted].filter((n) => !ART[n]), extra = names.filter((n) => !wanted.has(n));
if (missing.length || extra.length) throw new Error(`not drawn: ${missing}; drawn but not in Heroes.luau: ${extra}`);

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "icons-")), sheet = path.join(tmp, "sheet.png"), page = path.join(tmp, "sheet.html");
const W = COLS * SIZE, H = Math.ceil(names.length / COLS) * SIZE;
fs.writeFileSync(page, `<style>*{margin:0}svg{position:absolute}</style>` + names.map((n, i) =>
	`<svg style="left:${(i % COLS) * SIZE}px;top:${Math.floor(i / COLS) * SIZE}px" width="${SIZE}" height="${SIZE}" viewBox="-4 -4 108 108"><g stroke="${INK}" stroke-width="4" stroke-linejoin="round" stroke-linecap="round">${ART[n]}</g></svg>`).join(""));
execFileSync(BROWSER, ["--headless", "--disable-gpu", "--hide-scrollbars", "--force-device-scale-factor=1", "--default-background-color=00000000",
	`--user-data-dir=${path.join(tmp, "profile")}`, `--window-size=${W},${H}`, `--screenshot=${sheet}`, pathToFileURL(page).href], { stdio: "ignore" });
fs.mkdirSync(OUT, { recursive: true });
execFileSync("ffmpeg", ["-v", "error", "-y", "-i", sheet, "-filter_complex",
	`[0]split=${names.length}${names.map((_, i) => `[s${i}]`).join("")};` + names.map((_, i) => `[s${i}]crop=${SIZE}:${SIZE}:${(i % COLS) * SIZE}:${Math.floor(i / COLS) * SIZE}[o${i}]`).join(";"),
	...names.flatMap((n, i) => ["-map", `[o${i}]`, "-frames:v", "1", "-update", "1", path.join(OUT, n + ".png")])]);
console.log(`${names.length} icons in ${OUT}; sheet: ${sheet}`);
