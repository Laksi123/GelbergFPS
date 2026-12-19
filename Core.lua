-- GelbergFPS: общее. Сохранение, применение настроек, резервная копия.
local ADDON, ns = ...
local L = ns.L
ns.Name = ADDON

function ns.Print(msg) print("|cff40c0ffGelbergFPS|r: " .. tostring(msg)) end

local function GetC(name)
    local ok, v = pcall(C_CVar and C_CVar.GetCVar or GetCVar, name)
    if ok then return v end
end
local function SetC(name, value)
    local ok = pcall(C_CVar and C_CVar.SetCVar or SetCVar, name, tostring(value))
    return ok
end
ns.GetC, ns.SetC = GetC, SetC

-- Видеокарта(и) из настроек игры
function ns.GpuNames()
    local out = {}
    if C_VideoOptions and C_VideoOptions.GetGxAdapterInfo then
        local ok, list = pcall(C_VideoOptions.GetGxAdapterInfo)
        if ok and type(list) == "table" then
            for _, a in ipairs(list) do
                if type(a) == "table" and a.name then out[#out + 1] = a.name end
            end
        end
    end
    return out
end

-- Резервная копия всех настроек из списка пресетов
function ns.Backup()
    ns.db.backup = {}
    ns.db.backupTime = date and date("%d.%m %H:%M") or ""
    for _, name in ipairs(ns.AllCVars) do
        local v = GetC(name)
        if v ~= nil then ns.db.backup[name] = v end
    end
end

function ns.Restore()
    if InCombatLockdown() then ns.Print(L("В бою менять настройки нельзя.")) return false end
    if not ns.db.backup then ns.Print(L("Резервной копии пока нет.")) return false end
    local n = 0
    for name, v in pairs(ns.db.backup) do
        if SetC(name, v) then n = n + 1 end
    end
    ns.Print(L("Старые настройки возвращены (") .. n .. ").")
    return true
end

-- Применить пресет. Первый раз сохраняем старые настройки.
function ns.Apply(key)
    if InCombatLockdown() then ns.Print(L("В бою менять настройки нельзя.")) return false end
    local preset = ns.Presets[key]
    if not preset then return false end
    if not ns.db.backup then ns.Backup() end
    local set, skipped = 0, 0
    for _, row in ipairs(preset.values) do
        local name, value = row[1], row[2]
        if GetC(name) == nil then
            skipped = skipped + 1
        elseif SetC(name, value) then
            set = set + 1
        else
            skipped = skipped + 1
        end
    end
    ns.db.active = key
    ns.Print(string.format(L("%s: изменено %d, пропущено %d (нет в этой версии игры)."), preset.title, set, skipped))
    ns.Print(L("Если картинка выглядит странно, нажми «Вернуть мои настройки». Часть настроек полностью вступает в силу после перезахода."))
    return true
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:SetScript("OnEvent", function(_, _, name)
    if name ~= ADDON then return end
    GelbergFPSDB = GelbergFPSDB or {}
    ns.db = GelbergFPSDB
    ns.db.results = ns.db.results or {}
    ns.db.minimap = ns.db.minimap or {}
    if ns.InitMinimap then ns.InitMinimap() end
end)

SLASH_GELBERGFPS1 = "/gfps"
SlashCmdList["GELBERGFPS"] = function(msg)
    msg = (msg or ""):lower()
    if msg == "dump" and ns.Dump then ns.Dump() return end
    if msg == "analyze" and ns.Analysis then ns.Analysis.Open() return end
    if msg == "minimap" and ns.SetMinimapShown then ns.SetMinimapShown(not (ns.db.minimap and not ns.db.minimap.hide)) return end
    if ns.UI then ns.UI.Toggle() end
end

function GelbergFPS_OnCompartmentClick() if ns.UI then ns.UI.Toggle() end end
