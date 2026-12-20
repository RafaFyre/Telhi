// The old, brown Ant Warrior's exporter: running it would overwrite the one tools/build-ant.py makes.
// Exports the Ant Warrior from a saved place, mirroring its right limbs to the left (about the Body's centre plane).
// Usage: node tools/export-ant.js assets/meshes/TelhiMain.rbxl
// Reads the Workspace Model "Ant Warrior" (built with right limbs only) and writes src/shared/Models/Bugs/Ant Warrior.rbxmx:
// Arm/Forearm, Leg/Shin/Foot mirror under the same names; WeaponArm/WeaponForearm mirror as FlagArm/FlagForearm,
// the still arm that holds the Pole (BugAnim).
const fs = require("fs");
const path = require("path");
const { read, write, standOnGround, name, mirrorIn } = require("./rbxl-to-rbxmx.js");

const IN = process.argv[2];
if (!IN) throw new Error("usage: node tools/export-ant.js <place.rbxl>");
const insts = read(IN);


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
