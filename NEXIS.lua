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
    [79091703265657] = "Sea 2", -- seen as serverplaceid in a Sea 2 developer console (build v31.0.3)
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

-- Sea label: known place ids first, then the version tag the game draws on the HUD
-- (for example "v31.0.3-Sea2 : ebc2dd6b"), so new place ids still get the right name.
function Game.sea()
    local known = SEA_BY_PLACE[game.PlaceId]
    if known then
        return known
    end
    if Game.seaCache then
        return Game.seaCache
    end
    local now = os.clock()
    if Game.seaTry and now - Game.seaTry < 30 then
        return "Blox Fruits"
    end
    Game.seaTry = now
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        for _, d in ipairs(pg:GetDescendants()) do
            if d:IsA("TextLabel") then
                local n = string.match(d.Text, "%-Sea(%d)")
                if n then
                    Game.seaCache = "Sea " .. n
                    return Game.seaCache
                end
            end
        end
    end
    return "Blox Fruits"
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
                    if not bestScore or score < bestScore then
                        best, bestScore = m, score
                    end
                end
            end
        end
    end
    return best
end

function Target.knownNames()
    local now = os.clock()
    if Target.known and now - Target.knownAt < 6 then
        return Target.known
    end
    local set, n = {}, 0
    local sp = Game.spawns()
    if sp then
        for _, c in ipairs(sp:GetChildren()) do
            set[stripLv(c.Name)] = true
            n = n + 1
        end
    end
    local en = Game.enemies()
    if en then
        for _, c in ipairs(en:GetChildren()) do
            set[stripLv(c.Name)] = true
            n = n + 1
        end
    end
    Target.known, Target.knownN, Target.knownAt = set, n, now
    return set
end

function Target.patrolPoint(nameSet, radius)
    local sp = Game.spawns()
    local root = Char.root()
    if not sp or not root then
        return nil
    end
    local now = os.clock()
    local best, bestPos, bestD
    for _, c in ipairs(sp:GetChildren()) do
        if not nameSet or nameSet[stripLv(c.Name)] then
            local p = posOf(c)
            if p then
                local d = (p - root.Position).Magnitude
                local seen = Target.visited[c]
                if d > 25 and d <= radius * 2.5 and (not seen or now - seen > 25) then
                    if not bestD or d < bestD then
                        best, bestPos, bestD = c, p, d
                    end
                end
            end
        end
    end
    return best, bestPos
end

--// ===================================================================== farm
Farm.status = "Idle"
Farm.patrol = nil

function Farm.step(nameSet, maxLevel)
    local root = Char.root()
    if not root then
        return
    end
    Combat.equip(Cfg.Weapon)
    Combat.maintain()
    local mob = Target.nearest(Cfg.Radius, nameSet, maxLevel)
    if mob then
        Farm.patrol = nil
        local r = mob:FindFirstChild("HumanoidRootPart")
        if not r then
            return
        end
        local pos = (r.CFrame * CFrame.new(0, Cfg.Hover, 3)).Position
        local look = Vector3.new(r.Position.X, pos.Y, r.Position.Z)
        local cf
        if (look - pos).Magnitude > 0.2 then
            cf = CFrame.lookAt(pos, look)
        else
            cf = CFrame.new(pos)
        end
        Mover.set(cf)
        if (root.Position - pos).Magnitude < 14 then
            Combat.attack()
            Farm.status = "Fighting " .. stripLv(mob.Name)
        else
            Farm.status = "Moving to " .. stripLv(mob.Name)
        end
        return
    end
    if Cfg.Patrol then
        local now = os.clock()
        if not Farm.patrol then
            local inst, p = Target.patrolPoint(nameSet, Cfg.Radius)
            if inst then
                Farm.patrol = { inst = inst, pos = p, t0 = now }
            end
        end
        local pt = Farm.patrol
        if pt then
            local goal = CFrame.new(pt.pos + Vector3.new(0, Cfg.Hover + 6, 0))
            Mover.set(goal)
            Farm.status = "Patrolling spawn points"
            if (root.Position - goal.Position).Magnitude < 20 or now - pt.t0 > 45 then
                Target.visited[pt.inst] = now
                Farm.patrol = nil
                task.wait(rnd(0.8, 1.4))
            end
            return
        end
    end
    Mover.set(root.CFrame)
    Farm.status = "Waiting for mobs"
end

--// =================================================================== quests
Quest.list = {}
Quest.loaded = false
Quest.detail = "not loaded"
Quest.fails = 0
Quest.blocked = nil

function Quest.gui()
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    local main = pg and pg:FindFirstChild("Main")
    return main and main:FindFirstChild("Quest")
end

function Quest.active()
    local q = Quest.gui()
    return q ~= nil and q.Visible
end

function Quest.title()
    local q = Quest.gui()
    local c = q and q:FindFirstChild("Container")
    local qt = c and c:FindFirstChild("QuestTitle")
    local tl = qt and qt:FindFirstChild("Title")
    if tl and tl:IsA("TextLabel") then
        return tl.Text
    end
    return nil
end

-- reads the game's own quest table; keeps single-mob quests that need 2+ kills
function Quest.load()
    Quest.list = {}
    local m = RS:FindFirstChild("Quests")
    if not m then
        Quest.loaded, Quest.detail = false, "ReplicatedStorage.Quests not found"
        return false
    end
    if not m:IsA("ModuleScript") then
        Quest.loaded, Quest.detail = false, "Quests is not a ModuleScript"
        return false
    end
    local ok, data = pcall(require, m)
    if not ok or type(data) ~= "table" then
        Quest.loaded, Quest.detail = false, "require(Quests) failed"
        return false
    end
    for key, tiers in pairs(data) do
        if type(key) == "string" and type(tiers) == "table" then
            for idx, info in pairs(tiers) do
                if type(idx) == "number" and type(info) == "table"
                    and type(info.LevelReq) == "number" and type(info.Task) == "table" then
                    local mob, need, n = nil, 0, 0
                    for mobName, cnt in pairs(info.Task) do
                        n = n + 1
                        mob = stripLv(mobName)
                        need = tonumber(cnt) or 0
                    end
                    if n == 1 and mob and need >= 2 then
                        Quest.list[#Quest.list + 1] = {
                            key = key, index = idx, level = info.LevelReq, mob = mob, need = need,
                        }
                    end
                end
            end
        end
    end
    table.sort(Quest.list, function(a, b)
        if a.level ~= b.level then
            return a.level < b.level
        end
        return a.key < b.key
    end)
    Quest.loaded = #Quest.list > 0
    if Quest.loaded then
        Quest.detail = tostring(#Quest.list) .. " mob quests parsed"
    else
        Quest.detail = "module found, no usable entries (schema changed?)"
    end
    return Quest.loaded
end

function Quest.schema()
    local m = RS:FindFirstChild("Quests")
    if not m then
        return "Quests module missing"
    end
    local ok, data = pcall(require, m)
    if not ok or type(data) ~= "table" then
        return "require failed"
    end
    local out, n = {}, 0
    for key, tiers in pairs(data) do
        n = n + 1
        if n <= 4 and type(tiers) == "table" then
            for idx, info in pairs(tiers) do
                if type(info) == "table" then
                    local ks = {}
                    for k, v in pairs(info) do
                        ks[#ks + 1] = tostring(k) .. ":" .. typeof(v)
                    end
                    table.sort(ks)
                    out[#out + 1] = tostring(key) .. "[" .. tostring(idx) .. "]={" .. table.concat(ks, ",") .. "}"
                    break
                end
            end
        end
    end
    return table.concat(out, " | ")
end

-- best quest the player qualifies for whose mob exists in this sea
function Quest.pick(level)
    local known = Target.knownNames()
    local useKnown = Target.knownN > 0
    local best
    for _, q in ipairs(Quest.list) do
        if q.level <= level and (not useKnown or known[q.mob]) then
            best = q
        end
    end
    return best
end

function Quest.tryStart(q)
    Farm.status = "Starting quest " .. q.key
    local giver = QUEST_GIVERS[q.key]
    if giver then
        Mover.set(CFrame.new(giver))
        local t0 = os.clock()
        while not Mover.arrived and os.clock() - t0 < 60 and Cfg.AutoLevel and Char.alive() do
            task.wait(0.1)
        end
    end
    Net.invoke("StartQuest", q.key, q.index)
    task.wait(0.9)
    if Quest.active() then
        Quest.fails = 0
        return true
    end
    Quest.fails = Quest.fails + 1
    if Quest.fails >= 3 then
        Quest.blocked = q.key .. tostring(q.index) .. ":" .. tostring(Data.level())
        Quest.fails = 0
        UI.notify(
            "Auto Level",
            "StartQuest rejected 3x (probably needs the NPC position). Farming "
                .. q.mob .. " without the quest. See Settings > Copy debug dump.",
            "warn",
            8
        )
    end
    return false
end

function Quest.step()
    local lvl = Data.level()
    if not lvl then
        Farm.step(nil, nil)
        return
    end
    local q = Quest.loaded and Quest.pick(lvl) or nil
    if not q then
        -- no quest data on this build: fall back to the strongest mob in range that fits the level
        Farm.step(nil, lvl + 3)
        return
    end
    local blockedKey = q.key .. tostring(q.index) .. ":" .. tostring(lvl)
    if not Quest.active() then
        if Quest.blocked ~= blockedKey then
            Quest.tryStart(q)
        end
    else
        local title = Quest.title()
        if title and not string.find(title, q.mob, 1, true) then
            Net.invoke("AbandonQuest")
            task.wait(0.8)
        end
    end
    Farm.step({ [q.mob] = true }, nil)
end

--// ================================================================== collect
Collect.skip = setmetatable({}, WEAK)
Collect.storeFail = 0

function Collect.waitArrive(timeout, flag)
    local t0 = os.clock()
    while not Mover.arrived and os.clock() - t0 < timeout and Cfg[flag] and Char.alive() do
        task.wait(0.06)
    end
end

function Collect.chests()
    local seen, out = {}, {}
    local function add(c)
        if c and not seen[c] and c.Parent then
            seen[c] = true
            out[#out + 1] = c
        end
    end
    local ok, tagged = pcall(function()
        return CollectionService:GetTagged("_ChestTagged")
    end)
    if ok then
        for _, c in ipairs(tagged) do
            add(c)
        end
    end
    local cm = Workspace:FindFirstChild("ChestModels")
    if cm then
        for _, c in ipairs(cm:GetChildren()) do
            add(c)
        end
    end
    for _, c in ipairs(Workspace:GetChildren()) do
        if string.match(c.Name, "^Chest%d") then
            add(c)
        end
    end
    return out
end

function Collect.chestStep()
    local root = Char.root()
    if not root then
        return false
    end
    local now = os.clock()
    local best, bestP, bestD
    for _, c in ipairs(Collect.chests()) do
        if not (Collect.skip[c] and Collect.skip[c] > now) then
            local p = posOf(c)
            if p then
                local d = (p - root.Position).Magnitude
                if not bestD or d < bestD then
                    best, bestP, bestD = c, p, d
                end
            end
        end
    end
    if not best then
        return false
    end
    Farm.status = "Collecting chest"
    Mover.set(CFrame.new(bestP + Vector3.new(0, 2, 0)))
    Collect.waitArrive(bestD / math.max(40, Mover.currentSpeed()) + 6, "AutoChest")
    task.wait(rnd(0.35, 0.6))
    if best.Parent then
        Collect.skip[best] = os.clock() + 90
    end
    return true
end

function Collect.fruits()
    local out = {}
    for _, c in ipairs(Workspace:GetChildren()) do
        if c:IsA("Tool") and string.find(c.Name, "Fruit", 1, true) then
            local h = c:FindFirstChild("Handle")
            if h and h:IsA("BasePart") then
                out[#out + 1] = c
            end
        end
    end
    return out
end

function Collect.fruitStep()
    local root = Char.root()
    if not root then
        return false
    end
    local now = os.clock()
    local best, handle, bestD
    for _, f in ipairs(Collect.fruits()) do
        if not (Collect.skip[f] and Collect.skip[f] > now) then
            local h = f:FindFirstChild("Handle")
            if h then
                local d = (h.Position - root.Position).Magnitude
                if not bestD or d < bestD then
                    best, handle, bestD = f, h, d
                end
            end
        end
    end
    if not best then
        return false
    end
    Farm.status = "Collecting " .. best.Name
    Mover.set(CFrame.new(handle.Position + Vector3.new(0, 3, 0)))
    Collect.waitArrive(bestD / math.max(40, Mover.currentSpeed()) + 6, "AutoFruit")
    task.wait(rnd(0.5, 0.9))
    if best.Parent == Workspace then
        Collect.skip[best] = os.clock() + 60
    else
        UI.notify("Fruit", "Picked up " .. best.Name, "ok", 3)
    end
    return true
end

function Collect.store()
    local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
    local c = LocalPlayer.Character
    for _, holder in ipairs({ c or false, bp or false }) do
        if holder then
            for _, tool in ipairs(holder:GetChildren()) do
                if tool:IsA("Tool") and tool.ToolTip == "Blox Fruit" then
                    local nm = tool:GetAttribute("OriginalName") or tool.Name
                    Net.invoke("StoreFruit", nm, tool)
                    task.wait(0.5)
                    local p = tool.Parent
                    if p ~= nil and (p == bp or p == c) then
                        Collect.storeFail = Collect.storeFail + 1
                        if Collect.storeFail >= 5 then
                            Cfg.AutoStore = false
                            if UI.controls.AutoStore then
                                UI.controls.AutoStore.set(false, true)
                            end
                            UI.notify("Auto Store", "StoreFruit never took effect (args changed?). Turned off.", "bad", 6)
                            Collect.storeFail = 0
                        end
                    else
                        Collect.storeFail = 0
                    end
                    return
                end
            end
        end
    end
end

--// ================================================================== stats
Points.chunkAll = true
Points.fail = 0

function Points.step()
    local pts = Data.points()
    if not pts or pts <= 0 then
        return
    end
    local amount = Points.chunkAll and pts or 1
    Net.invoke("AddPoint", Cfg.StatTarget, amount)
    task.wait(0.45)
    local now = Data.points()
    if now and now >= pts then
        if Points.chunkAll then
            Points.chunkAll = false
        else
            Points.fail = Points.fail + 1
            if Points.fail >= 4 then
                Cfg.AutoStats = false
                if UI.controls.AutoStats then
                    UI.controls.AutoStats.set(false, true)
                end
                UI.notify("Auto Stats", "AddPoint rejected 4x. Turned off (remote/args changed?).", "bad", 6)
                Points.fail = 0
            end
        end
    else
        Points.fail = 0
    end
end

--// ===================================================================== esp
Esp.tags = {}

function Esp.make(adornee)
    local bb = Instance.new("BillboardGui")
    bb.Name = "t"
    bb.AlwaysOnTop = true
    bb.LightInfluence = 0
    bb.Size = UDim2.fromOffset(190, 18)
    bb.StudsOffset = Vector3.new(0, 3, 0)
    bb.Adornee = adornee
    local lbl = Instance.new("TextLabel")
    lbl.BackgroundTransparency = 1
    lbl.Size = UDim2.fromScale(1, 1)
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 13
    lbl.TextStrokeTransparency = 0.35
    lbl.Text = ""
    lbl.Parent = bb
    bb.Parent = UI.espFolder
    return { gui = bb, label = lbl }
end

function Esp.clear()
    for adornee, tag in pairs(Esp.tags) do
        pcall(function()
            tag.gui:Destroy()
        end)
        Esp.tags[adornee] = nil
    end
end

function Esp.refresh()
    local root = Char.root()
    if not root or not UI.espFolder then
        Esp.clear()
        return
    end
    local origin = root.Position
    local range = Cfg.EspRange
    local want = {}
    if Cfg.EspFruit then
        for _, f in ipairs(Collect.fruits()) do
            local h = f:FindFirstChild("Handle")
            if h then
                local d = math.floor((h.Position - origin).Magnitude)
                want[h] = { text = string.format("%s  %dm", f.Name, d), color = T.Gold }
            end
        end
    end
    if Cfg.EspChest then
        for _, c in ipairs(Collect.chests()) do
            local p = posOf(c)
            if p and (p - origin).Magnitude <= range then
                local a = c:IsA("BasePart") and c or c:FindFirstChildWhichIsA("BasePart", true)
                if a then
                    want[a] = { text = string.format("Chest  %dm", math.floor((p - origin).Magnitude)), color = T.Cyan }
                end
            end
        end
    end
    if Cfg.EspMob then
        local en = Game.enemies()
        if en then
            local list = {}
            for _, m in ipairs(en:GetChildren()) do
                local h, r = Target.valid(m)
                if h then
                    local d = (r.Position - origin).Magnitude
                    if d <= range then
                        list[#list + 1] = { r = r, m = m, h = h, d = d }
                    end
                end
            end
            table.sort(list, function(a, b)
                return a.d < b.d
            end)
            for i = 1, math.min(#list, 30) do
                local it = list[i]
                want[it.r] = {
                    text = string.format(
                        "%s  %d/%d  %dm",
                        stripLv(it.m.Name),
                        math.floor(it.h.Health),
                        math.floor(it.h.MaxHealth),
                        math.floor(it.d)
                    ),
                    color = T.Bad,
                }
            end
        end
    end
    for adornee, tag in pairs(Esp.tags) do
        if not want[adornee] or not adornee.Parent then
            pcall(function()
                tag.gui:Destroy()
            end)
            Esp.tags[adornee] = nil
        end
    end
    for adornee, info in pairs(want) do
        local tag = Esp.tags[adornee]
        if not tag then
            tag = Esp.make(adornee)
            Esp.tags[adornee] = tag
        end
        tag.label.Text = info.text
        tag.label.TextColor3 = info.color
    end
end

--// ================================================================== boost
-- Lag fixer. Everything it touches is remembered and restored when you turn it off.
local FX_CLASSES = {
    ParticleEmitter = true, Trail = true, Beam = true, Smoke = true, Fire = true, Sparkles = true,
}
Boost.parts = setmetatable({}, WEAK)
Boost.decals = setmetatable({}, WEAK)
Boost.fx = setmetatable({}, WEAK)
Boost.token = 0

local function inCharacter(d)
    local m = d:FindFirstAncestorOfClass("Model")
    return m ~= nil and m:FindFirstChildOfClass("Humanoid") ~= nil
end

function Boost.touch(d)
    if Cfg.FpsBoost then
        if d:IsA("BasePart") and not d:IsA("Terrain") then
            if not Boost.parts[d] and not inCharacter(d) then
                Boost.parts[d] = { d.Material, d.Reflectance, d.CastShadow }
                d.Material = Enum.Material.Plastic
                d.Reflectance = 0
                d.CastShadow = false
            end
        elseif d:IsA("Decal") or d:IsA("Texture") then
            if Boost.decals[d] == nil and not inCharacter(d) then
                Boost.decals[d] = d.Transparency
                d.Transparency = 1
            end
        end
    end
    if Cfg.HideFx and FX_CLASSES[d.ClassName] and Boost.fx[d] == nil then
        Boost.fx[d] = d.Enabled
        d.Enabled = false
    end
end

function Boost.watch()
    if Boost.conn then
        return
    end
    Boost.conn = Workspace.DescendantAdded:Connect(function(d)
        if Cfg.FpsBoost or Cfg.HideFx then
            pcall(Boost.touch, d)
        end
    end)
    Janitor.add(Boost.conn)
end

function Boost.lighting(on)
    if on then
        if not Boost.light then
            Boost.light = { GlobalShadows = Lighting.GlobalShadows, effects = {} }
            for _, e in ipairs(Lighting:GetChildren()) do
                if e:IsA("PostEffect") then
                    Boost.light.effects[e] = e.Enabled
                end
            end
        end
        Lighting.GlobalShadows = false
        for e in pairs(Boost.light.effects) do
            pcall(function()
                e.Enabled = false
            end)
        end
    elseif Boost.light then
        Lighting.GlobalShadows = Boost.light.GlobalShadows
        for e, v in pairs(Boost.light.effects) do
            pcall(function()
                e.Enabled = v
            end)
        end
        Boost.light = nil
    end
end

function Boost.terrain(on)
    local t = Workspace:FindFirstChildOfClass("Terrain")
    if not t then
        return
    end
    if on then
        if not Boost.water then
            Boost.water = {
                WaterWaveSize = t.WaterWaveSize,
                WaterWaveSpeed = t.WaterWaveSpeed,
                WaterReflectance = t.WaterReflectance,
            }
        end
        pcall(function()
            t.WaterWaveSize = 0
            t.WaterWaveSpeed = 0
            t.WaterReflectance = 0
        end)
    elseif Boost.water then
        for k, v in pairs(Boost.water) do
            pcall(function()
                t[k] = v
            end)
        end
        Boost.water = nil
    end
end

function Boost.apply()
    Boost.token = Boost.token + 1
    local my = Boost.token
    pcall(function()
        local r = settings().Rendering
        if Boost.quality == nil then
            Boost.quality = r.QualityLevel
        end
        r.QualityLevel = Enum.QualityLevel.Level01
    end)
    Boost.lighting(true)
    Boost.terrain(true)
    Boost.watch()
    task.spawn(function()
        local list = Workspace:GetDescendants()
        for i = 1, #list do
            if Boost.token ~= my then
                return
            end
            pcall(Boost.touch, list[i])
            if i % 400 == 0 then
                task.wait()
            end
        end
    end)
end

function Boost.restore()
    Boost.token = Boost.token + 1
    Boost.lighting(false)
    Boost.terrain(false)
    if Boost.quality ~= nil then
        local q = Boost.quality
        Boost.quality = nil
        pcall(function()
            settings().Rendering.QualityLevel = q
        end)
    end
    local list = {}
    for d, v in pairs(Boost.parts) do
        list[#list + 1] = { d, v }
    end
    Boost.parts = setmetatable({}, WEAK)
    for d, v in pairs(Boost.decals) do
        pcall(function()
            d.Transparency = v
        end)
    end
    Boost.decals = setmetatable({}, WEAK)
    task.spawn(function()
        for i, it in ipairs(list) do
            pcall(function()
                it[1].Material = it[2][1]
                it[1].Reflectance = it[2][2]
                it[1].CastShadow = it[2][3]
            end)
            if i % 400 == 0 then
                task.wait()
            end
        end
    end)
end

function Boost.setFx(on)
    if on then
        Boost.watch()
        task.spawn(function()
            local list = Workspace:GetDescendants()
            for i = 1, #list do
                if not Cfg.HideFx then
                    return
                end
                local d = list[i]
                if FX_CLASSES[d.ClassName] and Boost.fx[d] == nil then
                    pcall(function()
                        Boost.fx[d] = d.Enabled
                        d.Enabled = false
                    end)
                end
                if i % 600 == 0 then
                    task.wait()
                end
            end
        end)
    else
        for d, v in pairs(Boost.fx) do
            pcall(function()
                d.Enabled = v
            end)
        end
        Boost.fx = setmetatable({}, WEAK)
    end
end

function Boost.cap(v)
    if type(setfpscap) ~= "function" then
        return false
    end
    if Boost.origCap == nil then
        Boost.origCap = (type(getfpscap) == "function" and tonumber(getfpscap())) or 60
    end
    pcall(setfpscap, v > 0 and v or Boost.origCap)
    return true
end

--// ================================================================== travel
Travel.target = nil
Travel.label = ""
Travel.pick = nil
local SEA_REMOTES = { ["Sea 1"] = "TravelMain", ["Sea 2"] = "TravelDressrosa", ["Sea 3"] = "TravelZou" }

function Travel.islands()
    local loc = Game.locations()
    local list = {}
    if loc then
        for _, c in ipairs(loc:GetChildren()) do
            local p = posOf(c)
            if p then
                list[#list + 1] = { name = c.Name, pos = p }
            end
        end
    end
    table.sort(list, function(a, b)
        return a.name < b.name
    end)
    return list
end

function Travel.go(name)
    for _, it in ipairs(Travel.islands()) do
        if it.name == name then
            Travel.target = it.pos + Vector3.new(0, 45, 0)
            Travel.label = name
            UI.notify("Travel", "Flying to " .. name, "info", 3)
            return true
        end
    end
    UI.notify("Travel", "Island not found: " .. tostring(name), "bad", 4)
    return false
end

function Travel.cancel()
    Travel.target = nil
    if not Auto.gate() then
        Mover.stop()
    end
end

-- returns true while a trip is in progress (the Mover has one writer: this)
function Travel.step()
    local pos = Travel.target
    if not pos then
        return false
    end
    local root = Char.root()
    if not root then
        return true
    end
    Mover.set(CFrame.new(pos))
    Farm.status = "Traveling to " .. tostring(Travel.label)
    if (root.Position - pos).Magnitude < 6 then
        Travel.target = nil
        Mover.stop()
        UI.notify("Travel", "Arrived at " .. tostring(Travel.label), "ok", 2.5)
        return false
    end
    return true
end

function Travel.sea(label)
    local remote = SEA_REMOTES[label]
    if not remote then
        return
    end
    local ok, res = Net.invoke(remote)
    if ok then
        UI.notify("Sea Travel", "Requested " .. label .. ". The server decides if you qualify.", "info", 5)
    else
        UI.notify("Sea Travel", "Failed: " .. tostring(res), "bad", 5)
    end
end

--// =================================================================== misc
local function httpGet(url)
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if ok and type(body) == "string" and #body > 0 then
        return body
    end
    local req = (type(request) == "function" and request) or (type(http_request) == "function" and http_request) or nil
    if req then
        local ok2, res = pcall(req, { Url = url, Method = "GET" })
        if ok2 and type(res) == "table" and type(res.Body) == "string" then
            return res.Body
        end
    end
    return nil
end

function Misc.fullbright(on)
    if on then
        Misc.lightOrig = Misc.lightOrig or {
            Brightness = Lighting.Brightness,
            ClockTime = Lighting.ClockTime,
            FogEnd = Lighting.FogEnd,
            Ambient = Lighting.Ambient,
            OutdoorAmbient = Lighting.OutdoorAmbient,
        }
        Lighting.Brightness = 2
        Lighting.ClockTime = 14
        Lighting.FogEnd = 1e6
        Lighting.Ambient = Color3.fromRGB(190, 190, 190)
        Lighting.OutdoorAmbient = Color3.fromRGB(190, 190, 190)
    elseif Misc.lightOrig then
        for k, v in pairs(Misc.lightOrig) do
            Lighting[k] = v
        end
        Misc.lightOrig = nil
    end
end

function Misc.fov(v)
    local cam = Workspace.CurrentCamera
    if not cam then
        return
    end
    if Misc.fovOrig == nil then
        Misc.fovOrig = cam.FieldOfView
    end
    cam.FieldOfView = v
end

function Misc.zoom(on)
    if on then
        if Misc.zoomOrig == nil then
            Misc.zoomOrig = LocalPlayer.CameraMaxZoomDistance
        end
        LocalPlayer.CameraMaxZoomDistance = 100000
    elseif Misc.zoomOrig ~= nil then
        LocalPlayer.CameraMaxZoomDistance = Misc.zoomOrig
        Misc.zoomOrig = nil
    end
end

function Misc.team(name)
    local ok, res = Net.invoke("SetTeam", name)
    UI.notify("Team", ok and ("Requested " .. name .. ".") or ("Failed: " .. tostring(res)), ok and "info" or "bad", 4)
end

function Misc.water(on)
    local map = Workspace:FindFirstChild("Map")
    local plane = map and map:FindFirstChild("WaterBase-Plane")
    if not plane or not plane:IsA("BasePart") then
        if on then
            UI.notify("Water Walk", "Map.WaterBase-Plane not found on this build", "bad", 4)
        end
        return false
    end
    if on then
        Misc.waterOrig = Misc.waterOrig or plane.Size
        plane.Size = Vector3.new(Misc.waterOrig.X, Misc.waterOrig.Y + 32, Misc.waterOrig.Z)
    elseif Misc.waterOrig then
        plane.Size = Misc.waterOrig
        Misc.waterOrig = nil
    end
    return true
end

function Misc.stock()
    local ok, res = Net.invoke("GetFruits")
    if not ok or type(res) ~= "table" then
        UI.notify("Fruit Stock", "GetFruits returned nothing (" .. tostring(res) .. ")", "bad", 5)
        return
    end
    local names = {}
    for _, f in pairs(res) do
        if type(f) == "table" and f.OnSale then
            names[#names + 1] = string.format("%s (%s)", tostring(f.Name), tostring(f.Price))
        end
    end
    table.sort(names)
    UI.notify("Fruit Stock", #names > 0 and table.concat(names, ", ") or "Nothing on sale, or the format changed.", "info", 9)
end

function Misc.hop()
    UI.notify("Server Hop", "Looking for a quieter server...", "info", 3)
    task.spawn(function()
        local servers, cursor = {}, nil
        for _ = 1, 3 do
            local url = "https://games.roblox.com/v1/games/" .. tostring(game.PlaceId)
                .. "/servers/Public?sortOrder=Asc&limit=100"
            if cursor then
                url = url .. "&cursor=" .. cursor
            end
            local body = httpGet(url)
            if not body then
                break
            end
            local ok, data = pcall(HttpService.JSONDecode, HttpService, body)
            if not ok or type(data) ~= "table" or type(data.data) ~= "table" then
                break
            end
            for _, s in ipairs(data.data) do
                if type(s) == "table" and s.id ~= game.JobId and type(s.playing) == "number"
                    and type(s.maxPlayers) == "number" and s.playing < s.maxPlayers - 2 then
                    servers[#servers + 1] = s
                end
            end
            cursor = data.nextPageCursor
            if type(cursor) ~= "string" then
                break
            end
        end
        if #servers == 0 then
            UI.notify("Server Hop", "No server list (HttpGet blocked or rate limited). Try again in a minute.", "bad", 6)
            return
        end
        table.sort(servers, function(a, b)
            return a.playing < b.playing
        end)
        local pick = servers[math.random(1, math.min(#servers, 8))]
        UI.notify("Server Hop", "Joining a server with " .. tostring(pick.playing) .. " players", "ok", 4)
        pcall(function()
            TeleportService:TeleportToPlaceInstance(game.PlaceId, pick.id, LocalPlayer)
        end)
    end)
end

function Misc.rejoin()
    UI.notify("Rejoin", "Rejoining this place...", "info", 3)
    pcall(function()
        TeleportService:Teleport(game.PlaceId, LocalPlayer)
    end)
end

--// ============================================================== diagnostics
function Debug.selfCheck()
    local rows = {}
    local function add(name, ok, detail, soft)
        rows[#rows + 1] = { name = name, ok = ok and true or false, detail = detail or "", soft = soft }
    end
    local map = Workspace:FindFirstChild("Map")
    add("Remotes.CommF_", Game.commF() ~= nil, "quests, stats, haki, sea travel, stock")
    add("workspace.Enemies", Game.enemies() ~= nil, "mob farming and mob ESP")
    add("_WorldOrigin.EnemySpawns", Game.spawns() ~= nil, "spawn patrol", true)
    add("_WorldOrigin.Locations", Game.locations() ~= nil, "island teleport", true)
    add("Player.Data.Level", Data.node("Level") ~= nil, "level-aware farming")
    add("ReplicatedStorage.Quests", Quest.loaded, Quest.detail, true)
    add("PlayerGui.Main.Quest", Quest.gui() ~= nil, "quest state", true)
    add("Map.WaterBase-Plane", map ~= nil and map:FindFirstChild("WaterBase-Plane") ~= nil, "walk on water", true)
    add("executor: gethui", type(gethui) == "function", "hidden UI container", true)
    add("executor: file API", FS.ok, "saved settings", true)
    add("executor: VirtualInputManager", VIM ~= nil, "auto skills", true)
    add("executor: setfpscap", type(setfpscap) == "function", "FPS cap slider", true)
    add("executor: setclipboard", type(setclipboard) == "function", "copy debug dump", true)
    Debug.rows = rows
    return rows
end

function Debug.reportText()
    local out = {}
    for _, r in ipairs(Debug.rows or {}) do
        local tag
        if r.ok then
            tag = '<font color="#46D68C">OK</font>'
        elseif r.soft then
            tag = '<font color="#FFBE46">MISSING</font>'
        else
            tag = '<font color="#FF5C6A">MISSING</font>'
        end
        out[#out + 1] = string.format('%s  <b>%s</b>  <font color="#8796B4">%s</font>', tag, r.name, r.detail)
    end
    return table.concat(out, "\n")
end

local function names(inst, limit)
    if not inst then
        return "(missing)"
    end
    local out = {}
    for i, c in ipairs(inst:GetChildren()) do
        if i > limit then
            out[#out + 1] = "..."
            break
        end
        out[#out + 1] = c.Name .. ":" .. c.ClassName
    end
    return table.concat(out, ", ")
end

-- structure only: no account name, no user id, no job id
function Debug.dump()
    local ex = "unknown"
    if type(identifyexecutor) == "function" then
        local ok, n = pcall(identifyexecutor)
        if ok then
            ex = tostring(n)
        end
    end
    local L = {}
    L[#L + 1] = "NEXIS " .. VERSION .. " debug dump"
    L[#L + 1] = "PlaceId=" .. tostring(game.PlaceId) .. " GameId=" .. tostring(game.GameId) .. " executor=" .. ex
    L[#L + 1] = "ReplicatedStorage: " .. names(RS, 60)
    L[#L + 1] = "RS.Remotes: " .. names(Game.remotes(), 40)
    L[#L + 1] = "workspace: " .. names(Workspace, 80)
    L[#L + 1] = "_WorldOrigin: " .. names(Game.origin(), 30)
    L[#L + 1] = "EnemySpawns (sample): " .. names(Game.spawns(), 25)
    L[#L + 1] = "Locations: " .. names(Game.locations(), 60)
    L[#L + 1] = "NPCs: " .. names(Workspace:FindFirstChild("NPCs"), 80)
    L[#L + 1] = "Quests: " .. Quest.detail
    L[#L + 1] = "Quests schema sample: " .. Quest.schema()
    L[#L + 1] = "Self-check:"
    for _, r in ipairs(Debug.rows or {}) do
        L[#L + 1] = (r.ok and "  OK       " or "  MISSING  ") .. r.name
    end
    if #Log.lines > 0 then
        L[#L + 1] = "Recent log:"
        for i = math.max(1, #Log.lines - 15), #Log.lines do
            L[#L + 1] = "  " .. Log.lines[i]
        end
    end
    return table.concat(L, "\n")
end

--// ===================================================================== auto
function Auto.gate()
    return Cfg.AutoFarm or Cfg.AutoLevel or Cfg.AutoPick or Cfg.AutoClick or Cfg.AutoChest or Cfg.AutoFruit
        or Travel.target ~= nil
end

-- priority: trip > fruit > chest > level > selected mob > nearest farm
function Auto.step()
    if not Char.alive() then
        Mover.stop()
        return
    end
    if Travel.step() then
        return
    end
    if Cfg.AutoFruit and Collect.fruitStep() then
        return
    end
    if Cfg.AutoChest and Collect.chestStep() then
        return
    end
    if Cfg.AutoLevel then
        Quest.step()
    elseif Cfg.AutoPick then
        if Cfg.MobPick == "" then
            Farm.status = "Pick a target mob first"
            Mover.stop()
        else
            Farm.step({ [Cfg.MobPick] = true }, nil)
        end
    elseif Cfg.AutoFarm then
        Farm.step(nil, nil)
    elseif Cfg.AutoClick then
        Combat.equip(Cfg.Weapon)
        Combat.maintain()
        Combat.attack()
        Farm.status = "Clicking in place"
        Mover.stop()
    else
        Farm.status = "Idle"
        Mover.stop()
    end
end

--// ==================================================================== hooks
-- Called by the UI after a control changes Cfg[key]. A hook that returns false vetoes the change.
local function autoOff()
    if not Auto.gate() then
        Mover.stop()
        Farm.status = "Idle"
    end
end
Hooks.AutoFarm = autoOff
Hooks.AutoLevel = autoOff
Hooks.AutoChest = autoOff
Hooks.AutoFruit = autoOff
Hooks.AutoPick = autoOff
Hooks.AutoClick = autoOff
Hooks.ZoomUnlock = function(v)
    Misc.zoom(v)
end
Hooks.Island = function(v)
    UI.showIsland(v)
end

Hooks.SafeMode = function(v)
    if v then
        Cfg.Speed = math.min(Cfg.Speed, SAFE_MAX_SPEED)
        if UI.controls.Speed then
            UI.controls.Speed.refresh()
        end
    end
end
Hooks.Speed = function(v)
    if Cfg.SafeMode and v > SAFE_MAX_SPEED then
        Cfg.Speed = SAFE_MAX_SPEED
        if UI.controls.Speed then
            UI.controls.Speed.refresh()
        end
    end
end
Hooks.AutoStats = function()
    Points.fail = 0
    Points.chunkAll = true
end
Hooks.FpsBoost = function(v)
    if v then
        Boost.apply()
    else
        Boost.restore()
    end
end
Hooks.HideFx = function(v)
    Boost.setFx(v)
end
Hooks.NoRender = function(v)
    pcall(function()
        RunService:Set3dRenderingEnabled(not v)
    end)
    UI.banner(v)
end
Hooks.FpsCap = function(v)
    Boost.cap(v)
end
Hooks.Fullbright = function(v)
    Misc.fullbright(v)
end
Hooks.Fov = function(v)
    Misc.fov(v)
end
Hooks.WaterWalk = function(v)
    return Misc.water(v)
end
local function espOff()
    if not (Cfg.EspFruit or Cfg.EspChest or Cfg.EspMob) then
        Esp.clear()
    end
end
Hooks.EspFruit = espOff
Hooks.EspChest = espOff
Hooks.EspMob = espOff

--// ======================================================================== ui
UI.controls = {}
UI.pages = {}
UI.tabs = {}
UI.queue = {}
UI.shown = false
UI.base = 1
UI.pinned = false
UI.islandState = "compact"
UI.noteBusy = false

local ISL = { cw = 236, ch = 36, dw = 420, dh = 190, nw = 348 }
local Page = {}
Page.__index = Page

local function make(class, props, parent)
    local o = Instance.new(class)
    if props then
        for k, v in pairs(props) do
            o[k] = v
        end
    end
    if parent then
        o.Parent = parent
    end
    return o
end

local function corner(p, r)
    return make("UICorner", { CornerRadius = r or UDim.new(0, 10) }, p)
end

local function stroke(p, color, th, tr)
    return make("UIStroke", {
        Color = color or T.Stroke,
        Thickness = th or 1,
        Transparency = tr or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, p)
end

local function grad(p, seq, rot)
    return make("UIGradient", { Color = seq or BRAND, Rotation = rot or 0 }, p)
end

local function tween(o, t, props, style, dir)
    local tw = TweenService:Create(
        o,
        TweenInfo.new(t, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
        props
    )
    tw:Play()
    return tw
end

local function label(parent, str, size, color, font)
    return make("TextLabel", {
        BackgroundTransparency = 1,
        Text = str,
        TextSize = size or 13,
        TextColor3 = color or T.Text,
        Font = font or Enum.Font.GothamMedium,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, parent)
end

local function isPress(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

function UI.container()
    if type(gethui) == "function" then
        local ok, h = pcall(gethui)
        if ok and typeof(h) == "Instance" then
            return h
        end
    end
    local ok, cg = pcall(function()
        return game:GetService("CoreGui")
    end)
    if ok and cg then
        local probe = Instance.new("Folder")
        local okp = pcall(function()
            probe.Parent = cg
        end)
        pcall(function()
            probe:Destroy()
        end)
        if okp then
            return cg
        end
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

function UI.init()
    local container = UI.container()
    UI.gui = make("ScreenGui", {
        Name = HttpService:GenerateGUID(false),
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 99999,
    })
    UI.gui.Parent = container
    Janitor.add(UI.gui)
    UI.espFolder = make("Folder", { Name = HttpService:GenerateGUID(false) }, container)
    Janitor.add(UI.espFolder)
end

function UI.fit()
    local cam = Workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
    local old = UI.base
    UI.base = math.clamp(math.min(vp.X / 700, vp.Y / 430), 0.5, 1.15)
    if UI.scale and UI.shown and UI.base ~= old then
        UI.scale.Scale = UI.base
    end
    if UI.islandScale then
        local s = math.clamp(vp.X / 880, 0.7, 1)
        if UI.islandScale.Scale ~= s then
            UI.islandScale.Scale = s
        end
    end
end

--// ------------------------------------------------------------ brand marks
-- "N" built from three bars: blue left, gold right, gradient diagonal (matches the NEXIS logo)
function UI.monogram(parent)
    local box = make("Frame", {
        Name = "N", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ClipsDescendants = true,
    }, parent)
    local d = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(0.2, 1.4),
        Rotation = -38,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
    }, box)
    grad(d, ColorSequence.new(T.Blue, T.Gold), 90)
    local function bar(x, c1, c2)
        local f = make("Frame", {
            BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
            Position = UDim2.fromScale(x, 0), Size = UDim2.fromScale(0.2, 1),
        }, box)
        grad(f, ColorSequence.new(c1, c2), 90)
        return f
    end
    bar(0, T.Cyan, T.Blue)
    bar(0.8, T.Gold, T.Peach)
    return box
end

function UI.logo(parent)
    local img = LOGO_IMAGE
    if img == "" and FS.ok and type(getcustomasset) == "function" then
        local p = FOLDER .. "/logo.png"
        local ok, exists = pcall(isfile, p)
        if ok and exists then
            local ok2, asset = pcall(getcustomasset, p)
            if ok2 and type(asset) == "string" then
                img = asset
            end
        end
    end
    if img ~= "" then
        make("ImageLabel", {
            BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = img, ScaleType = Enum.ScaleType.Fit,
        }, parent)
        return
    end
    UI.monogram(parent)
end

--// -------------------------------------------------------------- dragging
function UI.drag(handle, target)
    local dragging, moved = false, false
    local startPos, startInput
    handle.InputBegan:Connect(function(input)
        if isPress(input) then
            dragging, moved = true, false
            startPos = target.Position
            startInput = input.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                end
            end)
        end
    end)
    Janitor.connect(UIS.InputChanged, function(input)
        if dragging and isMove(input) then
            local d = input.Position - startInput
            if d.Magnitude > 5 then
                moved = true
            end
            if moved then
                target.Position = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + d.X,
                    startPos.Y.Scale, startPos.Y.Offset + d.Y
                )
            end
        end
    end)
    return function()
        return moved
    end
end

--// ============================================================ dynamic island
-- Compact pill (status + FPS) -> tap for the dashboard -> notifications expand it
-- on their own and fall back to whichever state was pinned.
function UI.islandSet(state, w, h)
    UI.islandState = state
    UI.vCompact.Visible = state == "compact"
    UI.vDash.Visible = state == "dash"
    UI.vNote.Visible = state == "note"
    local expanding = state ~= "compact"
    tween(
        UI.island,
        expanding and 0.45 or 0.32,
        { Size = UDim2.fromOffset(w, h) },
        expanding and Enum.EasingStyle.Back or Enum.EasingStyle.Quint,
        Enum.EasingDirection.Out
    )
end

function UI.islandDash(on)
    UI.pinned = on
    UI.dashUntil = os.clock() + 12
    if UI.noteBusy or not UI.island then
        return
    end
    if on then
        UI.islandSet("dash", ISL.dw, ISL.dh)
    else
        UI.islandSet("compact", ISL.cw, ISL.ch)
    end
end

function UI.showNote(n)
    local color = T.Blue
    if n.kind == "ok" then
        color = T.Good
    elseif n.kind == "bad" then
        color = T.Bad
    elseif n.kind == "warn" then
        color = T.Warn
    end
    UI.nDot.BackgroundColor3 = color
    UI.nTitle.Text = n.title
    UI.nBody.Text = n.body
    UI.noteSkip = false
    local lines = math.max(1, math.ceil(#n.body / 46))
    UI.islandSet("note", ISL.nw, math.clamp(46 + lines * 15, 60, 170))
    local t0 = os.clock()
    while os.clock() - t0 < n.dur and not UI.noteSkip and UI.island and UI.island.Visible do
        task.wait(0.1)
    end
    UI.noteSkip = false
    if UI.pinned then
        UI.islandSet("dash", ISL.dw, ISL.dh)
        UI.dashUntil = os.clock() + 8
    else
        UI.islandSet("compact", ISL.cw, ISL.ch)
    end
    task.wait(0.4)
end

function UI.pump()
    if UI.noteBusy then
        return
    end
    UI.noteBusy = true
    while #UI.queue > 0 and UI.island and UI.island.Visible do
        local n = table.remove(UI.queue, 1)
        local ok, err = pcall(UI.showNote, n)
        if not ok then
            Log.add("island: " .. tostring(err))
        end
    end
    UI.noteBusy = false
end

function UI.notify(title, body, kind, dur)
    title = tostring(title or "NEXIS")
    body = tostring(body or "")
    Log.add(title .. ": " .. body)
    if Cfg.Island == false then
        return
    end
    UI.queue[#UI.queue + 1] = { title = title, body = body, kind = kind, dur = dur or 3 }
    if #UI.queue > 8 then
        table.remove(UI.queue, 1)
    end
    if UI.island and UI.island.Visible and not UI.noteBusy then
        task.spawn(UI.pump)
    end
end

function UI.showIsland(on)
    if not UI.island then
        return
    end
    UI.island.Visible = on and true or false
    if not on then
        UI.queue = {}
    end
    if on and not UI.noteBusy and #UI.queue > 0 then
        task.spawn(UI.pump)
    end
end

function UI.stopAll()
    for _, k in ipairs({ "AutoFarm", "AutoLevel", "AutoPick", "AutoClick", "AutoChest", "AutoFruit" }) do
        if UI.controls[k] then
            UI.controls[k].set(false, true)
        else
            Cfg[k] = false
        end
    end
    Travel.target = nil
    Mover.stop()
    Farm.status = "Idle"
    UI.notify("NEXIS", "All automations stopped", "ok", 2.5)
end

function UI.fps120()
    for _, k in ipairs({ "FpsBoost", "HideFx" }) do
        if UI.controls[k] then
            UI.controls[k].set(true)
        else
            Cfg[k] = true
            pcall(Hooks[k], true)
        end
    end
    Cfg.FpsCap = 120
    Config.dirty = true
    if UI.controls.FpsCap then
        UI.controls.FpsCap.refresh()
    end
    local ok = Boost.cap(120)
    if ok then
        UI.notify("120 FPS preset", "Cap 120, graphics boost and effect hiding on. Real FPS depends on your device: watch the island.", "ok", 6)
    else
        UI.notify("120 FPS preset", "Boost is on, but this executor has no setfpscap, so the cap stays at the game default.", "warn", 7)
    end
end

function UI.buildIsland()
    local shell = make("Frame", {
        Name = "Island",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 8),
        Size = UDim2.fromOffset(ISL.cw, ISL.ch),
        BackgroundColor3 = Color3.fromRGB(4, 6, 12),
        BorderSizePixel = 0,
        ZIndex = 90,
        Visible = false,
    }, UI.gui)
    corner(shell, UDim.new(0, 20))
    grad(stroke(shell, Color3.new(1, 1, 1), 1.2, 0.3), BRAND, 0)
    UI.islandScale = make("UIScale", { Scale = 1 }, shell)
    UI.island = shell
    local clip = make("CanvasGroup", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
    }, shell)
    corner(clip, UDim.new(0, 20))

    -- compact view
    local vc = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, clip)
    UI.vCompact = vc
    UI.cDot = make("Frame", {
        AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0.5, 0),
        Size = UDim2.fromOffset(8, 8), BackgroundColor3 = T.Good, BorderSizePixel = 0,
    }, vc)
    corner(UI.cDot, UDim.new(1, 0))
    UI.cText = label(vc, "NEXIS  ·  Ready", 12, T.Text, Enum.Font.GothamBold)
    UI.cText.Position = UDim2.fromOffset(30, 0)
    UI.cText.Size = UDim2.new(1, -112, 1, 0)
    UI.cText.TextTruncate = Enum.TextTruncate.AtEnd
    UI.cFps = label(vc, "-- FPS", 12, T.Good, Enum.Font.GothamBold)
    UI.cFps.AnchorPoint = Vector2.new(1, 0)
    UI.cFps.Position = UDim2.new(1, -14, 0, 0)
    UI.cFps.Size = UDim2.fromOffset(74, ISL.ch)
    UI.cFps.TextXAlignment = Enum.TextXAlignment.Right
    local chit = make("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5,
    }, vc)
    chit.Activated:Connect(function()
        UI.islandDash(true)
    end)

    -- notification view
    local vn = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, clip)
    UI.vNote = vn
    UI.nDot = make("Frame", {
        Position = UDim2.fromOffset(16, 16), Size = UDim2.fromOffset(8, 8), BackgroundColor3 = T.Blue, BorderSizePixel = 0,
    }, vn)
    corner(UI.nDot, UDim.new(1, 0))
    UI.nTitle = label(vn, "", 13, T.Text, Enum.Font.GothamBold)
    UI.nTitle.Position = UDim2.fromOffset(32, 11)
    UI.nTitle.Size = UDim2.new(1, -48, 0, 18)
    UI.nTitle.TextTruncate = Enum.TextTruncate.AtEnd
    UI.nBody = label(vn, "", 12, T.Sub, Enum.Font.Gotham)
    UI.nBody.Position = UDim2.fromOffset(32, 32)
    UI.nBody.Size = UDim2.new(1, -48, 1, -40)
    UI.nBody.TextWrapped = true
    UI.nBody.TextYAlignment = Enum.TextYAlignment.Top
    local nhit = make("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 5,
    }, vn)
    nhit.Activated:Connect(function()
        UI.noteSkip = true
    end)

    -- dashboard view
    local vd = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, clip)
    UI.vDash = vd
    local head = make("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36),
    }, vd)
    head.Activated:Connect(function()
        UI.islandDash(false)
    end)
    local hm = make("Frame", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 8), Size = UDim2.fromOffset(20, 20),
    }, head)
    UI.monogram(hm)
    local ttl = label(head, "NEXIS", 14, Color3.new(1, 1, 1), Enum.Font.GothamBlack)
    ttl.Position = UDim2.fromOffset(42, 0)
    ttl.Size = UDim2.fromOffset(100, 36)
    grad(ttl, SILVER, 90)
    UI.dSub = label(head, "", 11, T.Sub, Enum.Font.GothamMedium)
    UI.dSub.AnchorPoint = Vector2.new(1, 0)
    UI.dSub.Position = UDim2.new(1, -14, 0, 0)
    UI.dSub.Size = UDim2.new(0.6, 0, 0, 36)
    UI.dSub.TextXAlignment = Enum.TextXAlignment.Right
    local row = make("Frame", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 42), Size = UDim2.new(1, -28, 0, 50),
    }, vd)
    make("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder,
    }, row)
    local function chip(i, caption)
        local f = make("Frame", {
            BackgroundColor3 = T.Panel, BorderSizePixel = 0, Size = UDim2.new(1 / 3, -6, 1, 0), LayoutOrder = i,
        }, row)
        corner(f, UDim.new(0, 12))
        local v = label(f, "--", 17, T.Text, Enum.Font.GothamBlack)
        v.Position = UDim2.fromOffset(0, 6)
        v.Size = UDim2.new(1, 0, 0, 24)
        v.TextXAlignment = Enum.TextXAlignment.Center
        local c = label(f, caption, 10, T.Sub, Enum.Font.GothamBold)
        c.Position = UDim2.fromOffset(0, 31)
        c.Size = UDim2.new(1, 0, 0, 14)
        c.TextXAlignment = Enum.TextXAlignment.Center
        return v
    end
    UI.dFps = chip(1, "FPS")
    UI.dPing = chip(2, "PING ms")
    UI.dMem = chip(3, "MEMORY MB")
    UI.dActive = label(vd, "", 11, T.Sub, Enum.Font.Gotham)
    UI.dActive.Position = UDim2.fromOffset(16, 98)
    UI.dActive.Size = UDim2.new(1, -32, 0, 16)
    UI.dActive.TextTruncate = Enum.TextTruncate.AtEnd
    UI.dStatus = label(vd, "", 12, T.Text, Enum.Font.GothamMedium)
    UI.dStatus.Position = UDim2.fromOffset(16, 114)
    UI.dStatus.Size = UDim2.new(1, -32, 0, 18)
    UI.dStatus.TextTruncate = Enum.TextTruncate.AtEnd
    UI.dWealth = label(vd, "", 11, T.Sub, Enum.Font.Gotham)
    UI.dWealth.Position = UDim2.fromOffset(16, 134)
    UI.dWealth.Size = UDim2.new(1, -32, 0, 16)
    UI.dWealth.TextTruncate = Enum.TextTruncate.AtEnd
    local brow = make("Frame", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 158), Size = UDim2.new(1, -28, 0, 24),
    }, vd)
    make("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 9), SortOrder = Enum.SortOrder.LayoutOrder,
    }, brow)
    local function dbtn(i, text, fn)
        local b = make("TextButton", {
            Text = text, Font = Enum.Font.GothamBold, TextSize = 11, TextColor3 = T.Text, AutoButtonColor = false,
            BackgroundColor3 = T.Panel2, BorderSizePixel = 0, Size = UDim2.new(1 / 3, -6, 1, 0), LayoutOrder = i,
        }, brow)
        corner(b, UDim.new(0, 8))
        b.Activated:Connect(function()
            UI.dashUntil = os.clock() + 12
            local ok, err = pcall(fn)
            if not ok then
                Log.add("island button: " .. tostring(err))
            end
        end)
    end
    dbtn(1, "Menu", function()
        UI.toggle()
    end)
    dbtn(2, "Stop all", UI.stopAll)
    dbtn(3, "120 FPS", UI.fps120)
end

--// -------------------------------------------------------------- widgets
function Page:order()
    self.n = self.n + 1
    return self.n
end

function Page:row(height)
    local r = make("Frame", {
        BackgroundColor3 = T.Panel, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, height or 42), LayoutOrder = self:order(),
    }, self.frame)
    corner(r, UDim.new(0, 10))
    stroke(r, T.Stroke, 1, 0.35)
    return r
end

function Page:section(text)
    local l = label(self.frame, string.upper(text), 11, T.Sub, Enum.Font.GothamBold)
    l.Size = UDim2.new(1, 0, 0, 20)
    l.LayoutOrder = self:order()
    return l
end

function Page:info(text)
    local l = make("TextLabel", {
        BackgroundColor3 = T.Panel, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y, Text = text, TextWrapped = true, RichText = true,
        Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = T.Sub, TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Top, LayoutOrder = self:order(),
    }, self.frame)
    corner(l, UDim.new(0, 10))
    stroke(l, T.Stroke, 1, 0.35)
    make("UIPadding", {
        PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10),
        PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14),
    }, l)
    return l
end

function Page:button(text, fn)
    local b = make("TextButton", {
        Text = text, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = T.Text, AutoButtonColor = false,
        BackgroundColor3 = T.Panel2, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = self:order(),
    }, self.frame)
    corner(b, UDim.new(0, 10))
    stroke(b, T.Stroke, 1, 0.2)
    b.MouseEnter:Connect(function()
        tween(b, 0.12, { BackgroundColor3 = T.Stroke })
    end)
    b.MouseLeave:Connect(function()
        tween(b, 0.12, { BackgroundColor3 = T.Panel2 })
    end)
    b.Activated:Connect(function()
        local ok, err = pcall(fn)
        if not ok then
            Log.add("button " .. text .. ": " .. tostring(err))
            UI.notify("NEXIS", tostring(err), "bad", 4)
        end
    end)
    return b
end

function Page:toggle(text, key, desc)
    local row = self:row(desc and 52 or 42)
    local t1 = label(row, text, 13, T.Text, Enum.Font.GothamMedium)
    t1.Position = UDim2.fromOffset(14, desc and 8 or 0)
    t1.Size = UDim2.new(1, -80, 0, desc and 18 or 42)
    if desc then
        local t2 = label(row, desc, 11, T.Sub, Enum.Font.Gotham)
        t2.Position = UDim2.fromOffset(14, 27)
        t2.Size = UDim2.new(1, -80, 0, 16)
        t2.TextTruncate = Enum.TextTruncate.AtEnd
    end
    local sw = make("TextButton", {
        Text = "", AutoButtonColor = false, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.fromOffset(44, 24), BackgroundColor3 = T.Off, BorderSizePixel = 0,
    }, row)
    corner(sw, UDim.new(1, 0))
    local g = grad(sw, BRAND, 0)
    g.Enabled = false
    local knob = make("Frame", {
        Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
    }, sw)
    corner(knob, UDim.new(1, 0))
    local function render(v, anim)
        g.Enabled = v
        sw.BackgroundColor3 = v and Color3.new(1, 1, 1) or T.Off
        local pos = v and UDim2.fromOffset(23, 3) or UDim2.fromOffset(3, 3)
        if anim then
            tween(knob, 0.16, { Position = pos })
        else
            knob.Position = pos
        end
    end
    local obj = {}
    function obj.set(v, silent)
        Cfg[key] = v and true or false
        render(Cfg[key], true)
        if not silent then
            Config.dirty = true
            local h = Hooks[key]
            if h then
                local ok, res = pcall(h, Cfg[key])
                if not ok then
                    Log.add("hook " .. key .. ": " .. tostring(res))
                elseif res == false then
                    Cfg[key] = false
                    render(false, true)
                end
            end
        end
    end
    sw.Activated:Connect(function()
        obj.set(not Cfg[key])
    end)
    render(Cfg[key], false)
    UI.controls[key] = obj
    return obj
end

function Page:slider(text, key, min, max, step, suffix)
    local row = self:row(54)
    local t1 = label(row, text, 13, T.Text, Enum.Font.GothamMedium)
    t1.Position = UDim2.fromOffset(14, 6)
    t1.Size = UDim2.new(0.62, 0, 0, 20)
    local val = label(row, "", 12, T.Cyan, Enum.Font.GothamBold)
    val.AnchorPoint = Vector2.new(1, 0)
    val.Position = UDim2.new(1, -14, 0, 6)
    val.Size = UDim2.new(0.38, 0, 0, 20)
    val.TextXAlignment = Enum.TextXAlignment.Right
    local hit = make("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
        Position = UDim2.new(0, 10, 0, 28), Size = UDim2.new(1, -20, 0, 22),
    }, row)
    local bar = make("Frame", {
        AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 4, 0.5, 0), Size = UDim2.new(1, -8, 0, 6),
        BackgroundColor3 = T.Off, BorderSizePixel = 0,
    }, hit)
    corner(bar, UDim.new(1, 0))
    local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, bar)
    corner(fill, UDim.new(1, 0))
    grad(fill, BRAND, 0)
    local knob = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(14, 14),
        BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0,
    }, bar)
    corner(knob, UDim.new(1, 0))
    stroke(knob, T.Blue, 2, 0)
    local obj = {}
    local function render()
        local a = math.clamp((Cfg[key] - min) / (max - min), 0, 1)
        fill.Size = UDim2.fromScale(a, 1)
        knob.Position = UDim2.fromScale(a, 0.5)
        val.Text = tostring(Cfg[key]) .. (suffix or "")
    end
    function obj.refresh()
        render()
    end
    local function apply(v)
        v = math.clamp(math.floor(v / step + 0.5) * step, min, max)
        if v == Cfg[key] then
            return
        end
        Cfg[key] = v
        render()
        Config.dirty = true
        local h = Hooks[key]
        if h then
            local ok, err = pcall(h, Cfg[key])
            if not ok then
                Log.add("hook " .. key .. ": " .. tostring(err))
            end
        end
    end
    local dragging = false
    local function fromX(x)
        local w = bar.AbsoluteSize.X
        if w <= 0 then
            return
        end
        apply(min + math.clamp((x - bar.AbsolutePosition.X) / w, 0, 1) * (max - min))
    end
    hit.InputBegan:Connect(function(input)
        if isPress(input) then
            dragging = true
            self.frame.ScrollingEnabled = false
            fromX(input.Position.X)
        end
    end)
    Janitor.connect(UIS.InputChanged, function(input)
        if dragging and isMove(input) then
            fromX(input.Position.X)
        end
    end)
    Janitor.connect(UIS.InputEnded, function(input)
        if dragging and isPress(input) then
            dragging = false
            self.frame.ScrollingEnabled = true
        end
    end)
    render()
    UI.controls[key] = obj
    return obj
end

-- key = Cfg key to bind (or nil); onPick runs after a choice; options can be swapped with obj.refresh(list)
function Page:dropdown(text, key, options, onPick, placeholder)
    local holder = make("Frame", {
        BackgroundColor3 = T.Panel, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 42),
        LayoutOrder = self:order(), ClipsDescendants = true,
    }, self.frame)
    corner(holder, UDim.new(0, 10))
    stroke(holder, T.Stroke, 1, 0.35)
    local head = make("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42),
    }, holder)
    local t1 = label(head, text, 13, T.Text, Enum.Font.GothamMedium)
    t1.Position = UDim2.fromOffset(14, 0)
    t1.Size = UDim2.new(0.45, 0, 1, 0)
    local cur = label(head, "", 12, T.Cyan, Enum.Font.GothamBold)
    cur.AnchorPoint = Vector2.new(1, 0)
    cur.Position = UDim2.new(1, -30, 0, 0)
    cur.Size = UDim2.new(0.55, -34, 1, 0)
    cur.TextXAlignment = Enum.TextXAlignment.Right
    cur.TextTruncate = Enum.TextTruncate.AtEnd
    local arrow = label(head, "v", 12, T.Sub, Enum.Font.GothamBold)
    arrow.AnchorPoint = Vector2.new(1, 0)
    arrow.Position = UDim2.new(1, -12, 0, 0)
    arrow.Size = UDim2.fromOffset(14, 42)
    arrow.TextXAlignment = Enum.TextXAlignment.Center
    local list = make("ScrollingFrame", {
        BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 42),
        Size = UDim2.new(1, 0, 0, 0), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollBarThickness = 2, ScrollBarImageColor3 = T.Blue,
    }, holder)
    make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, list)
    local opts = options
    local open = false
    local selected = nil
    local obj = {}
    local function shown()
        local v = selected
        if key then
            v = Cfg[key]
        end
        if v == nil or v == "" then
            return placeholder or "-"
        end
        return tostring(v)
    end
    local function close()
        open = false
        list.Size = UDim2.new(1, 0, 0, 0)
        tween(holder, 0.16, { Size = UDim2.new(1, 0, 0, 42) })
    end
    local function pick(v)
        selected = v
        if key then
            Cfg[key] = v
            Config.dirty = true
            local h = Hooks[key]
            if h then
                pcall(h, v)
            end
        end
        if onPick then
            pcall(onPick, v)
        end
        cur.Text = shown()
        close()
    end
    local function rebuild()
        for _, c in ipairs(list:GetChildren()) do
            if c:IsA("TextButton") then
                c:Destroy()
            end
        end
        for i, o in ipairs(opts) do
            local b = make("TextButton", {
                Text = tostring(o), Font = Enum.Font.GothamMedium, TextSize = 12, TextColor3 = T.Text,
                AutoButtonColor = false, BackgroundColor3 = T.Panel2, BackgroundTransparency = 0.35,
                BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = i,
            }, list)
            b.Activated:Connect(function()
                pick(o)
            end)
        end
    end
    head.Activated:Connect(function()
        if open then
            close()
            return
        end
        open = true
        local h = math.min(#opts, 5) * 30
        list.Size = UDim2.new(1, 0, 0, h)
        tween(holder, 0.18, { Size = UDim2.new(1, 0, 0, 42 + h) })
    end)
    function obj.refresh(newOpts)
        opts = newOpts
        rebuild()
        cur.Text = shown()
    end
    function obj.set(v)
        pick(v)
    end
    rebuild()
    cur.Text = shown()
    if key then
        UI.controls[key] = obj
    end
    return obj
end

function UI.page(name)
    local sf = make("ScrollingFrame", {
        Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 3, ScrollBarImageColor3 = T.Blue, CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, Visible = false,
    }, UI.content)
    make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
    make("UIPadding", {
        PaddingRight = UDim.new(0, 8), PaddingBottom = UDim.new(0, 12), PaddingTop = UDim.new(0, 2),
    }, sf)
    local page = setmetatable({ frame = sf, n = 0, name = name }, Page)
    UI.pages[name] = page
    local btn = make("TextButton", {
        Text = "", AutoButtonColor = false, BackgroundColor3 = T.Panel2, BackgroundTransparency = 1,
        BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 36), LayoutOrder = #UI.tabs + 1,
    }, UI.tabList)
    corner(btn, UDim.new(0, 9))
    local accent = make("Frame", {
        Position = UDim2.new(0, 0, 0.5, -9), Size = UDim2.fromOffset(3, 18), BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0, Visible = false,
    }, btn)
    corner(accent, UDim.new(1, 0))
    grad(accent, BRAND, 90)
    local txt = label(btn, name, 13, T.Sub, Enum.Font.GothamBold)
    txt.Position = UDim2.fromOffset(16, 0)
    txt.Size = UDim2.new(1, -16, 1, 0)
    btn.Activated:Connect(function()
        UI.select(name)
    end)
    UI.tabs[#UI.tabs + 1] = { name = name, btn = btn, accent = accent, txt = txt }
    return page
end

function UI.select(name)
    for _, t in ipairs(UI.tabs) do
        local on = t.name == name
        t.accent.Visible = on
        tween(t.btn, 0.15, { BackgroundTransparency = on and 0 or 1 })
        t.txt.TextColor3 = on and T.Text or T.Sub
        local pg = UI.pages[t.name]
        if pg then
            pg.frame.Visible = on
        end
    end
    UI.current = name
end

--// ----------------------------------------------------------------- pages
function UI.pageFarm()
    local p = UI.page("Farm")
    p:section("Automation")
    p:toggle("Auto Farm", "AutoFarm", "Nearest mob in range, patrols spawn points when none")
    p:toggle("Auto Level", "AutoLevel", "Level-aware mob choice, takes the quest when the game allows")
    p:toggle("Farm selected mob", "AutoPick", "Boss or any mob picked below")
    local picker = p:dropdown("Target mob", "MobPick", {}, nil, "Select...")
    p:button("Refresh mob list", function()
        local list = {}
        for n in pairs(Target.knownNames()) do
            list[#list + 1] = n
        end
        table.sort(list)
        picker.refresh(list)
        UI.notify("Mob list", tostring(#list) .. " mobs known on this sea", "info", 2.5)
    end)
    p:toggle("Auto Click (stay in place)", "AutoClick", "Attacks without moving: bosses, or you position yourself")
    UI.statusLabel = p:info("Status: Idle")
    p:section("Combat")
    p:dropdown("Weapon", "Weapon", OPTIONS.Weapon)
    p:slider("Hover height", "Hover", 3, 40, 1, " studs")
    p:slider("Search radius", "Radius", 150, 3000, 50, " studs")
    p:toggle("Patrol spawn points", "Patrol")
    p:toggle("Auto Buso Haki", "AutoBuso")
    local skillDesc
    if not VIM then
        skillDesc = "needs VirtualInputManager (not available here)"
    end
    p:toggle("Auto Skills  Z X C V", "AutoSkills", skillDesc)
    p:section("Collect")
    p:toggle("Auto Chests", "AutoChest")
    p:section("Character")
    p:toggle("Auto Stats", "AutoStats")
    p:dropdown("Stat target", "StatTarget", OPTIONS.StatTarget)
end

function UI.pageFruit()
    local p = UI.page("Fruit")
    p:section("Fruits")
    p:toggle("Auto Collect Fruits", "AutoFruit", "Flies to dropped fruits at Safe Mode speed")
    p:toggle("Auto Store Fruits", "AutoStore", "Stores fruits found in your backpack")
    p:toggle("Fruit ESP", "EspFruit")
    p:button("Check Fruit Stock", Misc.stock)
    p:section("Server")
    p:button("Server Hop (quieter server)", Misc.hop)
    p:button("Rejoin", Misc.rejoin)
end

function UI.pageVisual()
    local p = UI.page("Visual")
    p:section("ESP")
    p:toggle("Chest ESP", "EspChest")
    p:toggle("Mob ESP", "EspMob")
    p:slider("ESP range", "EspRange", 200, 4000, 100, " studs")
    p:section("World")
    p:toggle("Fullbright", "Fullbright")
    p:slider("Field of view", "Fov", 50, 120, 1, " deg")
    p:toggle("Unlock camera zoom", "ZoomUnlock")
end

function UI.pageTravel()
    local p = UI.page("Travel")
    p:section("Islands")
    local dd = p:dropdown("Island", nil, {}, function(v)
        Travel.pick = v
    end, "Select...")
    local function refreshIslands(quiet)
        local list = {}
        for _, it in ipairs(Travel.islands()) do
            list[#list + 1] = it.name
        end
        dd.refresh(list)
        if not quiet then
            UI.notify("Islands", tostring(#list) .. " locations found", "info", 2.5)
        end
    end
    refreshIslands(true)
    p:button("Refresh islands", refreshIslands)
    p:button("Fly to island", function()
        if Travel.pick then
            Travel.go(Travel.pick)
        else
            UI.notify("Travel", "Pick an island first", "warn", 3)
        end
    end)
    p:button("Stop travel", Travel.cancel)
    p:section("Sea")
    p:button("Travel to Sea 1", function()
        Travel.sea("Sea 1")
    end)
    p:button("Travel to Sea 2", function()
        Travel.sea("Sea 2")
    end)
    p:button("Travel to Sea 3", function()
        Travel.sea("Sea 3")
    end)
    p:section("Team")
    p:button("Join Pirates", function()
        Misc.team("Pirates")
    end)
    p:button("Join Marines", function()
        Misc.team("Marines")
    end)
    p:section("Movement")
    p:toggle("Walk on water", "WaterWalk")
    p:toggle("Noclip", "Noclip")
    p:slider("Flight speed", "Speed", 40, HARD_MAX_SPEED, 5, " st/s")
    p:section("Session")
    p:toggle("Anti-AFK", "AntiAfk")
    p:toggle("Auto rejoin on disconnect", "AutoRejoin")
end

function UI.pageBoost()
    local p = UI.page("Boost")
    p:section("Performance")
    p:button("120 FPS preset", UI.fps120)
    p:toggle("FPS Boost", "FpsBoost", "Plastic materials, no shadows or post effects, calm water")
    p:toggle("Hide effects", "HideFx", "Particles, trails and beams")
    p:toggle("Disable 3D rendering (AFK)", "NoRender", "Black screen, near-zero GPU use")
    p:slider("FPS cap (0 = unchanged)", "FpsCap", 0, 240, 5, "")
    UI.liveInfo = p:info("...")
end

function UI.pageSettings()
    local p = UI.page("Settings")
    p:section("Safety")
    p:toggle("Safe Mode", "SafeMode", "Caps flight speed, jitters timing, rate-limits remotes")
    p:info("Safe Mode lowers risk, it cannot remove it. No fast-attack, bring-mob or speed hack is included. Use an alt account.")
    p:section("Interface")
    p:toggle("Dynamic Island", "Island", "Status pill, dashboard and notifications")
    p:dropdown("Menu key", "ToggleKey", OPTIONS.ToggleKey)
    p:section("Self-check")
    UI.checkLabel = p:info(Debug.reportText())
    p:button("Re-run self-check", function()
        Quest.load()
        Debug.selfCheck()
        UI.checkLabel.Text = Debug.reportText()
        UI.notify("Self-check", "Updated", "info", 2)
    end)
    p:button("Copy debug dump", function()
        local txt = Debug.dump()
        if type(setclipboard) == "function" then
            setclipboard(txt)
            UI.notify("Debug dump", "Copied " .. tostring(#txt) .. " chars. No account name or id inside.", "ok", 4)
        else
            print(txt)
            UI.notify("Debug dump", "No clipboard API: printed to the console (F9).", "warn", 5)
        end
    end)
    p:section("Config")
    p:button("Save now", function()
        UI.notify("Config", Config.save() and "Saved" or "Could not save (no file API)", "info", 2.5)
    end)
    p:button("Reset to defaults", function()
        Config.reset()
        Config.save()
        UI.notify("Config", "Defaults saved. Run NEXIS again to apply them.", "info", 4)
    end)
    p:button("Unload NEXIS", function()
        local n = ENV.__NEXIS
        if n and n.Unload then
            n.Unload()
        end
    end)
end

--// ---------------------------------------------------------------- window
function UI.toggle(force)
    if not UI.win then
        return
    end
    local show = force
    if show == nil then
        show = not UI.shown
    end
    if show == UI.shown then
        return
    end
    UI.shown = show
    if show then
        UI.win.Visible = true
        UI.scale.Scale = UI.base * 0.92
        tween(UI.scale, 0.3, { Scale = UI.base }, Enum.EasingStyle.Back)
    else
        tween(UI.scale, 0.18, { Scale = UI.base * 0.92 })
        task.delay(0.2, function()
            if not UI.shown and UI.win then
                UI.win.Visible = false
            end
        end)
    end
end

function UI.banner(on)
    if on and not UI.bannerFrame then
        local f = make("Frame", {
            Name = "Banner", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0, ZIndex = 5, Visible = false,
        }, UI.gui)
        grad(f, ColorSequence.new(Color3.fromRGB(6, 9, 17), Color3.fromRGB(13, 21, 38)), 90)
        local l = label(f, "NEXIS  ·  3D rendering is OFF (AFK saver)", 16, T.Sub, Enum.Font.GothamBold)
        l.AnchorPoint = Vector2.new(0.5, 0.5)
        l.Position = UDim2.fromScale(0.5, 0.5)
        l.Size = UDim2.fromOffset(460, 30)
        l.TextXAlignment = Enum.TextXAlignment.Center
        UI.bannerFrame = f
    end
    if UI.bannerFrame then
        UI.bannerFrame.Visible = on and true or false
    end
end

function UI.build()
    if UI.win then
        return
    end
    UI.fit()
    UI.t0 = os.clock()
    local win = make("Frame", {
        Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.54),
        Size = UDim2.fromOffset(620, 392), BackgroundColor3 = T.BG, BorderSizePixel = 0, Visible = false, ZIndex = 10,
    }, UI.gui)
    corner(win, UDim.new(0, 16))
    grad(stroke(win, Color3.new(1, 1, 1), 1.5, 0.1), BRAND, 25)
    UI.win = win
    UI.scale = make("UIScale", { Scale = UI.base }, win)

    local top = make("Frame", {
        Name = "Top", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 52), Active = true,
    }, win)
    local mono = make("Frame", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 11), Size = UDim2.fromOffset(30, 30),
    }, top)
    UI.monogram(mono)
    local title = label(top, "NEXIS", 20, Color3.new(1, 1, 1), Enum.Font.GothamBlack)
    title.Position = UDim2.fromOffset(56, 6)
    title.Size = UDim2.fromOffset(120, 24)
    grad(title, SILVER, 90)
    local sub = label(top, "Blox Fruits  ·  " .. Game.sea() .. "  ·  v" .. VERSION, 11, T.Sub, Enum.Font.Gotham)
    sub.Position = UDim2.fromOffset(57, 29)
    sub.Size = UDim2.fromOffset(300, 16)
    UI.sub = sub
    local close = make("TextButton", {
        Text = "X", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = T.Sub, AutoButtonColor = false,
        BackgroundColor3 = T.Panel2, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0), Size = UDim2.fromOffset(28, 28),
    }, top)
    corner(close, UDim.new(0, 8))
    close.Activated:Connect(function()
        UI.toggle(false)
    end)
    make("Frame", {
        BackgroundColor3 = T.Stroke, BackgroundTransparency = 0.4, BorderSizePixel = 0,
        Position = UDim2.fromOffset(14, 52), Size = UDim2.new(1, -28, 0, 1),
    }, win)
    make("Frame", {
        BackgroundColor3 = T.Stroke, BackgroundTransparency = 0.4, BorderSizePixel = 0,
        Position = UDim2.fromOffset(142, 64), Size = UDim2.new(0, 1, 1, -78),
    }, win)
    UI.drag(top, win)

    UI.tabList = make("Frame", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 64), Size = UDim2.new(0, 124, 1, -76),
    }, win)
    make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, UI.tabList)
    UI.content = make("Frame", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(152, 62), Size = UDim2.new(1, -164, 1, -74),
        ClipsDescendants = true,
    }, win)

    local builders = { UI.pageFarm, UI.pageFruit, UI.pageVisual, UI.pageTravel, UI.pageBoost, UI.pageSettings }
    for i, fn in ipairs(builders) do
        local ok, err = pcall(fn)
        if not ok then
            Log.add("page " .. tostring(i) .. ": " .. tostring(err))
        end
    end
    if #UI.tabs > 0 then
        UI.select(UI.tabs[1].name)
    end

    -- floating button (mobile friendly, draggable)
    local fab = make("TextButton", {
        Name = "Fab", Text = "", AutoButtonColor = false, BackgroundColor3 = T.BG, BorderSizePixel = 0,
        Size = UDim2.fromOffset(46, 46), Position = UDim2.new(0, 14, 0.5, -23), ZIndex = 20,
    }, UI.gui)
    corner(fab, UDim.new(1, 0))
    grad(stroke(fab, Color3.new(1, 1, 1), 1.6, 0), BRAND, 45)
    local fm = make("Frame", {
        BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(24, 24),
    }, fab)
    UI.monogram(fm)
    local moved = UI.drag(fab, fab)
    fab.Activated:Connect(function()
        if not moved() then
            UI.toggle()
        end
    end)
    UI.fab = fab

    Janitor.connect(UIS.InputBegan, function(input, processed)
        if processed then
            return
        end
        local ok, key = pcall(function()
            return Enum.KeyCode[Cfg.ToggleKey]
        end)
        if ok and key and input.KeyCode == key then
            UI.toggle()
        end
    end)

    UI.buildIsland()
end

--// ----------------------------------------------------------------- intro
local function greetingText()
    local h = tonumber(os.date("%H")) or 12
    local part
    if h < 5 then
        part = "Khuya rồi"
    elseif h < 11 then
        part = "Chào buổi sáng"
    elseif h < 14 then
        part = "Chào buổi trưa"
    elseif h < 18 then
        part = "Chào buổi chiều"
    else
        part = "Chào buổi tối"
    end
    return part .. ", " .. LocalPlayer.DisplayName
end

function UI.finish()
    UI.showIsland(Cfg.Island)
    UI.toggle(true)
    UI.notify(
        "NEXIS ready",
        (Cfg.SafeMode and "Safe Mode ON. " or "Safe Mode OFF. ")
            .. "Tap this pill for the dashboard. " .. tostring(Cfg.ToggleKey) .. " toggles the menu.",
        "ok",
        5
    )
    if not Game.detected() then
        UI.notify("Heads up", "This place doesn't look like Blox Fruits (no CommF_ or Enemies). Game modules stay idle.", "warn", 7)
    end
end

function UI.intro(steps)
    local root = make("CanvasGroup", {
        Name = "Intro", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0, GroupTransparency = 1, ZIndex = 60, Active = true,
    }, UI.gui)
    grad(root, ColorSequence.new(Color3.fromRGB(5, 8, 16), Color3.fromRGB(14, 22, 40)), 90)
    local loops = {}
    local skip = false
    root.InputBegan:Connect(function(input)
        if isPress(input) then
            skip = true
        end
    end)
    local function pause(t)
        if skip then
            task.wait()
        else
            task.wait(t)
        end
    end

    local function orb(xs, ys, color)
        local holder = make("Frame", {
            BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(xs, ys),
            Size = UDim2.fromOffset(4, 4),
        }, root)
        for i = 1, 6 do
            local s = 90 + i * 95
            local f = make("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(s, s),
                BackgroundColor3 = color, BackgroundTransparency = 0.955, BorderSizePixel = 0,
            }, holder)
            corner(f, UDim.new(1, 0))
        end
        local tw = TweenService:Create(
            holder,
            TweenInfo.new(5.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
            { Position = UDim2.fromScale(xs + 0.05, ys - 0.06) }
        )
        tw:Play()
        loops[#loops + 1] = tw
    end
    orb(0.22, 0.62, T.Blue)
    orb(0.78, 0.38, T.Gold)

    local stack = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(380, 430),
        BackgroundTransparency = 1,
    }, root)
    make("UIListLayout", {
        Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder,
        HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center,
    }, stack)
    local order = 0
    local function slot(h)
        order = order + 1
        return make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, h), LayoutOrder = order }, stack)
    end
    local function centered(parent, str, size, color, font)
        local l = label(parent, str, size, color, font)
        l.Size = UDim2.fromScale(1, 1)
        l.TextXAlignment = Enum.TextXAlignment.Center
        return l
    end

    local logoSlot = slot(140)
    local ring = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(132, 132),
        BackgroundTransparency = 1,
    }, logoSlot)
    corner(ring, UDim.new(1, 0))
    local rg = grad(stroke(ring, Color3.new(1, 1, 1), 2.5, 0.05), BRAND, 0)
    local rtw = TweenService:Create(
        rg,
        TweenInfo.new(3.2, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1),
        { Rotation = 360 }
    )
    rtw:Play()
    loops[#loops + 1] = rtw
    local logo = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(78, 78),
        BackgroundTransparency = 1,
    }, logoSlot)
    local lscale = make("UIScale", { Scale = 0.2 }, logo)
    UI.logo(logo)

    local title = centered(slot(56), "N E X I S", 46, Color3.new(1, 1, 1), Enum.Font.GothamBlack)
    title.TextTransparency = 1
    grad(title, SILVER, 90)
    local sub = centered(slot(18), "T E C H N O L O G Y", 12, T.Sub, Enum.Font.GothamMedium)
    sub.TextTransparency = 1
    slot(8)
    local greet = centered(slot(26), greetingText(), 18, T.Text, Enum.Font.GothamBold)
    greet.MaxVisibleGraphemes = 0
    local tag = centered(slot(18), "Chào mừng đến với NEXIS  ·  Smooth. Light. Careful.", 12, T.Cyan, Enum.Font.GothamMedium)
    tag.TextTransparency = 1
    slot(14)
    local barSlot = slot(6)
    local track = make("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(280, 5),
        BackgroundColor3 = T.Off, BorderSizePixel = 0,
    }, barSlot)
    corner(track, UDim.new(1, 0))
    local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, track)
    corner(fill, UDim.new(1, 0))
    grad(fill, BRAND, 0)
    local status = centered(slot(18), "", 11, T.Sub, Enum.Font.Gotham)

    tween(root, 0.4, { GroupTransparency = 0 })
    pause(0.35)
    tween(lscale, 0.8, { Scale = 1 }, Enum.EasingStyle.Back)
    pause(0.45)
    tween(title, 0.6, { TextTransparency = 0 })
    pause(0.25)
    tween(sub, 0.6, { TextTransparency = 0.15 })
    pause(0.3)
    local n = utf8.len(greet.Text) or #greet.Text
    for i = 1, n do
        greet.MaxVisibleGraphemes = i
        pause(0.03)
    end
    greet.MaxVisibleGraphemes = -1
    tween(tag, 0.5, { TextTransparency = 0 })
    pause(0.25)
    for i, st in ipairs(steps) do
        status.Text = st[1] .. "..."
        local ok, err = pcall(st[2])
        if not ok then
            Log.add("boot step '" .. st[1] .. "': " .. tostring(err))
        end
        tween(fill, 0.25, { Size = UDim2.fromScale(i / #steps, 1) })
        pause(0.28)
    end
    status.Text = "Ready"
    pause(0.45)
    tween(root, 0.5, { GroupTransparency = 1 })
    task.wait(0.55)
    for _, tw in ipairs(loops) do
        pcall(function()
            tw:Cancel()
        end)
    end
    root:Destroy()
    UI.finish()
end

--// ------------------------------------------------------------------- hud
local function activeNames()
    local a = {}
    local function add(on, name)
        if on then
            a[#a + 1] = name
        end
    end
    add(Cfg.AutoFarm, "Farm")
    add(Cfg.AutoLevel, "Level")
    add(Cfg.AutoPick, "Mob")
    add(Cfg.AutoClick, "Click")
    add(Cfg.AutoChest, "Chests")
    add(Cfg.AutoFruit, "Fruits")
    add(Cfg.AutoStore, "Store")
    add(Cfg.AutoStats, "Stats")
    add(Cfg.EspFruit or Cfg.EspChest or Cfg.EspMob, "ESP")
    add(Cfg.FpsBoost, "Boost")
    add(Cfg.HideFx, "NoFX")
    add(Cfg.NoRender, "3D off")
    add(Cfg.Noclip, "Noclip")
    add(Cfg.WaterWalk, "Water")
    return a
end

local function commas(n)
    local r = string.reverse(tostring(math.floor(n)))
    r = string.gsub(r, "(%d%d%d)", "%1,")
    r = string.reverse(r)
    return (string.gsub(r, "^,", ""))
end

local function fmtUp(sec)
    sec = math.floor(sec)
    return string.format("%d:%02d:%02d", math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60)
end

function UI.hud()
    UI.fit()
    local sea = Game.sea()
    if UI.sub and UI.lastSea ~= sea then
        UI.lastSea = sea
        UI.sub.Text = "Blox Fruits  ·  " .. sea .. "  ·  v" .. VERSION
    end
    local fps = math.floor(Perf.fps + 0.5)
    local ping, mem = "--", "--"
    pcall(function()
        ping = tostring(math.floor(StatSvc.Network.ServerStatsItem["Data Ping"]:GetValue() + 0.5))
    end)
    pcall(function()
        mem = tostring(math.floor(StatSvc:GetTotalMemoryUsageMb() + 0.5))
    end)
    local fcol = T.Bad
    if fps >= 100 then
        fcol = T.Good
    elseif fps >= 55 then
        fcol = T.Warn
    end
    local busy = Auto.gate()
    if UI.cFps then
        UI.cFps.Text = tostring(fps) .. " FPS"
        UI.cFps.TextColor3 = fcol
        UI.cText.Text = "NEXIS  ·  " .. (busy and Farm.status or "Ready")
        if not Cfg.SafeMode then
            UI.cDot.BackgroundColor3 = T.Warn
        elseif busy then
            UI.cDot.BackgroundColor3 = T.Cyan
        else
            UI.cDot.BackgroundColor3 = T.Good
        end
    end
    if UI.dFps then
        UI.dFps.Text = tostring(fps)
        UI.dFps.TextColor3 = fcol
        UI.dPing.Text = ping
        UI.dMem.Text = mem
        local lvl = Data.level()
        local pc
        pcall(function()
            pc = tostring(#Players:GetPlayers()) .. "/" .. tostring(Players.MaxPlayers)
        end)
        UI.dSub.Text = Game.sea() .. (lvl and ("  ·  Lv " .. tostring(lvl)) or "")
            .. (pc and ("  ·  " .. pc .. " players") or "")
            .. (Cfg.SafeMode and "  ·  Safe" or "  ·  Safe OFF")
        local wl = {}
        local beli, frag = Data.node("Beli"), Data.node("Fragments")
        if beli then
            wl[#wl + 1] = "Beli " .. commas(tonumber(beli.Value) or 0)
        end
        if frag then
            wl[#wl + 1] = "Fragments " .. commas(tonumber(frag.Value) or 0)
        end
        wl[#wl + 1] = "Up " .. fmtUp(os.clock() - (UI.t0 or os.clock()))
        UI.dWealth.Text = table.concat(wl, "  ·  ")
        local act = activeNames()
        UI.dActive.Text = "Active: " .. (#act > 0 and table.concat(act, "  ·  ") or "none")
        UI.dStatus.Text = Farm.status
    end
    if UI.statusLabel then
        UI.statusLabel.Text = "Status: " .. Farm.status
    end
    if UI.liveInfo then
        UI.liveInfo.Text = string.format(
            "FPS %d  ·  Ping %s ms  ·  Memory %s MB\nFPS cap: %s",
            fps, ping, mem, Cfg.FpsCap > 0 and tostring(Cfg.FpsCap) or "game default"
        )
    end
    if UI.pinned and UI.islandState == "dash" and os.clock() > (UI.dashUntil or 0) then
        UI.islandDash(false)
    end
end

--// ====================================================================== boot
Sched.add("auto", function()
    return Cfg.SafeMode and rnd(0.11, 0.2) or 0.1
end, Auto.gate, Auto.step)
Sched.add("stats", 1.2, function()
    return Cfg.AutoStats
end, Points.step)
Sched.add("store", 3, function()
    return Cfg.AutoStore
end, Collect.store)
Sched.add("esp", 0.4, function()
    return Cfg.EspFruit or Cfg.EspChest or Cfg.EspMob
end, Esp.refresh)
Sched.add("parts", 2, function()
    return Cfg.Noclip or Mover.target ~= nil
end, Char.rebuild)
Sched.add("hud", 0.5, function()
    return UI.island ~= nil
end, UI.hud)
Sched.add("save", 2.5, function()
    return Config.dirty
end, Config.save)

-- anti-AFK: the standard idle nudge
Janitor.connect(LocalPlayer.Idled, function()
    if not Cfg.AntiAfk then
        return
    end
    pcall(function()
        VU:CaptureController()
        VU:ClickButton2(Vector2.new())
    end)
end)

-- rejoin when the disconnect / kick prompt shows up
task.spawn(function()
    local ok, overlay = pcall(function()
        local cg = game:GetService("CoreGui")
        return cg:WaitForChild("RobloxPromptGui", 10):WaitForChild("promptOverlay", 10)
    end)
    if ok and overlay then
        Janitor.connect(overlay.ChildAdded, function(child)
            if Cfg.AutoRejoin and child.Name == "ErrorPrompt" then
                task.wait(2)
                Misc.rejoin()
            end
        end)
    end
end)

local unloaded = false
local function unload()
    if unloaded then
        return
    end
    unloaded = true
    Cfg.AutoFarm, Cfg.AutoLevel, Cfg.AutoPick, Cfg.AutoChest, Cfg.AutoFruit = false, false, false, false, false
    Cfg.AutoClick = false
    Travel.target = nil
    pcall(Config.save)
    pcall(Mover.stop)
    pcall(Boost.restore)
    pcall(Boost.setFx, false)
    pcall(Misc.fullbright, false)
    pcall(Misc.water, false)
    pcall(Misc.zoom, false)
    if Misc.fovOrig then
        pcall(Misc.fov, Misc.fovOrig)
    end
    if Boost.origCap and type(setfpscap) == "function" then
        pcall(setfpscap, Boost.origCap)
    end
    pcall(function()
        RunService:Set3dRenderingEnabled(true)
    end)
    pcall(Esp.clear)
    Janitor.clean()
    ENV.__NEXIS = nil
end

-- re-apply persisted visual/perf settings before the UI is built
local function applyPersisted()
    local function run(h, v)
        if h then
            pcall(h, v)
        end
    end
    if Cfg.FpsBoost then
        run(Hooks.FpsBoost, true)
    end
    if Cfg.HideFx then
        run(Hooks.HideFx, true)
    end
    if Cfg.Fullbright then
        run(Hooks.Fullbright, true)
    end
    if Cfg.Fov ~= DEFAULTS.Fov then
        run(Hooks.Fov, Cfg.Fov)
    end
    if Cfg.FpsCap > 0 then
        run(Hooks.FpsCap, Cfg.FpsCap)
    end
    if Cfg.ZoomUnlock then
        run(Hooks.ZoomUnlock, true)
    end
    if Cfg.WaterWalk then
        local ok, res = pcall(Hooks.WaterWalk, true)
        if not ok or res == false then
            Cfg.WaterWalk = false
        end
    end
end

local function boot()
    UI.init()
    local steps = {
        {
            "Loading configuration",
            function()
                Config.load()
                sanitize()
            end,
        },
        {
            "Resolving game modules",
            function()
                pcall(function()
                    RS:WaitForChild("Remotes", 6)
                end)
                pcall(function()
                    Workspace:WaitForChild("Enemies", 6)
                end)
                Quest.load()
                Debug.selfCheck()
            end,
        },
        {
            "Arming Safe Mode",
            function()
                sanitize()
                applyPersisted()
            end,
        },
        {
            "Building interface",
            function()
                UI.build()
            end,
        },
        { "Ready", function() end },
    }
    UI.intro(steps)
end

ENV.__NEXIS = { Version = VERSION, Unload = unload }

task.spawn(function()
    local ok, err = pcall(boot)
    if not ok then
        Log.add("boot: " .. tostring(err))
        warn("[NEXIS] boot error: " .. tostring(err))
        pcall(function()
            if not UI.gui then
                UI.init()
            end
            if not UI.win then
                UI.build()
            end
            local i = UI.gui:FindFirstChild("Intro")
            if i then
                i:Destroy()
            end
            UI.finish()
        end)
    end
end)
