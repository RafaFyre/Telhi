// Exports the Ant Gunner: the Ant Warrior holding the BasicRifle, from a saved place.
// Usage: node tools/export-ant-gunner.js assets/meshes/TelhiMain.rbxl
// Reads the Workspace models "Ant Warrior" (the copy with both sides, the one with a FlagArm), "BasicRifle" and
// "Flea Gunner" (which holds the rifle). The rifle keeps the aim it has in the Flea Gunner's hand and moves to the
// same spot at the Ant Warrior's weapon hand; its parts are named Weapon, so BugAnim carries them on that forearm.
// Writes src/shared/Models/Bugs/Ant Gunner.rbxmx.
const fs = require("fs");
const path = require("path");
const { read, write, standOnGround } = require("./rbxl-to-rbxmx.js");

const IN = process.argv[2];
if (!IN) throw new Error("usage: node tools/export-ant-gunner.js <place.rbxl>");
const insts = read(IN);
const name = (it) => it.props.Name[1];
const ws = Object.values(insts).find((i) => i.className === "Workspace");
const descendants = (it, out = []) => { for (const c of it.children) { out.push(insts[c]); descendants(insts[c], out); } return out; };
const isPart = (it) => !!(it.props.CFrame && it.props.size);
const wsModels = (n) => ws.children.map((c) => insts[c]).filter((i) => i.className === "Model" && name(i) === n);
const one = (list, what) => {
	if (list.length !== 1) throw new Error(`expected one ${what}, found ${list.length}`);
	return list[0];
};
const part = (m, n) => one(descendants(m).filter((it) => isPart(it) && name(it).toLowerCase() === n.toLowerCase()), `part ${n} in ${name(m)}`);

const ant = one(wsModels("Ant Warrior").filter((m) => descendants(m).some((it) => name(it) === "FlagArm")), "Workspace Ant Warrior with a FlagArm");
const rifle = one(wsModels("BasicRifle"), "Workspace Model BasicRifle");
const flea = one(wsModels("Flea Gunner"), "Workspace Model Flea Gunner");

// The hand: the forearm's end away from the upper arm, along its longest axis.
const hand = (m) => {
	const fore = part(m, "WeaponForearm"), up = part(m, "WeaponArm").props.CFrame[1].pos;
	const s = fore.props.size[1], k = s.indexOf(Math.max(...s)), cf = fore.props.CFrame[1];
	const d = [0, 1, 2].map((i) => cf.R[i * 3 + k] * s[k] / 2);
	const ends = [cf.pos.map((p, i) => p + d[i]), cf.pos.map((p, i) => p - d[i])];
	const far = (e) => Math.hypot(...e.map((v, i) => v - up[i]));
	return far(ends[0]) > far(ends[1]) ? ends[0] : ends[1];
};
const from = hand(flea), to = hand(ant);
const shift = to.map((v, i) => v - from[i]);

let next = Math.max(...Object.keys(insts).map(Number)) + 1;
const copy = (it, parent) => {
	const ref = next++;
	const props = JSON.parse(JSON.stringify(it.props));
	if (props.CFrame) props.CFrame[1].pos = props.CFrame[1].pos.map((v, i) => v + shift[i]);
	insts[ref] = { ref, className: it.className, props, children: [], parent: parent.ref };
	parent.children.push(ref);
	for (const c of it.children) copy(insts[c], insts[ref]);
};
const guns = descendants(rifle).filter(isPart);
if (!guns.length) throw new Error("BasicRifle has no parts");
for (const g of guns) {
	if (name(g) !== "Weapon") throw new Error(`BasicRifle part ${name(g)} isn't named Weapon (BugAnim carries Weapon parts)`);
	copy(g, ant);
}
for (const [a, b] of [["RFoot", "Foot"], ["WeaponForeArm", "WeaponForearm"]]) // BugAnim's names
	for (const it of descendants(ant).filter((x) => name(x) === a)) it.props.Name = ["string", b];

const out = path.join(__dirname, "..", "src/shared/Models/Bugs/Ant Gunner.rbxmx");
standOnGround(insts, ant.ref);
fs.writeFileSync(out, write(insts, ant.ref, "Ant Gunner", {}));
console.log("wrote", out, guns.length, "rifle parts");
