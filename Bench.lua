-- GelbergFPS: замер FPS и тест «процессор или видеокарта».
local ADDON, ns = ...
local L = ns.L
local B = {}
ns.Bench = B

local running

-- Замер на seconds секунд: средний, нижние 5% и минимум
function B.Measure(seconds, onDone, onTick)
    if running then return end
    running = true
    local samples, t0 = {}, GetTime()
    local ticker
    ticker = C_Timer.NewTicker(0.25, function()
        samples[#samples + 1] = GetFramerate() or 0
        local left = seconds - (GetTime() - t0)
        if onTick then onTick(math.max(0, left)) end
        if left <= 0 then
            ticker:Cancel()
            running = false
            table.sort(samples)
            local sum = 0
            for _, v in ipairs(samples) do sum = sum + v end
            local n = #samples
            local low = samples[math.max(1, math.floor(n * 0.05))] or 0
            onDone({ avg = sum / math.max(1, n), low = low, min = samples[1] or 0 })
        end
    end)
end

function B.Running() return running end

-- Упор в процессор или видеокарту: режем разрешение рендера вдвое и смотрим, вырос ли FPS
function B.CpuGpu(onStatus, onResult)
    if running then return end
    if InCombatLockdown() then ns.Print(L("В бою тест не запустить.")) return end
    local old = ns.GetC("RenderScale") or "1"
    onStatus(L("Замер 1/2: обычное разрешение (10 сек). Стой на месте."))
    B.Measure(10, function(a)
        ns.SetC("RenderScale", 0.5)
        onStatus(L("Замер 2/2: разрешение ×0.5 (10 сек)."))
        C_Timer.After(2, function()
            B.Measure(10, function(b)
                ns.SetC("RenderScale", old)
                local gain = b.avg / math.max(1, a.avg)
                local verdict
                if gain >= 1.25 then
                    verdict = L("Упор в ВИДЕОКАРТУ: ниже разрешение и тяжёлые эффекты дадут прирост.")
                elseif gain >= 1.08 then
                    verdict = L("Нагрузка смешанная: помогут и снижение эффектов, и дальность прорисовки.")
                else
                    verdict = L("Упор в ПРОЦЕССОР: графика почти не влияет, снижай дальность прорисовки, плотность частиц и число отображаемых игроков.")
                end
                onResult(a, b, verdict)
            end, function(left) onStatus(string.format(L("Замер 2/2: ещё %d сек"), math.ceil(left))) end)
        end)
    end, function(left) onStatus(string.format(L("Замер 1/2: ещё %d сек. Стой на месте."), math.ceil(left))) end)
end
