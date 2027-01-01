--[[
    NEXIS  v1.0.0  |  Blox Fruits utility hub
    ----------------------------------------------------------------------------
    * One self-contained file: own UI, no remote loader, no external UI library.
    * Network: only games.roblox.com, and only when you press "Server Hop".
    * Every game-specific path lives in the Game resolver. A module whose
      dependency is missing switches itself off and says why
      (Settings > Self-check).
    * Safe Mode (default ON): capped + jittered flight, rate-limited remotes,
      no speed hack / bring-mob / fast-attack. It lowers risk, it cannot remove
      it. Use an alt account.
    * Game paths come from community knowledge of earlier builds and were NOT
      verified in-game by the author. Run Settings > Self-check on your build.
]]

local ENV = (type(getgenv) == "function" and getgenv()) or _G
if type(ENV.__NEXIS) == "table" and type(ENV.__NEXIS.Unload) == "function" then
    pcall(ENV.__NEXIS.Unload)
end
if not game:IsLoaded() then
    game.Loaded:Wait()
end

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UIS = game:GetService("UserInputService")
local RS = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local CollectionService = game:GetService("CollectionService")
local VU = game:GetService("VirtualUser")
local StatSvc = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait()
    LocalPlayer = Players.LocalPlayer
end

--// ------------------------------------------------------------- constants
local VERSION = "1.0.0"
local FOLDER = "NEXIS"
-- FILL (optional): "rbxassetid://<id>" of your uploaded NEXIS emblem (square, emblem only).
-- Empty = the vector "N" is drawn. A square NEXIS/logo.png in the executor workspace also works.
local LOGO_IMAGE = ""
local SAFE_MAX_SPEED = 190
local HARD_MAX_SPEED = 350
local SEA_BY_PLACE = {
    [2753915549] = "Sea 1",
    [4442272183] = "Sea 2",
    [7449423635] = "Sea 3",
}
-- FILL (optional): quest NPC positions. Only needed if the game rejects StartQuest from a distance.
-- Stand next to the quest NPC, read HumanoidRootPart.Position, then add: BanditQuest1 = Vector3.new(x, y, z)
local QUEST_GIVERS = {}

local DEFAULTS = {
    SafeMode = true,
    Speed = 140,
    AutoFarm = false,
    AutoLevel = false,
    AutoPick = false,
    MobPick = "",
    AutoClick = false,
    Weapon = "Melee",
    Hover = 10,
    Radius = 900,
    Patrol = true,
    AutoBuso = true,
    AutoSkills = false,
    AutoChest = false,
    AutoFruit = false,
    AutoStore = false,
    AutoStats = false,
    StatTarget = "Melee",
    EspFruit = false,
    EspChest = false,
    EspMob = false,
    EspRange = 1500,
    Fullbright = false,
    Fov = 70,
    ZoomUnlock = false,
    Island = true,
    FpsBoost = false,
    HideFx = false,
    NoRender = false,
    FpsCap = 0,
    AntiAfk = true,
    Noclip = false,
    WaterWalk = false,
    AutoRejoin = true,
    ToggleKey = "RightControl",
}
-- anything that moves the character or blanks the screen is never auto-resumed on load
local NO_PERSIST = {
    AutoFarm = true, AutoLevel = true, AutoPick = true, AutoClick = true, AutoChest = true, AutoFruit = true,
    NoRender = true,
}
local OPTIONS = {
    Weapon = { "Melee", "Sword", "Gun", "Blox Fruit" },
    StatTarget = { "Melee", "Defense", "Sword", "Gun", "Demon Fruit" },
    ToggleKey = { "RightControl", "RightShift", "Insert", "K", "M" },
}
local LIMITS = {
    Speed = { 40, HARD_MAX_SPEED },
    Hover = { 3, 40 },
    Radius = { 150, 3000 },
    EspRange = { 200, 4000 },
    Fov = { 50, 120 },
    FpsCap = { 0, 240 },
}
local WEAK = { __mode = "k" }
local HOLD_NAME = HttpService:GenerateGUID(false)

--// ------------------------------------------------- forward declarations
local UI, Hooks = {}, {}
local Game, Data, Net, Sched, Char, Mover = {}, {}, {}, {}, {}, {}
local Perf = { fps = 60, n = 0, t = 0 }
local Combat, Target, Farm, Quest, Collect, Points = {}, {}, {}, {}, {}, {}
local Esp, Boost, Travel, Misc, Debug, Auto = {}, {}, {}, {}, {}, {}

--// ------------------------------------------------------------------ theme
local T = {
    BG = Color3.fromRGB(9, 13, 24),
    Panel = Color3.fromRGB(15, 22, 38),
    Panel2 = Color3.fromRGB(22, 32, 54),
    Stroke = Color3.fromRGB(36, 50, 78),
    Text = Color3.fromRGB(230, 236, 248),
    Sub = Color3.fromRGB(135, 150, 180),
    Off = Color3.fromRGB(48, 60, 86),
    Cyan = Color3.fromRGB(0, 212, 255),
    Blue = Color3.fromRGB(37, 125, 255),
    Gold = Color3.fromRGB(255, 184, 0),
    Peach = Color3.fromRGB(232, 150, 120),
    Good = Color3.fromRGB(70, 214, 140),
    Bad = Color3.fromRGB(255, 92, 106),
    Warn = Color3.fromRGB(255, 190, 70),
}
local BRAND = ColorSequence.new({
    ColorSequenceKeypoint.new(0, T.Cyan),
    ColorSequenceKeypoint.new(0.5, T.Blue),
    ColorSequenceKeypoint.new(1, T.Gold),
})
local SILVER = ColorSequence.new({
    ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
    ColorSequenceKeypoint.new(0.5, Color3.fromRGB(170, 182, 204)),
    ColorSequenceKeypoint.new(1, Color3.fromRGB(240, 244, 252)),
})

--// ---------------------------------------------------------------- helpers
local function rnd(a, b)
    return a + math.random() * (b - a)
end

local function posOf(inst)
    if typeof(inst) ~= "Instance" then
        return nil
    end
    if inst:IsA("BasePart") then
        return inst.Position
    elseif inst:IsA("Model") then
        local ok, cf = pcall(inst.GetPivot, inst)
        if ok and cf then
            return cf.Position
        end
    end
    return nil
end

local function stripLv(n)
    n = tostring(n or "")
    return (string.match(n, "^(.-)%s*%[Lv%.%s*%d+%]%s*$") or n)
end

--// ---------------------------------------------------------- janitor + log
local Janitor = { items = {} }

function Janitor.add(x)
    Janitor.items[#Janitor.items + 1] = x
    return x
end

function Janitor.connect(signal, fn)
    local c = signal:Connect(fn)
    Janitor.items[#Janitor.items + 1] = c
    return c
end

function Janitor.clean()
    for i = #Janitor.items, 1, -1 do
        local it = Janitor.items[i]
        Janitor.items[i] = nil
        pcall(function()
            local t = typeof(it)
            if t == "RBXScriptConnection" then
                it:Disconnect()
            elseif t == "Instance" then
                it:Destroy()
            elseif t == "function" then
                it()
            end
        end)
    end
end

local Log = { lines = {} }

function Log.add(msg)
    local l = Log.lines
    l[#l + 1] = os.date("%H:%M:%S") .. "  " .. tostring(msg)
    if #l > 120 then
        table.remove(l, 1)
    end
end

--// ----------------------------------------------------------------- config
local Cfg = {}
for k, v in pairs(DEFAULTS) do
    Cfg[k] = v
end

local function sanitize()
    for k, lim in pairs(LIMITS) do
        local v = tonumber(Cfg[k]) or DEFAULTS[k]
        Cfg[k] = math.clamp(v, lim[1], lim[2])
    end
    for k, list in pairs(OPTIONS) do
        if not table.find(list, Cfg[k]) then
            Cfg[k] = DEFAULTS[k]
        end
    end
    if Cfg.SafeMode then
        Cfg.Speed = math.min(Cfg.Speed, SAFE_MAX_SPEED)
    end
end

local FS = {
    ok = type(writefile) == "function"
        and type(readfile) == "function"
        and type(isfile) == "function"
        and type(isfolder) == "function"
        and type(makefolder) == "function",
}

local Config = { dirty = false }

local function cfgPath()
    return FOLDER .. "/config_" .. tostring(LocalPlayer.UserId) .. ".json"
end

function Config.load()
    if not FS.ok then
        return false, "executor has no file API"
    end
    local ok, raw = pcall(function()
        if isfile(cfgPath()) then
            return readfile(cfgPath())
        end
        return nil
    end)
    if not ok or type(raw) ~= "string" then
        return false, "no saved config yet"
    end
    local ok2, data = pcall(HttpService.JSONDecode, HttpService, raw)
    if not ok2 or type(data) ~= "table" then
        return false, "saved config unreadable"
    end
    for k, def in pairs(DEFAULTS) do
        local v = data[k]
        if v ~= nil and type(v) == type(def) and not NO_PERSIST[k] then
            Cfg[k] = v
        end
    end
    sanitize()
    return true
end

function Config.save()
    if not FS.ok then
        return false
    end
    local out = {}
    for k in pairs(DEFAULTS) do
        if not NO_PERSIST[k] then
            out[k] = Cfg[k]
        end
    end
    local ok = pcall(function()
        if not isfolder(FOLDER) then
            makefolder(FOLDER)
        end
        writefile(cfgPath(), HttpService:JSONEncode(out))
    end)
    if ok then
        Config.dirty = false
    end
    return ok
end

function Config.reset()
    for k, v in pairs(DEFAULTS) do
        Cfg[k] = v
    end
    Config.dirty = true
end

--// ---------------------------------------------------------- game resolver
function Game.remotes()
    return RS:FindFirstChild("Remotes")
end

function Game.commF()
    local r = Game.remotes()
    return r and r:FindFirstChild("CommF_")
end

function Game.enemies()
    return Workspace:FindFirstChild("Enemies")
end

function Game.origin()
    return Workspace:FindFirstChild("_WorldOrigin")
end

function Game.spawns()
    local o = Game.origin()
    return o and o:FindFirstChild("EnemySpawns")
end

function Game.locations()
    local o = Game.origin()
    return o and o:FindFirstChild("Locations")
end

function Game.sea()
    return SEA_BY_PLACE[game.PlaceId] or "Blox Fruits"
end

function Game.detected()
    return Game.commF() ~= nil and Game.enemies() ~= nil
end

function Data.node(name)
    local d = LocalPlayer:FindFirstChild("Data")
    return d and d:FindFirstChild(name)
end

function Data.level()
    local n = Data.node("Level")
    return n and tonumber(n.Value) or nil
end

function Data.points()
    local n = Data.node("Points")
    return n and tonumber(n.Value) or nil
end

--// ------------------------------------------ remote wrapper (rate limited)
Net.tokens = 3
Net.last = os.clock()

local function netRate()
    return Cfg.SafeMode and 3 or 10
end

function Net.take(timeout)
    local deadline = os.clock() + (timeout or 2)
    while true do
        local now = os.clock()
        Net.tokens = math.min(4, Net.tokens + (now - Net.last) * netRate())
        Net.last = now
        if Net.tokens >= 1 then
            Net.tokens = Net.tokens - 1
            return true
        end
        if now >= deadline then
            return false
        end
        task.wait(0.05)
    end
end

-- returns ok, result. Never throws, never hangs longer than ~5s.
function Net.invoke(...)
    local rf = Game.commF()
    if not rf then
        return false, "CommF_ missing"
    end
    if not Net.take(2) then
        return false, "rate-limited"
    end
    local args = table.pack(...)
    local done, ok, res = false, false, nil
    task.spawn(function()
        ok, res = pcall(function()
            return rf:InvokeServer(table.unpack(args, 1, args.n))
        end)
        done = true
    end)
    local t0 = os.clock()
    while not done and os.clock() - t0 < 5 do
        task.wait(0.05)
    end
    if not done then
        return false, "timeout"
    end
    return ok, res
end

--// ------------------------------------------------------------- character
function Char.root()
    local c = LocalPlayer.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

function Char.hum()
    local c = LocalPlayer.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end

function Char.alive()
    local h = Char.hum()
    return h ~= nil and h.Health > 0
end

Char.parts = {}

function Char.rebuild()
    table.clear(Char.parts)
    local c = LocalPlayer.Character
    if not c then
        return
    end
    for _, d in ipairs(c:GetDescendants()) do
        if d:IsA("BasePart") then
            Char.parts[#Char.parts + 1] = d
        end
    end
end

--// ---------------------------------------------------------------- mover
-- One writer for the character position. Straight-line flight at a capped,
-- slightly noisy speed; the BodyVelocity only exists while a target is set.
Mover.target = nil
Mover.arrived = true

function Mover.currentSpeed()
    local s = Cfg.Speed
    if Cfg.SafeMode then
        s = math.min(s, SAFE_MAX_SPEED)
        s = s * (1 + 0.06 * math.clamp(math.noise(os.clock() * 0.8, 7.31), -1, 1))
    end
    return math.clamp(s, 20, HARD_MAX_SPEED)
end

function Mover.set(cf)
    Mover.target = cf
    Mover.arrived = false
end

function Mover.stop()
    Mover.target = nil
    Mover.arrived = true
    local root = Char.root()
    local hold = root and root:FindFirstChild(HOLD_NAME)
    if hold then
        hold:Destroy()
    end
end

function Mover.step(dt)
    local goal = Mover.target
    if not goal then
        return
    end
    local root = Char.root()
    if not root or not Char.alive() then
        return
    end
    local hold = root:FindFirstChild(HOLD_NAME)
    if not hold then
        hold = Instance.new("BodyVelocity")
        hold.Name = HOLD_NAME
        hold.MaxForce = Vector3.new(1e9, 1e9, 1e9)
        hold.Velocity = Vector3.zero
        hold.Parent = root
    end
    local pos = root.Position
    local delta = goal.Position - pos
    local dist = delta.Magnitude
    local step = Mover.currentSpeed() * dt
    if dist <= math.max(step, 0.6) then
        root.CFrame = goal
        Mover.arrived = true
    else
        root.CFrame = CFrame.new(pos + delta.Unit * step) * (goal - goal.Position)
        Mover.arrived = false
    end
end

--// ------------------------------------------------------------- scheduler
-- One Heartbeat connection drives everything: frame counter, mover, and every
-- periodic task. Tasks never overlap (busy flag) and never kill the loop (pcall).
Sched.tasks = {}

function Sched.add(name, interval, gate, fn)
    Sched.tasks[#Sched.tasks + 1] = {
        name = name,
        interval = interval,
        gate = gate,
        fn = fn,
        acc = 0,
        busy = false,
    }
end

Janitor.connect(RunService.Heartbeat, function(dt)
    Perf.n = Perf.n + 1
    Perf.t = Perf.t + dt
    if Perf.t >= 0.5 then
        Perf.fps = Perf.n / Perf.t
        Perf.n, Perf.t = 0, 0
    end
    Mover.step(dt)
    for _, tk in ipairs(Sched.tasks) do
        tk.acc = math.min(tk.acc + dt, 10)
        if not tk.busy then
            local iv = tk.interval
            if type(iv) == "function" then
                iv = iv()
            end
            if tk.acc >= iv and (tk.gate == nil or tk.gate()) then
                tk.acc = 0
                tk.busy = true
                task.spawn(function()
                    local ok, err = pcall(tk.fn)
                    if not ok then
                        Log.add(tk.name .. ": " .. tostring(err))
                    end
                    tk.busy = false
                end)
            end
        end
    end
end)

-- noclip while flying or when the toggle is on
Janitor.connect(RunService.Stepped, function()
    if not (Cfg.Noclip or Mover.target) then
        return
    end
    local parts = Char.parts
    for i = 1, #parts do
        local p = parts[i]
        if p.CanCollide then
            p.CanCollide = false
        end
    end
end)

Janitor.connect(LocalPlayer.CharacterAdded, function()
    task.wait(0.6)
    Char.rebuild()
end)
Char.rebuild()

--// ================================================================== combat
local SKILL_KEYS = { Enum.KeyCode.Z, Enum.KeyCode.X, Enum.KeyCode.C, Enum.KeyCode.V }
local VIM
pcall(function()
    VIM = game:GetService("VirtualInputManager")
end)

Combat.lastClick = 0
Combat.lastBuso = 0
Combat.lastSkill = 0
Combat.skillIdx = 0

function Combat.findTool(kind)
    local c = LocalPlayer.Character
    local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
    for _, holder in ipairs({ c or false, bp or false }) do
        if holder then
            for _, t in ipairs(holder:GetChildren()) do
                if t:IsA("Tool") and t.ToolTip == kind then
                    return t
                end
            end
        end
    end
    return nil
end

function Combat.equip(kind)
    local c = LocalPlayer.Character
    local hum = Char.hum()
    if not c or not hum then
        return nil
    end
    local held = c:FindFirstChildOfClass("Tool")
    if held and held.ToolTip == kind then
        return held
    end
    local t = Combat.findTool(kind)
    if t then
        pcall(hum.EquipTool, hum, t)
    end
    return t
end

-- plain M1 click; the interval is jittered in Safe Mode
function Combat.attack()
    local now = os.clock()
    local gap = Cfg.SafeMode and rnd(0.15, 0.28) or 0.1
    if now - Combat.lastClick < gap then
        return
    end
    Combat.lastClick = now
    local c = LocalPlayer.Character
    local tool = c and c:FindFirstChildOfClass("Tool")
    if tool then
        pcall(tool.Activate, tool)
    end
    pcall(function()
        local cf = Workspace.CurrentCamera.CFrame
        VU:CaptureController()
        VU:Button1Down(Vector2.new(0, 0), cf)
        task.delay(0.04, function()
            pcall(VU.Button1Up, VU, Vector2.new(0, 0), cf)
        end)
    end)
end

function Combat.key(code)
    if not VIM then
        return
    end
    task.spawn(function()
        pcall(function()
            VIM:SendKeyEvent(true, code, false, game)
        end)
        task.wait(rnd(0.05, 0.12))
        pcall(function()
            VIM:SendKeyEvent(false, code, false, game)
        end)
    end)
end

function Combat.maintain()
    local now = os.clock()
    if Cfg.AutoBuso and now - Combat.lastBuso > 4 then
        Combat.lastBuso = now
        local c = LocalPlayer.Character
        if c and not c:FindFirstChild("HasBuso") then
            Net.invoke("Buso")
        end
    end
    if Cfg.AutoSkills and now - Combat.lastSkill > rnd(1.1, 1.8) then
        Combat.lastSkill = now
        Combat.skillIdx = (Combat.skillIdx % #SKILL_KEYS) + 1
        Combat.key(SKILL_KEYS[Combat.skillIdx])
    end
end

--// ================================================================ targeting
Target.known = nil
Target.knownN = 0
Target.knownAt = 0
Target.visited = setmetatable({}, WEAK)

local function lvOf(mob, hum)
    local s = (hum and hum.DisplayName or "") .. " " .. mob.Name
    return tonumber(string.match(s, "%[Lv%.%s*(%d+)%]"))
end

function Target.valid(m)
    if not m:IsA("Model") then
        return nil
    end
    local h = m:FindFirstChildOfClass("Humanoid")
    local r = m:FindFirstChild("HumanoidRootPart")
    if h and r and h.Health > 0 then
        return h, r
    end
    return nil
end

-- nearest live mob; nameSet filters by name, maxLevel prefers the strongest mob you can take
function Target.nearest(radius, nameSet, maxLevel)
    local folder = Game.enemies()
    local root = Char.root()
    if not folder or not root then
        return nil
    end
    local origin = root.Position
    local best, bestScore
    for _, m in ipairs(folder:GetChildren()) do
        local h, r = Target.valid(m)
        if h then
            local d = (r.Position - origin).Magnitude
            if d <= radius then
                local ok = true
                if nameSet then
                    ok = nameSet[stripLv(m.Name)] or nameSet[stripLv(h.DisplayName)]
                end
                local lv = lvOf(m, h)
                if ok and maxLevel and lv and lv > maxLevel then
                    ok = false
                end
                if ok then
                    local score = d
                    if maxLevel and lv then
                        score = d - lv * 12
                    end
   
