-- GelbergFPS: пресеты. Настройки, которых нет в этой версии игры, пропускаются сами.
local ADDON, ns = ...
local L = ns.L

-- {имя настройки, значение}. Для рейдов у игры отдельные копии с префиксом raidGraphics.
local function Both(list)
    local out = {}
    for _, r in ipairs(list) do
        out[#out + 1] = { "graphics" .. r[1], r[2] }
        out[#out + 1] = { "raidGraphics" .. r[1], r[3] or r[2] }
    end
    return out
end

local function Join(a, b)
    for _, r in ipairs(b) do a[#a + 1] = r end
    return a
end

-- Макс FPS: всё тяжёлое на минимум, текстуры оставляем средними (видеопамяти хватает)
local maxfps = Both({
    { "ShadowQuality", 0 },
    { "LiquidDetail", 0 },
    { "ParticleDensity", 1 },
    { "SSAO", 0 },
    { "DepthEffects", 0 },
    { "ComputeEffects", 0 },
    { "OutlineMode", 1 },
    { "SpellDensity", 1 },
    { "ProjectedTextures", 0 },
    { "ViewDistance", 3 },
    { "EnvironmentDetail", 1 },
    { "GroundClutter", 1 },
})
Join(maxfps, {
    { "RenderScale", 1 },
    { "vsync", 0 },
    { "MSAAQuality", 0 },
})

-- Баланс: красиво, но без самых дорогих эффектов; в рейде чуть легче, чем в открытом мире
local balance = Both({
    { "ShadowQuality", 3, 2 },
    { "LiquidDetail", 2, 1 },
    { "ParticleDensity", 3, 2 },
    { "SSAO", 1, 0 },
    { "DepthEffects", 1, 0 },
    { "ComputeEffects", 1, 0 },
    { "OutlineMode", 2 },
    { "SpellDensity", 3, 2 },
    { "ProjectedTextures", 1 },
    { "ViewDistance", 6, 5 },
    { "EnvironmentDetail", 5, 4 },
    { "GroundClutter", 5, 3 },
})
Join(balance, {
    { "RenderScale", 1 },
    { "vsync", 0 },
})

ns.Presets = {
    maxfps = { title = L("Макс FPS"), values = maxfps },
    balance = { title = L("Баланс"), values = balance },
}

-- Все настройки, которые мы можем тронуть (для резервной копии)
ns.AllCVars = {}
do
    local seen = {}
    for _, p in pairs(ns.Presets) do
        for _, r in ipairs(p.values) do
            if not seen[r[1]] then seen[r[1]] = true ns.AllCVars[#ns.AllCVars + 1] = r[1] end
        end
    end
    table.sort(ns.AllCVars)
end

-- /gfps dump: какие настройки есть в этой версии игры и какие у них значения
function ns.Dump()
    local have, miss = {}, {}
    for _, n in ipairs(ns.AllCVars) do
        local v = ns.GetC(n)
        if v == nil then miss[#miss + 1] = n else have[#have + 1] = n .. "=" .. tostring(v) end
    end
    ns.Print(L("Есть: ") .. table.concat(have, ", "))
    if #miss > 0 then ns.Print(L("Нет в игре: ") .. table.concat(miss, ", ")) end
    local g = ns.GpuNames()
    ns.Print(L("Видеокарта: ") .. (#g > 0 and table.concat(g, " | ") or L("игра не отдала")))
end
