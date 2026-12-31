-- Only the server-side Lua runtime and game-facing services are simulated.
local function noop() end
local function derive() return {} end
SGlobalObjectSystem = { derive = derive, RegisterSystemClass = noop }
SGlobalObject = { derive = derive }
Events = { EveryTenMinutes = { Add = noop } }
require = noop
function isClient() return false end
function getCore() return { getDebug = function() return false end } end
function getClimateManager() return { getSeasonName = function() return "Summer" end } end
function ZombRand() return 12 end
function getSandboxOptions()
    return { getOptionByName = function(_, key)
        return { getValue = function()
            if key == "PlantGrowingSeasons" then return true end
            return 100
        end }
    end }
end
SandboxVars = { RotCanWait = {} }
ModData = { getOrCreate = function() return saved end }
