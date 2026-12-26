// npm install --no-save luau-web@1.5.1 && node tools/bench-battle.mjs
import { readFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { createRequire } from "node:module";
import { pathToFileURL } from "node:url";
const { LuauState } = await import(pathToFileURL(createRequire(import.meta.url).resolve("luau-web")));
const state = await LuauState.createAsync();
const read = path => readFileSync(new URL("../" + path, import.meta.url), "utf8").replaceAll("\r", "");
function section(src, start, stop) {
    const a = src.indexOf(start), b = src.indexOf(stop, a);
    if (a < 0 || b < 0) throw Error("Missing section " + start);
    return src.slice(a, b);
}
try {
    const field = read("src/server/Field.luau"), bugs = read("src/server/Bugs.luau");
    for (const code of [field, bugs, read("src/server/Prof.server.luau"), read("src/server/Stress.luau")]) state.loadstring(code, "compile", true);
    const base = execFileSync("git", ["show", "dc6e936:src/server/Field.luau"], {encoding:"utf8"});
    const target = src => section(src, "function Field.grid", "function Field.think");
    const test = read("tests/battle.luau")
        .replace("-- INDEX", () => read("src/server/FormationIndex.luau"))
        .replace("-- BASELINE", () => target(base))
        .replace("-- CURRENT", () => target(field))
        .replace("-- BUCKET", () => section(bugs, "table.clear(dueBlocks)", "emptyGrid(cells"))
        .replace("-- SEND", () => section(bugs, "local start = st.cursors", "for i, r in regiments"));
    console.log(...await state.loadstring(test, "battle", true)());
} finally {
    state.destroy();
}
