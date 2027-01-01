-- Run once at world startup, before normal farming updates. No client hooks.
if isClient() then return end
require "Farming/SFarmingSystem"
require "Farming/farming_vegetableconf"

local STAGES = "RotCanWait.Stages"
local STATUS = "RotCanWait.Uninstaller"
local prefix = "[RotCanWait Uninstaller] "

local function log(message)
    print(prefix .. message)
end

-- Mirror the timing branches of farming_vegetableconf.grow without growing,
-- damaging, harvesting or changing the seed state of the plant.
local function stageHours(p, props)
    if p.hasSeed then
        return props.rotTime or math.floor(props.timeToGrow / 2)
    end
    local crops = farming_vegetableconf
    local water = crops.calcWater(p.waterNeeded, p.waterLvl)
    local excess = crops.calcWater(p.waterLvl, p.waterNeededMax)
    local disease = crops.calcDisease(p.mildewLvl)
    if water < 0 or excess < 0 or disease < 0 then
        -- Leave damage and lethal disease to the game's next health check.
        if disease == -2 then return 1 end
        if water == -1 or excess == -1 or disease == -1 then return 30 end
        return 50
    end
    return props.timeToGrow + water + excess + disease
end

local function restore(system, id, entry)
    if type(id) ~= "string" or type(entry) ~= "table" or type(entry.crop) ~= "string"
        or (entry.stage ~= 2 and entry.stage ~= 3) then
        return "invalid record"
    end
    local a, b, c = string.match(id, "^([^:]+):([^:]+):([^:]+)$")
    local x, y, z = tonumber(a), tonumber(b), tonumber(c)
    if not x or not y or not z or x % 1 ~= 0 or y % 1 ~= 0 or z % 1 ~= 0 then
        return "invalid coordinates"
    end

    -- Global objects exist independently of loaded squares and IsoObjects.
    local p = system:getLuaObjectAt(x, y, z)
    if not p then return "global plant unavailable" end
    if p.state ~= "seeded" or p.typeOfSeed ~= entry.crop or not p.hasVegetable
        or (p.hasSeed and 3 or 2) ~= entry.stage then
        return "obsolete"
    end
    local props = farming_vegetableconf.props[entry.crop]
    if not props then return "crop definition unavailable" end
    local phase = props.harvestLevel
    if p.hasSeed then phase = props.fullGrown end
    if not phase or not p.nbOfGrow or not p.nextGrowing then return "incomplete plant data" end
    if p.nbOfGrow ~= phase + 1 then return "obsolete" end

    -- Save the absolute target on a pending record. Retrying a failed sync
    -- must never roll another growth offset.
    if not entry.restoreAt then
        entry.restoreAt = calcNextGrowing(nil, stageHours(p, props))
    end
    local previous = p.nextGrowing
    p.nextGrowing = entry.restoreAt
    -- Vanilla saveData updates a loaded IsoObject only. Unloaded plants keep
    -- nextGrowing in the global farming system until their square loads.
    local ok, err = pcall(p.saveData, p)
    if not ok then
        p.nextGrowing = previous
        return "sync failed: " .. tostring(err)
    end
    return "restored"
end

local function hasRecords(data)
    if data then
        for _ in pairs(data) do return true end
    end
    return false
end

local function cleanup()
    if SFarmingSystem.rotCanWaitInstalled or getActivatedMods():contains("RotCanWait") then
        log("Aborted. Disable RotCanWait before running the uninstaller.")
        return
    end
    local system = SFarmingSystem.instance
    if not system or not system.hoursElapsed then
        log("Incomplete: farming system unavailable. Keep the uninstaller enabled and retry.")
        return
    end
    local data = ModData.get(STAGES)
    local status = ModData.get(STATUS)
    if not hasRecords(data) then
        if status and status.complete then
            log("Cleanup already completed. No timers changed. Please remove RotCanWait_Uninstaller.")
        else
            log("No tracked crops found. No timers changed. You can remove RotCanWait_Uninstaller.")
        end
        return
    end

    -- A new install can create fresh records after a successful cleanup.
    -- The marker alone must never hide those records.
    status = ModData.getOrCreate(STATUS)
    status.complete = false
    local ids = {}
    for id in pairs(data) do ids[#ids + 1] = id end
    local restored, obsolete, pending = 0, 0, 0
    for _, id in ipairs(ids) do
        local ok, result = pcall(restore, system, id, data[id])
        if ok and result == "restored" then
            restored = restored + 1
            data[id] = nil
        elseif ok and result == "obsolete" then
            obsolete = obsolete + 1
            data[id] = nil
        else
            pending = pending + 1
            if pending <= 10 then log("Pending " .. tostring(id) .. ": " .. tostring(result)) end
        end
    end
    log("Restored: " .. restored .. ", obsolete: " .. obsolete .. ", pending: " .. pending)
    if pending > 0 or hasRecords(data) then
        log("Incomplete. Save the world and retry after resolving pending records. Keep the uninstaller enabled.")
        return
    end
    ModData.remove(STAGES)
    status.complete = true
    log("Cleanup completed. Save the world, then remove RotCanWait_Uninstaller.")
end

-- Both events can occur in a hosted session. Never repeat a pass on the same
-- farming instance. A new world gets its own instance and saved status.
local processed
local function onStart()
    if not SFarmingSystem.instance or processed ~= SFarmingSystem.instance then
        processed = SFarmingSystem.instance
        local ok, err = pcall(cleanup)
        if not ok then log("Cleanup failed. Keep the uninstaller enabled. " .. tostring(err)) end
    end
end
Events.OnGameStart.Add(onStart)
Events.OnServerStarted.Add(onStart)
