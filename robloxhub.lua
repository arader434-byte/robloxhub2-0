-- Universal Hub: Aimbot + ESP in one script (Luau / Roblox client).
-- New tabbed GUI: "Aimbot" and "ESP" have their own sections.
--
-- loadstring(game:HttpGet("YOUR_URL"))()

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

if _G.UniversalHub_Unload then
    pcall(_G.UniversalHub_Unload)
end

local FONT = Enum.Font.SourceSans
local FONT_BOLD = Enum.Font.SourceSansSemibold

local Theme = {
    Background = Color3.fromRGB(18, 18, 18),
    Surface = Color3.fromRGB(30, 30, 30),
    Track = Color3.fromRGB(50, 50, 50),
    Accent = Color3.fromRGB(45, 100, 250),
    Text = Color3.fromRGB(235, 235, 235),
    SubText = Color3.fromRGB(150, 150, 150),
    DangerSurface = Color3.fromRGB(60, 28, 28),
    DangerText = Color3.fromRGB(230, 120, 120),
}

local Settings = {
    -- Aimbot
    AimEnabled = false,
    AlwaysAim = false,
    AimTeamCheck = true,
    AimWallCheck = true,
    AimTargetByDistance = false,
    ShowFOV = true,
    AimFOV = 60,
    AimMaxDistance = 600,
    AimSmoothness = 10,

    -- ESP
    BoxESP = false,
    NameESP = false,
    Chams = false,
    HealthChams = false,
    EspTeamCheck = false,
    DistanceLimit = true,
    ShowDistance = true,
    EspMaxDistance = 300,
    ChamsColor = Color3.fromRGB(255, 0, 0),
    BoxColor = Color3.fromRGB(255, 255, 255),
}

local connections = {}
local activeDrag = nil
local layoutOrder = 0
local holding = false
local renderName = "UniversalHub_Render"
local cache = {}

local function Connect(signal, callback)
    local connection = signal:Connect(callback)
    table.insert(connections, connection)
    return connection
end

local function IsPointer(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1
        or input.UserInputType == Enum.UserInputType.Touch
end

local function IsPointerMove(input)
    return input.UserInputType == Enum.UserInputType.MouseMovement
        or input.UserInputType == Enum.UserInputType.Touch
end

local function New(className, props, parent)
    local instance = Instance.new(className)
    for key, value in pairs(props) do
        instance[key] = value
    end
    instance.Parent = parent
    return instance
end

local function Round(parent, radius)
    return New("UICorner", {CornerRadius = UDim.new(0, radius)}, parent)
end

local function NextOrder()
    layoutOrder += 1
    return layoutOrder
end

local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local ScreenGui = New("ScreenGui", {
    Name = "UniversalHub_ayz",
    ResetOnSpawn = false,
}, PlayerGui)

local Overlay = New("ScreenGui", {
    Name = "UniversalHub_Overlay",
    ResetOnSpawn = false,
    IgnoreGuiInset = true,
}, PlayerGui)

local FovRing = New("Frame", {
    Name = "FovRing",
    AnchorPoint = Vector2.new(0.5, 0.5),
    Position = UDim2.fromScale(0.5, 0.5),
    BackgroundTransparency = 1,
    Visible = false,
}, Overlay)
New("UICorner", {CornerRadius = UDim.new(1, 0)}, FovRing)
New("UIStroke", {
    Thickness = 1.5,
    Color = Theme.Accent,
    Transparency = 0.3,
}, FovRing)

----------------------------------------------------------------------
-- AIMBOT
----------------------------------------------------------------------

local function IsEnemy(player)
    if not Settings.AimTeamCheck then
        return true
    end
    return player.Team == nil or player.Team ~= LocalPlayer.Team
end

local function IsVisible(camera, origin, targetChar, targetPos)
    if not Settings.AimWallCheck then
        return true
    end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = {camera}
    if LocalPlayer.Character then
        table.insert(ignore, LocalPlayer.Character)
    end
    if targetChar then
        table.insert(ignore, targetChar)
    end
    params.FilterDescendantsInstances = ignore
    return workspace:Raycast(origin, targetPos - origin, params) == nil
end

local function FindTarget(camera)
    local camPos = camera.CFrame.Position
    local camLook = camera.CFrame.LookVector
    local maxAngle = math.rad(Settings.AimFOV) * 0.5
    local best, bestScore = nil, math.huge

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and IsEnemy(player) and player.Character then
            local part = player.Character:FindFirstChild("Head")
            local hum = player.Character:FindFirstChildOfClass("Humanoid")
            if part and hum and hum.Health > 0 then
                local offset = part.Position - camPos
                local distance = offset.Magnitude
                if distance > 0.01 and distance <= Settings.AimMaxDistance then
                    local angle = math.acos(math.clamp(camLook:Dot(offset.Unit), -1, 1))
                    if angle <= maxAngle and IsVisible(camera, camPos, player.Character, part.Position) then
                        local score = Settings.AimTargetByDistance and distance or angle
                        if score < bestScore then
                            best, bestScore = part, score
                        end
                    end
                end
            end
        end
    end

    return best
end

local function UpdateFovRing(camera)
    if not Settings.AimEnabled or not Settings.ShowFOV then
        FovRing.Visible = false
        return
    end
    local viewport = camera.ViewportSize
    local vfov = math.rad(camera.FieldOfView)
    local radius = (viewport.Y / 2) * (math.tan(math.rad(Settings.AimFOV) / 2) / math.tan(vfov / 2))
    local size = math.floor(radius * 2)
    FovRing.Size = UDim2.fromOffset(size, size)
    FovRing.Visible = true
end

----------------------------------------------------------------------
-- ESP
----------------------------------------------------------------------

local function DestroyEntry(player)
    local entry = cache[player]
    if entry then
        entry.folder:Destroy()
        cache[player] = nil
    end
end

local function CreateHighlight(entry)
    return New("Highlight", {
        Name = "Highlight",
        Adornee = entry.char,
        DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
        FillTransparency = 0.5,
        OutlineTransparency = 1,
        Enabled = false,
    }, entry.folder)
end

local function CreateCornerGui(entry)
    local gui = New("BillboardGui", {
        Name = "CornerGui",
        Adornee = entry.hrp,
        Size = UDim2.new(4, 0, 5.5, 0),
        AlwaysOnTop = true,
        Enabled = false,
    })

    local thickness, length = 2, 0.15
    for _, ax in ipairs({0, 1}) do
        for _, ay in ipairs({0, 1}) do
            local anchor = Vector2.new(ax, ay)
            local position = UDim2.new(ax, 0, ay, 0)
            New("Frame", {
                Position = position,
                AnchorPoint = anchor,
                Size = UDim2.new(length, 0, 0, thickness),
                BackgroundColor3 = Settings.BoxColor,
                BorderSizePixel = 0,
            }, gui)
            New("Frame", {
                Position = position,
                AnchorPoint = anchor,
                Size = UDim2.new(0, thickness, length, 0),
                BackgroundColor3 = Settings.BoxColor,
                BorderSizePixel = 0,
            }, gui)
        end
    end

    gui.Parent = entry.folder
    return gui
end

local function CreateNameGui(entry)
    local gui = New("BillboardGui", {
        Name = "NameGui",
        Adornee = entry.hrp,
        Size = UDim2.new(0, 120, 0, 34),
        StudsOffset = Vector3.new(0, 4.5, 0),
        AlwaysOnTop = true,
        Enabled = false,
    })

    entry.nameLabel = New("TextLabel", {
        Size = UDim2.new(1, 0, 0.55, 0),
        BackgroundTransparency = 1,
        Text = entry.player.Name,
        TextColor3 = Color3.new(1, 1, 1),
        Font = FONT_BOLD,
        TextSize = 14,
        TextStrokeTransparency = 0.5,
    }, gui)

    entry.distanceLabel = New("TextLabel", {
        Size = UDim2.new(1, 0, 0.45, 0),
        Position = UDim2.new(0, 0, 0.55, 0),
        BackgroundTransparency = 1,
        Text = "",
        TextColor3 = Theme.SubText,
        Font = FONT,
        TextSize = 12,
        TextStrokeTransparency = 0.5,
    }, gui)

    gui.Parent = entry.folder
    return gui
end

local function ResolveEntry(player)
    local char = player.Character
    if not char then
        DestroyEntry(player)
        return nil
    end

    local entry = cache[player]
    if entry and entry.char == char and entry.hum.Parent == char and entry.hrp.Parent == char then
        return entry
    end

    DestroyEntry(player)

    local hum = char:FindFirstChildOfClass("Humanoid")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not (hum and hrp) then
        return nil
    end

    local old = char:FindFirstChild("ESP_Folder")
    if old then
        old:Destroy()
    end

    entry = {
        player = player,
        char = char,
        hum = hum,
        hrp = hrp,
        folder = New("Folder", {Name = "ESP_Folder"}, char),
        shown = false,
    }
    cache[player] = entry
    return entry
end

local function HideEntry(entry)
    if not entry.shown then
        return
    end
    entry.shown = false
    if entry.highlight then entry.highlight.Enabled = false end
    if entry.cornerGui then entry.cornerGui.Enabled = false end
    if entry.nameGui then entry.nameGui.Enabled = false end
end

local function SetFeature(entry, field, enabled, create)
    local object = entry[field]
    if enabled then
        if not object then
            object = create(entry)
            entry[field] = object
        end
        object.Enabled = true
    elseif object then
        object.Enabled = false
    end
    return object
end

local WHITE = BrickColor.new("White")

local function IsTeammate(player)
    if player == LocalPlayer then
        return false
    end
    if player.Team ~= nil and LocalPlayer.Team ~= nil then
        return player.Team == LocalPlayer.Team
    end
    local myColor = LocalPlayer.TeamColor
    local theirColor = player.TeamColor
    if myColor ~= WHITE and theirColor == myColor then
        return true
    end
    return false
end

local function UpdatePlayer(player, origin, maxDistanceSquared, myPos)
    if Settings.EspTeamCheck and IsTeammate(player) then
        local cached = cache[player]
        if cached then
            HideEntry(cached)
        end
        return
    end

    local entry = ResolveEntry(player)
    if not entry then
        return
    end

    if entry.hum.Health <= 0 then
        HideEntry(entry)
        return
    end

    if origin then
        local offset = entry.hrp.Position - origin
        if offset:Dot(offset) > maxDistanceSquared then
            HideEntry(entry)
            return
        end
    end

    entry.shown = true

    local highlight = SetFeature(entry, "highlight", Settings.Chams, CreateHighlight)
    if highlight and Settings.Chams then
        local color = Settings.ChamsColor
        if Settings.HealthChams then
            local maxHealth = entry.hum.MaxHealth
            local ratio = maxHealth > 0 and math.clamp(entry.hum.Health / maxHealth, 0, 1) or 1
            color = Color3.fromHSV(ratio * 0.35, 1, 1)
        end
        if entry.color ~= color then
            entry.color = color
            highlight.FillColor = color
        end
    end

    SetFeature(entry, "cornerGui", Settings.BoxESP, CreateCornerGui)

    local nameGui = SetFeature(entry, "nameGui", Settings.NameESP or Settings.ShowDistance, CreateNameGui)
    if nameGui then
        entry.nameLabel.Visible = Settings.NameESP
        entry.distanceLabel.Visible = Settings.ShowDistance
        if Settings.ShowDistance and myPos then
            local distance = (entry.hrp.Position - myPos).Magnitude
            entry.distanceLabel.Text = string.format("%d m", math.floor(distance))
        end
    end
end

----------------------------------------------------------------------
-- UNLOAD
----------------------------------------------------------------------

local function Unload()
    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end
    table.clear(connections)

    pcall(function()
        RunService:UnbindFromRenderStep(renderName)
    end)

    for player in pairs(cache) do
        DestroyEntry(player)
    end

    ScreenGui:Destroy()
    Overlay:Destroy()
    _G.UniversalHub_Unload = nil
end
_G.UniversalHub_Unload = Unload

----------------------------------------------------------------------
-- LOOPS
----------------------------------------------------------------------

RunService:BindToRenderStep(renderName, Enum.RenderPriority.Camera.Value + 1, function(dt)
    local camera = workspace.CurrentCamera
    if not camera then
        return
    end

    UpdateFovRing(camera)

    if not Settings.AimEnabled then
        return
    end
    if not Settings.AlwaysAim and not holding then
        return
    end

    local target = FindTarget(camera)
    if not target then
        return
    end

    local desired = CFrame.lookAt(camera.CFrame.Position, target.Position)
    local alpha = 1 - math.exp(-Settings.AimSmoothness * dt)
    camera.CFrame = camera.CFrame:Lerp(desired, alpha)
end)

local UPDATE_INTERVAL = 0.1
local accumulator = 0
local idle = true

Connect(RunService.Heartbeat, function(deltaTime)
    accumulator += deltaTime
    if accumulator < UPDATE_INTERVAL then
        return
    end
    accumulator = 0

    if not (Settings.BoxESP or Settings.NameESP or Settings.Chams) then
        if not idle then
            for _, entry in pairs(cache) do
                HideEntry(entry)
            end
            idle = true
        end
        return
    end
    idle = false

    local myChar = LocalPlayer.Character
    local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")
    local camera = workspace.CurrentCamera
    local myPos = (myRoot and myRoot.Position) or (camera and camera.CFrame.Position)
    local origin = Settings.DistanceLimit and myPos or nil
    local maxDistanceSquared = Settings.EspMaxDistance * Settings.EspMaxDistance

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            UpdatePlayer(player, origin, maxDistanceSquared, myPos)
        end
    end
end)

Connect(Players.PlayerRemoving, DestroyEntry)

----------------------------------------------------------------------
-- GUI
----------------------------------------------------------------------

local MainFrame = New("Frame", {
    Size = UDim2.new(0, 260, 0, 0),
    AutomaticSize = Enum.AutomaticSize.Y,
    Position = UDim2.new(0.05, 0, 0.15, 0),
    BackgroundColor3 = Theme.Background,
    BorderSizePixel = 0,
    Active = true,
}, ScreenGui)
Round(MainFrame, 10)
New("UIListLayout", {
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 8),
}, MainFrame)
New("UIPadding", {
    PaddingTop = UDim.new(0, 10),
    PaddingBottom = UDim.new(0, 10),
    PaddingLeft = UDim.new(0, 12),
    PaddingRight = UDim.new(0, 12),
}, MainFrame)

local Header = New("Frame", {
    Size = UDim2.new(1, 0, 0, 28),
    BackgroundTransparency = 1,
    Active = true,
    LayoutOrder = NextOrder(),
}, MainFrame)
New("TextLabel", {
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1,
    Text = "Universal Hub",
    TextColor3 = Theme.Text,
    Font = FONT_BOLD,
    TextSize = 18,
    TextXAlignment = Enum.TextXAlignment.Left,
}, Header)

local TabBar = New("Frame", {
    Size = UDim2.new(1, 0, 0, 28),
    BackgroundTransparency = 1,
    LayoutOrder = NextOrder(),
}, MainFrame)
New("UIListLayout", {
    FillDirection = Enum.FillDirection.Horizontal,
    SortOrder = Enum.SortOrder.LayoutOrder,
    Padding = UDim.new(0, 6),
}, TabBar)

local Pages = {}
local TabButtons = {}

local function SelectTab(index)
    for i, page in ipairs(Pages) do
        page.Visible = (i == index)
    end
    for i, button in ipairs(TabButtons) do
        local active = (i == index)
        button.BackgroundColor3 = active and Theme.Accent or Theme.Surface
        button.TextColor3 = active and Color3.new(1, 1, 1) or Theme.SubText
    end
end

local function CreatePage()
    local page = New("ScrollingFrame", {
        Size = UDim2.new(1, 0, 0, 300),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        ScrollBarThickness = 4,
        ScrollBarImageColor3 = Theme.Track,
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        Visible = false,
        LayoutOrder = NextOrder(),
    }, MainFrame)
    New("UIListLayout", {
        SortOrder = Enum.SortOrder.LayoutOrder,
        Padding = UDim.new(0, 6),
    }, page)
    New("UIPadding", {
        PaddingRight = UDim.new(0, 6),
    }, page)
    table.insert(Pages, page)
    return page
end

local function CreateTab(name, index)
    local button = New("TextButton", {
        Size = UDim2.new(0.5, -3, 1, 0),
        BackgroundColor3 = Theme.Surface,
        AutoButtonColor = false,
        Font = FONT,
        TextSize = 14,
        Text = name,
        LayoutOrder = index,
    }, TabBar)
    Round(button, 6)
    button.MouseButton1Click:Connect(function()
        SelectTab(index)
    end)
    table.insert(TabButtons, button)
end

local function CreateSection(parent, name)
    New("TextLabel", {
        Size = UDim2.new(1, 0, 0, 22),
        BackgroundTransparency = 1,
        Text = name,
        TextColor3 = Theme.SubText,
        Font = FONT_BOLD,
        TextSize = 12,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Bottom,
        LayoutOrder = NextOrder(),
    }, parent)
end

local function CreateToggle(parent, name, key, onChange)
    local button = New("TextButton", {
        Size = UDim2.new(1, 0, 0, 30),
        BackgroundColor3 = Theme.Surface,
        AutoButtonColor = false,
        Font = FONT,
        TextSize = 14,
        LayoutOrder = NextOrder(),
    }, parent)
    Round(button, 6)

    local function Refresh()
        local enabled = Settings[key]
        button.Text = name .. ": " .. (enabled and "ON" or "OFF")
        button.BackgroundColor3 = enabled and Theme.Accent or Theme.Surface
        button.TextColor3 = enabled and Color3.new(1, 1, 1) or Theme.SubText
    end
    Refresh()

    button.MouseButton1Click:Connect(function()
        Settings[key] = not Settings[key]
        Refresh()
        if onChange then
            onChange(Settings[key])
        end
    end)
end

local function CreateSlider(parent, name, accent, min, max, step, initial, onChange, format)
    format = format or tostring

    local row = New("Frame", {
        Size = UDim2.new(1, 0, 0, 36),
        BackgroundTransparency = 1,
        LayoutOrder = NextOrder(),
    }, parent)

    New("TextLabel", {
        Size = UDim2.new(0.5, 0, 0, 16),
        BackgroundTransparency = 1,
        Text = name,
        TextColor3 = Theme.Text,
        Font = FONT,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Left,
    }, row)

    local valueLabel = New("TextLabel", {
        Size = UDim2.new(0.5, 0, 0, 16),
        Position = UDim2.new(0.5, 0, 0, 0),
        BackgroundTransparency = 1,
        TextColor3 = Theme.SubText,
        Font = FONT,
        TextSize = 14,
        TextXAlignment = Enum.TextXAlignment.Right,
    }, row)

    local track = New("Frame", {
        Size = UDim2.new(1, 0, 0, 4),
        Position = UDim2.new(0, 0, 0, 24),
        BackgroundColor3 = Theme.Track,
        BorderSizePixel = 0,
    }, row)
    Round(track, 2)

    local fill = New("Frame", {
        Size = UDim2.new(0, 0, 1, 0),
        BackgroundColor3 = accent,
        BorderSizePixel = 0,
    }, track)
    Round(fill, 2)

    local thumb = New("Frame", {
        Size = UDim2.new(0, 12, 0, 12),
        AnchorPoint = Vector2.new(0.5, 0.5),
        BackgroundColor3 = accent,
        BorderSizePixel = 0,
    }, track)
    Round(thumb, 6)

    local hit = New("TextButton", {
        Size = UDim2.new(1, 0, 0, 20),
        Position = UDim2.new(0, 0, 0, 16),
        BackgroundTransparency = 1,
        Text = "",
    }, row)

    local value = initial

    local function Apply(newValue)
        value = newValue
        local percent = (value - min) / (max - min)
        fill.Size = UDim2.new(percent, 0, 1, 0)
        thumb.Position = UDim2.new(percent, 0, 0.5, 0)
        valueLabel.Text = format(value)
    end
    Apply(initial)

    local function Drag(input)
        local percent = math.clamp((input.Position.X - track.AbsolutePosition.X) / track.AbsoluteSize.X, 0, 1)
        local newValue = math.floor((min + percent * (max - min)) / step + 0.5) * step
        newValue = math.clamp(newValue, min, max)
        if newValue ~= value then
            Apply(newValue)
            onChange(newValue)
        end
    end

    hit.InputBegan:Connect(function(input)
        if IsPointer(input) then
            activeDrag = Drag
            Drag(input)
        end
    end)
end

local AimbotPage = CreatePage()
local EspPage = CreatePage()
CreateTab("Aimbot", 1)
CreateTab("ESP", 2)

CreateSection(AimbotPage, "AIMBOT")
CreateToggle(AimbotPage, "Aimbot", "AimEnabled")
CreateToggle(AimbotPage, "Always Aim", "AlwaysAim")
CreateToggle(AimbotPage, "Team Check (Aim)", "AimTeamCheck")
CreateToggle(AimbotPage, "Wall Check", "AimWallCheck")
CreateToggle(AimbotPage, "Target by Distance", "AimTargetByDistance")
CreateToggle(AimbotPage, "Show FOV", "ShowFOV")
CreateSlider(AimbotPage, "Field of View", Theme.Accent, 10, 180, 1, Settings.AimFOV, function(value)
    Settings.AimFOV = value
end, function(value)
    return value .. "°"
end)
CreateSlider(AimbotPage, "Max Distance", Theme.Accent, 50, 1000, 10, Settings.AimMaxDistance, function(value)
    Settings.AimMaxDistance = value
end, function(value)
    return value .. " studs"
end)
CreateSlider(AimbotPage, "Smoothness", Theme.Accent, 1, 30, 1, Settings.AimSmoothness, function(value)
    Settings.AimSmoothness = value
end)

CreateSection(EspPage, "ESP")
CreateToggle(EspPage, "Corner ESP", "BoxESP")
CreateToggle(EspPage, "Name ESP", "NameESP")
CreateToggle(EspPage, "Chams", "Chams")
CreateToggle(EspPage, "Health Based", "HealthChams")
CreateToggle(EspPage, "Team Check (ESP)", "EspTeamCheck")
CreateToggle(EspPage, "Distance Limit", "DistanceLimit")
CreateToggle(EspPage, "Show Distance", "ShowDistance")
CreateSlider(EspPage, "Max Distance", Theme.Accent, 50, 1000, 10, Settings.EspMaxDistance, function(value)
    Settings.EspMaxDistance = value
end, function(value)
    return value .. " studs"
end)

CreateSection(EspPage, "CHAMS COLOR")
local channels = {R = 255, G = 0, B = 0}

local function CreateChannel(parent, name, channel, accent)
    CreateSlider(parent, name, accent, 0, 255, 1, channels[channel], function(value)
        channels[channel] = value
        Settings.ChamsColor = Color3.fromRGB(channels.R, channels.G, channels.B)
    end)
end
CreateChannel(EspPage, "Red", "R", Color3.fromRGB(235, 80, 80))
CreateChannel(EspPage, "Green", "G", Color3.fromRGB(80, 200, 80))
CreateChannel(EspPage, "Blue", "B", Color3.fromRGB(80, 130, 255))

local UnloadButton = New("TextButton", {
    Size = UDim2.new(1, 0, 0, 30),
    BackgroundColor3 = Theme.DangerSurface,
    AutoButtonColor = false,
    Text = "Unload",
    TextColor3 = Theme.DangerText,
    Font = FONT,
    TextSize = 15,
    LayoutOrder = NextOrder(),
}, MainFrame)
Round(UnloadButton, 6)
UnloadButton.MouseButton1Click:Connect(Unload)

local Footer = New("Frame", {
    Size = UDim2.new(1, 0, 0, 16),
    BackgroundTransparency = 1,
    LayoutOrder = NextOrder(),
}, MainFrame)
New("TextLabel", {
    Size = UDim2.new(1, 0, 1, 0),
    BackgroundTransparency = 1,
    Text = "Insert — menu   |   RMB — aim",
    TextColor3 = Theme.SubText,
    Font = FONT,
    TextSize = 12,
    TextXAlignment = Enum.TextXAlignment.Left,
}, Footer)

SelectTab(1)

----------------------------------------------------------------------
-- INPUT
----------------------------------------------------------------------

Header.InputBegan:Connect(function(input)
    if not IsPointer(input) then
        return
    end
    local dragStart = input.Position
    local origin = MainFrame.Position
    activeDrag = function(moveInput)
        local delta = moveInput.Position - dragStart
        MainFrame.Position = UDim2.new(
            origin.X.Scale, origin.X.Offset + delta.X,
            origin.Y.Scale, origin.Y.Offset + delta.Y
        )
    end
end)

Connect(UserInputService.InputChanged, function(input)
    if activeDrag and IsPointerMove(input) then
        activeDrag(input)
    end
end)

Connect(UserInputService.InputEnded, function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        holding = false
    end
    if IsPointer(input) then
        activeDrag = nil
    end
end)

Connect(UserInputService.InputBegan, function(input, processed)
    if processed then
        return
    end
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        holding = true
    elseif input.KeyCode == Enum.KeyCode.Insert then
        MainFrame.Visible = not MainFrame.Visible
    end
end)
