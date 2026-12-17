// Exports the Beetle (Kett's model) and its swing poses from a saved place, mirroring the right side to the left.
// Usage: node tools/export-beetle.js assets/meshes/TelhiMain.rbxl
// Reads four Workspace models, each a posed copy of the Beetle:
//   "Beetle Idle pose" (the rest pose, exported as src/shared/Models/Bugs/Beetle.rbxmx), "Beetle Swing R windup",
//   "Beetle Swing R midswing", "Beetle Swing R EndSwing".
// Writes src/shared/Poses/Beetle.luau: every part's place in each pose, in the Body's space (BugAnim plays them,
// Main.server sweeps the branch's hitbox through them).
// Mirroring, by pose: antennae always (about the Head); legs in idle, midswing and end (about the centre line
// through the Pelvis); the left
// arm and shoulder only in idle. In the windup the left legs keep their idle place (planted while the right step
// back), and in every swing pose the left arm and shoulder ride the Back as they sit in idle.
const fs = require("fs");
const path = require("path");
const { read, write, standOnGround } = require("./rbxl-to-rbxmx.js");

const IN = process.argv[2];
if (!IN) throw new Error("usage: node tools/export-beetle.js <place.rbxl>");
const ROOT = path.join(__dirname, "..");
const insts = read(IN);
const name = (it) => it.props.Name[1];

// --- CFrames: { pos: [x, y, z], R: row-major 3x3 }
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
// Reflect across the plane x = 0 of `frame`: position x -> -x, rotation R -> M R M with M = diag(-1, 1, 1).
const mirrorIn = (frame, cf) => {
	const l = mul(inv(frame), cf);
	l.pos[0] = -l.pos[0];
	for (const i of [1, 2, 3, 6]) l.R[i] = -l.R[i];
	return mul(frame, l);
};
{ // self-check: mirroring twice is the identity, and inv undoes mul
	const f = { pos: [1, 2, 3], R: [0.6, -0.8, 0, 0.8, 0.6, 0, 0, 0, 1] }, c = { pos: [4, -1, 2], R: [1, 0, 0, 0, 0, -1, 0, 1, 0] };
	const back = mirrorIn(f, mirrorIn(f, c)), id = mul(inv(f), f);
	const near = (x, y) => x.every((v, i) => Math.abs(v - y[i]) < 1e-9);
	if (!near(back.pos, c.pos) || !near(back.R, c.R) || !near(id.R, [1, 0, 0, 0, 1, 0, 0, 0, 1])) throw new Error("CFrame math self-check failed");
}

// --- the instance tree
let next = Math.max(...Object.keys(insts).map(Number)) + 1;
const model = (n) => {
	const m = Object.values(insts).filter((i) => i.className === "Model" && name(i) === n && insts[i.parent]?.className === "Workspace");
	if (m.length !== 1) throw new Error(`expected one Workspace Model named ${n}, found ${m.length}`);
	return m[0];
};
const descendants = (it, out = []) => { for (const c of it.children) { out.push(insts[c]); descendants(insts[c], out); } return out; };
const isPart = (it) => !!(it.props.CFrame && it.props.size);
const find = (root, n, part = true) => {
	const hit = descendants(root).find((it) => name(it) === n && isPart(it) === part);
	if (!hit) throw new Error(`${name(root)} has no ${part ? "part" : "model"} named ${n}`);
	return hit;
};
const rename = (it, to) => (it.props.Name = ["string", to]);
// Deep copy of `it` under `parent`, each part's CFrame through `f`, names through `names`.
const copy = (it, parent, f, names = {}) => {
	const ref = next++;
	const props = JSON.parse(JSON.stringify(it.props));
	if (props.CFrame) props.CFrame[1] = f(props.CFrame[1]);
	if (names[props.Name[1]]) props.Name = ["string", names[props.Name[1]]];
	insts[ref] = { ref, className: it.className, props, children: [], parent: parent.ref };
	parent.children.push(ref);
	for (const c of it.children) copy(insts[c], insts[ref], f, names);
};

const ARM = { RightArm: "LeftArm", WeaponArm: "Arm", WeaponForearm: "Forearm", RightTricep: "LeftTricep", RightBicep: "LeftBicep" };
function prepare(m, { legs, arms }) {
	for (const it of descendants(m)) {
		const n = name(it);
		if (n === "RFoot") rename(it, "Foot"); // BugAnim's name: rides the shin
		else if (n === "WeaponForeArm") rename(it, "WeaponForearm");
		else if (n === "Branch" && isPart(it)) rename(it, "Weapon"); // rides the weapon forearm
		else if (n === "RightLeg" && !isPart(it)) rename(it, "RightFrontLeg"); // BugAnim reads Front/Back
		else if (n === "BackRightLeg" && !isPart(it)) rename(it, "RightBackLeg");
	}
	const body = find(m, "Body").props.CFrame[1], head = find(m, "Head").props.CFrame[1];
	// Legs mirror about the beetle's centre line on the ground (the -Z-facing plane through the Pelvis), so the feet
	// stay side by side when the Body turns in the swing.
	const ground = { pos: find(m, "Pelvis").props.CFrame[1].pos, R: [1, 0, 0, 0, 1, 0, 0, 0, 1] };
	for (const a of descendants(m).filter((it) => name(it) === "Antennae" && !isPart(it))) copy(a, insts[a.parent], (cf) => mirrorIn(head, cf));
	if (legs) {
		copy(find(m, "RightFrontLeg", false), m, (cf) => mirrorIn(ground, cf), { RightFrontLeg: "LeftFrontLeg" });
		copy(find(m, "RightBackLeg", false), m, (cf) => mirrorIn(ground, cf), { RightBackLeg: "LeftBackLeg" });
	}
	if (arms) {
		copy(find(m, "RightArm", false), m, (cf) => mirrorIn(body, cf), ARM);
		copy(find(m, "RightShoulder"), m, (cf) => mirrorIn(body, cf), { RightShoulder: "LeftShoulder" });
	}
}
// Each part of a model by name and its place among same-named parts, in tree order: the same key in every pose.
function keyed(m) {
	const count = {}, out = new Map();
	for (const it of descendants(m).filter(isPart)) {
		const n = name(it), k = `${n}#${(count[n] = (count[n] || 0) + 1)}`;
		out.set(k, it);
	}
	return out;
}

const idle = model("Beetle Idle pose");
prepare(idle, { legs: true, arms: true });
const POSES = [
	["windup", "Beetle Swing R windup", { legs: false, arms: false }],
	["mid", "Beetle Swing R midswing", { legs: true, arms: false }],
	["finish", "Beetle Swing R EndSwing", { legs: true, arms: false }],
];
// Every pose is put in the idle Body's space (the Body the game moves), lined up by the Pelvis: the pose models
// stand apart in Workspace but all face -Z, and the Pelvis sits over the feet in each, while the Body itself turns
// in the swing (midswing and end), which this keeps.
const LEG_PARTS = new Set(["Leg", "Shin", "Foot"]);
const idleParts = keyed(idle);
const idleBody = idleParts.get("Body#1").props.CFrame[1];
const pelvisIdle = idleParts.get("Pelvis#1").props.CFrame[1].pos;
const table = [...idleParts].map(([k, it]) => ({ k, name: name(it), idle: mul(inv(idleBody), it.props.CFrame[1]) }));
for (const [key, title, opts] of POSES) {
	const m = model(title);
	prepare(m, opts);
	const parts = keyed(m), pelvis = parts.get("Pelvis#1").props.CFrame[1].pos;
	const toIdle = { pos: pelvisIdle.map((p, i) => p - pelvis[i]), R: [1, 0, 0, 0, 1, 0, 0, 0, 1] };
	const rel = (it) => mul(inv(idleBody), mul(toIdle, it.props.CFrame[1]));
	const backIdle = table.find((r) => r.k === "Back#1").idle, backPose = rel(parts.get("Back#1"));
	const fallback = [];
	for (const row of table) {
		const it = parts.get(row.k);
		if (it) row[key] = rel(it);
		else if (LEG_PARTS.has(row.name)) row[key] = row.idle, fallback.push(row.k); // planted where it stood in idle
		else row[key] = mul(mul(backPose, inv(backIdle)), row.idle), fallback.push(row.k); // rides the Back
	}
	const extra = [...parts.keys()].filter((k) => !idleParts.has(k));
	if (extra.length) throw new Error(`${title} has parts the idle pose lacks: ${extra.join(", ")}`);
	console.log(`${key}: ${table.length - fallback.length} parts posed, from idle: ${fallback.join(" ") || "none"}`);
}

// --- write
const out = path.join(ROOT, "src/shared/Models/Bugs/Beetle.rbxmx");
standOnGround(insts, idle.ref);
fs.writeFileSync(out, write(insts, idle.ref, "Beetle", {}));
console.log("wrote", out);

const num = (v) => String(Number(v.toPrecision(6)));
const lua = (cf) => `CFrame.new(${[...cf.pos, ...cf.R].map(num).join(", ")})`;
const lines = [
	"-- Generated by tools/export-beetle.js from the Beetle's posed copies in a saved place: re-run it, don't edit.",
	"-- Each part of the Beetle with its place in each pose, in the Body's space at scale 1 (multiply positions by",
	"-- the hero's scale). Parts are told apart by name and their idle place, as names repeat.",
	"return {",
	...table.map((r) => `\t{ name = ${JSON.stringify(r.name)}, idle = ${lua(r.idle)}, windup = ${lua(r.windup)}, mid = ${lua(r.mid)}, finish = ${lua(r.finish)} },`),
	"}",
	"",
];
const poses = path.join(ROOT, "src/shared/Poses/Beetle.luau");
fs.mkdirSync(path.dirname(poses), { recursive: true });
fs.writeFileSync(poses, lines.join("\n"));
console.log("wrote", poses, table.length, "parts");
