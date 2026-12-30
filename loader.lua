-- loader.lua — va en tu repo de GitHub. Se carga con loadstring.
-- Sin convertidor .anim→.rbxm: descarga RandyDance.rbxm directo del repo,
-- lo parsea como XML, construye un KeyframeSequence y lo registra con
-- KeyframeSequenceProvider para obtener un rbxassetid:// temporal de cliente
-- (no publicado). Si el ejecutor no expone ese servicio, avisa y para.
-- Sonido: randydance.mp3 vía getcustomasset, o randydance_SOUND_ID.txt.

local Players     = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local PlayerGui   = LocalPlayer:WaitForChild("PlayerGui")
local Backpack    = LocalPlayer:WaitForChild("Backpack")

local REPO_RAW = "https://raw.githubusercontent.com/mryunito561-lgtm/Another-yunito/main/"

--------------------------------------------------------------------------
-- fetch
--------------------------------------------------------------------------
local function fetch(url)
    local ok, body = pcall(function() return game:HttpGet(url) end)
    if ok and type(body) == "string" and #body > 0 then return body end
    return nil, tostring(body)
end

--------------------------------------------------------------------------
-- 1. descargar el .rbxm
--------------------------------------------------------------------------
local rbxmXml, err = fetch(REPO_RAW .. "RandyDance.rbxm")
if not rbxmXml then
    warn("[RandyDance] no se pudo descargar RandyDance.rbxm: " .. tostring(err))
    return
end
if rbxmXml:sub(1, 7) ~= "<roblox" then
    warn("[RandyDance] RandyDance.rbxm no es XML. Exporta el .rbxm como " ..
         "Roblox Model XML (.rbxmx) desde Studio y renómbralo a RandyDance.rbxm.")
    return
end

--------------------------------------------------------------------------
-- 2. parsear el XML a KeyframeSequence
--------------------------------------------------------------------------
local function parsePoseCFrame(block)
    local function tag(name)
        local v = block:match("<" .. name .. ">([^<]*)</" .. name .. ">")
        return v and tonumber(v) or 0
    end
    local x, y, z = tag("X"), tag("Y"), tag("Z")
    local r00, r01, r02 = tag("R00"), tag("R01"), tag("R02")
    local r10, r11, r12 = tag("R10"), tag("R11"), tag("R12")
    local r20, r21, r22 = tag("R20"), tag("R21"), tag("R22")
    local ok, cf = pcall(CFrame.new, x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22)
    if ok then return cf end
    return CFrame.new(x, y, z)
end

local function buildKeyframeSequence(xml)
    local kfs = Instance.new("KeyframeSequence")
    kfs.Name = "RandyDance"
    local pos = 1
    while true do
        local kfStart = xml:find('<Item class="Keyframe"', pos)
        if not kfStart then break end
        local nextKf = xml:find('<Item class="Keyframe"', kfStart + 1)
        local block = xml:sub(kfStart, (nextKf and nextKf - 1) or #xml)

        local kf = Instance.new("Keyframe")
        local timeStr = block:match('<float name="Time">([^<]*)</float>')
        kf.Time = tonumber(timeStr) or 0

        local ppos = 1
        while true do
            local pStart = block:find('<Item class="Pose"', ppos)
            if not pStart then break end
            local pNext = block:find('<Item class="Pose"', pStart + 1)
            local pBlock = block:sub(pStart, (pNext and pNext - 1) or #block)

            local poseName = pBlock:match('<string name="Name">([^<]*)</string>')
            if poseName then
                local pose = Instance.new("Pose")
                pose.Name = poseName
                local cfBlock = pBlock:match('<CoordinateFrame name="CFrame">(.-)</CoordinateFrame>')
                if cfBlock then
                    pose.CFrame = parsePoseCFrame(cfBlock)
                end
                pose.Parent = kf
            end
            ppos = pStart + 1
        end
        kf.Parent = kfs
        pos = kfStart + 1
    end
    return kfs
end

local kfs = buildKeyframeSequence(rbxmXml)
local keyframeCount = #kfs:GetChildren()
print("[RandyDance] KeyframeSequence construido, keyframes:", keyframeCount)
if keyframeCount == 0 then
    warn("[RandyDance] el XML no contenía Keyframe. Revisa el formato del .rbxm.")
    return
end

--------------------------------------------------------------------------
-- 3. registrar el KeyframeSequence (ID temporal de cliente, sin publicar)
--------------------------------------------------------------------------
local tempAnimId = nil
local ok, provider = pcall(function()
    return game:GetService("KeyframeSequenceProvider")
end)
if ok and provider then
    local rok, id = pcall(function()
        return provider:RegisterKeyframeSequence(kfs)
    end)
    if rok and id then
        tempAnimId = id
    else
        warn("[RandyDance] RegisterKeyframeSequence rechazó el KFS: " .. tostring(id))
    end
else
    warn("[RandyDance] KeyframeSequenceProvider no disponible en este ejecutor")
end

if not tempAnimId then
    -- intento alternativo: InsertService con el rbxm
    local rok, res = pcall(function()
        return game:GetService("InsertService"):InsertModel("RandyDance.rbxm")
    end)
    if rok and res then
        print("[RandyDance] InsertService devolvió:", res)
    else
        warn("[RandyDance] sin KeyframeSequenceProvider ni InsertService. " ..
             "Sin publicar a Roblox no hay otra vía para reproducir este KeyframeSequence.")
        return
    end
end

print("[RandyDance] ID temporal:", tempAnimId)

--------------------------------------------------------------------------
-- 4. reproducción
--------------------------------------------------------------------------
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
    anim.AnimationId = tempAnimId
    local lok, t = pcall(function() return animator:LoadAnimation(anim) end)
    if not lok or not t then return false, "load refused" end
    t.Priority = Enum.AnimationPriority.Action4
    t.Looped = true
    t:Play(0.1)
    track = t
    return true
end

local function stopAnim()
    if track then pcall(function() track:Stop(0.1) end); track = nil end
end

local function resolveSoundId()
    local idBody = fetch(REPO_RAW .. "randydance_SOUND_ID.txt")
    if idBody then
        local id = idBody:match("rbxassetid://%d+")
        if id then return id, "repo-id" end
    end
    if getcustomasset and writefile then
        local mp3 = fetch(REPO_RAW .. "randydance.mp3")
        if mp3 and #mp3 > 100 then
            if pcall(writefile, "randydance.mp3", mp3) then
                local ok2, asset = pcall(getcustomasset, "randydance.mp3")
                if ok2 and asset then return asset, "customasset" end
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
    if not soundId then print("[RandyDance] sonido:", how); return false end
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
    stopAnim(); stopSound()
    if toggleBtn then
        toggleBtn.Text = "PLAY"
        toggleBtn.BackgroundColor3 = Color3.fromRGB(60, 130, 80)
    end
end

local function startAll()
    local aok, ae = playAnim()
    if not aok then
        if toggleBtn then toggleBtn.Text = "LOAD FAILED" end
        print("[RandyDance] anim falló:", ae)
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
print("[RandyDance] loader cargado")
