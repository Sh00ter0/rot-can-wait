-- Rot Can Wait schedules harvest stages on the server or in single player.
-- All deadlines use SFarmingSystem.hoursElapsed (in-game hours).
if isClient() then return end
require "Farming/SFarmingSystem"
require "Farming/SPlantGlobalObject"

local system = SFarmingSystem
local plant = SPlantGlobalObject

-- Wrapping the same functions twice would process each crop twice per check.
if system.rotCanWaitInstalled then return end

-- Each plot has one record. Include the floor so stacked plots stay independent.
-- Harvesting, reseeding and removal clear the record before the tile is reused.
local function key(p)
    return tostring(p.x) .. ":" .. tostring(p.y) .. ":" .. tostring(p.z)
end

-- World save data is shared across checks. Use the current mod ID as the namespace.
local function records()
    return ModData.getOrCreate("RotCanWait.Stages")
end

-- Store the previous policy per crop. A missing duration identifies a save
-- created before policy tracking, where an indefinite hold is possible.
local function applyPolicy(entry, mode, days, now)
    local previous = entry.duration

    -- Rebase the timer if the farming clock moved behind its recorded start.
    if now < entry.start then
        entry.start = now
        entry.graceUntil = nil
    end

    -- Only a change in duration can grant a new grace period. Repeated checks
    -- must leave the deadline fixed, including after a server restart.
    if previous ~= days then
        entry.graceUntil = nil
        if days > 0 then

            -- Legacy records omit duration. Give them the same fresh countdown
            -- as permanent holds converted to a timed policy on this check.
            if previous == nil or previous == 0 then
                entry.start = now
            elseif days < previous and math.max(entry.natural, entry.start + days * 24) <= now then

                -- Both the natural and shortened deadlines have passed. Allow
                -- one in-game day to harvest before the next stage can begin.
                entry.graceUntil = now + 24
            end
        end
    end
    if entry.graceUntil and entry.graceUntil <= now then entry.graceUntil = nil end
    entry.mode = mode
    entry.duration = days
end

-- Reconcile one plot with the current sandbox settings. Return true while
-- its deadline is protected so fertilizer can preserve that deadline.
local function sync(p, now)
    local data = records()
    local id = key(p)
    local entry = data[id]
    local opts = SandboxVars.RotCanWait or {}

    -- Modes: 1 = disabled, 2 = first harvest, 3 = seed-bearing harvest.
    -- Lua treats zero as truthy, so an explicit duration of 0 survives the default.
    local mode = opts.ProtectionMode or 3
    local days = opts.ProtectionDuration or 14
    local props = farming_vegetableconf.props[p.typeOfSeed]

    -- Stage describes the actual crop, while mode describes the requested policy.
    -- A crop that sets seed on its first harvest can have stage 3 in mode 2.
    local stage = p.hasSeed and 3 or 2
    local eligible = p.state == "seeded" and p.hasVegetable and props and p.nextGrowing

    -- Discard stale records without copying their deadline to a different stage.
    if entry and (not eligible or entry.crop ~= p.typeOfSeed or entry.stage ~= stage) then
        data[id] = nil
        entry = nil
    end

    -- The game increments nbOfGrow after processing the harvest stage.
    local target = mode == 2 and props and props.harvestLevel or (props and props.fullGrown)
    local selected = eligible and (mode == 2 or mode == 3)
        and target and p.nbOfGrow == target + 1 and (mode == 2 or p.hasSeed)
    
    -- A crop cannot go back to the first stage. Finish its existing final
    -- protection under the old policy. Single-stage crops still follow settings.
    local keepFinal = mode == 2 and not selected and entry and stage == 3
        and (entry.mode == 3 or entry.mode == nil)
    if not selected and not keepFinal then
        if entry then

            -- Disabling protection or releasing the first stage restores the
            -- original schedule. An overdue crop may advance during this check.
            p.nextGrowing = entry.natural
            data[id] = nil
        end
        return false
    end
    if not entry then

        -- Capture the unmodified deadline once, before applying any extension.
        entry = { crop = p.typeOfSeed, stage = stage, start = now, natural = p.nextGrowing }
        data[id] = entry
    end
    if keepFinal then
        mode = 3
        days = entry.duration or days
    end
    applyPolicy(entry, mode, days, now)

    -- For 0 days, keep the transition at least one hour ahead of every check.
    -- Timed holds use a fixed start. A longer natural stage always takes priority.
    local limit = days == 0 and now + 1 or entry.start + days * 24
    p.nextGrowing = math.max(entry.natural, limit, entry.graceUntil or 0)
    return true
end


-- Run before the game compares hoursElapsed with nextGrowing. The original
-- check still handles water, disease effects and plant health.
local check = system.checkPlant2
function system:checkPlant2(p)

    -- Also handles mature crops from older saves before the due-time check.
    if p then sync(p, self.hoursElapsed) end
    return check(self, p)
end

-- Let the game decide whether growth succeeded before protecting a new stage.
local grow = system.growPlant
function system:growPlant(p, nextGrowing, updateNbOfGrow)
    local oldStage = p.nbOfGrow
    grow(self, p, nextGrowing, updateNbOfGrow)

    -- A failed attempt at setting seed can schedule a vanilla retry.
    if p.nbOfGrow == oldStage and p.state == "seeded" then
        local entry = records()[key(p)]
        if entry then entry.natural = p.nextGrowing end
    end
    if p then sync(p, self.hoursElapsed) end
end

-- Fertilizer and compost share this method. Restore only the protected
-- timestamp after the game has applied the other effects.
local fertilize = plant.fertilize2
function plant:fertilize2(skill)
    local protected = sync(self, system.instance.hoursElapsed)
    local deadline = self.nextGrowing
    fertilize(self, skill)

    -- Keep vanilla health, yield and over-fertilization rules.
    if protected then self.nextGrowing = deadline end
end

-- Clear the old cycle first: harvesting a regrowing crop may call growPlant
-- inside the original harvest function and create a new record immediately.
local harvest = system.harvest
function system:harvest(p, player)
    records()[key(p)] = nil
    return harvest(self, p, player)
end

local seed = plant.seed
function plant:seed(typeOfSeed, skill)
    records()[key(self)] = nil
    return seed(self, typeOfSeed, skill)
end

local remove = plant.removeObject
function plant:removeObject()
    records()[key(self)] = nil
    return remove(self)
end

system.rotCanWaitInstalled = true
print("[RotCanWait] Active. Sandbox options: RotCanWait.ProtectionMode and RotCanWait.ProtectionDuration")