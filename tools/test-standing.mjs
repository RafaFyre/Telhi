// npm install --no-save luau-web@1.5.1 && node tools/test-standing.mjs
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import { pathToFileURL } from "node:url";
const runtime = createRequire(import.meta.url).resolve("luau-web");
const { LuauState } = await import(pathToFileURL(runtime));
const state = await LuauState.createAsync();
const read = path => readFileSync(new URL("../" + path, import.meta.url), "utf8");
try {
    state.loadstring(read("src/server/Cities.luau"), "Cities", true);
    const test = read("tests/standing.luau").replace("-- INSERT_STANDING", () => `
    local function profile(inStudio)
        local game = {GetService=function() return {IsStudio=function() return inStudio end} end}
        ${read("src/server/SaveKey.luau")}
    end
    script.Parent.SaveKey = profile(true)
    for _,prefix in {"tutorial_", "h_", "f_", "c_"} do
        for _,studio in {true,false} do assert(profile(studio)(prefix,3281301045)==prefix.."3281301045") end
        assert(profile(true)(prefix,7)==prefix.."7")
    end
    -- INSERT_STANDING`).replace("-- INSERT_STANDING", () => read("src/server/Standing.luau"));
    const [ok] = await state.loadstring(test, "StandingTest", true)();
    if (!ok) throw Error("Standing tests failed");
    console.log("Standing tests passed");
} finally {
    state.destroy();
}
