// Exports the Ant Warrior from a saved place, mirroring its right limbs to the left (about the Body's centre plane).
// Usage: node tools/export-ant.js assets/meshes/TelhiMain.rbxl
// Reads the Workspace Model "Ant Warrior" (built with right limbs only) and writes src/shared/Models/Bugs/Ant Warrior.rbxmx:
// Arm/Forearm, Leg/Shin/Foot mirror under the same names; WeaponArm/WeaponForearm mirror as FlagArm/FlagForearm,
// the still arm that holds the Pole (BugAnim).
const fs = require("fs");
const path = require("path");
const { read, write, standOnGround } = require("./rbxl-to-rbxmx.js");

const IN = process.argv[2];
if (!IN) throw new Error("usage: node tools/export-ant.js <place.rbxl>");
const insts = read(IN);
const name = (it) => it.props.Name[1];

// CFrames as { pos, R: row-major 3x3 }; same math as export-beetle.js.
const mul = (a, b) => {
	const R = [];
	for (let i = 0; i < 3; i++) for (let j = 0; j < 3; j++) R.push(a.R[i * 3] * b.R[j] + a.R[i * 3 + 1] * b.R[3 + j] + a.R[i * 3 + 2] * b.R[6 + j]);
	const pos = [0, 1, 2].map((i) => a.R[i * 3] * b.pos[0] + a.R[i * 3 + 1] * b.pos[1] + a.R[i * 3 + 2] * b.pos[2] + a.pos[i]);
	return { pos, R };
};
const inv = (a) => {
	const R = [a.R[0], a.R[3], a.R[6], a.R[1], a.R[4], a.R[7], a.R[2], a.R[5], a.R[8]];
	const pos = [0, 1, 2].map((i) => -(R[i * 3] * a.pos[0] + R[i * 3 + 1] * a.pos[1] + R[i * 3 + 2] * a.pos[2]));
	return { pos, R };
};
const mirrorIn = (frame, cf) => {
	const l = mul(inv(frame), cf);
	l.pos[0] = -l.pos[0];
	for (const i of [1, 2, 3, 6]) l.R[i] = -l.R[i];
	return mul(frame, l);
};
{ // self-check: mirroring twice is the identity
	const f = { pos: [1, 2, 3], R: [0.6, -0.8, 0, 0.8, 0.6, 0, 0, 0, 1] }, c = { pos: [4, -1, 2], R: [1, 0, 0, 0, 0, -1, 0, 1, 0] };
	const back = mirrorIn(f, mirrorIn(f, c));
	if (![...back.pos, ...back.R].every((v, i) => Math.abs(v - [...c.pos, ...c.R][i]) < 1e-9)) throw new Error("mirror self-check failed");
}

const roots = Object.values(insts).filter((i) => i.className === "Model" && name(i) === "Ant Warrior" && insts[i.parent]?.className === "Workspace");
if (roots.length !== 1) throw new Error(`expected one Workspace Model named Ant Warrior, found ${roots.length}`);
const ant = roots[0];
const descendants = (it, out = []) => { for (const c of it.children) { out.push(insts[c]); descendants(insts[c], out); } return out; };
const byName = (n) => {
	const hits = descendants(ant).filter((it) => name(it) === n && it.props.CFrame);
	if (hits.length !== 1) throw new Error(`expected one part named ${n}, found ${hits.length}`);
	return hits[0];
};
for (const [from, to] of [["RFoot", "Foot"], ["WeaponForeArm", "WeaponForearm"]]) { // BugAnim's names
	const it = descendants(ant).find((x) => name(x) === from);
	if (it) it.props.Name = ["string", to];
}

const body = byName("Body").props.CFrame[1];
let next = Math.max(...Object.keys(insts).map(Number)) + 1;
// Mirrored copy of `it` (not its children: each limb part is listed itself) beside it, renamed by `names`.
const mirror = (it, names) => {
	const ref = next++;
	const props = JSON.parse(JSON.stringify(it.props));
	props.CFrame[1] = mirrorIn(body, props.CFrame[1]);
	props.Name = ["string", names[name(it)] || name(it)];
	insts[ref] = { ref, className: it.className, props, children: [], parent: it.parent };
	insts[it.parent].children.push(ref);
	for (const c of it.children) if (!insts[c].props.CFrame) { // meshes and the like ride along
		const k = next++;
		insts[k] = { ...JSON.parse(JSON.stringify(insts[c])), ref: k, parent: ref, children: [] };
		insts[ref].children.push(k);
	}
	return ref;
};
const FLAG = { WeaponArm: "FlagArm", WeaponForearm: "FlagForearm" };
// Take the parts first: the copies land beside their originals and mustn't be mirrored again.
const limbs = ["Arm", "Forearm", "WeaponArm", "WeaponForearm", "Leg", "Shin", "Foot"].map(byName);
const made = new Map(limbs.map((it) => [it.ref, mirror(it, FLAG)]));
// A copy whose original sat inside another limb (Forearm in Arm) moves into that limb's copy.
for (const [orig, copy] of made) {
	const p = insts[orig].parent;
	if (made.has(p)) {
		insts[p].children = insts[p].children.filter((c) => c !== copy);
		insts[copy].parent = made.get(p);
		insts[made.get(p)].children.push(copy);
	}
}

const out = path.join(__dirname, "..", "src/shared/Models/Bugs/Ant Warrior.rbxmx");
standOnGround(insts, ant.ref);
fs.writeFileSync(out, write(insts, ant.ref, "Ant Warrior", {}));
console.log("wrote", out);
