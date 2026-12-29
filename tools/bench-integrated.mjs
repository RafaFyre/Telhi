// npm install --no-save luau-web@1.5.1 && node tools/bench-integrated.mjs
import { readFileSync } from "node:fs";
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
// Optional first argument: saved pre-change server directory for A/B runs.
const server = name => process.argv[2]
    ? readFileSync(process.argv[2] + "/" + name + ".luau", "utf8").replaceAll("\r", "")
    : read("src/server/" + name + ".luau");
const bugs = server("Bugs"), blocks = server("Blocks");
const net = read("src/shared/BugNet.luau");
const traits = read("src/shared/Traits.luau");
const split = blocks.includes("function Blocks.assignBands") && !process.env.TELHI_ALIGNED;
const parts = {
    FLIGHT: server("Flight"),
    MUSTER: section(bugs, "function Bugs.spawnNumber", "local nextBlockId"),
    TRAITS: section(traits, "Traits.VULNERABLE =", "Traits.CLOUD =") + section(traits, "function Traits.exposed", "-- By keyword."),
    RULES: section(read("src/shared/Rules.luau"), "local Rules = {}", "-- Onslaught: the attacking army"),
    NET: section(net, "local BugNet = {}", "BugNet.kinds =") + "BugNet.bears = {}\n" + section(net,"BugNet.STATE =", "function BugNet.selfTest"),
    GRID: section(read("src/server/Nav.luau"), "local Nav = {}", "-- Every solid part"),
    AI: section(server("Field"), "function Field.grid", "function Field.think"),
    SCHEDULE: blocks.includes("function Blocks.advance") && !process.env.TELHI_ALIGNED
        ? section(blocks, "local elapsed = 0", "return Blocks\n")
        : "function Blocks.advance() if frame % 30 == 0 then Blocks.think() end end",
    BANDS: section(blocks, "function Blocks.band", "local function wingFiles"),
    CLASSIFY: section(blocks, "-- The hero grid", blocks.includes("function Blocks.assignBands") ? "return farCells" : "-- Fights of blocks kept") + "return farCells",
    COMBAT: section(blocks, "-- Fights of blocks kept", "-- Regiments: wings far") +
        (blocks.includes("splitDeadline") ? section(blocks,"\n\tend\n\t-- Keep the same simulation timestamp","\nend\n\n-- Self-check") : ""),
    MOVE: section(bugs, "-- Blocks: drop the fallen", bugs.includes("-- End formation movement") ? "-- End formation movement" : "updateMarch(now)"),
    REPLICATION: section(bugs,"local function cellKey", "-- Hitboxes:") +
        section(bugs, "local function cellIn", "local hits, hitPool") +
        section(bugs, "local LIVE_NEAR =", "return Bugs\n").replace("local now = os.clock()", "local now = tickTime"),
};
try {
    if (blocks.includes("function Blocks.advance") && !process.env.TELHI_ALIGNED) {
        const check = split ? `local Blocks, THINK, calls, assigned = {}, 0.5, 0, 0
            function Blocks.assignBands()
                assert(assigned == calls)
                assigned += 1
                return {id=assigned}
            end
            function Blocks.think(grid)
                calls += 1
                assert(grid.id == calls)
            end
            ${parts.SCHEDULE}
            Blocks.advance(0.5, true)
            assert(assigned == 1 and calls == 0)
            Blocks.advance(0.125, true)
            assert(calls == 1)
            for i = 1, 40 do
                local work = calls + assigned
                Blocks.advance(0.125, true)
                assert(calls + assigned <= work + 1)
            end
            assert(calls == 11)
            Blocks.advance(2, false)
            assert(assigned == 12 and calls == 11)
            Blocks.advance(0.01, true)
            assert(calls == 12)` : `local Blocks, THINK, calls = {}, 0.5, 0
            function Blocks.think() calls += 1 end
            ${parts.SCHEDULE}
            Blocks.advance(0.5, true)
            assert(calls == 0)
            Blocks.advance(0.125, true)
            assert(calls == 1)
            Blocks.advance(0.375, false)
            assert(calls == 2)
            for i = 1, 40 do Blocks.advance(0.125, true) end
            assert(calls == 11)
            Blocks.advance(0.125, true)
            assert(calls == 12)`;
        await state.loadstring("local Bugs = {combatPaused=false}\n" + check, "heartbeat", true)();
        if (split && blocks.includes("splitDeadline")) {
            await state.loadstring(`
                local Bugs={spatial={},blocks={},regiments={}}
                local Blocks, THINK, completed = {}, 0.5, 0
                function Blocks.assignBands() return {} end
                function Blocks.think(grid,split)
                    assert(split)
                    return function() completed+=1 end
                end
                ${parts.SCHEDULE}
                local function queue()
                    Blocks.advance(0.5,true)
                    Blocks.advance(0.01,false)
                end
                queue()
                assert(completed==0)
                Blocks.pauseCombat()
                Blocks.pauseCombat()
                assert(completed==1)
                queue()
                Bugs.spatial={}
                Blocks.advance(0.01,false)
                assert(completed==1)
                queue()
                Blocks.advance(0.1,true)
                assert(completed==2)
                local batches=0
                local function nextBatch()
                    batches+=1
                    if batches%3~=0 then return nextBatch end
                end
                function Blocks.think() return nextBatch end
                queue()
                Blocks.advance(0.01,false)
                assert(batches==1)
                Blocks.advance(0.01,true)
                assert(batches==3)
                queue()
                Blocks.pauseCombat()
                assert(batches==6)
                queue()
                Blocks.advance(0.01,false)
                Bugs.spatial={}
                Blocks.advance(0.01,false)
                assert(batches==7)
            `, "resolution lifecycle", true)();
        }
    }
    const seconds = Number(process.env.TELHI_SECONDS || 6);
    if (!Number.isInteger(seconds) || seconds < 1) throw Error("Expected a positive whole number of seconds");
    let test = "local BANNERS = "+!process.env.TELHI_NO_BANNERS+"\nlocal SECONDS = " + seconds + "\nlocal DEFER = " + bugs.includes("function Bugs.capture") + "\nlocal SPLIT = " + split + "\nlocal VERIFY = " + Boolean(process.env.TELHI_FIXED) + "\n" + read("tests/integrated.luau");
    const population = Number(process.env.TELHI_POPULATION || 0);
    if (population && ![300000,3000000].includes(population)) throw Error("Expected 300000 or 3000000");
    test = "local POPULATION = "+population+"\n"+test;
    // Keep deterministic scheduling while measuring delivery without the
    // test-only per-byte checksum loop. Verify bytes in a separate run.
    if (process.env.TELHI_NO_CHECKSUM) test = test.replace("local VERIFY = true", "local VERIFY = false");
    if (process.env.TELHI_ROAM) {
        // Same histories at first, then split and rejoin across near/far
        // refresh thresholds. Camera movement never moves the heroes.
        test = test.replace("stepCount,tickTime=frame/6,frame/60", `stepCount,tickTime=frame/6,frame/60
            for i,viewer in observers do
                local group = if frame<100 or frame>270 then 0 else i%4
                focusOf[viewer]={X=group*800-1200,Z=group*500+frame*3}
            end`);
    }
    if (process.env.TELHI_DENSE_HEROES) {
        // Additional AI heroes on the same front, keeping network load fixed.
        test = test.replace("local Field = {heroes=", `for i=13,60 do
            heroes[i]={i=i,x=(i-36.5)*100,z=-180,root={Parent=true},strength=50,worth=5}
        end
        local Field = {heroes=`);
    }
    if (process.env.TELHI_MARCH) {
        // Run actual listener filtering with sound creation and fades stubbed.
        const march = section(bugs,"local function updateMarch","local function claimId")
            .replace(/if near and not s then[\s\S]*?\n\t\tend/, "if near and not s then s={Parent={}}; k.sound=s end");
        test = test.replace("local function move()", "local function fadeOutMarch(k) k.sound=nil end\nlocal function move()")
            .replace("local function resumeAI()", () => `
            local MARCH_NEAR=300
            local Surfaces={ground=function() return 0 end}
            local Vector3={new=function(x,y,z) return x end}
            ${march}
            local function resumeAI()`)
            .replace('measure("move",move)', 'measure("move",move)\n measure("march",updateMarch,tickTime)')
            .replace('frames[frame]=ms','frames[frame]=ms\n if moving then\n' +
                ' for _,k in Bugs.buckets[stepCount%5] do\n' +
                '  local audible=false\n' +
                '  if k.marching and not k.flies then for _,f in focusOf do if (f.X-k.cx)^2+(f.Z-k.cz)^2 < 90000 then audible=true break end end end\n' +
                '  assert((k.sound~=nil)==audible,"march audibility changed")\n end end');
    }
    if (process.env.TELHI_TRACE) {
        test = test.replace("frames[frame]=ms", "frames[frame]=ms\n if ms>16.67 then print(frame,math.round(ms),math.round(current.move or 0),math.round(current.bands or 0),math.round(current.combat or 0),Bugs.spatial and #Bugs.spatial.motion) end");
    }
    // 75 rows of 200-member ranks span 4440 studs. Keep separated
    // armies clear of each other and the fixture's no-wake observers.
    const separation = population===3000000 ? 6000 : 2500;
    if (process.env.TELHI_FRONT) {
        // First ten files in contact while ninety files are still marching.
        test = test.replace("local kind = (j+j", "if side==1 and j%100>=10 then z-="+separation+" end\n local kind = (j+j")
            .replace("assert(contacts>formations*2/3", "assert(contacts>formations/30 and contacts<formations/3");
    } else if (process.env.TELHI_SPREAD) {
        test = test.replace("local kind = (j+j", "if side==1 then z-="+separation+" end\n local kind = (j+j")
            .replace("assert(contacts>formations*2/3", "assert(contacts==0").replace("assert(alive<formations*ranks", "assert(alive==formations*ranks");
    }
    if (bugs.includes("Bugs.indexClash")) {
        test = test.replace('army={clash=true},faction=', 'army={clash=true},heroD=math.huge,nearHero=1,marching=false,fighting=false,faction=').replace('then ALLY else "B",cx=x','then ALLY else "Enemy",cx=x')
            .replace("local passes, contacts",()=> "Bugs.spatial=(function()\n"+server("FormationIndex")+"\nend)().new(Bugs.blocks)\nlocal passes, contacts")
            .replace("-- Cross both", "Bugs.spatial=nil\n-- Cross both");
    }
    if (blocks.includes("local function runBands()")) {
        parts.SCHEDULE = parts.SCHEDULE.replace("prepared = runBands()", 'prepared = measure("bands",runBands)');
    }
    if (process.env.TELHI_WORKERS) {
        // Synchronous mock of the message transport. Exercise the production
        // search buffers and result validation, without estimating Actor time.
        const kernel = section(server("LaneWorker.server"),"local function lanes","actor:BindToMessageParallel");
        parts.AI += `
        do
            ${kernel}
            function Field.startLanes(spatial,count)
                local job={epoch=spatial.epoch(),data=buffer.create(count*24),needed={}}
                function job.dispatch(n)
                    local data=buffer.create(n*24)
                    buffer.copy(data,0,job.data,0,n*24)
                    for side in job.needed do job[side]=lanes(data,side,F.contact,PITCH/2) end
                end
                return job
            end
        end`;
    }
    for (const [key, value] of Object.entries(parts)) test = test.replace("-- INSERT_" + key + "\n", () => value + "\n");
    if (process.env.TELHI_FIXED) {
        // Pause every 16 checkpoints for repeatable interleaving, independent of CPU speed.
        test = test.replace("local function checkpoint()", "local checks=0\nlocal function checkpoint()\nchecks+=1")
            .replace("elapsed >= SLICE and pause", "checks % 16 == 0 and pause");
    }
    if (process.env.TELHI_WHATIF) {
        if (!process.env.TELHI_NO_CHECKSUM || process.env.TELHI_FLAME)
            throw Error("Use TELHI_NO_CHECKSUM=1 without TELHI_FLAME for cost estimates");
        // Adjust individual frames before sorting. The slowest frames can change.
        test = test.replace("local frames, phases", "local costs={}\nlocal frames, phases")
            .replace("current[name]=ms", "current[name]=(current[name] or 0)+ms")
            .replace("frames[frame]=ms", "frames[frame]=ms\n costs[frame]=current")
            .replace("table.sort(frames)", `
local estimates={}
for label,names in {
    baseline={}, send={"send","forced"}, replication={"send","forced","capture"},
    targeting={"target"}, movement={"move"}, battle={"bands","combat","resolve"},
    flight={"flight"}, combined={"send","forced","capture","target","move","bands","combat","resolve","flight","nav"}
} do
    local adjusted,total,saved={},0,0
    for i,elapsed in frames do
        local part=0
        for _,name in names do part+=costs[i][name] or 0 end
        assert(part<=elapsed+0.001,"overlapping timings")
        total+=elapsed
        saved+=part*0.9
        adjusted[i]=elapsed-part*0.9
    end
    table.sort(adjusted)
    table.insert(estimates,string.format("whatif %s share %.1f speedup %.2f p95 %.3f peak %.3f",label,
        100*saved/(0.9*total),total/(total-saved),adjusted[math.ceil(#frames*0.95)],adjusted[#frames]))
end
table.sort(frames)`)
            .replace("for name,p in phases do", "for _,line in estimates do table.insert(lines,line) end\nfor name,p in phases do");
    }
    const flame = process.env.TELHI_FLAME ? await import("./flame.mjs") : null;
    if (flame) test = flame.instrument(test);
    const result = await state.loadstring(test, "integrated", true)();
    if (flame) flame.render(result.pop(), result[0]);
    console.log(...result);
    if (process.env.TELHI_ROAM && population && seconds===6 && process.env.TELHI_FIXED &&
        !["NO_CHECKSUM","FRONT","SPREAD","ALIGNED","MARCH","DENSE_HEROES","NO_BANNERS"].some(k=>process.env["TELHI_"+k])) {
        const expected = population===300000 ? 314475788 : 289053060;
        if (!result.join(" ").includes("packet checksum "+expected))
            throw Error("Moving camera packet stream changed");
    }
    if (!process.env.TELHI_ROAM && population && seconds===6 && process.env.TELHI_FIXED && !["NO_CHECKSUM","FRONT","SPREAD","ALIGNED","MARCH","DENSE_HEROES"].some(k=>process.env["TELHI_"+k])) {
        const [alive,checksum] = process.env.TELHI_NO_BANNERS
            ? (population===300000 ? [246649,1003300899] : [2522379,2048909702])
            : (population===300000 ? [246989,970185278] : [2525250,2110584427]);
        const output = result.join(" ");
        if (!output.includes("survivors "+alive+" ") || !output.includes("packet checksum "+checksum))
            throw Error("200-member formation outcomes or packet bytes changed");
    }
    if (!process.env.TELHI_ROAM && !population && seconds === 6 && process.env.TELHI_FIXED && !["NO_CHECKSUM","FRONT","SPREAD","ALIGNED","MARCH"].some(k => process.env["TELHI_"+k])) {
        // Scheduled snapshots with real Flight.volley, captured before the scheduler rewrite.
        const [alive, checksum] = process.env.TELHI_DENSE_HEROES ? [150787,1248346018] : [152157,421428313];
        const output = result.join(" ");
        if (!output.includes("contact 15000 survivors "+alive+" ") || !output.includes("packet checksum "+checksum))
            throw Error("Combat outcomes or packed records changed from the scheduled projectile reference");
    }
} catch (error) {
    console.error(error.message);
    process.exitCode = 1;
} finally {
    state.destroy();
}
