-- GelbergFPS: анализ просадок. Пишет FPS и контекст во время игры, потом объясняет, что тормозит.
local ADDON, ns = ...
local L = ns.L
local A = {}
ns.Analysis = A

local INTERVAL = 0.5
local MAXSAMPLES = 7200   -- 1 час

local rec = {}            -- состояние записи
local win

local function num(v) v = tonumber(v) return v or 0 end

local function LoadedAddons()
    local list = {}
    local getNum = (C_AddOns and C_AddOns.GetNumAddOns) or GetNumAddOns
    local getInfo = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    local isLoaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    for i = 1, getNum() do
        local name, title = getInfo(i)
        if name and isLoaded(name) then list[#list + 1] = { name = name, title = title or name } end
    end
    return list
end

local function AddonMs(name)
    if not (C_AddOnProfiler and C_AddOnProfiler.GetAddOnMetric and Enum and Enum.AddOnProfilerMetric) then return nil end
    local ok, v = pcall(C_AddOnProfiler.GetAddOnMetric, name, Enum.AddOnProfilerMetric.RecentAverageTime)
    if ok then return tonumber(v) end
end

local function Median(t)
    local c = {}
    for i = 1, #t do c[i] = t[i] end
    table.sort(c)
    return c[math.max(1, math.floor(#c / 2))] or 0
end

----------------------------------------------------------------------
-- Запись
----------------------------------------------------------------------
local function TakeSample(dt, frames, worstMs)
    local s = rec.state
    local fps = frames / math.max(dt, 0.001)
    local plates = 0
    if C_NamePlate and C_NamePlate.GetNamePlates then
        local ok, list = pcall(C_NamePlate.GetNamePlates)
        if ok and type(list) == "table" then plates = #list end
    end
    local _, itype = IsInInstance()
    local sample = {
        fps = fps, worst = worstMs,
        combat = UnitAffectingCombat("player") and true or false,
        plates = plates,
        group = GetNumGroupMembers() or 0,
        itype = itype or "none",
        enc = (IsEncounterInProgress and IsEncounterInProgress()) and true or false,
        zone = GetZoneText() or "",
    }
    -- просадка: заметно ниже обычного уровня или был рывок кадра
    s.recent[#s.recent + 1] = fps
    if #s.recent > 40 then table.remove(s.recent, 1) end
    local base = #s.recent >= 8 and Median(s.recent) or fps
    sample.drop = (#s.recent >= 8) and (fps < base * 0.75 or worstMs > 60) or false

    s.n = s.n + 1
    if sample.drop then s.nDrop = s.nDrop + 1 end
    if #s.samples < MAXSAMPLES then s.samples[#s.samples + 1] = sample end

    -- нагрузка по аддонам
    for _, a in ipairs(s.addons) do
        local ms = AddonMs(a.name)
        if ms then
            s.sumAll[a.name] = (s.sumAll[a.name] or 0) + ms
            if sample.drop then s.sumDrop[a.name] = (s.sumDrop[a.name] or 0) + ms end
        end
    end
end

function A.IsRecording() return rec.state ~= nil end

function A.Start(onTick)
    if rec.state then return end
    local s = {
        samples = {}, recent = {}, n = 0, nDrop = 0, sumAll = {}, sumDrop = {},
        addons = LoadedAddons(), t0 = GetTime(),
        profiler = (C_AddOnProfiler and C_AddOnProfiler.GetAddOnMetric and true or false),
    }
    rec.state = s
    local acc, frames, worst = 0, 0, 0
    local f = rec.frame or CreateFrame("Frame")
    rec.frame = f
    f:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        frames = frames + 1
        if el * 1000 > worst then worst = el * 1000 end
        if acc >= INTERVAL then
            pcall(TakeSample, acc, frames, worst)
            acc, frames, worst = 0, 0, 0
            if onTick then onTick(s) end
        end
    end)
end

function A.Stop()
    local s = rec.state
    if not s then return nil end
    rec.frame:SetScript("OnUpdate", nil)
    rec.state = nil
    s.t1 = GetTime()
    return A.Analyze(s)
end

----------------------------------------------------------------------
-- Разбор
----------------------------------------------------------------------
local function Avg(list, fn)
    local sum, c = 0, 0
    for _, x in ipairs(list) do local v = fn(x) if v then sum = sum + v c = c + 1 end end
    return c > 0 and sum / c or nil
end

function A.Analyze(s)
    local R = { recs = {}, lines = {} }
    local smp = s.samples
    local n = #smp
    R.n, R.seconds = n, (s.t1 or GetTime()) - s.t0
    if n < 20 then
        R.lines[1] = L("Запись слишком короткая (нужно хотя бы 10-15 секунд). Поиграй подольше, лучше целый ключ.")
        return R
    end
    local fpsAll = {}
    for i, x in ipairs(smp) do fpsAll[i] = x.fps end
    R.avg = Avg(smp, function(x) return x.fps end)
    R.median = Median(fpsAll)
    local function share(th)
        local c = 0
        for _, x in ipairs(smp) do if x.fps < th then c = c + 1 end end
        return 100 * c / n
    end
    R.below60, R.below45, R.below30 = share(60), share(45), share(30)

    local drops = {}
    for _, x in ipairs(smp) do if x.drop then drops[#drops + 1] = x end end
    R.drops = #drops

    local combat, calm = {}, {}
    for _, x in ipairs(smp) do if x.combat then combat[#combat + 1] = x else calm[#calm + 1] = x end end
    R.fpsCombat, R.fpsCalm = Avg(combat, function(x) return x.fps end), Avg(calm, function(x) return x.fps end)
    R.platesAll = Avg(smp, function(x) return x.plates end) or 0
    R.platesDrop = Avg(drops, function(x) return x.plates end) or 0

    R.lines[#R.lines + 1] = string.format(L("Записано %.0f мин. Средний FPS %.0f (обычно %.0f). Ниже 60: %.0f%% времени, ниже 45: %.0f%%, ниже 30: %.0f%%."),
        R.seconds / 60, R.avg, R.median, R.below60, R.below45, R.below30)
    if R.fpsCombat and R.fpsCalm then
        R.lines[#R.lines + 1] = string.format(L("В бою %.0f FPS, вне боя %.0f FPS."), R.fpsCombat, R.fpsCalm)
    end

    -- аддоны по нагрузке на процессор
    local ranking, total = {}, 0
    for _, a in ipairs(s.addons) do
        local sum = s.sumAll[a.name]
        if sum then
            local avg = sum / math.max(1, s.n)
            total = total + avg
            local dsum = s.sumDrop[a.name]
            ranking[#ranking + 1] = { name = a.name, title = a.title, avg = avg, drop = (dsum and s.nDrop > 0) and dsum / s.nDrop or nil }
        end
    end
    table.sort(ranking, function(a, b) return a.avg > b.avg end)
    R.addons, R.addonTotal, R.hasProfiler = ranking, total, s.profiler and #ranking > 0

    -- что именно предлагаем
    local function add(text, apply) R.recs[#R.recs + 1] = { text = text, apply = apply } end

    if R.hasProfiler then
        local shown = 0
        for _, a in ipairs(ranking) do
            if a.avg >= 0.7 and shown < 3 then
                shown = shown + 1
                local own = a.name:find("^Gelberg") and L(" (это мой аддон, скажи, и я его облегчу)") or ""
                add(string.format(L("Аддон «%s» берёт в среднем %.1f мс на кадр%s. Кадр при 60 FPS длится 16.7 мс, так что это %.0f%% бюджета. Открой его настройки и выключи лишнее или отключи аддон.%s"),
                    a.title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""), a.avg, a.drop and string.format(L(" (во время просадок %.1f мс)"), a.drop) or "", 100 * a.avg / 16.7, own))
            end
        end
        if total >= 4 then
            add(string.format(L("Все аддоны вместе берут около %.1f мс на кадр. Это много: выключи те, которыми почти не пользуешься."), total))
        end
    end

    if #drops > 0 then
        local inCombat, inEnc, outCombatWorld = 0, 0, 0
        for _, x in ipairs(drops) do
            if x.combat then inCombat = inCombat + 1 end
            if x.enc then inEnc = inEnc + 1 end
            if not x.combat and x.itype == "none" then outCombatWorld = outCombatWorld + 1 end
        end
        local fc, fe, fw = inCombat / #drops, inEnc / #drops, outCombatWorld / #drops
        if fc >= 0.6 and R.platesDrop >= 10 then
            local cur = tonumber(ns.GetC("nameplateMaxDistance")) or 60
            if cur > 40 then
                add(string.format(L("Просадки в основном в бою, и в это время на экране около %.0f неймплейтов. Предлагаю дальность неймплейтов 40 вместо %.0f: картинка не изменится, а процессору легче."), R.platesDrop, cur),
                    { { "nameplateMaxDistance", 40 } })
            end
        end
        if fc >= 0.6 then
            add(L("Просадки в бою: помогает снизить плотность заклинаний (чужие эффекты рисуются проще, свои остаются как есть). На картинку почти не влияет."),
                { { "graphicsSpellDensity", 2 }, { "raidGraphicsSpellDensity", 2 } })
        end
        if fe >= 0.4 then
            add(L("Много просадок на боссах: снизь плотность частиц на ступень, эффекты боссов останутся читаемыми."),
                { { "graphicsParticleDensity", 3 }, { "raidGraphicsParticleDensity", 3 } })
        end
        if fw >= 0.4 then
            add(L("Просадки вне подземелий и вне боя: в городе и на открытой местности помогает меньшая дальность прорисовки и детали окружения. Видно только вдали."),
                { { "graphicsViewDistance", 5 }, { "graphicsEnvironmentDetail", 4 } })
        end
    end
    if #drops == 0 then
        add(L("Явных просадок не нашлось, FPS ровный. Если всё равно кажется, что тормозит, запиши ещё раз во время боя на боссе."))
    end
    return R
end

----------------------------------------------------------------------
-- Применить совет: старые значения тоже кладутся в резервную копию
----------------------------------------------------------------------
function A.ApplyRec(rec_)
    if not rec_.apply then return end
    if InCombatLockdown() then ns.Print(L("В бою менять настройки нельзя.")) return end
    if not ns.db.backup then ns.Backup() end
    local c = 0
    for _, r in ipairs(rec_.apply) do
        local cur = ns.GetC(r[1])
        if cur ~= nil then
            if ns.db.backup[r[1]] == nil then ns.db.backup[r[1]] = cur end
            if ns.SetC(r[1], r[2]) then c = c + 1 end
        end
    end
    ns.Print(L("Применено настроек: ") .. c .. L(". «Вернуть мои настройки» отменит."))
end

----------------------------------------------------------------------
-- Окно
----------------------------------------------------------------------
local ROWS = 6
local function Build()
    local f = CreateFrame("Frame", "GelbergFPSAnalysisFrame", UIParent, "BackdropTemplate")
    f:SetSize(520, 520)
    f:SetPoint("CENTER", 0, 20)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true) f:EnableMouse(true) f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropColor(0.06, 0.06, 0.08, 0.97)
    f:SetBackdropBorderColor(0.25, 0.75, 1, 1)
    f:Hide()
    tinsert(UISpecialFrames, "GelbergFPSAnalysisFrame")

    local function Text(size, x, y, w, c)
        local t = f:CreateFontString(nil, "OVERLAY")
        t:SetFont(STANDARD_TEXT_FONT, size, "")
        t:SetPoint("TOPLEFT", x, y)
        t:SetWidth(w or 496)
        t:SetJustifyH("LEFT")
        t:SetJustifyV("TOP")
        t:SetTextColor(c and c[1] or 1, c and c[2] or 1, c and c[3] or 1)
        return t
    end
    local function Button(parent, text, x, y, w, h, onClick)
        local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
        b:SetSize(w, h)
        b:SetPoint("TOPLEFT", x, y)
        b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
        b:SetBackdropColor(0.12, 0.14, 0.18, 1)
        b:SetBackdropBorderColor(0.25, 0.5, 0.7, 1)
        local fs = b:CreateFontString(nil, "OVERLAY")
        fs:SetFont(STANDARD_TEXT_FONT, 12, "")
        fs:SetPoint("CENTER")
        fs:SetText(text)
        b.label = fs
        b:SetScript("OnEnter", function(self) self:SetBackdropColor(0.18, 0.24, 0.32, 1) end)
        b:SetScript("OnLeave", function(self) self:SetBackdropColor(0.12, 0.14, 0.18, 1) end)
        b:SetScript("OnClick", onClick)
        return b
    end

    local title = Text(15, 12, -10, 400, { 0.25, 0.75, 1 })
    title:SetText(L("GelbergFPS: анализ просадок"))
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    local help = Text(11, 12, -34, 496, { 0.75, 0.75, 0.75 })
    help:SetText(L("Нажми «Начать запись», сыграй ключ или бой на боссе, потом «Остановить». Я найду моменты, когда FPS падал, посмотрю, что в это время происходило и какие аддоны грузили процессор, и предложу исправления, которые почти не портят картинку."))

    f.toggle = Button(f, L("Начать запись"), 12, -92, 200, 30, function()
        if A.IsRecording() then
            local R = A.Stop()
            f.toggle.label:SetText(L("Начать запись"))
            f.live:SetText("")
            A.Show(R)
        else
            if InCombatLockdown() then end
            A.Start(function(s)
                f.live:SetText(string.format(L("Идёт запись: %d сек, просадок: %d"), math.floor(GetTime() - s.t0), s.nDrop))
            end)
            f.toggle.label:SetText(L("Остановить и показать итог"))
            f.status:SetText("")
            for i = 1, ROWS do f.rows[i]:Hide() end
        end
    end)
    f.live = Text(11, 224, -100, 280, { 1, 0.85, 0.3 })

    f.status = Text(11, 12, -132, 496, { 0.85, 0.85, 0.85 })
    f.status:SetHeight(70)

    f.rows = {}
    for i = 1, ROWS do
        local row = CreateFrame("Frame", nil, f)
        row:SetSize(496, 56)
        row:SetPoint("TOPLEFT", 12, -206 - (i - 1) * 50)
        local t = row:CreateFontString(nil, "OVERLAY")
        t:SetFont(STANDARD_TEXT_FONT, 11, "")
        t:SetPoint("TOPLEFT", 0, 0)
        t:SetWidth(390)
        t:SetJustifyH("LEFT")
        t:SetJustifyV("TOP")
        row.text = t
        row.btn = Button(row, L("Применить"), 400, -4, 94, 24, nil)
        row:Hide()
        f.rows[i] = row
    end
    return f
end

function A.Show(R)
    if not win then return end
    local lines = {}
    for _, l in ipairs(R.lines) do lines[#lines + 1] = l end
    if R.hasProfiler == false then
        lines[#lines + 1] = L("Нагрузку по аддонам игра не отдала, поэтому показываю только причины по контексту.")
    end
    win.status:SetText(table.concat(lines, "\n"))
    for i = 1, ROWS do
        local row, r = win.rows[i], R.recs[i]
        if r then
            row.text:SetText(i .. ". " .. r.text)
            if r.apply then
                row.btn:Show()
                row.btn:SetScript("OnClick", function(self) A.ApplyRec(r) self.label:SetText(L("Применено")) end)
                row.btn.label:SetText(L("Применить"))
            else
                row.btn:Hide()
            end
            row:Show()
        else
            row:Hide()
        end
    end
    ns.db.lastAnalysis = { time = date("%d.%m %H:%M"), lines = lines }
end

function A.Open()
    if not win then win = Build() end
    win:Show()
end
