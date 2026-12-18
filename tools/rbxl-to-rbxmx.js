// Exports one Model from a binary place (.rbxl) as an XML model (.rbxmx), like the files in src/shared/Models/Bugs.
// Usage: node tools/rbxl-to-rbxmx.js <in.rbxl> <model name in file> <out.rbxmx> [new name] [Old=New ...]
// e.g.   node tools/rbxl-to-rbxmx.js assets/meshes/AntWIP.rbxl AntModelV1 "src/shared/Models/Bugs/Ant Warrior.rbxmx" "Ant Warrior" LLeg=Leg RLeg=Leg LShin=Shin RShin=Shin
// The renames make BugAnim see the limbs: it animates parts named Leg/Shin/Arm/Forearm/WeaponArm/WeaponForearm.
// shortcut: writes the plain property types (strings, bools, numbers, enums, Vector3, CFrame, Color3uint8, refs); ids,
// capabilities, tags, Content and physical overrides are left at their defaults and it stops if one isn't. Add types when a model needs them.
const fs = require("fs");
const zlib = require("zlib");

// --- binary reader (format: https://dom.rojo.space/binary.html)
function lz4(src, outLen) {
	const out = Buffer.alloc(outLen);
	let i = 0, o = 0;
	const more = (n) => { let b; do { b = src[i++]; n += b; } while (b === 255); return n; };
	while (i < src.length) {
		const tok = src[i++];
		let lit = tok >> 4;
		if (lit === 15) lit = more(lit);
		src.copy(out, o, i, i + lit); i += lit; o += lit;
		if (i >= src.length) break;
		const off = src[i] | (src[i + 1] << 8); i += 2;
		let ml = tok & 15;
		if (ml === 15) ml = more(ml);
		for (let k = 0; k < ml + 4; k++, o++) out[o] = out[o - off];
	}
	return out;
}
const column = (buf, pos, n, w) => Array.from({ length: n }, (_, i) => Buffer.from(Array.from({ length: w }, (_, b) => buf[pos + b * n + i])));
const ints = (buf, pos, n) => column(buf, pos, n, 4).map((b) => { const u = b.readUInt32BE(0); return (u >>> 1) ^ -(u & 1); });
const floats = (buf, pos, n) => column(buf, pos, n, 4).map((b) => { const u = b.readUInt32BE(0); b.writeUInt32BE(((u >>> 1) | (u << 31)) >>> 0); return b.readFloatBE(0); });
const refs = (buf, pos, n) => { const r = ints(buf, pos, n); for (let i = 1; i < n; i++) r[i] += r[i - 1]; return r; };
const vec3s = (d, q, n) => { const [x, y, z] = [0, 1, 2].map((k) => floats(d, q + 4 * n * k, n)); return x.map((v, i) => [v, y[i], z[i]]); };
const AXES = [[1, 0, 0], [0, 1, 0], [0, 0, 1], [-1, 0, 0], [0, -1, 0], [0, 0, -1]];
const basicRotation = (id) => { // ids 0x02.. encode (column0 axis, column1 axis) as 6a+b+1
	const x = AXES[Math.floor((id - 1) / 6)], y = AXES[(id - 1) % 6];
	const z = [x[1] * y[2] - x[2] * y[1], x[2] * y[0] - x[0] * y[2], x[0] * y[1] - x[1] * y[0]];
	return [x[0], y[0], z[0], x[1], y[1], z[1], x[2], y[2], z[2]];
};

function read(file) {
	const f = fs.readFileSync(file);
	const classes = {}, insts = {};
	for (let p = 32; p < f.length; ) {
		const name = f.toString("latin1", p, p + 4).replace(/\0/g, "");
		const cl = f.readUInt32LE(p + 4), ul = f.readUInt32LE(p + 8);
		const raw = f.subarray(p + 16, p + 16 + (cl || ul));
		p += 16 + (cl || ul);
		if (name === "END") break;
		const d = cl === 0 ? raw : raw.readUInt32BE(0) === 0x28b52ffd ? zlib.zstdDecompressSync(raw) : lz4(raw, ul);
		let q = 0;
		// Text comes back as UTF-8; binary (attributes, tags) byte for byte (latin1), which write() sends out as base64.
		const str = () => {
			const l = d.readUInt32LE(q); q += 4;
			const raw = d.subarray(q, (q += l)), t = raw.toString("utf8");
			return Buffer.from(t, "utf8").equals(raw) && !/[\x00-\x08\x0b\x0c\x0e-\x1f]/.test(t) ? t : raw.toString("latin1");
		};
		if (name === "INST") {
			const id = d.readUInt32LE(0); q = 4;
			const className = str(); q += 1;
			const n = d.readUInt32LE(q);
			classes[id] = refs(d, q + 4, n);
			for (const ref of classes[id]) insts[ref] = { ref, className, props: {}, children: [] };
		} else if (name === "PROP") {
			const id = d.readUInt32LE(0); q = 4;
			const prop = str(), type = d[q++], rs = classes[id], n = rs.length;
			let vals;
			switch (type) {
				case 0x01: vals = rs.map(str).map((v) => ["string", v]); break;
				case 0x02: vals = rs.map((_, i) => ["bool", d[q + i] !== 0]); break;
				case 0x03: vals = ints(d, q, n).map((v) => ["int", v]); break;
				case 0x04: vals = floats(d, q, n).map((v) => ["float", v]); break;
				case 0x0e: vals = vec3s(d, q, n).map((v) => ["Vector3", v]); break;
				case 0x12: vals = column(d, q, n, 4).map((b) => ["token", b.readUInt32BE(0)]); break;
				case 0x13: vals = refs(d, q, n).map((v) => ["Ref", v]); break;
				case 0x1a: vals = rs.map((_, i) => ["Color3uint8", [d[q + i], d[q + n + i], d[q + 2 * n + i]]]); break;
				case 0x10: {
					const rots = rs.map(() => { const rid = d[q++]; if (rid) return basicRotation(rid); const m = []; for (let k = 0; k < 9; k++, q += 4) m.push(d.readFloatLE(q)); return m; });
					vals = vec3s(d, q, n).map((pos, i) => ["CoordinateFrame", { pos, R: rots[i] }]);
					break;
				}
				case 0x1c: vals = rs.map(str).map((v) => ["skip-empty", v]); break; // Tags, SharedString-ish blobs: must be empty
				case 0x22: vals = column(d, q, n, 4).map((b) => ["skip-empty", b.readUInt32BE(0) === 0 ? "" : "set"]); break; // Content: source type 0 = none
				case 0x19: vals = rs.map((_, i) => ["skip-empty", d.length - q === n && (d[q + i] === 0 || d[q + i] === 2) ? "" : "set"]); break; // CustomPhysicalProperties off: one byte each, 0 or 2 by file version
				default: vals = rs.map(() => ["skip", null]); // ids, capabilities, int64, optional CFrame: defaults are fine
			}
			rs.forEach((ref, i) => (insts[ref].props[prop] = vals[i]));
		} else if (name === "PRNT") {
			const n = d.readUInt32LE(1);
			const ch = refs(d, 5, n), pa = refs(d, 5 + 4 * n, n);
			ch.forEach((c, i) => { insts[c].parent = pa[i]; if (insts[pa[i]]) insts[pa[i]].children.push(c); });
		}
	}
	return insts;
}

// --- XML writer
const esc = (s) => s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
const num = (v) => String(Number(v.toPrecision(9)));
// Model-only bookkeeping Studio regenerates; Flea.rbxmx carries it but nothing reads it.
const SKIP_MODEL_TYPES = new Set(["ModelMeshData", "SlimHash", "SlimNormalizationData"]);
function write(insts, rootRef, newName, renames) {
	const ids = new Map();
	const out = ['<roblox version="4">'];
	const emit = (ref, depth) => {
		const it = insts[ref], pad = "  ".repeat(depth);
		ids.set(ref, ids.size);
		out.push(`${pad}<Item class="${it.className}" referent="RBX${ids.get(ref)}">`, `${pad}  <Properties>`);
		for (const [prop, [type, v]] of Object.entries(it.props)) {
			const p = `${pad}    `;
			if (type === "skip") continue;
			if (type === "skip-empty") {
				if (v !== "" && !SKIP_MODEL_TYPES.has(prop)) throw new Error(`${it.props.Name[1]}.${prop} is set; this exporter can't write it yet`);
				continue;
			}
			if (prop === "Name") {
				const name = ref === rootRef && newName ? newName : renames[v] || v;
				out.push(`${p}<string name="Name">${esc(name)}</string>`);
			} else if (type === "string" && /[\x00-\x08\x0b\x0c\x0e-\x1f]/.test(v)) {
				// Binary in a string slot (AttributesSerialize, Tags): XML can't hold it, so base64 as Roblox writes it.
				out.push(`${p}<BinaryString name="${prop}">${Buffer.from(v, "latin1").toString("base64")}</BinaryString>`);
			} else if (type === "string") out.push(`${p}<string name="${prop}">${esc(v)}</string>`);
			else if (type === "bool" || type === "int" || type === "token") out.push(`${p}<${type} name="${prop}">${v}</${type}>`);
			else if (type === "float") out.push(`${p}<float name="${prop}">${num(v)}</float>`);
			else if (type === "Vector3") out.push(`${p}<Vector3 name="${prop}"><X>${num(v[0])}</X><Y>${num(v[1])}</Y><Z>${num(v[2])}</Z></Vector3>`);
			else if (type === "Color3uint8") out.push(`${p}<Color3uint8 name="${prop}">${(v[0] << 16) | (v[1] << 8) | v[2]}</Color3uint8>`);
			else if (type === "CoordinateFrame") {
				const R = v.R.map((x, i) => `<R${Math.floor(i / 3)}${i % 3}>${num(x)}</R${Math.floor(i / 3)}${i % 3}>`).join("");
				out.push(`${p}<CoordinateFrame name="${prop}"><X>${num(v.pos[0])}</X><Y>${num(v.pos[1])}</Y><Z>${num(v.pos[2])}</Z>${R}</CoordinateFrame>`);
			} else if (type === "Ref") out.push(`${p}<Ref name="${prop}">${v === -1 ? "null" : `@REF${v}@`}</Ref>`);
		}
		out.push(`${pad}  </Properties>`);
		for (const c of it.children) emit(c, depth + 1);
		out.push(`${pad}</Item>`);
	};
	emit(rootRef, 1);
	out.push("</roblox>", "");
	return out.join("\n").replace(/@REF(-?\d+)@/g, (_, r) => (ids.has(Number(r)) ? `RBX${ids.get(Number(r))}` : "null"));
}

// Stand it on y = 0, as the game expects (README, Models): drop it so its lowest visible part's bottom is at 0.
function standOnGround(insts, rootRef) {
	const parts = [];
	const collect = (ref) => { const it = insts[ref]; if (it.props.CFrame && it.props.size) parts.push(it); it.children.forEach(collect); };
	collect(rootRef);
	const bottom = (it) => {
		const { pos, R } = it.props.CFrame[1], s = it.props.size[1];
		return pos[1] - (Math.abs(R[3]) * s[0] + Math.abs(R[4]) * s[1] + Math.abs(R[5]) * s[2]) / 2;
	};
	const visible = parts.filter((it) => !(it.props.Transparency && it.props.Transparency[1] >= 1));
	const dy = -Math.min(...visible.map(bottom));
	for (const it of parts) it.props.CFrame[1].pos[1] += dy;
	console.log("raised", dy.toFixed(3), "studs to stand on y = 0");
}

// --- CFrames for the exporters: { pos: [x, y, z], R: row-major 3x3 }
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

const name = (it) => it.props.Name[1];
const isPart = (it) => !!(it.props.CFrame && it.props.size);

module.exports = { read, write, standOnGround, name, isPart, mul, inv, mirrorIn };
if (require.main === module) {
	const [IN, MODEL, OUT, NEW_NAME, ...renameArgs] = process.argv.slice(2);
	const renames = Object.fromEntries(renameArgs.map((a) => a.split("=")));
	const insts = read(IN);
	const roots = Object.values(insts).filter((i) => i.className === "Model" && i.props.Name[1] === MODEL);
	if (roots.length !== 1) throw new Error(`expected one Model named ${MODEL}, found ${roots.length}`);
	standOnGround(insts, roots[0].ref);
	fs.writeFileSync(OUT, write(insts, roots[0].ref, NEW_NAME, renames));
	console.log("wrote", OUT);
}
