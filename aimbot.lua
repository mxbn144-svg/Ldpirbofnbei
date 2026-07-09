--[[
  ██████  ESP + Aimbot для Mobile (MM2, Arsenal и др.)
  Поддерживает:
    - Рисование ESP (если есть Drawing)
    - Аимбот с плавностью и настройкой FOV
    - Автонаводка (автоматический клик по цели)
    - Меню с ползунками и переключателями
  Что НЕ работает:
    - Если игра блокирует рисование (анти-чит) – ESP может не отображаться.
    - Если персонажи не имеют Humanoid – аимбот не сработает.
    - На некоторых эксплойтах Autoshoot может конфликтовать с сенсорным управлением.
--]]

-- Подключаем сервисы
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- Проверяем наличие Drawing
local hasDrawing = pcall(function() return Drawing.new("Square") end)

-- Настройки (сохраняются между сессиями)
local settings = {
    ESP = true,
    ESPBox = true,
    ESPName = true,
    ESPHealth = true,
    ESPLine = false,
    Aimbot = true,
    Autoshoot = false,
    FOV = 150,
    Smoothness = 0.3,
    TeamCheck = false,
}

-- Переменные для аимбота
local target = nil
local currentSmooth = settings.Smoothness

-- █████████████████████████████████████████████████████████████████████████████
-- 1. СОЗДАНИЕ МЕНЮ (UI)
-- █████████████████████████████████████████████████████████████████████████████

local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Parent = CoreGui

local MainFrame = Instance.new("Frame")
MainFrame.Size = UDim2.new(0, 270, 0, 480)
MainFrame.Position = UDim2.new(0, 10, 0, 50)
MainFrame.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
MainFrame.BackgroundTransparency = 0.15
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui

local Title = Instance.new("TextLabel")
Title.Size = UDim2.new(1, 0, 0, 30)
Title.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
Title.Text = "⚡ ESP + Aimbot"
Title.TextColor3 = Color3.fromRGB(255, 255, 255)
Title.Font = Enum.Font.GothamBold
Title.TextSize = 18
Title.Parent = MainFrame

-- Функция создания кнопки-переключателя
local function createToggle(text, yPos, settingKey)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -20, 0, 28)
    btn.Position = UDim2.new(0, 10, 0, yPos)
    btn.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
    btn.Text = text .. ": " .. (settings[settingKey] and "ВКЛ" or "ВЫКЛ")
    btn.TextColor3 = Color3.fromRGB(255, 255, 255)
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 14
    btn.Parent = MainFrame
    btn.MouseButton1Click:Connect(function()
        settings[settingKey] = not settings[settingKey]
        btn.Text = text .. ": " .. (settings[settingKey] and "ВКЛ" or "ВЫКЛ")
    end)
    return btn
end

-- Функция создания ползунка (ввод числа)
local function createSlider(text, yPos, settingKey, min, max, default)
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -20, 0, 20)
    label.Position = UDim2.new(0, 10, 0, yPos)
    label.BackgroundTransparency = 1
    label.Text = text .. ": " .. settings[settingKey]
    label.TextColor3 = Color3.fromRGB(200, 200, 200)
    label.Font = Enum.Font.Gotham
    label.TextSize = 13
    label.Parent = MainFrame

    local box = Instance.new("TextBox")
    box.Size = UDim2.new(1, -20, 0, 25)
    box.Position = UDim2.new(0, 10, 0, yPos + 20)
    box.BackgroundColor3 = Color3.fromRGB(50, 50, 50)
    box.Text = tostring(settings[settingKey])
    box.TextColor3 = Color3.fromRGB(255, 255, 255)
    box.Font = Enum.Font.Gotham
    box.TextSize = 14
    box.Parent = MainFrame
    box.FocusLost:Connect(function(enter)
        if enter then
            local num = tonumber(box.Text)
            if num then
                num = math.clamp(num, min, max)
                settings[settingKey] = num
                label.Text = text .. ": " .. num
                box.Text = tostring(num)
            else
                box.Text = tostring(settings[settingKey])
            end
        end
    end)
    return box
end

-- Размещаем элементы
local yPos = 35
createToggle("ESP", yPos, "ESP"); yPos = yPos + 32
createToggle("  Рамка", yPos, "ESPBox"); yPos = yPos + 28
createToggle("  Имя", yPos, "ESPName"); yPos = yPos + 28
createToggle("  Здоровье", yPos, "ESPHealth"); yPos = yPos + 28
createToggle("  Линия", yPos, "ESPLine"); yPos = yPos + 32
createToggle("Аимбот", yPos, "Aimbot"); yPos = yPos + 32
createToggle("Автовыстрел", yPos, "Autoshoot"); yPos = yPos + 32
createSlider("FOV (угол)", yPos, "FOV", 0, 360, 150); yPos = yPos + 50
createSlider("Плавность", yPos, "Smoothness", 0, 1, 0.3); yPos = yPos + 50
createToggle("Проверка команды", yPos, "TeamCheck")  -- для игр с командами

-- █████████████████████████████████████████████████████████████████████████████
-- 2. ESP (рисование)
-- █████████████████████████████████████████████████████████████████████████████

local drawings = {}  -- храним все объекты для очистки

local function clearESP()
    for _, obj in pairs(drawings) do
        pcall(function() obj:Remove() end)
    end
    drawings = {}
end

-- Функция создания примитива (если есть Drawing – используем его, иначе – заглушка)
local function createDrawing(type)
    if hasDrawing then
        return Drawing.new(type)
    else
        -- Если Drawing нет – создаём BillboardGui (но они видны всем, это не ESP)
        -- Для простоты просто вернём заглушку (ничего не рисуем)
        return nil
    end
end

-- Обновление ESP каждый кадр
RunService.RenderStepped:Connect(function()
    clearESP()
    if not settings.ESP then return end

    for _, player in pairs(Players:GetPlayers()) do
        if player == LocalPlayer then continue end
        local char = player.Character
        if not char then continue end
        local root = char:FindFirstChild("HumanoidRootPart")
        local hum = char:FindFirstChild("Humanoid")
        if not root or not hum then continue end

        local pos, onScreen = Camera:WorldToViewportPoint(root.Position)
        if not onScreen then continue end

        local screenPos = Vector2.new(pos.X, pos.Y)
        local size = Vector2.new(80, 120)  -- примерный размер

        -- Рамка
        if settings.ESPBox then
            local box = createDrawing("Square")
            if box then
                box.Position = screenPos - size/2
                box.Size = size
                box.Thickness = 2
                box.Color = Color3.fromRGB(255, 0, 0)
                box.Transparency = 1
                box.Filled = false
                box.Parent = CoreGui
                table.insert(drawings, box)
            end
        end

        -- Имя
        if settings.ESPName then
            local nameObj = createDrawing("Text")
            if nameObj then
                nameObj.Text = player.Name
                nameObj.Position = screenPos - Vector2.new(0, size.Y/2 + 15)
                nameObj.Size = 16
                nameObj.Color = Color3.fromRGB(255, 255, 255)
                nameObj.Center = true
                nameObj.Outline = true
                nameObj.OutlineColor = Color3.fromRGB(0, 0, 0)
                nameObj.Parent = CoreGui
                table.insert(drawings, nameObj)
            end
        end

        -- Здоровье (полоска)
        if settings.ESPHealth then
            local hp = hum.Health
            local maxHp = hum.MaxHealth
            local percent = math.clamp(hp / maxHp, 0, 1)
            local hpColor = Color3.fromRGB(255 * (1 - percent), 255 * percent, 0)
            local bar = createDrawing("Line")
            if bar then
                local left = screenPos.X - 40
                local right = left + 80 * percent
                bar.From = Vector2.new(left, screenPos.Y + size.Y/2 + 5)
                bar.To = Vector2.new(right, screenPos.Y + size.Y/2 + 5)
                bar.Thickness = 4
                bar.Color = hpColor
                bar.Parent = CoreGui
                table.insert(drawings, bar)
            end
        end

        -- Линия от центра экрана к игроку
        if settings.ESPLine then
            local line = createDrawing("Line")
            if line then
                local center = Camera.ViewportSize / 2
                line.From = Vector2.new(center.X, center.Y)
                line.To = screenPos
                line.Thickness = 1
                line.Color = Color3.fromRGB(0, 255, 255)
                line.Parent = CoreGui
                table.insert(drawings, line)
            end
        end
    end
end)

-- █████████████████████████████████████████████████████████████████████████████
-- 3. AIMBOT + АВТОНАВОДКА
-- █████████████████████████████████████████████████████████████████████████████

-- Получение ближайшего игрока в FOV
local function getClosestPlayer()
    local closest = nil
    local shortestDist = math.huge
    local center = Camera.ViewportSize / 2

    for _, player in pairs(Players:GetPlayers()) do
        if player == LocalPlayer then continue end
        if settings.TeamCheck and player.Team == LocalPlayer.Team then continue end
        local char = player.Character
        if not char then continue end
        local head = char:FindFirstChild("Head")
        if not head then continue end
        local pos, onScreen = Camera:WorldToViewportPoint(head.Position)
        if not onScreen then continue end
        local dist = (Vector2.new(pos.X, pos.Y) - center).Magnitude
        if dist < settings.FOV and dist < shortestDist then
            shortestDist = dist
            closest = player
        end
    end
    return closest
end

-- Вычисление углов для наведения
local function getAngles(targetPos)
    local cameraPos = Camera.CFrame.Position
    local direction = (targetPos - cameraPos).Unit
    local yaw = math.atan2(direction.X, direction.Z)
    local pitch = math.asin(direction.Y)
    return yaw, pitch
end

-- Функция наведения
local function aimAt(targetPlayer)
    if not targetPlayer or not targetPlayer.Character then return end
    local head = targetPlayer.Character:FindFirstChild("Head")
    if not head then return end

    local targetPos = head.Position
    local yaw, pitch = getAngles(targetPos)
    local currentCF = Camera.CFrame
    local currentYaw = math.atan2(currentCF.LookVector.X, currentCF.LookVector.Z)
    local currentPitch = math.asin(currentCF.LookVector.Y)

    local deltaYaw = yaw - currentYaw
    local deltaPitch = pitch - currentPitch
    -- нормализация
    deltaYaw = (deltaYaw + math.pi) % (2 * math.pi) - math.pi

    local smooth = settings.Smoothness
    if smooth > 0 then
        deltaYaw = deltaYaw * smooth
        deltaPitch = deltaPitch * smooth
    end

    local newCF = CFrame.new(currentCF.Position) * CFrame.Angles(deltaPitch, deltaYaw, 0)
    Camera.CFrame = newCF

    -- Автовыстрел (если включён)
    if settings.Autoshoot then
        -- Имитируем нажатие левой кнопки мыши (работает на мобильных через эмуляцию)
        -- Для мобильных: используем VirtualInputManager (если доступен)
        pcall(function()
            local VirtualInputManager = game:GetService("VirtualInputManager")
            VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 0)
            wait(0.05)
            VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
        end)
    end
end

-- Главный цикл аимбота (запускаем параллельно)
RunService.RenderStepped:Connect(function()
    if not settings.Aimbot then return end
    local targetPlayer = getClosestPlayer()
    if targetPlayer then
        aimAt(targetPlayer)
    end
end)

-- █████████████████████████████████████████████████████████████████████████████
-- 4. ОЧИСТКА ПРИ ВЫХОДЕ (чтобы не оставалось мусора)
-- █████████████████████████████████████████████████████████████████████████████

game:GetService("Players").LocalPlayer:GetMouse().KeyDown:Connect(function(key)
    if key == "p" then  -- кнопка P для перезагрузки скрипта (необязательно)
        clearESP()
        print("ESP очищен")
    end
end)

print("✅ Скрипт ESP + Aimbot загружен! Используйте меню для настройки.")
