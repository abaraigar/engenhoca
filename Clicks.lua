-- Engenhoca - Cliques
-- Clicar na BARRA DE VIDA dos quadros do jogo: no aliado cura/dissipa, no
-- inimigo lança magia ou põe marcação. A foto continua do jogo (selecionar,
-- menu, foco).
--
-- Como funciona (o mesmo caminho que já funcionou no TioUI):
-- * quadros com foto (jogador, alvo, foco, grupo): um botão seguro invisível
--   só por cima da barra de vida, filho do quadro ("useparent-unit"). O quadro
--   do jogo não é mexido, então a foto fica 100% padrão.
-- * quadros de grupo/raide sem foto (CompactParty/CompactRaid): os atributos
--   vão no próprio quadro; o valor original é guardado para devolver.
-- * inimigo: "*harmbuttonN = hN" troca o botão do mouse; valem "type-h1"...
-- * marcação: ação segura "raidtarget" (marcar por código é bloqueado).
-- * "selecionar" com Shift/Ctrl/Alt só funciona como macro no Forever.
-- * o jogo só deixa mexer fora de combate; mudanças em luta valem ao sair.
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local Clicks = {}
NS.Clicks = Clicks

Clicks.CLICKS = { "1", "2", "3", "shift-1", "shift-2", "ctrl-1", "ctrl-2", "alt-1", "alt-2" }
local CLICKS = Clicks.CLICKS

local ICON_TARGET = "Interface\\Icons\\Ability_Hunter_SniperShot"
local ICON_MENU = "Interface\\Icons\\INV_Misc_Note_01"
local ICON_CLEAR = "Interface\\Buttons\\UI-GroupLoot-Pass-Up"
local ICON_UNKNOWN = "Interface\\Icons\\INV_Misc_QuestionMark"
local function MarkIcon(i) return "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. i end

local NONE = {}
local overlays = {}  -- quadro do jogo -> botão sobre a barra de vida
local overSet = {}   -- botão -> { atributo = true } que pusemos
local touched = {}   -- quadro do jogo -> { atributo = valor original | NONE }
local report = {}    -- diagnóstico (/engenhoca cliques)
local pending = false
local hooked = false
local scheduled = false

local function InCombat() return InCombatLockdown and InCombatLockdown() end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end

------------------------------------------------------------------------
-- Magias
------------------------------------------------------------------------
local function SpellName(id)
	if type(id) ~= "number" then return nil end
	if C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, id)
		if ok and type(n) == "string" and n ~= "" then return n end
	end
	if GetSpellInfo then
		local ok, n = pcall(GetSpellInfo, id)
		if ok and type(n) == "string" and n ~= "" then return n end
	end
	return nil
end

local function SpellIcon(spell)
	if spell == nil then return nil end
	if C_Spell and C_Spell.GetSpellTexture then
		local ok, t = pcall(C_Spell.GetSpellTexture, spell)
		if ok and t then return t end
	end
	if GetSpellTexture then
		local ok, t = pcall(GetSpellTexture, spell)
		if ok and t then return t end
	end
	return nil
end

local function Knows(id)
	local tried = false
	for _, fn in ipairs({ _G.IsPlayerSpell, _G.IsSpellKnown, C_SpellBook and C_SpellBook.IsSpellKnown }) do
		if fn then
			tried = true
			local ok, v = pcall(fn, id)
			if ok and v == true then return true end
		end
	end
	return not tried
end

local function MyClass()
	local ok, _, cls = pcall(UnitClass, "player")
	if ok and type(cls) == "string" and not IsSecret(cls) then return cls end
	return nil
end

-- Chama fn(nome, idDaMagia, aba) para cada magia ativa do livro (aba 1 = Geral)
local BOOK = BOOKTYPE_SPELL or "spell"
local function ForEachBookSpell(fn)
	if GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemInfo then
		local ok, tabs = pcall(GetNumSpellTabs)
		if ok and type(tabs) == "number" and tabs > 0 then
			for tab = 1, tabs do
				local _, _, offset, num = GetSpellTabInfo(tab)
				if type(offset) == "number" and type(num) == "number" then
					for slot = offset + 1, offset + num do
						local okI, kind, id = pcall(GetSpellBookItemInfo, slot, BOOK)
						local okP, passive = pcall(IsPassiveSpell or function() return false end, slot, BOOK)
						if okI and kind == "SPELL" and not (okP and passive) then
							local okN, name = pcall(GetSpellBookItemName, slot, BOOK)
							if okN and type(name) == "string" then fn(name, id, tab) end
						end
					end
				end
			end
			return
		end
	end
	local book = C_SpellBook
	if book and book.GetNumSpellBookSkillLines and book.GetSpellBookSkillLineInfo and book.GetSpellBookItemInfo then
		local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
		local ok, lines = pcall(book.GetNumSpellBookSkillLines)
		if not ok or type(lines) ~= "number" then return end
		for line = 1, lines do
			local okL, info = pcall(book.GetSpellBookSkillLineInfo, line)
			if okL and type(info) == "table" and info.itemIndexOffset and info.numSpellBookItems then
				for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
					local okI, it = pcall(book.GetSpellBookItemInfo, slot, bank)
					if okI and type(it) == "table" and not it.isPassive and it.spellID and type(it.name) == "string" then
						fn(it.name, it.spellID, line)
					end
				end
			end
		end
	end
end

NS.ForEachBookSpell = ForEachBookSpell -- (a Rotação acha a sua patente pelo grimório)

-- Curas de veneno/doença/maldição: o jogo as trata como "de ataque",
-- mas são feitas para os amigos
local CURES = { 526, 2870, 527, 528, 552, 2782, 8946, 2893, 1152, 4987, 475, 51886, 88423, 115450, 365585, 360823 }

-- Magias para a lista: no aliado as de ajuda (e curas), no inimigo as outras
function Clicks.Spells(side)
	local cures = {}
	for _, id in ipairs(CURES) do
		local n = SpellName(id)
		if n then cures[n] = true end
	end
	local isHelpful = C_Spell and C_Spell.IsSpellHelpful
	local list, seen = {}, {}
	ForEachBookSpell(function(name, id)
		if seen[name] then
			-- outra patente da mesma magia: fica com o número mais alto
			if type(id) == "number" then seen[name].id = id end
			return
		end
		local helpful
		if cures[name] then
			helpful = true
		elseif isHelpful then
			local ok, v = pcall(isHelpful, id or name)
			if ok and type(v) == "boolean" and not IsSecret(v) then helpful = v end
		end
		local keep
		if helpful == nil then
			keep = true -- não deu para saber: aparece nas duas listas
		elseif side == "help" then
			keep = helpful
		else
			keep = (not helpful) or cures[name] -- Dissipar Magia também tira buff de inimigo
		end
		if keep then
			local e = { name = name, id = id }
			seen[name] = e
			list[#list + 1] = e
		end
	end)
	for _, e in ipairs(list) do e.icon = SpellIcon(e.id) or SpellIcon(e.name) end
	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

------------------------------------------------------------------------
-- Configuração (por personagem)
------------------------------------------------------------------------
function Clicks.Char()
	local db = NS.db
	local key
	local ok, g = pcall(UnitGUID, "player")
	if ok and type(g) == "string" and not IsSecret(g) then key = g end
	if not key then
		key = (UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "?")
	end
	if type(db.chars) ~= "table" then db.chars = {} end
	local c = db.chars[key]
	if type(c) ~= "table" then
		c = {}
		db.chars[key] = c
	end
	if type(c.help) ~= "table" then c.help = {} end
	if type(c.harm) ~= "table" then c.harm = {} end
	c.name = UnitName("player")
	return c
end

function Clicks.Get(side, click)
	return Clicks.Char()[side][click]
end

-- Atributos de clique para uma configuração.
-- macroUnit: unidade fixa do quadro (para "selecionar" com modificador);
-- nil = usa o quadro sob o mouse. overlay: inclui o padrão (selecionar/menu).
-- Ressuscitar no clique: a magia de ressuscitar da sua classe (a que você
-- conhece). Xamã, sacerdote, paladino, druida (Renascimento, a de combate).
local RES_SPELLS = { 2008, 2006, 7328, 20484 }
local function ResName()
	if not (NS.db and NS.db.clicks.res ~= false) then return nil end
	for _, id in ipairs(RES_SPELLS) do
		local okK, known = pcall(function()
			return (_G.IsPlayerSpell and IsPlayerSpell(id)) or (_G.IsSpellKnown and IsSpellKnown(id))
				or (C_SpellBook and C_SpellBook.IsSpellKnown and C_SpellBook.IsSpellKnown(id))
		end)
		if okK and known == true then
			local n = SpellName(id)
			if n then return n end
		end
	end
end
Clicks.ResName = ResName

local function Attrs(c, macroUnit, overlay)
	local a = {}
	-- clique de cura num aliado morto ressuscita: o próprio jogo decide na
	-- hora ("se morto, ressuscita; senão, a sua magia") — igual ao TioUI
	local res = ResName()
	local function Fill(set, harm)
		for _, click in ipairs(CLICKS) do
			local mod, n = click:match("^(.-)(%d)$")
			local suf = harm and ("-h" .. n) or n
			local b = set[click]
			if type(b) == "table" then
				local T = mod .. "type" .. suf
				if b.kind == "spell" and type(b.spell) == "string" and b.spell ~= "" then
					if res and not harm and b.spell ~= res then
						a[T] = "macro"
						a[mod .. "macrotext" .. suf] = ("/cast [@mouseover,dead] %s; [@mouseover] %s"):format(res, b.spell)
					else
						a[T] = "spell"
						a[mod .. "spell" .. suf] = b.spell
					end
				elseif b.kind == "target" then
					if mod == "" then
						a[T] = "target"
					else
						a[T] = "macro"
						a[mod .. "macrotext" .. suf] = "/target " .. (macroUnit or "[@mouseover]")
					end
				elseif b.kind == "menu" then
					a[T] = "togglemenu"
				elseif b.kind == "marker" and harm then
					local m = tonumber(b.mark) or 0
					a[T] = "raidtarget"
					a[mod .. "marker" .. suf] = tostring(m)
					a[mod .. "action" .. suf] = (m > 0) and "toggle" or "clear"
				end
			end
		end
	end
	Fill(c.help, false)
	Fill(c.harm, true)
	-- inimigo: troca o botão do mouse (h1..h5); sem configuração, Esquerdo
	-- seleciona e Direito abre o menu, como no jogo
	for i = 1, 5 do a["*harmbutton" .. i] = "h" .. i end
	a["*type-h1"] = "target"
	a["*type-h2"] = "togglemenu"
	if overlay then
		a["*type1"] = "target"
		a["*type2"] = "togglemenu"
	end
	return a
end

------------------------------------------------------------------------
-- Quadros do jogo
------------------------------------------------------------------------
local function DebugName(r)
	if type(r) ~= "table" or not r.GetDebugName then return "?" end
	local ok, n = pcall(r.GetDebugName, r)
	return ok and type(n) == "string" and n or "?"
end

local function FrameName(f)
	local ok, n = pcall(f.GetName, f)
	if ok and type(n) == "string" then return n end
	return DebugName(f)
end

local function Path(t, ...)
	for i = 1, select("#", ...) do
		if type(t) ~= "table" then return nil end
		t = rawget(t, (select(i, ...)))
	end
	return t
end

local function IsStatusBar(r)
	if type(r) ~= "table" or not r.GetObjectType then return false end
	local ok, kind = pcall(r.GetObjectType, r)
	return ok and kind == "StatusBar"
end

-- Barra de vida de um quadro do jogo (jogador, alvo, foco, grupo)
local function HealthBarOf(f)
	local okN, n = pcall(f.GetName, f)
	local cands = {
		rawget(f, "healthbar"),
		rawget(f, "HealthBar"),
		Path(f, "PlayerFrameContent", "PlayerFrameContentMain", "HealthBarsContainer", "HealthBar"),
		Path(f, "TargetFrameContent", "TargetFrameContentMain", "HealthBarsContainer", "HealthBar"),
		Path(f, "HealthBarContainer", "HealthBar"),
		Path(f, "HealthBarsContainer", "HealthBar"),
		(okN and type(n) == "string") and _G[n .. "HealthBar"] or nil,
	}
	for i = 1, 7 do
		if IsStatusBar(cands[i]) then return cands[i] end
	end
	-- procura dentro do quadro: barra cujo nome fala em vida ("Health")
	local found
	local function Scan(frame, depth)
		if found or depth > 5 or type(frame) ~= "table" then return end
		if frame.IsForbidden and frame:IsForbidden() then return end
		if frame.GetChildren then
			for _, ch in ipairs({ frame:GetChildren() }) do
				if IsStatusBar(ch) then
					local last = DebugName(ch):match("([^%.]+)$") or ""
					if last:lower():find("health") then
						found = ch
						return
					end
				end
				Scan(ch, depth + 1)
				if found then return end
			end
		end
	end
	Scan(f, 0)
	return found
end
Clicks.HealthBarOf = HealthBarOf

-- Área dos seus cliques: do nome (em cima) até a mana (embaixo), na largura
-- da barra de vida. A foto fica de fora: continua abrindo o menu do jogo.
local function ManaBarOf(f)
	local cands = {
		rawget(f, "manabar"),
		rawget(f, "ManaBar"),
		Path(f, "TargetFrameContent", "TargetFrameContentMain", "ManaBar"),
		Path(f, "PlayerFrameContent", "PlayerFrameContentMain", "ManaBarArea", "ManaBar"),
	}
	for i = 1, 4 do
		if IsStatusBar(cands[i]) then return cands[i] end
	end
end

local function NameOf(f)
	-- a faixa colorida do nome (alvo e foco)
	local rep = Path(f, "TargetFrameContent", "TargetFrameContentMain", "ReputationColor")
	if rep then return rep end
	-- no seu quadro: a faixa do nome que a Engenhoca desenha, ou o texto do nome
	if f == rawget(_G, "PlayerFrame") then
		local band = NS.Frames and NS.Frames.PlayerNameBand and NS.Frames.PlayerNameBand()
		if band and (not band.IsShown or band:IsShown()) then return band end
		return Path(f, "PlayerFrameContent", "PlayerFrameContentMain", "Name") or rawget(_G, "PlayerName")
	end
end

local function Edge(r, fn)
	if type(r) ~= "table" or not r[fn] then return nil end
	local ok, v = pcall(r[fn], r)
	if ok and type(v) == "number" and not IsSecret(v) then return v end
end

-- Quanto a área do clique passa da barra de vida: para cima (faixa do
-- nome) e para baixo (mana). Com o quadro à mostra mede de verdade; escondido
-- (sem alvo), usa a altura das peças ou o tamanho padrão do quadro.
local NAME_H, MANA_H = 20, 12
local function Grow(f, bar)
	local up, down = 0, 0
	local name, mana = NameOf(f), ManaBarOf(f)
	if name then
		local bT, nT = Edge(bar, "GetTop"), Edge(name, "GetTop")
		local h = Edge(name, "GetHeight")
		if bT and nT and nT > bT and nT - bT <= 40 then
			up = nT - bT
		elseif h and h > 0 and h <= 30 then
			up = h + 2
		else
			up = NAME_H
		end
	elseif f == rawget(_G, "PlayerFrame") then
		up = NAME_H -- (o nome fica logo acima da barra mesmo sem a faixa)
	end
	if mana then
		local bB, mB = Edge(bar, "GetBottom"), Edge(mana, "GetBottom")
		local h = Edge(mana, "GetHeight")
		if bB and mB and mB < bB and bB - mB <= 40 then
			down = bB - mB
		elseif h and h > 0 and h <= 30 then
			down = h + 2
		else
			down = MANA_H
		end
	end
	return math.floor(up + 0.5), math.floor(down + 0.5)
end
Clicks.Grow = Grow

-- Quadros com foto: recebem o botão sobre a barra de vida
local function UnitFrames()
	local list, seen = {}, {}
	local function Add(f)
		if type(f) ~= "table" or seen[f] or not f.SetAttribute then return end
		if f.IsForbidden and f:IsForbidden() then return end
		seen[f] = true
		list[#list + 1] = f
	end
	Add(_G.PlayerFrame)
	Add(_G.TargetFrame)
	Add(_G.FocusFrame)
	for i = 1, 4 do Add(_G["PartyMemberFrame" .. i]) end
	local pf = _G.PartyFrame
	if type(pf) == "table" then
		for i = 1, 4 do Add(rawget(pf, "MemberFrame" .. i)) end
	end
	-- seus quadros e do alvo da Engenhoca (Quadros.lua): o botão cobre só o
	-- miolo (f.clickRegion); a borda / foto segue selecionar e menu
	for _, f in ipairs(Clicks.unitExtra or {}) do Add(f) end
	return list
end

-- Quadros de grupo/raide sem foto: os atributos vão no próprio quadro
local function CompactFrames()
	local list, seen = {}, {}
	local function Add(f)
		if type(f) ~= "table" or seen[f] or not f.SetAttribute then return end
		if f.IsForbidden and f:IsForbidden() then return end
		seen[f] = true
		list[#list + 1] = f
	end
	for i = 1, 5 do Add(_G["CompactPartyFrameMember" .. i]) end
	for i = 1, 40 do Add(_G["CompactRaidFrame" .. i]) end
	for g = 1, 8 do
		for i = 1, 5 do Add(_G["CompactRaidGroup" .. g .. "Member" .. i]) end
	end
	-- quadros de grupo da Engenhoca (Grupo.lua): mesmos cliques
	for _, f in ipairs(Clicks.extraFrames or {}) do Add(f) end
	return list
end

-- Põe os atributos num quadro do jogo guardando o valor original; o que
-- não está mais na lista volta ao original.
local function SetTracked(f, attrs)
	local t = touched[f]
	if not t then
		t = {}
		touched[f] = t
	end
	for name, orig in pairs(t) do
		if attrs[name] == nil then
			local v = (orig ~= NONE) and orig or nil
			if f:GetAttribute(name) ~= v then f:SetAttribute(name, v) end
			t[name] = nil
		end
	end
	for name, v in pairs(attrs) do
		if t[name] == nil then
			local o = f:GetAttribute(name)
			t[name] = (o == nil) and NONE or o
		end
		if f:GetAttribute(name) ~= v then f:SetAttribute(name, v) end
	end
end

local function SetOverlayAttrs(o, attrs)
	local set = overSet[o] or {}
	overSet[o] = set
	for name in pairs(set) do
		if attrs[name] == nil then
			o:SetAttribute(name, nil)
			set[name] = nil
		end
	end
	for name, v in pairs(attrs) do
		if o:GetAttribute(name) ~= v then o:SetAttribute(name, v) end
		set[name] = true
	end
end

local function OverlayEnter(self)
	local u = SecureButton_GetUnit and SecureButton_GetUnit(self) or nil
	if type(u) == "string" and UnitExists(u) then
		GameTooltip_SetDefaultAnchor(GameTooltip, self)
		pcall(GameTooltip.SetUnit, GameTooltip, u)
		GameTooltip:Show()
	end
end

local function NewButton(f)
	local ok, b = pcall(CreateFrame, "Button", nil, f, "SecureUnitButtonTemplate")
	if not ok or not b then return nil end
	b:RegisterForClicks("AnyUp")
	b:SetAttribute("useOnKeyDown", false) -- age no "soltar" do clique
	b:SetAttribute("useparent-unit", true)
	b:SetScript("OnEnter", OverlayEnter)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

-- botão dos seus cliques em cima de uma peça do quadro, inteiro sobre ela
local function Cover(o, f, r)
	o:ClearAllPoints()
	o:SetAllPoints(r)
	o:SetFrameLevel(math.max(f:GetFrameLevel(), r.GetFrameLevel and r:GetFrameLevel() or 0) + 5)
	o:Show()
end

local function Overlay(f, bar)
	local o = overlays[f]
	if not o then
		o = NewButton(f)
		if not o then return nil end
		overlays[f] = o
	end
	Cover(o, f, bar)
	return o
end

-- área do clique: a barra de vida e, além das bordas dela, o nome (em
-- cima) e a mana (embaixo). O botão continua preso só na barra.
local function SetGrow(o, f, bar)
	local up, down = Grow(f, bar)
	if o.tioUp ~= up or o.tioDown ~= down then
		o:SetHitRectInsets(0, 0, -up, -down)
		o.tioUp, o.tioDown = up, down
	end
	return up, down
end

local function ApplyUnitFrame(f, on, c)
	local name = FrameName(f)
	if not on then
		if overlays[f] then overlays[f]:Hide() end
		if touched[f] then SetTracked(f, {}) end
		return
	end
	local bar = f.clickRegion or HealthBarOf(f)
	local o = bar and Overlay(f, bar)
	if o then
		local unit = f:GetAttribute("unit")
		if type(unit) ~= "string" or IsSecret(unit) then unit = nil end
		SetOverlayAttrs(o, Attrs(c, unit, true))
		local up, down = 0, 0
		if not f.clickRegion then up, down = SetGrow(o, f, bar) end
		if touched[f] then SetTracked(f, {}) end
		report[#report + 1] = name .. ": " .. DebugName(bar)
			.. ((up > 0 or down > 0) and (" (+%d em cima, +%d embaixo)"):format(up, down) or "")
	else
		-- não achei a barra: o quadro inteiro recebe os cliques
		SetTracked(f, Attrs(c, nil, false))
		report[#report + 1] = name .. ": " .. L.DIAG_NO_BAR
	end
end

local Schedule

local function Hook()
	if hooked then return end
	hooked = true
	if hooksecurefunc and _G.CompactUnitFrame_SetUpFrame then
		hooksecurefunc("CompactUnitFrame_SetUpFrame", function() Schedule() end)
	end
end

-- Aplica tudo. Devolve false se ficou para depois do combate.
function Clicks.Apply()
	local db = NS.db
	if not db then return false end
	if InCombat() then
		pending = true
		return false
	end
	pending = false
	wipe(report)
	local on = db.clicks.enabled and true or false
	local c = Clicks.Char()
	for _, f in ipairs(UnitFrames()) do
		local ok, err = pcall(ApplyUnitFrame, f, on, c)
		if not ok then report[#report + 1] = FrameName(f) .. ": " .. tostring(err) end
	end
	local n = 0
	local attrs = on and Attrs(c, nil, false) or {}
	for _, f in ipairs(CompactFrames()) do
		if pcall(SetTracked, f, attrs) then n = n + 1 end
	end
	report.compact = n
	Hook()
	return true
end

Schedule = function()
	if scheduled or not (C_Timer and C_Timer.After) then return end
	scheduled = true
	C_Timer.After(0.3, function()
		scheduled = false
		if InCombat() then pending = true else Clicks.Apply() end
	end)
end

-- outro módulo pede os cliques num quadro dele (aplica fora de combate)
function Clicks.AddUnitFrame(f)
	if type(f) ~= "table" then return end
	Clicks.unitExtra = Clicks.unitExtra or {}
	for _, x in ipairs(Clicks.unitExtra) do if x == f then return end end
	Clicks.unitExtra[#Clicks.unitExtra + 1] = f
	if Schedule then Schedule() end
end

function Clicks.Changed()
	if not Clicks.Apply() then NS.Print(L.MSG_COMBAT) end
	NS.Refresh()
end

function Clicks.Set(side, click, b)
	Clicks.Char()[side][click] = b
	Clicks.Changed()
end

function Clicks.IsPending() return pending end

------------------------------------------------------------------------
-- Sugestão da classe
------------------------------------------------------------------------
-- Em cada clique, a primeira magia da lista que o personagem conhece
-- (pelo nome o jogo usa o grau mais alto). Rodinha = dissipar.
local HELP_SUGGEST = {
	SHAMAN = {
		["1"] = { 8004, 331 },          -- Onda Curativa Menor (ou Onda Curativa)
		["2"] = { 331 },                -- Onda Curativa
		["shift-1"] = { 61295, 974 },   -- Contracorrente (ou Escudo da Terra)
		["shift-2"] = { 1064 },         -- Cura Encadeada
		["ctrl-1"] = { 974 },           -- Escudo da Terra
		["3"] = { 51886, 526 },         -- Purificar Espírito / Curar Toxinas
		["ctrl-2"] = { 2870 },          -- Curar Doença
	},
	PRIEST = {
		["1"] = { 2061, 2050 },         -- Cura Relâmpago (ou Cura Inferior)
		["2"] = { 2060, 2054, 2050 },   -- Cura Maior / Cura / Cura Inferior
		["shift-1"] = { 139 },          -- Renovar
		["shift-2"] = { 17 },           -- Palavra de Poder: Escudo
		["ctrl-1"] = { 33076, 47540 },  -- Prece da Recomposição / Penitência
		["3"] = { 527 },                -- Dissipar Magia / Purificar
		["ctrl-2"] = { 552, 528 },      -- Suprimir Doença / Curar Doença
	},
	PALADIN = {
		["1"] = { 19750, 635 },         -- Clarão de Luz (ou Luz Sagrada)
		["2"] = { 635 },                -- Luz Sagrada
		["shift-1"] = { 20473 },        -- Choque Sagrado
		["ctrl-1"] = { 633 },           -- Impor as Mãos
		["3"] = { 4987, 1152 },         -- Purificação (Cleanse / Purify)
	},
	DRUID = {
		["1"] = { 774 },                -- Rejuvenescer
		["2"] = { 5185 },               -- Toque de Cura
		["shift-1"] = { 8936 },         -- Recrescimento
		["shift-2"] = { 48438, 33763 }, -- Crescimento Selvagem / Flor da Vida
		["ctrl-1"] = { 18562 },         -- Recuperação Rápida
		["3"] = { 88423, 2782 },        -- Cura da Natureza / Remover Maldição
		["ctrl-2"] = { 2893, 8946 },    -- Suprimir Veneno / Curar Veneno
	},
	MAGE = { ["3"] = { 475 } },          -- Remover Maldição
	MONK = { ["1"] = { 116670 }, ["3"] = { 115450 } },
	EVOKER = { ["1"] = { 355913 }, ["3"] = { 365585, 360823 } },
}

-- Tirar buff do inimigo
local HARM_SUGGEST = {
	SHAMAN = { 8012, 370 },   -- Expurgar
	PRIEST = { 527, 988 },    -- Dissipar Magia
	HUNTER = { 19801 },       -- Tiro Tranquilizante
	MAGE = { 30449 },         -- Roubar Feitiço
}

local function FirstKnown(ids)
	for _, id in ipairs(ids or {}) do
		local name = Knows(id) and SpellName(id)
		if name then return { kind = "spell", spell = name, id = id } end
	end
end

function Clicks.HasSuggest(side)
	if side == "harm" then return true end
	return HELP_SUGGEST[MyClass() or ""] ~= nil
end

function Clicks.Suggest(side)
	local c = Clicks.Char()
	local out, n = {}, 0
	if side == "help" then
		local list = HELP_SUGGEST[MyClass() or ""]
		if not list then
			NS.Print(L.MSG_NO_SUGGEST)
			return 0
		end
		for click, ids in pairs(list) do
			local b = FirstKnown(ids)
			if b then
				out[click] = b
				n = n + 1
			end
		end
		-- nos quadros de raide (sem foto) selecionar e menu ficam no Alt
		out["alt-1"] = { kind = "target" }
		out["alt-2"] = { kind = "menu" }
	else
		out["2"] = { kind = "marker", mark = 8 }       -- caveira
		out["shift-2"] = { kind = "marker", mark = 7 } -- X
		out["3"] = { kind = "marker", mark = 0 }       -- tirar
		n = 3
		local b = FirstKnown(HARM_SUGGEST[MyClass() or ""])
		if b then
			out["shift-1"] = b
			n = n + 1
		end
	end
	c[side] = out
	NS.Print(string.format(L.MSG_SUGGESTED, n))
	Clicks.Changed()
	return n
end

function Clicks.ClearSide(side)
	Clicks.Char()[side] = {}
	Clicks.Changed()
end

------------------------------------------------------------------------
-- Cliques do sistema do próprio jogo (Grimório): trazer para cá
------------------------------------------------------------------------
local function NativeList()
	local cb = C_ClickBindings
	if not (cb and cb.GetProfileInfo) then return {} end
	local ok, list = pcall(cb.GetProfileInfo)
	if not ok or type(list) ~= "table" then return {} end
	local T = Enum and Enum.ClickBindingType or {}
	local SPELL, MACRO = T.Spell or 1, T.Macro or 2
	local out = {}
	for _, e in ipairs(list) do
		if type(e) == "table" and (e.type == SPELL or e.type == MACRO) then out[#out + 1] = e end
	end
	return out
end
Clicks.NativeList = NativeList

local NATIVE_BUTTON = { LeftButton = "1", RightButton = "2", MiddleButton = "3" }

local function NativeClick(e)
	local n = NATIVE_BUTTON[e.button]
	if not n then return nil end
	local mods = ""
	local cb = C_ClickBindings
	if cb.GetStringFromModifiers and type(e.modifiers) == "number" and e.modifiers ~= 0 then
		local ok, s = pcall(cb.GetStringFromModifiers, e.modifiers)
		if not ok or type(s) ~= "string" then return nil end
		mods = s:lower():gsub("%-$", "")
	end
	if mods:find("[^%a]") then return nil end -- combinação (Shift + Ctrl...): fica de fora
	local click = (mods ~= "" and (mods .. "-") or "") .. n
	for _, k in ipairs(CLICKS) do
		if k == click then return click end
	end
end

function Clicks.ImportNative()
	local list = NativeList()
	local c = Clicks.Char()
	local T = Enum and Enum.ClickBindingType or {}
	local SPELL = T.Spell or 1
	local n, skipped = 0, 0
	for _, e in ipairs(list) do
		local click = NativeClick(e)
		local name = (e.type == SPELL) and SpellName(e.actionID) or nil
		if click and name then
			c.help[click] = { kind = "spell", spell = name, id = e.actionID }
			n = n + 1
		else
			skipped = skipped + 1
		end
	end
	local msg = string.format(L.MSG_NATIVE, n)
	if skipped > 0 then msg = msg .. string.format(L.MSG_NATIVE_SKIP, skipped) end
	NS.Print(msg)
	local cb = C_ClickBindings
	local cleared = cb.ResetCurrentProfile and pcall(cb.ResetCurrentProfile)
	if not cleared or #NativeList() > 0 then NS.Print(L.MSG_NATIVE_MANUAL) end
	Clicks.Changed()
end

------------------------------------------------------------------------
-- Textos de cada clique / ação
------------------------------------------------------------------------
function Clicks.ClickLabel(click)
	local mod, n = click:match("^(.-)(%d)$")
	local btn = L["CLICK_" .. n]
	if mod == "" then return btn end
	local m = mod:gsub("%-$", "")
	return m:sub(1, 1):upper() .. m:sub(2) .. " + " .. btn
end

-- ícone, texto, é ícone de magia (para recortar a borda)
function Clicks.Describe(b)
	if type(b) ~= "table" then return nil end
	if b.kind == "spell" then
		return SpellIcon(b.id) or SpellIcon(b.spell) or ICON_UNKNOWN, b.spell or "?", true
	elseif b.kind == "target" then
		return ICON_TARGET, L.ACT_TARGET, true
	elseif b.kind == "menu" then
		return ICON_MENU, L.ACT_MENU, true
	elseif b.kind == "marker" then
		local m = tonumber(b.mark) or 0
		if m > 0 then return MarkIcon(m), _G["RAID_TARGET_" .. m] or ("#" .. m), false end
		return ICON_CLEAR, L.ACT_CLEAR, false
	end
end

local function DefaultText(click)
	if click == "1" then return L.DEF_TARGET end
	if click == "2" then return L.DEF_MENU end
	return L.DEF_NONE
end

-- Nome e número da magia que está no cursor (arrastada do Grimório)
local function CursorSpell()
	local kind, a, b, c = GetCursorInfo()
	if kind ~= "spell" then return nil end
	local id = c or (type(b) == "number" and b) or nil
	local name = SpellName(id)
	if not name and type(a) == "number" and C_SpellBook and C_SpellBook.GetSpellBookItemName then
		local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or b
		local ok, n = pcall(C_SpellBook.GetSpellBookItemName, a, bank)
		if ok and type(n) == "string" then name = n end
	end
	ClearCursor()
	return name, id
end

------------------------------------------------------------------------
-- Lista para escolher (magia, ação ou marcação)
------------------------------------------------------------------------
local picker
local PICK_ROWS, PICK_ROW_H = 11, 24
local items, filtered, offset = {}, {}, 0

local function SideColor(side) return side == "harm" and C.enemy or C.ally end

local function Same(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == nil and b == nil end
	return a.kind == b.kind and a.spell == b.spell and (tonumber(a.mark) or 0) == (tonumber(b.mark) or 0)
end

local function RenderPicker()
	local cur = Clicks.Get(picker.side, picker.click)
	for i, row in ipairs(picker.rows) do
		local it = filtered[offset + i]
		if it then
			row.item = it
			row.icon:SetTexture(it.icon)
			row.icon:SetShown(it.icon ~= nil)
			if it.crop then row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) else row.icon:SetTexCoord(0, 1, 0, 1) end
			row.label:SetText(it.label)
			row.tag:SetText(it.tag or "")
			local sel = Same(cur, it.binding)
			row.sel:SetShown(sel)
			local c = sel and C.gold or (it.binding and C.text or C.muted)
			row.label:SetTextColor(c[1], c[2], c[3])
			row:Show()
		else
			row.item = nil
			row:Hide()
		end
	end
	local total = #filtered
	local track = picker.track
	if total > PICK_ROWS then
		local h = track:GetHeight()
		local th = math.max(20, h * PICK_ROWS / total)
		picker.thumb:SetHeight(th)
		picker.thumb:ClearAllPoints()
		picker.thumb:SetPoint("TOP", track, "TOP", 0, -(h - th) * offset / (total - PICK_ROWS))
		picker.thumb:Show()
		track:Show()
	else
		picker.thumb:Hide()
		track:Hide()
	end
	picker.empty:SetShown(total == 0)
end

local function FilterPicker()
	local q = (picker.search:GetText() or ""):lower()
	picker.placeholder:SetShown(q == "")
	filtered = {}
	for _, it in ipairs(items) do
		if q == "" or it.label:lower():find(q, 1, true) then filtered[#filtered + 1] = it end
	end
	offset = 0
	RenderPicker()
end

local function BuildPicker()
	picker = CreateFrame("Frame", "EngenhocaPicker", UIParent)
	picker:SetSize(310, 92 + PICK_ROWS * PICK_ROW_H)
	picker:SetFrameStrata("FULLSCREEN_DIALOG")
	picker:SetClampedToScreen(true)
	picker:EnableMouse(true)
	picker:Hide()
	UI.Shadow(picker)
	UI.Box(picker, C.gold, C.bg)
	tinsert(UISpecialFrames, "EngenhocaPicker")

	picker.title = UI.Label(picker, "", "GameFontNormal")
	picker.title:SetPoint("TOPLEFT", 14, -12)
	local close = UI.CloseButton(picker, 22)
	close:SetPoint("TOPRIGHT", -8, -8)
	close:SetScript("OnClick", function() picker:Hide() end)

	local box = CreateFrame("Frame", nil, picker)
	box:SetPoint("TOPLEFT", 12, -36)
	box:SetPoint("TOPRIGHT", -12, -36)
	box:SetHeight(24)
	UI.Box(box, C.line, C.inset)
	local eb = CreateFrame("EditBox", nil, box)
	eb:SetPoint("TOPLEFT", 8, 0)
	eb:SetPoint("BOTTOMRIGHT", -8, 0)
	eb:SetAutoFocus(false)
	eb:SetFontObject("GameFontHighlight")
	eb:SetScript("OnTextChanged", FilterPicker)
	eb:SetScript("OnEscapePressed", function() picker:Hide() end)
	eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	picker.search = eb
	picker.placeholder = UI.Label(box, L.SEARCH, "GameFontHighlight", C.muted)
	picker.placeholder:SetPoint("LEFT", 8, 0)

	picker.rows = {}
	for i = 1, PICK_ROWS do
		local r = CreateFrame("Button", nil, picker)
		r:SetHeight(PICK_ROW_H - 2)
		r:SetPoint("TOPLEFT", 12, -68 - (i - 1) * PICK_ROW_H)
		r:SetPoint("TOPRIGHT", -20, -68 - (i - 1) * PICK_ROW_H)
		r.sel = UI.Tex(r, "BACKGROUND", C.panel)
		r.sel:SetAllPoints()
		local hl = r:CreateTexture(nil, "HIGHLIGHT")
		hl:SetTexture(NS.FLAT)
		hl:SetVertexColor(1, 1, 1, 0.07)
		hl:SetAllPoints()
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(18, 18)
		r.icon:SetPoint("LEFT", 4, 0)
		r.label = UI.Label(r, "")
		r.label:SetPoint("LEFT", 30, 0)
		r.label:SetPoint("RIGHT", -64, 0)
		r.label:SetWordWrap(false)
		r.tag = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
		r.tag:SetPoint("RIGHT", -6, 0)
		r.tag:SetJustifyH("RIGHT")
		r:SetScript("OnClick", function(self)
			if not self.item then return end
			Clicks.Set(picker.side, picker.click, self.item.binding)
			picker:Hide()
		end)
		picker.rows[i] = r
	end

	picker.track = UI.Tex(picker, "ARTWORK", C.inset)
	picker.track:SetWidth(4)
	picker.track:SetPoint("TOPRIGHT", -10, -68)
	picker.track:SetHeight(PICK_ROWS * PICK_ROW_H - 2)
	picker.thumb = UI.Tex(picker, "OVERLAY", C.dim)
	picker.thumb:SetWidth(4)

	picker.empty = UI.Label(picker, L.PICK_EMPTY, "GameFontHighlight", C.muted)
	picker.empty:SetPoint("TOP", 0, -96)

	local hint = UI.Label(picker, L.PICK_HINT, "GameFontHighlightSmall", C.muted)
	hint:SetPoint("BOTTOMLEFT", 14, 10)
	hint:SetPoint("RIGHT", picker, "RIGHT", -14, 0)

	picker:EnableMouseWheel(true)
	picker:SetScript("OnMouseWheel", function(_, delta)
		local maxOff = math.max(0, #filtered - PICK_ROWS)
		offset = math.min(maxOff, math.max(0, offset - delta * 3))
		RenderPicker()
	end)
end

function Clicks.OpenPicker(anchor, side, click)
	if not picker then BuildPicker() end
	picker.side, picker.click = side, click
	local col = SideColor(side)
	picker.title:SetText(Clicks.ClickLabel(click) .. "  ·  " .. (side == "harm" and L.ENEMIES or L.ALLIES))
	picker.title:SetTextColor(col[1], col[2], col[3])
	UI.Paint(picker.edge, col)

	items = {}
	local function Add(label, icon, crop, tag, binding)
		items[#items + 1] = { label = label, icon = icon, crop = crop, tag = tag, binding = binding }
	end
	Add(DefaultText(click), nil, false, L.TAG_DEFAULT, nil)
	Add(L.ACT_TARGET, ICON_TARGET, true, L.TAG_ACTION, { kind = "target" })
	Add(L.ACT_MENU, ICON_MENU, true, L.TAG_ACTION, { kind = "menu" })
	if side == "harm" then
		for m = 8, 1, -1 do
			Add(_G["RAID_TARGET_" .. m] or ("#" .. m), MarkIcon(m), false, L.TAG_MARK, { kind = "marker", mark = m })
		end
		Add(L.ACT_CLEAR, ICON_CLEAR, false, L.TAG_MARK, { kind = "marker", mark = 0 })
	end
	for _, s in ipairs(Clicks.Spells(side)) do
		Add(s.name, s.icon or ICON_UNKNOWN, true, L.TAG_SPELL, { kind = "spell", spell = s.name, id = s.id })
	end

	picker:ClearAllPoints()
	picker:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 10, 8)
	picker.search:SetText("")
	FilterPicker()
	picker:Show()
	picker:Raise()
	picker.search:SetFocus()
end

NS.OnMenuHide = function()
	if picker then picker:Hide() end
end

------------------------------------------------------------------------
-- Aba "Cliques"
------------------------------------------------------------------------
local MOD_LABEL = { shift = "Shift", ctrl = "Ctrl", alt = "Alt" }
local ROW_H = 30

local function CountSide(side)
	local n = 0
	for _, b in pairs(Clicks.Char()[side]) do
		if type(b) == "table" and b.kind then n = n + 1 end
	end
	return n
end

NS.AddGroup({ key = "actions", order = 30, title = L.GROUP_ACTIONS, sub = L.GROUP_ACTIONS_SUB,
	icon = "Interface\\Icons\\Spell_Holy_FlashHeal" })
NS.AddPage({
	key = "clicks", order = 30.1, title = L.CLICKS_TAB, sub = L.CLICKS_SUB, group = "actions", short = L.CLICKS_TAB,
	icon = "Interface\\Icons\\Spell_Holy_FlashHeal", desc = L.CLICKS_DESC,
	build = function(body, f)
		local db = NS.db
		local side = "help"
		local track = UI.track

		NS.HeaderSwitch(f, function() return db.clicks.enabled end, function(v)
			db.clicks.enabled = v and true or false
			Clicks.Changed()
		end)

		-- Aliados | Inimigos (um controle só, com o número de cliques em uso)
		local seg = CreateFrame("Frame", nil, body)
		seg:SetSize(348, 34)
		seg:SetPoint("TOPLEFT", 0, 0)
		UI.Box(seg, C.line, C.inset)
		local function Seg(key, text, x)
			local b = UI.Button(seg, 170, 30, "", "flat")
			b:SetPoint("TOPLEFT", x, -2)
			b.dot = UI.Tex(b, "ARTWORK", SideColor(key))
			b.dot:SetSize(8, 8)
			b.dot:SetPoint("LEFT", 16, 0)
			pcall(b.dot.SetRotation, b.dot, math.rad(45))
			b.text:ClearAllPoints()
			b.text:SetPoint("LEFT", b.dot, "RIGHT", 10, 0)
			b.text:SetText(text)
			b.count = UI.Label(b, "", "GameFontHighlightSmall", C.muted)
			b.count:SetPoint("RIGHT", -14, 0)
			b:SetScript("OnClick", function()
				side = key
				if picker then picker:Hide() end
				NS.Refresh()
			end)
			b.Update = function()
				local sel = side == key
				local col = SideColor(key)
				if sel then
					UI.Paint(b.edge, col, 0.8)
					b.fill:SetVertexColor(col[1] * 0.2, col[2] * 0.2, col[3] * 0.2, 1)
				else
					UI.Paint(b.edge, C.inset)
					UI.Paint(b.fill, C.inset)
				end
				local tc = sel and col or C.muted
				b.text:SetTextColor(tc[1], tc[2], tc[3])
				b.dot:SetAlpha(sel and 1 or 0.45)
				local n = CountSide(key)
				b.count:SetText(n > 0 and string.format(L.IN_USE, n) or "")
			end
			track[#track + 1] = b
		end
		Seg("help", L.ALLIES, 2)
		Seg("harm", L.ENEMIES, 176)

		-- aliado morto: o clique de cura ressuscita
		UI.Check(body, L.CLICK_RES, function() return db.clicks.res ~= false end, function(v)
			db.clicks.res = v and true or false
			Clicks.Changed()
		end, L.CLICK_RES_DESC):SetPoint("TOPLEFT", 368, -2)

		local hint = UI.Label(body, "", "GameFontHighlightSmall", C.muted)
		hint:SetPoint("TOPLEFT", 2, -46)
		hint:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		hint:SetWordWrap(false)

		-- lista de cliques num cartão, linhas alternadas
		local list = UI.Card(body)
		list:SetPoint("TOPLEFT", 0, -68)
		list:SetPoint("RIGHT", body, "RIGHT", -(NS.PREV_W + 12), 0)
		list:SetHeight(#CLICKS * ROW_H + 8)

		-- Exemplo: um quadro de grupo de mentira. Clicar nele (com Shift, Ctrl ou
		-- Alt também) mostra o que aquele clique faria, sem lançar nada.
		local pv = UI.Preview(body, true)
		pv:SetPoint("TOPRIGHT", 0, -68)
		pv:SetHeight(#CLICKS * ROW_H + 8)
		local unit = CreateFrame("Button", nil, pv)
		unit:SetSize(NS.PREV_W - 30, 38)
		unit:SetPoint("TOP", 0, -26)
		unit:RegisterForClicks("AnyUp")
		UI.Box(unit, C.line, { 0.02, 0.02, 0.02, 1 })
		local hp = UI.Tex(unit, "ARTWORK")
		hp:SetPoint("TOPLEFT", 2, -2)
		hp:SetPoint("BOTTOMLEFT", 2, 2)
		hp:SetWidth((NS.PREV_W - 34) * 0.8)
		local who = UI.Label(unit, "", "GameFontHighlight", C.white)
		who:SetPoint("LEFT", 8, 0)
		local hl = UI.Tex(unit, "HIGHLIGHT", { 1, 1, 1, 0.08 })
		hl:SetAllPoints()
		local flash = UI.Tex(unit, "OVERLAY", { 1, 1, 1, 0 })
		flash:SetAllPoints()
		local try = UI.Label(pv, L.PV_CLICK_TRY, "GameFontHighlightSmall", C.muted)
		try:SetPoint("TOPLEFT", unit, "BOTTOMLEFT", 0, -8)
		try:SetPoint("RIGHT", unit, "RIGHT", 0, 0)
		try:SetSpacing(2)
		local combo = UI.Label(pv, "", "GameFontNormal", C.gold)
		combo:SetPoint("TOP", try, "BOTTOM", 0, -18)
		combo:SetJustifyH("CENTER")
		local actIcon = pv:CreateTexture(nil, "ARTWORK")
		actIcon:SetSize(26, 26)
		actIcon:SetPoint("TOP", combo, "BOTTOM", 0, -8)
		local act = UI.Label(pv, "", "GameFontHighlight", C.text)
		act:SetPoint("TOP", actIcon, "BOTTOM", 0, -6)
		act:SetPoint("LEFT", pv, "LEFT", 8, 0)
		act:SetPoint("RIGHT", pv, "RIGHT", -8, 0)
		act:SetJustifyH("CENTER")
		local flashT = 0
		unit:SetScript("OnUpdate", function(_, e)
			if flashT > 0 then
				flashT = math.max(0, flashT - e)
				flash:SetVertexColor(1, 1, 1, flashT * 0.5)
			end
		end)
		unit:SetScript("OnClick", function(_, mouse)
			local n = mouse == "LeftButton" and "1" or mouse == "RightButton" and "2" or mouse == "MiddleButton" and "3"
			if not n then return end
			local mod = IsShiftKeyDown() and "shift-" or IsControlKeyDown() and "ctrl-" or IsAltKeyDown() and "alt-" or ""
			local click = mod .. n
			flashT = 0.5
			combo:SetText(Clicks.ClickLabel(click))
			local used = false
			for _, c in ipairs(CLICKS) do if c == click then used = true end end
			local icon, text, crop
			if not db.clicks.enabled then
				text = L.CLICKS_OFF
			elseif not used then
				text = L.PV_CLICK_UNUSED
			else
				icon, text, crop = Clicks.Describe(Clicks.Get(side, click))
				text = text or DefaultText(click)
			end
			actIcon:SetShown(icon and true or false)
			if icon then
				actIcon:SetTexture(icon)
				if crop then actIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92) else actIcon:SetTexCoord(0, 1, 0, 1) end
			end
			act:ClearAllPoints()
			act:SetPoint("TOP", icon and actIcon or combo, "BOTTOM", 0, -6)
			act:SetPoint("LEFT", pv, "LEFT", 8, 0)
			act:SetPoint("RIGHT", pv, "RIGHT", -8, 0)
			act:SetText(text)
		end)
		track[#track + 1] = {
			Update = function()
				local col = SideColor(side)
				hp:SetVertexColor(col[1] * 0.7, col[2] * 0.7, col[3] * 0.7, 1)
				who:SetText(side == "harm" and L.PV_FOE or L.PV_FRIEND)
				combo:SetText("")
				act:SetText("")
				actIcon:Hide()
			end,
		}

		for i, click in ipairs(CLICKS) do
			local row = CreateFrame("Frame", nil, list)
			row:SetPoint("TOPLEFT", 1, -4 - (i - 1) * ROW_H)
			row:SetPoint("RIGHT", list, "RIGHT", -1, 0)
			row:SetHeight(ROW_H)
			if i % 2 == 0 then
				local stripe = UI.Tex(row, "BACKGROUND", { 1, 1, 1, 0.025 })
				stripe:SetAllPoints()
			end

			local mod, n = click:match("^(.-)(%d)$")
			local btnName = UI.Label(row, L["CLICK_" .. n], "GameFontHighlight")
			if mod ~= "" then
				local key = UI.KeyCap(row, MOD_LABEL[mod:gsub("%-$", "")] or mod)
				key:SetPoint("LEFT", 14, 0)
				local plus = UI.Label(row, "+", "GameFontHighlightSmall", C.muted)
				plus:SetPoint("LEFT", key, "RIGHT", 6, 0)
				btnName:SetPoint("LEFT", plus, "RIGHT", 6, 0)
			else
				btnName:SetPoint("LEFT", 14, 0)
			end

			local slot = UI.Button(row, 10, 24, "", "flat")
			slot:SetPoint("LEFT", 186, 0)
			slot:SetPoint("RIGHT", -10, 0)
			slot:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			slot.iconBg = UI.Tex(slot, "ARTWORK", { 0, 0, 0, 1 })
			slot.iconBg:SetSize(20, 20)
			slot.iconBg:SetPoint("LEFT", 2, 0)
			slot.icon = slot:CreateTexture(nil, "ARTWORK", nil, 1)
			slot.icon:SetPoint("TOPLEFT", slot.iconBg, "TOPLEFT", 1, -1)
			slot.icon:SetPoint("BOTTOMRIGHT", slot.iconBg, "BOTTOMRIGHT", -1, 1)
			slot.text:ClearAllPoints()
			slot.text:SetPoint("LEFT", 32, 0)
			slot.text:SetPoint("RIGHT", -26, 0)
			slot.text:SetJustifyH("LEFT")
			slot.text:SetWordWrap(false)
			local x = UI.CloseButton(slot, 18)
			x:SetPoint("RIGHT", -3, 0)
			x:SetScript("OnClick", function() Clicks.Set(side, click, nil) end)
			slot.clear = x

			local function Drop()
				local name, id = CursorSpell()
				if name then Clicks.Set(side, click, { kind = "spell", spell = name, id = id }) end
			end
			slot:SetScript("OnReceiveDrag", Drop)
			slot:SetScript("OnClick", function(self, mouse)
				if GetCursorInfo() == "spell" then
					Drop()
				elseif mouse == "RightButton" then
					Clicks.Set(side, click, nil)
				else
					Clicks.OpenPicker(self, side, click)
				end
			end)
			slot:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:AddLine(Clicks.ClickLabel(click), C.gold[1], C.gold[2], C.gold[3])
				GameTooltip:AddLine(L.SLOT_TT1, 1, 1, 1)
				GameTooltip:AddLine(L.SLOT_TT2, C.muted[1], C.muted[2], C.muted[3])
				GameTooltip:AddLine(L.SLOT_TT3, C.muted[1], C.muted[2], C.muted[3])
				GameTooltip:Show()
			end)
			slot:SetScript("OnLeave", function() GameTooltip:Hide() end)

			slot.Update = function()
				local b = Clicks.Get(side, click)
				local icon, text, crop = Clicks.Describe(b)
				local col = SideColor(side)
				if icon then
					slot.icon:SetTexture(icon)
					if crop then slot.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) else slot.icon:SetTexCoord(0, 1, 0, 1) end
					slot.icon:Show()
					slot.iconBg:Show()
					slot.text:SetText(text)
					slot.text:SetTextColor(C.text[1], C.text[2], C.text[3])
					UI.Paint(slot.edge, col, 0.55)
					slot.fill:SetVertexColor(col[1] * 0.12, col[2] * 0.12, col[3] * 0.12, 1)
					slot.clear:Show()
				else
					slot.icon:Hide()
					slot.iconBg:Hide()
					slot.text:SetText(DefaultText(click))
					slot.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
					UI.Paint(slot.edge, C.line)
					UI.Paint(slot.fill, C.inset)
					slot.clear:Hide()
				end
			end
			track[#track + 1] = slot
		end

		-- rodapé (preso embaixo): sugestão, limpar, aviso
		local sug = UI.Button(body, 200, 28, L.BTN_SUGGEST, "primary")
		sug:SetPoint("BOTTOMLEFT", 0, 0)
		sug:SetScript("OnClick", function()
			NS.Confirm(side == "harm" and L.SUGGEST_HARM or L.SUGGEST_HELP, function() Clicks.Suggest(side) end)
		end)
		local clr = UI.Button(body, 120, 28, L.BTN_CLEAR)
		clr:SetPoint("LEFT", sug, "RIGHT", 8, 0)
		clr:SetScript("OnClick", function()
			NS.Confirm(string.format(L.CLEAR_CONFIRM, side == "harm" and L.ENEMIES or L.ALLIES),
				function() Clicks.ClearSide(side) end)
		end)
		local status = UI.Label(body, "", "GameFontHighlightSmall", C.warn)
		status:SetPoint("LEFT", clr, "RIGHT", 12, 0)
		status:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		status:SetJustifyH("RIGHT")

		-- cliques no sistema do próprio jogo
		local native = UI.Label(body, "", "GameFontHighlightSmall", C.warn)
		native:SetPoint("BOTTOMLEFT", 2, 40)
		native:SetPoint("RIGHT", body, "RIGHT", -176, 0)
		local imp = UI.Button(body, 166, 24, L.BTN_NATIVE)
		imp:SetPoint("BOTTOMRIGHT", 0, 36)
		imp:SetScript("OnClick", function() Clicks.ImportNative() end)

		track[#track + 1] = {
			Update = function()
				hint:SetText(side == "harm" and L.HINT_HARM or L.HINT_HELP)
				sug:SetShown(Clicks.HasSuggest(side))
				status:SetText(pending and L.PENDING or (not db.clicks.enabled and L.CLICKS_OFF or ""))
				local nn = #NativeList()
				native:SetText(nn > 0 and string.format(L.NATIVE_FOUND, nn) or "")
				imp:SetShown(nn > 0)
			end,
		}
	end,
})

StaticPopupDialogs["ENGENHOCA_CONFIRM"] = {
	text = "%s",
	button1 = YES or "Sim",
	button2 = NO or "Não",
	OnAccept = function(_, data) if type(data) == "function" then data() end end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

------------------------------------------------------------------------
-- Eventos e diagnóstico
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
pcall(ev.RegisterEvent, ev, "PLAYER_TARGET_CHANGED")
pcall(ev.RegisterEvent, ev, "PLAYER_FOCUS_CHANGED")
ev:SetScript("OnEvent", function(_, event)
	if not NS.db then return end
	if event == "PLAYER_TARGET_CHANGED" or event == "PLAYER_FOCUS_CHANGED" then
		if InCombat() then return end
		local f = event == "PLAYER_TARGET_CHANGED" and _G.TargetFrame or _G.FocusFrame
		local o = f and overlays[f]
		local bar = o and o:IsShown() and HealthBarOf(f)
		if bar then
			-- (o quadro aparece neste mesmo instante: mede no próximo)
			if C_Timer and C_Timer.After then
				C_Timer.After(0, function() if not InCombat() then SetGrow(o, f, bar) end end)
			else
				SetGrow(o, f, bar)
			end
		end
		return
	end
	if event == "PLAYER_REGEN_ENABLED" then
		if pending then
			Clicks.Apply()
			NS.Refresh()
		end
	else
		Schedule()
	end
end)

NS.OnLogin = function()
	Clicks.Apply()
	-- alguns quadros do jogo terminam de se montar um pouco depois
	if C_Timer and C_Timer.After then C_Timer.After(3, Schedule) end
end

local function Report()
	if not Clicks.Apply() then
		NS.Print(L.MSG_COMBAT)
		return
	end
	NS.Print(L.DIAG_TITLE)
	for _, line in ipairs(report) do print("   " .. line) end
	print("   " .. string.format(L.DIAG_COMPACT, report.compact or 0))
	print("   " .. string.format(L.DIAG_NATIVE, #NativeList()))
end

NS.Slash = NS.Slash or {}
NS.Slash.cliques = Report
NS.Slash.clicks = Report
