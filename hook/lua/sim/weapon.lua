-- Research Mode - композиция дальности и скорострельности с другими
-- модами и улучшениями.
--
-- ПРОБЛЕМА
--
-- Дальность и скорострельность - абсолютные величины без API "добавить
-- модификатор": каждый считает число от блюпринта оружия и записывает.
-- Кто записал последним, тот и выиграл, молча затерев другого. Другие
-- моды (например, Random Events) делают ровно это:
--
--     wep._reBaseRange = wepbp.MaxRadius
--     wep:ChangeMaxRadius(wep._reBaseRange * mult)
--
-- и событие стёрло бы наш бафф, а наше переприменение - событие.
--
-- РЕШЕНИЕ
--
-- Перекрыть оба сеттера. Запрошенное кем-либо значение запоминается как
-- внешнее, наш множитель накладывается сверху:
--
--     итог = что попросил кто-то другой  x  наш множитель
--
-- Это композиция в ЛЮБОМ порядке. Улучшения ACU проходят через эту же
-- дверь, так что апгрейд пушки командира складывается с баффом вместо
-- перезаписи.
--
-- Только явные параметры, без ...: хук-парсер FA не принимает varargs
-- в файле, дописанном к базовому, и роняет весь базовый файл.

local RSR_WeaponMethods = moho.weapon_methods

-- FAF перекрывает ChangeMaxRadius на Lua (записывает self.MaxRadius,
-- который читает GetMaxRadius), поэтому звать надо ЛУА-версию, а не
-- движковую. ChangeRateOfFire на Lua не перекрыт - берём движковый.
local RSR_ChangeMaxRadius = Weapon.ChangeMaxRadius
local RSR_ChangeRateOfFire = RSR_WeaponMethods.ChangeRateOfFire

function Weapon:ChangeMaxRadius(radius)
    if radius == nil then return end
    self.RSR_ExtRadius = radius
    local m = self.RSR_RangeMult or 1
    return RSR_ChangeMaxRadius(self, radius * m)
end

-- v74: static ABILITY multipliers (a separate layer over the buff
-- RSR_RoFMult): ab_doublevolley (all weapons) and ab_flak (AntiAir
-- weapons only). Asked from control.lua per call so a fresh research
-- reasserts on the next ChangeRateOfFire (every army reapply does).
local function RSR_AbRoF(self)
    local m = 1
    pcall(function()
        local M = rawget(_G, 'RSR_Control')
        if M == nil or M.AbRoFMult == nil then return end
        local u = self.unit
        if u == nil or u:IsDead() then return end
        local bp = self.Blueprint or self:GetBlueprint()
        m = M.AbRoFMult(u:GetArmy(), bp) or 1
    end)
    return m
end

function Weapon:ChangeRateOfFire(rof)
    if rof == nil then return end
    self.RSR_ExtRoF = rof
    local m = self.RSR_RoFMult or 1
    local final = rof * m * RSR_AbRoF(self)

    -- AdjRoFMod - бухгалтерия движка, из неё строится шкала перезарядки.
    -- Оба мода когда-то писали её из своего множителя, и кто записал
    -- последним, тот рассинхронизировал шкалу с фактической скоростью.
    -- Считаем из КОМБИНИРОВАННОЙ величины. Это не косметика: поле делит
    -- расход энергии, и забытое значение заставляет энергоружьё жрать
    -- не то до конца игры.
    pcall(function()
        local bp = self.Blueprint or self:GetBlueprint()
        local base = bp and bp.RateOfFire
        if base ~= nil and base > 0 and final > 0 then
            self.AdjRoFMod = base / final
            -- Запоминаем, что поставили мы: apply.lua по расхождению
            -- понимает, что кто-то написал поле напрямую мимо хука.
            self.RSR_AdjSet = self.AdjRoFMod
        end
    end)

    return RSR_ChangeRateOfFire(self, final)
end

-- =====================================================================
-- v42: PROJECTILE SPEED + LIFETIME (owner order 2026-10-02 evening).
--
-- "For HighArc the projectile speed is a CRITICAL parameter: widen the
-- range without the speed and the shell simply cannot reach the aim
-- point. And everything that is NOT HighArc must not be touched at
-- all." The v40/v41 scaling is therefore REPLACED wholesale:
--   - the old UseGravity branch (direct-fire plasma/lasers/torpedoes)
--     and the missile MaxSpeed/Acceleration branch are GONE;
--   - LIFETIME (PLIFE stat) applies to every projectile of a buffed
--     weapon: lifetime x mult + 2 s headroom;
--   - SPEED (PSPEED stat) applies ONLY to BallisticArc == HighArc
--     weapons and is a genuine re-solve, not a blind scale.
--
-- The engine has NO muzzle-velocity setter (checked against the moho
-- method dump: ChangeDamage/ChangeMaxRadius/ChangeRateOfFire/... only),
-- so it keeps aiming with the STOCK speed and a range-buffed high-arc
-- gun would fire shots that fall short. Post-launch we re-solve the
-- trajectory ourselves:
--   * gravity is MEASURED in game units from two consecutive velocity
--     samples (pure ballistic flight loses exactly g per tick, so
--     g = vy1 - vy2);
--   * the new total speed is v' = m * v0 (the buff itself);
--   * with v', g and the live target position the high-arc launch
--     angle follows from the standard ballistic equation - the shell
--     lands exactly ON the target at the buffed speed, at any range
--     the buffed MaxRadius allows (reach v'^2/g = m^2 * stock beats
--     the m * stock radius, so a solution always exists);
--   * if anything is off (no target, zero measured gravity, target
--     beyond even the buffed reach) the whole velocity vector is
--     scaled by m: the parabola keeps its shape and the shot still
--     flies m times faster and m^2 times farther.
-- All math runs in PER-TICK units (what GetVelocity reports); the
-- single x10 converts into the PER-SECOND units the vector form of
-- SetVelocity expects (v41 lesson).
--
-- WaitTicks is NEVER inside pcall: yielding across the C boundary is
-- an error in FA Lua.
-- =====================================================================

local RSR_CreateProjectileForWeapon = Weapon.CreateProjectileForWeapon

local function RSR_RetimeHighArc(proj, m, tgt)
    WaitTicks(1)
    local vx1, vy1, vz1
    pcall(function() vx1, vy1, vz1 = proj:GetVelocity() end)
    if vx1 == nil or (vx1 == 0 and vy1 == 0 and vz1 == 0) then return end
    WaitTicks(1)
    pcall(function()
        local vx2, vy2, vz2 = proj:GetVelocity()
        if vy2 == nil then return end
        local v0 = math.sqrt(vx1 * vx1 + vy1 * vy1 + vz1 * vz1)
        if v0 <= 0 then return end
        local g = vy1 - vy2        -- per-tick gravity, measured live
        local done = false
        if g > 0 and tgt ~= nil then
            local p1 = proj:GetPosition()
            local tx = tgt.x or tgt[1]
            local ty = tgt.y or tgt[2]
            local tz = tgt.z or tgt[3]
            local px = p1.x or p1[1]
            local py = p1.y or p1[2]
            local pz = p1.z or p1[3]
            local dx = tx - px
            local dz = tz - pz
            local d = math.sqrt(dx * dx + dz * dz)
            if d > 0.5 then
                local h = ty - py
                local v = m * v0
                local v2 = v * v
                -- high-arc branch of the ballistic solution
                local k = v2 * v2 - g * (g * d * d + 2 * h * v2)
                if k >= 0 then
                    local tan = (v2 + math.sqrt(k)) / (g * d)
                    local vh = v / math.sqrt(1 + tan * tan)
                    proj:SetVelocity(dx / d * vh * 10, vh * tan * 10,
                                     dz / d * vh * 10)
                    done = true
                end
            end
        end
        if not done then
            -- fallback: scale the whole vector - shape preserved,
            -- speed x m, reach x m^2
            proj:SetVelocity(vx1 * m * 10, vy1 * m * 10, vz1 * m * 10)
        end
    end)
end

function Weapon:CreateProjectileForWeapon(bone)
    local proj = RSR_CreateProjectileForWeapon(self, bone)
    if proj == nil then return proj end

    local speedM = self.RSR_SpeedMult or 1
    local lifeM = self.RSR_LifeMult or 1
    if speedM <= 1.01 and lifeM <= 1.01 then return proj end

    local wepBp = self.Blueprint or self:GetBlueprint()

    -- lifetime buff: every projectile of the weapon lives longer
    if lifeM > 1.01 then
        pcall(function()
            local pbp = proj:GetBlueprint()
            local phys = (pbp ~= nil and pbp.Physics) or {}
            local life = (wepBp ~= nil and wepBp.ProjectileLifetime) or nil
            if life == nil or life <= 0 then
                life = phys.Lifetime or phys.LifeTime or 0
            end
            if life ~= nil and life > 0 then
                proj:SetLifetime(life * lifeM + 2)
            end
        end)
    end

    -- speed buff: ONLY high-arc ballistic weapons (owner order)
    if speedM > 1.01 and wepBp ~= nil
       and wepBp.BallisticArc == 'RULEUBA_HighArc' then
        local tgt = nil
        pcall(function() tgt = self:GetCurrentTargetPos() end)
        ForkThread(RSR_RetimeHighArc, proj, speedM, tgt)
    end

    return proj
end
