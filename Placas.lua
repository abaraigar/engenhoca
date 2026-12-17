-- Engenhoca - Placas da Engenhoca (placas próprias dos monstros)
-- Opção da aba Quadros > Placas: "Placas: do jogo / da Engenhoca".
-- Da Engenhoca: a placa do jogo some e a nossa aparece no lugar, só com o
-- básico: vida (cor pela reação; cor da classe em jogador), nome com
-- nível, % de vida, barra de lançamento com o nome da magia, marca de
-- raide, borda dourada no seu alvo, buffs do monstro em cima e os seus
-- debuffs embaixo (lado, tempo e tamanho são as opções da aba).
--
-- Forever: vida, cast e auras chegam "secretos" (o addon não pode comparar
-- nem fazer conta). Por isso:
--   * vida e % vão direto para a barra e para o texto (o jogo desenha);
--   * o cast secreto anda sozinho (SetTimerDuration com a duração do jogo);
--   * as auras são desenhadas pelo quadro do próprio jogo (AuraContainer),
--     que só pode ser criado fora de combate: guardamos um estoque.
-- Mesmo jeito das placas do TioUI (código nosso), aparado ao básico.
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local P = {}
NS.Placas = P

-- (as opções moram junto com as do Quadros)
NS.DEFAULTS.frames.npKind = "game"  -- "game" = placas do jogo | "tio" = placas da Engenhoca
NS.DEFAULTS.frames.npWidth = 140
NS.DEFAULTS.frames.npHeight = 12
NS.DEFAULTS.frames.npBuffs = "important" -- "important" = como o jogo (sem montaria e afins) | "all"
NS.DEFAULTS.frames.npHpText = "pct"      -- "pct" | "value" | "both" | "none"
NS.DEFAULTS.frames.npIconScale = 1      -- tamanho da marca de raide e do ícone de missão
NS.DEFAULTS.frames.npHpPos = "right"     -- "right" (dentro) | "center" (meio) | "above" (em cima, ao lado do nome)

local function F() return NS.db.frames end
local function On()
	return NS.db ~= nil and F().npSplit == true and F().npKind == "tio"
end
P.On = On

local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
-- "tem valor?" sem testar o valor (testar um secreto dá erro)
local function Present(v)
	if IsSecret(v) then return true end
	return v ~= nil and v ~= false
end
local function T(v) return type(v) == "table" and v or nil end
local function Locked() return InCombatLockdown and InCombatLockdown() or false end

local BAR_TEX = "Interface\\TargetingFrame\\UI-StatusBar"
local SPARK_TEX = "Interface\\CastingBar\\UI-CastingBar-Spark"
local RAID_ICONS = "Interface\\TargetingFrame\\UI-RaidTargetingIcons"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local GOLD = { 1, 0.82, 0.15 }
local AURA_PX = 20          -- tamanho do ícone (o "Tamanho dos ícones" da aba vira escala)
local MAX_BUFFS, MAX_DEBUFFS = 4, 6
local NAME_Y = 4            -- nome acima da barra
local CAST_GAP = 3          -- barra de lançamento embaixo da vida
local AURA_GAP = 3          -- auras: acima do nome / abaixo da barra de lançamento
local NAMEPLATE_ONLY = "INCLUDE_NAME_PLATE_ONLY"

local HAS_CAST_DURATION = UnitCastingDuration and UnitChannelDuration and true or false
local TIMER_INTERP = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
local TIMER_ELAPSED = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.ElapsedTime
local TIMER_REMAINING = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
local ColorFromBool = C_CurveUtil and C_CurveUtil.EvaluateColorValueFromBoolean

local active = {}   -- placa do jogo -> nossa placa
local layoutVersion = 0

local function AuraScale()
	local v = C_CVar and C_CVar.GetCVar and tonumber(C_CVar.GetCVar("nameplateAuraScale"))
	return math.max(0.5, math.min(2.5, v or 1))
end

local function Edges(list, on, color)
	for _, t in ipairs(list) do
		if color then t:SetVertexColor(color[1], color[2], color[3], color[4] or 1) end
		t:SetShown(on)
	end
end

------------------------------------------------------------------------
-- Cores e textos
------------------------------------------------------------------------
local function Safe(fn, ...)
	if not fn then return nil end
	local ok, v = pcall(fn, ...)
	if ok and not IsSecret(v) then return v end
	return nil
end

-- vermelho inimigo, amarelo neutro, verde amigo; jogador = cor da classe
local function BarColor(unit)
	if Safe(UnitIsPlayer, unit) then
		local okC, _, class = pcall(UnitClass, unit)
		local cc = okC and not IsSecret(class) and class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
		if cc then return cc.r, cc.g, cc.b end
	end
	if Safe(UnitIsTapDenied, unit) then return 0.55, 0.55, 0.55 end
	local attack = Safe(UnitCanAttack, "player", unit)
	if attack == false then return 0.20, 0.80, 0.25 end
	local reaction = Safe(UnitReaction, unit, "player")
	if reaction == 4 then return 0.95, 0.80, 0.15 end
	if attack == nil and reaction and reaction >= 5 then return 0.20, 0.80, 0.25 end
	return 0.85, 0.12, 0.10
end
P.BarColor = BarColor

local function Hex(r, g, b)
	return string.format("|cff%02x%02x%02x", math.floor(r * 255), math.floor(g * 255), math.floor(b * 255))
end

-- "44" (cor da dificuldade), "44+" elite, "44R" raro, "??" chefe
local function LevelText(unit)
	local level = Safe(UnitLevel, unit)
	if not level then return "" end
	local class = Safe(UnitClassification, unit)
	local txt, r, g, b = "??", 1, 0.15, 0.15
	if level > 0 then
		txt, r, g, b = tostring(level), 1, 1, 1
		local c = (GetCreatureDifficultyColor and GetCreatureDifficultyColor(level))
			or (GetQuestDifficultyColor and GetQuestDifficultyColor(level))
		if c then r, g, b = c.r, c.g, c.b end
	end
	if class == "elite" or class == "worldboss" then
		txt = txt .. "+"
	elseif class == "rareelite" then
		txt = txt .. "R+"
	elseif class == "rare" then
		txt = txt .. "R"
	end
	return Hex(r, g, b) .. txt .. "|r"
end

------------------------------------------------------------------------
-- Quadros de aura do jogo (estoque criado fora de combate)
------------------------------------------------------------------------
local pool = { buff = {}, debuff = {} }
local poolNext = { buff = 1, debuff = 1 }
local POOL_SIZE, POOL_RESERVE = 24, 6
local timeTexts = {} -- textos de tempo dos ícones (para o "Tempo: mostrar/esconder")
local timePending = false
local applyPending = false -- placa do jogo protegida: troca fica para depois do combate

local function HasContainers()
	return _G.CustomAuraContainerGroupDefaultOptions ~= nil
end

-- tempo: "45", "3m", "1h" (o jogo faz a conta, mesmo com valor secreto)
local formatter
local function DurationFormatter()
	if formatter ~= nil then return formatter or nil end
	formatter = false
	local ok, f = pcall(function()
		local fm = C_StringUtil.CreateNumericRuleFormatter()
		local up = Enum.NumericRuleFormatRounding.Up
		fm:SetBreakpoints({
			{ threshold = 0, step = 1, rounding = up, format = "%d" },
			{ threshold = 90, format = "%dm", components = { { div = 60, step = 1, rounding = up } } },
			{ threshold = 5400, format = "%dh", components = { { div = 3600, step = 1, rounding = up } } },
		})
		return fm
	end)
	if ok and f then formatter = f end
	return formatter or nil
end

-- O botão nasce com tamanho zero: o tamanho vai AQUI (depois o jogo pode
-- não deixar mexer nele enquanto as auras estão secretas).
local function InitAuraButton(ab)
	pcall(function()
		if PixelUtil and PixelUtil.SetSize then PixelUtil.SetSize(ab, AURA_PX, AURA_PX) else ab:SetSize(AURA_PX, AURA_PX) end
		pcall(ab.SetTooltipAnchorPoint, ab, "ANCHOR_RIGHT")
		pcall(ab.SetMouseMotionEnabled, ab, true)
		local edge = ab:CreateTexture(nil, "BACKGROUND")
		edge:SetPoint("TOPLEFT", -1, 1)
		edge:SetPoint("BOTTOMRIGHT", 1, -1)
		edge:SetColorTexture(0, 0, 0, 1)
		local icon = ab:CreateTexture(nil, "ARTWORK")
		icon:SetAllPoints()
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		ab:SetIcon(icon)
		local over = CreateFrame("Frame", nil, ab)
		over:SetAllPoints()
		over:SetFrameLevel(ab:GetFrameLevel() + 3)
		local count = over:CreateFontString(nil, "OVERLAY")
		count:SetFont(FONT, 9, "OUTLINE")
		count:SetPoint("BOTTOMRIGHT", 2, -1)
		ab:SetApplicationCount(count)
		local time = over:CreateFontString(nil, "OVERLAY")
		time:SetFont(FONT, 10, "OUTLINE")
		time:SetPoint("CENTER", 0, 0)
		if ab.SetDurationText then
			if not pcall(ab.SetDurationText, ab, time, { textFormatter = DurationFormatter() }) then
				pcall(ab.SetDurationText, ab, time)
			end
		end
		time:SetShown(NS.db == nil or F().npTime ~= false)
		timeTexts[#timeTexts + 1] = time
	end)
end

local function NewContainer(kind)
	local c = CreateFrame("AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
	local opts = { initializeFrame = InitAuraButton }
	if _G.AuraContainerSortMethod then opts.sortMethod = _G.AuraContainerSortMethod.Expiration end
	c:AddAuraGroup("main", kind == "buff" and "HELPFUL" or "HARMFUL", opts)
	local n = kind == "buff" and MAX_BUFFS or MAX_DEBUFFS
	pcall(c.SetAuraGroupMaxFrameCount, c, "main", n)
	pcall(c.SetAuraGroupLayout, c, "main", { elementWidth = AURA_PX, elementHeight = AURA_PX, elementSpacing = 3, lineSpacing = 3 })
	if kind == "buff" then
		-- 2º grupo: os dissipáveis que não são "importantes" (a regra da placa
		-- do jogo é importante OU dissipável; assim nada aparece repetido)
		if pcall(c.AddAuraGroup, c, "extra", "HELPFUL", opts) then
			c.hasExtra = true
			pcall(c.SetAuraGroupMaxFrameCount, c, "extra", n)
			pcall(c.SetAuraGroupLayout, c, "extra", { elementWidth = AURA_PX, elementHeight = AURA_PX, elementSpacing = 3, lineSpacing = 3 })
		end
	end
	pcall(c.SetFlowLayoutMaximumLineSize, c, n * (AURA_PX + 3))
	if c.SetEditModePreviewEnabled then pcall(c.SetEditModePreviewEnabled, c, false) end
	pcall(c.EnableMouse, c, false) -- (só os ícones pegam o mouse, para a dica)
	c:SetEnabled(false)
	return c
end

-- estoque: cada placa fica com os seus para sempre; cresce mantendo sobra
function P.FillPool()
	-- (placas da Engenhoca desligadas: não monta nada; ligar chama de novo)
	if Locked() or not HasContainers() or not On() then return end
	for kind, list in pairs(pool) do
		local want = math.max(POOL_SIZE, poolNext[kind] - 1 + POOL_RESERVE)
		while #list < want do
			local ok, c = pcall(NewContainer, kind)
			if not ok or not c then return end
			list[#list + 1] = c
		end
	end
end

local function Take(kind)
	local i = poolNext[kind]
	if not pool[kind][i] then P.FillPool() end
	local c = pool[kind][i]
	if c then poolNext[kind] = i + 1 end
	return c
end

-- liga o quadro para a unidade (desliga/troca/liga: "nameplate3" é o mesmo
-- nome para monstros diferentes)
local function SetContainer(c, on, filter, unit, extra)
	if not c then return end
	pcall(c.SetEnabled, c, false)
	if on then
		pcall(c.SetAuraGroupFilterString, c, "main", filter)
		if c.hasExtra then
			if extra then pcall(c.SetAuraGroupFilterString, c, "extra", extra) end
			pcall(c.SetAuraGroupEnabled, c, "extra", extra ~= nil)
		end
		pcall(c.SetUnit, c, unit)
		pcall(c.SetEnabled, c, true)
	end
end

-- lado: esquerda / meio / direita; buffs crescem para cima, debuffs para baixo
local function PlaceAuras(root)
	local align = F().npAlign or "right"
	local flow = AnchorUtil and AnchorUtil.FlowDirection
	local function Place(c, top)
		if not c then return end
		pcall(function()
			c:ClearAllPoints()
			local v = top and "BOTTOM" or "TOP"
			local h = align == "center" and "" or (align == "left" and "LEFT" or "RIGHT")
			local rel = top and root.name or root.cast
			local relV = top and "TOP" or "BOTTOM"
			c:SetPoint(v .. h, rel, relV .. h, 0, top and AURA_GAP or -AURA_GAP)
			c:SetFlowLayoutAnchorPoint(align == "center" and (v .. "LEFT") or (v .. h))
			if flow then
				c:SetFlowLayoutGrowthDirection(align == "right" and flow.Left or flow.Right, top and flow.Up or flow.Down)
			end
			c:SetScale(AuraScale())
		end)
	end
	Place(root.buffC, true)
	Place(root.debuffC, false)
end

------------------------------------------------------------------------
-- A placa
------------------------------------------------------------------------
local function CastOnUpdate(self, elapsed)
	if self.secretMode then
		-- a barra anda sozinha; aqui só confere se o evento de fim se perdeu
		self.checkIn = (self.checkIn or 0) - (elapsed or 0)
		if self.checkIn <= 0 then
			self.checkIn = 0.25
			local unit = self:GetParent().unit
			local ok1, n1 = pcall(UnitCastingInfo, unit)
			local ok2, n2 = pcall(UnitChannelInfo, unit)
			if not ((ok1 and Present(n1)) or (ok2 and Present(n2))) then
				self.secretMode = false
				self:Hide()
			end
		end
		return
	end
	if not self.casting then return end
	local now = GetTime()
	if now >= self.endTime then
		self.casting = false
		self:Hide()
		return
	end
	self:SetValue(self.isChannel and (self.endTime - now) or (now - self.startTime))
end

local function NewRoot(plate)
	local root = CreateFrame("Frame", nil, plate)
	root:SetPoint("CENTER", plate, "CENTER", 0, 0)

	local hp = CreateFrame("StatusBar", nil, root)
	hp:SetAllPoints(root)
	hp:SetStatusBarTexture(BAR_TEX)
	hp:SetMinMaxValues(0, 1)
	hp:SetValue(1)
	hp.bg = hp:CreateTexture(nil, "BACKGROUND")
	hp.bg:SetAllPoints()
	hp.bg:SetTexture(BAR_TEX)
	hp.edge = UI.Border(hp, { 0, 0, 0, 1 }, 1, "BACKGROUND", -1)
	hp.target = UI.Border(hp, GOLD, 2, "BACKGROUND", -2)
	hp.target2 = UI.Border(hp, GOLD, 3, "BACKGROUND", -3)
	Edges(hp.target, false)
	Edges(hp.target2, false)
	root.hp = hp

	root.hpText = hp:CreateFontString(nil, "OVERLAY")
	root.hpText:SetPoint("RIGHT", hp, "RIGHT", -3, 0)
	root.hpText:SetJustifyH("RIGHT")

	root.name = root:CreateFontString(nil, "OVERLAY")
	root.name:SetFont(FONT, 11, "OUTLINE")
	root.name:SetPoint("BOTTOMLEFT", hp, "TOPLEFT", 0, NAME_Y)
	root.name:SetPoint("BOTTOMRIGHT", hp, "TOPRIGHT", 0, NAME_Y)
	root.name:SetJustifyH("LEFT")
	root.name:SetWordWrap(false)

	root.raid = root:CreateTexture(nil, "OVERLAY")
	root.raid:SetSize(20, 20)
	root.raid:SetPoint("RIGHT", hp, "LEFT", -6, 0)
	root.raid:SetTexture(RAID_ICONS)
	root.raid:Hide()

	-- barra de lançamento (o lugar fica reservado mesmo escondida: as
	-- auras de baixo não pulam quando o monstro começa a lançar)
	local cast = CreateFrame("StatusBar", nil, root)
	cast:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", 0, -CAST_GAP)
	cast:SetStatusBarTexture(BAR_TEX)
	cast:SetMinMaxValues(0, 1)
	cast.bg = UI.Tex(cast, "BACKGROUND", { 0.05, 0.05, 0.06, 0.92 })
	cast.bg:SetAllPoints()
	UI.Border(cast, { 0, 0, 0, 1 }, 1, "BACKGROUND", -1)
	cast.spark = cast:CreateTexture(nil, "OVERLAY")
	cast.spark:SetTexture(SPARK_TEX)
	cast.spark:SetBlendMode("ADD")
	cast.spark:SetPoint("CENTER", cast:GetStatusBarTexture(), "RIGHT", 0, 0)
	cast.text = cast:CreateFontString(nil, "OVERLAY")
	cast.text:SetPoint("LEFT", cast, "LEFT", 3, 0)
	cast.text:SetPoint("RIGHT", cast, "RIGHT", -3, 0)
	cast.text:SetJustifyH("LEFT")
	cast.text:SetWordWrap(false)
	local ci = CreateFrame("Frame", nil, cast)
	ci:SetPoint("RIGHT", cast, "LEFT", -3, 0)
	UI.Tex(ci, "BACKGROUND", { 0, 0, 0, 1 }):SetAllPoints()
	cast.icon = ci:CreateTexture(nil, "ARTWORK")
	cast.icon:SetPoint("TOPLEFT", 1, -1)
	cast.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	cast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	cast.iconFrame = ci
	cast:Hide()
	cast:SetScript("OnUpdate", CastOnUpdate)
	root.cast = cast
	return root
end

-- tamanho da barra e de tudo que depende dele
-- a marca de raide vai para cima? (o ícone de missão está à esquerda da barra)
function P.RaidOnTop()
	local q = NS.db and NS.db.quests
	return q ~= nil and q.plateIcon ~= false and (q.iconPos or "left") ~= "above"
end

local function Layout(root)
	local w = math.max(60, math.min(260, tonumber(F().npWidth) or 140))
	local h = math.max(6, math.min(30, tonumber(F().npHeight) or 12))
	local castH = math.max(8, math.floor(h * 0.8 + 0.5))
	root:SetSize(w, h)
	-- marca de raide: à esquerda da barra; em cima (centralizada acima do
	-- nome) quando o ícone de missão usa o lado esquerdo
	local ik = math.max(0.6, math.min(2.5, tonumber(F().npIconScale) or 1))
	root.raid:SetSize(20 * ik, 20 * ik)
	root.raid:ClearAllPoints()
	if P.RaidOnTop() then
		root.raid:SetPoint("BOTTOM", root.hp, "TOP", 0, NAME_Y + 14)
	else
		root.raid:SetPoint("RIGHT", root.hp, "LEFT", -6, 0)
	end
	-- texto da vida: dentro à direita, no meio, ou em cima ao lado do nome
	local pos = F().npHpPos or "right"
	root.hpText:ClearAllPoints()
	root.name:ClearAllPoints()
	root.name:SetPoint("BOTTOMLEFT", root.hp, "TOPLEFT", 0, NAME_Y)
	if pos == "above" then
		root.hpText:SetFont(FONT, 10, "OUTLINE")
		root.hpText:SetPoint("BOTTOMRIGHT", root.hp, "TOPRIGHT", 0, NAME_Y)
		root.hpText:SetJustifyH("RIGHT")
		root.name:SetPoint("BOTTOMRIGHT", root.hpText, "BOTTOMLEFT", -4, 0)
	else
		root.hpText:SetFont(FONT, math.max(8, math.min(12, h - 2)), "OUTLINE")
		if pos == "center" then
			root.hpText:SetPoint("CENTER", root.hp, "CENTER", 0, 0)
			root.hpText:SetJustifyH("CENTER")
		else
			root.hpText:SetPoint("RIGHT", root.hp, "RIGHT", -3, 0)
			root.hpText:SetJustifyH("RIGHT")
		end
		root.name:SetPoint("BOTTOMRIGHT", root.hp, "TOPRIGHT", 0, NAME_Y)
	end
	root.cast:SetSize(w, castH)
	local cf = math.max(8, math.min(11, castH - 1))
	root.cast.text:SetFont(FONT, cf, "OUTLINE")
	root.cast.spark:SetSize(12, castH * 2.2)
	root.cast.iconFrame:SetSize(castH + 4, castH + 4)
	PlaceAuras(root)
	root.layoutVersion = layoutVersion
end

------------------------------------------------------------------------
-- Atualizações
------------------------------------------------------------------------
local function UpdateName(root, unit)
	local ok, name = pcall(UnitName, unit)
	if not (ok and Present(name)) then return end
	local lvl = LevelText(unit)
	-- juntar com um nome secreto pode; o resultado vai direto para o texto
	root.name:SetText((lvl ~= "" and (lvl .. " ") or "") .. name)
end

local HAS_PCT = UnitHealthPercent and CurveConstants and CurveConstants.ScaleTo100 and true or false

-- número curto: 2.724 -> "2,7 mil" do jeito do jogo (aceita valor secreto)
local function Short(v)
	if AbbreviateNumbers then return AbbreviateNumbers(v) end
	return tostring(v)
end

-- texto da vida conforme a opção (o resultado vai direto para o texto:
-- nada de testar valor secreto num "if")
local function HealthText(unit, cur, pctText)
	local mode = F().npHpText or "pct"
	if mode == "none" then return "" end
	if mode == "value" then return Short(cur) end
	if mode == "both" then return Short(cur) .. " · " .. pctText end
	return pctText
end
P.HealthText = HealthText

local function UpdateHealth(root, unit)
	local r, g, b = BarColor(unit)
	root.hp:SetStatusBarColor(r, g, b)
	root.hp.bg:SetVertexColor(r * 0.22, g * 0.22, b * 0.22, 0.92)
	local okH, cur = pcall(UnitHealth, unit)
	local okM, max = pcall(UnitHealthMax, unit)
	if not (okH and okM) then return end
	if IsSecret(cur) or IsSecret(max) then
		-- a barra e o texto aceitam o valor secreto e desenham certo
		pcall(root.hp.SetMinMaxValues, root.hp, 0, max)
		pcall(root.hp.SetValue, root.hp, cur)
		if HAS_PCT then
			local okP, txt = pcall(function()
				return HealthText(unit, cur, string.format("%.f%%", UnitHealthPercent(unit, true, CurveConstants.ScaleTo100)))
			end)
			if okP then root.hpText:SetText(txt) else root.hpText:SetText("") end
		else
			local okV, txt = pcall(function()
				local m = F().npHpText
				if m == "value" or m == "both" then return Short(cur) end
				return ""
			end)
			-- (nada de "ok and txt or": isso testaria o texto secreto)
			if okV then root.hpText:SetText(txt) else root.hpText:SetText("") end
		end
		return
	end
	if type(cur) == "number" and type(max) == "number" and max > 0 then
		root.hp:SetMinMaxValues(0, max)
		root.hp:SetValue(cur)
		root.hpText:SetText(HealthText(unit, cur, math.floor(cur / max * 100 + 0.5) .. "%"))
	else
		root.hp:SetMinMaxValues(0, 1)
		root.hp:SetValue(1)
		root.hpText:SetText("")
	end
end
P.UpdateHealth = UpdateHealth

local function UpdateTarget(root, unit)
	local ok, is = pcall(UnitIsUnit, unit, "target")
	local on = ok and not IsSecret(is) and is == true
	Edges(root.hp.target, on)
	Edges(root.hp.target2, on, { GOLD[1], GOLD[2], GOLD[3], 0.35 })
	root.name:SetTextColor(1, on and 0.95 or 1, on and 0.75 or 1)
end

-- No Forever a marcação pode vir secreta: SetSpriteSheetCell aceita e
-- escolhe o ícone na folha 4x4.
local function UpdateRaidIcon(root, unit)
	local tex = root.raid
	if not GetRaidTargetIndex then tex:Hide() return end
	local ok, idx = pcall(GetRaidTargetIndex, unit)
	if not ok or idx == nil then tex:Hide() return end
	tex:SetTexture(RAID_ICONS)
	if IsSecret(idx) then
		if tex.SetSpriteSheetCell and pcall(tex.SetSpriteSheetCell, tex, idx, 4, 4) then tex:Show() else tex:Hide() end
		return
	end
	if type(idx) ~= "number" or idx < 1 or idx > 8 then tex:Hide() return end
	local col, row = (idx - 1) % 4, math.floor((idx - 1) / 4)
	tex:SetTexCoord(col / 4, (col + 1) / 4, row / 4, (row + 1) / 4)
	tex:Show()
end

local function UpdateCast(root, unit, event)
	local cast = root.cast
	if event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_STOP"
		or event == "UNIT_SPELLCAST_CHANNEL_STOP" or event == "UNIT_SPELLCAST_FAILED" then
		cast.casting, cast.secretMode = false, false
		cast:Hide()
		return
	end
	local isChannel = false
	local ok, name, _, texture, startMS, endMS, _, _, ni = pcall(UnitCastingInfo, unit)
	if not (ok and Present(name)) then
		ok, name, _, texture, startMS, endMS, _, ni = pcall(UnitChannelInfo, unit)
		isChannel = true
		if not (ok and Present(name)) then
			cast.casting, cast.secretMode = false, false
			cast:Hide()
			return
		end
	end
	cast.casting = true
	cast.isChannel = isChannel
	pcall(cast.icon.SetTexture, cast.icon, texture)
	cast.text:SetText(name)
	if IsSecret(startMS) or IsSecret(endMS) then
		-- tempo secreto: o jogo entrega a duração e a barra anda sozinha
		if not (HAS_CAST_DURATION and cast.SetTimerDuration) then
			cast.casting = false
			cast:Hide()
			return
		end
		local okD, duration = pcall(isChannel and UnitChannelDuration or UnitCastingDuration, unit)
		if not okD then cast:Hide() return end
		cast.secretMode = true
		cast.checkIn = 0.25
		pcall(cast.SetTimerDuration, cast, duration, TIMER_INTERP, isChannel and TIMER_REMAINING or TIMER_ELAPSED)
	else
		cast.secretMode = false
		cast.startTime = (tonumber(startMS) or 0) / 1000
		cast.endTime = (tonumber(endMS) or 0) / 1000
		cast:SetMinMaxValues(0, math.max(0.1, cast.endTime - cast.startTime))
	end
	-- laranja = dá para interromper, cinza = não dá
	if IsSecret(ni) then
		if ColorFromBool then
			pcall(function()
				cast:SetStatusBarColor(ColorFromBool(ni, 0.55, 1.00), ColorFromBool(ni, 0.55, 0.62), ColorFromBool(ni, 0.58, 0.12))
			end)
		else
			cast:SetStatusBarColor(1.00, 0.62, 0.12)
		end
	elseif ni == true then
		cast:SetStatusBarColor(0.55, 0.55, 0.58)
	else
		cast:SetStatusBarColor(1.00, 0.62, 0.12)
	end
	cast:Show()
	CastOnUpdate(cast, 0)
end
P.UpdateCast = UpdateCast

-- buffs do monstro (só de quem dá para atacar) e os SEUS debuffs nele
local function UpdateAuras(root, unit)
	local attack = Safe(UnitCanAttack, "player", unit)
	local on = attack ~= false
	local important = F().npBuffs ~= "all"
	local conf = unit .. "|" .. tostring(on) .. "|" .. tostring(important)
	if root.auraConf == conf then return end
	root.auraConf = conf
	if important then
		-- igual à placa do jogo: só "importantes" ou dissipáveis (montaria e
		-- afins ficam de fora)
		SetContainer(root.buffC, on, "HELPFUL|IMPORTANT|" .. NAMEPLATE_ONLY, unit,
			"HELPFUL|DISPELLABLE|!IMPORTANT|" .. NAMEPLATE_ONLY)
	else
		SetContainer(root.buffC, on, "HELPFUL|" .. NAMEPLATE_ONLY, unit)
	end
	SetContainer(root.debuffC, on, "HARMFUL|PLAYER|" .. NAMEPLATE_ONLY, unit)
end

------------------------------------------------------------------------
-- Placa do jogo: some e volta
-- Só deixar transparente não basta: o jogo volta a mostrá-la sozinho (troca
-- de alvo, reciclagem). Escondemos e ficamos de olho (OnShow/Show). Quadro
-- protegido não pode ser escondido pelo addon: é tirado do lugar.
------------------------------------------------------------------------
local origParent = setmetatable({}, { __mode = "k" })
local watched = setmetatable({}, { __mode = "k" })
local hiddenBy = setmetatable({}, { __mode = "k" }) -- placas que nós escondemos

local function HideGame(uf)
	local prot = uf.IsProtected and uf:IsProtected()
	if prot then
		if Locked() then applyPending = true return end
		if not origParent[uf] then origParent[uf] = uf:GetParent() end
		uf:ClearAllPoints()
		uf:SetParent(nil)
	else
		uf:Hide()
	end
end

local function ShowGame(uf)
	local parent = origParent[uf]
	if parent then
		if Locked() then applyPending = true return end
		uf:SetParent(parent)
		uf:SetAllPoints(parent)
		origParent[uf] = nil
	end
	if not uf:IsShown() then uf:Show() end
	uf:SetAlpha(1)
end

local function Reassert(uf)
	if hiddenBy[uf] and On() then HideGame(uf) end
end

local function SetGameHidden(plate, hidden)
	local uf = T(plate.UnitFrame)
	if not uf or (uf.IsForbidden and uf:IsForbidden()) then return end
	if not watched[uf] then
		watched[uf] = true
		pcall(uf.HookScript, uf, "OnShow", Reassert)
		hooksecurefunc(uf, "Show", Reassert)
	end
	local was = hiddenBy[uf]
	hiddenBy[uf] = hidden or nil
	if hidden then
		HideGame(uf)
	elseif was then
		ShowGame(uf) -- só devolve o que nós mesmos escondemos
	end
end

-- você mesmo, objetos e placas só de "widget" ficam com a placa do jogo
local function Ignored(unit)
	if Safe(UnitIsUnit, "player", unit) then return true end
	if Safe(UnitNameplateShowsWidgetsOnly, unit) then return true end
	if Safe(UnitIsGameObject, unit) then return true end
	return false
end

local byUnit = {}
local function SafeUnit(u)
	return type(u) == "string" and not IsSecret(u) and u or nil
end

local function Release(plate)
	local root = rawget(plate, "EngenhocaPlate")
	if root then
		local su = SafeUnit(root.unit)
		if su and byUnit[su] == root then byUnit[su] = nil end
		root.unit = nil
		root.auraConf = nil
		root.cast.casting, root.cast.secretMode = false, false
		root.cast:Hide()
		SetContainer(root.buffC, false)
		SetContainer(root.debuffC, false)
		root:Hide()
	end
	active[plate] = nil
end

local function PlateUnit(plate)
	local u = rawget(plate, "namePlateUnitToken")
	if type(u) == "string" then return u end
	local uf = T(plate.UnitFrame)
	return uf and (uf.displayedUnit or uf.unit) or nil
end

local function UpdatePlate(plate, unit)
	if plate.IsForbidden and plate:IsForbidden() then return end
	if not On() or not unit or Ignored(unit) then
		SetGameHidden(plate, false)
		Release(plate)
		return
	end
	SetGameHidden(plate, true)
	local root = rawget(plate, "EngenhocaPlate")
	if not root then
		root = NewRoot(plate)
		plate.EngenhocaPlate = root
	end
	-- quadros de aura: cada placa pega os seus uma vez (fora de combate)
	if not root.buffC then
		local c = Take("buff")
		if c then c:SetParent(root); root.buffC = c end
	end
	if not root.debuffC then
		local c = Take("debuff")
		if c then c:SetParent(root); root.debuffC = c end
	end
	if root.layoutVersion ~= layoutVersion then Layout(root) end
	if root.unit ~= unit then
		local prevU = SafeUnit(root.unit)
		if prevU and byUnit[prevU] == root then byUnit[prevU] = nil end
		root.auraConf = nil
	end
	root.unit = unit
	active[plate] = root
	local su = SafeUnit(unit)
	if su then byUnit[su] = root end
	root:Show()
	pcall(UpdateName, root, unit)
	pcall(UpdateHealth, root, unit)
	pcall(UpdateRaidIcon, root, unit)
	pcall(UpdateCast, root, unit)
	pcall(UpdateAuras, root, unit)
	pcall(UpdateTarget, root, unit)
end
P.UpdatePlate = UpdatePlate

local function Plates()
	if not (C_NamePlate and C_NamePlate.GetNamePlates) then return {} end
	local ok, list = pcall(C_NamePlate.GetNamePlates)
	return ok and type(list) == "table" and list or {}
end

-- refaz todas (mudou opção: tipo, tamanho, lado, tempo)
function P.Apply()
	if not NS.db then return end
	layoutVersion = layoutVersion + 1
	local on = On()
	if P.SyncUnitEvents then P.SyncUnitEvents(on) end
	if on then P.FillPool() end
	for _, plate in ipairs(Plates()) do
		if type(plate) == "table" then UpdatePlate(plate, PlateUnit(plate)) end
	end
	-- tempo nos ícones: só fora de combate (o jogo protege os ícones em luta)
	if Locked() then
		timePending = true
	else
		timePending = false
		local show = F().npTime ~= false
		for _, t in ipairs(timeTexts) do pcall(t.SetShown, t, show) end
	end
end

-- quantas placas nossas estão na tela (teste/diagnóstico)
function P.Count()
	local n = 0
	for _ in pairs(active) do n = n + 1 end
	return n
end

local function RootFor(unit)
	local su = SafeUnit(unit)
	local r = su and byUnit[su]
	if r then return r end
	if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return nil end
	local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
	return ok and type(plate) == "table" and active[plate] or nil
end

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
local CAST = {
	UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_STOP = true, UNIT_SPELLCAST_FAILED = true,
	UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_DELAYED = true,
	UNIT_SPELLCAST_CHANNEL_START = true, UNIT_SPELLCAST_CHANNEL_STOP = true,
	UNIT_SPELLCAST_CHANNEL_UPDATE = true, UNIT_SPELLCAST_INTERRUPTIBLE = true,
	UNIT_SPELLCAST_NOT_INTERRUPTIBLE = true,
}
local UNIT_EVS = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_NAME_UPDATE", "UNIT_LEVEL" }
local ev = CreateFrame("Frame")
for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED",
	"RAID_TARGET_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "CVAR_UPDATE" }) do
	pcall(ev.RegisterEvent, ev, e)
end
local unitEvOn = false
local function SyncUnitEvents(want)
	if want == unitEvOn then return end
	unitEvOn = want
	local fn = want and ev.RegisterEvent or ev.UnregisterEvent
	for _, e in ipairs(UNIT_EVS) do pcall(fn, ev, e) end
	for e in pairs(CAST) do pcall(fn, ev, e) end
end
P.SyncUnitEvents = SyncUnitEvents

ev:SetScript("OnEvent", function(_, event, unit)
	if not NS.db then return end
	if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
		local su = SafeUnit(unit)
		local root = su and byUnit[su]
		if root then pcall(UpdateHealth, root, unit) end
		return
	end
	if event == "UNIT_FACTION" or event == "UNIT_FLAGS" then
		local su = SafeUnit(unit)
		local root = su and byUnit[su]
		if root then
			pcall(UpdateHealth, root, unit)
			pcall(UpdateAuras, root, unit)
		end
		return
	end
	if event == "UNIT_NAME_UPDATE" or event == "UNIT_LEVEL" then
		local su = SafeUnit(unit)
		local root = su and byUnit[su]
		if root then pcall(UpdateName, root, unit) end
		return
	end
	if CAST[event] then
		local su = SafeUnit(unit)
		local root = su and byUnit[su]
		if root then pcall(UpdateCast, root, unit, event) end
		return
	end
	if event == "NAME_PLATE_UNIT_ADDED" then
		if not On() then return end
		if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
		local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
		if not (ok and type(plate) == "table") then return end
		UpdatePlate(plate, unit)
		-- o jogo pode montar a placa dele logo depois deste aviso: confere de novo
		if active[plate] and C_Timer and C_Timer.After then
			C_Timer.After(0, function()
				if active[plate] and On() then SetGameHidden(plate, true) end
			end)
		end
		return
	end
	if event == "NAME_PLATE_UNIT_REMOVED" then
		local su = SafeUnit(unit)
		local root = su and byUnit[su]
		if root then
			byUnit[su] = nil
			local plate = root:GetParent()
			if type(plate) == "table" then Release(plate) end
			return
		end
		local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
		if ok and type(plate) == "table" then Release(plate) end
		return
	end
	if event == "PLAYER_REGEN_ENABLED" then
		P.FillPool()
		if timePending or applyPending then
			applyPending = false
			P.Apply()
		end
		return
	end
	if event == "PLAYER_ENTERING_WORLD" then
		P.Apply()
		return
	end
	if event == "CVAR_UPDATE" then
		-- tamanho dos ícones (opção do jogo) mudou
		for _, root in pairs(active) do PlaceAuras(root) end
		return
	end
	if not On() then return end
	if event == "PLAYER_TARGET_CHANGED" then
		for _, root in pairs(active) do
			if root.unit then pcall(UpdateTarget, root, root.unit) end
		end
	elseif event == "RAID_TARGET_UPDATE" then
		for _, root in pairs(active) do
			if root.unit then pcall(UpdateRaidIcon, root, root.unit) end
		end
	end
end)

-- toda vez que o jogo monta a placa dele numa placa nossa, esconde de novo
local prevLogin = NS.OnLogin
NS.OnLogin = function()
	if prevLogin then prevLogin() end
	if NamePlateDriverFrame and NamePlateDriverFrame.AcquireUnitFrame then
		hooksecurefunc(NamePlateDriverFrame, "AcquireUnitFrame", function(_, plate)
			if type(plate) == "table" and active[plate] and On() then pcall(SetGameHidden, plate, true) end
		end)
	end
	P.FillPool()
	P.Apply()
end

------------------------------------------------------------------------
-- A aba "Nomes" saiu: se ela tinha ligado as placas dos amigos, devolve as
-- opções do jogo como estavam (uma vez, fora de combate) e apaga o que
-- ficou guardado.
------------------------------------------------------------------------
do
	local ev2 = CreateFrame("Frame")
	pcall(ev2.RegisterEvent, ev2, "PLAYER_ENTERING_WORLD")
	pcall(ev2.RegisterEvent, ev2, "PLAYER_REGEN_ENABLED")
	ev2:SetScript("OnEvent", function(self)
		if not NS.db then return end
		local n = T(F().names)
		if n and Locked() then return end
		if n then
			local function Put(k, v)
				if v == nil then return end
				if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, k, v) elseif SetCVar then pcall(SetCVar, k, v) end
			end
			Put("nameplateShowFriendlyNpcs", n.prevNpc)
			Put("nameplateShowFriendlyPlayers", n.prevPlayers)
			F().names = nil
		end
		self:UnregisterAllEvents()
	end)
end
