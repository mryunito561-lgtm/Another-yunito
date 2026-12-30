-- loader.lua — va en tu repo de GitHub. Se carga con loadstring desde el ejecutor.
-- Reproduce RandyDance (animación) + randydance.mp3 desde GitHub.
-- Requiere que en el repo estén:
--   loader.lua
--   RandyDance_ANIM_ID.txt   (el rbxassetid:// que te dio create.roblox.com al subir el .rbxm)
--   randydance.mp3           (el sonido, si el executor expone getcustomasset)
--   randydance_SOUND_ID.txt  (opcional: rbxassetid:// si subiste el mp3 como Sound a Roblox)

local Players     = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local PlayerGui   = LocalPlayer:WaitForChild("PlayerGui")
local Backpack    = LocalPlayer:WaitForChild("Backpack")

local REPO_RAW = "https://raw.githubusercontent.com/mryunito561-lgtm/Another-yunito/tree/main"

-- leer el asset id de la animación desde el repo
local function fetchId(name)
    local ok, body = pcall(function() return game:HttpGet(REPO_RAW .. name) end)
    if ok and type(body) == "string" then
        local id = body:match("rbxassetid://%d+")
        if id then return id end
    end
    return nil
end

local ANIM_ID = fetchId("RandyDance_ANIM_ID.txt")
if not ANIM_ID then
    -- fallback: pon el id directo aquí si no quieres el .txt en el repo
    ANIM_ID = "rbxassetid://TU_ANIMATION_ID"
end

local playing = false
local track = nil
local sound = nil
local gui, toggleBtn

local function getAnimator()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    return hum and (hum:FindFirstChildOfClass("Animator") or hum:WaitForChild("Animator", 1))
end

local function playAnim()
    local animator = getAnimator()
    if not animator then return false, "no animator" end
    if track then pcall(function() track:Stop() end) end
    local anim = Instance.new("Animation")
    anim.AnimationId = ANIM_ID
    local ok, t = pcall(function() return animator:LoadAnimation(anim) end)
    if not ok or not t then return false, "load refused" end
    t.Priority = Enum.AnimationPriority.Action4
    t.Looped = true
    t:Play(0.1)
    track = t
    return true
end

local function stopAnim()
    if track then pcall(function() track:Stop(0.1) end); track = nil end
end

-- sonido: intenta getcustomasset con el mp3 de GitHub; si no, cae al SoundId
local function resolveSoundId()
    -- 1. si hay randydance_SOUND_ID.txt en el repo, usarlo
    local id = fetchId("randydance_SOUND_ID.txt")
    if id then return id, "repo-id" end
    -- 2. descargar el mp3 y registrarlo con getcustomasset (si el executor lo expone)
    if getcustomasset and writefile then
        local ok, mp3 = pcall(function() return game:HttpGet(REPO_RAW .. "randydance.mp3") end)
        if ok and type(mp3) == "string" and #mp3 > 100 then
            local path = "randydance.mp3"
            local wok = pcall(writefile, path, mp3)
            if wok then
                local aok, asset = pcall(getcustomasset, path)
                if aok and asset then
                    return asset, "customasset"
                end
            end
        end
    end
    return nil, "no-sound"
end

local function playSound()
    stopSound()
    local char = LocalPlayer.Character
    local root = char and (char:FindFirstChild("HumanoidRootPart") or char:FindFirstChild("Torso"))
    if not root then return false end
    local soundId, how = resolveSoundId()
    if not soundId then
        print("[RandyDance] sonido no disponible:", how)
        return false
    end
    local s = Instance.new("Sound")
    s.SoundId = soundId
    s.Volume = 1
    s.Looped = true
    s.Parent = root
    pcall(function() s:Play() end)
    sound = s
    print("[RandyDance] sonido via", how)
    return true
end

local function stopSound()
    if sound then pcall(function() sound:Stop() end); sound:Destroy(); sound = nil end
end

local function stopAll()
    playing = false
    stopAnim()
    stopSound()
    if toggleBtn then
        toggleBtn.Text = "PLAY"
        toggleBtn.BackgroundColor3 = Color3.fromRGB(60, 130, 80)
    end
end

local function startAll()
    local ok, err = playAnim()
    if not ok then
        if toggleBtn then toggleBtn.Text = "LOAD FAILED" end
        print("[RandyDance] anim falló:", err)
        return
    end
    playSound()
    playing = true
    if toggleBtn then
        toggleBtn.Text = "STOP"
        toggleBtn.BackgroundColor3 = Color3.fromRGB(180, 60, 60)
    end
end

local function buildUi()
    if gui then gui:Destroy() end
    gui = Instance.new("ScreenGui")
    gui.Name = "RandyDanceUI"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 1013
    gui.Parent = PlayerGui

    toggleBtn = Instance.new("TextButton", gui)
    toggleBtn.Size = UDim2.new(0, 150, 0, 52)
    toggleBtn.Position = UDim2.new(1, -165, 1, -90)
    toggleBtn.Text = "PLAY"
    toggleBtn.TextSize = 16
    toggleBtn.Font = Enum.Font.GothamBold
    toggleBtn.BackgroundColor3 = Color3.fromRGB(60, 130, 80)
    toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
    toggleBtn.BorderSizePixel = 0
    Instance.new("UICorner", toggleBtn).CornerRadius = UDim.new(0, 12)

    toggleBtn.MouseButton1Click:Connect(function()
        if playing then stopAll() else startAll() end
    end)
end

-- Tool RandyDance
local existing = Backpack:FindFirstChild("RandyDance")
    or (LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("RandyDance"))
if existing then existing:Destroy() end

local tool = Instance.new("Tool")
tool.Name = "RandyDance"
tool.CanBeDropped = false
tool.RequiresHandle = false
tool.ToolTip = "RandyDance"

tool.Equipped:Connect(buildUi)
tool.Unequipped:Connect(function()
    stopAll()
    if gui then gui:Destroy(); gui = nil end
end)
tool.AncestryChanged:Connect(function(_, parent)
    if not parent then
        stopAll()
        if gui then gui:Destroy(); gui = nil end
    end
end)

tool.Parent = Backpack
print("[RandyDance] cargado · anim:", ANIM_ID)
