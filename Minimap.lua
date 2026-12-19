-- GelbergFPS: кнопка у миникарты (перетаскивается по краю, клик открывает окно)
local ADDON, ns = ...
local L = ns.L

local button

local function UpdatePosition()
    local angle = math.rad(ns.db.minimap.angle or 200)
    local r = (Minimap:GetWidth() / 2) + 10
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

function ns.SetMinimapShown(shown)
    ns.db.minimap = ns.db.minimap or {}
    ns.db.minimap.hide = not shown
    if button then button:SetShown(shown) end
end

function ns.InitMinimap()
    if not Minimap or button then return end
    ns.db.minimap = ns.db.minimap or {}

    button = CreateFrame("Button", "GelbergFPSMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(18, 18)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexture("Interface\\AddOns\\GelbergFPS\\Media\\icon")
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")

    button:SetScript("OnClick", function(_, mouse)
        if mouse == "RightButton" then
            ns.SetMinimapShown(false)
            ns.Print(L("Кнопка у миникарты скрыта. Вернуть: /gfps minimap"))
            return
        end
        if ns.UI then ns.UI.Toggle() end
    end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local scale = Minimap:GetEffectiveScale()
            px, py = px / scale, py / scale
            ns.db.minimap.angle = math.deg(math.atan2(py - my, px - mx))
            UpdatePosition()
        end)
    end)
    button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("|cff40c0ffGelberg|rFPS")
        GameTooltip:AddLine(L("Подбор графики и анализ просадок FPS"), 1, 1, 1, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L("Клик: открыть"), 0.7, 0.7, 0.7)
        GameTooltip:AddLine(L("Перетащить: сдвинуть по краю миникарты"), 0.7, 0.7, 0.7)
        GameTooltip:AddLine(L("Правый клик: скрыть кнопку"), 0.7, 0.7, 0.7)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)

    UpdatePosition()
    button:SetShown(not ns.db.minimap.hide)
end
