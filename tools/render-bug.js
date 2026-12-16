// Renders a bug model (.rbxmx) from the front, tilted down like an isometric camera, onto a transparent PNG:
// one sprite per team, with its Banner parts painted that team's flag color (Config.Flags), as the game does at spawn.
// Usage: node tools/render-bug.js [model name, default Flea]  ->  assets/sprites/<name>_ally.png, <name>_enemy.png
// shortcut: spheres (SpecialMesh) and blocks only; cylinders and mesh files are skipped, add them when a sprite needs them.
const fs = require("fs");
const path = require("path");
const zlib = require("zlib");

const NAME = process.argv[2] || "Flea";
const ROOT = path.join(__dirname, "..");
const SIZE = 256; // output pixels
const SS = 4; // supersamples per axis, for smooth edges
const PITCH = (30 * Math.PI) / 180; // camera looks down this much
const YAW = (parseFloat(process.argv[3] || "0") * Math.PI) / 180; // camera turn off dead-front
// The banner hangs straight back from its pole, edge-on from the front: swing it (and its Mark) out around the pole
// so the team color shows. Only in the render; the model is untouched.
const FLAG_TURN = (-45 * Math.PI) / 180;
const FLAGS = { ally: [40, 90, 220], enemy: [190, 30, 30] }; // keep in step with Config.Flags

const xml = fs.readFileSync(path.join(ROOT, "src/shared/Models/Bugs", `${NAME}.rbxmx`), "utf8");
const num = (s, tag) => parseFloat(s.match(new RegExp(`<${tag}>([^<]*)</${tag}>`))[1]);

// Each Part's own properties end at its first </Properties>; a SpecialMesh child follows it.
const parts = [];
for (const chunk of xml.split('<Item class="Part"').slice(1)) {
	const [props, rest] = chunk.split("</Properties>");
	const cf = props.match(/<CoordinateFrame name="CFrame">([\s\S]*?)<\/CoordinateFrame>/)[1];
	const sz = props.match(/<Vector3 name="size">([\s\S]*?)<\/Vector3>/)[1];
	const trans = props.match(/<float name="Transparency">([^<]*)/);
	if (trans && parseFloat(trans[1]) >= 1) continue;
	const c = parseInt(props.match(/<Color3uint8 name="Color3uint8">(\d+)/)[1]);
	const meshType = (rest.match(/<token name="MeshType">(\d+)/) || [])[1];
	const shape = (props.match(/<token name="shape">(\d+)/) || [])[1];
	let kind = meshType === "3" || shape === "0" ? "ball" : "block";
	if (shape === "2" || (meshType && meshType !== "3" && meshType !== "6")) continue; // see shortcut above
	parts.push({
		name: props.match(/<string name="Name">([^<]*)/)[1],
		kind,
		p: ["X", "Y", "Z"].map((t) => num(cf, t)),
		R: ["R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"].map((t) => num(cf, t)),
		h: ["X", "Y", "Z"].map((t) => num(sz, t) / 2),
		color: [(c >> 16) & 255, (c >> 8) & 255, c & 255],
	});
}

{
	const pole = parts.find((q) => q.name === "Pole");
	const c = Math.cos(FLAG_TURN), s = Math.sin(FLAG_TURN);
	const turn = (x, z) => [x * c + z * s, -x * s + z * c]; // CFrame.Angles(0, FLAG_TURN, 0)
	for (const q of pole ? parts.filter((q) => q.name === "Banner" || q.name === "Mark") : []) {
		const [dx, dz] = turn(q.p[0] - pole.p[0], q.p[2] - pole.p[2]);
		q.p[0] = pole.p[0] + dx; q.p[2] = pole.p[2] + dz;
		for (let col = 0; col < 3; col++) {
			const [x, z] = turn(q.R[col], q.R[6 + col]);
			q.R[col] = x; q.R[6 + col] = z;
		}
	}
}

// Camera: orthographic, from -Z (the model's front), turned by YAW and pitched down. Rays travel along `fwd`.
const cp = Math.cos(PITCH), sp = Math.sin(PITCH), cy = Math.cos(YAW), sy = Math.sin(YAW);
const right = [-cy, 0, sy]; // at YAW 0, looking toward +Z from the front, screen-right is world -X
const flat = [sy, 0, cy]; // level view direction
const up = [flat[0] * sp, cp, flat[2] * sp];
const fwd = [flat[0] * cp, -sp, flat[2] * cp];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const light = (() => { const l = [-0.4, 0.8, -0.6]; const m = Math.hypot(...l); return l.map((v) => v / m); })();

// Frame the model: project every part's bounding corners onto the screen axes.
let minU = Infinity, maxU = -Infinity, minV = Infinity, maxV = -Infinity;
for (const q of parts) for (let i = 0; i < 8; i++) {
	const l = [i & 1 ? q.h[0] : -q.h[0], i & 2 ? q.h[1] : -q.h[1], i & 4 ? q.h[2] : -q.h[2]];
	const w = [0, 1, 2].map((r) => q.p[r] + q.R[r * 3] * l[0] + q.R[r * 3 + 1] * l[1] + q.R[r * 3 + 2] * l[2]);
	const u = dot(w, right), v = dot(w, up);
	minU = Math.min(minU, u); maxU = Math.max(maxU, u); minV = Math.min(minV, v); maxV = Math.max(maxV, v);
}
const span = Math.max(maxU - minU, maxV - minV) * 1.04;
const cu = (minU + maxU) / 2, cv = (minV + maxV) / 2;

// Ray in a part's local space (columns of R are its axes); returns distance and world normal of the nearest hit.
function hit(q, o, d) {
	const rel = [o[0] - q.p[0], o[1] - q.p[1], o[2] - q.p[2]];
	const lo = [0, 1, 2].map((a) => q.R[a] * rel[0] + q.R[3 + a] * rel[1] + q.R[6 + a] * rel[2]);
	const ld = [0, 1, 2].map((a) => q.R[a] * d[0] + q.R[3 + a] * d[1] + q.R[6 + a] * d[2]);
	let t, n;
	if (q.kind === "ball") {
		const so = lo.map((v, a) => v / q.h[a]), sd = ld.map((v, a) => v / q.h[a]);
		const A = dot(sd, sd), B = dot(so, sd), C = dot(so, so) - 1, disc = B * B - A * C;
		if (disc < 0) return null;
		t = (-B - Math.sqrt(disc)) / A;
		if (t < 0) return null;
		n = [0, 1, 2].map((a) => (lo[a] + ld[a] * t) / (q.h[a] * q.h[a]));
	} else {
		let t0 = -Infinity, t1 = Infinity, axis = 0, sign = 1;
		for (let a = 0; a < 3; a++) {
			if (Math.abs(ld[a]) < 1e-9) { if (Math.abs(lo[a]) > q.h[a]) return null; continue; }
			let ta = (-q.h[a] - lo[a]) / ld[a], tb = (q.h[a] - lo[a]) / ld[a];
			const s = ta < tb ? -1 : 1;
			if (ta > tb) [ta, tb] = [tb, ta];
			if (ta > t0) { t0 = ta; axis = a; sign = s; }
			t1 = Math.min(t1, tb);
		}
		if (t0 > t1 || t0 < 0) return null;
		t = t0;
		n = [0, 0, 0]; n[axis] = sign;
	}
	const wn = [0, 1, 2].map((r) => q.R[r * 3] * n[0] + q.R[r * 3 + 1] * n[1] + q.R[r * 3 + 2] * n[2]);
	const m = Math.hypot(...wn);
	return { t, n: wn.map((v) => v / m) };
}

function render(flag) {
	const out = Buffer.alloc(SIZE * SIZE * 4);
	for (let y = 0; y < SIZE; y++) for (let x = 0; x < SIZE; x++) {
		let r = 0, g = 0, b = 0, a = 0;
		for (let sy = 0; sy < SS; sy++) for (let sx = 0; sx < SS; sx++) {
			const u = cu + ((x + (sx + 0.5) / SS) / SIZE - 0.5) * span;
			const v = cv - ((y + (sy + 0.5) / SS) / SIZE - 0.5) * span;
			const o = [0, 1, 2].map((i) => right[i] * u + up[i] * v - fwd[i] * 50);
			let best = null, bq = null;
			for (const q of parts) {
				const h = hit(q, o, fwd);
				if (h && (!best || h.t < best.t)) { best = h; bq = q; }
			}
			if (!best) continue;
			const base = bq.name === "Banner" ? flag : bq.color;
			const shade = 0.55 + 0.45 * Math.max(0, dot(best.n, light)); // flat-ish, like Roblox's default lighting
			r += base[0] * shade; g += base[1] * shade; b += base[2] * shade; a++;
		}
		const i = (y * SIZE + x) * 4;
		if (a) { out[i] = r / a; out[i + 1] = g / a; out[i + 2] = b / a; out[i + 3] = (255 * a) / (SS * SS); }
	}
	return png(SIZE, SIZE, out);
}

const CRC = new Int32Array(256).map((_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n; });
const crc32 = (buf) => { let c = -1; for (const v of buf) c = CRC[(c ^ v) & 255] ^ (c >>> 8); return (c ^ -1) >>> 0; };
function png(w, h, rgba) {
	const chunk = (type, data) => {
		const len = Buffer.alloc(4); len.writeUInt32BE(data.length);
		const td = Buffer.concat([Buffer.from(type), data]);
		const crc = Buffer.alloc(4); crc.writeUInt32BE(crc32(td));
		return Buffer.concat([len, td, crc]);
	};
	const ihdr = Buffer.alloc(13);
	ihdr.writeUInt32BE(w, 0); ihdr.writeUInt32BE(h, 4); ihdr[8] = 8; ihdr[9] = 6;
	const raw = Buffer.alloc((w * 4 + 1) * h);
	for (let y = 0; y < h; y++) rgba.copy(raw, y * (w * 4 + 1) + 1, y * w * 4, (y + 1) * w * 4);
	return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", ihdr), chunk("IDAT", zlib.deflateSync(raw)), chunk("IEND", Buffer.alloc(0))]);
}

const dir = path.join(ROOT, "assets", "sprites");
fs.mkdirSync(dir, { recursive: true });
for (const team of Object.keys(FLAGS)) {
	const file = path.join(dir, `${NAME.replace(/ /g, "_")}_${team}.png`);
	fs.writeFileSync(file, render(FLAGS[team]));
	console.log("wrote", file);
}
console.log(parts.length, "parts:", parts.map((q) => q.name).join(", "));
