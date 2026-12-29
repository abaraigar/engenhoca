-- Engenhoca - Medidor de dano: o medidor do PRÓPRIO jogo (C_DamageMeter)
-- desenhado no jeito da Engenhoca (trazido do TioUI). Em combate os números
-- chegam "secretos": vão direto para a barra e o texto (quem desenha é o
-- jogo), sem somar nem comparar; a % e os detalhes aparecem quando a luta
-- acaba. Opção "Do jogo" liga o medidor nativo no lugar deste.
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local MT = {}
NS.Medidor = MT
NS.DEFAULTS.meter = {
	kind = "tio",       -- "tio" (da Engenhoca) | "game" (do jogo) | "off"
	shown = true,       -- o X da janela esconde (volta pela página)
	when = "always",    -- "always" | "group" | "combat"
	mode = "dmg",
	session = "current", -- "current" | "overall" | número de uma luta
	numbers = "both",   -- "both" | "total" | "ps"
	w = 260, h = 196, barH = 18,
	look = "tio",       -- visual: "tio" (da Engenhoca, moderno) | "blizz" (moldura e barras do jogo)
	collapse = "manual", -- vira ícone: "manual" (botão –) | "auto" (fora de combate; abre na luta e com o mouse)
	iconSide = "auto",  -- canto do ícone: "auto" (o mais perto da borda) | "tl" | "tr" | "bl" | "br"
	linger = 15,        -- segundos que fica aberto depois da luta (Só em combate / Fora de combate)
	mini = false,       -- minimizado pelo botão –
	report = { to = "group", n = 5, metric = "dmg" }, -- reportar: para onde, quantos e o quê (no Histórico)
}
local function D() return NS.db.meter end

-- molduras do jogo (visual "Blizzard")
local BLIZZ_BACKDROP = {
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 },
}
local BLIZZ_ICON_BACKDROP = {
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
}
local BAR_TEX = { tio = NS.FLAT, blizz = "Interface\\TargetingFrame\\UI-StatusBar" }
MT.BAR_TEX = BAR_TEX
local BACKDROP_T = rawget(_G, "BackdropTemplateMixin") and "BackdropTemplate" or nil
local function SetBackdrop(f, bd, r, g, b, a)
	if not f.SetBackdrop then return end
	pcall(f.SetBackdrop, f, bd)
	if bd then
		pcall(f.SetBackdropColor, f, r or 0.05, g or 0.05, b or 0.05, a or 0.88)
		pcall(f.SetBackdropBorderColor, f, 1, 1, 1, 1)
	end
end
MT.SetBackdrop = SetBackdrop
MT.BLIZZ_BACKDROP = BLIZZ_BACKDROP

local HEAD_H = 22
-- depois da luta, fica aberto mais estes segundos (escolha da página)
local function Linger() return tonumber(NS.db and NS.db.meter and NS.db.meter.linger) or 15 end

local MODES = {
	{ key = "dmg", enum = "DamageDone", fb = 0, ps = true, icon = "Ability_DualWield" },
	{ key = "heal", enum = "HealingDone", fb = 2, ps = true, icon = "Spell_Holy_FlashHeal" },
	{ key = "absorb", enum = "Absorbs", fb = 4, ps = true, icon = "Spell_Holy_PowerWordShield" },
	{ key = "int", enum = "Interrupts", fb = 5, icon = "Ability_Kick" },
	{ key = "disp", enum = "Dispels", fb = 6, icon = "Spell_Holy_DispelMagic" },
	{ key = "taken", enum = "DamageTaken", fb = 7, ps = true, icon = "INV_Shield_06" },
	{ key = "deaths", enum = "Deaths", fb = 9, icon = "Ability_Rogue_FeignDeath" },
}
local BY_KEY = {}
for i, m in ipairs(MODES) do m.i = i; BY_KEY[m.key] = m end
MT.MODES = MODES
local function ModeName(m) return L["MT_M_" .. m.key] or m.key end

------------------------------------------------------------------------
-- Números (secretos em combate)
------------------------------------------------------------------------
local function Secret(v) return issecretvalue and issecretvalue(v) end
-- a barra desliza até o valor novo (o próprio jogo anima: vale com valor secreto e não custa nada)
local EASE = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
local function Plain(v, kind)
	if Secret(v) then return nil end
	if kind and type(v) ~= kind then return nil end
	return v
end
local InCombat = function() return NS.Historico and NS.Historico.InCombat and NS.Historico.InCombat() or false end

-- 9876, 12,3k, 1,25M
local function Compact(n)
	local a = math.abs(n)
	local s
	if a < 10000 then return tostring(math.floor(n + 0.5)) end
	if a < 1e6 then s = string.format(a < 1e5 and "%.1fk" or "%.0fk", n / 1e3)
	elseif a < 1e9 then s = string.format(a < 1e7 and "%.2fM" or (a < 1e8 and "%.1fM" or "%.0fM"), n / 1e6)
	else s = string.format("%.1fB", n / 1e9) end
	if L.DECIMAL == "," then s = s:gsub("%.", ",") end
	return s
end
MT.Compact = Compact
-- o jogo abrevia o número secreto (com as mesmas faixas)
local abbrev
local function AbbrevConfig()
	if abbrev ~= nil then return abbrev or nil end
	abbrev = false
	if not CreateAbbreviateConfig then return nil end
	local function B(at, ab, sig, frac)
		return { breakpoint = at, abbreviation = ab, significandDivisor = sig, fractionDivisor = frac, abbreviationIsGlobal = false }
	end
	local ok, cfg = pcall(CreateAbbreviateConfig, {
		B(1e9, "B", 1e7, 100), B(1e8, "M", 1e6, 1), B(1e7, "M", 1e5, 10), B(1e6, "M", 1e4, 100),
		B(1e5, "k", 1e3, 1), B(1e4, "k", 100, 10), B(1, "", 1, 1), B(0.000001, "", 1, 1),
	})
	if ok and cfg then abbrev = { config = cfg } end
	return abbrev or nil
end
-- texto do número (pode voltar secreto: só serve para SetText)
local function Fmt(v)
	if not Secret(v) then return type(v) == "number" and Compact(v) or "" end
	if AbbreviateNumbers then
		local cfg = AbbrevConfig()
		if cfg then
			local ok, s = pcall(AbbreviateNumbers, v, cfg)
			if ok then return s end
		end
		local ok, s = pcall(AbbreviateNumbers, v)
		if ok then return s end
	end
	return v
end

local function MType(m)
	local E = Enum and Enum.DamageMeterType
	return (E and E[m.enum]) or m.fb
end
local function SType(name, fb)
	local E = Enum and Enum.DamageMeterSessionType
	return (E and E[name]) or fb
end
local function HasSources(s) return type(s) == "table" and type(s.combatSources) == "table" and #s.combatSources > 0 end

-- as lutas anteriores (mais nova primeiro, até 10)
function MT.Past()
	local out = {}
	if not (C_DamageMeter and C_DamageMeter.GetAvailableCombatSessions) then return out end
	local ok, list = pcall(C_DamageMeter.GetAvailableCombatSessions)
	if not ok or type(list) ~= "table" then return out end
	for i = #list, 1, -1 do
		local s = list[i]
		local id = type(s) == "table" and Plain(s.sessionID, "number")
		if id then
			local nm = Plain(s.name, "string")
			out[#out + 1] = { id = id, name = (nm and nm ~= "") and nm or string.format(L.MT_FIGHT, id) }
			if #out >= 10 then break end
		end
	end
	return out
end

-- a luta escolhida e como pedir detalhes dela
local function ReadSession()
	if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromType) then return nil end
	local m = BY_KEY[D().mode] or MODES[1]
	local mt = MType(m)
	local sel = D().session
	if type(sel) == "number" then
		local ok, s = pcall(C_DamageMeter.GetCombatSessionFromID, sel, mt)
		if ok and type(s) == "table" then return s, { byID = true, value = sel } end
		D().session, sel = "current", "current" -- (a luta sumiu: medidor zerado)
	end
	if sel == "overall" then
		local t = SType("Overall", 0)
		local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, t, mt)
		return ok and s or nil, { value = t }
	end
	local t = SType("Current", 1)
	local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, t, mt)
	s = ok and s or nil
	-- fora de combate a "atual" pode vir vazia: mostra a última luta
	if not HasSources(s) and not InCombat() and NS.Historico then
		local id = NS.Historico.LatestID()
		if id then
			local ok2, s2 = pcall(C_DamageMeter.GetCombatSessionFromID, id, mt)
			if ok2 and HasSources(s2) then return s2, { byID = true, value = id } end
		end
	end
	return s, { value = t }
end
MT.ReadSession = ReadSession

-- o que o medidor mostra agora, para reportar
function MT.ReportRows()
	if InCombat() then return nil, L.RP_COMBAT end
	local m = BY_KEY[D().mode] or MODES[1]
	local s = ReadSession()
	local list = s and type(s.combatSources) == "table" and s.combatSources or {}
	local out = {}
	for _, src in ipairs(list) do
		local name, total = Plain(src.name, "string"), Plain(src.totalAmount, "number")
		if not (name and total) then return nil, L.RP_COMBAT end
		out[#out + 1] = { name = name, total = total, ps = m.ps and Plain(src.amountPerSecond, "number") or nil }
	end
	return ModeName(m) .. " · " .. (MT.SegText and MT.SegText() or ""), out
end

------------------------------------------------------------------------
-- Reportar no chat (o medidor e o Histórico usam o mesmo): uma janelinha
-- com Para (Grupo / Guilda / Alvo / Só pra mim), Quantos (3/5/10) e, quando
-- dá, O quê (Dano / Cura). provider(metric) -> título, linhas
-- { { name, total, ps } } já em ordem (ou nil, motivo).
------------------------------------------------------------------------
local RP = {}
NS.Report = RP
local function RConf()
	local d = D()
	if type(d.report) ~= "table" then d.report = { to = "group", n = 5, metric = "dmg" } end
	return d.report
end
local function NumTxt(n)
	n = tonumber(n) or 0
	if n >= 1000000 then return string.format("%.2fM", n / 1000000) end
	if n >= 10000 then return string.format("%.1fk", n / 1000) end
	return tostring(math.floor(n + 0.5))
end
-- as linhas do relatório (texto puro: vai para o chat)
function RP.Lines(title, list, n)
	local out = { "Engenhoca: " .. title }
	local sum = 0
	for _, r in ipairs(list) do sum = sum + (tonumber(r.total) or 0) end
	for i = 1, math.min(n or 5, #list) do
		local r = list[i]
		local pct = sum > 0 and math.floor((tonumber(r.total) or 0) / sum * 100 + 0.5) or 0
		local tail = r.ps and string.format("%s/s, %d%%", string.format("%.1f", r.ps), pct) or string.format("%d%%", pct)
		out[#out + 1] = string.format("%d. %s  %s  (%s)", i, tostring(r.name or "?"), NumTxt(r.total), tail)
	end
	return out
end
-- para onde vai: o grupo certo (raide, masmorra, grupo), guilda, alvo ou só você
function RP.Channel(to)
	if to == "me" then return "ME" end
	if to == "guild" then return (IsInGuild and IsInGuild()) and "GUILD" or nil, L.RP_NO_GUILD end
	if to == "target" then
		local ok, name = pcall(UnitName, "target")
		local isP = UnitIsPlayer and UnitIsPlayer("target")
		if ok and type(name) == "string" and isP then return "WHISPER", nil, (NS.FullName and NS.FullName("target")) or name end
		return nil, L.RP_NO_TARGET
	end
	if IsInRaid and IsInRaid() then return "RAID" end
	if IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
	if IsInGroup and IsInGroup() then return "PARTY" end
	return nil, L.RP_NO_GROUP
end
function RP.Send(lines, to)
	local chan, why, target = RP.Channel(to)
	if not chan then NS.Print(why or L.RP_NO_GROUP) return false end
	for _, line in ipairs(lines) do
		if chan == "ME" then
			DEFAULT_CHAT_FRAME:AddMessage("|cffdbad4c" .. line .. "|r")
		else
			pcall(SendChatMessage, line, chan, nil, target)
		end
	end
	return true
end

local pop
local function Pop()
	if pop then return pop end
	pop = CreateFrame("Frame", "EngenhocaReport", UIParent)
	-- acima de qualquer janela (o Histórico também é DIALOG: os botões dele passavam por cima)
	pop:SetFrameStrata("FULLSCREEN_DIALOG")
	pop:SetToplevel(true)
	-- largura: rótulo (70) + 4 botões de 56 com 8 entre eles + 14 de folga
	pop:SetSize(70 + 4 * 56 + 3 * 8 + 14, 154)
	pop:EnableMouse(true)
	pop:SetClampedToScreen(true)
	UI.Box(pop, C.gold, { 0.06, 0.05, 0.04, 0.97 })
	pop:Hide()
	tinsert(UISpecialFrames, "EngenhocaReport")
	pop.title = UI.Label(pop, L.RP_TITLE, "GameFontNormal", C.gold)
	pop.title:SetPoint("TOPLEFT", 12, -10)
	pop.title:SetPoint("RIGHT", pop, "RIGHT", -28, 0)
	pop.title:SetJustifyH("LEFT")
	pop.title:SetWordWrap(false)
	local close = UI.CloseButton(pop, 16)
	close:SetPoint("TOPRIGHT", -6, -6)
	close:SetScript("OnClick", function() pop:Hide() end)
	local function Row(y, label)
		local t = UI.Label(pop, label, "GameFontHighlightSmall", C.muted)
		t:SetPoint("TOPLEFT", 12, y - 6)
		return t
	end
	local function Repaint() for _, set in ipairs({ pop.to, pop.n, pop.what }) do for _, b in ipairs(set) do b.Update() end end end
	Row(-34, L.RP_TO)
	pop.to = UI.Chips(pop, 70, -34, 56, { { "group", L.RP_TO_GROUP }, { "guild", L.RP_TO_GUILD }, { "target", L.RP_TO_TARGET }, { "me", L.RP_TO_ME } },
		function() return RConf().to end, function(v) RConf().to = v; Repaint() end)
	Row(-64, L.RP_N)
	pop.n = UI.Chips(pop, 70, -64, 40, { { 3, "3" }, { 5, "5" }, { 10, "10" } },
		function() return RConf().n end, function(v) RConf().n = v; Repaint() end)
	pop.whatLabel = Row(-94, L.RP_WHAT)
	pop.what = UI.Chips(pop, 70, -94, 64, { { "dmg", L.RP_DMG }, { "heal", L.RP_HEAL } },
		function() return RConf().metric end, function(v) RConf().metric = v; Repaint() end)
	pop.send = UI.Button(pop, 120, 22, L.RP_SEND, "primary")
	pop.send:SetPoint("BOTTOMRIGHT", -10, 10)
	pop.send:SetScript("OnClick", function()
		local cf = RConf()
		local title, list = pop.provider(cf.metric)
		if not title then NS.Print(list or L.RP_EMPTY) return end
		if type(list) ~= "table" or #list == 0 then NS.Print(L.RP_EMPTY) return end
		if RP.Send(RP.Lines(title, list, cf.n), cf.to) then pop:Hide() end
	end)
	pop.Repaint = Repaint
	return pop
end
-- abre a janelinha presa a quem pediu; withMetric = mostra Dano/Cura
function RP.Open(anchor, provider, withMetric)
	local p = Pop()
	-- o mesmo botão de novo: fecha
	if p:IsShown() and p.anchor == anchor then
		p:Hide()
		return
	end
	p.anchor = anchor
	p.provider = provider
	p.whatLabel:SetShown(withMetric and true or false)
	for _, b in ipairs(p.what) do b:SetShown(withMetric and true or false) end
	p:SetHeight(withMetric and 154 or 124)
	p:ClearAllPoints()
	if anchor then p:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4) else p:SetPoint("CENTER") end
	p.Repaint()
	p:Show()
	if p.Raise then p:Raise() end
end

------------------------------------------------------------------------
-- A janela
------------------------------------------------------------------------
local win, rows = nil, {}
local lastCombat = 0

local function SegText()
	local s = D().session
	if s == "overall" then return L.MT_S_ALL end
	if type(s) == "number" then
		for _, p in ipairs(MT.Past()) do if p.id == s then return p.name end end
	end
	return L.MT_S_NOW
end

MT.SegText = SegText

-- próxima luta na lista: Atual > Total > as anteriores > Atual
local function NextSession(back)
	local order = { "current", "overall" }
	for _, p in ipairs(MT.Past()) do order[#order + 1] = p.id end
	local cur = D().session
	local idx = 1
	for i, v in ipairs(order) do if v == cur then idx = i break end end
	idx = back and (idx - 2) % #order + 1 or idx % #order + 1
	D().session = order[idx]
end

local function SpellName(id)
	if C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, id)
		if ok and type(info) == "table" then return info.name, info.iconID end
	end
	local fn = rawget(_G, "GetSpellInfo")
	if fn then
		local ok, n, _, icon = pcall(fn, id)
		if ok then return n, icon end
	end
end

-- dica da linha: as habilidades da pessoa (só fora de combate)
local function RowTip(self)
	local src, ref = self.src, self.ref
	if not src then return end
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	pcall(GameTooltip.SetText, GameTooltip, src.name or "?", 1, 0.82, 0.2)
	if InCombat() then
		GameTooltip:AddLine(L.MT_TIP_COMBAT, 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
		return
	end
	local m = BY_KEY[D().mode] or MODES[1]
	local guid = Plain(src.sourceGUID, "string")
	if not guid and Plain(src.isLocalPlayer, "boolean") and UnitGUID then guid = UnitGUID("player") end
	local fn = ref and (ref.byID and C_DamageMeter.GetCombatSessionSourceFromID or C_DamageMeter.GetCombatSessionSourceFromType)
	local d
	if fn and guid then
		local ok, r = pcall(fn, ref.value, MType(m), guid, Plain(src.sourceCreatureID, "number"))
		d = ok and type(r) == "table" and r or nil
	end
	local total = Plain(src.totalAmount, "number")
	if total then GameTooltip:AddDoubleLine(L.MT_TOTAL, Compact(total), 1, 1, 1, 1, 1, 1) end
	local list = {}
	for _, sp in ipairs(d and type(d.combatSpells) == "table" and d.combatSpells or {}) do
		local v = Plain(sp.totalAmount, "number")
		local id = Plain(sp.spellID, "number")
		if v and id then list[#list + 1] = { id = id, v = v } end
	end
	table.sort(list, function(a, b) return a.v > b.v end)
	for i = 1, math.min(8, #list) do
		local e = list[i]
		local nm, icon = SpellName(e.id)
		local pct = total and total > 0 and string.format("  |cff9a8f7a%d%%|r", math.floor(e.v / total * 100 + 0.5)) or ""
		GameTooltip:AddDoubleLine((icon and ("|T" .. icon .. ":14|t ") or "") .. tostring(nm or e.id), Compact(e.v) .. pct,
			0.9, 0.9, 0.9, 1, 1, 1)
	end
	GameTooltip:Show()
end

local function NewRow()
	local h = D().barH
	local r = CreateFrame("Button", nil, win.body)
	r:SetHeight(h)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(h, h)
	r.icon:SetPoint("LEFT")
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.bar = CreateFrame("StatusBar", nil, r)
	r.bar:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 1, 0)
	r.bar:SetPoint("BOTTOMRIGHT")
	r.bar:SetStatusBarTexture(BAR_TEX[D().look] or BAR_TEX.tio)
	r.bg = r.bar:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	r.bg:SetColorTexture(0, 0, 0, 0.35)
	r.name = r.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.name:SetPoint("LEFT", 4, 0)
	r.name:SetJustifyH("LEFT")
	r.name:SetWordWrap(false)
	r.value = r.bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.value:SetPoint("RIGHT", -4, 0)
	r.value:SetJustifyH("RIGHT")
	r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
	r:SetScript("OnEnter", RowTip)
	r:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return r
end

-- mostra agora? (escolha da página + "Sempre / Em grupo / Só em combate")
local function ShouldShow()
	local d = D()
	if d.kind ~= "tio" or not d.shown then return false end
	if NS.Movers and NS.Movers.IsEditing and NS.Movers.IsEditing() then return true end
	if d.when == "group" then return (IsInGroup and IsInGroup()) or false end
	if d.when == "combat" then return InCombat() or (GetTime() - lastCombat) < Linger() end
	return true
end
MT.ShouldShow = ShouldShow

-- posição por modelo de HUD (cada tema guarda o seu lugar; "off" usa D().pos)
local function HudKey()
	if NS.Orbs and NS.Orbs.ActiveTheme then return NS.Orbs.ActiveTheme() end
	return "off"
end
local function GetPos()
	local d = D()
	local k = HudKey()
	if k ~= "off" and type(d.themePos) == "table" and d.themePos[k] then
		return d.themePos[k]
	end
	return d.pos
end
local function SetPos(val)
	local d = D()
	if NS.StampPos then NS.StampPos(val) end
	local k = HudKey()
	if k ~= "off" then
		if type(d.themePos) ~= "table" then d.themePos = {} end
		d.themePos[k] = val
	else
		d.pos = val
	end
end

-- centro da janela em relação ao centro da tela. Sempre dentro da tela (lugar
-- guardado numa tela maior ficava para fora e o jogo empurrava o ícone para o
-- canto) e sem cobrir o menu e as bolsas do jogo, no canto de baixo à direita.
local function Center()
	local p = GetPos()
	local x, y = 520, -230
	if p then
		if NS.ScreenPos then x, y = NS.ScreenPos(p) else x, y = p.x or x, p.y or y end
	end
	local d = D()
	local W, H = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
	if W > 0 and H > 0 then
		local hw, hh = (tonumber(d.w) or 275) / 2, (tonumber(d.h) or 136) / 2
		x = math.max(-W / 2 + hw, math.min(W / 2 - hw, x))
		y = math.max(-H / 2 + hh, math.min(H / 2 - hh, y))
		-- encostada embaixo à direita: fica rente ao chão, logo à esquerda do menu e das bolsas
		local zone = 300
		local ul = NS.Orbs and NS.Orbs.UtilityLeft and NS.Orbs.UtilityLeft()
		if ul and ul < W then zone = W - ul + 6 end
		if x + hw > W / 2 - zone and y - hh < -H / 2 + 72 then
			x = W / 2 - zone - hw
			y = math.max(y, -H / 2 + hh + 4)
		end
	end
	return x, y
end

-- em que canto da janela o ícone fica: o escolhido, ou o canto mais perto
-- da borda da tela ("tl" cima-esquerda, "tr", "bl", "br")
local CORNERS = { tl = true, tr = true, bl = true, br = true }
local OLD_SIDE = { left = "tl", right = "tr" } -- (escolha antiga: só esquerda/direita)
function MT.IconSide()
	local s = D().iconSide
	s = OLD_SIDE[s] or s
	if CORNERS[s] then return s end
	local x, y = Center()
	return (y < 0 and "b" or "t") .. (x < 0 and "l" or "r")
end

local icon
local function PlaceIcon()
	if not icon then return end
	local d = D()
	local x, y = Center()
	local c = MT.IconSide()
	local top, left = c:sub(1, 1) == "t", c:sub(2, 2) == "l"
	icon:ClearAllPoints()
	icon:SetPoint((top and "TOP" or "BOTTOM") .. (left and "LEFT" or "RIGHT"), UIParent, "CENTER",
		x + (left and -d.w or d.w) / 2, y + (top and d.h or -d.h) / 2)
end

local function Place()
	if not win then return end
	local d = D()
	win:SetSize(d.w, d.h)
	win:ClearAllPoints()
	local x, y = Center()
	win:SetPoint("CENTER", UIParent, "CENTER", x, y)
	PlaceIcon()
end
MT.RefreshPos = Place

-- minimizado agora? (botão –, ou "fora de combate" sem o mouse em cima)
local hold, holdUntil = false, 0
function MT.Collapsed()
	local d = D()
	if NS.Movers and NS.Movers.IsEditing and NS.Movers.IsEditing() then return false end
	if d.mini then return true end
	if d.collapse ~= "auto" then return false end
	if InCombat() or (GetTime() - lastCombat) < Linger() then return false end
	return not hold
end

-- mostra a janela ou o ícone (sem redesenhar as barras)
local function ShowState()
	local vis = ShouldShow()
	local mini = vis and MT.Collapsed()
	if icon then icon:SetShown(mini) end
	local open = vis and not mini
	if win then
		if open and not win:IsShown() then MT.dirty = true end -- (abriu: redesenha já)
		win:SetShown(open)
	end
	return open
end
MT.ShowState = ShowState

function MT.Paint()
	if not win then return end
	if not ShowState() then return end
	local d = D()
	local m = BY_KEY[d.mode] or MODES[1]
	win.mode.text:SetText(ModeName(m))
	win.mode.icon:SetTexture("Interface\\Icons\\" .. m.icon)
	win.seg.text:SetText(SegText())
	if not C_DamageMeter then
		win.msg:SetText(L.MT_NO_API)
		win.msg:Show()
		for _, r in ipairs(rows) do r:Hide() end
		return
	end
	local s, ref = ReadSession()
	local list = s and type(s.combatSources) == "table" and s.combatSources or {}
	win.msg:SetShown(#list == 0)
	win.msg:SetText(L.MT_EMPTY)
	local fight = InCombat()
	local max, total = s and s.maxAmount, s and Plain(s.totalAmount, "number")
	local barH = d.barH
	local fit = math.max(1, math.floor((d.h - HEAD_H - 6) / (barH + 1)))
	for i = 1, fit do
		local src = list[i]
		local r = rows[i]
		if src and not r then
			r = NewRow()
			rows[i] = r
		end
		if r then
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", win.body, "TOPLEFT", 0, -(i - 1) * (barH + 1))
			r:SetPoint("RIGHT", win.body, "RIGHT", 0, 0)
			r:SetHeight(barH)
			r.icon:SetSize(barH, barH)
			r:SetShown(src ~= nil)
		end
		if src then
			r.src, r.ref = src, ref
			pcall(r.bar.SetMinMaxValues, r.bar, 0, max or 1)
			if not (EASE and pcall(r.bar.SetValue, r.bar, src.totalAmount, EASE)) then pcall(r.bar.SetValue, r.bar, src.totalAmount) end
			local cls = Plain(src.classFilename, "string")
			local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
			if cc then r.bar:SetStatusBarColor(cc.r, cc.g, cc.b, 0.95) else r.bar:SetStatusBarColor(0.70, 0.52, 0.22, 0.95) end
			-- ícone: a especialização (ou o símbolo da classe)
			local spec = src.specIconID
			if spec and (Secret(spec) or spec > 0) then
				r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				pcall(r.icon.SetTexture, r.icon, spec)
			elseif cls and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls] then
				r.icon:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
				r.icon:SetTexCoord(unpack(CLASS_ICON_TCOORDS[cls]))
			else
				r.icon:SetTexture(134400)
			end
			pcall(function() r.name:SetText(i .. ". " .. src.name) end)
			-- números: total, por segundo e (fora de combate) a %
			local parts = {}
			if d.numbers ~= "ps" or not m.ps then parts[#parts + 1] = Fmt(src.totalAmount) end
			if m.ps and d.numbers ~= "total" then
				parts[#parts + 1] = d.numbers == "both" and { "(", Fmt(src.amountPerSecond), ")" } or Fmt(src.amountPerSecond)
			end
			local v = Plain(src.totalAmount, "number")
			if not fight and v and total and total > 0 then parts[#parts + 1] = math.floor(v / total * 100 + 0.5) .. "%" end
			pcall(function()
				local out = ""
				for _, p in ipairs(parts) do
					if type(p) == "table" then p = p[1] .. p[2] .. p[3] end
					out = (out == "" and "" or (out .. "  ")) .. p
				end
				r.value:SetText(out)
			end)
		end
	end
	for i = fit + 1, #rows do rows[i]:Hide() end
end

local function Build()
	if win then return win end
	win = CreateFrame("Frame", "EngenhocaMeter", UIParent, BACKDROP_T)
	win:SetFrameStrata("MEDIUM")
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:SetResizable(true)
	if win.SetResizeBounds then pcall(win.SetResizeBounds, win, 220, 90, 520, 520)
	elseif win.SetMinResize then pcall(win.SetMinResize, win, 220, 90); pcall(win.SetMaxResize, win, 520, 520) end
	UI.Box(win, C.line, { 0.035, 0.03, 0.025, 0.88 })
	-- arrastar o cabeçalho muda de lugar (guarda o centro, como o "Mover peças")
	local function SaveCenter()
		local x, y = win:GetCenter()
		local ux, uy = UIParent:GetCenter()
		if x and ux then
			SetPos({ x = math.floor(x - ux + 0.5), y = math.floor(y - uy + 0.5) })
		end
	end
	local function DragStart() win:StartMoving() end
	local function DragStop()
		win:StopMovingOrSizing()
		if win.SetUserPlaced then pcall(win.SetUserPlaced, win, false) end
		SaveCenter()
		Place()
	end
	MT.DragStart, MT.DragStop = DragStart, DragStop
	-- cabeçalho: o que mede (clique troca) · qual luta (clique troca) · minimizar · zerar · fechar
	local head = CreateFrame("Frame", nil, win)
	head:SetHeight(HEAD_H)
	head:EnableMouse(true)
	head:RegisterForDrag("LeftButton")
	head:SetScript("OnDragStart", DragStart)
	head:SetScript("OnDragStop", DragStop)
	win.head = head
	local band = head:CreateTexture(nil, "ARTWORK")
	band:SetAllPoints()
	band:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.10)
	win.band = band
	local function HeadButton(w)
		local b = CreateFrame("Button", nil, head)
		b:SetHeight(HEAD_H)
		b:SetWidth(w)
		b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		b:RegisterForDrag("LeftButton")
		b:SetScript("OnDragStart", DragStart)
		b:SetScript("OnDragStop", DragStop)
		b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		b.text:SetJustifyH("LEFT")
		b.text:SetWordWrap(false)
		local hl = b:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.06)
		return b
	end
	local mode = HeadButton(96)
	mode:SetPoint("LEFT", 2, 0)
	mode.icon = mode:CreateTexture(nil, "ARTWORK")
	mode.icon:SetSize(14, 14)
	mode.icon:SetPoint("LEFT", 2, 0)
	mode.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	mode.text:SetPoint("LEFT", mode.icon, "RIGHT", 4, 0)
	mode.text:SetPoint("RIGHT", 0, 0)
	mode:SetScript("OnClick", function(_, button)
		local m = BY_KEY[D().mode] or MODES[1]
		local i = button == "RightButton" and ((m.i - 2) % #MODES + 1) or (m.i % #MODES + 1)
		D().mode = MODES[i].key
		MT.Paint()
	end)
	mode:SetScript("OnMouseWheel", function(_, delta)
		local m = BY_KEY[D().mode] or MODES[1]
		D().mode = MODES[(m.i - 1 - delta) % #MODES + 1].key
		MT.Paint()
	end)
	mode:EnableMouseWheel(true)
	mode:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.MT_MODE, 1, 0.82, 0.2)
		for _, m in ipairs(MODES) do
			local on = m.key == D().mode
			GameTooltip:AddLine((on and "> " or "   ") .. ModeName(m), on and 1 or 0.7, on and 0.82 or 0.7, on and 0.2 or 0.7)
		end
		GameTooltip:AddLine(L.MT_MODE_TT, 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end)
	mode:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local seg = HeadButton(90)
	seg:SetPoint("LEFT", mode, "RIGHT", 4, 0)
	seg.text:SetPoint("LEFT", 2, 0)
	seg.text:SetPoint("RIGHT", 0, 0)
	seg.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
	seg:SetScript("OnClick", function(_, button)
		NextSession(button == "RightButton")
		MT.Paint()
	end)
	seg:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.MT_SEG, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.MT_SEG_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	seg:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local close = UI.CloseButton(head, 16)
	close:SetPoint("RIGHT", -3, 0)
	close:SetScript("OnClick", function()
		D().shown = false
		MT.Paint()
		NS.Print(L.MT_HIDDEN)
	end)
	-- zerar: duas vezes (a primeira só avisa)
	local reset = CreateFrame("Button", nil, head)
	reset:SetSize(16, 16)
	reset:SetPoint("RIGHT", close, "LEFT", -4, 0)
	reset.tex = reset:CreateTexture(nil, "ARTWORK")
	reset.tex:SetAllPoints()
	reset.tex:SetTexture("Interface\\Buttons\\UI-RefreshButton")
	reset:SetScript("OnClick", function(self)
		if self.armed then
			self.armed = nil
			self.tex:SetVertexColor(1, 1, 1)
			if C_DamageMeter and C_DamageMeter.ResetAllCombatSessions then pcall(C_DamageMeter.ResetAllCombatSessions) end
			D().session = "current"
			MT.Paint()
		else
			self.armed = true
			self.tex:SetVertexColor(1, 0.35, 0.3)
			if C_Timer and C_Timer.After then
				C_Timer.After(3, function() self.armed = nil; self.tex:SetVertexColor(1, 1, 1) end)
			end
		end
	end)
	reset:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.MT_RESET, 1, 0.82, 0.2)
		GameTooltip:AddLine(self.armed and L.MT_RESET_ARMED or L.MT_RESET_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	reset:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- minimizar: vira um ícone no canto (clique no ícone volta)
	local mini = CreateFrame("Button", nil, head)
	mini:SetSize(16, 16)
	mini:SetPoint("RIGHT", reset, "LEFT", -4, 0)
	mini.bar = mini:CreateTexture(nil, "ARTWORK")
	mini.bar:SetSize(9, 2)
	mini.bar:SetPoint("CENTER", 0, -3)
	mini.bar:SetColorTexture(C.muted[1], C.muted[2], C.muted[3], 1)
	mini:SetScript("OnClick", function()
		D().mini = true
		hold = false
		GameTooltip:Hide()
		MT.Paint()
	end)
	mini:SetScript("OnEnter", function(self)
		self.bar:SetColorTexture(1, 1, 1, 1)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.MT_MINI, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.MT_MINI_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	mini:SetScript("OnLeave", function(self)
		self.bar:SetColorTexture(C.muted[1], C.muted[2], C.muted[3], 1)
		GameTooltip:Hide()
	end)
	win.mini = mini
	-- histórico e recordes
	local hist = CreateFrame("Button", nil, head)
	hist:SetSize(16, 16)
	hist:SetPoint("RIGHT", mini, "LEFT", -4, 0)
	hist.tex = hist:CreateTexture(nil, "ARTWORK")
	hist.tex:SetAllPoints()
	hist.tex:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
	hist.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	hist.tex:SetDesaturated(true)
	hist:SetScript("OnClick", function() GameTooltip:Hide(); if NS.HistWin then NS.HistWin.ToggleWindow() end end)
	hist:SetScript("OnEnter", function(self)
		self.tex:SetDesaturated(false)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.MT_HIST, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.MT_HIST_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	hist:SetScript("OnLeave", function(self) self.tex:SetDesaturated(true); GameTooltip:Hide() end)
	win.hist = hist
	-- reportar no chat (o que o medidor mostra agora)
	local rep = CreateFrame("Button", nil, head)
	rep:SetSize(16, 16)
	rep:SetPoint("RIGHT", hist, "LEFT", -4, 0)
	rep.tex = rep:CreateTexture(nil, "ARTWORK")
	rep.tex:SetAllPoints()
	rep.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
	rep.tex:SetDesaturated(true)
	rep:SetScript("OnClick", function(self) GameTooltip:Hide(); RP.Open(self, MT.ReportRows, false) end)
	rep:SetScript("OnEnter", function(self)
		self.tex:SetDesaturated(false)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.RP_TITLE, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.RP_METER_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	rep:SetScript("OnLeave", function(self) self.tex:SetDesaturated(true); GameTooltip:Hide() end)
	win.rep = rep
	seg:SetPoint("RIGHT", rep, "LEFT", -6, 0)
	win.mode, win.seg = mode, seg
	local line = head:CreateTexture(nil, "ARTWORK")
	line:SetPoint("BOTTOMLEFT")
	line:SetPoint("BOTTOMRIGHT")
	line:SetHeight(1)
	line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.45)
	win.hline = line
	-- as barras
	win.body = CreateFrame("Frame", nil, win)
	win.msg = UI.Label(win.body, "", "GameFontHighlightSmall", C.muted)
	win.msg:SetPoint("TOPLEFT", 4, -6)
	win.msg:SetPoint("RIGHT", win.body, "RIGHT", -4, 0)
	-- canto de baixo: puxar muda o tamanho
	local grip = CreateFrame("Button", nil, win)
	grip:SetSize(14, 14)
	grip:SetPoint("BOTTOMRIGHT", -2, 2)
	grip:SetFrameLevel(win:GetFrameLevel() + 10)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
	grip:SetScript("OnMouseUp", function()
		win:StopMovingOrSizing()
		if win.SetUserPlaced then pcall(win.SetUserPlaced, win, false) end
		local d = D()
		d.w = math.max(220, math.min(520, math.floor((win:GetWidth() or d.w) + 0.5)))
		d.h = math.max(90, math.min(520, math.floor((win:GetHeight() or d.h) + 0.5)))
		SaveCenter()
		MT.Apply()
		NS.Refresh()
	end)
	win.grip = grip
	MT.BuildIcon()
	MT.Skin()
	Place()
	-- redesenha: em combate mais vezes
	local acc, wacc = 0, 0
	win.ticker = CreateFrame("Frame")
	win.ticker:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		wacc = wacc + e
		if NS.db then
			local d = D()
			local wStep = (d.collapse == "auto" and not d.mini) and 0.15 or 0.5
			if wacc >= wStep then
				wacc = 0
				pcall(MT.Watch)
			end
		end
		local fight = InCombat()
		if fight then lastCombat = GetTime() end
		-- (em luta 4x por segundo: os números andam junto com a barra)
		if acc < (fight and 0.25 or (MT.dirty and 0.2 or 1.5)) then return end
		acc = 0
		MT.dirty = false
		if NS.db then pcall(MT.Paint) end
	end)
	return win
end
MT.Build = Build

-- visual: "tio" (fundo escuro, filete dourado, barras lisas) ou
-- "blizz" (moldura de dica do jogo, barras com textura do jogo)
function MT.Skin()
	if not win then return end
	local blizz = D().look == "blizz"
	local pad = blizz and 5 or 1
	SetBackdrop(win, blizz and BLIZZ_BACKDROP or nil, 0.05, 0.05, 0.05, 0.85)
	win.edge:SetShown(not blizz)
	win.fill:SetShown(not blizz)
	win.head:ClearAllPoints()
	win.head:SetPoint("TOPLEFT", pad, -pad)
	win.head:SetPoint("TOPRIGHT", -pad, -pad)
	if blizz then
		win.band:SetColorTexture(1, 1, 1, 0.05)
		win.hline:SetColorTexture(0.6, 0.6, 0.6, 0.45)
	else
		win.band:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.10)
		win.hline:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.45)
	end
	win.body:ClearAllPoints()
	win.body:SetPoint("TOPLEFT", pad + 2, -HEAD_H - pad - 2)
	win.body:SetPoint("BOTTOMRIGHT", -pad - 2, pad + 2)
	win.grip:ClearAllPoints()
	win.grip:SetPoint("BOTTOMRIGHT", -pad - 1, pad + 1)
	if icon then
		SetBackdrop(icon, blizz and BLIZZ_ICON_BACKDROP or nil, 0.05, 0.05, 0.05, 0.9)
		icon.edge:SetShown(not blizz)
		icon.fill:SetShown(not blizz)
	end
end

-- ícone do medidor minimizado: o símbolo do que mede; clique abre,
-- arrastar muda a janela de lugar, mouse em cima mostra mini-resumo com total, /s e %
local function ShortK(n)
	local a = math.abs(n)
	if a < 1000 then return tostring(math.floor(n + 0.5)) end
	local s
	if a < 1e6 then s = string.format(a < 1e5 and "%.1fk" or "%.0fk", n / 1e3)
	elseif a < 1e9 then s = string.format(a < 1e7 and "%.2fM" or (a < 1e8 and "%.1fM" or "%.0fM"), n / 1e6)
	else s = string.format("%.1fB", n / 1e9) end
	if L.DECIMAL == "," then s = s:gsub("%.", ",") end
	return s
end
local function IconTip(self)
	GameTooltip:SetOwner(self, MT.IconSide():sub(2, 2) == "l" and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
	local m = BY_KEY[D().mode] or MODES[1]
	GameTooltip:SetText(ModeName(m) .. "  ·  " .. SegText(), 1, 0.82, 0.2)
	local s = C_DamageMeter and ReadSession()
	local list = s and type(s.combatSources) == "table" and s.combatSources or {}
	local groupTot = s and Plain(s.totalAmount, "number")
	local sumPS, hasPS = 0, false
	if groupTot and groupTot > 0 then
		for _, src in ipairs(list) do
			local ps = m.ps and Plain(src.amountPerSecond, "number")
			if ps then sumPS, hasPS = sumPS + ps, true end
		end
	end
	for i = 1, math.min(5, #list) do
		local src = list[i]
		local cls = Plain(src.classFilename, "string")
		local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
		local nm = i .. ". " .. (Plain(src.name, "string") or "?")
		local tot = Plain(src.totalAmount, "number")
		local ps = m.ps and Plain(src.amountPerSecond, "number") or nil
		local right
		if tot then
			local extra = {}
			if ps and ps >= 0.5 then extra[#extra + 1] = ShortK(ps) .. "/s" end
			if groupTot and groupTot > 0 then extra[#extra + 1] = math.floor(tot / groupTot * 100 + 0.5) .. "%" end
			right = ShortK(tot) .. (#extra > 0 and (" |cff9a8f7a(" .. table.concat(extra, " · ") .. ")|r") or "")
		else
			right = Fmt(src.totalAmount)
		end
		pcall(GameTooltip.AddDoubleLine, GameTooltip, nm, right,
			cc and cc.r or 0.9, cc and cc.g or 0.9, cc and cc.b or 0.9, 1, 1, 1)
	end
	if #list > 1 and groupTot and groupTot > 0 then
		local gr = ShortK(groupTot) .. (hasPS and sumPS >= 0.5 and (" |cff9a8f7a(" .. ShortK(sumPS) .. "/s)|r") or "")
		GameTooltip:AddDoubleLine(L.MT_TOTAL, gr, 0.78, 0.74, 0.65, 1, 0.88, 0.45)
	end
	if #list == 0 then GameTooltip:AddLine(L.MT_EMPTY, 0.7, 0.7, 0.7) end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.MT_ICON_TT, 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end

local function BuildIcon()
	if icon then return icon end
	icon = CreateFrame("Button", "EngenhocaMeterIcon", UIParent, BACKDROP_T)
	icon:SetSize(32, 32)
	icon:SetFrameStrata("MEDIUM")
	icon:SetClampedToScreen(true)
	icon:SetMovable(true)
	icon:RegisterForDrag("LeftButton")
	UI.Box(icon, C.dim, { 0.035, 0.03, 0.025, 0.9 })
	icon.tex = icon:CreateTexture(nil, "ARTWORK")
	icon.tex:SetPoint("TOPLEFT", 4, -4)
	icon.tex:SetPoint("BOTTOMRIGHT", -4, 4)
	icon.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local hl = icon:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints(icon.tex)
	hl:SetColorTexture(1, 1, 1, 0.15)
	icon:SetScript("OnClick", function()
		D().mini = false
		hold = true
		holdUntil = GetTime() + 2
		GameTooltip:Hide()
		MT.Paint()
	end)
	icon:SetScript("OnEnter", IconTip)
	icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- arrastar o ícone leva a janela junto (o ícone fica preso no canto dela)
	icon:SetScript("OnDragStart", function(self) GameTooltip:Hide() self:StartMoving() end)
	icon:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end
		local d = D()
		local ux, uy = UIParent:GetCenter()
		local l, r, t, b = self:GetLeft(), self:GetRight(), self:GetTop(), self:GetBottom()
		if l and ux then
			local c = MT.IconSide()
			local cx = c:sub(2, 2) == "l" and (l + d.w / 2) or (r - d.w / 2)
			local cy = c:sub(1, 1) == "t" and (t - d.h / 2) or (b + d.h / 2)
			SetPos({ x = math.floor(cx - ux + 0.5), y = math.floor(cy - uy + 0.5) })
		end
		Place()
	end)
	icon:Hide()
	return icon
end
MT.BuildIcon = BuildIcon

-- a cada quadro: abre/fecha no modo "fora de combate" (mouse em cima abre,
-- fecha 2 s depois de o mouse sair) e troca o símbolo do ícone
function MT.Watch()
	local d = D()
	if d.collapse == "auto" and not d.mini then
		local over = (icon and icon:IsShown() and icon:IsMouseOver()) or (win and win:IsShown() and win:IsMouseOver())
		local now = GetTime()
		if over then
			if not hold and icon and icon:IsShown() then
				MT.overSince = MT.overSince or now
				if now - MT.overSince >= 0.3 then hold = true end
			end
			holdUntil = now + 2
		else
			MT.overSince = nil
			if hold and now > holdUntil then hold = false end
		end
	else
		hold, MT.overSince = false, nil
	end
	if icon then
		local m = BY_KEY[d.mode] or MODES[1]
		if icon._lastIcon ~= m.icon then
			icon._lastIcon = m.icon
			icon.tex:SetTexture("Interface\\Icons\\" .. m.icon)
		end
	end
	ShowState()
end

-- liga / desliga o medidor do jogo (só mexe quando você escolhe)
function MT.SetKind(kind)
	local d = D()
	local was = d.kind
	d.kind = kind
	if kind == "game" then
		if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, "damageMeterEnabled", "1") end
		local load = (C_AddOns and C_AddOns.LoadAddOn) or rawget(_G, "LoadAddOn")
		if load then pcall(load, "Blizzard_DamageMeter") end
	elseif was == "game" then
		if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, "damageMeterEnabled", "0") end
	end
	if kind == "tio" then
		d.shown = true
		Build()
	end
	MT.Apply()
end

function MT.Apply()
	if not NS.db then return end
	if D().kind == "tio" then Build() end
	if win then
		MT.Skin()
		Place()
		-- reaproveita as linhas (antes jogava fora e criava de novo: a cada passo de um
		-- controle deslizante, quadros novos que o jogo nunca apaga)
		local h = D().barH
		for _, r in ipairs(rows) do
			r:Hide()
			r:SetHeight(h)
			r.icon:SetSize(h, h)
			r.bar:SetStatusBarTexture(BAR_TEX[D().look] or BAR_TEX.tio)
		end
		MT.Paint()
	end
end
function MT.HistChanged() MT.dirty = true end

-- /engenhoca medidor: mostra / esconde
NS.Slash = NS.Slash or {}
NS.Slash["medidor"] = function()
	local d = D()
	if d.kind ~= "tio" then MT.SetKind("tio") return end
	d.shown = not d.shown
	MT.Apply()
end

-- peça do "Mover peças na tela"
if NS.Movers then
	NS.Movers.Register({
		key = "meter", name = L.MV_METER, order = 70,
		active = function() return D().kind == "tio" and D().shown end,
		frame = function() return win end,
		size = function() return D().w, D().h end,
		get = function()
			return Center()
		end,
		set = function(x, y)
			SetPos({ x = x, y = y })
			Place()
		end,
		reset = function()
			SetPos(nil)
			Place()
		end,
	})
end

do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "DAMAGE_METER_COMBAT_SESSION_UPDATED", "DAMAGE_METER_CURRENT_SESSION_UPDATED",
		"DAMAGE_METER_RESET", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function(_, event)
		if not NS.db then return end
		if event == "PLAYER_LOGIN" then
			MT.Apply()
			return
		end
		-- luta nova no modo "fora de combate": o – da luta anterior não vale mais
		if event == "PLAYER_REGEN_DISABLED" and D().collapse == "auto" then D().mini = false end
		MT.dirty = true
	end)
end

------------------------------------------------------------------------
-- Página "Medidor"
------------------------------------------------------------------------
-- exemplo: um medidor de mentira (classe, barra, total e por segundo)
local FAKE = {
	{ "MT_PV_ED", "SHAMAN", 1.00, 412000, 328 }, { "CHAT_PV_DAD", "WARRIOR", 0.82, 338000, 269 },
	{ "CHAT_PV_DAUGHTER", "MAGE", 0.71, 292000, 232 }, { "MT_PV_ZONA", "PRIEST", 0.30, 124000, 98 },
}
local function MeterPreview(card)
	local p = UI.Preview(card)
	local box = CreateFrame("Frame", nil, p, BACKDROP_T)
	box:SetPoint("TOPLEFT", 8, -22)
	box:SetPoint("TOPRIGHT", -8, -22)
	box:SetHeight(18 + 4 * 15 + 12)
	UI.Box(box, C.line, { 0.035, 0.03, 0.025, 0.95 })
	local look
	local head = UI.Label(box, "", "GameFontNormalSmall", C.gold)
	head:SetPoint("TOPLEFT", 7, -6)
	local bars = {}
	for i, f in ipairs(FAKE) do
		local b = CreateFrame("StatusBar", nil, box)
		b:SetHeight(14)
		b:SetPoint("TOPLEFT", 5, -21 - (i - 1) * 15)
		b:SetPoint("RIGHT", box, "RIGHT", -5, 0)
		b:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
		b:SetMinMaxValues(0, 1)
		local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[f[2]]
		if cc then b:SetStatusBarColor(cc.r, cc.g, cc.b, 0.95) end
		local bg = b:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0, 0, 0, 0.35)
		b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.name:SetPoint("LEFT", 3, 0)
		b.name:SetText(i .. ". " .. L[f[1]])
		b.value = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		b.value:SetPoint("RIGHT", -3, 0)
		bars[i] = b
	end
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 8)
	info:SetWidth(NS.PREV_W - 16)
	local off = UI.PreviewOff(p)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = t + e
		local d = D()
		off:SetShown(d.kind ~= "tio")
		if look ~= d.look then
			look = d.look
			local blizz = look == "blizz"
			SetBackdrop(box, blizz and BLIZZ_BACKDROP or nil, 0.05, 0.05, 0.05, 0.85)
			box.edge:SetShown(not blizz)
			box.fill:SetShown(not blizz)
			for _, b in ipairs(bars) do b:SetStatusBarTexture(BAR_TEX[look] or BAR_TEX.tio) end
		end
		head:SetText(L.MT_M_dmg .. "  ·  " .. L.MT_S_NOW)
		local k = 0.75 + 0.25 * math.sin(t * 0.8) * 0.5
		for i, f in ipairs(FAKE) do
			local b = bars[i]
			b:SetValue(f[3] * (i == 1 and 1 or k))
			local parts = {}
			if d.numbers ~= "ps" then parts[#parts + 1] = Compact(f[4]) end
			if d.numbers == "both" then parts[#parts + 1] = "(" .. f[5] .. ")" elseif d.numbers == "ps" then parts[#parts + 1] = tostring(f[5]) end
			b.value:SetText(table.concat(parts, "  "))
		end
		info:SetText(d.kind == "game" and L.MT_PV_GAME or (d.when == "combat" and L.MT_PV_COMBAT
			or (d.when == "group" and L.MT_PV_GROUP or L.MT_PV_ALWAYS)) .. "  ·  " .. (d.look == "blizz" and L.MT_L_BLIZZ or L.MT_L_TIO))
	end)
end
NS.Previews = NS.Previews or {}
NS.Previews.meter = MeterPreview -- (o guia mostra o mesmo exemplo)

NS.AddGroup({ key = "meter", order = 40, title = L.MT_TAB, sub = L.MT_SUB, icon = "Interface\\Icons\\Ability_DualWield" })
NS.AddPage({
	key = "meter", order = 40.1, title = L.MT_TAB, sub = L.MT_SUB, group = "meter", short = L.MT_TAB,
	icon = "Interface\\Icons\\Ability_DualWield", desc = L.MT_DESC,
	build = function(body)
		-- 1) o medidor
		local c1 = NS.CardAt(body, L.MT_SEC_METER, 0, 232)
		local function RowOn(card, y, label, tip, x, w, opts, get, set)
			local l = UI.TipLabel(card, label, tip)
			l:SetPoint("TOPLEFT", 14, y - 8)
			UI.Chips(card, x, y, w, opts, get, set)
		end
		local function Row(...) RowOn(c1, ...) end
		Row(-36, L.MT_KIND, L.MT_KIND_TT, 96, 108, { { "game", L.MT_K_GAME }, { "tio", L.MT_K_TIO }, { "off", L.MT_K_OFF } },
			function() return D().kind end, function(v) MT.SetKind(v) NS.Refresh() end)
		Row(-72, L.MT_WHEN, L.MT_WHEN_TT, 96, 108, { { "always", L.MT_W_ALWAYS }, { "group", L.MT_W_GROUP }, { "combat", L.MT_W_COMBAT } },
			function() return D().when end, function(v) D().when = v; MT.Apply(); NS.Refresh() end)
		Row(-108, L.MT_NUMS, L.MT_NUMS_TT, 96, 108, { { "both", L.MT_N_BOTH }, { "total", L.MT_N_TOTAL }, { "ps", L.MT_N_PS } },
			function() return D().numbers end, function(v) D().numbers = v; MT.Apply(); NS.Refresh() end)
		Row(-144, L.MT_LOOK, L.MT_LOOK_TT, 96, 108, { { "tio", L.MT_L_TIO }, { "blizz", L.MT_L_BLIZZ } },
			function() return D().look end, function(v) D().look = v; MT.Apply(); NS.Refresh() end)
		local show = UI.Check(c1, L.MT_SHOW, function() return D().shown end, function(v)
			D().shown = v and true or false
			MT.Apply()
			NS.Refresh()
		end, L.MT_SHOW_DESC)
		show:SetPoint("TOPLEFT", 14, -182)
		show:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		MeterPreview(c1)

		-- 2) tamanho e lugar
		local c2 = NS.CardAt(body, L.MT_SEC_SIZE, -242, 262)
		local function Slider(text, min, max, step, key, x, y)
			local s = UI.Slider(c2, text, min, max, step, function() return D()[key] end, function(v)
				D()[key] = v
				MT.Apply()
			end, function(v) return v .. " px" end)
			s:SetPoint("TOPLEFT", x, y)
			s:SetWidth(200)
			return s
		end
		Slider(L.MT_W, 220, 520, 10, "w", 14, -36)
		Slider(L.MT_H, 90, 520, 10, "h", 234, -36)
		Slider(L.MT_BARH, 12, 30, 1, "barH", 14, -82)
		RowOn(c2, -132, L.MT_COLLAPSE, L.MT_COLLAPSE_TT, 120, 130, { { "manual", L.MT_C_MANUAL }, { "auto", L.MT_C_AUTO } },
			function() return D().collapse end, function(v) D().collapse = v; D().mini = false; MT.Apply(); NS.Refresh() end)
		RowOn(c2, -168, L.MT_SIDE, L.MT_SIDE_TT, 120, 98, { { "auto", L.MT_SIDE_AUTO }, { "tl", L.MT_SIDE_TL },
			{ "tr", L.MT_SIDE_TR }, { "bl", L.MT_SIDE_BL }, { "br", L.MT_SIDE_BR } },
			function() local s = D().iconSide; return ({ left = "tl", right = "tr" })[s] or s end,
			function(v) D().iconSide = v; MT.Apply(); NS.Refresh() end)
		-- depois da luta: quanto tempo fica aberto (vale para "Só em combate" e "Fora de combate")
		local lg = UI.Slider(c2, L.MT_LINGER, 0, 60, 5, function() return D().linger or 15 end,
			function(v) D().linger = v end, function(v) return v .. " s" end)
		lg:SetPoint("TOPLEFT", 14, -206)
		lg:SetWidth(200)
		local rs = UI.Button(c2, 190, 26, L.MT_RESETPOS)
		rs:SetPoint("TOPLEFT", 246, -218)
		rs:SetScript("OnClick", function() SetPos(nil) MT.Apply() end)

		-- 3) histórico das masmorras (gravação)
		local c3 = NS.CardAt(body, L.MT_SEC_HIST, -514, 132)
		local rec = UI.Check(c3, L.MT_REC, function() return NS.db.hist.on end, function(v)
			NS.db.hist.on = v and true or false
			NS.Refresh()
		end, L.MT_REC_DESC)
		rec:SetPoint("TOPLEFT", 14, -36)
		rec:SetPoint("RIGHT", c3, "RIGHT", -14, 0)
		local insp = UI.Check(c3, L.MT_INSP, function() return NS.db.hist.inspect end, function(v)
			NS.db.hist.inspect = v and true or false
			NS.Refresh()
		end, L.MT_INSP_DESC)
		insp:SetPoint("TOPLEFT", 14, -76)
		insp:SetPoint("RIGHT", c3, "RIGHT", -14, 0)
		local count = UI.Label(c3, "", "GameFontHighlightSmall", C.gold)
		count:SetPoint("TOPRIGHT", -14, -12)
		UI.track[#UI.track + 1] = {
			Update = function()
				local n = #(NS.db.hist.runs or {})
				count:SetText(string.format(L.MT_COUNT, n))
			end,
		}
	end,
})
