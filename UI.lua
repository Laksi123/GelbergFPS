-- GelbergFPS: окно.
local ADDON, ns = ...
local L = ns.L
local UI = {}
ns.UI = UI

local frame
local function Build()
    local f = CreateFrame("Frame", "GelbergFPSFrame", UIParent, "BackdropTemplate")
    f:SetSize(420, 380)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true) f:EnableMouse(true) f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropColor(0.06, 0.06, 0.08, 0.96)
    f:SetBackdropBorderColor(0.25, 0.75, 1, 1)
    f:Hide()
    tinsert(UISpecialFrames, "GelbergFPSFrame")

    local function Text(size, x, y, w, color)
        local t = f:CreateFontString(nil, "OVERLAY")
        t:SetFont(STANDARD_TEXT_FONT, size, "")
        t:SetPoint("TOPLEFT", x, y)
        t:SetWidth(w or 396)
        t:SetJustifyH("LEFT")
        t:SetTextColor(color and color[1] or 1, color and color[2] or 1, color and color[3] or 1)
        return t
    end
    local function Button(text, x, y, w, onClick)
        local b = CreateFrame("Button", nil, f, "BackdropTemplate")
        b:SetSize(w, 28)
        b:SetPoint("TOPLEFT", x, y)
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        b:SetBackdropColor(0.12, 0.14, 0.18, 1)
        b:SetBackdropBorderColor(0.25, 0.5, 0.7, 1)
        local fs = b:CreateFontString(nil, "OVERLAY")
        fs:SetFont(STANDARD_TEXT_FONT, 12, "")
        fs:SetPoint("CENTER")
        fs:SetText(text)
        b:SetScript("OnEnter", function(self) self:SetBackdropColor(0.18, 0.24, 0.32, 1) end)
        b:SetScript("OnLeave", function(self) self:SetBackdropColor(0.12, 0.14, 0.18, 1) end)
        b:SetScript("OnClick", onClick)
        return b
    end

    local title = Text(15, 12, -10, 360, { 0.25, 0.75, 1 })
    title:SetText("GelbergFPS")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    f.gpu = Text(11, 12, -34, 396, { 0.8, 0.8, 0.8 })
    f.fps = Text(13, 12, -56, 396)
    f.active = Text(11, 12, -78, 396, { 0.7, 0.9, 0.7 })

    Button(L("Макс FPS"), 12, -104, 196, function() ns.Apply("maxfps") UI.Refresh() end)
    Button(L("Баланс"), 214, -104, 194, function() ns.Apply("balance") UI.Refresh() end)
    Button(L("Вернуть мои настройки"), 12, -138, 396, function() if ns.Restore() then ns.db.active = nil end UI.Refresh() end)

    local sep = Text(11, 12, -178, 396, { 0.6, 0.6, 0.6 })
    sep:SetText(L("Замеры (стой на месте, лучше в оживлённом месте, например в городе)"))

    f.status = Text(11, 12, -236, 396, { 1, 0.85, 0.3 })
    Button(L("Замер FPS (20 сек)"), 12, -198, 196, function()
        if ns.Bench.Running() then return end
        f.status:SetText(L("Замер: 20 сек..."))
        ns.Bench.Measure(20, function(r)
            ns.db.results[#ns.db.results + 1] = { t = date("%d.%m %H:%M"), mode = ns.db.active or L("свои"), avg = r.avg, low = r.low }
            f.status:SetText(string.format(L("Готово: средний %.0f, нижние 5%% %.0f, минимум %.0f FPS"), r.avg, r.low, r.min))
            UI.Refresh()
        end, function(left) f.status:SetText(string.format(L("Замер: ещё %d сек"), math.ceil(left))) end)
    end)
    Button(L("Процессор или видеокарта?"), 214, -198, 194, function()
        ns.Bench.CpuGpu(function(s) f.status:SetText(s) end, function(a, b, verdict)
            f.status:SetText(string.format(L("FPS %.0f -> %.0f при разрешении ×0.5.\n%s"), a.avg, b.avg, verdict))
        end)
    end)

    Button(L("Анализ просадок (в ключе или бою)"), 12, -258, 396, function() ns.Analysis.Open() end)

    f.history = Text(11, 12, -298, 396, { 0.8, 0.8, 0.8 })
    f.note = Text(10, 12, -356, 396, { 0.5, 0.5, 0.5 })
    f.note:SetText(L("Настройки меняются командой игры; в бою недоступно. Сохраняю твои старые настройки перед первым применением."))
    f:SetScript("OnUpdate", function(self, el)
        self.acc = (self.acc or 0) + el
        if self.acc > 0.5 then self.acc = 0; self.fps:SetText(string.format(L("Сейчас: %.0f FPS"), GetFramerate() or 0)) end
    end)
    return f
end

function UI.Refresh()
    if not frame then return end
    local g = ns.GpuNames()
    frame.gpu:SetText(L("Видеокарта: ") .. (#g > 0 and table.concat(g, " | ") or L("игра не отдала название")))
    local a = ns.db.active
    frame.active:SetText(a and (L("Сейчас применено: ") .. (ns.Presets[a] and ns.Presets[a].title or a)) or L("Сейчас: твои собственные настройки"))
    local lines = { L("Последние замеры:") }
    local r = ns.db.results
    for i = math.max(1, #r - 3), #r do
        lines[#lines + 1] = string.format(L("%s  %s  средний %.0f  нижние 5%% %.0f"), r[i].t, r[i].mode == "maxfps" and L("Макс FPS") or (r[i].mode == "balance" and L("Баланс") or L("свои")), r[i].avg, r[i].low)
    end
    if #r == 0 then lines[#lines + 1] = L("пока нет") end
    frame.history:SetText(table.concat(lines, "\n"))
end

function UI.Toggle()
    if not frame then frame = Build() end
    if frame:IsShown() then frame:Hide() else frame:Show() UI.Refresh() end
end
