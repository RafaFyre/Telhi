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
const baseline = path => execFileSync("git", ["show", "dc6e936:" + path], {encoding:"utf8"}).replaceAll("\r", "");
function variant(source) {
    const nav = source("src/server/Nav.luau"), bugs = source("src/server/Bugs.luau");
    return section(nav, "local Nav = {}", "-- Every solid part") +
        "local function tick()\n Nav.tick()\n" +
        section(bugs, "-- Blocks: drop the fallen", bugs.includes("-- End formation movement") ? "-- End formation movement" : "updateMarch(now)") +
        "end\nreturn Nav, tick";
}
try {
    for (const name of ["Bugs", "Nav", "Main.server"]) state.loadstring(read("src/server/" + name + ".luau"), name, true);
    const test = read("tests/movement.luau")
        .replace("-- BEFORE", () => variant(baseline))
        .replace("-- AFTER", () => variant(read));
    console.log(...await state.loadstring(test, "movement", true)());
} finally {
    state.destroy();
}
