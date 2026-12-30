-- loader.lua v3 — sin publicar a Roblox.
-- 1. descarga RandyDance.rbxm de GitHub
-- 2. lo parsea como XML y construye un KeyframeSequence en runtime
-- 3. intenta registrarlo con KeyframeSequenceProvider para obtener un
--    rbxassetid:// temporal de cliente (no publicado, solo válido aquí)
-- 4. reproduce con LoadAnimation + el ID temporal
-- 5. reproduce randydance.mp3 con getcustomasset
-- Si el executor no tiene KeyframeSequenceProvider, cae a intentar
-- cargar el .rbxm por InsertService o a avisar sin publicar nada.

local Players     = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local PlayerGui   = LocalPlayer:WaitForChild("PlayerGui")
local Backpack    = LocalPlayer:WaitForChild("Backpack")
local RS          = game:GetService("ReplicatedStorage")

local REPO_RAW = "https://raw.githubusercontent.com/https://raw.githubusercontent.com/mryunito561-lgtm/Another-yunito/refs/heads/main"

--------------------------------------------------------------------------
-- 1. descargar el rbxm
--------------------------------------------------------------------------
local function fetch(url)
    local ok, body = pcall(function() return game:HttpGet(url) end)
    if ok and type(body) == "string" and #body > 0 then return body end
    return nil, tostring(body)
end

local rbxmXml, err = fetch(REPO_RAW .. "RandyDance.rbxm")
if not rbxmXml then
    warn("[RandyDance] no se pudo descargar RandyDance.rbxm: " .. err)
    return
end

--------------------------------------------------------------------------
-- 2. parsear el XML del rbxm a KeyframeSequence en runtime
--    El .rbxm generado por anim_to_rbxm.py es XML simple: un
--    <Item class="KeyframeSequence"> con <Item class="Keyframe"> y
--    <Item class="Pose">. Los reconstruimos como Instances reales.
--------------------------------------------------------------------------
local function parsePoseCFrame(poseItem)
    -- leer X,Y,Z y la matriz R00..R22 del XML
    local function tag(name)
        local v = poseItem:match("<" .. name .. ">([^<]*)</" .. name .. ">")
        return v and tonumber(v) or 0
    end
    local x, y, z = tag("X"), tag("Y"), tag("Z")
    local r00, r01, r02 = tag("R00"), tag("R01"), tag("R02")
    local r10, r11, r12 = tag("R10"), tag("R11"), tag("R12")
    local r20, r21, r22 = tag("R20"), tag("R21"), tag("R22")
    local ok, cf = pcall(CFrame.new,
        x, y, z,
        r00, r01, r02,
        r10, r11, r12,
        r20, r21, r22)
    if ok then return cf end
    return CFrame.new(x, y, z)
end

local function buildKeyframeSequence(xml)
    local kfs = Instance.new("KeyframeSequence")
    kfs.Name = "RandyDance"
    -- buscar cada Keyframe
    local pos = 1
    while true do
        local kfStart = xml:find('<Item class="Keyframe"', pos)
        if not kfStart then break end
        -- delimitar el Item del Keyframe (heurística: siguiente </Item> que
        -- cierra el Keyframe, no sus Pose hijos)
        local kfEnd = xml:find('</Item>', kfStart)
        -- avanzar para incluir todos los Pose: buscar el Keyframe siguiente
        local nextKf = xml:find('<Item class="Keyframe"', kfStart + 1)
        local block = xml:sub(kfStart, (nextKf and nextKf - 1) or #xml)

        local kf = Instance.new("Keyframe")
        local timeStr = block:match('<float name="Time">([^<]*)</float>')
        kf.Time = tonumber(timeStr) or 0

        -- poses dentro del bloque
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
print("[RandyDance] KeyframeSequence construido, keyframes:", #kfs:GetChildren())

--------------------------------------------------------------------------
-- 3. registrar el KeyframeSequence para obtener un ID temporal de cliente
--    KeyframeSequenceProvider es un servicio de Studio; algunos executors
--    lo exponen. Sin él, no hay forma de reproducir sin publicar.
--------------------------------------------------------------------------
local tempAnimId = nil
local function tryRegister(kfs)
    local ok, provider = pcall(function()
        return game:GetService("KeyframeSequenceProvider")
    end)
    if not ok or not provider then
        return nil, "KeyframeSequenceProvider no disponible"
    end
    local rok, id = pcall(function()
        return provider:RegisterKeyframeSequence(kfs)
    end)
    if rok and id then return id end
    return nil, tostring(id)
end

tempAnimId, err = tryRegister(kfs)
if not tempAnimId then
    warn("[RandyDance] no se pudo registrar el KFS: " .. tostring(err))
    -- último intento: InsertService con el rbxm como asset local
    -- (rara vez funciona en executor; se intenta y se avisa)
    local rok, res = pcall(function()
        return game:GetService("InsertService"):InsertModel("RandyDance.rbxm")
    end)
    if rok and res then
        print("[RandyDance] InsertService devolvió:", res)
    else
        warn("[RandyDance] sin KeyframeSequenceProvider ni InsertService. " ..
             "Sin publicar a Roblox no hay otra vía para reproducir un KeyframeSequence.")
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

local function resolveSoundId()
    -- 1. randydance_SOUND_ID.txt en el repo
    local idBody = fetch(REPO_RAW .. "randydance_SOUND_ID.txt")
    if idBody then
        local id = idBody:match("rbxassetid://%d+")
        if id then return id, "repo-id" end
    end
    -- 2. descargar mp3 y getcustomasset
    if getcustomasset and writefile then
        local mp3 = fetch(REPO_RAW .. "randydance.mp3")
        if mp3 and #mp3 > 100 then
            if pcall(writefile, "randydance.mp3", mp3) then
                local ok, asset = pcall(getcustomasset, "randydance.mp3")
                if ok and asset then return asset, "customasset" end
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
    local ok, e = playAnim()
    if not ok then
        if toggleBtn then toggleBtn.Text = "LOAD FAILED" end
        print("[RandyDance] anim falló:", e)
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
    gui.Name = "RandyDanceUI"; gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true; gui.DisplayOrder = 1013
    gui.Parent = PlayerGui

    toggleBtn = Instance.new("TextButton", gui)
    toggleBtn.Size = UDim2.new(0, 150, 0, 52)
    toggleBtn.Position = UDim2.new(1, -165, 1, -90)
    toggleBtn.Text = "PLAY"; toggleBtn.TextSize = 16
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
tool.Name = "RandyDance"; tool.CanBeDropped = false
tool.RequiresHandle = false; tool.ToolTip = "RandyDance"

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
print("[RandyDance] v3 cargado — sin publicar a Roblox")
