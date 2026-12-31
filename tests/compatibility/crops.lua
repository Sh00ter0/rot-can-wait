local S = SFarmingSystem
local opts = SandboxVars.RotCanWait
local function noop() end
S.instance = S
S.checkPlantSquare, S.diseaseThis, S.checkWater = noop, noop, noop
local crops = farming_vegetableconf
crops.calcWater = function() return 0 end
crops.calcDisease = function() return 0 end
crops.getObjectName = function() return "test" end
crops.getSpriteName = noop
-- Isolate harvest bookkeeping from inventory and XP calculations.
Perks = { Farming = 1 }
local player = { getPerkLevel = function() return 0 end }
function getVegetablesNumber() return 0 end
function sendAddItemsToContainer() end
function player:getInventory() return { AddItems = noop } end

local function sample(k, n)
    saved = {}
    S.hoursElapsed = 1000
    return setmetatable({
        x = 1, y = 2, z = 0, typeOfSeed = k, nbOfGrow = n, state = "seeded",
        health = 100, waterLvl = 80, mildewLvl = 0, fertilizer = 0,
        hasVegetable = false, hasSeed = false, setObjectName = noop,
        saveData = noop, addIcon = noop, checkStat = noop, removeIsoObject = noop,
        harvestThis = function(p) p.state = "harvested" end,
        rottenThis = function(p) p.state = "rotten" end
    }, { __index = SPlantGlobalObject })
end

local function tick(p, hour)
    S.hoursElapsed = hour
    S:checkPlant2(p)
end

-- Run each crop independently so a failure identifies the affected species.
function checkCrop(k)
    local v = crops.props[k]
    local first = v.harvestLevel < v.fullGrown
    local function setup(mode, days)
        opts.ProtectionMode, opts.ProtectionDuration = mode, days
        local n = mode == 2 and v.harvestLevel or v.fullGrown
        local p = sample(k, n)
        S:growPlant(p, nil, true)
        return p, n
    end

    local basic = 0
    for mode = 1, 3 do
        for _, days in ipairs({0, 14, 365}) do
            local p, n = setup(mode, days)
            if mode == 1 then
                assert(p.nextGrowing < 1100 and not next(saved))
                local before = p.nextGrowing
                p:fertilize({})
                assert(p.nextGrowing < before)
            else
                local finish = 1000 + days * 24
                if days > 0 then assert(p.nextGrowing == finish) end
                local deadline = p.nextGrowing
                p:fertilize({})
                assert(p.nextGrowing == deadline)
                p:fertilize({compost = true})
                assert(p.nextGrowing == deadline)
                p:fertilize({})
                assert(p.health == 75)
                tick(p, days == 0 and 90000 or finish - 1)
                assert(p.state == "seeded" and p.nbOfGrow == n + 1)
                if days == 0 then opts.ProtectionMode = 1 end
                tick(p, days == 0 and 90001 or finish)
                if mode == 2 and first then
                    assert(p.hasSeed and p.nextGrowing < S.hoursElapsed + 30)
                else
                    assert(p.state == "rotten")
                end
            end
            basic = basic + 1
        end
    end

    opts.ProtectionMode, opts.ProtectionDuration = 3, 14
    local p = sample(k, v.fullGrown + 1)
    p.hasVegetable, p.hasSeed, p.nextGrowing = true, true, 990
    tick(p, 1000)
    assert(p.nextGrowing == 1336)
    tick(p, 1200)
    assert(p.nextGrowing == 1336)
    opts.ProtectionDuration = 30
    tick(p, 1210)
    assert(p.nextGrowing == 1720)
    S:harvest(p, player)
    assert(not next(saved))
    basic = basic + 1

    p = sample(k, v.fullGrown + 1)
    p.hasVegetable, p.hasSeed, p.nextGrowing = true, true, 2000
    tick(p, 1000)
    p:fertilize({})
    assert(p.nextGrowing == 2000)
    p:removeObject()
    assert(not next(saved))
    basic = basic + 1

    local transitions = 0
    -- Permanent to timed, including compost on the last protected hour.
    p = setup(3, 0)
    tick(p, 3000)
    opts.ProtectionDuration = 14
    tick(p, 3001)
    assert(p.nextGrowing == 3337)
    tick(p, 3336)
    p:fertilize({compost = true})
    assert(p.nextGrowing == 3337)
    tick(p, 3337)
    assert(p.state == "rotten")
    transitions = transitions + 1

    -- Shortening an overdue timer grants exactly one day.
    p = setup(3, 30)
    opts.ProtectionDuration = 14
    tick(p, 1600)
    assert(p.nextGrowing == 1624)
    tick(p, 1623)
    assert(p.nextGrowing == 1624)
    tick(p, 1624)
    assert(p.state == "rotten")
    transitions = transitions + 1

    p = setup(3, 30)
    opts.ProtectionDuration = 14
    tick(p, 1100)
    assert(p.nextGrowing == 1336)
    opts.ProtectionDuration = 30
    tick(p, 1200)
    assert(p.nextGrowing == 1720)
    opts.ProtectionDuration = 0
    tick(p, 1500)
    tick(p, 5000)
    assert(p.nextGrowing == 5001)
    transitions = transitions + 1

    -- Records created before policy tracking.
    p = setup(3, 0)
    saved["1:2:0"].duration, saved["1:2:0"].mode = nil, nil
    opts.ProtectionDuration = 14
    tick(p, 5000)
    tick(p, 5100)
    assert(p.nextGrowing == 5336)
    transitions = transitions + 1

    p = setup(3, 0)
    opts.ProtectionMode, opts.ProtectionDuration = 2, 14
    tick(p, 3000)
    tick(p, 3336)
    if first then
        assert(p.nextGrowing == 3337)
        tick(p, 4000)
        assert(p.nextGrowing == 4001)
    else
        assert(p.state == "rotten")
    end
    transitions = transitions + 1

    p = setup(2, 0)
    opts.ProtectionMode = 3
    tick(p, 2000)
    assert(p.hasSeed and p.state == "seeded")
    tick(p, 3000)
    assert(p.state == "seeded")
    transitions = transitions + 1

    p = setup(3, 30)
    opts.ProtectionDuration = 14
    tick(p, 1500)
    opts.ProtectionDuration = 0
    tick(p, 1510)
    assert(saved["1:2:0"].graceUntil == nil)
    opts.ProtectionMode = 1
    tick(p, 1511)
    assert(p.state == "rotten" and not next(saved))
    transitions = transitions + 1

    -- Recreate the saved table to simulate restoring a grace period.
    p = setup(3, 30)
    opts.ProtectionDuration = 14
    tick(p, 1500)
    local persisted = {}
    for a, b in pairs(saved["1:2:0"]) do persisted[a] = b end
    saved = { ["1:2:0"] = persisted }
    tick(p, 1510)
    assert(p.nextGrowing == 1524)
    return basic, transitions + 1
end
