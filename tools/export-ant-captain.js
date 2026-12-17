// Exports the Ant Captain (an ant riding a snail) and the War Snail from a saved place.
// Usage: node tools/export-ant-captain.js assets/meshes/TelhiMain.rbxl
// Reads the Workspace models "Ant Captain" (groups Ant and Snail, a Saddle, a CreepFlag on the ant's back), "Hammer"
// (the copy nearest the captain's right hand) and "Snail". Writes:
//   src/shared/Models/Bugs/Ant Captain.rbxmx   right leg, right arms, shoulder and CreepFlag mirrored to the left
//     (about the ant Body's centre plane); the hammer in his right hand (handle = Weapon, its grip and head inside it);
//     the CreepFlags in Ant, the Saddle in Snail.Shell, so the model is two groups: Ant and Snail.
//   src/shared/Poses/AntCaptain.luau   every Ant part's place in each pose, in the Body's space (PoseSwing): the
//     side swing (windup, mid, finish: hammer from his right to his left in front of him) and the Smash
//     (slamwindup, slammid, slamfinish: hammer up over his head, then down hard in front). shortcut: the poses are
//     made here by turning the arm and body, not posed in Studio; pose copies there (as for the Beetle) if they look off.
//   src/shared/Models/Bugs/War Snail.rbxmx   the Snail, its shell's core Part as the Body.
// Either model's Body is moved to the model's top level, where the game looks for it.
const fs = require("fs");
const path = require("path");
const { read, write, standOnGround } = require("./rbxl-to-rbxmx.js");

const IN = process.argv[2];
if (!IN) throw new Error("usage: node tools/export-ant-captain.js <place.rbxl>");
const ROOT = path.join(__dirname, "..");
const insts = read(IN);
const name = (it) => it.props.Name[1];

// --- CFrames: { pos: [x, y, z], R: row-major 3x3 }; same math as export-beetle.js.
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
const isPart = (it) => !!(it.props.CFrame && it.props.size);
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

// --- poses (after standing it up: all in the Body's space)
const idleBody = body.props.CFrame[1];
const UP = [0, 1, 0], SIDE = [1, 0, 0]; // the place model faces -Z, upright
const ARM = new Set(["WeaponArm", "WeaponForearm", "Weapon", "HammerHead", "HammerGrip"]);
const inLeg = (it) => { for (let p = insts[it.parent]; p && p !== ant; p = insts[p.parent]) if (/Leg$/.test(name(p))) return true; return false; };
// The shoulder: the weapon arm's end away from its forearm, along its longest axis.
const ends = (it) => {
	const s = size(it), k = s.indexOf(Math.max(...s)), cf = it.props.CFrame[1];
	const d = [0, 1, 2].map((i) => cf.R[i * 3 + k] * s[k] / 2);
	return [cf.pos.map((p, i) => p + d[i]), cf.pos.map((p, i) => p - d[i])];
};
const fore = find(ant, "WeaponForearm").props.CFrame[1].pos;
const shoulder = ends(find(ant, "WeaponArm")).sort((a, b) => Math.hypot(...b.map((v, i) => v - fore[i])) - Math.hypot(...a.map((v, i) => v - fore[i])))[0];
const centre = idleBody.pos;
// Each pose: the arm turns about the shoulder (yaw about up, then raise about the side: + lifts the hammer), the
// whole ant above the legs twists about the Body's centre (+ turns him to his left) and leans (+ back).
const POSES = {
	windup: { yaw: -1.3, raise: 0.4, twist: -0.35, lean: 0 },
	mid: { yaw: 0, raise: 0.2, twist: 0.05, lean: 0 },
	finish: { yaw: 1.1, raise: 0.2, twist: 0.45, lean: 0 },
	slamwindup: { yaw: 0, raise: 2.3, twist: 0, lean: 0.15 },
	slammid: { yaw: 0, raise: -0.1, twist: 0, lean: -0.3 },
	slamfinish: { yaw: 0, raise: -0.15, twist: 0, lean: -0.33 },
};
const posed = (it, p) => {
	let cf = it.props.CFrame[1];
	if (inLeg(it)) return cf; // the legs sit on the saddle
	if (ARM.has(name(it))) cf = mul(turn(shoulder, UP, p.yaw), mul(turn(shoulder, SIDE, p.raise), cf));
	return mul(turn(centre, UP, p.twist), mul(turn(centre, SIDE, p.lean), cf));
};
const rows = descendants(ant).filter(isPart).map((it) => {
	const row = { name: name(it), idle: mul(inv(idleBody), it.props.CFrame[1]) };
	for (const [k, p] of Object.entries(POSES)) row[k] = mul(inv(idleBody), posed(it, p));
	return row;
});
if (!rows.some((r) => r.name === "Weapon")) throw new Error("no Weapon row");

// The game looks for a model's Body as its direct child (Heroes, HeroBody, BugView, BugAnim): it comes up out of
// Ant, bringing its arms. Everything else of the ant stays in Ant.
moveTo(body, cap);
fs.writeFileSync(path.join(ROOT, "src/shared/Models/Bugs/Ant Captain.rbxmx"), write(insts, cap.ref, "Ant Captain", {}));
console.log("wrote Ant Captain.rbxmx");
const num = (v) => String(Number(v.toPrecision(6)));
const lua = (cf) => `CFrame.new(${[...cf.pos, ...cf.R].map(num).join(", ")})`;
const keys = ["idle", ...Object.keys(POSES)];
fs.writeFileSync(path.join(ROOT, "src/shared/Poses/AntCaptain.luau"), [
	"-- Generated by tools/export-ant-captain.js: re-run it, don't edit. Each part of the Ant Captain's Ant group with its",
	"-- place in each pose, in the Body's space at scale 1: the side swing (windup, mid, finish) and the Smash (slam*).",
	"return {",
	...rows.map((r) => `\t{ name = ${JSON.stringify(r.name)}, ${keys.map((k) => `${k} = ${lua(r[k])}`).join(", ")} },`),
	"}",
	"",
].join("\n"));
console.log("wrote Poses/AntCaptain.luau", rows.length, "parts");

// ===== War Snail: the shell's core Part is its Body (what the server moves and the hitbox).
const ws2 = wsModel("Snail");
const core = child(child(ws2, "Shell", false), "Part", true);
core.props.Name = ["string", "Body"];
moveTo(core, ws2); // as a direct child, where the game looks for it (BugView, Bugs); the rest of Shell stays
standOnGround(insts, ws2.ref);
fs.writeFileSync(path.join(ROOT, "src/shared/Models/Bugs/War Snail.rbxmx"), write(insts, ws2.ref, "War Snail", {}));
console.log("wrote War Snail.rbxmx");
