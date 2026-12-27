// Exports the Ant Captain (an ant riding a snail) and the War Snail from a saved place.
// Usage: node tools/export-ant-captain.js assets/meshes/TelhiMain.rbxl
// Reads the Workspace models "Ant Captain" (groups Ant and Snail, a Saddle, a CreepFlag on the ant's back), "Hammer"
// (the copy nearest the captain's right hand) and "Snail". Writes:
//   assets/models/ant-captain/Old Ant Captain.rbxmx   right leg, right arms, shoulder and CreepFlag mirrored to the left
//     (about the ant Body's centre plane); the hammer in his right hand (handle = Weapon, its grip and head inside it);
//     the CreepFlags in Ant, the Saddle in Snail.Shell, so the model is two groups: Ant and Snail.
//     tools/build-ant-captain.py takes his snail, flags and hammer from it for the captain in the game, and makes his poses.
//   src/shared/Models/Bugs/War Snail.rbxmx   the Snail, its shell's core Part as the Body.
// Either model's Body is moved to the model's top level, where the game looks for it.
const fs = require("fs");
const path = require("path");
const { read, write, standOnGround, name, isPart, mul, inv, mirrorIn } = require("./rbxl-to-rbxmx.js");

const IN = process.argv[2];
if (!IN) throw new Error("usage: node tools/export-ant-captain.js <place.rbxl>");
const ROOT = path.join(__dirname, "..");
const insts = read(IN);

// A turn of `angle` radians about the world `axis` (unit) through `point`.
const turn = (point, axis, angle) => {
	const [x, y, z] = axis, c = Math.cos(angle), s = Math.sin(angle), t = 1 - c;
	const R = [c + x * x * t, x * y * t - z * s, x * z * t + y * s, y * x * t + z * s, c + y * y * t, y * z * t - x * s, z * x * t - y * s, z * y * t + x * s, c + z * z * t];
	const Rp = [0, 1, 2].map((i) => R[i * 3] * point[0] + R[i * 3 + 1] * point[1] + R[i * 3 + 2] * point[2]);
	return { pos: point.map((p, i) => p - Rp[i]), R };
};
{ // self-check: mirroring twice is the identity; a quarter turn about Y through (1, 0, 0) takes (1, 0, -1) to (0, 0, 0)
	const f = { pos: [1, 2, 3], R: [0.6, -0.8, 0, 0.8, 0.6, 0, 0, 0, 1] }, c = { pos: [4, -1, 2], R: [1, 0, 0, 0, 0, -1, 0, 1, 0] };
	const back = mirrorIn(f, mirrorIn(f, c));
	const q = mul(turn([1, 0, 0], [0, 1, 0], Math.PI / 2), { pos: [1, 0, -1], R: [1, 0, 0, 0, 1, 0, 0, 0, 1] });
	const near = (a, b) => a.every((v, i) => Math.abs(v - b[i]) < 1e-9);
	if (!near([...back.pos, ...back.R], [...c.pos, ...c.R]) || !near(q.pos, [0, 0, 0])) throw new Error("CFrame math self-check failed");
}

// --- the instance tree
let next = Math.max(...Object.keys(insts).map(Number)) + 1;
const ws = Object.values(insts).find((i) => i.className === "Workspace");
const wsModels = (n) => ws.children.map((c) => insts[c]).filter((i) => i.className === "Model" && name(i) === n);
const wsModel = (n) => {
	const m = wsModels(n);
	if (m.length !== 1) throw new Error(`expected one Workspace Model named ${n}, found ${m.length}`);
	return m[0];
};
const descendants = (it, out = []) => { for (const c of it.children) { out.push(insts[c]); descendants(insts[c], out); } return out; };
const child = (it, n, part) => {
	const hits = it.children.map((c) => insts[c]).filter((x) => name(x) === n && isPart(x) === part);
	if (hits.length !== 1) throw new Error(`${name(it)}: expected one ${part ? "part" : "model"} ${n}, found ${hits.length}`);
	return hits[0];
};
const find = (root, n) => {
	const hits = descendants(root).filter((it) => name(it) === n && isPart(it));
	if (hits.length !== 1) throw new Error(`${name(root)}: expected one part ${n}, found ${hits.length}`);
	return hits[0];
};
const moveTo = (it, parent) => {
	const old = insts[it.parent];
	old.children = old.children.filter((c) => c !== it.ref);
	it.parent = parent.ref;
	parent.children.push(it.ref);
};
// Deep copy of `it` under `parent`, each part's CFrame through `f`, names through `names`.
const copy = (it, parent, f, names = {}) => {
	const ref = next++;
	const props = JSON.parse(JSON.stringify(it.props));
	if (props.CFrame) props.CFrame[1] = f(props.CFrame[1]);
	if (names[props.Name[1]]) props.Name = ["string", names[props.Name[1]]];
	insts[ref] = { ref, className: it.className, props, children: [], parent: parent.ref };
	parent.children.push(ref);
	for (const c of it.children) copy(insts[c], insts[ref], f, names);
	return insts[ref];
};

// ===== Ant Captain
const cap = wsModel("Ant Captain");
const ant = child(cap, "Ant", false), snail = child(cap, "Snail", false);
const body = child(ant, "Body", true);
const bodyCF = body.props.CFrame[1];
const mirror = (it, parent, names) => copy(it, parent, (cf) => mirrorIn(bodyCF, cf), names);

// The hammer: the Workspace copy nearest his weapon hand. Its handle (longest part) is the Weapon, which BugAnim
// carries on the weapon forearm and the server sweeps as the hitbox; the grip and head ride inside it.
const hand = find(ant, "WeaponForearm").props.CFrame[1].pos;
const dist = (m) => Math.min(...descendants(m).filter(isPart).map((p) => Math.hypot(...p.props.CFrame[1].pos.map((v, i) => v - hand[i]))));
const hammer = wsModels("Hammer").sort((a, b) => dist(a) - dist(b))[0];
if (!hammer) throw new Error("no Workspace Model named Hammer");
const hp = descendants(hammer).filter(isPart);
if (hp.length !== 3) throw new Error(`Hammer: expected 3 parts, found ${hp.length}`);
const size = (p) => p.props.size[1];
const handle = [...hp].sort((a, b) => Math.max(...size(b)) - Math.max(...size(a)))[0];
const [head, grip] = hp.filter((p) => p !== handle).sort((a, b) => size(b).reduce((x, y) => x * y) - size(a).reduce((x, y) => x * y));
handle.props.Name = ["string", "Weapon"];
head.props.Name = ["string", "HammerHead"];
grip.props.Name = ["string", "HammerGrip"];
moveTo(handle, ant);
moveTo(head, handle);
moveTo(grip, handle);
ws.children = ws.children.filter((c) => c !== hammer.ref);

// A lone Foot left in the Ant group (not in a leg) would hang loose once the right leg is mirrored: dropped.
for (const f of ant.children.map((c) => insts[c]).filter((x) => name(x) === "Foot" && isPart(x))) {
	ant.children = ant.children.filter((c) => c !== f.ref);
	console.log("dropped the lone Foot in Ant (the mirrored right leg brings its own)");
}

// Mirror the right side to the left. The weapon arm's copy is the FlagArm (holds the Pole still, as on the Ant Warrior).
mirror(child(ant, "RightLeg", false), ant, { RightLeg: "LeftLeg" });
const arm = child(body, "Arm", true);
mirror(arm, body, {});
const weaponArm = insts[find(ant, "WeaponArm").parent];
mirror(weaponArm, insts[weaponArm.parent], { WeaponArm: "FlagArm", WeaponForearm: "FlagForearm" });
mirror(child(ant, "Shoulder", true), ant, {});
const flag = child(cap, "CreepFlag", true);
moveTo(flag, ant);
mirror(flag, ant, {});
moveTo(child(cap, "Saddle", true), child(snail, "Shell", false)); // sits on the shell, so it sways with it

const left = cap.children.map((c) => insts[c]).filter((x) => x !== ant && x !== snail);
if (left.length) throw new Error(`Ant Captain has parts outside Ant and Snail: ${left.map(name).join(", ")}`);
standOnGround(insts, cap.ref);

// The game looks for a model's Body as its direct child (Heroes, HeroBody, BugView, BugAnim): it comes up out of
// Ant, bringing its arms. Everything else of the ant stays in Ant.
moveTo(body, cap);
fs.writeFileSync(path.join(ROOT, "assets/models/ant-captain/Old Ant Captain.rbxmx"), write(insts, cap.ref, "Ant Captain", {}));
console.log("wrote Old Ant Captain.rbxmx: now run tools/build-ant-captain.py");

// ===== War Snail: the shell's core Part is its Body (what the server moves and the hitbox).
const ws2 = wsModel("Snail");
const core = child(child(ws2, "Shell", false), "Part", true);
core.props.Name = ["string", "Body"];
moveTo(core, ws2); // as a direct child, where the game looks for it (BugView, Bugs); the rest of Shell stays
standOnGround(insts, ws2.ref);
fs.writeFileSync(path.join(ROOT, "src/shared/Models/Bugs/War Snail.rbxmx"), write(insts, ws2.ref, "War Snail", {}));
console.log("wrote War Snail.rbxmx");
