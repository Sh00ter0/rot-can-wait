-- Drive the real startup callbacks with in-memory worlds and unloaded plots.
function isServer() return false end
local stages = "RotCanWait.Stages"
local marker = "RotCanWait.Uninstaller"
local db, plots, messages = {}, {}, {}
local speed, calls, checks = 2, 0, 0
local conflict = false
function print(msg) messages[#messages + 1] = msg end
function getActivatedMods() return {contains = function() return conflict end} end
ModData = {
    get = function(k) return db[k] end,
    getOrCreate = function(k) db[k] = db[k] or {}; return db[k] end,
    remove = function(k) db[k] = nil end
}
function getSandboxOptions()
    return {getOptionByName = function(_, k)
        assert(k == "FarmingSpeedNew")
        return {getValue = function() return speed end}
    end}
end
function ZombRand(n) assert(n == 25); calls = calls + 1; return 12 end
local function spawn(crop, seed, loaded)
    local def = farming_vegetableconf.props[crop]
    local iso = {data = {}, getModData = function(self) return self.data end,
        transmitModData = function(self) self.sent = true end}
    local p = setmetatable({
        state = "seeded", typeOfSeed = crop, hasVegetable = true, hasSeed = seed,
        waterLvl = 80, waterNeeded = 80, mildewLvl = 0, nextGrowing = 4001,
        nbOfGrow = (seed and def.fullGrown or def.harvestLevel) + 1,
        getIsoObject = function() if loaded then return iso end end
    }, {__index = SPlantGlobalObject})
    return p, iso
end
local function start(now)
    messages = {}
    local system = {hoursElapsed = now}
    function system:getLuaObjectAt(x,y,z) return plots[x..":"..y..":"..z] end
    SFarmingSystem.instance = system
    Events.OnServerStarted.callback()
    Events.OnGameStart.callback()
    return table.concat(messages, " ")
end
local function track(id,p)
    plots[id] = p
    ModData.getOrCreate(stages)[id] = {crop = p.typeOfSeed, stage = p.hasSeed and 3 or 2}
end
local function expect(value)
    assert(value, "Uninstaller case " .. (checks + 1))
    checks = checks + 1
end
function testCleanup()
    local id = "11:24:-1"
    expect(start(4000):find("No tracked crops"))
    for crop, def in pairs(farming_vegetableconf.props) do
        for _, seed in ipairs({true, false}) do
            if seed or def.harvestLevel < def.fullGrown then
                local p, iso = spawn(crop, seed, seed)
                track(id, p)
                local before = calls
                local hours = seed and (def.rotTime or math.floor(def.timeToGrow / 2)) or def.timeToGrow
                local expected = 4000 + hours / speed
                local msg = start(4000)
                expect(msg:find("Cleanup completed") and p.nextGrowing == expected and not db[stages])
                expect((seed and iso.sent and iso.data.nextGrowing == expected) or (not seed and not iso.sent))
                if not seed then
                    -- Reattach a loaded square using the game serialization method.
                    iso.data.nextGrowing = 4001
                    iso.setName = function() end
                    iso.setSpriteFromName = function() end
                    p.getSquare = function() return {isOutside = function() return true end} end
                    p:stateToIsoObject(iso)
                    expect(iso.data.nextGrowing == expected)
                end
                -- A new system instance and only the persisted completion flag.
                db = {[marker] = {complete = db[marker].complete}}
                msg = start(4500)
                expect(msg:find("already completed") and msg:find("remove RotCanWait_Uninstaller")
                    and p.nextGrowing == expected and calls == before + 1)
            end
        end
    end
    local p = spawn("Carrots",true,false)
    track(id,p)
    conflict = true
    expect(start(4000):find("Aborted") and p.nextGrowing == 4001 and db[stages][id])
    conflict = false
    speed = 100
    local carrot = farming_vegetableconf.props.Carrots
    local interval = (carrot.rotTime or math.floor(carrot.timeToGrow / 2)) / speed
    expect(interval > 0 and interval < 24)
    local missing = "12:24:-1"
    local q = spawn("Carrots",true,false)
    track(missing,q)
    plots[missing] = nil
    local msg = start(4000)
    expect(msg:find("Incomplete") and not msg:find("Cleanup completed") and not db[marker].complete)
    expect(p.nextGrowing == 4000 + interval and not db[stages][id] and db[stages][missing])
    plots[missing] = q
    expect(start(4010):find("Cleanup completed") and q.nextGrowing == 4010 + interval and p.nextGrowing == 4000 + interval)
    track(id,p)
    p.saveData = function() error("simulated failure") end
    expect(start(4100):find("Incomplete") and p.nextGrowing == 4000 + interval and db[stages][id].restoreAt == 4100 + interval)
    p.saveData = nil
    expect(start(4110):find("Cleanup completed") and p.nextGrowing == 4100 + interval)
    track(id,p)
    p.state = "dead"
    expect(start(4200):find("obsolete: 1") and p.nextGrowing == 4100 + interval)
    p = spawn("Carrots",false,false)
    track(id,p)
    p.typeOfSeed = "Other"
    expect(start(4200):find("obsolete: 1") and p.nextGrowing == 4001)
    p.typeOfSeed = "Carrots"
    track(id,p)
    p.hasSeed = true
    expect(start(4200):find("obsolete: 1") and p.nextGrowing == 4001)
    p.hasSeed = false
    track(id,p)
    speed = 1
    p.waterLvl = 65
    expect(start(4200):find("Cleanup completed") and p.nextGrowing == 4230)
    track(id,p)
    p.waterLvl = 80
    p.mildewLvl = 15
    local props = farming_vegetableconf.props
    local original = props.Carrots
    props.Carrots = nil
    expect(start(4300):find("Incomplete") and db[stages][id])
    props.Carrots = original
    expect(start(4301):find("Cleanup completed") and p.nextGrowing == 4301 + original.timeToGrow + 15)
    return checks
end
