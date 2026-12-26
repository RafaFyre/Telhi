// npm install --no-save luau-web@1.5.1 && node tools/bench-combat.mjs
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
    const blocks = source("src/server/Blocks.luau");
    return section(blocks, "-- Event queue:", "local function wingFiles") +
        "return function(pass, now)\n" +
        section(blocks, "-- Fights of blocks kept", "-- Regiments: wings far") +
        (blocks.includes("local function advanceContact") ? "end\nscan()\nfinish()\n" : blocks.includes("splitDeadline") ? "end\nfinish()\n" : "") +
        "return #heap end";
}
try {
    state.loadstring(read("src/server/Blocks.luau"), "Blocks", true);
    const rules = section(read("src/shared/Rules.luau"), "local Rules = {}", "-- Squared distance");
    const test = read("tests/combat.luau")
        .replace("-- RULES", () => rules)
        .replace("-- BEFORE", () => variant(baseline))
        .replace("-- AFTER", () => variant(read));
    console.log(...await state.loadstring(test, "combat", true)());
} finally {
    state.destroy();
}
