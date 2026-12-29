-- Engenhoca - Modelos de Interface (HUD)
-- 4 layouts temáticos completos e visualmente distintos (+ Padrão do jogo):
--   1. Diablo         : 2 orbes góticos laterais + bandeja de ferro + Escudo de Energia (absorção) + XP + Alvo
--   2. Esfera Dividida: 1 esfera central dividida (Vida à esq / Recurso à dir) + 12 skills 6x2 + painel Interface/Alvo
--   3. Elden / Souls  : medalhão rúnico + barras horizontais finas com rastro dourado de dano (sem orbes)
--   4. Tático (MMO)   : deck moderno vidro escuro + ouro (Você · Ouro/Durab./Combate · Alvo com Vida+Recurso)
-- Leve: animações na GPU (AnimationGroup), eventos filtrados por unidade ("player"/"target"),
-- 0% CPU ocioso e 100% compatível com valores secretos em combate no WoW Forever.
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local OB = {}
NS.Orbs = OB

NS.DEFAULTS.orbs = {
	inputMode = "kb",    -- "kb" (Teclado e Mouse) | "pad" (Controle)
	theme = "off",       -- "off" | "diablo" | "split" | "souls" | "tactical" | "pad_ffxiv" | "pad_arpg" | "pad_horizon"
	lastTheme = "diablo",
	lastPadTheme = "pad_ffxiv",
	when = "always",     -- "always" | "combat"
	replaceBar = true,   -- substitui a barra clássica larga de baixo pelo layout completo
	hideEndCaps = true,  -- esconde os grifos/leões (quando replaceBar estiver desligado)
	hideGameXP = false,  -- esconde a barra de XP padrão (quando replaceBar estiver desligado)
	hpColor = "red",     -- "red" | "class" | "green" | "custom"
	custom = { r = 0.82, g = 0.10, b = 0.12 },
	textMode = "both",   -- "both" | "pct" | "num" | "off"
	swirl = true,        -- líquido animado girando (GPU)
	combo = true,        -- pontos de combo (Ladino / Druida Feral)
	showTarget = true,   -- mostra mini-barra do alvo nos modelos que têm suporte
	scale = 100,         -- escala geral do modelo (70..140 %)
	orbScale = 100,      -- escala independente só das esferas (70..160 %)
	soulsPos = "topleft", -- "topleft" (clássico Souls) | "bottom" (acima da barra)
	splitWings = "info", -- Esfera dividida: "info" = painel à direita | "below" = painel embaixo, botões dos dois lados | "bars" = mais botões, sem painel
	x = 0,               -- ajuste fino horizontal
	y = 0,               -- ajuste fino vertical
	djPos = {},          -- posição salva do Dungeon Journal por modelo de HUD ([th] = { x, y })
}

local MEDIA = "Interface\\AddOns\\Engenhoca\\Media\\Orbs\\"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local BAR_TEX = MEDIA .. "hud_bar"
local RED = { 0.84, 0.08, 0.10 }
local GREEN = { 0.14, 0.78, 0.24 }
local FALLBACK_POW = {
	[0] = { 0.12, 0.44, 0.96 }, -- Mana
	[1] = { 1.00, 0.47, 0.05 }, -- Fúria (laranja: o vermelho é só da vida)
	[2] = { 0.80, 0.66, 0.38 }, -- Foco
	[3] = { 0.96, 0.82, 0.14 }, -- Energia
	[6] = { 0.16, 0.82, 0.94 }, -- Poder Rúnico
}

local THEMES = {
	diablo      = { label = "ORB_TH_DIABLO",      desc = "ORB_TH_DIABLO_D",      inner = 0.70, bezel = MEDIA .. "orb_ring" },
	split       = { label = "ORB_TH_SPLIT",       desc = "ORB_TH_SPLIT_D",       inner = 0.70, bezel = MEDIA .. "orb_split" },
	souls       = { label = "ORB_TH_SOULS",       desc = "ORB_TH_SOULS_D" },
	tactical    = { label = "ORB_TH_TACTICAL",    desc = "ORB_TH_TACTICAL_D" },
	pad_ffxiv   = { label = "ORB_TH_PAD_FFXIV",   desc = "ORB_TH_PAD_FFXIV_D",   pad = true },
	pad_arpg    = { label = "ORB_TH_PAD_ARPG",    desc = "ORB_TH_PAD_ARPG_D",    pad = true, inner = 0.70, bezel = MEDIA .. "orb_ring" },
	pad_horizon = { label = "ORB_TH_PAD_HORIZON", desc = "ORB_TH_PAD_HORIZON_D", pad = true },
}
OB.THEMES = THEMES

local function D() return NS.db.orbs end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
local function Locked() return InCombatLockdown and InCombatLockdown() or false end
local function HasConsolePort()
	if rawget(_G, "ConsolePort") ~= nil then return true end
	if C_AddOns and C_AddOns.IsAddOnLoaded then
		local ok, loaded = pcall(C_AddOns.IsAddOnLoaded, "ConsolePort")
		if ok and loaded then return true end
	end
	return false
end
local function HasGamepadBar()
	if HasConsolePort() then return true end
	return NS.IsPadUI and NS.IsPadUI() or false
end

local function ThemeKey()
	local k = NS.db and D().theme
	-- migração suave de chaves antigas (poe/wow/elden/arcane)
	if k == "poe" then k = "diablo"
	elseif k == "elden" then k = "souls"
	elseif k == "arcane" then k = "split"
	elseif k == "wow" then k = "tactical" end
	return THEMES[k] and k or "off"
end
-- Modo segue o jogo: interface de Controle ligada (opção do jogo / ConsolePort) = "pad", senão "kb"
local function PadUIOn()
	return HasGamepadBar()
end
local function InputMode()
	if not NS.db then return "kb" end
	return PadUIOn() and "pad" or "kb"
end
local function ValidFor(mode, k)
	if k == "off" then return true end
	local t = THEMES[k]
	if not t then return false end
	return (mode == "pad") == (t.pad == true)
end
-- Layout de controle sem a interface de controle (ou o contrário) não serve: troca sozinho para
-- o último que você usou naquele modo (ou o Padrão do jogo). Devolve true se trocou.
local modeWant, modeSince = nil, 0
local function SyncInputMode()
	if not NS.db then return false end
	local d = D()
	local want = InputMode()
	local cur = ThemeKey()
	if d.inputMode == want then
		modeWant = nil
		if ValidFor(want, cur) then return false end
	else
		-- só troca se o modo ficar firme ~1 s (encostar no mouse/controle não fica trocando o layout)
		local now = GetTime and GetTime() or 0
		if modeWant ~= want then
			modeWant, modeSince = want, now
			if C_Timer and C_Timer.After then
				C_Timer.After(1.2, function() if NS.db and not Locked() then OB.Layout() end end)
				return false
			end
		elseif now - modeSince < 1 then
			return false
		end
		modeWant = nil
	end
	if type(d.modeTheme) ~= "table" then d.modeTheme = {} end
	local old = d.inputMode == "pad" and "pad" or "kb"
	if old ~= want and ValidFor(old, cur) then d.modeTheme[old] = cur end
	if THEMES[cur] then
		if THEMES[cur].pad then d.lastPadTheme = cur else d.lastTheme = cur end
	end
	local nxt = d.modeTheme[want]
	if not (nxt and THEMES[nxt] and ValidFor(want, nxt)) then nxt = "off" end
	d.inputMode = want
	d.theme = nxt
	return true
end
local function IsOn() return ThemeKey() ~= "off" end
OB.IsOn = IsOn
OB.ActiveTheme = ThemeKey
local THEME_PALETTES = {
	diablo      = { border = { 0.46, 0.34, 0.24, 0.96 }, accent = { 0.64, 0.18, 0.14, 0.90 }, bg = { 0.05, 0.04, 0.04, 0.92 } },
	split       = { border = { 0.56, 0.44, 0.22, 0.96 }, accent = { 0.82, 0.66, 0.32, 0.85 }, bg = { 0.05, 0.045, 0.04, 0.92 } },
	souls       = { border = { 0.52, 0.42, 0.24, 0.96 }, accent = { 0.78, 0.64, 0.34, 0.75 }, bg = { 0.05, 0.04, 0.04, 0.94 } },
	tactical    = { border = { 0.48, 0.40, 0.24, 0.96 }, accent = { 0.85, 0.70, 0.30, 0.85 }, bg = { 0.045, 0.045, 0.055, 0.92 } },
	pad_ffxiv   = { border = { 0.38, 0.48, 0.64, 0.96 }, accent = { 0.82, 0.68, 0.34, 0.85 }, bg = { 0.04, 0.05, 0.07, 0.92 } },
	pad_arpg    = { border = { 0.48, 0.34, 0.24, 0.96 }, accent = { 0.72, 0.18, 0.14, 0.92 }, bg = { 0.05, 0.04, 0.04, 0.92 } },
	pad_horizon = { border = { 0.44, 0.48, 0.36, 0.96 }, accent = { 0.78, 0.68, 0.36, 0.82 }, bg = { 0.04, 0.05, 0.05, 0.92 } },
	off         = { border = { 0.48, 0.38, 0.22, 0.95 }, accent = { 0.78, 0.62, 0.26, 0.75 }, bg = { 0.05, 0.045, 0.04, 0.92 } },
}
function OB.ThemePalette()
	return THEME_PALETTES[ThemeKey()] or THEME_PALETTES.off
end


local function Short(n)
	if n >= 1000000 then return string.format("%.1fM", n / 1000000) end
	if n >= 10000 then return string.format("%.0fk", n / 1000) end
	if n >= 1000 then return string.format("%.1fk", n / 1000) end
	return tostring(math.floor(n + 0.5))
end

local pctCurve
local function PercentCurve()
	if CurveConstants and CurveConstants.ScaleTo100 then return CurveConstants.ScaleTo100 end
	if pctCurve ~= nil then return pctCurve or nil end
	pctCurve = false
	if C_CurveUtil and C_CurveUtil.CreateCurve then
		local ok, cv = pcall(function()
			local c = C_CurveUtil.CreateCurve()
			c:AddPoint(0, 0)
			c:AddPoint(1, 100)
			return c
		end)
		if ok then pctCurve = cv end
	end
	return pctCurve or nil
end

local function ClassColor(unit)
	local ok, _, cls = pcall(UnitClass, unit or "player")
	local cc = ok and cls and not IsSecret(cls) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
	if cc then return cc.r, cc.g, cc.b, cls end
	return nil
end

local function HealthColor()
	return RED[1], RED[2], RED[3]
end

local function PowerColor(unit)
	local ok, pt, ptok = pcall(UnitPowerType, unit or "player")
	if ok and not IsSecret(pt) then
		local fb = FALLBACK_POW[pt]
		if fb then return fb[1], fb[2], fb[3] end
		local pc = PowerBarColor and ((ptok and PowerBarColor[ptok]) or PowerBarColor[pt])
		if type(pc) == "table" and pc.r then return pc.r, pc.g, pc.b end
	end
	return FALLBACK_POW[0][1], FALLBACK_POW[0][2], FALLBACK_POW[0][3]
end

-- vida do alvo pela reação (nunca pela classe: vida na cor da classe confunde)
local function TargetColor()
	local okA, atk = pcall(UnitCanAttack, "player", "target")
	if okA and not IsSecret(atk) and not atk then return 0.22, 0.78, 0.30 end
	local okR, react = pcall(UnitReaction, "target", "player")
	if okR and not IsSecret(react) and react == 4 then return 0.92, 0.76, 0.18 end
	return 0.84, 0.16, 0.14
end

-- Aplica o emblema oficial da classe (Classic / Forever) numa Texture
local function ApplyPlayerClassCrest(tex)
	if not tex then return end
	local _, _, _, cls = ClassColor("player")
	local coords = cls and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
	if coords then
		tex:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
		local l, r, t, b = coords[1], coords[2], coords[3], coords[4]
		local dx, dy = (r - l) * 0.06, (b - t) * 0.06
		tex:SetTexCoord(l + dx, r - dx, t + dy, b - dy)
	else
		tex:SetTexture("Interface\\Icons\\INV_Misc_Orb_05")
		tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	end
end

-- Calcula a menor durabilidade (%) entre os equipamentos vestidos
local function ArmorDurabilityPct()
	if not GetInventoryItemDurability then return 100 end
	local curSum, maxSum = 0, 0
	for slot = 1, 18 do
		local c, m = GetInventoryItemDurability(slot)
		if c and m and m > 0 then
			curSum = curSum + c
			maxSum = maxSum + m
		end
	end
	if maxSum <= 0 then return 100 end
	return math.floor(curSum / maxSum * 100 + 0.5)
end

------------------------------------------------------------------------
-- Substituição reversível da barra clássica larga (MainMenuBar)
-- Oculta a arte/XP/molduras de 1024px, centraliza as barras de ação reais
-- dentro de cada modelo e estaciona Micro-menu/Bolsas discretos no canto
-- inferior direito (fade no mouseover). 100% restaurável ao desligar!
------------------------------------------------------------------------
local CLASSIC_CHROME = {
	"MainMenuBarTexture0", "MainMenuBarTexture1", "MainMenuBarTexture2", "MainMenuBarTexture3",
	"MainMenuBarTextureExtender", "MainMenuBarLeftEndCap", "MainMenuBarRightEndCap",
	"MainMenuMaxLevelBar0", "MainMenuMaxLevelBar1", "MainMenuMaxLevelBar2", "MainMenuMaxLevelBar3",
	"MainMenuBarPerformanceBarFrame", "MainMenuBarPerformanceBar",
	"ActionBarUpButton", "ActionBarDownButton", "MainMenuBarPageNumber",
	"MainMenuExpBar", "ReputationWatchBar", "ExhaustionTick",
	"MainStatusTrackingBarContainer", "StatusTrackingBarManager",
	"MainMenuBarArtFrameBackground", "MicroBagBar",
}
local MICRO_NAMES = {
	"CharacterMicroButton", "ProfessionMicroButton", "ProfessionsMicroButton", "SpellbookMicroButton",
	"TalentMicroButton", "AchievementMicroButton", "QuestLogMicroButton", "SocialsMicroButton",
	"GuildMicroButton", "LFDMicroButton", "LFGMicroButton", "DungeonFinderMicroButton",
	"CollectionsMicroButton", "EJMicroButton", "StoreMicroButton", "WorldMapMicroButton",
	"MainMenuMicroButton", "HelpMicroButton",
}
local BAG_NAMES = {
	"KeyRingButton", "CharacterBag3Slot", "CharacterBag2Slot",
	"CharacterBag1Slot", "CharacterBag0Slot", "MainMenuBarBackpackButton",
}
-- barras pequenas da pilha central, de baixo para cima: a do bicho, a de posturas e a
-- de totens. Cada grupo tem os nomes que a barra pode ter no jogo (os de um grupo vão
-- no mesmo lugar); grupos com barra à mostra empilham, um em cima do outro.
-- "btn": a do bicho e a de posturas vão botão por botão (veja OB.RowButtons)
local STANCE_GROUPS = {
	{ "PetActionBar", "PetActionBarFrame", btn = "PetActionButton" },
	{ "StanceBar", "StanceBarFrame", "ShapeshiftBarFrame", btn = "StanceButton" },
	{ "MultiCastActionBarFrame" },
}
local STANCE_BTN_PROBES = {
	"StanceButton1", "ShapeshiftButton1", "MultiCastSummonSpellButton",
	"MultiCastSlotButton1", "MultiCastActionButton1", "PetActionButton1",
}

local barMouseOff = {} -- caixas de barra do jogo que perderam o clique (voltam no Restore)
local savedFrames = {}  -- [frame] = { pts = {...}, scale = n, alpha = n, mouse = b, origX = n }
local chromeHooked = setmetatable({}, { __mode = "k" })
local utilHooked = setmetatable({}, { __mode = "k" })
local activeUtils = {}  -- lista viva dos micro-botões e bolsas estacionados
local barReplaced = false
local barBusy = false
local lastBarArgs = nil

local function ReplaceOn()
	return NS.db and IsOn() and D().replaceBar ~= false
end

local function SaveOrig(f)
	if not f or savedFrames[f] then return end
	local pts = {}
	if f.GetNumPoints and f.GetPoint then
		local n = f:GetNumPoints() or 0
		for i = 1, n do
			local p, rt, rp, x, y = f:GetPoint(i)
			if p then pts[#pts + 1] = { p, rt, rp, x, y } end
		end
	end
	local ox = f.GetLeft and f:GetLeft() or 0
	savedFrames[f] = {
		pts = pts,
		scale = f.GetScale and f:GetScale() or nil,
		alpha = f.GetAlpha and f:GetAlpha() or 1,
		mouse = f.IsMouseEnabled and f:IsMouseEnabled() or nil,
		origX = ox or 0,
	}
end

local function RestoreFrame(f, orig)
	if not (f and orig) then return end
	if orig.scale and f.SetScale then pcall(f.SetScale, f, orig.scale) end
	if orig.pts and #orig.pts > 0 and f.ClearAllPoints and f.SetPoint then
		pcall(f.ClearAllPoints, f)
		for _, pt in ipairs(orig.pts) do
			pcall(f.SetPoint, f, pt[1], pt[2], pt[3], pt[4], pt[5])
		end
	end
	if f.SetAlpha then
		local a = (type(orig.alpha) == "number" and orig.alpha > 0.05) and orig.alpha or 1
		pcall(f.SetAlpha, f, a)
	end
	if orig.mouse ~= nil and f.EnableMouse then pcall(f.EnableMouse, f, orig.mouse) end
end

local function HideChromeObj(obj)
	if not obj then return end
	SaveOrig(obj)
	if not chromeHooked[obj] and obj.HookScript then
		chromeHooked[obj] = true
		pcall(obj.HookScript, obj, "OnShow", function(self)
			if ReplaceOn() then pcall(self.SetAlpha, self, 0) end
		end)
	end
	if obj.SetAlpha then pcall(obj.SetAlpha, obj, 0) end
	if obj.EnableMouse then pcall(obj.EnableMouse, obj, false) end
end

local function HideContainerChrome(f, skipSet)
	if not f or f == UIParent or f == WorldFrame then return end
	if f.GetRegions then
		for _, reg in ipairs({ f:GetRegions() }) do
			HideChromeObj(reg)
		end
	end
	for _, k in ipairs({ "EndCaps", "LeftEndCap", "RightEndCap", "ActionBarPageNumber", "PageNumber", "BorderArt", "Background" }) do
		local sub = f[k]
		if sub and type(sub) == "table" and (sub.SetAlpha or sub.GetRegions) then
			HideChromeObj(sub)
			if sub.GetRegions then
				for _, reg in ipairs({ sub:GetRegions() }) do HideChromeObj(reg) end
			end
		end
	end
	for _, k in ipairs({ "NineSlice", "Border", "Bg", "MicroBagBar", "Backdrop", "Texture" }) do
		local sub = f[k]
		if sub and type(sub) == "table" and (sub.SetAlpha or sub.GetRegions) then
			local kids = sub.GetNumChildren and sub:GetNumChildren() or 0
			if kids == 0 then HideChromeObj(sub) end
			if sub.GetRegions then
				for _, reg in ipairs({ sub:GetRegions() }) do HideChromeObj(reg) end
			end
		end
	end
	-- Para sub-containers de micro/bolsas, oculta APENAS regiões/texturas de borda (nunca o Frame pai dos botões!)
	if skipSet and f ~= rawget(_G, "MainMenuBar") and f ~= rawget(_G, "MainMenuBarArtFrame") and f.GetChildren then
		for _, ch in ipairs({ f:GetChildren() }) do
			if not skipSet[ch] then
				local nm = ch.GetName and ch:GetName() or ""
				local ot = ch.GetObjectType and ch:GetObjectType() or ""
				if ot == "Frame" and not nm:find("ActionButton") and not nm:find("MultiBar") then
					local nKids = ch.GetNumChildren and ch:GetNumChildren() or 0
					if nKids == 0 then
						HideChromeObj(ch)
					elseif ch.GetRegions then
						for _, reg in ipairs({ ch:GetRegions() }) do HideChromeObj(reg) end
						if ch.NineSlice then HideChromeObj(ch.NineSlice) end
					end
				end
			end
		end
	end
end

local function SetUtilityAlpha(a)
	for _, f in ipairs(activeUtils) do
		if f and f.SetAlpha then pcall(f.SetAlpha, f, a) end
	end
end

local function PlaceAtUI(f, point, relPoint, x, y, sc)
	if not f then return end
	SaveOrig(f)
	-- (já está assim: não mexe. Mexer de novo faz o jogo refazer o lugar dele e avisar,
	-- o que chama este arranjo outra vez)
	if sc and f.SetScale then
		local okS, cur = pcall(f.GetScale, f)
		if not (okS and type(cur) == "number" and not IsSecret(cur) and math.abs(cur - sc) < 0.001) then
			pcall(f.SetScale, f, sc)
		end
	end
	local uiS = (UIParent and UIParent:GetEffectiveScale()) or 1
	local fS = (f.GetEffectiveScale and f:GetEffectiveScale()) or uiS
	if fS <= 0 then fS = 1 end
	local r = uiS / fS
	local tx, ty = x * r, y * r
	local okN, np = pcall(f.GetNumPoints, f)
	if okN and np == 1 then
		local okP, p1, rel, rp, ox, oy = pcall(f.GetPoint, f, 1)
		if okP and p1 == point and rel == UIParent and rp == relPoint and type(ox) == "number" and type(oy) == "number"
			and not IsSecret(ox) and not IsSecret(oy) and math.abs(ox - tx) < 0.5 and math.abs(oy - ty) < 0.5 then
			return
		end
	end
	pcall(f.ClearAllPoints, f)
	pcall(f.SetPoint, f, point, UIParent, relPoint, tx, ty)
end

local function HookUtilHover(f)
	if not f or utilHooked[f] or not f.HookScript then return end
	utilHooked[f] = true
	pcall(f.HookScript, f, "OnEnter", function()
		if ReplaceOn() then SetUtilityAlpha(1) end
	end)
	pcall(f.HookScript, f, "OnLeave", function()
		if ReplaceOn() then SetUtilityAlpha(0.30) end
	end)
end

local function CollectMicroAndBags()
	local micros, bags, seen, utilSet = {}, {}, {}, {}
	local microParents, bagParents = {}, {}
	local function AddMicro(f)
		if not f or seen[f] then return end
		if not (f.IsVisible and f:IsVisible()) then return end
		if (f.GetAlpha and f:GetAlpha() or 1) <= 0.05 then return end
		if (f.GetNumPoints and f:GetNumPoints() or 0) == 0 then return end
		local nm = f.GetName and f:GetName() or ""
		if nm:find("ActionButton") or nm:find("MultiBar") or nm:find("Bag") or nm:find("KeyRing") then return end
		seen[f] = true; utilSet[f] = true
		SaveOrig(f)
		micros[#micros + 1] = f
		local p = f.GetParent and f:GetParent()
		if p and p ~= UIParent then microParents[p] = true end
	end
	local function AddBag(f)
		if not f or seen[f] then return end
		if not (f.IsVisible and f:IsVisible()) then return end
		if (f.GetAlpha and f:GetAlpha() or 1) <= 0.05 then return end
		if (f.GetNumPoints and f:GetNumPoints() or 0) == 0 then return end
		seen[f] = true; utilSet[f] = true
		SaveOrig(f)
		bags[#bags + 1] = f
		local p = f.GetParent and f:GetParent()
		if p and p ~= UIParent then bagParents[p] = true end
	end
	for _, n in ipairs(BAG_NAMES) do AddBag(rawget(_G, n)) end
	for _, n in ipairs(MICRO_NAMES) do AddMicro(rawget(_G, n)) end
	-- Descoberta automática de botões extras do Forever (Profissões, Guilda, LFG, etc.) e caixas de fundo!
	for _, cname in ipairs({ "MicroMenu", "MicroMenuContainer", "MicroButtonAndBagsBar", "MainMenuBarArtFrame", "MainMenuBar" }) do
		local c = rawget(_G, cname)
		if c then microParents[c] = true end
	end
	for _, cname in ipairs({ "BagsBar", "MicroButtonAndBagsBar" }) do
		local c = rawget(_G, cname)
		if c then bagParents[c] = true end
	end
	local mmb, artF = rawget(_G, "MainMenuBar"), rawget(_G, "MainMenuBarArtFrame")
	for p in pairs(microParents) do
		if p.GetChildren then
			local isMain = (p == mmb or p == artF)
			for _, ch in ipairs({ p:GetChildren() }) do
				local ot = ch.GetObjectType and ch:GetObjectType() or ""
				local nm = ch.GetName and ch:GetName() or ""
				if nm:find("MicroButton") then
					AddMicro(ch)
				elseif not isMain and ot == "Button" then
					AddMicro(ch)
				elseif isMain and ot == "Frame" and (nm:find("Micro") or nm:find("Bag") or nm:find("Border") or nm:find("Background") or ch.NineSlice or ch.MicroBagBar) then
					if not nm:find("ActionBar") and not nm:find("MultiBar") and not nm:find("Stance") and not nm:find("Pet") then
						HideContainerChrome(ch, utilSet)
						if ch.GetChildren then
							for _, gch in ipairs({ ch:GetChildren() }) do
								local gnm = gch.GetName and gch:GetName() or ""
								local got = gch.GetObjectType and gch:GetObjectType() or ""
								if gnm:find("MicroButton") or (got == "Button" and nm:find("Micro")) then AddMicro(gch)
								elseif gnm:find("Bag") or gnm:find("Backpack") or gnm:find("KeyRing") then AddBag(gch) end
							end
						end
					end
				end
			end
		end
	end
	for p in pairs(bagParents) do
		if p ~= mmb and p ~= artF and p.GetChildren then
			for _, ch in ipairs({ p:GetChildren() }) do
				local nm = ch.GetName and ch:GetName() or ""
				if nm:find("Bag") or nm:find("Backpack") or nm:find("KeyRing") then AddBag(ch) end
			end
		end
	end
	table.sort(micros, function(a, b)
		return (savedFrames[a] and savedFrames[a].origX or 0) < (savedFrames[b] and savedFrames[b].origX or 0)
	end)
	table.sort(bags, function(a, b)
		return (savedFrames[a] and savedFrames[a].origX or 0) < (savedFrames[b] and savedFrames[b].origX or 0)
	end)
	return micros, bags, microParents, bagParents, utilSet
end

local utilPosHooked = false
local utilQueued = false
local ParkUtilityBars

local function QueueParkUtilities()
	if barBusy or utilQueued or Locked() or not ReplaceOn() then return end
	if C_Timer and C_Timer.After then
		utilQueued = true
		C_Timer.After(0, function()
			utilQueued = false
			if not barBusy and not Locked() and ReplaceOn() and ParkUtilityBars then
				ParkUtilityBars()
			end
		end)
	elseif ParkUtilityBars then
		ParkUtilityBars()
	end
end

local function EnsureUtilHooks()
	if utilPosHooked or not hooksecurefunc then return end
	utilPosHooked = true
	for _, fn in ipairs({ "UpdateMicroButtons", "MainMenuBar_UpdateKeyRing", "BagsBar_Update" }) do
		if rawget(_G, fn) then hooksecurefunc(fn, QueueParkUtilities) end
	end
	for _, cname in ipairs({ "BagsBar", "MicroMenu", "MicroMenuContainer" }) do
		local c = rawget(_G, cname)
		if c and c.Layout then hooksecurefunc(c, "Layout", QueueParkUtilities) end
	end
	for _, bname in ipairs({ "MainMenuBarBackpackButton", "CharacterBag0Slot", "CharacterMicroButton" }) do
		local b = rawget(_G, bname)
		if b and b.SetPoint then hooksecurefunc(b, "SetPoint", QueueParkUtilities) end
	end
end

ParkUtilityBars = function()
	if Locked() then return end
	EnsureUtilHooks()
	local prevBusy = barBusy
	barBusy = true
	local uSc = 0.74
	local micros, bags, microParents, bagParents, utilSet = CollectMicroAndBags()
	wipe(activeUtils)
	-- Oculta as caixas/molduras (NineSlice / Background) dos containers de micro-menu e bolsas!
	for p in pairs(microParents) do
		HideContainerChrome(p, utilSet)
		local gp = p.GetParent and p:GetParent()
		if gp and gp ~= UIParent and gp ~= rawget(_G, "MainMenuBar") and gp ~= rawget(_G, "MainMenuBarArtFrame") then
			HideContainerChrome(gp, utilSet)
		end
	end
	for p in pairs(bagParents) do
		HideContainerChrome(p, utilSet)
		local gp = p.GetParent and p:GetParent()
		if gp and gp ~= UIParent and gp ~= rawget(_G, "MainMenuBar") and gp ~= rawget(_G, "MainMenuBarArtFrame") then
			HideContainerChrome(gp, utilSet)
		end
	end
	-- Micro-botões discretos no canto inferior direito (fade no mouseover)
	local rx = -10
	for i = #micros, 1, -1 do
		local f = micros[i]
		activeUtils[#activeUtils + 1] = f
		HookUtilHover(f)
		local w = ((f.GetWidth and f:GetWidth()) or 28) * uSc
		PlaceAtUI(f, "BOTTOMRIGHT", "BOTTOMRIGHT", rx, 4, uSc)
		rx = rx - math.max(19, w - 1)
	end
	-- Bolsas discretas logo acima dos micro-botões
	local bagsBar = rawget(_G, "BagsBar")
	if bagsBar and bagsBar ~= rawget(_G, "MainMenuBar") and bagsBar ~= rawget(_G, "MainMenuBarArtFrame") then
		PlaceAtUI(bagsBar, "BOTTOMRIGHT", "BOTTOMRIGHT", -10, 40, nil)
	end
	rx = -10
	for i = #bags, 1, -1 do
		local f = bags[i]
		activeUtils[#activeUtils + 1] = f
		HookUtilHover(f)
		local w = ((f.GetWidth and f:GetWidth()) or 32) * uSc
		PlaceAtUI(f, "BOTTOMRIGHT", "BOTTOMRIGHT", rx, 40, uSc)
		rx = rx - (w + 2)
	end
	SetUtilityAlpha(0.30)
	barBusy = prevBusy
	-- o medidor fica ao lado desses botões; reposiciona quando eles mudam
	if NS.Medidor and NS.Medidor.RefreshPos then pcall(NS.Medidor.RefreshPos) end
end

-- borda esquerda (em unidades da tela) dos micro-botões e bolsas estacionados
-- no canto de baixo à direita; nil quando não estão lá
function OB.UtilityLeft()
	local us = UIParent:GetEffectiveScale()
	local best
	for _, f in ipairs(activeUtils) do
		if f.IsShown and f:IsShown() and f.GetLeft then
			local l = f:GetLeft()
			if l then
				l = l * f:GetEffectiveScale() / us
				if not best or l < best then best = l end
			end
		end
	end
	return best
end

local function ReadBottomLeftUI(f)
	if not (f and f.GetLeft and f.GetBottom) then return nil end
	local l, b = f:GetLeft(), f:GetBottom()
	if not (l and b) then return nil end
	local uiS = (UIParent and UIParent:GetEffectiveScale()) or 1
	local fS = (f.GetEffectiveScale and f:GetEffectiveScale()) or uiS
	local k = fS / uiS
	return math.floor(l * k + 0.5), math.floor(b * k + 0.5)
end

-- onde o quadro está, contando do canto da tela mais perto dele. Notebook e monitor
-- têm a mesma altura de interface mas larguras diferentes (16:10 x 16:9): contando
-- da esquerda, o que fica junto do minimapa escorregava para fora do lugar.
local CORNERS = { TOPLEFT = true, TOPRIGHT = true, BOTTOMLEFT = true, BOTTOMRIGHT = true }
local function ReadCornerUI(f)
	if not (f and f.GetLeft and UIParent) then return nil end
	local l, r, b, t = f:GetLeft(), f:GetRight(), f:GetBottom(), f:GetTop()
	if not (l and r and b and t) then return nil end
	local uiS = UIParent:GetEffectiveScale() or 1
	local k = ((f.GetEffectiveScale and f:GetEffectiveScale()) or uiS) / uiS
	l, r, b, t = l * k, r * k, b * k, t * k
	local W, H = UIParent:GetWidth(), UIParent:GetHeight()
	local right = (l + r) / 2 > W / 2
	local top = (b + t) / 2 > H / 2
	local x = right and (r - W) or l
	local y = top and (t - H) or b
	return { p = (top and "TOP" or "BOTTOM") .. (right and "RIGHT" or "LEFT"),
		x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
end

-- Posição padrão do Chat nos modelos personalizados (dono único: Chat.lua!)
-- x = 36 deixa os botões laterais (canais, rolar, menu) 100% visíveis na borda esquerda
function OB.ChatDefaultPos()
	if ReplaceOn() then
		-- modelos de controle: o jogo põe o painel [A] Enviar / [X] Canais / [Y] Config / [B] Voltar
		-- embaixo da caixa de digitar -> o chat sobe para o painel caber sem tampar a caixa
		local t = THEMES[ThemeKey()]
		if t and t.pad then return 36, 96 end
		return 36, 40
	end
	return nil
end

-- Rastreador do Dungeon Journal (addon externo ou integrado): guarda posição por HUD!
local djFrame, djScanned, djHooked, djBusy = nil, false, false, false
local function FindDJTracker()
	if djFrame then return djFrame end
	for _, n in ipairs({ "DungeonJournalTrackerFrame", "DungeonJournalTracker", "DJTrackerFrame", "DJTracker", "DungeonTrackerFrame" }) do
		local f = rawget(_G, n)
		if type(f) == "table" and f.SetPoint and f.GetPoint then djFrame = f; return f end
	end
	if djScanned then return nil end
	djScanned = true
	-- (só procura com o diário de masmorras instalado; e sem criar uma cópia em minúsculas
	-- de cada nome do jogo: eram dezenas de milhares de textos de uma vez ao entrar)
	if rawget(_G, "ForeverDungeonJournal_NS") == nil then return nil end
	for k, v in pairs(_G) do
		if type(k) == "string" and type(v) == "table" and k:find("[Tt][Rr][Aa][Cc][Kk]")
			and (k:find("[Dd][Uu][Nn][Gg][Ee][Oo][Nn]") or k:find("[Jj][Oo][Uu][Rr][Nn][Aa][Ll]")) then
			local okF, sp, got = pcall(function() return v.SetPoint, v.GetObjectType end)
			if okF and sp and got then
				local ok, ot = pcall(got, v)
				if ok and ot == "Frame" then djFrame = v; return v end
			end
		end
	end
	return nil
end

local function SyncDJTracker(th)
	if Locked() or djBusy then return end
	local f = FindDJTracker()
	if not f then return end
	if not djHooked then
		djHooked = true
		if hooksecurefunc and f.StopMovingOrSizing then
			hooksecurefunc(f, "StopMovingOrSizing", function(self)
				if djBusy or not NS.db then return end
				local pos = ReadCornerUI(self)
				if pos then
					local d = D()
					if type(d.djPos) ~= "table" then d.djPos = {} end
					d.djPos[ThemeKey()] = pos
				end
			end)
		end
		if f.HookScript then
			pcall(f.HookScript, f, "OnShow", function()
				if not djBusy and NS.db and not Locked() then
					if C_Timer and C_Timer.After then
						C_Timer.After(0, function() SyncDJTracker(ThemeKey()) end)
					else
						SyncDJTracker(ThemeKey())
					end
				end
			end)
		end
	end
	local d = D()
	local saved = type(d.djPos) == "table" and d.djPos[th] or nil
	if saved and tonumber(saved.x) and tonumber(saved.y) then
		djBusy = true
		local pt = CORNERS[saved.p] and saved.p or "BOTTOMLEFT"
		PlaceAtUI(f, pt, pt, tonumber(saved.x), tonumber(saved.y), nil)
		djBusy = false
		-- (guardado do jeito antigo, contando da esquerda: passa a contar do canto
		-- mais perto, para não escorregar quando a tela muda de largura)
		if pt == "BOTTOMLEFT" and not saved.p then
			local pos = ReadCornerUI(f)
			if pos then d.djPos[th] = pos end
		end
	end
end

-- Limpa o desenho de fundo (asas/grifo) nos slots vazios da barra 1 (ActionButton1..12)
-- para que todas as fileiras tenham o mesmo fundo escuro limpo e uniforme!
-- Usa tabela fraca local para NUNCA gravar chave no frame seguro da Blizzard (evita taint).
local cleanBtnBg = setmetatable({}, { __mode = "k" })
local function CleanActionButtonArt(on)
	for i = 1, 12 do
		local b = rawget(_G, "ActionButton" .. i)
		if b then
			if on then
				for _, k in ipairs({ "SlotBackground", "SlotArt" }) do
					if b[k] then HideChromeObj(b[k]) end
				end
				local bg = cleanBtnBg[b]
				if not bg then
					bg = b:CreateTexture(nil, "BACKGROUND", nil, -6)
					bg:SetPoint("TOPLEFT", 2, -2); bg:SetPoint("BOTTOMRIGHT", -2, 2)
					bg:SetColorTexture(0.05, 0.045, 0.045, 0.88)
					cleanBtnBg[b] = bg
				end
				bg:Show()
			else
				for _, k in ipairs({ "SlotBackground", "SlotArt" }) do
					if b[k] and b[k].SetAlpha then pcall(b[k].SetAlpha, b[k], 1) end
				end
				local bg = cleanBtnBg[b]
				if bg then bg:Hide() end
			end
		end
	end
end

local function RefreshBlizzardBars()
	if Locked() or ReplaceOn() then return end
	local containers = {
		"MainActionBar", "MainMenuBar", "MainMenuBarArtFrame",
		"MultiBarBottomLeft", "MultiBarBottomRight",
		"StanceBar", "StanceBarFrame", "PetActionBar", "PetActionBarFrame",
		"MicroMenu", "MicroMenuContainer", "BagsBar",
		"MainStatusTrackingBarContainer", "StatusTrackingBarManager",
	}
	for _, cname in ipairs(containers) do
		local f = rawget(_G, cname)
		if type(f) == "table" then
			if f.SetAlpha then pcall(f.SetAlpha, f, 1) end
			for _, k in ipairs({ "EndCaps", "LeftEndCap", "RightEndCap", "ActionBarPageNumber", "BorderArt", "Background" }) do
				local sub = f[k]
				if type(sub) == "table" and sub.SetAlpha then pcall(sub.SetAlpha, sub, 1) end
			end
			if f.ApplySystemAnchor then pcall(f.ApplySystemAnchor, f) end
			if f.UpdateGridLayout then pcall(f.UpdateGridLayout, f) end
			if f.Layout then pcall(f.Layout, f) end
			if f.UpdateEndCaps then pcall(f.UpdateEndCaps, f) end
		end
	end
	if not (NS.db and NS.db.frames and NS.db.frames.pos and NS.db.frames.pos.on) then
		for _, ufn in ipairs({ "PlayerFrame", "TargetFrame" }) do
			local uf = rawget(_G, ufn)
			if type(uf) == "table" and uf.ApplySystemAnchor then pcall(uf.ApplySystemAnchor, uf) end
		end
	elseif NS.Frames and NS.Frames.PlacePos then
		pcall(NS.Frames.PlacePos)
	end
end

local function RestoreClassicBar()
	if not barReplaced or Locked() then return end
	barBusy = true
	CleanActionButtonArt(false)
	for f, orig in pairs(savedFrames) do
		RestoreFrame(f, orig)
	end
	for f in pairs(barMouseOff) do pcall(f.EnableMouse, f, true) end
	wipe(barMouseOff)
	wipe(savedFrames)
	wipe(activeUtils)
	barReplaced = false
	lastBarArgs = nil
	barBusy = false
	RefreshBlizzardBars()
	if C_Timer and C_Timer.After then
		C_Timer.After(0, RefreshBlizzardBars)
	end
end

local function HideAllClassicChrome()
	for _, n in ipairs(CLASSIC_CHROME) do
		HideChromeObj(rawget(_G, n))
	end
	for _, fn in ipairs({ "MainMenuBar", "MainMenuBarArtFrame", "MainMenuBarOverlayFrame",
		"MainActionBar", "MicroButtonAndBagsBar", "MicroMenu", "MicroMenuContainer", "BagsBar" }) do
		HideContainerChrome(rawget(_G, fn), nil)
	end
	-- as caixas das barras do jogo ficam vazias no lugar antigo (os botões vêm para o
	-- Modelo), mas seguem pegando clique: invisíveis, tampavam os botões de baixo
	for _, fn in ipairs({ "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight" }) do
		local f = rawget(_G, fn)
		if type(f) == "table" and f.EnableMouse and f.IsMouseEnabled and f:IsMouseEnabled() then
			barMouseOff[f] = true
			pcall(f.EnableMouse, f, false)
		end
	end
	CleanActionButtonArt(true)
end

-- Posiciona 1 fileira de 12 botões centralizada em (cx, y) e retorna (left, right, bot, top)
local function LayoutButtonRow(prefix, cx, y, btnSc, gap)
	local b1 = rawget(_G, prefix .. "1")
	if not b1 then return nil end
	local rawW = (b1.GetWidth and b1:GetWidth()) or 36
	local rawH = (b1.GetHeight and b1:GetHeight()) or 36
	local w = rawW * btnSc
	local h = rawH * btnSc
	local g = gap or 4
	local totalW = 12 * w + 11 * g
	local startX = cx - totalW / 2
	for i = 1, 12 do
		local b = rawget(_G, prefix .. i)
		if b then
			PlaceAtUI(b, "BOTTOMLEFT", "BOTTOM", startX + (i - 1) * (w + g), y, btnSc)
		end
	end
	local uw = (UIParent and UIParent:GetWidth()) or 1280
	return uw / 2 + startX, uw / 2 + startX + totalW, y, y + h
end

-- Posiciona 12 botões em grade 6x2 (para a Asa Esquerda da Esfera Dividida!)
local function LayoutButtonGrid6x2(prefix, leftFromCenter, bottomY, btnSc, gap)
	local b1 = rawget(_G, prefix .. "1")
	if not b1 then return 236, 76 end
	local rawW = (b1.GetWidth and b1:GetWidth()) or 36
	local rawH = (b1.GetHeight and b1:GetHeight()) or 36
	local w, h, g = rawW * btnSc, rawH * btnSc, gap or 4
	for i = 1, 12 do
		local b = rawget(_G, prefix .. i)
		if b then
			local col = (i - 1) % 6
			local row = (i <= 6) and 0 or 1
			PlaceAtUI(b, "BOTTOMLEFT", "BOTTOM", leftFromCenter + col * (w + g), bottomY + row * (h + g), btnSc)
		end
	end
	return 6 * w + 5 * g, 2 * h + g
end

-- o botão mais à esquerda da linha de posturas / totens / ajudante (para o botão de sair do voo)
function OB.StanceLeftmost()
	local best, bl
	local function Try(b)
		if b and b.IsVisible and b:IsVisible() and b.GetLeft then
			local l = b:GetLeft()
			if type(l) == "number" and not IsSecret(l) then
				l = l * ((b:GetEffectiveScale() or 1))
				if not bl or l < bl then best, bl = b, l end
			end
		end
	end
	for i = 1, 10 do
		Try(rawget(_G, "StanceButton" .. i)); Try(rawget(_G, "ShapeshiftButton" .. i))
		Try(rawget(_G, "PetActionButton" .. i)); Try(rawget(_G, "MultiCastSlotButton" .. i))
		Try(rawget(_G, "MultiCastActionButton" .. i))
	end
	Try(rawget(_G, "MultiCastSummonSpellButton")); Try(rawget(_G, "MultiCastRecallSpellButton"))
	return best
end
-- Ao entrar e sair de combate, o Modo de Edição do jogo devolve a caixa dessas barras ao
-- canto dele (com código do próprio jogo, que pode mexer em combate; addon nenhum pode).
-- Mas ele só mexe na caixa, nunca nos botões: então cada botão fica preso direto na tela,
-- numa fileira centrada só com os que estão à mostra, e a caixa pode ir para onde for.
function OB.RowButtons(prefix, cx, y)
	local uiS = (UIParent and UIParent:GetEffectiveScale()) or 1
	local list, w, h, gap = {}, 0, 0, 4
	for i = 1, 12 do
		local b = rawget(_G, prefix .. i)
		if not b then break end
		if b.IsShown and b:IsShown() then
			local k = ((b.GetEffectiveScale and b:GetEffectiveScale()) or uiS) / uiS
			local bw, bh = (b:GetWidth() or 30) * k, (b:GetHeight() or 30) * k
			list[#list + 1] = { b, bw }
			w = w + bw
			if bh > h then h = bh end
		end
	end
	if #list == 0 then return 0 end
	local x = cx - (w + gap * (#list - 1)) / 2
	for _, e in ipairs(list) do
		PlaceAtUI(e[1], "BOTTOMLEFT", "BOTTOM", x, y, nil)
		x = x + e[2] + gap
	end
	return math.max(20, h)
end

local function PositionStanceAbove(cx, topY)
	local maxH = 0
	local moved = false
	local uiS = (UIParent and UIParent:GetEffectiveScale()) or 1
	local y, seen = topY, {}
	OB.stanceSpots = {}
	for _, group in ipairs(STANCE_GROUPS) do
		local gH = 0
		for _, n in ipairs(group) do
			local f = rawget(_G, n)
			if f and not seen[f] and f.IsVisible and f:IsVisible() then
				seen[f] = true
				local bh = (group.btn and rawget(_G, group.btn .. "1")) and OB.RowButtons(group.btn, cx, y) or 0
				if bh > 0 then
					if bh > gH then gH = bh end
					-- os botões vieram para cá, mas a caixa vazia da barra fica no canto do jogo
					-- pegando o mouse: invisível, tampava o tooltip dos botões de baixo
					if f.EnableMouse and f.IsMouseEnabled and f:IsMouseEnabled() then
						barMouseOff[f] = true
						pcall(f.EnableMouse, f, false)
					end
				else
					PlaceAtUI(f, "BOTTOM", "BOTTOM", cx, y, nil)
					OB.stanceSpots[f] = { cx, y }
					local fS = (f.GetEffectiveScale and f:GetEffectiveScale()) or uiS
					local h = (f.GetHeight and f:GetHeight() or 0) * (fS / uiS)
					if h < 28 then h = 36 end
					if h > gH then gH = h end
				end
				moved = true
			end
		end
		if gH > 0 then
			-- (o próximo grupo sobe; maxH vira a altura da pilha toda)
			maxH = (y - topY) + gH
			y = y + gH + 6
		end
	end
	if not moved then
		for _, bn in ipairs(STANCE_BTN_PROBES) do
			local b = rawget(_G, bn)
			if b and b.IsVisible and b:IsVisible() then
				local p = b.GetParent and b:GetParent()
				if p and p ~= UIParent and p ~= rawget(_G, "MainMenuBar") then
					PlaceAtUI(p, "BOTTOM", "BOTTOM", cx, topY, nil)
				end
				local fS = (b.GetEffectiveScale and b:GetEffectiveScale()) or uiS
				local h = (b.GetHeight and b:GetHeight() or 34) * (fS / uiS)
				if h < 28 then h = 36 end
				if h > maxH then maxH = h end
				break
			end
		end
	end
	return maxH
end

local ufHooked = false
local lastDockArgs = nil
local function DockUnitFrames(th, cx, xOffset, botY, anchorSide)
	if Locked() or not ReplaceOn() then return end
	lastDockArgs = { th = th, cx = cx, xOffset = xOffset, botY = botY, anchorSide = anchorSide }
	local pf = rawget(_G, "PlayerFrame")
	local tf = rawget(_G, "TargetFrame")
	if not ufHooked and hooksecurefunc then
		ufHooked = true
		for _, uf in ipairs({ pf, tf }) do
			if uf and uf.ApplySystemAnchor then
				hooksecurefunc(uf, "ApplySystemAnchor", function()
					if ReplaceOn() and not Locked() and lastDockArgs then
						local a = lastDockArgs
						DockUnitFrames(a.th, a.cx, a.xOffset, a.botY, a.anchorSide)
					end
				end)
			end
		end
	end
	if anchorSide then
		-- Souls & Tático: retratos abraçam os flancos esquerdo/direito da pilha central
		if pf then PlaceAtUI(pf, "BOTTOMRIGHT", "BOTTOM", cx - xOffset, botY, nil) end
		if tf then PlaceAtUI(tf, "BOTTOMLEFT", "BOTTOM", cx + xOffset, botY, nil) end
	else
		-- Diablo & Esfera Dividida: retratos centralizados acima dos orbes / asas
		if pf then PlaceAtUI(pf, "BOTTOM", "BOTTOM", cx - xOffset, botY, nil) end
		if tf then PlaceAtUI(tf, "BOTTOM", "BOTTOM", cx + xOffset, botY, nil) end
	end
end

local function MultiBarShown(name)
	local f = rawget(_G, name)
	return f and f.IsShown and f:IsShown() or false
end

-- Esfera dividida com "botões dos dois lados": como no teclado, a fileira das teclas F
-- fica em cima da fileira dos números. A barra das teclas F é a que tem F1..F12 nos
-- atalhos (senão, a de baixo-esquerda); as laterais vão para as pontas.
local BAR_CMD = {
	MultiBarBottomLeft = "MULTIACTIONBAR1BUTTON", MultiBarBottomRight = "MULTIACTIONBAR2BUTTON",
	MultiBarRight = "MULTIACTIONBAR3BUTTON", MultiBarLeft = "MULTIACTIONBAR4BUTTON",
}
local function FKeyBar()
	local best, bestN = nil, 0
	if GetBindingKey then
		for _, bn in ipairs({ "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft" }) do
			if MultiBarShown(bn) then
				local n = 0
				for i = 1, 12 do
					local ok, k1, k2 = pcall(GetBindingKey, BAR_CMD[bn] .. i)
					if ok then
						for _, k in ipairs({ k1 or "", k2 or "" }) do
							if type(k) == "string" and not IsSecret(k) and k:match("^[%u%-]*F%d%d?$") then n = n + 1; break end
						end
					end
				end
				if n > bestN then best, bestN = bn, n end
			end
		end
	end
	if best then return best end
	if MultiBarShown("MultiBarBottomLeft") then return "MultiBarBottomLeft" end
	return nil
end
OB.FKeyBar = FKeyBar

-- 6 botões numa fileira a partir de x (coordenadas: BOTTOM da UIParent)
local function LayoutRow6(prefix, first, x, y, btnSc, w, g)
	for k = 0, 5 do
		local b = rawget(_G, prefix .. (first + k))
		if b then PlaceAtUI(b, "BOTTOMLEFT", "BOTTOM", x + k * (w + g), y, btnSc) end
	end
end

-- barras laterais que o modelo puxou: voltam para o lugar do jogo (e a caixa volta a pegar clique)
local SIDE_BARS = { "MultiBarLeft", "MultiBarRight" }
local function RestoreSideBars(keep)
	for _, bn in ipairs(SIDE_BARS) do
		if not (keep and keep[bn]) then
			for i = 1, 12 do
				local b = rawget(_G, bn .. "Button" .. i)
				if b and savedFrames[b] then
					RestoreFrame(b, savedFrames[b])
					savedFrames[b] = nil
				end
			end
			local f = rawget(_G, bn)
			if f and barMouseOff[f] then
				pcall(f.EnableMouse, f, true)
				barMouseOff[f] = nil
			end
		end
	end
end
local function MuteBarBox(bn)
	local f = rawget(_G, bn)
	if type(f) == "table" and f.EnableMouse and f.IsMouseEnabled and f:IsMouseEnabled() then
		barMouseOff[f] = true
		pcall(f.EnableMouse, f, false)
	end
end

-- Aplica o layout completo das barras de ação para o tema ativo.
-- Retorna (bl, br, bb, bt, extraTopY) em coordenadas de UIParent.
local function ApplyClassicBarLayout(th, sc, ox, oy, osc)
	if Locked() or barBusy then return nil end
	local uw = (UIParent and UIParent:GetWidth()) or 1280
	-- No modo Controle (barra radial nativa do Forever ou ConsolePort):
	-- NÃO mexe em MainMenuBar, ActionButton, MicroMenu nem BagsBar (zero taint / zero "ação falhou"!)
	-- Dimensões reais medidas do arco radial do Forever: x = ±295, y = 112..360
	if HasGamepadBar() and (th == "pad_ffxiv" or th == "pad_arpg" or th == "pad_horizon") then
		return uw / 2 - 295, uw / 2 + 295, 112, 360, { cp = true }
	end
	barBusy = true
	barReplaced = true
	osc = osc or 1
	lastBarArgs = { th = th, sc = sc, ox = ox, oy = oy, osc = osc }

	HideAllClassicChrome()
	ParkUtilityBars()

	local blShown = MultiBarShown("MultiBarBottomLeft")
	local brShown = MultiBarShown("MultiBarBottomRight")
	-- Esfera dividida: "info" = painel à direita (clássico) | "below" = painel embaixo |
	-- "bars" = mais botões (sem painel). ("none" era o nome antigo de "below")
	local wmode = th == "split" and (D().splitWings or "info") or "info"
	if wmode == "none" then wmode = "below" end
	local wings = th == "split" and wmode ~= "info"
	if not wings then RestoreSideBars() end

	if wings then
		-- Os blocos 6x2 saem da esfera para fora, um ao lado do outro (os dois iguais;
		-- o "Painel embaixo" só tem o painel de informações a mais, embaixo):
		--   [barra 3] [F1..F6 / 1..6]  (esfera)  [F7..F12 / 7..=] [barra 4]
		--             [   painel de informações (Painel embaixo)   ]
		-- (barra 2 = baixo-esquerda, 3 = baixo-direita, 4 = lateral direita, como no jogo;
		-- a de cima é a das teclas F, ou a barra 2)
		local fbar = FKeyBar()
		local leftList, rightList = {}, {}
		for _, bn in ipairs({ "MultiBarBottomRight", "MultiBarBottomLeft" }) do
			if bn ~= fbar and MultiBarShown(bn) then leftList[#leftList + 1] = bn end
		end
		if fbar ~= "MultiBarRight" and MultiBarShown("MultiBarRight") then rightList[1] = "MultiBarRight" end
		RestoreSideBars({ MultiBarRight = (fbar == "MultiBarRight") or rightList[#rightList] == "MultiBarRight", MultiBarLeft = fbar == "MultiBarLeft" })
		-- blocos de cada lado (o de dentro da esquerda é sempre a barra principal)
		local nL = 1 + #leftList
		local nR = 1 + #rightList
		local orbSz = math.floor(114 * sc * osc + 0.5)
		local ab1 = rawget(_G, "ActionButton1")
		local rawW = (ab1 and ab1.GetWidth and ab1:GetWidth()) or 36
		local rawH = (ab1 and ab1.GetHeight and ab1:GetHeight()) or 36
		local btnSc = (36 / math.max(24, rawW)) * 0.96 * sc
		local gap = math.max(3, math.floor(4 * sc + 0.5))
		local padOut = math.floor(10 * sc + 0.5)
		local padIn = math.floor(20 * sc + 0.5)
		local padY = math.floor(8 * sc + 0.5)
		local sideGap = math.floor(14 * sc + 0.5)
		local edge = math.floor(6 * sc)
		local function WingW(n, gw) return n > 0 and (padIn + n * gw + (n - 1) * sideGap + padOut) or 0 end
		-- não cabe na tela? os botões encolhem até caber
		local gridW = 6 * rawW * btnSc + 5 * gap
		local need = orbSz - 2 * edge + 2 * math.max(WingW(nL, gridW), WingW(nR, gridW))
		if need > uw - 24 then
			local k = (uw - 24) / need
			btnSc = btnSc * k
			gridW = 6 * rawW * btnSc + 5 * gap
		end
		local w, h = rawW * btnSc, rawH * btnSc
		local gridH = 2 * h + gap
		local wingH = math.floor(gridH + padY * 2 + 0.5)
		-- embaixo: o painel (Painel embaixo) ou nada
		local panelH = wmode == "below" and math.floor(84 * sc + 0.5) or 0
		local baseY = 8 + oy
		local hubY = (wmode == "below") and (baseY + panelH + 10) or (14 + oy)
		local gridBot = hubY + math.floor((orbSz - gridH) / 2)
		local topY = gridBot + h + gap
		local inL = ox - orbSz / 2 + edge  -- onde a asa esquerda encosta na esfera
		local inR = ox + orbSz / 2 - edge
		local function LX(k) return inL - padIn - gridW - k * (gridW + sideGap) end
		local function RX(k) return inR + padIn + k * (gridW + sideGap) end
		LayoutRow6("ActionButton", 1, LX(0), gridBot, btnSc, w, gap)
		LayoutRow6("ActionButton", 7, RX(0), gridBot, btnSc, w, gap)
		if fbar then
			LayoutRow6(fbar .. "Button", 1, LX(0), topY, btnSc, w, gap)
			LayoutRow6(fbar .. "Button", 7, RX(0), topY, btnSc, w, gap)
			MuteBarBox(fbar)
		end
		for i, bn in ipairs(rightList) do
			LayoutButtonGrid6x2(bn .. "Button", RX(i), gridBot, btnSc, gap)
			MuteBarBox(bn)
		end
		for i, bn in ipairs(leftList) do
			LayoutButtonGrid6x2(bn .. "Button", LX(i), gridBot, btnSc, gap)
			MuteBarBox(bn)
		end
		local wL, wR = WingW(nL, gridW), WingW(nR, gridW)
		local trayBot = gridBot - padY
		barBusy = false
		local half = math.max(wL, wR) + orbSz / 2
		return uw / 2 + ox - half, uw / 2 + ox + half, baseY, hubY + orbSz, {
			hasExtra = false, hubY = hubY, orbSz = orbSz, bars = true, mode = wmode,
			wingW = math.floor(wL + 0.5), wingW2 = math.floor(wR + 0.5), wingH = wingH,
			trayL = { inL - wL, trayBot }, trayR = { inR, trayBot },
			panelY = baseY, panelH = panelH,
		}
	elseif th == "split" then
		-- Extras (se ativas) em fileiras compactas centralizadas bem embaixo
		local extraSc = 0.84 * sc
		local y = 8 + oy
		local extraBot, extraTop = y, y
		local extraL, extraR = uw / 2 - 200, uw / 2 + 200
		local hasExtra = false
		if brShown then
			local l, r, b, t = LayoutButtonRow("MultiBarBottomRightButton", ox, y, extraSc, 4)
			if l then extraL, extraR, extraTop = l, r, t; y = t + 4; hasExtra = true end
		end
		if blShown then
			local l, r, b, t = LayoutButtonRow("MultiBarBottomLeftButton", ox, y, extraSc, 4)
			if l then extraL, extraR, extraTop = l, r, t; y = t + 4; hasExtra = true end
		end
		-- ActionButton1..12 vão dentro da Asa Esquerda (grade 6x2) medindo o tamanho REAL do botão!
		local orbSz = math.floor(114 * sc * osc + 0.5)
		local hubY = hasExtra and (extraTop + 12) or (14 + oy)
		local ab1 = rawget(_G, "ActionButton1")
		local rawW = (ab1 and ab1.GetWidth and ab1:GetWidth()) or 36
		local rawH = (ab1 and ab1.GetHeight and ab1:GetHeight()) or 36
		local btnSc = (36 / math.max(24, rawW)) * 0.96 * sc
		local gap = math.max(3, math.floor(4 * sc + 0.5))
		local gridW = 6 * (rawW * btnSc) + 5 * gap
		local gridH = 2 * (rawH * btnSc) + gap
		local padOut = math.floor(10 * sc + 0.5)
		local padIn = math.floor(20 * sc + 0.5)
		local padY = math.floor(8 * sc + 0.5)
		local wingW = math.floor(gridW + padOut + padIn + 0.5)
		local wingH = math.floor(gridH + padY * 2 + 0.5)
		local wingLeftFromCenter = ox - (orbSz / 2) + math.floor(6 * sc) - wingW
		local gridBot = hubY + math.floor((orbSz - gridH) / 2)
		LayoutButtonGrid6x2("ActionButton", wingLeftFromCenter + padOut, gridBot, btnSc, gap)
		barBusy = false
		return extraL, extraR, extraBot, extraTop, {
			hasExtra = hasExtra, hubY = hubY, orbSz = orbSz,
			wingW = wingW, wingH = wingH,
		}
	elseif th == "pad_ffxiv" or th == "pad_arpg" or th == "pad_horizon" then
		local ab1 = rawget(_G, "ActionButton1")
		local rawW = (ab1 and ab1.GetWidth and ab1:GetWidth()) or 36
		local rawH = (ab1 and ab1.GetHeight and ab1:GetHeight()) or 36
		local function PlaceExtraAbove(curY)
			local eSc = (30 / math.max(24, rawW)) * sc
			local eL, eR, eB, eT, hasE = uw / 2 - 190, uw / 2 + 190, curY, curY, false
			if blShown then
				local l, r, b, t = LayoutButtonRow("MultiBarBottomLeftButton", ox, curY, eSc, 3)
				if t then eL, eR, eB, eT = l, r, b, t; curY = t + 3; hasE = true end
			end
			if brShown then
				local l, r, b, t = LayoutButtonRow("MultiBarBottomRightButton", ox, curY, eSc, 3)
				if t then eL = math.min(eL, l); eR = math.max(eR, r); if not hasE then eB = b end; eT = t; curY = t + 3; hasE = true end
			end
			return hasE, eL, eR, eB, eT, curY
		end
		if th == "pad_ffxiv" then
			-- 2 Cruzes diamante (D-Pad: 1..4 à esq, Botões: 5..8 à dir) + Ombros (9..10 esq, 11..12 dir)
			local btnSz = 31 * sc
			local btnSc = btnSz / math.max(24, rawW)
			local step = math.floor(29 * sc + 0.5)
			local baseY = 14 + oy
			local cy = baseY + math.floor(52 * sc + 0.5)
			local lx, rx = ox - math.floor(136 * sc + 0.5), ox + math.floor(136 * sc + 0.5)
			local plx, prx = ox - math.floor(204 * sc + 0.5), ox + math.floor(204 * sc + 0.5)
			local pdy = math.floor(18 * sc + 0.5)
			local coords = {
				{ lx, cy + step }, { lx + step, cy }, { lx, cy - step }, { lx - step, cy },
				{ rx, cy + step }, { rx + step, cy }, { rx, cy - step }, { rx - step, cy },
				{ plx, cy + pdy }, { plx, cy - pdy }, { prx, cy + pdy }, { prx, cy - pdy },
			}
			for i = 1, 12 do
				local b = rawget(_G, "ActionButton" .. i)
				if b then
					PlaceAtUI(b, "CENTER", "BOTTOM", coords[i][1], coords[i][2], btnSc)
				end
			end
			local topY = cy + step + math.floor(btnSz / 2 + 0.5) + 4
			local hasE, eL, eR, eB, eT = PlaceExtraAbove(topY + 6)
			local totalTop = hasE and eT or topY
			local halfW = math.floor(224 * sc + 0.5)
			barBusy = false
			return uw / 2 + ox - halfW, uw / 2 + ox + halfW, baseY, totalTop, {
				baseY = baseY, cy = cy, topY = topY, lx = lx, rx = rx, plx = plx, prx = prx,
				crossSz = math.floor((step * 2 + btnSz + 10) + 0.5),
				podW = math.floor(btnSz + 10 + 0.5), podH = math.floor(pdy * 2 + btnSz + 10 + 0.5),
				hasExtra = hasE, extraL = eL, extraR = eR, extraBot = eB, extraTop = eT,
			}
		else
			-- pad_arpg & pad_horizon (sem cross-bar nativo): grade 6x2 limpa e compacta centralizada
			local targetBtn = (th == "pad_arpg" and 35 or 37) * sc
			local btnSc = targetBtn / math.max(24, rawW)
			local gap = math.max(3, math.floor(4 * sc + 0.5))
			local gridW = 6 * (rawW * btnSc) + 5 * gap
			local gridH = 2 * (rawH * btnSc) + gap
			local baseY = (th == "pad_arpg" and 20 or 14) + oy
			local gw, gh = LayoutButtonGrid6x2("ActionButton", ox - gridW / 2, baseY, btnSc, gap)
			gw = gw or gridW
			gh = gh or gridH
			local gl = uw / 2 + ox - gw / 2
			local gr = gl + gw
			local gb = baseY
			local gt = baseY + gh
			local hasE, eL, eR, eB, eT = PlaceExtraAbove(gt + 8)
			barBusy = false
			return gl, gr, gb, gt, {
				podL = gl, podR = gr, podB = gb, podT = gt, podW = gw, podH = gh,
				hasExtra = hasE, extraL = eL, extraR = eR, extraBot = eB, extraTop = eT,
			}
		end
	else
		-- Diablo, Elden/Souls, Tático:
		-- Centraliza ActionButton1..12 + BottomLeft + BottomRight empilhadas no meio!
		local btnSc = 0.94 * sc
		local gap = math.max(3, math.floor(4 * sc + 0.5))
		local baseY = (th == "diablo" and 18 or 10) + oy
		local bl, br, bb, bt = LayoutButtonRow("ActionButton", ox, baseY, btnSc, gap)
		if not bl then
			bl, br, bb, bt = uw / 2 - 220, uw / 2 + 220, baseY, baseY + 36 * btnSc
		end
		local curY = bt + gap
		if blShown then
			local l, r, _, t = LayoutButtonRow("MultiBarBottomLeftButton", ox, curY, btnSc, gap)
			if t then bl, br, bt = math.min(bl, l), math.max(br, r), t; curY = t + gap end
		end
		if brShown then
			local l, r, _, t = LayoutButtonRow("MultiBarBottomRightButton", ox, curY, btnSc, gap)
			if t then bl, br, bt = math.min(bl, l), math.max(br, r), t; curY = t + gap end
		end
		barBusy = false
		return bl, br, bb, bt, nil
	end
end

-- Grifos / leões e barra de XP padrão (quando replaceBar está desligado)
local capHooked = setmetatable({}, { __mode = "k" })
local function ApplyBlizzTrim()
	if ReplaceOn() or HasGamepadBar() then return end
	local hideCaps = NS.db and IsOn() and D().hideEndCaps ~= false
	local caps = {}
	local mab = rawget(_G, "MainActionBar")
	if type(mab) == "table" and mab.EndCaps then caps[#caps + 1] = mab.EndCaps end
	local art = rawget(_G, "MainMenuBarArtFrame")
	if type(art) == "table" then
		if art.LeftEndCap then caps[#caps + 1] = art.LeftEndCap end
		if art.RightEndCap then caps[#caps + 1] = art.RightEndCap end
	end
	for _, n in ipairs({ "MainMenuBarLeftEndCap", "MainMenuBarRightEndCap" }) do
		local f = rawget(_G, n)
		if f then caps[#caps + 1] = f end
	end
	for _, f in ipairs(caps) do
		if not capHooked[f] and f.HookScript then
			capHooked[f] = true
			pcall(f.HookScript, f, "OnShow", function(self)
				if NS.db and IsOn() and not ReplaceOn() and D().hideEndCaps ~= false then pcall(self.SetAlpha, self, 0) end
			end)
		end
		pcall(f.SetAlpha, f, hideCaps and 0 or 1)
	end
	local xpBar = rawget(_G, "MainStatusTrackingBarContainer") or rawget(_G, "StatusTrackingBarManager") or rawget(_G, "MainMenuExpBar")
	if xpBar then
		local th = ThemeKey()
		local hasOwnXP = th == "diablo" or th == "poe" or th == "tactical"
		local hideXP = NS.db and hasOwnXP and D().hideGameXP == true
		pcall(xpBar.SetAlpha, xpBar, hideXP and 0 or 1)
	end
end

-- Mede os limites reais da barra de ação principal (e barra de baixo-esquerda
-- se estiver empilhada logo acima), garantindo ZERO sobreposição
local function MeasureActionBar()
	local b1, b12 = rawget(_G, "ActionButton1"), rawget(_G, "ActionButton12")
	local l, r, b, t
	if b1 and b12 and b1.IsVisible and b1:IsVisible() and b12:IsVisible() then
		local ok1, l1, b1y, w1, h1 = pcall(b1.GetRect, b1)
		local ok2, l2, _, w2, _ = pcall(b12.GetRect, b12)
		if ok1 and ok2 and l1 and l2 and w1 and h1 and w2 then
			local s1 = (b1:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
			l, r = l1 * s1, (l2 + w2) * s1
			b, t = b1y * s1, (b1y + h1) * s1
		end
	end
	if not l then
		local uw = (UIParent and UIParent:GetWidth()) or 1280
		l, r, b, t = uw / 2 - 245, uw / 2 + 245, 16, 60
	end
	-- confere se barras inferiores extras estão empilhadas imediatamente acima
	for _, bn in ipairs({ "MultiBarBottomLeftButton1", "MultiBarBottomRightButton1" }) do
		local bl = rawget(_G, bn)
		if bl and bl.IsVisible and bl:IsVisible() then
			local ok, blx, bly, _, blh = pcall(bl.GetRect, bl)
			if ok and blx and bly and blh then
				local sc = (bl:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
				local blTop = (bly + blh) * sc
				local blBot = bly * sc
				if blBot >= b - 4 and blBot <= t + 24 and math.abs(blx * sc - l) < 120 then
					t = math.max(t, blTop)
				end
			end
		end
	end
	return l, r, b, t
end

------------------------------------------------------------------------
-- Primitivas visuais reutilizáveis (Orbe, Orbe Dividido, Micro-botões)
------------------------------------------------------------------------
local COMBO_ANGLES = { 138, 114, 90, 66, 42 }

-- O redemoinho das esferas gira pelo relógio (não pela animação do jogo): todas as
-- esferas ficam no mesmo ângulo, no mesmo instante e na mesma velocidade. Com a
-- animação do jogo, a do alvo parecia girar mais rápido que a sua (ela dá um
-- "pulinho" a cada troca de alvo, e o giro dela ficava diferente).
local spinners, spinF = {}, nil
local SPIN_STEP = 1 / 30
local function SpinTick(self, e)
	self.acc = (self.acc or 0) + e
	if self.acc < SPIN_STEP then return end
	self.acc = 0
	local t = GetTime()
	for sp in pairs(spinners) do
		local tex = sp.tex
		if tex:IsVisible() then
			pcall(tex.SetRotation, tex, (t * sp.rate) % (2 * math.pi))
		end
	end
end
local function MakeRotAnim(tex, deg, dur)
	if not tex.SetRotation then
		-- (sem SetRotation: a animação do jogo, como antes)
		if not tex.CreateAnimationGroup then return nil end
		local ag = tex:CreateAnimationGroup()
		ag:SetLooping("REPEAT")
		local rot = ag:CreateAnimation("Rotation")
		rot:SetDegrees(deg)
		rot:SetDuration(dur)
		rot:SetOrder(1)
		return ag
	end
	local sp = { tex = tex, rate = math.rad(deg) / dur, playing = false }
	function sp:IsPlaying() return self.playing end
	function sp:Play()
		self.playing = true
		spinners[self] = true
		if not spinF then spinF = CreateFrame("Frame") end
		spinF:SetScript("OnUpdate", SpinTick)
	end
	function sp:Stop()
		self.playing = false
		spinners[self] = nil
		pcall(self.tex.SetRotation, self.tex, 0)
		if spinF and not next(spinners) then spinF:SetScript("OnUpdate", nil) end
	end
	return sp
end

local function SetAnimPlaying(ag, play)
	if not ag then return end
	if play then
		if not ag:IsPlaying() then ag:Play() end
	else
		ag:Stop()
	end
end

local function BuildLiquidChamber(parent, maskFile)
	local bar = CreateFrame("StatusBar", nil, parent)
	bar:SetPoint("CENTER")
	bar:SetOrientation("VERTICAL")
	bar:SetStatusBarTexture(MEDIA .. "orb_swirl")
	bar:SetMinMaxValues(0, 1)
	bar:SetValue(1)
	local mask = bar:CreateMaskTexture()
	mask:SetTexture(maskFile, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mask:SetAllPoints(bar)
	local sTex = bar:GetStatusBarTexture()
	if sTex and sTex.AddMaskTexture then pcall(sTex.AddMaskTexture, sTex, mask) end

	local clip = CreateFrame("Frame", nil, bar)
	clip:SetClipsChildren(true)
	clip:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
	if sTex then clip:SetPoint("TOPRIGHT", sTex, "TOPRIGHT", 0, 0)
	else clip:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, 0) end
	local cmask = clip:CreateMaskTexture()
	cmask:SetTexture(maskFile, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	cmask:SetAllPoints(bar)

	local sw1 = clip:CreateTexture(nil, "ARTWORK")
	sw1:SetTexture(MEDIA .. "orb_swirl")
	sw1:SetBlendMode("ADD")
	sw1:SetAlpha(0.32)
	sw1:SetPoint("CENTER", bar, "CENTER")
	if sw1.AddMaskTexture then pcall(sw1.AddMaskTexture, sw1, cmask) end

	local sw2 = clip:CreateTexture(nil, "ARTWORK")
	sw2:SetTexture(MEDIA .. "orb_swirl")
	sw2:SetBlendMode("BLEND")
	sw2:SetAlpha(0.24)
	sw2:SetPoint("CENTER", bar, "CENTER")
	if sw2.AddMaskTexture then pcall(sw2.AddMaskTexture, sw2, cmask) end

	return {
		bar = bar, clip = clip, sw1 = sw1, sw2 = sw2, mask = mask, cmask = cmask,
		ag1 = MakeRotAnim(sw1, 360, 22),
		ag2 = MakeRotAnim(sw2, -360, 34),
	}
end

local function SizeChamber(ch, inner, swirlOn)
	ch.bar:SetSize(inner, inner)
	ch.sw1:SetSize(inner * 1.08, inner * 1.08)
	ch.sw2:SetSize(inner * 1.14, inner * 1.14)
	ch.sw1:SetShown(swirlOn)
	ch.sw2:SetShown(swirlOn)
	SetAnimPlaying(ch.ag1, swirlOn)
	SetAnimPlaying(ch.ag2, swirlOn)
end

local function TintChamber(ch, r, g, b)
	ch.bar:SetStatusBarColor(r, g, b)
	ch.sw1:SetVertexColor(math.min(1, r * 1.25 + 0.15), math.min(1, g * 1.25 + 0.15), math.min(1, b * 1.25 + 0.15))
	ch.sw2:SetVertexColor(r * 0.72, g * 0.72, b * 0.72)
end

-- contorno das esferas: o mesmo anel em todas; com "Sua borda e o anel do retrato"
-- (Cor da classe) ligado, na cor da classe (o alvo: só quando é jogador, com a opção dele)
local ringOrbs = setmetatable({}, { __mode = "k" })
local function TintRing(orb)
	local t = orb and orb.bezel
	if not t then return end
	local unit = orb.ringUnit or "player"
	local fr = NS.db and NS.db.frames
	local r, g, b
	if fr and ((unit == "player" and fr.playerBorder ~= false) or (unit ~= "player" and fr.targetBorder ~= false)) then
		local okP, isP = true, true
		if unit ~= "player" then okP, isP = pcall(UnitIsPlayer, unit) end
		if okP and not IsSecret(isP) and isP == true then r, g, b = ClassColor(unit) end
	end
	if r then
		pcall(t.SetDesaturated, t, true)
		t:SetVertexColor(0.35 + 0.65 * r, 0.35 + 0.65 * g, 0.35 + 0.65 * b)
	else
		pcall(t.SetDesaturated, t, false)
		t:SetVertexColor(1, 1, 1)
	end
end
function OB.Retint()
	for orb in pairs(ringOrbs) do TintRing(orb) end
end

local function BuildFullOrb(orb, opts)
	opts = opts or {}
	local bowl = orb:CreateTexture(nil, "BACKGROUND")
	bowl:SetTexture(MEDIA .. "orb_mask")
	bowl:SetVertexColor(0.05, 0.04, 0.05, 0.92)
	bowl:SetPoint("CENTER")
	orb.bowl = bowl

	orb.ch = BuildLiquidChamber(orb, MEDIA .. "orb_mask")
	orb.bar = orb.ch.bar

	-- Arco de Escudo de Energia (Path of Exile — absorção real!)
	if opts.esArc then
		local esF = CreateFrame("Frame", nil, orb)
		esF:SetAllPoints(orb)
		esF:SetFrameLevel(orb.bar:GetFrameLevel() + 1)
		local es = esF:CreateTexture(nil, "ARTWORK")
		es:SetTexture(MEDIA .. "orb_es_arc")
		es:SetPoint("CENTER")
		es:Hide()
		orb.es = es
	end

	local glassF = CreateFrame("Frame", nil, orb)
	glassF:SetAllPoints(orb)
	glassF:SetFrameLevel(orb.bar:GetFrameLevel() + 2)
	local gloss = glassF:CreateTexture(nil, "ARTWORK")
	gloss:SetTexture(MEDIA .. "orb_gloss")
	gloss:SetPoint("CENTER")
	orb.gloss = gloss

	local bezelF = CreateFrame("Frame", nil, orb)
	bezelF:SetAllPoints(orb)
	bezelF:SetFrameLevel(orb.bar:GetFrameLevel() + 4)
	local bezel = bezelF:CreateTexture(nil, "ARTWORK")
	bezel:SetAllPoints(bezelF)
	orb.bezel = bezel

	local textF = CreateFrame("Frame", nil, orb)
	textF:SetAllPoints(orb)
	textF:SetFrameLevel(orb.bar:GetFrameLevel() + 6)
	local valT = textF:CreateFontString(nil, "OVERLAY")
	valT:SetFont(FONT, 13, "OUTLINE")
	valT:SetTextColor(1, 1, 1)
	local pctT = textF:CreateFontString(nil, "OVERLAY")
	pctT:SetFont(FONT, 11, "OUTLINE")
	pctT:SetTextColor(0.95, 0.90, 0.80)
	orb.valText, orb.pctText = valT, pctT

	if opts.combo then
		local cf = CreateFrame("Frame", nil, orb)
		cf:SetAllPoints(orb)
		cf:SetFrameLevel(orb.bar:GetFrameLevel() + 8)
		local dots = {}
		for i = 1, 5 do
			local dot = cf:CreateTexture(nil, "OVERLAY")
			dot:SetTexture(MEDIA .. "orb_combo")
			dots[i] = dot
		end
		cf:Hide()
		orb.comboF, orb.combos = cf, dots
	end
end

local RING = MEDIA .. "orb_ring"
local function StyleFullOrb(orb, size, bezelTex, innerFrac, swirlOn, textMode)
	-- o anel tem uma margem vazia em volta (raio 108 de 128): recorta a margem e o
	-- líquido cresce junto, para a esfera ocupar o quadro inteiro como o contorno antigo
	local ring = bezelTex == RING
	if ring then innerFrac = math.max(innerFrac, 0.80) end
	local inner = math.floor(size * innerFrac + 0.5)
	orb.inner = inner
	orb:SetSize(size, size)
	orb.bowl:SetSize(inner, inner)
	SizeChamber(orb.ch, inner, swirlOn)
	if orb.es then orb.es:SetSize(inner, inner) end
	orb.gloss:SetSize(inner, inner)
	orb.bezel:SetTexture(bezelTex)
	if ring then orb.bezel:SetTexCoord(0.074, 0.926, 0.074, 0.926) else orb.bezel:SetTexCoord(0, 1, 0, 1) end
	ringOrbs[orb] = true
	TintRing(orb)

	local big = math.max(9, math.min(18, math.floor(size * 0.125 + 0.5)))
	local small = math.max(8, math.min(14, math.floor(size * 0.10 + 0.5)))
	orb.valText:SetFont(FONT, big, "OUTLINE")
	orb.pctText:SetFont(FONT, small, "OUTLINE")
	orb.valText:ClearAllPoints()
	orb.pctText:ClearAllPoints()
	if textMode == "both" then
		orb.valText:SetPoint("CENTER", 0, math.floor(big * 0.45))
		orb.pctText:SetPoint("CENTER", 0, -math.floor(small * 0.58))
		orb.valText:Show(); orb.pctText:Show()
	elseif textMode == "num" then
		orb.valText:SetPoint("CENTER", 0, 0)
		orb.valText:Show(); orb.pctText:Hide()
	elseif textMode == "pct" then
		orb.pctText:SetFont(FONT, big, "OUTLINE")
		orb.pctText:SetPoint("CENTER", 0, 0)
		orb.valText:Hide(); orb.pctText:Show()
	else
		orb.valText:Hide(); orb.pctText:Hide()
	end
	if orb.combos then
		local dotSz = math.max(10, math.min(20, math.floor(size * 0.14 + 0.5)))
		local rad = size * 0.44
		for i, dot in ipairs(orb.combos) do
			local a = math.rad(COMBO_ANGLES[i])
			dot:SetSize(dotSz, dotSz)
			dot:ClearAllPoints()
			dot:SetPoint("CENTER", orb, "CENTER", math.cos(a) * rad, math.sin(a) * rad)
		end
	end
end

-- Orbe Central Dividido (Metade esquerda = Vida, Metade direita = Recurso)
local function BuildSplitOrb(orb)
	local bowl = orb:CreateTexture(nil, "BACKGROUND")
	bowl:SetTexture(MEDIA .. "orb_mask")
	bowl:SetVertexColor(0.05, 0.04, 0.05, 0.94)
	bowl:SetPoint("CENTER")
	orb.bowl = bowl

	orb.hpCh = BuildLiquidChamber(orb, MEDIA .. "orb_mask_left")
	orb.powCh = BuildLiquidChamber(orb, MEDIA .. "orb_mask_right")

	local glassF = CreateFrame("Frame", nil, orb)
	glassF:SetAllPoints(orb)
	glassF:SetFrameLevel(orb.hpCh.bar:GetFrameLevel() + 2)
	local gloss = glassF:CreateTexture(nil, "ARTWORK")
	gloss:SetTexture(MEDIA .. "orb_gloss")
	gloss:SetPoint("CENTER")
	orb.gloss = gloss

	local bezelF = CreateFrame("Frame", nil, orb)
	bezelF:SetAllPoints(orb)
	bezelF:SetFrameLevel(orb.hpCh.bar:GetFrameLevel() + 4)
	local bezel = bezelF:CreateTexture(nil, "ARTWORK")
	bezel:SetTexture(MEDIA .. "orb_split")
	bezel:SetAllPoints(bezelF)
	orb.bezel = bezel

	local textF = CreateFrame("Frame", nil, orb)
	textF:SetAllPoints(orb)
	textF:SetFrameLevel(orb.hpCh.bar:GetFrameLevel() + 6)
	local hpV = textF:CreateFontString(nil, "OVERLAY")
	hpV:SetFont(FONT, 10, "OUTLINE")
	hpV:SetTextColor(1, 1, 1)
	local hpT = textF:CreateFontString(nil, "OVERLAY")
	hpT:SetFont(FONT, 10, "OUTLINE")
	hpT:SetTextColor(1, 0.92, 0.88)
	local powV = textF:CreateFontString(nil, "OVERLAY")
	powV:SetFont(FONT, 10, "OUTLINE")
	powV:SetTextColor(1, 1, 1)
	local powT = textF:CreateFontString(nil, "OVERLAY")
	powT:SetFont(FONT, 10, "OUTLINE")
	powT:SetTextColor(0.88, 0.94, 1)
	orb.hpVal, orb.hpPct, orb.hpText = hpV, hpT, hpT
	orb.powVal, orb.powPct, orb.powText = powV, powT, powT

	-- 5 gemas de combo em arco no topo da esfera central
	local cf = CreateFrame("Frame", nil, orb)
	cf:SetAllPoints(orb)
	cf:SetFrameLevel(orb.hpCh.bar:GetFrameLevel() + 8)
	local dots = {}
	for i = 1, 5 do
		local dot = cf:CreateTexture(nil, "OVERLAY")
		dot:SetTexture(MEDIA .. "orb_combo")
		dots[i] = dot
	end
	cf:Hide()
	orb.comboF, orb.combos = cf, dots
end

local function StyleSplitOrb(orb, size, swirlOn, textMode)
	orb._sty = { size, swirlOn, textMode }
	local inner = math.floor(size * 0.70 + 0.5)
	orb:SetSize(size, size)
	orb.bowl:SetSize(inner, inner)
	SizeChamber(orb.hpCh, inner, swirlOn)
	SizeChamber(orb.powCh, inner, swirlOn)
	orb.gloss:SetSize(inner, inner)
	local fsz = math.max(8, math.min(12, math.floor(size * 0.090 + 0.5)))
	local ps = math.max(7, fsz - 1)
	local dx = math.floor(inner * 0.25)
	local dy = math.max(5, math.floor(fsz * 0.58 + 0.5))
	-- inteira de vida (alvo sem recurso): os números da vida no meio, os do recurso somem
	local full = orb.full
	if full then
		dx = 0
		fsz = math.max(9, math.min(18, math.floor(size * 0.125 + 0.5)))
		ps = math.max(8, math.min(14, math.floor(size * 0.10 + 0.5)))
		dy = math.floor(fsz * 0.45)
	end
	orb.hpVal:SetFont(FONT, fsz, "OUTLINE")
	orb.hpPct:SetFont(FONT, textMode == "both" and ps or fsz, "OUTLINE")
	orb.powVal:SetFont(FONT, fsz, "OUTLINE")
	orb.powPct:SetFont(FONT, textMode == "both" and ps or fsz, "OUTLINE")
	orb.hpVal:ClearAllPoints(); orb.hpPct:ClearAllPoints()
	orb.powVal:ClearAllPoints(); orb.powPct:ClearAllPoints()
	if textMode == "off" then
		orb.hpVal:Hide(); orb.hpPct:Hide(); orb.powVal:Hide(); orb.powPct:Hide()
	elseif textMode == "pct" then
		orb.hpVal:Hide(); orb.powVal:Hide()
		orb.hpPct:SetPoint("CENTER", -dx, 0); orb.hpPct:Show()
		orb.powPct:SetPoint("CENTER", dx, 0); orb.powPct:Show()
	elseif textMode == "num" then
		orb.hpPct:Hide(); orb.powPct:Hide()
		orb.hpVal:SetPoint("CENTER", -dx, 0); orb.hpVal:Show()
		orb.powVal:SetPoint("CENTER", dx, 0); orb.powVal:Show()
	else
		orb.hpVal:SetPoint("CENTER", -dx, dy); orb.hpVal:Show()
		orb.hpPct:SetPoint("CENTER", -dx, -dy); orb.hpPct:Show()
		orb.powVal:SetPoint("CENTER", dx, dy); orb.powVal:Show()
		orb.powPct:SetPoint("CENTER", dx, -dy); orb.powPct:Show()
	end
	if full then orb.powVal:Hide(); orb.powPct:Hide() end
	local dotSz = math.max(10, math.min(18, math.floor(size * 0.135 + 0.5)))
	local rad = size * 0.52
	for i, dot in ipairs(orb.combos) do
		local a = math.rad(COMBO_ANGLES[i])
		dot:SetSize(dotSz, dotSz)
		dot:ClearAllPoints()
		dot:SetPoint("CENTER", orb, "CENTER", math.cos(a) * rad, math.sin(a) * rad)
	end
	ringOrbs[orb] = true
	TintRing(orb)
end

-- esfera dividida inteira de vida (o alvo não tem recurso: mob sem mana) ou de volta
-- às duas metades. extra = outras câmaras da metade da vida (o rastro do dano)
local function SplitFull(orb, full, extra)
	full = full and true or false
	if not orb or not orb.hpCh or orb.full == full then return end
	orb.full = full
	local file = MEDIA .. (full and "orb_mask" or "orb_mask_left")
	for _, ch in ipairs({ orb.hpCh, extra or false }) do
		if ch and ch.mask then
			ch.mask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			ch.cmask:SetTexture(file, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		end
	end
	orb.powCh.bar:SetShown(not full)
	-- o mesmo anel, sem a barra do meio
	orb.bezel:SetTexture(MEDIA .. (full and "orb_ring" or "orb_split"))
	TintRing(orb)
	if orb._sty then StyleSplitOrb(orb, orb._sty[1], orb._sty[2], orb._sty[3]) end
end

local function PaintCombos(comboF, combos, cur, max)
	if not (comboF and combos) then return end
	if not max or max <= 0 then comboF:Hide(); return end
	local n = math.min(5, max)
	comboF:Show()
	for i = 1, 5 do
		local dot = combos[i]
		if i > n then
			dot:Hide()
		else
			dot:Show()
			if cur >= i then
				if i == n then dot:SetVertexColor(1.00, 0.36, 0.14, 1)
				else dot:SetVertexColor(1.00, 0.86, 0.18, 1) end
			else
				dot:SetVertexColor(0.20, 0.18, 0.16, 0.72)
			end
		end
	end
end

-- Micro-botões clicáveis de interface (Ficha, Talentos, Magias, Missões, Bolsas)
local MICRO_BTNS = {
	{ icon = "Interface\\Icons\\INV_Helmet_03",         tip = "CHARACTER_BUTTON", fn = function() if ToggleCharacter then ToggleCharacter("PaperDollFrame") end end },
	{ icon = "Interface\\Icons\\Ability_Marksmanship",  tip = "TALENTS_BUTTON",   fn = function() if ToggleTalentFrame then ToggleTalentFrame() elseif PlayerSpellsUtil and PlayerSpellsUtil.ToggleClassTalentOrSpecFrame then PlayerSpellsUtil.ToggleClassTalentOrSpecFrame() end end },
	{ icon = "Interface\\Icons\\INV_Misc_Book_09",      tip = "SPELLBOOK_ABILITIES_BUTTON", fn = function() if ToggleSpellBook then ToggleSpellBook("spell") elseif PlayerSpellsUtil and PlayerSpellsUtil.ToggleSpellBookFrame then PlayerSpellsUtil.ToggleSpellBookFrame() end end },
	{ icon = "Interface\\Icons\\INV_Misc_Note_01",      tip = "QUESTLOG_BUTTON",  fn = function() if ToggleQuestLog then ToggleQuestLog() end end },
	{ icon = "Interface\\Icons\\INV_Misc_Bag_08",       tip = "BACKPACK_TOOLTIP", fn = function() if ToggleAllBags then ToggleAllBags() end end },
}
local function BuildMicroRow(parent, sz, gap)
	local row = CreateFrame("Frame", nil, parent)
	row:SetSize(#MICRO_BTNS * sz + (#MICRO_BTNS - 1) * gap, sz)
	for i, m in ipairs(MICRO_BTNS) do
		local b = CreateFrame("Button", nil, row)
		b:SetSize(sz, sz)
		b:SetPoint("LEFT", (i - 1) * (sz + gap), 0)
		UI.Box(b, { 0.42, 0.34, 0.20, 0.9 }, { 0.06, 0.05, 0.05, 0.95 })
		local tx = b:CreateTexture(nil, "ARTWORK")
		tx:SetPoint("TOPLEFT", 2, -2)
		tx:SetPoint("BOTTOMRIGHT", -2, 2)
		tx:SetTexture(m.icon)
		tx:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
		b:SetScript("OnClick", function() pcall(m.fn) end)
		b:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(rawget(_G, m.tip) or "", 1, 0.85, 0.3)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	return row
end

-- Barra de XP decorativa (com opção de 10 segmentos estilo Path of Exile)
local function BuildXPBar(parent, segments, col)
	local xp = CreateFrame("StatusBar", nil, parent)
	xp:SetStatusBarTexture(BAR_TEX)
	xp:SetStatusBarColor(col[1], col[2], col[3])
	xp:SetMinMaxValues(0, 1)
	xp:SetValue(0)
	local bg = xp:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.04, 0.03, 0.03, 0.92)
	UI.Border(xp, { 0.34, 0.26, 0.14, 0.9 }, 0, "BORDER")
	-- o bônus de descanso: trecho azul-claro logo depois da parte cheia (como no jogo)
	xp.restTex = xp:CreateTexture(nil, "BORDER", nil, 2)
	xp.restTex:SetTexture(BAR_TEX)
	xp.restTex:SetVertexColor(0.30, 0.58, 1, 0.45)
	xp.restTex:Hide()
	xp.ticks = {}
	if segments and segments > 1 then
		for i = 1, segments - 1 do
			local tk = xp:CreateTexture(nil, "OVERLAY")
			tk:SetWidth(1)
			tk:SetColorTexture(0, 0, 0, 0.78)
			xp.ticks[i] = tk
		end
	end
	xp.LayoutTicks = function(self)
		local w = self:GetWidth() or 0
		if w <= 0 or #self.ticks == 0 then return end
		local step = w / (#self.ticks + 1)
		for i, tk in ipairs(self.ticks) do
			tk:ClearAllPoints()
			tk:SetPoint("TOPLEFT", self, "TOPLEFT", math.floor(step * i + 0.5), 0)
			tk:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", math.floor(step * i + 0.5), 0)
		end
	end
	return xp
end

------------------------------------------------------------------------
-- Construção dos 5 Layouts Reais
------------------------------------------------------------------------
local holder, trays
local ui = {} -- referências de cada layout criado sob demanda
local pending = false

local function MakeUnitClick(parent, name, unit)
	local f = CreateFrame("Button", name, parent, "SecureUnitButtonTemplate")
	f:SetFrameStrata("LOW")
	f:SetAttribute("unit", unit)
	f:SetAttribute("*type1", "target")
	f:SetAttribute("*type2", "togglemenu")
	f:RegisterForClicks("AnyUp")
	return f
end

-- 1 & 2) DIABLO & PATH OF EXILE (Orbes laterais + Bandeja Gótica / Wraeclast atrás da barra)
local function EnsureDualOrbs()
	if ui.dual then return ui.dual end
	local root = CreateFrame("Frame", nil, holder)
	root:SetAllPoints(holder)
	root:Hide()

	-- Bandeja decorativa em BACKGROUND (fica ATRÁS das barras de ação, nunca bloqueia clique)
	local tray = CreateFrame("Frame", nil, trays)
	tray:SetFrameStrata("BACKGROUND")
	tray:EnableMouse(false)
	tray.bg = tray:CreateTexture(nil, "BACKGROUND")
	tray.bg:SetAllPoints()
	tray.topTrim = tray:CreateTexture(nil, "BORDER")
	tray.topTrim:SetHeight(2)
	tray.topTrim:SetPoint("TOPLEFT", 2, -1)
	tray.topTrim:SetPoint("TOPRIGHT", -2, -1)
	tray.botTrim = tray:CreateTexture(nil, "BORDER")
	tray.botTrim:SetHeight(2)
	tray.botTrim:SetPoint("BOTTOMLEFT", 2, 1)
	tray.botTrim:SetPoint("BOTTOMRIGHT", -2, 1)
	UI.Border(tray, { 0, 0, 0, 0.95 }, 0, "BORDER")
	-- 5 nichos decorativos de frasco (estilo PoE) na ponta esquerda da bandeja
	tray.flasks = {}
	for i = 1, 5 do
		local fl = tray:CreateTexture(nil, "ARTWORK")
		fl:SetSize(8, 12)
		fl:SetColorTexture(0.32, 0.24, 0.14, 0.45)
		fl:SetPoint("TOPLEFT", 12 + (i - 1) * 11, -4)
		fl:Hide()
		tray.flasks[i] = fl
	end
	tray.xp = BuildXPBar(tray, 10, { 0.80, 0.62, 0.18 })
	tray.xp:SetHeight(6)
	tray.xp:SetPoint("BOTTOMLEFT", 6, 3)
	tray.xp:SetPoint("BOTTOMRIGHT", -6, 3)
	tray:Hide()

	local left = MakeUnitClick(root, "EngenhocaHudOrbLeft", "player")
	BuildFullOrb(left, { esArc = true })
	local right = CreateFrame("Frame", "EngenhocaHudOrbRight", root)
	right:SetFrameStrata("LOW")
	BuildFullOrb(right, { combo = true })

	-- Mini-barra de Alvo discreta acima da barra (no tema PoE quando tem alvo)
	local tgt = MakeUnitClick(root, "EngenhocaHudDualTarget", "target")
	tgt:SetSize(220, 20)
	UI.Box(tgt, { 0.48, 0.36, 0.18, 0.95 }, { 0.05, 0.04, 0.04, 0.92 })
	tgt.bar = CreateFrame("StatusBar", nil, tgt)
	tgt.bar:SetPoint("TOPLEFT", 2, -2); tgt.bar:SetPoint("BOTTOMRIGHT", -2, 2)
	tgt.bar:SetStatusBarTexture(BAR_TEX)
	tgt.bar:SetMinMaxValues(0, 1); tgt.bar:SetValue(1)
	tgt.name = tgt.bar:CreateFontString(nil, "OVERLAY")
	tgt.name:SetFont(FONT, 10, "OUTLINE")
	tgt.name:SetWordWrap(false)
	tgt.name:SetPoint("LEFT", 6, 0)
	tgt.name:SetJustifyH("LEFT")
	tgt.pct = tgt.bar:CreateFontString(nil, "OVERLAY")
	tgt.pct:SetFont(FONT, 10, "OUTLINE")
	tgt.pct:SetPoint("RIGHT", -6, 0)
	tgt.name:SetPoint("RIGHT", tgt.pct, "LEFT", -6, 0)
	tgt:Hide()

	ui.dual = { root = root, tray = tray, left = left, right = right, tgt = tgt }
	return ui.dual
end

-- 3) ESFERA DIVIDIDA CENTRAL (Vida Esq + Recurso Dir + Asa Esq Skills + Asa Dir Interface/Alvo)
local function EnsureSplit()
	if ui.split then return ui.split end
	local root = CreateFrame("Frame", nil, holder)
	root:SetAllPoints(holder)
	root:Hide()

	-- Bandejas de fundo em BACKGROUND (para Skills 6x2 à esq. e barras extras embaixo)
	local skillTray = CreateFrame("Frame", nil, trays)
	skillTray:SetFrameStrata("BACKGROUND")
	skillTray:EnableMouse(false)
	UI.Box(skillTray, { 0.52, 0.42, 0.22, 0.95 }, { 0.05, 0.045, 0.04, 0.90 })
	local stTop = skillTray:CreateTexture(nil, "ARTWORK")
	stTop:SetHeight(2); stTop:SetPoint("TOPLEFT", 1, -1); stTop:SetPoint("TOPRIGHT", -1, -1)
	stTop:SetColorTexture(0.76, 0.62, 0.30, 0.65)
	skillTray:Hide()

	-- Asa Direita de botões (modo "botões dos dois lados")
	local skillTray2 = CreateFrame("Frame", nil, trays)
	skillTray2:SetFrameStrata("BACKGROUND")
	skillTray2:EnableMouse(false)
	UI.Box(skillTray2, { 0.52, 0.42, 0.22, 0.95 }, { 0.05, 0.045, 0.04, 0.90 })
	local st2Top = skillTray2:CreateTexture(nil, "ARTWORK")
	st2Top:SetHeight(2); st2Top:SetPoint("TOPLEFT", 1, -1); st2Top:SetPoint("TOPRIGHT", -1, -1)
	st2Top:SetColorTexture(0.76, 0.62, 0.30, 0.65)
	skillTray2:Hide()

	local extraTray = CreateFrame("Frame", nil, trays)
	extraTray:SetFrameStrata("BACKGROUND")
	extraTray:EnableMouse(false)
	UI.Box(extraTray, { 0.38, 0.30, 0.16, 0.85 }, { 0.04, 0.035, 0.035, 0.84 })
	extraTray:Hide()

	local center = MakeUnitClick(root, "EngenhocaHudSplitOrb", "player")
	BuildSplitOrb(center)

	-- Asa Esquerda flutuante (usada só quando "Substituir barra clássica" está desligado)
	local leftW = CreateFrame("Frame", nil, root)
	leftW:SetFrameStrata("LOW")
	leftW:SetSize(184, 58)
	UI.Box(leftW, { 0.52, 0.42, 0.22, 0.95 }, { 0.05, 0.045, 0.04, 0.90 })
	local lTop = leftW:CreateTexture(nil, "ARTWORK")
	lTop:SetHeight(2); lTop:SetPoint("TOPLEFT", 1, -1); lTop:SetPoint("TOPRIGHT", -1, -1)
	lTop:SetColorTexture(0.76, 0.62, 0.30, 0.65)
	leftW.name = leftW:CreateFontString(nil, "OVERLAY")
	leftW.name:SetFont(FONT, 11, "OUTLINE")
	leftW.name:SetPoint("TOPLEFT", 8, -7)
	leftW.name:SetPoint("RIGHT", -18, 0)
	leftW.name:SetJustifyH("LEFT")
	leftW.micro = BuildMicroRow(leftW, 24, 5)
	leftW.micro:SetPoint("BOTTOMLEFT", 8, 7)

	-- Asa Direita: Interface (Nome, Status, Alvo clicável, Micro-botões e XP)
	local rightW = CreateFrame("Frame", nil, root)
	rightW:SetFrameStrata("LOW")
	rightW:SetSize(252, 88)
	UI.Box(rightW, { 0.52, 0.42, 0.22, 0.95 }, { 0.05, 0.045, 0.04, 0.90 })
	local rTop = rightW:CreateTexture(nil, "ARTWORK")
	rTop:SetHeight(2); rTop:SetPoint("TOPLEFT", 1, -1); rTop:SetPoint("TOPRIGHT", -1, -1)
	rTop:SetColorTexture(0.76, 0.62, 0.30, 0.65)

	rightW.pname = rightW:CreateFontString(nil, "OVERLAY")
	rightW.pname:SetFont(FONT, 10, "OUTLINE")
	rightW.pname:SetPoint("TOPLEFT", 14, -7)
	rightW.pname:SetJustifyH("LEFT")

	rightW.stats = rightW:CreateFontString(nil, "OVERLAY")
	rightW.stats:SetFont(FONT, 9, "OUTLINE")
	rightW.stats:SetTextColor(0.92, 0.86, 0.72)
	rightW.stats:SetPoint("TOPRIGHT", -8, -7)
	rightW.stats:SetJustifyH("RIGHT")

	local tgt = MakeUnitClick(rightW, "EngenhocaHudSplitTarget", "target")
	tgt:SetPoint("TOPLEFT", 14, -24)
	tgt:SetPoint("TOPRIGHT", -8, -24)
	tgt:SetHeight(20)
	UI.Box(tgt, { 0.35, 0.28, 0.16, 0.95 }, { 0.07, 0.05, 0.05, 0.95 })
	tgt.bar = CreateFrame("StatusBar", nil, tgt)
	tgt.bar:SetPoint("TOPLEFT", 1, -1); tgt.bar:SetPoint("BOTTOMRIGHT", -1, 1)
	tgt.bar:SetStatusBarTexture(BAR_TEX)
	tgt.bar:SetMinMaxValues(0, 1); tgt.bar:SetValue(1)
	tgt.name = tgt.bar:CreateFontString(nil, "OVERLAY")
	tgt.name:SetFont(FONT, 10, "OUTLINE")
	tgt.name:SetWordWrap(false)
	tgt.name:SetPoint("LEFT", 5, 0)
	tgt.name:SetJustifyH("LEFT")
	tgt.pct = tgt.bar:CreateFontString(nil, "OVERLAY")
	tgt.pct:SetFont(FONT, 10, "OUTLINE")
	tgt.pct:SetPoint("RIGHT", -4, 0)
	tgt.name:SetPoint("RIGHT", tgt.pct, "LEFT", -4, 0)
	tgt:Hide()

	rightW.idle = rightW:CreateFontString(nil, "OVERLAY")
	rightW.idle:SetFont(FONT, 10, "OUTLINE")
	rightW.idle:SetTextColor(0.62, 0.58, 0.50)
	rightW.idle:SetPoint("TOPLEFT", 14, -28)
	rightW.idle:SetText(L.ORB_NO_TARGET)

	rightW.micro = BuildMicroRow(rightW, 24, 6)
	rightW.micro:SetPoint("BOTTOMLEFT", 14, 12)

	rightW.xp = BuildXPBar(rightW, 10, { 0.78, 0.62, 0.22 })
	rightW.xp:SetHeight(5)
	rightW.xp:SetPoint("BOTTOMLEFT", 12, 3)
	rightW.xp:SetPoint("BOTTOMRIGHT", -6, 3)

	ui.split = {
		root = root, tray = skillTray, tray2 = skillTray2, extraTray = extraTray,
		center = center, leftW = leftW, rightW = rightW, tgt = tgt,
	}
	return ui.split
end

-- 4) ELDEN / SOULS (Medalhão Dourado + Barras Horizontais Finas + Rastro Dourado de Dano!)
local function EnsureSouls()
	if ui.souls then return ui.souls end
	local root = CreateFrame("Frame", nil, holder)
	root:SetAllPoints(holder)
	root:Hide()

	local box = CreateFrame("Frame", "EngenhocaHudSouls", root)
	box:SetFrameStrata("LOW")
	box:SetSize(330, 82)

	-- Medalhão clicável à esquerda (Great Rune + emblema da classe + nível)
	local med = MakeUnitClick(box, "EngenhocaHudSoulsMedallion", "player")
	med:SetSize(68, 68)
	med:SetPoint("LEFT", 0, 4)
	med.crest = med:CreateTexture(nil, "ARTWORK", nil, 0)
	med.crest:SetAllPoints()
	med.crest:SetTexture(MEDIA .. "souls_crest")
	med.clsBg = med:CreateTexture(nil, "ARTWORK", nil, 2)
	med.clsBg:SetSize(32, 32)
	med.clsBg:SetPoint("CENTER")
	ApplyPlayerClassCrest(med.clsBg)
	local mm = med:CreateMaskTexture()
	mm:SetTexture(MEDIA .. "orb_mask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	mm:SetAllPoints(med.clsBg)
	if med.clsBg.AddMaskTexture then pcall(med.clsBg.AddMaskTexture, med.clsBg, mm) end
	med.lvl = med:CreateFontString(nil, "OVERLAY")
	med.lvl:SetFont(FONT, 10, "OUTLINE")
	med.lvl:SetTextColor(0.95, 0.84, 0.45)
	med.lvl:SetPoint("BOTTOM", 0, 2)

	-- Barra de Vida fina estilo Dark Souls / Elden Ring + Rastro dourado de dano
	local hpWrap = CreateFrame("Frame", nil, box)
	hpWrap:SetSize(256, 15)
	hpWrap:SetPoint("TOPLEFT", med, "TOPRIGHT", -6, -12)
	UI.Box(hpWrap, { 0.48, 0.39, 0.22, 0.95 }, { 0.06, 0.04, 0.04, 0.94 })
	local hpTrail = CreateFrame("StatusBar", nil, hpWrap)
	hpTrail:SetPoint("TOPLEFT", 1, -1); hpTrail:SetPoint("BOTTOMRIGHT", -1, 1)
	hpTrail:SetStatusBarTexture(BAR_TEX)
	hpTrail:SetStatusBarColor(0.92, 0.72, 0.22, 0.95)
	hpTrail:SetMinMaxValues(0, 1); hpTrail:SetValue(1)
	local hpBar = CreateFrame("StatusBar", nil, hpWrap)
	hpBar:SetPoint("TOPLEFT", 1, -1); hpBar:SetPoint("BOTTOMRIGHT", -1, 1)
	hpBar:SetFrameLevel(hpTrail:GetFrameLevel() + 1)
	hpBar:SetStatusBarTexture(BAR_TEX)
	hpBar:SetMinMaxValues(0, 1); hpBar:SetValue(1)
	local hpTxt = hpBar:CreateFontString(nil, "OVERLAY")
	hpTxt:SetFont(FONT, 10, "OUTLINE")
	hpTxt:SetPoint("RIGHT", -5, 0)

	-- Barra de Recurso (Mana / Fúria / Energia) fina logo abaixo
	local powWrap = CreateFrame("Frame", nil, box)
	powWrap:SetSize(228, 11)
	powWrap:SetPoint("TOPLEFT", hpWrap, "BOTTOMLEFT", 0, -4)
	UI.Box(powWrap, { 0.42, 0.35, 0.20, 0.9 }, { 0.04, 0.04, 0.06, 0.94 })
	local powBar = CreateFrame("StatusBar", nil, powWrap)
	powBar:SetPoint("TOPLEFT", 1, -1); powBar:SetPoint("BOTTOMRIGHT", -1, 1)
	powBar:SetStatusBarTexture(BAR_TEX)
	powBar:SetMinMaxValues(0, 1); powBar:SetValue(1)
	local powTxt = powBar:CreateFontString(nil, "OVERLAY")
	powTxt:SetFont(FONT, 9, "OUTLINE")
	powTxt:SetPoint("RIGHT", -4, 0)

	-- 3ª faixa fina: XP (dourado) ou 5 segmentos de Pontos de Combo
	local subWrap = CreateFrame("Frame", nil, box)
	subWrap:SetSize(196, 7)
	subWrap:SetPoint("TOPLEFT", powWrap, "BOTTOMLEFT", 0, -4)
	local xpBar = BuildXPBar(subWrap, 5, { 0.26, 0.68, 0.36 })
	xpBar:SetAllPoints()
	local cRow = CreateFrame("Frame", nil, subWrap)
	cRow:SetAllPoints()
	cRow:SetFrameLevel(xpBar:GetFrameLevel() + 2)
	local cSegs = {}
	for i = 1, 5 do
		local sg = cRow:CreateTexture(nil, "OVERLAY")
		sg:SetSize(36, 5)
		sg:SetPoint("LEFT", (i - 1) * 40, 0)
		sg:SetColorTexture(0.98, 0.80, 0.20, 1)
		cSegs[i] = sg
	end
	cRow:Hide()

	-- Barra do Alvo estilo Chefe de Dark Souls logo abaixo
	local tgt = MakeUnitClick(box, "EngenhocaHudSoulsTarget", "target")
	tgt:SetSize(256, 22)
	tgt:SetPoint("TOPLEFT", subWrap, "BOTTOMLEFT", 0, -8)
	tgt.name = tgt:CreateFontString(nil, "OVERLAY")
	tgt.name:SetFont(FONT, 10, "OUTLINE")
	tgt.name:SetWordWrap(false)
	tgt.name:SetTextColor(0.95, 0.90, 0.78)
	tgt.name:SetPoint("TOPLEFT", 0, 0)
	tgt.pct = tgt:CreateFontString(nil, "OVERLAY")
	tgt.pct:SetFont(FONT, 10, "OUTLINE")
	tgt.pct:SetTextColor(0.88, 0.82, 0.70)
	tgt.pct:SetPoint("TOPRIGHT", 0, 0)
	tgt.name:SetPoint("RIGHT", tgt.pct, "LEFT", -6, 0)
	tgt.name:SetJustifyH("LEFT")
	local tbW = CreateFrame("Frame", nil, tgt)
	tbW:SetPoint("TOPLEFT", 0, -13); tbW:SetPoint("BOTTOMRIGHT", 0, 0)
	UI.Box(tbW, { 0.45, 0.36, 0.20, 0.95 }, { 0.06, 0.04, 0.04, 0.95 })
	tgt.bar = CreateFrame("StatusBar", nil, tbW)
	tgt.bar:SetPoint("TOPLEFT", 1, -1); tgt.bar:SetPoint("BOTTOMRIGHT", -1, 1)
	tgt.bar:SetStatusBarTexture(BAR_TEX)
	tgt.bar:SetMinMaxValues(0, 1); tgt.bar:SetValue(1)
	tgt:Hide()

	local info = box:CreateFontString(nil, "OVERLAY")
	info:SetFont(FONT, 10, "OUTLINE")
	info:SetTextColor(0.95, 0.84, 0.45)
	info:SetWordWrap(false)
	info:SetPoint("TOPLEFT", subWrap, "BOTTOMLEFT", 0, -5)
	info:Hide()

	ui.souls = {
		root = root, box = box, med = med,
		hpBar = hpBar, hpTrail = hpTrail, hpTxt = hpTxt,
		powBar = powBar, powTxt = powTxt,
		xpBar = xpBar, cRow = cRow, cSegs = cSegs, tgt = tgt, info = info,
		trailFrac = 1, trailGoal = 1, trailHold = 0,
	}
	return ui.souls
end

-- 5) TÁTICO MMO (Deck moderno vidro escuro + ouro: Você · Centro · Alvo + XP)
local function EnsureTactical()
	if ui.tactical then return ui.tactical end
	local root = CreateFrame("Frame", nil, holder)
	root:SetAllPoints(holder)
	root:Hide()

	local deck = CreateFrame("Frame", "EngenhocaHudTactical", root)
	deck:SetFrameStrata("LOW")
	deck:SetSize(492, 62)
	UI.Box(deck, { 0.46, 0.38, 0.22, 0.95 }, { 0.045, 0.045, 0.055, 0.90 })
	local accent = deck:CreateTexture(nil, "ARTWORK")
	accent:SetHeight(2); accent:SetPoint("TOPLEFT", 1, -1); accent:SetPoint("TOPRIGHT", -1, -1)
	accent:SetColorTexture(0.85, 0.70, 0.30, 0.75)

	-- Bloco Esquerdo: Você (clicável)
	local me = MakeUnitClick(deck, "EngenhocaHudTacPlayer", "player")
	me:SetSize(180, 44)
	me:SetPoint("TOPLEFT", 8, -7)
	local hpW = CreateFrame("Frame", nil, me)
	hpW:SetPoint("TOPLEFT", 0, 0); hpW:SetPoint("TOPRIGHT", 0, 0); hpW:SetHeight(24)
	UI.Box(hpW, { 0.15, 0.15, 0.15, 1 }, { 0.08, 0.04, 0.04, 0.95 })
	me.hp = CreateFrame("StatusBar", nil, hpW)
	me.hp:SetPoint("TOPLEFT", 1, -1); me.hp:SetPoint("BOTTOMRIGHT", -1, 1)
	me.hp:SetStatusBarTexture(BAR_TEX)
	me.hp:SetMinMaxValues(0, 1); me.hp:SetValue(1)
	me.hpTxt = me.hp:CreateFontString(nil, "OVERLAY")
	me.hpTxt:SetFont(FONT, 10, "OUTLINE")
	me.hpTxt:SetPoint("RIGHT", -5, 0)
	me.name = me.hp:CreateFontString(nil, "OVERLAY")
	me.name:SetFont(FONT, 11, "OUTLINE")
	me.name:SetTextColor(1, 0.98, 0.92)
	me.name:SetWordWrap(false)
	me.name:SetPoint("LEFT", 6, 0)
	me.name:SetPoint("RIGHT", me.hpTxt, "LEFT", -6, 0)
	me.name:SetJustifyH("LEFT")

	local powW = CreateFrame("Frame", nil, me)
	powW:SetPoint("TOPLEFT", hpW, "BOTTOMLEFT", 0, -3); powW:SetPoint("TOPRIGHT", hpW, "BOTTOMRIGHT", 0, -3); powW:SetHeight(14)
	UI.Box(powW, { 0.15, 0.15, 0.15, 1 }, { 0.04, 0.05, 0.09, 0.95 })
	me.pow = CreateFrame("StatusBar", nil, powW)
	me.pow:SetPoint("TOPLEFT", 1, -1); me.pow:SetPoint("BOTTOMRIGHT", -1, 1)
	me.pow:SetStatusBarTexture(BAR_TEX)
	me.pow:SetMinMaxValues(0, 1); me.pow:SetValue(1)
	me.powTxt = me.pow:CreateFontString(nil, "OVERLAY")
	me.powTxt:SetFont(FONT, 9, "OUTLINE")
	me.powTxt:SetPoint("CENTER", 0, 0)

	-- Bloco Central: Ícone da classe + Nível + micro-atalhos
	local mid = CreateFrame("Frame", nil, deck)
	mid:SetSize(112, 44)
	mid:SetPoint("TOP", 0, -7)
	mid.micro = BuildMicroRow(mid, 20, 3)
	mid.micro:SetPoint("BOTTOM", 0, 1)
	mid.info = mid:CreateFontString(nil, "OVERLAY")
	mid.info:SetFont(FONT, 10, "OUTLINE")
	mid.info:SetTextColor(0.95, 0.84, 0.45)
	mid.info:SetWordWrap(false)
	mid.info:SetPoint("TOP", 0, -2)

	-- Bloco Direito: Alvo (espelhado com Vida + Mana/Recurso) ou resumo de interface
	local tgt = MakeUnitClick(deck, "EngenhocaHudTacTarget", "target")
	tgt:SetSize(180, 44)
	tgt:SetPoint("TOPRIGHT", -8, -7)
	local thW = CreateFrame("Frame", nil, tgt)
	thW:SetPoint("TOPLEFT", 0, 0); thW:SetPoint("TOPRIGHT", 0, 0); thW:SetHeight(24)
	UI.Box(thW, { 0.15, 0.15, 0.15, 1 }, { 0.08, 0.04, 0.04, 0.95 })
	tgt.bar = CreateFrame("StatusBar", nil, thW)
	tgt.bar:SetPoint("TOPLEFT", 1, -1); tgt.bar:SetPoint("BOTTOMRIGHT", -1, 1)
	tgt.bar:SetStatusBarTexture(BAR_TEX)
	tgt.bar:SetMinMaxValues(0, 1); tgt.bar:SetValue(1)
	tgt.pct = tgt.bar:CreateFontString(nil, "OVERLAY")
	tgt.pct:SetFont(FONT, 10, "OUTLINE")
	tgt.pct:SetPoint("RIGHT", -5, 0)
	tgt.name = tgt.bar:CreateFontString(nil, "OVERLAY")
	tgt.name:SetFont(FONT, 10, "OUTLINE")
	tgt.name:SetTextColor(1, 0.98, 0.92)
	tgt.name:SetWordWrap(false)
	tgt.name:SetPoint("LEFT", 6, 0)
	tgt.name:SetPoint("RIGHT", tgt.pct, "LEFT", -4, 0)
	tgt.name:SetJustifyH("LEFT")

	local tpW = CreateFrame("Frame", nil, tgt)
	tpW:SetPoint("TOPLEFT", thW, "BOTTOMLEFT", 0, -3); tpW:SetPoint("TOPRIGHT", thW, "BOTTOMRIGHT", 0, -3); tpW:SetHeight(14)
	UI.Box(tpW, { 0.15, 0.15, 0.15, 1 }, { 0.04, 0.05, 0.09, 0.95 })
	tgt.powWrap = tpW
	tgt.pow = CreateFrame("StatusBar", nil, tpW)
	tgt.pow:SetPoint("TOPLEFT", 1, -1); tgt.pow:SetPoint("BOTTOMRIGHT", -1, 1)
	tgt.pow:SetStatusBarTexture(BAR_TEX)
	tgt.pow:SetMinMaxValues(0, 1); tgt.pow:SetValue(0)
	tgt.powTxt = tgt.pow:CreateFontString(nil, "OVERLAY")
	tgt.powTxt:SetFont(FONT, 9, "OUTLINE")
	tgt.powTxt:SetPoint("CENTER", 0, 0)
	tgt:Hide()

	deck.stats = deck:CreateFontString(nil, "OVERLAY")
	deck.stats:SetFont(FONT, 10, "OUTLINE")
	deck.stats:SetTextColor(0.88, 0.84, 0.74)
	deck.stats:SetPoint("TOPRIGHT", -12, -18)
	deck.stats:SetJustifyH("RIGHT")

	-- Linha fina de XP na base do deck
	deck.xp = BuildXPBar(deck, 10, { 0.72, 0.56, 0.22 })
	deck.xp:SetHeight(5)
	deck.xp:SetPoint("BOTTOMLEFT", 6, 4)
	deck.xp:SetPoint("BOTTOMRIGHT", -6, 4)

	-- Pontos de combo discretos sobre o bloco esquerdo
	local cRow = CreateFrame("Frame", nil, deck)
	cRow:SetSize(120, 12)
	cRow:SetPoint("BOTTOMLEFT", deck, "TOPLEFT", 10, 2)
	local cDots = {}
	for i = 1, 5 do
		local d = cRow:CreateTexture(nil, "OVERLAY")
		d:SetTexture(MEDIA .. "orb_combo")
		d:SetSize(14, 14)
		d:SetPoint("LEFT", (i - 1) * 18, 0)
		cDots[i] = d
	end
	cRow:Hide()

	ui.tactical = { root = root, deck = deck, me = me, mid = mid, tgt = tgt, cRow = cRow, cDots = cDots }
	return ui.tactical
end

-- 6) CONTROLE: CRUZ MMO (estilo FFXIV: 2 cruzes diamante + núcleo central + Alvo)
local function EnsurePadCross()
	if ui.padCross then return ui.padCross end
	local root = CreateFrame("Frame", nil, holder)
	root:SetAllPoints(holder)
	root:Hide()

	-- Placas de fundo BACKGROUND atrás das cruzes e ombros (nunca cobrem os botões!)
	local tray = CreateFrame("Frame", nil, trays)
	tray:SetAllPoints(trays)
	tray:Hide()
	local function MakeCrossBack(borderCol)
		local p = CreateFrame("Frame", nil, tray)
		UI.Box(p, borderCol, { 0.04, 0.05, 0.07, 0.82 })
		local h = p:CreateTexture(nil, "ARTWORK")
		h:SetHeight(1); h:SetPoint("LEFT", 8, 0); h:SetPoint("RIGHT", -8, 0)
		h:SetColorTexture(0.55, 0.65, 0.82, 0.25)
		local v = p:CreateTexture(nil, "ARTWORK")
		v:SetWidth(1); v:SetPoint("TOP", 0, -8); v:SetPoint("BOTTOM", 0, 8)
		v:SetColorTexture(0.55, 0.65, 0.82, 0.25)
		return p
	end
	tray.leftCross  = MakeCrossBack({ 0.36, 0.46, 0.64, 0.82 })
	tray.rightCross = MakeCrossBack({ 0.56, 0.46, 0.26, 0.86 })
	tray.leftPod    = CreateFrame("Frame", nil, tray)
	UI.Box(tray.leftPod, { 0.34, 0.42, 0.56, 0.78 }, { 0.04, 0.05, 0.07, 0.80 })
	tray.rightPod   = CreateFrame("Frame", nil, tray)
	UI.Box(tray.rightPod, { 0.52, 0.42, 0.24, 0.82 }, { 0.04, 0.05, 0.07, 0.80 })
	tray.extra      = CreateFrame("Frame", nil, tray)
	UI.Box(tray.extra, { 0.38, 0.46, 0.60, 0.78 }, { 0.04, 0.045, 0.06, 0.84 })
	tray.extra:Hide()

	-- Núcleo central (clicável: jogador — Nome, Vida, Recurso, DPS/Ouro, XP, Combo)
	local core = MakeUnitClick(root, "EngenhocaHudPadCore", "player")
	core:SetFrameStrata("LOW")
	core:SetSize(166, 102)
	UI.Box(core, { 0.42, 0.52, 0.68, 0.95 }, { 0.04, 0.05, 0.07, 0.92 })
	local accent = core:CreateTexture(nil, "ARTWORK")
	accent:SetHeight(2); accent:SetPoint("TOPLEFT", 1, -1); accent:SetPoint("TOPRIGHT", -1, -1)
	accent:SetColorTexture(0.84, 0.68, 0.32, 0.82)

	core.name = core:CreateFontString(nil, "OVERLAY")
	core.name:SetFont(FONT, 10, "OUTLINE")
	core.name:SetWordWrap(false)
	core.name:SetTextColor(1, 0.96, 0.88)
	core.name:SetPoint("TOPLEFT", 8, -7)
	core.name:SetPoint("TOPRIGHT", -8, -7)
	core.name:SetJustifyH("CENTER")

	local hpW = CreateFrame("Frame", nil, core)
	hpW:SetPoint("TOPLEFT", 7, -23); hpW:SetPoint("TOPRIGHT", -7, -23); hpW:SetHeight(21)
	UI.Box(hpW, { 0.16, 0.16, 0.18, 1 }, { 0.08, 0.04, 0.04, 0.95 })
	core.hp = CreateFrame("StatusBar", nil, hpW)
	core.hp:SetPoint("TOPLEFT", 1, -1); core.hp:SetPoint("BOTTOMRIGHT", -1, 1)
	core.hp:SetStatusBarTexture(BAR_TEX)
	core.hp:SetMinMaxValues(0, 1); core.hp:SetValue(1)
	core.hpTxt = core.hp:CreateFontString(nil, "OVERLAY")
	core.hpTxt:SetFont(FONT, 10, "OUTLINE")
	core.hpTxt:SetPoint("CENTER", 0, 0)

	local powW = CreateFrame("Frame", nil, core)
	powW:SetPoint("TOPLEFT", hpW, "BOTTOMLEFT", 0, -4); powW:SetPoint("TOPRIGHT", hpW, "BOTTOMRIGHT", 0, -4); powW:SetHeight(15)
	UI.Box(powW, { 0.16, 0.16, 0.18, 1 }, { 0.04, 0.05, 0.09, 0.95 })
	core.pow = CreateFrame("StatusBar", nil, powW)
	core.pow:SetPoint("TOPLEFT", 1, -1); core.pow:SetPoint("BOTTOMRIGHT", -1, 1)
	core.pow:SetStatusBarTexture(BAR_TEX)
	core.pow:SetMinMaxValues(0, 1); core.pow:SetValue(1)
	core.powTxt = core.pow:CreateFontString(nil, "OVERLAY")
	core.powTxt:SetFont(FONT, 9, "OUTLINE")
	core.powTxt:SetPoint("CENTER", 0, 0)

	core.info = core:CreateFontString(nil, "OVERLAY")
	core.info:SetFont(FONT, 10, "OUTLINE")
	core.info:SetTextColor(0.95, 0.84, 0.45)
	core.info:SetWordWrap(false)
	core.info:SetPoint("TOP", powW, "BOTTOM", 0, -7)

	core.xp = BuildXPBar(core, 10, { 0.76, 0.60, 0.22 })
	core.xp:SetHeight(5)
	core.xp:SetPoint("BOTTOMLEFT", 6, 4); core.xp:SetPoint("BOTTOMRIGHT", -6, 4)

	local cRow = CreateFrame("Frame", nil, core)
	cRow:SetSize(94, 14)
	cRow:SetPoint("BOTTOM", core, "TOP", 0, 2)
	local cDots = {}
	for i = 1, 5 do
		local d = cRow:CreateTexture(nil, "OVERLAY")
		d:SetTexture(MEDIA .. "orb_combo")
		d:SetSize(14, 14)
		d:SetPoint("LEFT", (i - 1) * 19, 0)
		cDots[i] = d
	end
	cRow:Hide()

	-- Barra de Alvo do Cruz MMO (acima da pilha central)
	local tgt = MakeUnitClick(root, "EngenhocaHudPadTarget", "target")
	tgt:SetFrameStrata("LOW")
	tgt:SetSize(248, 36)
	UI.Box(tgt, { 0.48, 0.40, 0.24, 0.95 }, { 0.05, 0.045, 0.055, 0.92 })
	local thW = CreateFrame("Frame", nil, tgt)
	thW:SetPoint("TOPLEFT", 2, -2); thW:SetPoint("TOPRIGHT", -2, -2); thW:SetHeight(21)
	tgt.bar = CreateFrame("StatusBar", nil, thW)
	tgt.bar:SetAllPoints()
	tgt.bar:SetStatusBarTexture(BAR_TEX)
	tgt.bar:SetMinMaxValues(0, 1); tgt.bar:SetValue(1)
	tgt.pct = tgt.bar:CreateFontString(nil, "OVERLAY")
	tgt.pct:SetFont(FONT, 10, "OUTLINE")
	tgt.pct:SetPoint("RIGHT", -6, 0)
	tgt.name = tgt.bar:CreateFontString(nil, "OVERLAY")
	tgt.name:SetFont(FONT, 10, "OUTLINE")
	tgt.name:SetWordWrap(false)
	tgt.name:SetPoint("LEFT", 6, 0); tgt.name:SetPoint("RIGHT", tgt.pct, "LEFT", -6, 0)
	tgt.name:SetJustifyH("LEFT")
	local tpW = CreateFrame("Frame", nil, tgt)
	tpW:SetPoint("TOPLEFT", thW, "BOTTOMLEFT", 0, -2); tpW:SetPoint("BOTTOMRIGHT", -2, 2)
	tgt.powWrap = tpW
	tgt.pow = CreateFrame("StatusBar", nil, tpW)
	tgt.pow:SetAllPoints(); tgt.pow:SetStatusBarTexture(BAR_TEX)
	tgt.pow:SetMinMaxValues(0, 1); tgt.pow:SetValue(0)
	tgt.powTxt = tgt.pow:CreateFontString(nil, "OVERLAY")
	tgt.powTxt:SetFont(FONT, 8, "OUTLINE"); tgt.powTxt:SetPoint("CENTER", 0, 0)
	tgt:Hide()

	ui.padCross = { root = root, tray = tray, core = core, tgt = tgt, cRow = cRow, cDots = cDots }
	return ui.padCross
end

-- 7) Barra de Chefe / Alvo no Topo-Centro (compartilhada por Ação RPG & Cinemático!)
local function EnsurePadBossTgt()
	if ui.padBoss then return ui.padBoss end
	local root = CreateFrame("Frame", nil, holder)
	root:SetAllPoints(holder)
	root:Hide()

	local tgt = MakeUnitClick(root, "EngenhocaHudPadBossTarget", "target")
	tgt:SetFrameStrata("LOW")
	tgt:SetSize(344, 38)
	UI.Box(tgt, { 0.56, 0.44, 0.24, 0.96 }, { 0.05, 0.04, 0.045, 0.92 })
	local accent = tgt:CreateTexture(nil, "ARTWORK")
	accent:SetHeight(2); accent:SetPoint("TOPLEFT", 1, -1); accent:SetPoint("TOPRIGHT", -1, -1)
	accent:SetColorTexture(0.84, 0.68, 0.30, 0.80)

	local thW = CreateFrame("Frame", nil, tgt)
	thW:SetPoint("TOPLEFT", 3, -4); thW:SetPoint("TOPRIGHT", -3, -4); thW:SetHeight(22)
	UI.Box(thW, { 0.16, 0.14, 0.14, 1 }, { 0.08, 0.04, 0.04, 0.95 })
	tgt.bar = CreateFrame("StatusBar", nil, thW)
	tgt.bar:SetPoint("TOPLEFT", 1, -1); tgt.bar:SetPoint("BOTTOMRIGHT", -1, 1)
	tgt.bar:SetStatusBarTexture(BAR_TEX)
	tgt.bar:SetMinMaxValues(0, 1); tgt.bar:SetValue(1)
	tgt.pct = tgt.bar:CreateFontString(nil, "OVERLAY")
	tgt.pct:SetFont(FONT, 10, "OUTLINE")
	tgt.pct:SetPoint("RIGHT", -6, 0)
	tgt.name = tgt.bar:CreateFontString(nil, "OVERLAY")
	tgt.name:SetFont(FONT, 11, "OUTLINE")
	tgt.name:SetWordWrap(false)
	tgt.name:SetPoint("LEFT", 6, 0); tgt.name:SetPoint("RIGHT", tgt.pct, "LEFT", -6, 0)
	tgt.name:SetJustifyH("LEFT")

	local tpW = CreateFrame("Frame", nil, tgt)
	tpW:SetPoint("TOPLEFT", thW, "BOTTOMLEFT", 0, -2); tpW:SetPoint("BOTTOMRIGHT", -3, 2)
	tgt.powWrap = tpW
	tgt.pow = CreateFrame("StatusBar", nil, tpW)
	tgt.pow:SetAllPoints(); tgt.pow:SetStatusBarTexture(BAR_TEX)
	tgt.pow:SetMinMaxValues(0, 1); tgt.pow:SetValue(0)
	tgt.powTxt = tgt.pow:CreateFontString(nil, "OVERLAY")
	tgt.powTxt:SetFont(FONT, 8, "OUTLINE"); tgt.powTxt:SetPoint("CENTER", 0, 0)

	-- Barra de Lançamento (Cast) do Alvo logo abaixo da barra de Chefe/Alvo (0% CPU quando parado!)
	local cast = CreateFrame("Frame", nil, tgt)
	cast:SetHeight(18)
	cast:SetPoint("TOPLEFT", tgt, "BOTTOMLEFT", 0, -4)
	cast:SetPoint("TOPRIGHT", tgt, "BOTTOMRIGHT", 0, -4)
	UI.Box(cast, { 0.56, 0.44, 0.24, 0.94 }, { 0.05, 0.04, 0.045, 0.92 })
	cast.icon = cast:CreateTexture(nil, "ARTWORK")
	cast.icon:SetSize(14, 14)
	cast.icon:SetPoint("LEFT", 2, 0)
	cast.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	cast.bar = CreateFrame("StatusBar", nil, cast)
	cast.bar:SetPoint("TOPLEFT", cast.icon, "TOPRIGHT", 2, 0)
	cast.bar:SetPoint("BOTTOMRIGHT", -2, 2)
	cast.bar:SetStatusBarTexture(BAR_TEX)
	cast.bar:SetMinMaxValues(0, 1); cast.bar:SetValue(0)
	cast.time = cast.bar:CreateFontString(nil, "OVERLAY")
	cast.time:SetFont(FONT, 9, "OUTLINE")
	cast.time:SetPoint("RIGHT", -5, 0)
	cast.spell = cast.bar:CreateFontString(nil, "OVERLAY")
	cast.spell:SetFont(FONT, 9, "OUTLINE")
	cast.spell:SetWordWrap(false)
	cast.spell:SetPoint("LEFT", 5, 0)
	cast.spell:SetPoint("RIGHT", cast.time, "LEFT", -6, 0)
	cast.spell:SetJustifyH("LEFT")
	cast:Hide()
	tgt.cast = cast

	tgt:Hide()

	ui.padBoss = { root = root, tgt = tgt, cast = cast }
	return ui.padBoss
end

------------------------------------------------------------------------
-- Atualização de dados (Vida, Recurso, Escudo, Combo, Alvo, XP, Interface)
------------------------------------------------------------------------
local function FormatDualText(valFS, pctFS, mode, okV, cur, okM, max, pctFn)
	if mode == "off" then
		valFS:SetText(""); pctFS:SetText(""); return
	end
	local abbr = rawget(_G, "AbbreviateNumbers")
	local curve = PercentCurve()
	if mode == "both" or mode == "num" then
		local done = okV and abbr and pcall(function() valFS:SetText(abbr(cur)) end)
		if not done then
			if okV and type(cur) == "number" and not IsSecret(cur) then valFS:SetText(Short(cur))
			else valFS:SetText("") end
		end
	else
		valFS:SetText("")
	end
	if mode == "both" or mode == "pct" then
		local done = pctFn and curve and pcall(function() pctFS:SetFormattedText("%.0f%%", pctFn(curve)) end)
		if not done then
			if okV and okM and type(cur) == "number" and type(max) == "number" and not IsSecret(cur) and not IsSecret(max) then
				pctFS:SetFormattedText("%d%%", max > 0 and math.floor(cur / max * 100 + 0.5) or 0)
			else pctFS:SetText("") end
		end
	else
		pctFS:SetText("")
	end
end

local function FormatSingleText(fs, mode, okV, cur, okM, max, pctFn)
	if not fs then return end
	if mode == "off" then fs:SetText(""); return end
	local abbr = rawget(_G, "AbbreviateNumbers")
	local curve = PercentCurve()
	local done
	if mode == "num" then
		done = okV and abbr and pcall(function() fs:SetText(abbr(cur)) end)
	elseif mode == "both" then
		done = okV and abbr and curve and pctFn and pcall(function()
			fs:SetFormattedText("%.0f%% · %s", pctFn(curve), abbr(cur))
		end)
	else
		done = curve and pctFn and pcall(function() fs:SetFormattedText("%.0f%%", pctFn(curve)) end)
	end
	if not done then
		if okV and okM and type(cur) == "number" and type(max) == "number" and not IsSecret(cur) and not IsSecret(max) then
			local pct = max > 0 and math.floor(cur / max * 100 + 0.5) or 0
			if mode == "num" then fs:SetText(Short(cur))
			elseif mode == "both" then fs:SetFormattedText("%d%% · %s", pct, Short(cur))
			else fs:SetFormattedText("%d%%", pct) end
		else fs:SetText("") end
	end
end

local function HealthPctFn(c) return UnitHealthPercent("player", true, c) end
local function PowerPctFn(c) return UnitPowerPercent("player", nil, true, c) end
local function TargetPctFn(c) return UnitHealthPercent("target", true, c) end

-- "Estilo dos quadros" por cima do Modelo: as peças de você / alvo do Modelo somem
-- (transparentes e sem clique); o resto do Modelo (barra, bandeja, XP...) continua
local function UnitPieces()
	local t = {}
	local function Add(...)
		for i = 1, select("#", ...) do
			local f = select(i, ...)
			if f then t[#t + 1] = f end
		end
	end
	if ui.dual then Add(ui.dual.left, ui.dual.right, ui.dual.tgt) end
	if ui.split then Add(ui.split.center, ui.split.tgt) end
	if ui.souls then Add(ui.souls.box) end
	if ui.tactical then Add(ui.tactical.me, ui.tactical.tgt) end
	if ui.padCross then Add(ui.padCross.core, ui.padCross.tgt) end
	if ui.padBoss then Add(ui.padBoss.tgt, ui.padBoss.cast) end
	return t
end
-- (splitKeep: a esfera do meio da Esfera dividida não some; ver OB.SplitCenterKeep)
local splitKeep, muteOn = false, false
function OB.MuteUnits(on)
	if Locked() then return false end
	muteOn = on and true or false
	for _, f in ipairs(UnitPieces()) do
		if on and not (splitKeep and ui.split and f == ui.split.center) then
			if not f.ufMuted then
				f.ufMuted = true
				f.ufMouse = f.IsMouseEnabled and f:IsMouseEnabled() or false
				f:SetAlpha(0)
				if f.ufMouse then f:EnableMouse(false) end
			end
		elseif f.ufMuted then
			f.ufMuted = nil
			f:SetAlpha(1)
			if f.ufMouse then f:EnableMouse(true) end
		end
	end
	pcall(OB.LiveMeter)
	return true
end
-- os espaços de você / do alvo do Modelo ligado (o "Efeitos no lugar" do Quadros.lua
-- põe os buffs e debuffs ali); só nos Modelos de barras retas
function OB.UnitHoles()
	local th = ThemeKey()
	if (th == "tactical" or (th == "pad_ffxiv" and HasGamepadBar())) and ui.tactical then
		return { me = ui.tactical.me, tg = ui.tactical.tgt }
	end
end
-- a esfera "você" do Modelo Esfera dividida, quando sumiu (o Quadros.lua põe o
-- globo de XP no lugar); os outros Modelos já têm barra de XP
function OB.MeHole()
	local f = ui.split and ui.split.center
	if f and f.ufMuted and f:IsVisible() then return f end
end
-- no nível máximo (ou XP desligado): o globo e as barras de XP mostram a reputação
-- que você marcou para acompanhar ("Mostrar como barra de experiência")
function OB.AtMaxLevel()
	local ok, off = pcall(function() return IsXPUserDisabled and IsXPUserDisabled() end)
	if ok and off == true then return true end
	local okA, top = pcall(function() return GetMaxLevelForPlayerExpansion and GetMaxLevelForPlayerExpansion() end)
	local okB, lv = pcall(UnitLevel, "player")
	return okA and okB and type(top) == "number" and type(lv) == "number" and not IsSecret(top) and not IsSecret(lv)
		and top > 0 and lv >= top or false
end
do
	-- (cores das reputações como no jogo: hostil vermelho, neutro amarelo, amigável+ verde)
	local REP_COL = { { 0.8, 0.3, 0.22 }, { 0.8, 0.3, 0.22 }, { 0.75, 0.27, 0 }, { 0.9, 0.7, 0 },
		{ 0, 0.6, 0.1 }, { 0, 0.6, 0.1 }, { 0, 0.6, 0.1 }, { 0, 0.6, 0.1 } }
	local function N(v) return type(v) == "number" and not IsSecret(v) end
	-- { name, label, cur, max, r, g, b } ou nil (nenhuma marcada)
	function OB.WatchedRep()
		local name, st, lo, hi, val
		if C_Reputation and C_Reputation.GetWatchedFactionData then
			local ok, d = pcall(C_Reputation.GetWatchedFactionData)
			if ok and type(d) == "table" and d.name then
				name, st, lo, hi, val = d.name, d.reaction, d.currentReactionThreshold, d.nextReactionThreshold, d.currentStanding
			end
		end
		if not name and GetWatchedFactionInfo then
			local ok, n, a, b, c, v = pcall(GetWatchedFactionInfo)
			if ok and n then name, st, lo, hi, val = n, a, b, c, v end
		end
		if type(name) ~= "string" or IsSecret(name) or name == "" then return nil end
		if not (N(st) and N(lo) and N(hi) and N(val)) then return nil end
		local span = hi - lo
		local cur = val - lo
		if span <= 0 then span, cur = 1, 1 end
		cur = math.max(0, math.min(span, cur))
		local label = rawget(_G, "FACTION_STANDING_LABEL" .. st) or ""
		local c = REP_COL[st] or REP_COL[4]
		local fc = rawget(_G, "FACTION_BAR_COLORS")
		if type(fc) == "table" and type(fc[st]) == "table" and fc[st].r then c = { fc[st].r, fc[st].g, fc[st].b } end
		return { name = name, label = label, cur = cur, max = span, r = c[1], g = c[2], b = c[3] }
	end
end
-- no nível máximo sem reputação marcada o globo de XP sai: a sua esfera do Modelo
-- Esfera dividida volta para o lugar (sem buraco)
function OB.SplitCenterKeep(keep)
	keep = keep and true or false
	if splitKeep == keep or Locked() then return end
	splitKeep = keep
	OB.MuteUnits(muteOn)
end
-- o globo de XP está no lugar da esfera: a barra de XP do painel sai (é a mesma coisa)
function OB.HideSplitXP(hide)
	local m = ui.split
	if not m then return end
	m.xpHidden = hide and true or nil
	if m.rightW.micro:IsShown() then m.rightW.xp:SetShown(not hide) end
end
function OB.ThemeName()
	local t = THEMES[ThemeKey()]
	return t and L[t.label] or ""
end

-- cura chegando (a sua e a de todos) logo acima do nível da vida, como nos quadros
-- de grupo: um líquido verde-claro que começa onde a vida termina. O jogo diz os
-- números (mesmo secretos: vão direto para a barra). maskFile = recorte da esfera
do
	-- (nas esferas brilha por cima do fundo escuro, translúcido, como líquido claro)
	local INC_MINE = { 0.45, 1, 0.55, 0.85 }
	local INC_ALL = { 0.20, 0.65, 0.30, 0.55 }
	local ORB_MINE = { 0.35, 0.95, 0.45, 0.55 }
	local ORB_ALL = { 0.20, 0.60, 0.30, 0.35 }
	local function Build(bar, maskFile)
		local fill = bar:GetStatusBarTexture()
		if not fill then return nil end
		local vert = bar.GetOrientation and bar:GetOrientation() == "VERTICAL"
		local rev = bar.GetReverseFill and bar:GetReverseFill()
		-- um nível ABAIXO da vida: o vidro, o brilho e os textos da esfera ficam por cima
		-- (a cura começa onde a vida termina, então nunca fica atrás do líquido)
		local lv = math.max(0, bar:GetFrameLevel() - 1)
		local clip = CreateFrame("Frame", nil, bar)
		clip:SetAllPoints(bar)
		clip:SetClipsChildren(true)
		clip:SetFrameLevel(lv)
		if clip.EnableMouse then clip:EnableMouse(false) end
		-- nas esferas: respira devagar (é a cura a caminho, não vida que você já tem)
		local ag
		if maskFile and clip.CreateAnimationGroup then
			ag = clip:CreateAnimationGroup()
			ag:SetLooping("BOUNCE")
			local a = ag:CreateAnimation("Alpha")
			a:SetFromAlpha(1)
			a:SetToAlpha(0.6)
			a:SetDuration(1.4)
			if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
		end
		local tex = maskFile and (MEDIA .. "orb_swirl") or "Interface\\Buttons\\WHITE8X8"
		local function One(col)
			local s = CreateFrame("StatusBar", nil, clip)
			s:SetStatusBarTexture(tex)
			s:SetStatusBarColor(col[1], col[2], col[3], col[4])
			s:SetMinMaxValues(0, 1)
			s:SetValue(0)
			s:SetFrameLevel(lv)
			if maskFile then
				local t = s:GetStatusBarTexture()
				if t and t.SetBlendMode then t:SetBlendMode("ADD") end
			end
			if s.EnableMouse then s:EnableMouse(false) end
			if vert then
				s:SetOrientation("VERTICAL")
				s:SetPoint("BOTTOMLEFT", fill, "TOPLEFT", 0, 0)
				s:SetPoint("BOTTOMRIGHT", fill, "TOPRIGHT", 0, 0)
			elseif rev then
				s:SetReverseFill(true)
				s:SetPoint("TOPRIGHT", fill, "TOPLEFT", 0, 0)
				s:SetPoint("BOTTOMRIGHT", fill, "BOTTOMLEFT", 0, 0)
			else
				s:SetPoint("TOPLEFT", fill, "TOPRIGHT", 0, 0)
				s:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT", 0, 0)
			end
			if maskFile then
				local m = s:CreateMaskTexture()
				m:SetTexture(maskFile, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
				m:SetAllPoints(bar)
				local t = s:GetStatusBarTexture()
				if t and t.AddMaskTexture then pcall(t.AddMaskTexture, t, m) end
			end
			return s
		end
		local inc = { all = One(maskFile and ORB_ALL or INC_ALL), mine = One(maskFile and ORB_MINE or INC_MINE), vert = vert, ag = ag }
		local function Size()
			local w, h = bar:GetWidth(), bar:GetHeight()
			for _, s in ipairs({ inc.all, inc.mine }) do
				if vert then
					if type(h) == "number" and h > 0 then s:SetHeight(h) end
				elseif type(w) == "number" and w > 0 then
					s:SetWidth(w)
				end
			end
		end
		Size()
		bar:HookScript("OnSizeChanged", Size)
		return inc
	end
	function OB.PaintIncoming(bar, unit, maskFile)
		if not bar then return end
		local fn = rawget(_G, "UnitGetIncomingHeals")
		if not fn and not bar.engInc then return end
		if not bar.engInc then bar.engInc = Build(bar, maskFile) or false end
		local inc = bar.engInc
		if not inc then return end
		local okD, dead = pcall(UnitIsDeadOrGhost, unit)
		local okE, exists = pcall(UnitExists, unit)
		-- inimigo: a cura dele não interessa, e o jogo esconde o número (a pulsação ficava
		-- ligada direto, "girando" dentro da esfera do alvo)
		local okA2, atk = pcall(UnitCanAttack, "player", unit)
		local foe = unit ~= "player" and okA2 and (IsSecret(atk) or atk == true)
		local off = not fn or foe or (okD and not IsSecret(dead) and dead == true)
			or (okE and not IsSecret(exists) and exists ~= true)
		if off then
			inc.all:SetValue(0)
			inc.mine:SetValue(0)
			if inc.ag then inc.ag:Stop() end
			return
		end
		local okM, max = pcall(UnitHealthMax, unit)
		local okA, all = pcall(fn, unit)
		local okP, mine = pcall(fn, unit, "player")
		for _, s in ipairs({ inc.all, inc.mine }) do
			if okM then pcall(s.SetMinMaxValues, s, 0, max) end
		end
		if not pcall(inc.all.SetValue, inc.all, okA and all or 0) then inc.all:SetValue(0) end
		if not pcall(inc.mine.SetValue, inc.mine, okP and mine or 0) then inc.mine:SetValue(0) end
		-- a pulsação só toca com cura chegando (número secreto: não dá para saber, toca)
		if inc.ag then
			local none = okA and not IsSecret(all) and (type(all) ~= "number" or all <= 0)
			if none then inc.ag:Stop() elseif not inc.ag:IsPlaying() then inc.ag:Play() end
		end
	end
end

-- peças dos modelos que o "Estilo dos quadros" (Quadros.lua) também usa
OB.Kit = {
	BuildFullOrb = BuildFullOrb, StyleFullOrb = StyleFullOrb, BuildSplitOrb = BuildSplitOrb, StyleSplitOrb = StyleSplitOrb, SplitFull = SplitFull,
	BuildLiquidChamber = BuildLiquidChamber, SizeChamber = SizeChamber, TintChamber = TintChamber, PaintCombos = PaintCombos,
	FormatDualText = FormatDualText, FormatSingleText = FormatSingleText, TintRing = TintRing,
	PowerColor = PowerColor, TargetColor = TargetColor, ClassColor = ClassColor, RED = RED,
}

-- Rastro dourado estilo Dark Souls / Elden Ring (só liga OnUpdate enquanto desce!)
local function SoulsTrailTick(self, e)
	local s = ui.souls
	if not s then self:SetScript("OnUpdate", nil); return end
	if s.trailHold > 0 then
		s.trailHold = s.trailHold - e
		return
	end
	if s.trailFrac > s.trailGoal + 0.004 then
		s.trailFrac = math.max(s.trailGoal, s.trailFrac - e * 0.65)
		s.hpTrail:SetValue(s.trailFrac)
	else
		s.trailFrac = s.trailGoal
		s.hpTrail:SetValue(s.trailFrac)
		self:SetScript("OnUpdate", nil)
	end
end

local function UpdateHealth()
	local th = ThemeKey()
	if th == "off" or not holder then return end
	local okH, cur = pcall(UnitHealth, "player")
	local okM, max = pcall(UnitHealthMax, "player")
	local r, g, b = HealthColor()
	local tm = D().textMode or "both"

	if (th == "diablo" or th == "pad_arpg") and ui.dual then
		local o = ui.dual.left
		if okH and okM then
			pcall(o.bar.SetMinMaxValues, o.bar, 0, max)
			pcall(o.bar.SetValue, o.bar, cur)
		end
		TintChamber(o.ch, r, g, b)
		OB.PaintIncoming(o.bar, "player", MEDIA .. "orb_mask")
		FormatDualText(o.valText, o.pctText, tm, okH, cur, okM, max, UnitHealthPercent and HealthPctFn or nil)
		if o.es then
			local showES = false
			if UnitGetTotalAbsorbs then
				local okA, ab = pcall(UnitGetTotalAbsorbs, "player")
				if okA and type(ab) == "number" and not IsSecret(ab) and ab > 0 then showES = true end
			end
			o.es:SetShown(showES)
		end
	elseif th == "split" and ui.split then
		local o = ui.split.center
		if okH and okM then
			pcall(o.hpCh.bar.SetMinMaxValues, o.hpCh.bar, 0, max)
			pcall(o.hpCh.bar.SetValue, o.hpCh.bar, cur)
		end
		TintChamber(o.hpCh, r, g, b)
		OB.PaintIncoming(o.hpCh.bar, "player", MEDIA .. "orb_mask_left")
		FormatDualText(o.hpVal, o.hpPct, tm, okH, cur, okM, max, UnitHealthPercent and HealthPctFn or nil)
	elseif (th == "souls" or th == "pad_horizon") and ui.souls then
		local s = ui.souls
		if okH and okM then
			pcall(s.hpBar.SetMinMaxValues, s.hpBar, 0, max)
			pcall(s.hpBar.SetValue, s.hpBar, cur)
			if type(cur) == "number" and type(max) == "number" and not IsSecret(cur) and not IsSecret(max) and max > 0 then
				local frac = math.max(0, math.min(1, cur / max))
				if frac < s.trailFrac - 0.01 then
					s.trailGoal = frac
					s.trailHold = 0.30
					s.hpTrail:SetScript("OnUpdate", SoulsTrailTick)
				else
					s.trailFrac, s.trailGoal = frac, frac
					s.hpTrail:SetValue(frac)
					s.hpTrail:SetScript("OnUpdate", nil)
				end
			else
				s.hpTrail:SetValue(0)
			end
		end
		s.hpBar:SetStatusBarColor(r, g, b)
		OB.PaintIncoming(s.hpBar, "player")
		FormatSingleText(s.hpTxt, tm, okH, cur, okM, max, UnitHealthPercent and HealthPctFn or nil)
	elseif (th == "tactical" or (th == "pad_ffxiv" and HasGamepadBar())) and ui.tactical then
		local me = ui.tactical.me
		if okH and okM then
			pcall(me.hp.SetMinMaxValues, me.hp, 0, max)
			pcall(me.hp.SetValue, me.hp, cur)
		end
		me.hp:SetStatusBarColor(r, g, b)
		OB.PaintIncoming(me.hp, "player")
		FormatSingleText(me.hpTxt, tm, okH, cur, okM, max, UnitHealthPercent and HealthPctFn or nil)
	elseif th == "pad_ffxiv" and ui.padCross then
		local me = ui.padCross.core
		if okH and okM then
			pcall(me.hp.SetMinMaxValues, me.hp, 0, max)
			pcall(me.hp.SetValue, me.hp, cur)
		end
		me.hp:SetStatusBarColor(r, g, b)
		OB.PaintIncoming(me.hp, "player")
		FormatSingleText(me.hpTxt, tm, okH, cur, okM, max, UnitHealthPercent and HealthPctFn or nil)
	end
end

local function UpdatePower()
	local th = ThemeKey()
	if th == "off" or not holder then return end
	local ok1, cur = pcall(UnitPower, "player")
	local ok2, max = pcall(UnitPowerMax, "player")
	local r, g, b = PowerColor()
	local tm = D().textMode or "both"

	if (th == "diablo" or th == "pad_arpg") and ui.dual then
		local o = ui.dual.right
		if ok1 and ok2 then
			pcall(o.bar.SetMinMaxValues, o.bar, 0, max)
			pcall(o.bar.SetValue, o.bar, cur)
		end
		TintChamber(o.ch, r, g, b)
		FormatDualText(o.valText, o.pctText, tm, ok1, cur, ok2, max, UnitPowerPercent and PowerPctFn or nil)
	elseif th == "split" and ui.split then
		local o = ui.split.center
		if ok1 and ok2 then
			pcall(o.powCh.bar.SetMinMaxValues, o.powCh.bar, 0, max)
			pcall(o.powCh.bar.SetValue, o.powCh.bar, cur)
		end
		TintChamber(o.powCh, r, g, b)
		FormatDualText(o.powVal, o.powPct, tm, ok1, cur, ok2, max, UnitPowerPercent and PowerPctFn or nil)
	elseif (th == "souls" or th == "pad_horizon") and ui.souls then
		local s = ui.souls
		if ok1 and ok2 then
			pcall(s.powBar.SetMinMaxValues, s.powBar, 0, max)
			pcall(s.powBar.SetValue, s.powBar, cur)
		end
		s.powBar:SetStatusBarColor(r, g, b)
		FormatSingleText(s.powTxt, tm, ok1, cur, ok2, max, UnitPowerPercent and PowerPctFn or nil)
	elseif (th == "tactical" or (th == "pad_ffxiv" and HasGamepadBar())) and ui.tactical then
		local me = ui.tactical.me
		if ok1 and ok2 then
			pcall(me.pow.SetMinMaxValues, me.pow, 0, max)
			pcall(me.pow.SetValue, me.pow, cur)
		end
		me.pow:SetStatusBarColor(r, g, b)
		FormatSingleText(me.powTxt, tm, ok1, cur, ok2, max, UnitPowerPercent and PowerPctFn or nil)
	elseif th == "pad_ffxiv" and ui.padCross then
		local me = ui.padCross.core
		if ok1 and ok2 then
			pcall(me.pow.SetMinMaxValues, me.pow, 0, max)
			pcall(me.pow.SetValue, me.pow, cur)
		end
		me.pow:SetStatusBarColor(r, g, b)
		FormatSingleText(me.powTxt, tm, ok1, cur, ok2, max, UnitPowerPercent and PowerPctFn or nil)
	end
end

-- pontos de combo: só ladino e druida em forma de felino (o jogo diz "máximo 5"
-- para qualquer classe, e o guerreiro ficava com as bolinhas apagadas em cima)
function OB.UsesCombos()
	local okC, _, cls = pcall(UnitClass, "player")
	if not okC or IsSecret(cls) then return false end
	if cls == "ROGUE" then return true end
	if cls == "DRUID" then
		local energy = (Enum and Enum.PowerType and Enum.PowerType.Energy) or 3
		local okP, pt = pcall(UnitPowerType, "player")
		return okP and not IsSecret(pt) and pt == energy or false
	end
	return false
end
local function UpdateCombos()
	local th = ThemeKey()
	if th == "off" or not holder then return end
	local cpType = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4
	local okM, max = pcall(UnitPowerMax, "player", cpType)
	local hasCP = D().combo ~= false and OB.UsesCombos() and okM and type(max) == "number" and not IsSecret(max) and max > 0
	local cur = 0
	if hasCP then
		local okC, v = pcall(UnitPower, "player", cpType)
		cur = (okC and type(v) == "number" and not IsSecret(v)) and v or 0
	end
	if (th == "diablo" or th == "pad_arpg") and ui.dual then
		PaintCombos(ui.dual.right.comboF, ui.dual.right.combos, cur, hasCP and max or 0)
	elseif th == "split" and ui.split then
		PaintCombos(ui.split.center.comboF, ui.split.center.combos, cur, hasCP and max or 0)
	elseif (th == "souls" or th == "pad_horizon") and ui.souls then
		local s = ui.souls
		s.cRow:SetShown(hasCP)
		s.xpBar:SetShown(not hasCP)
		if hasCP then
			for i, sg in ipairs(s.cSegs) do
				sg:SetAlpha(i <= cur and 1 or 0.18)
			end
		end
	elseif (th == "tactical" or (th == "pad_ffxiv" and HasGamepadBar())) and ui.tactical then
		PaintCombos(ui.tactical.cRow, ui.tactical.cDots, cur, hasCP and max or 0)
	elseif th == "pad_ffxiv" and ui.padCross then
		PaintCombos(ui.padCross.cRow, ui.padCross.cDots, cur, hasCP and max or 0)
	end
end

local function TargetPowerPctFn(c) return UnitPowerPercent("target", nil, true, c) end

local function UnitFullNameSafe(unit)
	if NS.FullName then
		local ok, fn = pcall(NS.FullName, unit)
		if ok and type(fn) == "string" and not IsSecret(fn) and fn ~= "" then return fn end
	end
	if UnitName then
		local ok, n = pcall(UnitName, unit)
		if ok and type(n) == "string" and not IsSecret(n) then return n end
	end
	return ""
end

local function UpdateTarget()
	local th = ThemeKey()
	if th == "off" or not holder then return end
	local want = D().showTarget ~= false and UnitExists and UnitExists("target")
	local okL, tlvl, okH, cur, okM, max, okP, pcur, okPM, pmax
	local tname = ""
	if want then
		tname = UnitFullNameSafe("target")
		okL, tlvl = pcall(UnitLevel, "target")
		okH, cur = pcall(UnitHealth, "target")
		okM, max = pcall(UnitHealthMax, "target")
		okP, pcur = pcall(UnitPower, "target")
		okPM, pmax = pcall(UnitPowerMax, "target")
	end
	local tr, tg, tb = 0.84, 0.16, 0.14
	if want then tr, tg, tb = TargetColor() end
	local label = tname
	if okL and type(tlvl) == "number" and not IsSecret(tlvl) and tlvl > 0 then
		label = tlvl .. " · " .. label
	end
	local tm = D().textMode or "both"

	local function PaintTgt(tgt)
		if not tgt then return end
		if not RegisterUnitWatch and not Locked() then tgt:SetShown(want and true or false) end
		if not want then return end
		if okH and okM then
			pcall(tgt.bar.SetMinMaxValues, tgt.bar, 0, max)
			pcall(tgt.bar.SetValue, tgt.bar, cur)
		end
		tgt.bar:SetStatusBarColor(tr, tg, tb)
		tgt.name:SetText(label)
		FormatSingleText(tgt.pct, tm, okH, cur, okM, max, UnitHealthPercent and TargetPctFn or nil)
		if tgt.pow and tgt.powWrap then
			local hasPow = okPM and (IsSecret(pmax) or (type(pmax) == "number" and pmax > 0))
			tgt.powWrap:SetShown(hasPow and true or false)
			if hasPow then
				if okP and okPM then
					pcall(tgt.pow.SetMinMaxValues, tgt.pow, 0, pmax)
					pcall(tgt.pow.SetValue, tgt.pow, pcur)
				end
				local pr, pg, pb = PowerColor("target")
				tgt.pow:SetStatusBarColor(pr, pg, pb)
				if okP and type(pcur) == "number" and not IsSecret(pcur) and pcur <= 0 then
					tgt.powTxt:SetText("")
				else
					FormatSingleText(tgt.powTxt, tm, okP, pcur, okPM, pmax, UnitPowerPercent and TargetPowerPctFn or nil)
				end
			end
		end
	end

	if th == "diablo" and ui.dual then
		PaintTgt(ui.dual.tgt)
	elseif th == "split" and ui.split then
		PaintTgt(ui.split.tgt)
		ui.split.rightW.idle:SetShown(not want and not ui.split.liveOn)
	elseif th == "souls" and ui.souls then
		PaintTgt(ui.souls.tgt)
	elseif (th == "tactical" or (th == "pad_ffxiv" and HasGamepadBar())) and ui.tactical then
		PaintTgt(ui.tactical.tgt)
		ui.tactical.deck.stats:SetShown(not want)
	elseif th == "pad_ffxiv" and ui.padCross then
		PaintTgt(ui.padCross.tgt)
	elseif (th == "pad_arpg" or th == "pad_horizon") and ui.padBoss then
		PaintTgt(ui.padBoss.tgt)
	end
end

local function TargetCastTick(self)
	local now = GetTime and GetTime() or 0
	if not (self._s and self._e and self._e > self._s) then
		self:SetScript("OnUpdate", nil); self:Hide(); return
	end
	local rem = self._e - now
	if rem <= 0 then
		self:SetScript("OnUpdate", nil); self:Hide(); return
	end
	local prog = self._chan and rem or (now - self._s)
	self.bar:SetValue(math.max(0, math.min(self._e - self._s, prog)))
	self.time:SetFormattedText("%.1f", rem)
end

local function UpdateTargetCast()
	local b = ui.padBoss
	if not (b and b.cast) then return end
	local th = ThemeKey()
	local cast = b.cast
	if not (holder and (th == "pad_arpg" or th == "pad_horizon") and D().showTarget ~= false and UnitExists and UnitExists("target")) then
		cast:SetScript("OnUpdate", nil); cast:Hide(); return
	end
	-- (o nome da magia do alvo pode chegar secreto: nada de testar o valor em si)
	local name, tex, st, et, notInt, isChan
	local got = false
	if UnitCastingInfo then
		local ok, n, _, tx, s, e, _, _, ni = pcall(UnitCastingInfo, "target")
		if ok and (IsSecret(n) or n) then got = true; name, tex, st, et, notInt, isChan = n, tx, s, e, ni, false end
	end
	if not got and UnitChannelInfo then
		local ok, n, _, tx, s, e, _, ni = pcall(UnitChannelInfo, "target")
		if ok and (IsSecret(n) or n) then got = true; name, tex, st, et, notInt, isChan = n, tx, s, e, ni, true end
	end
	if not got then
		cast:SetScript("OnUpdate", nil); cast:Hide(); return
	end
	if not IsSecret(tex) and tex then cast.icon:SetTexture(tex)
	else cast.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark") end
	pcall(cast.spell.SetText, cast.spell, name)
	local unint = (not IsSecret(notInt)) and notInt == true
	if unint then
		cast.bar:SetStatusBarColor(0.56, 0.58, 0.62)
	elseif isChan then
		cast.bar:SetStatusBarColor(0.22, 0.72, 0.94)
	else
		cast.bar:SetStatusBarColor(0.92, 0.66, 0.16)
	end
	if type(st) == "number" and type(et) == "number" and not IsSecret(st) and not IsSecret(et) and et > st then
		cast._s, cast._e, cast._chan = st / 1000, et / 1000, isChan
		cast.bar:SetMinMaxValues(0, cast._e - cast._s)
		cast:Show()
		TargetCastTick(cast)
		cast:SetScript("OnUpdate", TargetCastTick)
	else
		-- Valor de tempo secreto no Forever: mostra barra cheia com o nome da magia sendo lançada
		cast._s, cast._e = nil, nil
		cast.bar:SetMinMaxValues(0, 1); cast.bar:SetValue(1)
		cast.time:SetText("")
		cast:SetScript("OnUpdate", nil)
		cast:Show()
	end
end

local combatStart = nil
local meterHoldUntil = 0
local inDungeon = false
local dgDone = false
local lastInstName = nil
local combatTicker = nil
local lastSplitIdleStr = ""

local function FormatDurability(pct)
	local col = pct < 25 and "|cffff4444" or (pct < 50 and "|cffffa830" or "|cffb8e0b0")
	return string.format("%s%d%%|r", col, pct)
end

local function CheckDungeonState()
	local inInst, instType = false, nil
	if IsInInstance then
		local ok, i, t = pcall(IsInInstance)
		if ok then inInst, instType = i, t end
	end
	if inInst and (instType == "party" or instType == "raid") then
		local instName = ""
		if GetInstanceInfo then
			local okN, nm = pcall(GetInstanceInfo)
			if okN and type(nm) == "string" then instName = nm end
		end
		if not inDungeon or instName ~= lastInstName then
			inDungeon = true
			dgDone = false
			lastInstName = instName
		end
		if not dgDone and C_Scenario and C_Scenario.GetStepInfo and C_Scenario.GetCriteriaInfo then
			local okS, _, _, numC = pcall(C_Scenario.GetStepInfo)
			if okS and type(numC) == "number" and numC > 0 then
				local allDone = true
				for i = 1, numC do
					local okC, _, _, comp = pcall(C_Scenario.GetCriteriaInfo, i)
					if not (okC and comp) then allDone = false; break end
				end
				if allDone then
					dgDone = true
					meterHoldUntil = (GetTime and GetTime() or 0) + 5
				end
			end
		end
	else
		inDungeon = false
		dgDone = false
		lastInstName = nil
	end
end

local function IsActiveDungeon()
	return inDungeon and not dgDone
end

-- qual linha do medidor é você: primeiro a marca do próprio jogo (isLocalPlayer / GUID) em
-- TODAS as linhas; só depois o nome completo, e só se um único bater. (No Forever o nome tem
-- sobrenome e o UnitName dá só o primeiro: "Tio Ed" e "Tio Paroba" eram os dois "Tio", e o
-- primeiro da lista virava "você")
local function FindMe(list)
	if type(list) ~= "table" then return nil end
	local okG, guid = pcall(UnitGUID, "player")
	if not okG or IsSecret(guid) then guid = nil end
	for i, src in ipairs(list) do
		if type(src) == "table" then
			if not IsSecret(src.isLocalPlayer) and src.isLocalPlayer == true then return i end
			if guid and not IsSecret(src.sourceGUID) and src.sourceGUID == guid then return i end
		end
	end
	local full = NS.FullName and NS.FullName("player")
	if not full then return nil end
	local hit
	for i, src in ipairs(list) do
		local nm = type(src) == "table" and src.name
		if type(nm) == "string" and not IsSecret(nm) then
			nm = nm:match("^(.-)%-[^%-]*$") or nm -- (sem o "-Reino")
			if nm == full then
				if hit then return nil end
				hit = i
			end
		end
	end
	return hit
end

local function ReadMyLiveRate(useOverall)
	local isHeal = (NS.Grupo and NS.Grupo.IsHealerNow and NS.Grupo.IsHealerNow()) and true or false
	if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromType) then return isHeal, nil end
	local E = Enum and Enum.DamageMeterType
	local SE = Enum and Enum.DamageMeterSessionType
	local mt = isHeal and ((E and E.HealingDone) or 2) or ((E and E.DamageDone) or 0)
	local st = useOverall and ((SE and SE.Overall) or 0) or ((SE and SE.Current) or 1)
	local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, st, mt)
	s = ok and type(s) == "table" and s or nil
	if not useOverall and (not s or type(s.combatSources) ~= "table" or #s.combatSources == 0)
		and not combatStart and NS.Historico and NS.Historico.LatestID and C_DamageMeter.GetCombatSessionFromID then
		local lid = NS.Historico.LatestID()
		if lid then
			local ok2, s2 = pcall(C_DamageMeter.GetCombatSessionFromID, lid, mt)
			if ok2 and type(s2) == "table" then s = s2 end
		end
	end
	if not (s and type(s.combatSources) == "table") then return isHeal, nil end
	local k = FindMe(s.combatSources)
	if k then return isHeal, s.combatSources[k].amountPerSecond end
	return isHeal, nil
end

local rateAbbrevCfg
local function RateAbbrevConfig()
	if rateAbbrevCfg ~= nil then return rateAbbrevCfg or nil end
	rateAbbrevCfg = false
	if not CreateAbbreviateConfig then return nil end
	local function B(at, ab, sig, frac)
		return { breakpoint = at, abbreviation = ab, significandDivisor = sig, fractionDivisor = frac, abbreviationIsGlobal = false }
	end
	local ok, cfg = pcall(CreateAbbreviateConfig, {
		B(1e9, "B", 1e7, 100), B(1e8, "M", 1e6, 1), B(1e7, "M", 1e5, 10), B(1e6, "M", 1e4, 100),
		B(1e5, "k", 1e3, 1), B(1e4, "k", 100, 10), B(1000, "k", 100, 10),
		B(1, "", 1, 1), B(0.000001, "", 1, 1),
	})
	if ok and cfg then rateAbbrevCfg = { config = cfg } end
	return rateAbbrevCfg or nil
end

local function PaintRateFS(fs, prefix, isHeal, aps)
	if not fs then return end
	local col = isHeal and "|cff4ee07a" or "|cffff9c38"
	local tag = isHeal and "HPS" or "DPS"
	if aps == nil then
		fs:SetText(prefix .. col .. "0 " .. tag .. "|r")
		return
	end
	if not IsSecret(aps) and type(aps) == "number" then
		local v = aps >= 1000 and Short(aps) or tostring(math.floor(aps + 0.5))
		fs:SetText(prefix .. col .. v .. " " .. tag .. "|r")
		return
	end
	local abbr = rawget(_G, "AbbreviateNumbers")
	local cfg = RateAbbrevConfig()
	if abbr and cfg then
		local ok = pcall(function()
			fs:SetText(prefix .. col .. abbr(aps, cfg) .. " " .. tag .. "|r")
		end)
		if ok then return end
	end
	if pcall(fs.SetFormattedText, fs, "%s%s%.0f %s|r", prefix, col, aps, tag) then return end
	fs:SetText(prefix .. col .. "0 " .. tag .. "|r")
end

-- Medidor ao vivo no painel da Esfera Dividida: quando o "Estilo dos quadros" toma o
-- lugar do alvo do Modelo, esse espaço mostra a luta: você e um para comparar (o 1º; ou
-- o 2º, quando o 1º é você), com a posição à esquerda. Em combate os números chegam
-- secretos: vão direto para a barra e o texto, sem conta. O botão troca o que mede.
do
	local MODES = {
		{ key = "dmg", enum = "DamageDone", fb = 0, icon = "Interface\\Icons\\Ability_DualWield" },
		{ key = "heal", enum = "HealingDone", fb = 2, icon = "Interface\\Icons\\Spell_Holy_FlashHeal" },
		{ key = "taken", enum = "DamageTaken", fb = 7, icon = "Interface\\Icons\\INV_Shield_06" },
	}
	local EASE = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
	local lm
	local function Mode()
		local k = NS.db and NS.db.orbs and NS.db.orbs.liveMode
		for i, m in ipairs(MODES) do
			if m.key == k then return m, i, false end
		end
		local heal = NS.Grupo and NS.Grupo.IsHealerNow and NS.Grupo.IsHealerNow()
		if heal then return MODES[2], 2, true end
		return MODES[1], 1, true
	end
	local function HasList(s) return type(s) == "table" and type(s.combatSources) == "table" and #s.combatSources > 0 end
	-- a luta atual; fora de combate, a última
	local function Session(m)
		if not (C_DamageMeter and C_DamageMeter.GetCombatSessionFromType) then return nil end
		local E, SE = Enum and Enum.DamageMeterType, Enum and Enum.DamageMeterSessionType
		local mt = (E and E[m.enum]) or m.fb
		local ok, s = pcall(C_DamageMeter.GetCombatSessionFromType, (SE and SE.Current) or 1, mt)
		s = ok and s or nil
		if not HasList(s) and not combatStart and NS.Historico and NS.Historico.LatestID and C_DamageMeter.GetCombatSessionFromID then
			local id = NS.Historico.LatestID()
			if id then
				local ok2, s2 = pcall(C_DamageMeter.GetCombatSessionFromID, id, mt)
				if ok2 then s = s2 end
			end
		end
		return HasList(s) and s or nil
	end
	local function Rate(fs, v)
		if type(v) == "number" and not IsSecret(v) then
			fs:SetText(v >= 1000 and Short(v) or tostring(math.floor(v + 0.5)))
			return
		end
		local abbr, cfg = rawget(_G, "AbbreviateNumbers"), RateAbbrevConfig()
		if abbr and cfg and pcall(function() fs:SetText(abbr(v, cfg)) end) then return end
		if not pcall(fs.SetFormattedText, fs, "%.0f", v) then fs:SetText("") end
	end
	local function Row(parent)
		local r = CreateFrame("Frame", nil, parent)
		r:SetHeight(12)
		r.rank = r:CreateFontString(nil, "OVERLAY")
		r.rank:SetFont(FONT, 9, "OUTLINE")
		r.rank:SetWidth(22)
		r.rank:SetJustifyH("RIGHT")
		r.rank:SetPoint("LEFT", 0, 0)
		local track = r:CreateTexture(nil, "BACKGROUND")
		track:SetPoint("TOPLEFT", 26, 0)
		track:SetPoint("BOTTOMRIGHT")
		track:SetColorTexture(0, 0, 0, 0.5)
		r.bar = CreateFrame("StatusBar", nil, r)
		r.bar:SetPoint("TOPLEFT", 26, 0)
		r.bar:SetPoint("BOTTOMRIGHT")
		r.bar:SetStatusBarTexture(BAR_TEX)
		r.bar:SetMinMaxValues(0, 1)
		r.bar:SetValue(0)
		r.val = r.bar:CreateFontString(nil, "OVERLAY")
		r.val:SetFont(FONT, 9, "OUTLINE")
		r.val:SetPoint("RIGHT", -3, 0)
		r.name = r.bar:CreateFontString(nil, "OVERLAY")
		r.name:SetFont(FONT, 9, "OUTLINE")
		r.name:SetWordWrap(false)
		r.name:SetJustifyH("LEFT")
		r.name:SetPoint("LEFT", 4, 0)
		r.name:SetPoint("RIGHT", r.val, "LEFT", -4, 0)
		return r
	end
	local function Fill(r, i, src, max, me)
		r.rank:SetFormattedText(L.ORB_LIVE_RANK, i)
		if me then r.rank:SetTextColor(1, 0.82, 0.3) else r.rank:SetTextColor(0.62, 0.6, 0.55) end
		pcall(r.bar.SetMinMaxValues, r.bar, 0, max or 1)
		if not (EASE and pcall(r.bar.SetValue, r.bar, src.totalAmount, EASE)) then pcall(r.bar.SetValue, r.bar, src.totalAmount) end
		local cls = not IsSecret(src.classFilename) and type(src.classFilename) == "string" and src.classFilename or nil
		local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
		local a = me and 0.95 or 0.55
		if cc then r.bar:SetStatusBarColor(cc.r, cc.g, cc.b, a) else r.bar:SetStatusBarColor(0.70, 0.52, 0.22, a) end
		if me then
			r.name:SetText(L.ORB_LIVE_YOU)
		else
			local nm = src.name
			if type(nm) == "string" and not IsSecret(nm) then nm = nm:match("^([^%-]+)") or nm end
			if not pcall(r.name.SetText, r.name, nm) then r.name:SetText("?") end
		end
		r.name:SetTextColor(1, 1, 1, me and 1 or 0.8)
		Rate(r.val, src.amountPerSecond)
		r:Show()
	end
	local function Tip(self)
		local m, _, auto = Mode()
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.ORB_LIVE_T, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.ORB_LIVE_D, 0.85, 0.85, 0.85, true)
		GameTooltip:AddLine(" ")
		for _, x in ipairs(MODES) do
			local on = x == m
			GameTooltip:AddLine((on and "> " or "   ") .. (L["MT_M_" .. x.key] or x.key) .. ((on and auto) and ("  (" .. L.ORB_LIVE_AUTO .. ")") or ""),
				on and 1 or 0.7, on and 0.82 or 0.7, on and 0.2 or 0.7)
		end
		GameTooltip:AddLine(L.ORB_LIVE_CLICK, 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end
	local function Build(par)
		lm = CreateFrame("Frame", nil, par)
		lm:SetHeight(26)
		local btn = CreateFrame("Button", nil, lm)
		btn:SetSize(24, 24)
		btn:SetPoint("RIGHT", 0, 0)
		btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		local edge = btn:CreateTexture(nil, "BACKGROUND")
		edge:SetAllPoints()
		edge:SetColorTexture(0.52, 0.42, 0.22, 0.95)
		btn.icon = btn:CreateTexture(nil, "ARTWORK")
		btn.icon:SetPoint("TOPLEFT", 1, -1)
		btn.icon:SetPoint("BOTTOMRIGHT", -1, 1)
		btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		local hl = btn:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.15)
		btn:SetScript("OnClick", function(self, button)
			local d = NS.db and NS.db.orbs
			if not d then return end
			if button == "RightButton" then
				d.liveMode = nil
			else
				local _, i = Mode()
				d.liveMode = MODES[i % #MODES + 1].key
			end
			OB.LiveMeter()
			Tip(self)
		end)
		btn:SetScript("OnEnter", Tip)
		btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
		lm.btn = btn
		lm.rows = { Row(lm), Row(lm) }
		lm.rows[1]:SetPoint("TOPLEFT", 0, 0)
		lm.rows[1]:SetPoint("RIGHT", btn, "LEFT", -4, 0)
		lm.rows[2]:SetPoint("BOTTOMLEFT", 0, 0)
		lm.rows[2]:SetPoint("RIGHT", btn, "LEFT", -4, 0)
		lm.empty = lm:CreateFontString(nil, "OVERLAY")
		lm.empty:SetFont(FONT, 10, "OUTLINE")
		lm.empty:SetTextColor(0.62, 0.58, 0.50)
		lm.empty:SetPoint("LEFT", 4, 0)
		lm.empty:SetPoint("RIGHT", btn, "LEFT", -4, 0)
		lm.empty:SetJustifyH("LEFT")
		lm.empty:SetWordWrap(false)
	end
	function OB.LiveMeter()
		local m = ui.split
		local want = m and ThemeKey() == "split" and m.tgt.ufMuted and m.rightW.micro:IsShown() and C_DamageMeter ~= nil
		if not want then
			if lm then lm:Hide() end
			if m and m.liveOn then
				m.liveOn = nil
				m.rightW.idle:SetShown(not m.tgt:IsShown())
			end
			return
		end
		if not lm then Build(m.rightW) end
		lm:ClearAllPoints()
		lm:SetPoint("TOPLEFT", m.rightW, "TOPLEFT", 18, -22)
		lm:SetPoint("TOPRIGHT", m.rightW, "TOPRIGHT", -8, -22)
		m.liveOn = true
		m.rightW.idle:Hide()
		local mode = Mode()
		lm.btn.icon:SetTexture(mode.icon)
		lm:Show()
		local s = Session(mode)
		local r1, r2 = lm.rows[1], lm.rows[2]
		if not s then
			r1:Hide(); r2:Hide()
			lm.empty:SetText(L.ORB_LIVE_EMPTY)
			lm.empty:Show()
			return
		end
		lm.empty:Hide()
		local list = s.combatSources
		local k = FindMe(list)
		-- de cima: o 1º; embaixo: você (ou o 2º, quando o 1º é você / você não aparece)
		local b = (k and k > 1) and k or (list[2] and 2 or nil)
		Fill(r1, 1, list[1], s.maxAmount, k == 1)
		if b then Fill(r2, b, list[b], s.maxAmount, k == b) else r2:Hide() end
	end
end

local function HasLiveStatus(th)
	return th == "tactical" or th == "split" or th == "pad_ffxiv" or th == "pad_horizon"
end

local function UpdateCombatStatus()
	pcall(OB.LiveMeter)
	local th = ThemeKey()
	local tacFS = ((th == "tactical" or (th == "pad_ffxiv" and HasGamepadBar())) and ui.tactical) and ui.tactical.mid.info or nil
	local splFS = (th == "split" and ui.split) and ui.split.rightW.stats or nil
	local padFS = (th == "pad_ffxiv" and not HasGamepadBar() and ui.padCross) and ui.padCross.core.info or nil
	local horFS = (th == "pad_horizon" and ui.souls) and ui.souls.info or nil
	if not (tacFS or splFS or padFS or horFS) then return end

	local now = GetTime and GetTime() or 0
	if combatStart then
		local sec = math.max(0, math.floor(now - combatStart))
		local prefix = string.format("|cffd6cfc0%02d:%02d|r · ", math.floor(sec / 60), sec % 60)
		local isHeal, aps = ReadMyLiveRate(false)
		if tacFS then PaintRateFS(tacFS, prefix, isHeal, aps) end
		if splFS then PaintRateFS(splFS, prefix, isHeal, aps) end
		if padFS then PaintRateFS(padFS, prefix, isHeal, aps) end
		if horFS then PaintRateFS(horFS, prefix, isHeal, aps) end
		return
	end
	if IsActiveDungeon() then
		local isHeal, aps = ReadMyLiveRate(true)
		if tacFS then PaintRateFS(tacFS, "|cff9ea6b2DG|r · ", isHeal, aps) end
		if splFS then PaintRateFS(splFS, "|cff9ea6b2DG|r · ", isHeal, aps) end
		if padFS then PaintRateFS(padFS, "|cff9ea6b2DG|r · ", isHeal, aps) end
		if horFS then PaintRateFS(horFS, "|cff9ea6b2DG|r · ", isHeal, aps) end
		return
	end
	if meterHoldUntil > now then
		local isHeal, aps = ReadMyLiveRate(false)
		if tacFS then PaintRateFS(tacFS, "", isHeal, aps) end
		if splFS then PaintRateFS(splFS, "", isHeal, aps) end
		if padFS then PaintRateFS(padFS, "", isHeal, aps) end
		if horFS then PaintRateFS(horFS, "", isHeal, aps) end
		return
	end
	local gold = GetMoney and math.floor((GetMoney() or 0) / 10000) or 0
	local dur = ArmorDurabilityPct()
	local shortIdle = string.format("|cffffd24d%dg|r · %s", gold, FormatDurability(dur))
	if tacFS then tacFS:SetText(shortIdle) end
	if padFS then padFS:SetText(shortIdle) end
	if horFS then horFS:SetText(shortIdle) end
	if splFS and lastSplitIdleStr ~= "" then
		splFS:SetText(lastSplitIdleStr)
	end
end

local function EnsureCombatTicker()
	local th = ThemeKey()
	local now = GetTime and GetTime() or 0
	local need = HasLiveStatus(th) and (combatStart ~= nil or IsActiveDungeon() or meterHoldUntil > now)
	if not need then
		if combatTicker then combatTicker:Cancel(); combatTicker = nil end
		return
	end
	if not combatTicker and C_Timer and C_Timer.NewTicker then
		combatTicker = C_Timer.NewTicker(1, function()
			local tNow = GetTime and GetTime() or 0
			local curTh = ThemeKey()
			UpdateCombatStatus()
			if not (HasLiveStatus(curTh) and (combatStart ~= nil or IsActiveDungeon() or meterHoldUntil > tNow)) then
				if combatTicker then combatTicker:Cancel(); combatTicker = nil end
			end
		end)
	end
end

-- barras de XP dos Modelos
local function XPBars()
	return {
		ui.dual and ui.dual.tray.xp, ui.split and ui.split.rightW.xp, ui.souls and ui.souls.xpBar,
		ui.tactical and ui.tactical.deck.xp, ui.padCross and ui.padCross.core.xp,
	}
end
-- XP como no jogo: roxa; azul com o descanso (e o trecho do bônus mais claro)
local XP_NORMAL, XP_RESTED = { 0.58, 0.22, 0.82 }, { 0.12, 0.44, 0.96 }
local function PaintXP(bar, frac, rest)
	if not bar then return end
	bar:SetValue(frac)
	local c = rest > 0 and XP_RESTED or XP_NORMAL
	bar:SetStatusBarColor(c[1], c[2], c[3])
	local t = bar.restTex
	if not t then return end
	local w = bar:GetWidth() or 0
	local rw = math.min(rest, 1 - frac) * w
	if w <= 0 or rw < 1 then t:Hide() return end
	t:ClearAllPoints()
	t:SetPoint("TOPLEFT", bar, "TOPLEFT", math.floor(frac * w + 0.5), 0)
	t:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", math.floor(frac * w + 0.5), 0)
	t:SetWidth(rw)
	t:Show()
end
local function UpdateXPAndInfo()
	local th = ThemeKey()
	if th == "off" or not holder then return end
	local okX, xp = pcall(UnitXP, "player")
	local okM, mx = pcall(UnitXPMax, "player")
	local ok = okX and okM and type(xp) == "number" and type(mx) == "number" and not IsSecret(xp) and not IsSecret(mx) and mx > 0
	local frac = ok and (xp / mx) or 0
	local rest = 0
	if ok and GetXPExhaustion then
		local okR, r = pcall(GetXPExhaustion)
		if okR and type(r) == "number" and not IsSecret(r) and r > 0 then rest = r / mx end
	end
	-- no nível máximo: a reputação marcada (na cor dela); sem nenhuma, as barras somem
	local rp = OB.AtMaxLevel() and (OB.WatchedRep() or false) or nil
	for _, b in pairs(XPBars()) do
		if rp == nil then
			b:SetAlpha(1)
			PaintXP(b, frac, rest)
		elseif rp then
			b:SetAlpha(1)
			PaintXP(b, rp.cur / rp.max, 0)
			b:SetStatusBarColor(rp.r, rp.g, rp.b)
		else
			b:SetAlpha(0)
		end
	end

	-- Nome completo (compatível com sobrenome do Forever!) / Nível / Ouro / Bolsas / Durabilidade
	local pname = UnitFullNameSafe("player")
	local plvl = UnitLevel and UnitLevel("player") or 1
	local cr, cg, cb = ClassColor("player")
	local gold = GetMoney and math.floor((GetMoney() or 0) / 10000) or 0
	local freeBags = 0
	if C_Container and C_Container.GetContainerNumFreeSlots then
		for bag = 0, 4 do
			local okF, f = pcall(C_Container.GetContainerNumFreeSlots, bag)
			if okF and type(f) == "number" then freeBags = freeBags + f end
		end
	end
	local dur = ArmorDurabilityPct()
	lastSplitIdleStr = string.format("|cffffd24d%dg|r · |cffb8e0b0%d|r %s · %s", gold, freeBags, L.ORB_BAGS, FormatDurability(dur))

	if ui.split then
		local lbl = string.format("%s |cffc8b890Lv %d|r", pname, plvl)
		ui.split.leftW.name:SetText(lbl)
		ui.split.rightW.pname:SetText(lbl)
		if cr then
			local lr, lg, lb = 0.35 + cr * 0.65, 0.35 + cg * 0.65, 0.35 + cb * 0.65
			ui.split.leftW.name:SetTextColor(lr, lg, lb)
			ui.split.rightW.pname:SetTextColor(lr, lg, lb)
		end
		ui.split.rightW.stats:SetText(lastSplitIdleStr)
	end
	if ui.souls then
		ui.souls.med.lvl:SetText(tostring(plvl))
		ApplyPlayerClassCrest(ui.souls.med.clsBg)
	end
	if ui.tactical then
		ui.tactical.me.name:SetText(string.format("%d · %s", plvl, pname))
		ui.tactical.me.name:SetTextColor(1, 0.98, 0.92)
		ui.tactical.deck.stats:SetText(string.format("|cff9c9484%s|r\n|cffb8e0b0%d|r %s", L.ORB_NO_TARGET, freeBags, L.ORB_BAGS))
	end
	if ui.padCross then
		ui.padCross.core.name:SetText(string.format("%d · %s", plvl, pname))
		ui.padCross.core.name:SetTextColor(1, 0.98, 0.92)
	end
	UpdateCombatStatus()
	EnsureCombatTicker()
end

------------------------------------------------------------------------
-- o painel de informações da Esfera dividida (nome, status, alvo, atalhos, XP) num tamanho
-- (w, h na escala do painel); quem chama põe o ponto
local function SplitPanel(m, sc, w, h)
	m.rightW:SetScale(sc)
	m.rightW:SetSize(w, math.max(84, h))
	m.rightW:ClearAllPoints()
	m.rightW.pname:Show(); m.rightW.pname:SetWordWrap(false)
	m.rightW.pname:ClearAllPoints(); m.rightW.pname:SetPoint("TOPLEFT", 18, -7)
	m.rightW.micro:Show(); m.rightW.micro:ClearAllPoints(); m.rightW.micro:SetPoint("BOTTOMLEFT", 18, 12)
	m.rightW.xp:SetShown(not m.xpHidden) -- (com o globo de XP no lugar da esfera, sai)
	m.rightW.xp:ClearAllPoints(); m.rightW.xp:SetPoint("BOTTOMLEFT", 16, 3); m.rightW.xp:SetPoint("BOTTOMRIGHT", -6, 3)
	m.rightW.xp:LayoutTicks()
	m.tgt:ClearAllPoints(); m.tgt:SetPoint("TOPLEFT", 18, -24); m.tgt:SetPoint("TOPRIGHT", -8, -24)
	m.rightW.idle:ClearAllPoints(); m.rightW.idle:SetPoint("TOPLEFT", 18, -28)
	m.rightW.stats:ClearAllPoints(); m.rightW.stats:SetPoint("TOPRIGHT", -8, -7)
end

-- Layout principal (posiciona cada tema sem sobrepor barras de ação!)
------------------------------------------------------------------------
local function BuildRoot()
	if holder then return holder end
	if Locked() then return nil end
	holder = CreateFrame("Frame", "EngenhocaHudRoot", UIParent, "SecureHandlerStateTemplate")
	holder:SetAllPoints(UIParent)
	holder:SetFrameStrata("LOW")
	holder:Hide()
	trays = CreateFrame("Frame", "EngenhocaHudTrays", UIParent, "SecureHandlerStateTemplate")
	trays:SetAllPoints(UIParent)
	trays:SetFrameStrata("BACKGROUND")
	trays:Hide()
	return holder
end

local function SetTargetWatch(tgt, on)
	if not tgt or Locked() then return end
	if on then
		if RegisterUnitWatch then RegisterUnitWatch(tgt)
		else tgt:SetShown(UnitExists and UnitExists("target") or false) end
	else
		if UnregisterUnitWatch then UnregisterUnitWatch(tgt) end
		tgt:Hide()
	end
end

local function EnsureBarTray()
	if ui.barTray then return ui.barTray end
	local t = CreateFrame("Frame", nil, trays)
	t:SetFrameStrata("BACKGROUND")
	t:EnableMouse(false)
	UI.Box(t, { 0.42, 0.34, 0.20, 0.78 }, { 0.04, 0.04, 0.05, 0.84 })
	t:Hide()
	ui.barTray = t
	return t
end

local partyDock = nil
local castDock = nil
local hbarDock = nil
local tipDock = nil
local lootDock = nil
local inLayout = false

-- Peça encaixada pelo modelo que você arrastou no "Mover peças na tela": sai do encaixe SÓ neste
-- modelo e usa o lugar que você escolheu (clique direito na moldura = volta para o lugar do modelo)
local function DockFree(piece)
	local f = NS.db and D().free
	local t = type(f) == "table" and f[ThemeKey()] or nil
	return type(t) == "table" and t[piece] == true
end
OB.IsDockFree = DockFree
function OB.SetDockFree(piece, on)
	if not NS.db then return end
	local d, th = D(), ThemeKey()
	if th == "off" then return end
	if type(d.free) ~= "table" then d.free = {} end
	if type(d.free[th]) ~= "table" then d.free[th] = {} end
	d.free[th][piece] = on and true or nil
end
function OB.FreeSnapshot()
	local out = {}
	local f = NS.db and D().free
	if type(f) == "table" then
		for th, t in pairs(f) do
			if type(t) == "table" then
				out[th] = {}
				for k, v in pairs(t) do out[th][k] = v end
			end
		end
	end
	return out
end
function OB.FreeRestore(t)
	if not NS.db then return end
	D().free = type(t) == "table" and t or {}
	OB.Layout()
end

function OB.PartyDockPos()
	if partyDock and not DockFree("party") then return partyDock.x, partyDock.y end
	return nil
end
function OB.CastDockPos()
	if castDock and not DockFree("cast") then return castDock.x, castDock.y end
	return nil
end
function OB.HighlightDockPos()
	if hbarDock and not DockFree("hbar") then return hbarDock.x, hbarDock.y, hbarDock.col end
	return nil
end
function OB.TipDockPos()
	if tipDock and not DockFree("tooltip") then return tipDock.x, tipDock.y, tipDock.pt end
	return nil
end
function OB.LootDockPos()
	if lootDock and not DockFree("loot") then return lootDock.x, lootDock.y, lootDock.pt end
	return nil
end
function OB.OnPartyChanged()
	if inLayout or Locked() or not (NS.db and IsOn()) then return end
	OB.Layout()
end

local function ClearDocks()
	local hadParty = partyDock ~= nil
	local hadHbar = hbarDock ~= nil
	partyDock = nil
	castDock = nil
	hbarDock = nil
	tipDock = nil
	lootDock = nil
	lastDockArgs = nil
	if NS.PlaceCastAbove then pcall(NS.PlaceCastAbove, nil, nil) end
	if NS.PlaceLoot then pcall(NS.PlaceLoot) end
	if hadHbar and NS.Cooldowns and NS.Cooldowns.LayoutBar then pcall(NS.Cooldowns.LayoutBar) end
	if hadParty and NS.Grupo and NS.Grupo.Layout then pcall(NS.Grupo.Layout) end
	if NS.Frames and NS.Frames.PlacePos then pcall(NS.Frames.PlacePos) end
end

local function RunLayout()

	local th = ThemeKey()
	if th == "off" then
		RestoreClassicBar()
		ClearDocks()
		ApplyBlizzTrim()
		if NS.Chat and NS.Chat.PlaceChat then pcall(NS.Chat.PlaceChat) end
		SyncDJTracker("off")
		if NS.Medidor and NS.Medidor.RefreshPos then pcall(NS.Medidor.RefreshPos) end
		for _, mod in pairs(ui) do
			if type(mod) == "table" and mod.tgt then SetTargetWatch(mod.tgt, false) end
		end
		if holder then
			if RegisterStateDriver then
				RegisterStateDriver(holder, "visibility", "hide")
				RegisterStateDriver(trays, "visibility", "hide")
			else holder:Hide(); trays:Hide() end
		end
		return
	end
	if not BuildRoot() then return end

	-- Esconde todos os outros layouts antes de montar o ativo
	for _, mod in pairs(ui) do
		if type(mod) == "table" then
			if mod.root then mod.root:Hide() end
			if mod.tray then mod.tray:Hide() end
			if mod.tray2 then mod.tray2:Hide() end
			if mod.extraTray then mod.extraTray:Hide() end
			if mod.tgt then SetTargetWatch(mod.tgt, false) end
		end
	end
	if ui.barTray then ui.barTray:Hide() end

	local d = D()
	local wantTgt = d.showTarget ~= false
	local sc = math.max(0.70, math.min(1.40, (tonumber(d.scale) or 100) / 100))
	local osc = math.max(0.70, math.min(1.60, (tonumber(d.orbScale) or 100) / 100))
	local ox, oy = tonumber(d.x) or 0, tonumber(d.y) or 0
	local sw = d.swirl ~= false
	local tm = d.textMode or "both"

	local replace = ReplaceOn()
	local bl, br, bb, bt, splitInfo
	if replace then
		bl, br, bb, bt, splitInfo = ApplyClassicBarLayout(th, sc, ox, oy, osc)
	else
		RestoreClassicBar()
		ClearDocks()
		ApplyBlizzTrim()
		bl, br, bb, bt = MeasureActionBar()
	end
	if not bl then bl, br, bb, bt = MeasureActionBar() end
	local barW = math.max(240, br - bl)
	local barMidX = (bl + br) / 2 - ((UIParent and UIParent:GetWidth()) or 1280) / 2
	local addOx, addOy = replace and 0 or ox, replace and 0 or oy

	local stackX = replace and ox or (barMidX + addOx)
	local stackY = bt + 10
	local dockOrbTop = bt + 10
	local dockOrbOffset = barW / 2 + 64

	-- Verifica se o Quadro de Grupo (Healer) da Engenhoca está ativo e horizontal
	local pActive, pAnchor, pH, pW = false, nil, 0, 0
	if replace and NS.Grupo and NS.Grupo.IsDockable and not DockFree("party") then
		pActive, pAnchor, pH, pW = NS.Grupo.IsDockable()
	end
	local partyTopY = nil
	local function PlacePartyAt(y)
		if pActive and pAnchor then
			partyDock = { x = stackX, y = y }
			pAnchor:ClearAllPoints()
			pAnchor:SetPoint("BOTTOM", UIParent, "BOTTOM", stackX, y)
			partyTopY = y + (pH or 48)
			return partyTopY + 8
		else
			local hadParty = partyDock ~= nil
			partyDock = nil
			if hadParty and NS.Grupo and NS.Grupo.Layout then pcall(NS.Grupo.Layout) end
			return y
		end
	end

	if th == "diablo" then
		local m = EnsureDualOrbs()
		local tinfo = THEMES[th]

		-- Bandeja atrás da barra de ação (BACKGROUND, nunca cobre botões!)
		local padBot = replace and 12 or 10
		local trayH = math.max(54, (bt - bb) + padBot + 10)
		local trayBot = math.max(2, bb - padBot) + addOy
		local sz = math.floor(math.max(114, math.min(138, trayH + 6)) * sc * osc + 0.5)
		StyleFullOrb(m.left, sz, tinfo.bezel, tinfo.inner, sw, tm)
		StyleFullOrb(m.right, sz, tinfo.bezel, tinfo.inner, sw, tm)
		m.tray:ClearAllPoints()
		m.tray:SetSize(barW + 24, trayH)
		m.tray:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bl - 12 + addOx, trayBot)
		m.tray.bg:SetColorTexture(0.055, 0.045, 0.045, 0.88)
		m.tray.topTrim:SetColorTexture(0.46, 0.36, 0.24, 0.88)
		m.tray.botTrim:SetColorTexture(0.36, 0.16, 0.12, 0.88)
		m.tray.xp:SetStatusBarColor(0.76, 0.58, 0.20)
		for _, fl in ipairs(m.tray.flasks) do fl:Hide() end
		m.tray.xp:LayoutTicks()
		m.tray:Show()

		-- Orbes apoiados na base, FORA das pontas esquerda e direita da bandeja (ZERO sobreposição!)
		m.left:ClearAllPoints()
		m.left:SetPoint("BOTTOMRIGHT", m.tray, "BOTTOMLEFT", 6, -4)
		m.right:ClearAllPoints()
		m.right:SetPoint("BOTTOMLEFT", m.tray, "BOTTOMRIGHT", -6, -4)

		stackY = trayBot + trayH + 6
		dockOrbTop = math.max(trayBot + trayH, trayBot - 4 + sz)
		dockOrbOffset = (barW + 24) / 2 + sz / 2 - 6
		if replace then stackY = PlacePartyAt(stackY) end
		SetTargetWatch(m.tgt, wantTgt)
		m.root:Show()

	elseif th == "split" then
		local m = EnsureSplit()
		if replace and splitInfo then
			StyleSplitOrb(m.center, splitInfo.orbSz, sw, tm)
			m.center:ClearAllPoints()
			m.center:SetPoint("BOTTOM", UIParent, "BOTTOM", ox, splitInfo.hubY)

			-- Asa Esquerda = bandeja BACKGROUND envolvendo os 12 ActionButtons em 6x2!
			m.leftW:Hide()
			m.tray:ClearAllPoints()
			m.tray:SetSize(splitInfo.wingW, splitInfo.wingH)
			m.tray:SetPoint("RIGHT", m.center, "LEFT", math.floor(6 * sc), 0)
			m.tray:Show()
		end
		if replace and splitInfo and splitInfo.bars then
			-- bandejas medidas pelos próprios botões (não pela esfera): sempre alinhadas
			m.tray:ClearAllPoints()
			m.tray:SetSize(math.max(1, splitInfo.wingW), splitInfo.wingH)
			m.tray:SetPoint("BOTTOMLEFT", UIParent, "BOTTOM", splitInfo.trayL[1], splitInfo.trayL[2])
			m.tray:Show()
			if splitInfo.wingW2 > 0 then
				m.tray2:ClearAllPoints()
				m.tray2:SetSize(splitInfo.wingW2, splitInfo.wingH)
				m.tray2:SetPoint("BOTTOMLEFT", UIParent, "BOTTOM", splitInfo.trayR[1], splitInfo.trayR[2])
				m.tray2:Show()
			end
			if splitInfo.mode == "below" then
				-- Painel embaixo: o mesmo painel de informações, no lugar da barra de baixo
				m.rightW:Show()
				-- (o tamanho do painel ao lado, não o da asa: a asa aqui tem dois blocos)
				SplitPanel(m, sc, 256, 84)
				m.rightW:SetPoint("BOTTOM", UIParent, "BOTTOM", ox / sc, splitInfo.panelY / sc)
			else
				m.rightW:Hide()
			end
			stackY = splitInfo.hubY + splitInfo.orbSz + 6
			dockOrbTop = stackY
			dockOrbOffset = splitInfo.orbSz / 2 + math.max(splitInfo.wingW, splitInfo.wingW2) * 0.6
			stackY = PlacePartyAt(stackY)
		elseif replace and splitInfo then
			m.rightW:Show()

			-- Asa Direita = painel completo de Interface (Nome, Status, Alvo, Micro-atalhos, XP)
			SplitPanel(m, sc, math.max(256, math.floor(splitInfo.wingW / sc + 0.5)), math.max(84, math.floor(splitInfo.wingH / sc + 0.5)))
			m.rightW:SetPoint("LEFT", m.center, "RIGHT", -6, 0)
			m.center:SetFrameLevel(m.rightW:GetFrameLevel() + 6)

			if splitInfo.hasExtra then
				m.extraTray:ClearAllPoints()
				m.extraTray:SetSize((br - bl) + 16, (bt - bb) + 10)
				m.extraTray:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bl - 8, math.max(2, bb - 5))
				m.extraTray:Show()
			end
			stackY = splitInfo.hubY + splitInfo.orbSz + 6
			dockOrbTop = stackY
			dockOrbOffset = splitInfo.orbSz / 2 + splitInfo.wingW * 0.6
			stackY = PlacePartyAt(stackY)
		else
			local sz = math.floor(110 * sc + 0.5)
			StyleSplitOrb(m.center, sz, sw, tm)
			m.rightW:Show()
			m.leftW:SetScale(sc); m.leftW:Show()
			m.rightW:SetScale(sc); m.rightW:SetSize(184, 58)
			m.rightW.pname:Hide(); m.rightW.micro:Hide(); m.rightW.xp:Hide()
			m.tgt:ClearAllPoints(); m.tgt:SetPoint("TOPLEFT", 14, -7); m.tgt:SetPoint("TOPRIGHT", -8, -7)
			m.rightW.idle:ClearAllPoints(); m.rightW.idle:SetPoint("TOPLEFT", 14, -11)
			m.rightW.stats:ClearAllPoints(); m.rightW.stats:SetPoint("BOTTOMLEFT", 14, 9)
			m.center:ClearAllPoints()
			m.center:SetPoint("BOTTOM", UIParent, "BOTTOM", barMidX + addOx, bt + 14 + addOy)
			m.leftW:ClearAllPoints()
			m.leftW:SetPoint("RIGHT", m.center, "LEFT", 12, -2)
			m.rightW:ClearAllPoints()
			m.rightW:SetPoint("LEFT", m.center, "RIGHT", -12, -2)
		end
		SetTargetWatch(m.tgt, wantTgt and m.rightW:IsShown())
		m.root:Show()

	elseif th == "souls" then
		local m = EnsureSouls()
		if replace then
			local btF = EnsureBarTray()
			btF:ClearAllPoints()
			btF:SetSize(barW + 16, (bt - bb) + 10)
			btF:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bl - 8, math.max(2, bb - 5))
			btF:Show()
		end
		m.box:SetScale(sc)
		m.box:ClearAllPoints()
		if d.soulsPos == "bottom" then
			stackY = bt + 10
			if replace then stackY = PlacePartyAt(stackY) end
			m.box:SetPoint("BOTTOM", UIParent, "BOTTOM", stackX, stackY)
			stackY = stackY + math.floor(84 * sc) + 6
		else
			m.box:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 28 + ox, -60 + oy)
			stackY = bt + 10
			if replace then stackY = PlacePartyAt(stackY) end
		end
		m.xpBar:LayoutTicks()
		if m.info then m.info:Hide() end
		SetTargetWatch(m.tgt, wantTgt)
		m.root:Show()

	elseif th == "tactical" then
		local m = EnsureTactical()
		if replace then
			local btF = EnsureBarTray()
			btF:ClearAllPoints()
			btF:SetSize(barW + 16, (bt - bb) + 10)
			btF:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", bl - 8, math.max(2, bb - 5))
			btF:Show()
		end
		-- No Tático: o Deck fica logo acima das skills e o Quadro de Grupo (se ativo) sobe acima dele
		stackY = bt + 10
		m.deck:SetScale(sc)
		m.deck:ClearAllPoints()
		m.deck:SetPoint("BOTTOM", UIParent, "BOTTOM", stackX, stackY)
		m.deck.xp:LayoutTicks()
		SetTargetWatch(m.tgt, wantTgt)
		m.root:Show()
		stackY = stackY + math.floor(62 * sc + 0.5) + 6
		if replace then stackY = PlacePartyAt(stackY) end
		dockOrbTop = stackY
		dockOrbOffset = math.max(barW / 2, math.floor(492 * sc / 2)) + 40

	elseif th == "pad_ffxiv" then
		if splitInfo and splitInfo.cp then
			-- Cross-Hotbar nativo do Forever (x=±295, y=112..360):
			-- Deck horizontal limpo encaixado EMBAIXO do LT+RT (y=26..84), ZERO sobreposição com o arco radial!
			local m = EnsureTactical()
			m.deck:SetScale(0.92 * sc)
			m.deck:ClearAllPoints()
			m.deck:SetPoint("BOTTOM", UIParent, "BOTTOM", stackX, 26 + oy)
			m.deck.xp:LayoutTicks()
			SetTargetWatch(m.tgt, wantTgt)
			m.root:Show()
			stackY = 366 + oy
			if replace then stackY = PlacePartyAt(stackY) end
		else
			local m = EnsurePadCross()
			m.core:SetScale(sc)
			m.core:ClearAllPoints()
			if replace and splitInfo then
				m.tray:Show()
				m.tray.leftCross:SetSize(splitInfo.crossSz, splitInfo.crossSz)
				m.tray.leftCross:ClearAllPoints()
				m.tray.leftCross:SetPoint("CENTER", UIParent, "BOTTOM", splitInfo.lx, splitInfo.cy)
				m.tray.rightCross:SetSize(splitInfo.crossSz, splitInfo.crossSz)
				m.tray.rightCross:ClearAllPoints()
				m.tray.rightCross:SetPoint("CENTER", UIParent, "BOTTOM", splitInfo.rx, splitInfo.cy)
				m.tray.leftPod:SetSize(splitInfo.podW, splitInfo.podH)
				m.tray.leftPod:ClearAllPoints()
				m.tray.leftPod:SetPoint("CENTER", UIParent, "BOTTOM", splitInfo.plx, splitInfo.cy)
				m.tray.rightPod:SetSize(splitInfo.podW, splitInfo.podH)
				m.tray.rightPod:ClearAllPoints()
				m.tray.rightPod:SetPoint("CENTER", UIParent, "BOTTOM", splitInfo.prx, splitInfo.cy)
				m.tray.leftCross:Show(); m.tray.rightCross:Show(); m.tray.leftPod:Show(); m.tray.rightPod:Show()
				if splitInfo.hasExtra then
					m.tray.extra:SetSize((splitInfo.extraR - splitInfo.extraL) + 14, (splitInfo.extraTop - splitInfo.extraBot) + 8)
					m.tray.extra:ClearAllPoints()
					m.tray.extra:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", splitInfo.extraL - 7, math.max(2, splitInfo.extraBot - 4))
					m.tray.extra:Show()
				else
					m.tray.extra:Hide()
				end
				m.core:SetPoint("CENTER", UIParent, "BOTTOM", stackX, splitInfo.cy)
				stackY = math.max(bt, splitInfo.topY) + 10
				dockOrbTop = stackY
				dockOrbOffset = math.max(barW / 2 + 20, math.floor(240 * sc))
			else
				m.tray:Hide()
				local coreY = bt + 12 + addOy
				m.core:SetPoint("BOTTOM", UIParent, "BOTTOM", stackX, coreY)
				stackY = coreY + math.floor(104 * sc + 0.5) + 8
				dockOrbTop = stackY
				dockOrbOffset = math.max(barW / 2 + 20, math.floor(240 * sc))
			end
			m.core.xp:LayoutTicks()
			if replace then stackY = PlacePartyAt(stackY) end
			m.tgt:SetScale(sc)
			m.tgt:ClearAllPoints()
			m.tgt:SetPoint("BOTTOM", UIParent, "BOTTOM", stackX, stackY)
			SetTargetWatch(m.tgt, wantTgt)
			if wantTgt then stackY = stackY + math.floor(38 * sc + 0.5) + 6 end
			m.root:Show()
		end

	elseif th == "pad_arpg" then
		local m = EnsureDualOrbs()
		local boss = EnsurePadBossTgt()
		local tinfo = THEMES[th]
		local isPadNative = splitInfo and splitInfo.cp
		local sz = math.floor((isPadNative and 110 or 98) * sc * osc + 0.5)
		StyleFullOrb(m.left, sz, tinfo.bezel, tinfo.inner, sw, tm)
		StyleFullOrb(m.right, sz, tinfo.bezel, tinfo.inner, sw, tm)
		if replace and splitInfo and not isPadNative then
			local trayH = math.max(82, splitInfo.podH + 22)
			local trayBot = math.max(4, splitInfo.podB - 12)
			m.tray:ClearAllPoints()
			m.tray:SetSize(splitInfo.podW + 24, trayH)
			m.tray:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", splitInfo.podL - 12, trayBot)
			m.tray.bg:SetColorTexture(0.055, 0.045, 0.045, 0.90)
			m.tray.topTrim:SetColorTexture(0.48, 0.36, 0.24, 0.90)
			m.tray.botTrim:SetColorTexture(0.40, 0.16, 0.12, 0.90)
			m.tray.xp:SetStatusBarColor(0.76, 0.58, 0.20)
			for _, fl in ipairs(m.tray.flasks) do fl:Hide() end
			m.tray.xp:LayoutTicks()
			m.tray:Show()
			m.left:ClearAllPoints(); m.left:SetPoint("BOTTOMRIGHT", m.tray, "BOTTOMLEFT", 6, -4)
			m.right:ClearAllPoints(); m.right:SetPoint("BOTTOMLEFT", m.tray, "BOTTOMRIGHT", -6, -4)
			local baseTop = math.max(trayBot + trayH, trayBot - 4 + sz)
			if splitInfo.hasExtra then
				local btF = EnsureBarTray()
				btF:ClearAllPoints()
				btF:SetSize((splitInfo.extraR - splitInfo.extraL) + 14, (splitInfo.extraTop - splitInfo.extraBot) + 8)
				btF:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", splitInfo.extraL - 7, math.max(2, splitInfo.extraBot - 4))
				btF:Show()
				baseTop = math.max(baseTop, splitInfo.extraTop + 4)
			end
			stackY = baseTop + 8
			dockOrbTop = baseTop
			dockOrbOffset = (splitInfo.podW + 24) / 2 + sz / 2 - 6
		else
			-- Cross-Hotbar nativo do Forever (x=±295, y=112..360):
			-- Orbes góticos nos bolsos limpos abaixo do LT e RT (y=26..136, x=±318, ZERO sobreposição)!
			m.tray:Hide()
			local orbOff = isPadNative and math.floor(262 + sz / 2) or (barW / 2 + sz / 2 + 12)
			local orbY = (isPadNative and 26 or 14) + oy
			m.left:ClearAllPoints(); m.left:SetPoint("BOTTOM", UIParent, "BOTTOM", stackX - orbOff, orbY)
			m.right:ClearAllPoints(); m.right:SetPoint("BOTTOM", UIParent, "BOTTOM", stackX + orbOff, orbY)
			stackY = isPadNative and (366 + oy) or math.max(bt + 10, orbY + sz + 6)
			dockOrbTop = orbY + sz + 14
			dockOrbOffset = orbOff
		end
		if replace then stackY = PlacePartyAt(stackY) end
		SetTargetWatch(m.tgt, false)
		boss.tgt:SetScale(sc)
		boss.tgt:ClearAllPoints()
		boss.tgt:SetPoint("TOP", UIParent, "TOP", ox, -46)
		SetTargetWatch(boss.tgt, wantTgt)
		boss.root:Show()
		m.root:Show()

	elseif th == "pad_horizon" then
		local m = EnsureSouls()
		local boss = EnsurePadBossTgt()
		local isPadNative = splitInfo and splitInfo.cp
		if replace and splitInfo and not isPadNative then
			local btF = EnsureBarTray()
			local boxL = splitInfo.hasExtra and math.min(splitInfo.podL, splitInfo.extraL) or splitInfo.podL
			local boxR = splitInfo.hasExtra and math.max(splitInfo.podR, splitInfo.extraR) or splitInfo.podR
			local boxT = splitInfo.hasExtra and splitInfo.extraTop or splitInfo.podT
			btF:ClearAllPoints()
			btF:SetSize((boxR - boxL) + 16, (boxT - splitInfo.podB) + 12)
			btF:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", boxL - 8, math.max(2, splitInfo.podB - 6))
			btF:Show()
			stackY = boxT + 10
			barW = boxR - boxL
		else
			stackY = isPadNative and (366 + oy) or (bt + 10)
		end
		m.box:SetScale(sc)
		m.box:ClearAllPoints()
		-- Fica ABAIXO da caixa de dicas de botões do controle no topo-esquerdo (y = -136 -> respiro limpo!)
		m.box:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 24 + ox, (isPadNative and -136 or -54) + oy)
		m.xpBar:LayoutTicks()
		if m.info then m.info:Show() end
		SetTargetWatch(m.tgt, false)
		boss.tgt:SetScale(sc)
		boss.tgt:ClearAllPoints()
		boss.tgt:SetPoint("TOP", UIParent, "TOP", ox, -46)
		SetTargetWatch(boss.tgt, wantTgt)
		boss.root:Show()
		if replace then stackY = PlacePartyAt(stackY) end
		m.root:Show()
	end

	-- Pilha adaptativa central (acima do Grupo / Deck):
	--   1. Barra de Alvo do modelo (Diablo)
	--   2. Barra de Totens / Postura / Pet
	--   3. Barra de Cast + Auto-ataque
	if replace then
		if th == "diablo" and ui.dual then
			ui.dual.tgt:ClearAllPoints()
			ui.dual.tgt:SetPoint("BOTTOM", UIParent, "BOTTOM", stackX, stackY)
			if wantTgt then stackY = stackY + 26 end
		end

		local isPadCP = splitInfo and splitInfo.cp
		if not isPadCP then
			local stH = PositionStanceAbove(stackX, stackY)
			-- o botão de sair do voo: à esquerda da linha de posturas / totens; sem ela,
			-- no lugar dela (acima do centro do Modelo). Quem põe é o NS.PlaceLeave
			OB.leaveDock = { x = stackX, y = stackY, stance = stH > 0 }
			if stH > 0 then stackY = stackY + stH + 10 end
		end

		-- Posicionamento da Barra de Cast (+ Auto-ataque):
		-- Em Ação RPG e Cinemático no controle nativo, aproveita o bolso vazio EMBAIXO do LT+RT (y=46),
		-- deixando os ícones de Procs/Buffs no arco superior 100% livres!
		local castY = stackY + 4
		if isPadCP then
			if th == "pad_arpg" or th == "pad_horizon" then
				castY = 46 + oy
			elseif th == "pad_ffxiv" then
				castY = math.max(castY, 396 + oy)
			end
		end
		-- a Barra de Destaque fica no meio, logo acima dos totens / posturas (abaixo do
		-- personagem), e a barra de lançamento sobe para cima dela. Vale com ou sem o Grupo:
		-- solta no lugar padrão da tela ela caía em cima das posturas (guerreiro)
		local centerBar
		if not isPadCP then
			centerBar = { x = stackX, y = castY, col = true }
			local hh = NS.Cooldowns and NS.Cooldowns.BarHeight and NS.Cooldowns.BarHeight() or 0
			if hh > 0 then castY = castY + hh + 8 end
		end
		castDock = { x = stackX, y = castY }
		if NS.PlaceCastAbove then pcall(NS.PlaceCastAbove, stackX, castY) end

		-- Posicionamento das 3 zonas (Retratos · Procs/Buffs à Esq · Dica/Drop à Dir):
		local anchorSide = (th == "souls" or th == "tactical" or th == "pad_horizon" or isPadCP)
		local pfBotY, pfOffX
		if anchorSide then
			-- Em modo Controle nativo (arco radial vai até ±295): retratos ficam ESTRITAMENTE FORA (±318)!
			pfBotY = isPadCP and (th == "pad_arpg" and 168 or 175) or math.max(bt + 14, (th == "pad_horizon" and stackY - 40 or 0))
			pfOffX = math.max(barW / 2 + 16, (pActive and pW or 0) / 2 + 12)
			if th == "tactical" then pfOffX = math.max(pfOffX, math.floor(492 * sc / 2) + 12) end
			if isPadCP then pfOffX = math.max(pfOffX, 318) end
		else
			-- Diablo, Esfera Dividida, Cruz MMO (sem barra nativa) e Ação RPG (sem barra nativa)
			pfOffX = math.max(dockOrbOffset, 286)
			pfBotY = dockOrbTop + 8
			if partyTopY and pW > (pfOffX * 2 - 220) then
				pfBotY = math.max(pfBotY, partyTopY + 8)
			end
		end
		-- Garante que o Chat já está na posição do tema antes de medir a folga dos retratos!
		if NS.Chat and NS.Chat.PlaceChat then pcall(NS.Chat.PlaceChat) end
		-- Se o retrato esquerdo invadir a área horizontal do chat aberto, sobe OS DOIS retratos juntos
		-- para logo acima das abas do chat (mantendo-os alinhados sem mexer na pilha do meio!)
		local cf = rawget(_G, "ChatFrame1")
		if cf and cf.GetRight and cf.GetTop then
			local uiS = (UIParent and UIParent:GetEffectiveScale()) or 1
			local cfS = (cf.GetEffectiveScale and cf:GetEffectiveScale()) or uiS
			local k = cfS / uiS
			local uw = (UIParent and UIParent:GetWidth()) or 1366
			local uh = (UIParent and UIParent:GetHeight()) or 768
			local cfRight = (cf:GetRight() or 0) * k
			local cfTop = (cf:GetTop() or 0) * k + 32
			local pfLeftEdge = uw / 2 + stackX - (anchorSide and (pfOffX + 226) or (pfOffX + 114))
			if cfRight > pfLeftEdge - 10 then
				pfBotY = math.max(pfBotY, math.min(cfTop + 8, math.floor(uh * 0.45)))
			end
		end
		DockUnitFrames(th, stackX, pfOffX, pfBotY, anchorSide)

		-- Zona Esquerda (acima do Retrato Esquerdo): Barra de Destaque (Procs, DoTs, Recargas, Buffs)
		-- Zona Direita  (canto inferior direito logo acima das bolsas): Dica do Mouse (BOTTOMRIGHT = nunca corta
		-- na borda nem encosta no dragão do Alvo!) e Caixa de Drop logo acima da linha dos retratos!
		local pfCenterX = anchorSide and (stackX - pfOffX - 110) or (stackX - pfOffX)
		local zoneTopY  = pfBotY + 96
		-- Barra de Destaque: no meio, acima dos totens / posturas (centerBar); no controle nativo,
		-- com o Grupo ligado, vai para cima do retrato esquerdo
		hbarDock = centerBar or (pActive and { x = pfCenterX, y = zoneTopY }) or nil
		-- Cruz MMO no controle nativo: a barra de lançamento fica logo acima das cruzes (y >= 396), na altura
		-- dos pés do boneco; a Barra de Destaque (Procs/DoTs) no meio da tela ficava em cima dela ou na frente
		-- do boneco -> vai para a Zona Esquerda (acima do seu retrato), como quando o Grupo está ligado
		if not hbarDock and isPadCP and th == "pad_ffxiv" then
			hbarDock = { x = pfCenterX, y = zoneTopY }
		end
		tipDock  = { x = -14, y = 90, pt = "BOTTOMRIGHT" }
		-- Rolagem de saque (Necessidade/Ganância): logo acima do quadro do Alvo, em todos os modelos
		do
			local tf = rawget(_G, "TargetFrame")
			local tw, tH = 232, 100
			if tf and tf.GetWidth then
				local uiS = (UIParent and UIParent:GetEffectiveScale()) or 1
				local k = ((tf.GetEffectiveScale and tf:GetEffectiveScale()) or uiS) / uiS
				local w, h = tf:GetWidth(), tf:GetHeight()
				if type(w) == "number" and w > 20 then tw = w * k end
				if type(h) == "number" and h > 20 then tH = h * k end
			end
			local tcx = anchorSide and (stackX + pfOffX + tw / 2) or (stackX + pfOffX)
			local uw = (UIParent and UIParent:GetWidth()) or 1366
			local half = 277 / 2 + 8
			tcx = math.max(-uw / 2 + half, math.min(uw / 2 - half, tcx))
			lootDock = { x = math.floor(tcx + 0.5), y = math.floor(pfBotY + tH + 6 + 0.5), pt = "BOTTOM" }
		end
		if NS.Cooldowns and NS.Cooldowns.LayoutBar then pcall(NS.Cooldowns.LayoutBar) end
		if NS.PlaceLoot then pcall(NS.PlaceLoot) end
	else
		if th == "diablo" and ui.dual then
			ui.dual.tgt:ClearAllPoints()
			ui.dual.tgt:SetPoint("BOTTOM", ui.dual.tray, "TOP", 0, 6)
		end
		if NS.Chat and NS.Chat.PlaceChat then pcall(NS.Chat.PlaceChat) end
	end
	SyncDJTracker(th)
	if NS.Medidor and NS.Medidor.RefreshPos then pcall(NS.Medidor.RefreshPos) end

	local cond = d.when == "combat" and "[combat] show; hide" or "show"
	if RegisterStateDriver then
		RegisterStateDriver(holder, "visibility", cond)
		RegisterStateDriver(trays, "visibility", cond)
	else
		holder:Show(); trays:Show()
	end
	UpdateHealth()
	UpdatePower()
	UpdateCombos()
	UpdateTarget()
	UpdateTargetCast()
	UpdateXPAndInfo()
	if NS.Grupo and NS.Grupo.RefreshStyle then pcall(NS.Grupo.RefreshStyle) end
end

function OB.Layout()
	if not NS.db or inLayout then return end
	if Locked() then pending = true; return end
	inLayout = true
	pending = false
	local switched = SyncInputMode()
	OB.leaveDock = nil
	local ok, err = pcall(RunLayout)
	barBusy = false
	inLayout = false
	if NS.PlaceLeave then pcall(NS.PlaceLeave) end
	if switched and NS.Refresh then pcall(NS.Refresh) end
	if not ok and err and geterrorhandler then
		pcall(geterrorhandler(), err)
	end
end

------------------------------------------------------------------------
-- Eventos (filtrados por unidade: 0 impacto em cidade cheia!)
------------------------------------------------------------------------
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
		"UPDATE_SHAPESHIFT_FORM", "UNIT_PET", "EDIT_MODE_LAYOUTS_UPDATED", "PLAYER_TARGET_CHANGED",
		"PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_MONEY", "BAG_UPDATE_DELAYED", "UPDATE_EXHAUSTION", "UPDATE_FACTION",
		"UPDATE_INVENTORY_DURABILITY", "LFG_COMPLETION_REWARD", "SCENARIO_COMPLETED",
		"SCENARIO_CRITERIA_UPDATE", "ENCOUNTER_END", "BOSS_KILL", "GAME_PAD_ACTIVE_CHANGED", "CVAR_UPDATE" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER",
		"UNIT_DISPLAYPOWER", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_PREDICTION" }) do
		if not (ev.RegisterUnitEvent and pcall(ev.RegisterUnitEvent, ev, e, "player")) then
			pcall(ev.RegisterEvent, ev, e)
		end
	end
	local tev = CreateFrame("Frame")
	for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE",
		"UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
		"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
		"UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
		"UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
		"UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_INTERRUPTIBLE",
		"UNIT_SPELLCAST_NOT_INTERRUPTIBLE" }) do
		if not (tev.RegisterUnitEvent and pcall(tev.RegisterUnitEvent, tev, e, "target")) then
			pcall(tev.RegisterEvent, tev, e)
		end
	end
	tev:SetScript("OnEvent", function(_, event, unit)
		if not (NS.db and holder and IsOn()) then return end
		if IsSecret(unit) or (unit and unit ~= "target") then return end
		if event and event:find("SPELLCAST") then
			UpdateTargetCast()
		else
			UpdateTarget()
		end
	end)

	ev:SetScript("OnEvent", function(_, event, unit, powerToken)
		if not NS.db then return end
		if event == "CVAR_UPDATE" then
			-- ligou/desligou o Controle nas opções do jogo -> troca para o layout daquele modo
			if type(unit) == "string" and not IsSecret(unit) then
				local n = unit:lower()
				if n:find("gamepad", 1, true) or n:find("interfacestyle", 1, true) then
					local function Re()
						if NS.PlacePerf then pcall(NS.PlacePerf) end
						OB.Layout()
					end
					if C_Timer and C_Timer.After then C_Timer.After(0, Re) else Re() end
				end
			end
			return
		end
		if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" or event == "EDIT_MODE_LAYOUTS_UPDATED" or event == "GAME_PAD_ACTIVE_CHANGED" then
			CheckDungeonState()
			if OB.HookEditMode then OB.HookEditMode() end
			if NS.PlacePerf then pcall(NS.PlacePerf) end
			if event ~= "ZONE_CHANGED_NEW_AREA" then OB.Layout() else UpdateCombatStatus(); EnsureCombatTicker() end
			if event == "PLAYER_ENTERING_WORLD" and C_Timer and C_Timer.After then
				C_Timer.After(0.6, function() if not Locked() then CheckDungeonState(); if NS.PlacePerf then pcall(NS.PlacePerf) end; OB.Layout() end end)
			end
			return
		end
		if event == "LFG_COMPLETION_REWARD" or event == "SCENARIO_COMPLETED" then
			if inDungeon and not dgDone then
				dgDone = true
				meterHoldUntil = (GetTime and GetTime() or 0) + 5
				UpdateCombatStatus()
				EnsureCombatTicker()
			end
			return
		end
		if event == "SCENARIO_CRITERIA_UPDATE" or event == "ENCOUNTER_END" or event == "BOSS_KILL" then
			CheckDungeonState()
			UpdateCombatStatus()
			EnsureCombatTicker()
			return
		end
		if event == "PLAYER_REGEN_DISABLED" then
			combatStart = GetTime and GetTime() or 0
			meterHoldUntil = 0
			UpdateCombatStatus()
			EnsureCombatTicker()
			return
		end
		if event == "PLAYER_REGEN_ENABLED" then
			combatStart = nil
			meterHoldUntil = (GetTime and GetTime() or 0) + 5
			if pending then OB.Layout() else UpdateCombatStatus(); EnsureCombatTicker() end
			return
		end
		if event == "UNIT_PET" then
			-- o bicho veio ou foi embora: a barra dele entra / sai da pilha do meio
			if unit == "player" and OB.QueueLayout then
				OB.QueueLayout()
				if C_Timer and C_Timer.After then C_Timer.After(0.3, OB.QueueLayout) end
			end
			return
		end
		if event == "UPDATE_SHAPESHIFT_FORM" then
			-- trocou de postura/forma: o jogo refaz a barra de posturas e às vezes a tira
			-- do lugar; põe de volta (em combate, quando a luta acabar)
			if OB.QueueLayout then OB.QueueLayout() end
			if C_Timer and C_Timer.After and OB.QueueLayout then C_Timer.After(0.2, OB.QueueLayout) end
		end
		if not (holder and IsOn()) then return end
		if event == "PLAYER_TARGET_CHANGED" then
			UpdateTarget()
			UpdateTargetCast()
			return
		end
		if event == "PLAYER_XP_UPDATE" or event == "PLAYER_LEVEL_UP" or event == "PLAYER_MONEY" or event == "UPDATE_EXHAUSTION"
			or event == "UPDATE_FACTION" or event == "BAG_UPDATE_DELAYED" or event == "UPDATE_INVENTORY_DURABILITY" then
			UpdateXPAndInfo()
			return
		end
		if IsSecret(unit) or (unit and unit ~= "player") then return end
		if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" or event == "UNIT_ABSORB_AMOUNT_CHANGED" or event == "UNIT_HEAL_PREDICTION" then
			UpdateHealth()
		elseif event == "UNIT_POWER_UPDATE" and not IsSecret(powerToken) and powerToken == "COMBO_POINTS" then
			UpdateCombos()
		else
			UpdatePower()
			UpdateCombos()
		end
	end)

	-- Reaplica o layout das barras caso o Blizzard tente reposicioná-las fora de combate
	-- Coalescido (máx 1x por frame) para evitar micro-stutters quando janelas abrem!
	local layoutQueued = false
	local function QueueLayout()
		-- em combate o jogo pode mexer nas barras (ex.: a de posturas ao trocar de postura)
		-- e o addon não pode arrumar: arruma assim que a luta acabar
		if Locked() and ReplaceOn() then pending = true return end
		if barBusy or inLayout or layoutQueued or Locked() or not ReplaceOn() then return end
		if C_Timer and C_Timer.After then
			layoutQueued = true
			-- trava de tempestade: se o jogo e a Engenhoca ficarem se corrigindo (mais de 8
			-- arranjos em 2 s), espera 1 s antes do próximo
			local now = GetTime()
			if now - (OB._stormT or 0) > 2 then OB._stormT, OB._stormN = now, 0 end
			OB._stormN = (OB._stormN or 0) + 1
			C_Timer.After(OB._stormN > 8 and 1 or 0, function()
				layoutQueued = false
				if not barBusy and not inLayout and not Locked() and ReplaceOn() then OB.Layout() end
			end)
		else
			OB.Layout()
		end
	end
	OB.QueueLayout = QueueLayout
	-- ligou/desligou a interface de Controle: o jogo mostra/esconde a barra 1 clássica
	local ab1 = rawget(_G, "ActionButton1")
	if ab1 and ab1.HookScript then
		local padQueued = false
		local function PadUIChanged()
			if padQueued or not NS.db then return end
			if not (C_Timer and C_Timer.After) then return end
			padQueued = true
			C_Timer.After(0.3, function()
				padQueued = false
				if NS.PlacePerf then pcall(NS.PlacePerf) end
				if not Locked() then OB.Layout() end
			end)
		end
		pcall(ab1.HookScript, ab1, "OnShow", PadUIChanged)
		pcall(ab1.HookScript, ab1, "OnHide", PadUIChanged)
	end
	if hooksecurefunc then
		if rawget(_G, "UIParent_ManageFramePositions") then
			hooksecurefunc("UIParent_ManageFramePositions", QueueLayout)
		end
		if rawget(_G, "MultiActionBar_Update") then
			hooksecurefunc("MultiActionBar_Update", QueueLayout)
		end
	end
	-- ao entrar e sair de combate o Modo de Edição do jogo devolve as barras de baixo
	-- (a do bicho, a de posturas) ao canto dele; isso roda um instante antes de o combate
	-- travar as barras, então elas voltam para a pilha do meio na hora, ali mesmo
	local function Redock()
		if Locked() or not ReplaceOn() or not OB.stanceSpots then return end
		for f, p in pairs(OB.stanceSpots) do
			if f.IsVisible and f:IsVisible() then PlaceAtUI(f, "BOTTOM", "BOTTOM", p[1], p[2], nil) end
		end
	end
	-- (o Modo de Edição pode carregar depois: tenta de novo ao entrar no mundo)
	function OB.HookEditMode()
		local emm = rawget(_G, "EditModeManagerFrame")
		if OB.emHooked or not (hooksecurefunc and emm and emm.UpdateBottomActionBarPositions) then return end
		OB.emHooked = pcall(hooksecurefunc, emm, "UpdateBottomActionBarPositions", Redock)
	end
	OB.HookEditMode()
	-- botão do bicho / de postura que aparece ou some (aprendeu, trocou de bicho): a fileira
	-- se refaz (em combate, quando a luta acabar)
	for _, pre in ipairs({ "PetActionButton", "StanceButton" }) do
		for i = 1, 12 do
			local b = rawget(_G, pre .. i)
			if not (b and b.HookScript) then break end
			pcall(b.HookScript, b, "OnShow", QueueLayout)
			pcall(b.HookScript, b, "OnHide", QueueLayout)
		end
	end
	-- a barra do bicho aparece / some sozinha (chamar, dispensar, morrer): o jogo a põe
	-- no canto dele, e a pilha do meio tem de abrir / fechar o espaço dela
	for _, n in ipairs({ "PetActionBar", "PetActionBarFrame" }) do
		local f = rawget(_G, n)
		if f and f.HookScript then
			pcall(f.HookScript, f, "OnShow", QueueLayout)
			pcall(f.HookScript, f, "OnHide", QueueLayout)
			-- (e o Modo de Edição do jogo a devolve ao canto quando refaz o arranjo dele)
			if f.ApplySystemAnchor and hooksecurefunc then pcall(hooksecurefunc, f, "ApplySystemAnchor", QueueLayout) end
		end
	end
end

-- Peça no "Mover peças na tela"
if NS.Movers then
	-- quadro principal do modelo (a moldura da edição fica em cima dele, não no meio da tela)
	local function MainFrame()
		local th, c = ThemeKey(), nil
		if th == "diablo" or th == "pad_arpg" then c = ui.dual and { ui.dual.tray, ui.dual.left }
		elseif th == "split" then c = ui.split and { ui.split.center }
		elseif th == "souls" or th == "pad_horizon" then c = ui.souls and { ui.souls.box }
		elseif th == "tactical" then c = ui.tactical and { ui.tactical.deck }
		elseif th == "pad_ffxiv" then c = { ui.tactical and ui.tactical.deck, ui.padCross and ui.padCross.core } end
		if not c then return nil end
		for i = 1, 2 do
			local f = c[i]
			if f and f.IsVisible and f:IsVisible() and f.GetCenter and f:GetCenter() then return f end
		end
		return nil
	end
	local orbNeutral = nil
	NS.Movers.Register({
		key = "orbs", name = L.MV_ORBS, order = 56,
		active = function() return NS.db and IsOn() or false end,
		frame = MainFrame,
		size = function()
			if MainFrame() then return nil end
			local th = ThemeKey()
			if th == "souls" or th == "pad_horizon" then return 330, 82 end
			if th == "split" then return 460, 110 end
			if th == "tactical" then return 492, 62 end
			if th == "pad_ffxiv" then return 448, 108 end
			if th == "pad_arpg" then return 430, 102 end
			return 640, 114
		end,
		get = function()
			local ox, oy = tonumber(D().x) or 0, tonumber(D().y) or 0
			local f = MainFrame()
			local x, y
			if f and NS.Movers.Center then x, y = NS.Movers.Center(f) end
			if x and y then
				orbNeutral = { x - ox, y - oy }
				return x, y
			end
			orbNeutral = nil
			return ox, oy
		end,
		set = function(x, y)
			local nx, ny = 0, 0
			if orbNeutral then nx, ny = orbNeutral[1], orbNeutral[2] end
			local uw = (UIParent and UIParent:GetWidth()) or 1366
			local uh = (UIParent and UIParent:GetHeight()) or 768
			D().x = math.floor(math.max(-uw / 2, math.min(uw / 2, x - nx)) + 0.5)
			D().y = math.floor(math.max(-uh / 2, math.min(uh / 2, y - ny)) + 0.5)
			OB.Layout()
		end,
		reset = function()
			D().x, D().y = 0, 0
			OB.Layout()
		end,
	})
end

------------------------------------------------------------------------
-- Prévia ao vivo: desenha uma miniatura REAL do modelo escolhido!
------------------------------------------------------------------------
local function LayoutPreview(card)
	local p = UI.Preview(card)

	-- 1) Prévia Dual (Diablo / Path of Exile)
	local pDual = CreateFrame("Frame", nil, p)
	pDual:SetAllPoints()
	local trayM = CreateFrame("Frame", nil, pDual)
	trayM:SetSize(74, 24)
	trayM:SetPoint("CENTER", 0, -2)
	UI.Box(trayM, { 0.45, 0.36, 0.20, 0.9 }, { 0.06, 0.05, 0.04, 0.95 })
	for i = 1, 4 do
		local sl = trayM:CreateTexture(nil, "ARTWORK")
		sl:SetSize(13, 13); sl:SetPoint("LEFT", 6 + (i - 1) * 16, 2)
		sl:SetColorTexture(0.22, 0.20, 0.16, 0.95)
	end
	local xpM = trayM:CreateTexture(nil, "OVERLAY")
	xpM:SetHeight(3); xpM:SetPoint("BOTTOMLEFT", 3, 2); xpM:SetWidth(46)
	xpM:SetColorTexture(0.84, 0.64, 0.18, 1)
	local dL = CreateFrame("Frame", nil, pDual)
	dL:SetPoint("RIGHT", trayM, "LEFT", 8, 4)
	BuildFullOrb(dL, { esArc = true })
	dL.bar:SetMinMaxValues(0, 100); dL.bar:SetValue(76)
	local dR = CreateFrame("Frame", nil, pDual)
	dR:SetPoint("LEFT", trayM, "RIGHT", -8, 4)
	BuildFullOrb(dR, { combo = true })
	dR.bar:SetMinMaxValues(0, 100); dR.bar:SetValue(84)

	-- 2) Prévia Esfera Dividida (1 esfera central + 2 asas)
	local pSplit = CreateFrame("Frame", nil, p)
	pSplit:SetAllPoints()
	local sC = CreateFrame("Frame", nil, pSplit)
	sC:SetPoint("CENTER", 0, 6)
	BuildSplitOrb(sC)
	sC.hpCh.bar:SetMinMaxValues(0, 100); sC.hpCh.bar:SetValue(78)
	sC.powCh.bar:SetMinMaxValues(0, 100); sC.powCh.bar:SetValue(82)
	local sWL = CreateFrame("Frame", nil, pSplit)
	sWL:SetSize(64, 30); sWL:SetPoint("RIGHT", sC, "LEFT", 8, -2)
	UI.Box(sWL, { 0.52, 0.42, 0.22, 0.95 }, { 0.05, 0.045, 0.04, 0.95 })
	for i = 1, 3 do
		local b = sWL:CreateTexture(nil, "ARTWORK")
		b:SetSize(12, 12); b:SetPoint("BOTTOMLEFT", 6 + (i - 1) * 15, 5)
		b:SetColorTexture(0.26, 0.22, 0.18, 1)
	end
	local sWR = CreateFrame("Frame", nil, pSplit)
	sWR:SetSize(64, 30); sWR:SetPoint("LEFT", sC, "RIGHT", -8, -2)
	UI.Box(sWR, { 0.52, 0.42, 0.22, 0.95 }, { 0.05, 0.045, 0.04, 0.95 })
	local sTgt = sWR:CreateTexture(nil, "ARTWORK")
	sTgt:SetSize(44, 7); sTgt:SetPoint("TOPLEFT", 10, -6)
	sTgt:SetColorTexture(0.84, 0.18, 0.16, 1)
	local sInfo = sWR:CreateFontString(nil, "OVERLAY")
	sInfo:SetFont(FONT, 8, "OUTLINE"); sInfo:SetTextColor(1, 0.85, 0.35)
	sInfo:SetPoint("BOTTOMLEFT", 10, 5); sInfo:SetText("142g · 28")

	-- 3) Prévia Elden / Souls (medalhão + 3 barras finas + rastro dourado)
	local pSouls = CreateFrame("Frame", nil, p)
	pSouls:SetAllPoints()
	local sm = pSouls:CreateTexture(nil, "ARTWORK")
	sm:SetSize(44, 44); sm:SetPoint("LEFT", 10, 12)
	sm:SetTexture(MEDIA .. "souls_crest")
	local shBg = pSouls:CreateTexture(nil, "BACKGROUND")
	shBg:SetSize(128, 10); shBg:SetPoint("TOPLEFT", sm, "TOPRIGHT", -4, -8)
	shBg:SetColorTexture(0.08, 0.05, 0.05, 1)
	local shTr = pSouls:CreateTexture(nil, "ARTWORK")
	shTr:SetSize(102, 8); shTr:SetPoint("LEFT", shBg, "LEFT", 1, 0)
	shTr:SetColorTexture(0.92, 0.72, 0.22, 0.95)
	local shHp = pSouls:CreateTexture(nil, "OVERLAY")
	shHp:SetSize(82, 8); shHp:SetPoint("LEFT", shBg, "LEFT", 1, 0)
	shHp:SetColorTexture(0.82, 0.10, 0.12, 1)
	local spPw = pSouls:CreateTexture(nil, "ARTWORK")
	spPw:SetSize(108, 7); spPw:SetPoint("TOPLEFT", shBg, "BOTTOMLEFT", 0, -4)
	spPw:SetColorTexture(0.14, 0.48, 0.95, 1)
	local spSt = pSouls:CreateTexture(nil, "ARTWORK")
	spSt:SetSize(88, 5); spSt:SetPoint("TOPLEFT", spPw, "BOTTOMLEFT", 0, -4)
	spSt:SetColorTexture(0.26, 0.70, 0.36, 1)

	-- 4) Prévia Tático MMO
	local pTac = CreateFrame("Frame", nil, p)
	pTac:SetAllPoints()
	local td = CreateFrame("Frame", nil, pTac)
	td:SetSize(176, 36); td:SetPoint("CENTER", 0, 6)
	UI.Box(td, { 0.56, 0.46, 0.24, 0.95 }, { 0.05, 0.05, 0.06, 0.95 })
	local tHp = td:CreateTexture(nil, "ARTWORK")
	tHp:SetSize(58, 11); tHp:SetPoint("TOPLEFT", 6, -6); tHp:SetColorTexture(0.20, 0.78, 0.30, 1)
	local tPw = td:CreateTexture(nil, "ARTWORK")
	tPw:SetSize(58, 6); tPw:SetPoint("TOPLEFT", 6, -20); tPw:SetColorTexture(0.16, 0.48, 0.95, 1)
	local tTg = td:CreateTexture(nil, "ARTWORK")
	tTg:SetSize(58, 11); tTg:SetPoint("TOPRIGHT", -6, -6); tTg:SetColorTexture(0.84, 0.18, 0.16, 1)
	local tLv = td:CreateFontString(nil, "OVERLAY")
	tLv:SetFont(FONT, 9, "OUTLINE"); tLv:SetTextColor(0.95, 0.84, 0.45)
	tLv:SetPoint("CENTER", 0, 2); tLv:SetText("Lv 52")
	local tXp = td:CreateTexture(nil, "OVERLAY")
	tXp:SetHeight(3); tXp:SetPoint("BOTTOMLEFT", 4, 3); tXp:SetWidth(120); tXp:SetColorTexture(0.80, 0.62, 0.20, 1)

	-- 5) Prévia Controle: Cruz MMO (2 cruzes diamante + núcleo central)
	local pPadX = CreateFrame("Frame", nil, p)
	pPadX:SetAllPoints()
	local pcCore = CreateFrame("Frame", nil, pPadX)
	pcCore:SetSize(56, 36); pcCore:SetPoint("CENTER", 0, 4)
	UI.Box(pcCore, { 0.42, 0.52, 0.68, 0.95 }, { 0.04, 0.05, 0.07, 0.95 })
	local pcHp = pcCore:CreateTexture(nil, "ARTWORK")
	pcHp:SetSize(44, 7); pcHp:SetPoint("TOP", 0, -6); pcHp:SetColorTexture(0.84, 0.14, 0.14, 1)
	local pcPw = pcCore:CreateTexture(nil, "ARTWORK")
	pcPw:SetSize(44, 5); pcPw:SetPoint("TOP", 0, -16); pcPw:SetColorTexture(0.16, 0.48, 0.95, 1)
	local pcXp = pcCore:CreateTexture(nil, "OVERLAY")
	pcXp:SetSize(34, 3); pcXp:SetPoint("BOTTOMLEFT", 4, 4); pcXp:SetColorTexture(0.80, 0.62, 0.20, 1)
	local function MiniCross(ox)
		local offs = { { 0, 11 }, { 11, 0 }, { 0, -11 }, { -11, 0 } }
		for _, o in ipairs(offs) do
			local sq = pPadX:CreateTexture(nil, "ARTWORK")
			sq:SetSize(9, 9); sq:SetPoint("CENTER", pcCore, "CENTER", ox + o[1], o[2])
			sq:SetColorTexture(0.28, 0.34, 0.44, 0.95)
		end
	end
	MiniCross(-52); MiniCross(52)

	-- Mini barra de Chefe/Alvo no topo (para Ação RPG e Cinemático)
	local pTopBoss = p:CreateTexture(nil, "OVERLAY")
	pTopBoss:SetSize(84, 6); pTopBoss:SetPoint("TOP", 0, -18); pTopBoss:SetColorTexture(0.84, 0.16, 0.14, 0.95)
	pTopBoss:Hide()

	local offLbl = UI.Label(p, L.ORB_PV_OFF, "GameFontHighlightSmall", C.muted)
	offLbl:SetPoint("CENTER", 0, 8); offLbl:SetWidth(NS.PREV_W - 22); offLbl:SetJustifyH("CENTER")

	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 8); info:SetWidth(NS.PREV_W - 14); info:SetJustifyH("CENTER")

	UI.track[#UI.track + 1] = {
		Update = function()
			local d = D()
			local th = ThemeKey()
			local sw = d.swirl ~= false
			local tm = d.textMode or "both"
			local hr, hg, hb = HealthColor()
			local pr, pg, pb = PowerColor()
			pDual:SetShown(th == "diablo" or th == "pad_arpg")
			pSplit:SetShown(th == "split")
			pSouls:SetShown(th == "souls" or th == "pad_horizon")
			pTac:SetShown(th == "tactical")
			pPadX:SetShown(th == "pad_ffxiv")
			pTopBoss:SetShown(th == "pad_arpg" or th == "pad_horizon")
			offLbl:SetShown(th == "off")
			if th == "off" then info:SetText(L.ORB_TH_OFF_D); return end
			if th == "diablo" or th == "pad_arpg" then
				local ti = THEMES[th]
				StyleFullOrb(dL, 62, ti.bezel, ti.inner, sw, tm)
				StyleFullOrb(dR, 62, ti.bezel, ti.inner, sw, tm)
				TintChamber(dL.ch, hr, hg, hb)
				TintChamber(dR.ch, pr, pg, pb)
				dL.valText:SetText("3.4k"); dL.pctText:SetText("76%")
				dR.valText:SetText("2.8k"); dR.pctText:SetText("84%")
				dL.es:SetShown(false)
				PaintCombos(dR.comboF, dR.combos, 3, d.combo ~= false and 5 or 0)
			elseif th == "split" then
				StyleSplitOrb(sC, 68, sw, tm)
				TintChamber(sC.hpCh, hr, hg, hb)
				TintChamber(sC.powCh, pr, pg, pb)
				sC.hpVal:SetText("3.4k"); sC.hpPct:SetText("78%")
				sC.powVal:SetText("2.8k"); sC.powPct:SetText("82%")
				PaintCombos(sC.comboF, sC.combos, 3, d.combo ~= false and 5 or 0)
			elseif th == "souls" or th == "pad_horizon" then
				shHp:SetColorTexture(hr, hg, hb, 1)
				spPw:SetColorTexture(pr, pg, pb, 1)
			elseif th == "tactical" then
				tHp:SetColorTexture(hr, hg, hb, 1)
				tPw:SetColorTexture(pr, pg, pb, 1)
			elseif th == "pad_ffxiv" then
				pcHp:SetColorTexture(hr, hg, hb, 1)
				pcPw:SetColorTexture(pr, pg, pb, 1)
			end
			info:SetText(L[THEMES[th].desc] or "")
		end,
	}
end

------------------------------------------------------------------------
-- Aba "Modelos" (dentro de Quadros)
------------------------------------------------------------------------
NS.AddPage({
	key = "orbs", order = 10.1, title = L.ORB_TAB, sub = L.ORB_SUB, group = "frames", short = L.ORB_SHORT,
	icon = "Interface\\Icons\\INV_Misc_Orb_05", desc = L.ORB_DESC,
	build = function(body, f)
		local function Changed()
			if Locked() then NS.Print(L.ORB_NOCOMBAT) end
			local d = D()
			if type(d.modeTheme) ~= "table" then d.modeTheme = {} end
			local th = ThemeKey()
			if ValidFor(InputMode(), th) then d.modeTheme[InputMode()] = th end
			OB.Layout()
			NS.Refresh()
		end
		NS.HeaderSwitch(f, IsOn, function(v)
			local d = D()
			if v then
				if InputMode() == "pad" then
					d.theme = (THEMES[d.lastPadTheme] and THEMES[d.lastPadTheme].pad) and d.lastPadTheme or "pad_ffxiv"
				else
					d.theme = (THEMES[d.lastTheme] and not THEMES[d.lastTheme].pad) and d.lastTheme or "diablo"
				end
			else
				local cur = ThemeKey()
				if THEMES[cur] then
					if THEMES[cur].pad then d.lastPadTheme = cur else d.lastTheme = cur end
				end
				d.theme = "off"
			end
			Changed()
		end)

		-- Cartão 1: Modo (Teclado / Controle) + Escolha do Modelo + Prévia ao vivo
		local card = NS.CardAt(body, L.SEC_ORB_THEME, 0, 172)
		local function PickTheme(v)
			local d = D()
			if not ValidFor(InputMode(), v) then return end -- layout do outro modo: não serve agora
			if THEMES[v] then
				if THEMES[v].pad then d.lastPadTheme = v else d.lastTheme = v end
			end
			d.theme = v
			Changed()
		end
		-- Modo não é escolhido aqui: segue a opção Controle do jogo (troca o layout sozinho)
		UI.Label(card, L.ORB_INPUT, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -44)
		local modeTxt = UI.Label(card, "", "GameFontHighlightSmall", C.gold)
		modeTxt:SetPoint("TOPLEFT", 76, -44)
		local modeHint = UI.Label(card, L.ORB_IN_AUTO, "GameFontDisableSmall", C.muted)
		modeHint:SetPoint("LEFT", modeTxt, "RIGHT", 8, 0)

		UI.Label(card, L.ORB_MODEL, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -78)
		local kbRow1 = UI.Chips(card, 76, -70, 104, {
			{ "off", L.ORB_TH_OFF }, { "diablo", L.ORB_TH_DIABLO }, { "split", L.ORB_TH_SPLIT },
		}, ThemeKey, PickTheme)
		local kbRow2 = UI.Chips(card, 76, -102, 104, {
			{ "souls", L.ORB_TH_SOULS }, { "tactical", L.ORB_TH_TACTICAL },
		}, ThemeKey, PickTheme)
		local padRow1 = UI.Chips(card, 76, -70, 104, {
			{ "off", L.ORB_TH_OFF }, { "pad_ffxiv", L.ORB_TH_PAD_FFXIV }, { "pad_arpg", L.ORB_TH_PAD_ARPG },
		}, ThemeKey, PickTheme)
		local padRow2 = UI.Chips(card, 76, -102, 104, {
			{ "pad_horizon", L.ORB_TH_PAD_HORIZON },
		}, ThemeKey, PickTheme)
		UI.track[#UI.track + 1] = {
			Update = function()
				local isPad = InputMode() == "pad"
				modeTxt:SetText(isPad and L.ORB_IN_PAD or L.ORB_IN_KB)
				for _, ch in ipairs(kbRow1) do ch:SetShown(not isPad) end
				for _, ch in ipairs(kbRow2) do ch:SetShown(not isPad) end
				for _, ch in ipairs(padRow1) do ch:SetShown(isPad) end
				for _, ch in ipairs(padRow2) do ch:SetShown(isPad) end
			end,
		}
		-- o jeito do Modelo escolhido (só nos que têm): fica junto da escolha do Modelo
		local lyLbl = UI.Label(card, L.ORB_WINGS, "GameFontHighlightSmall", C.muted)
		lyLbl:SetPoint("TOPLEFT", 14, -142)
		local spChips = UI.Chips(card, 76, -134, 150, {
			{ "topleft", L.ORB_SOULS_TL }, { "bottom", L.ORB_SOULS_BOT },
		}, function() return D().soulsPos or "topleft" end, function(v) D().soulsPos = v; Changed() end)
		-- Esfera dividida: o que vai na asa direita
		local swChips = UI.Chips(card, 76, -134, 108, {
			{ "info", L.ORB_WINGS_INFO }, { "below", L.ORB_WINGS_NONE }, { "bars", L.ORB_WINGS_BARS },
		}, function() local v = D().splitWings or "info" if v == "none" then v = "below" end return v end, function(v) D().splitWings = v; Changed() end)
		local swTips = { L.ORB_WINGS_INFO_D, L.ORB_WINGS_NONE_D, L.ORB_WINGS_BARS_D }
		for i, b in ipairs(swChips) do
			b:HookScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(self.text:GetText(), 1, 0.82, 0.2)
				GameTooltip:AddLine(swTips[i], 0.8, 0.8, 0.8, true)
				if D().replaceBar == false then GameTooltip:AddLine(L.ORB_WINGS_NEEDREP, 1, 0.5, 0.3, true) end
				GameTooltip:Show()
			end)
			b:HookScript("OnLeave", function() GameTooltip:Hide() end)
		end
		UI.track[#UI.track + 1] = {
			Update = function()
				local isS = ThemeKey() == "souls" and InputMode() ~= "pad"
				local isSp = ThemeKey() == "split" and InputMode() ~= "pad"
				lyLbl:SetShown(isS or isSp)
				for _, ch in ipairs(spChips) do ch:SetShown(isS) end
				local a = (D().replaceBar == false) and 0.42 or 1
				for _, ch in ipairs(swChips) do ch:SetShown(isSp); ch:SetAlpha(a) end
			end,
		}
		LayoutPreview(card)

		-- Cartão 2: Comportamento e detalhes
		-- (os antigos "Retrato" / "Retrato alvo" saíram: não faziam mais nada; os seus
		-- quadros e os do alvo ficam em Seus quadros)
		local beh = NS.CardAt(body, L.SEC_ORB_BEH, -182, 300)
		local function ChipRow(parent, y, label, w, options, key)
			UI.Label(parent, label, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, y - 8)
			UI.Chips(parent, 118, y, w, options,
				function() return D()[key] end,
				function(v) D()[key] = v; Changed() end)
		end
		ChipRow(beh, -36, L.PB_WHEN, 128, {
			{ "always", L.PB_WHEN_ALWAYS }, { "combat", L.PB_WHEN_COMBAT },
		}, "when")
		ChipRow(beh, -68, L.ORB_TEXT, 92, {
			{ "both", L.PARTY_HP_BOTH }, { "pct", L.PARTY_HP_PCT }, { "num", L.PARTY_HP_NUM }, { "off", L.PB_POW_OFF },
		}, "textMode")

		UI.Check(beh, L.ORB_REPLACE,
			function() return D().replaceBar ~= false end,
			function(v) D().replaceBar = v; Changed() end,
			L.ORB_REPLACE_D):SetPoint("TOPLEFT", 14, -102)
		-- (depende da de cima: só vale com a barra do jogo; fica logo embaixo, recuada)
		local cbCaps = UI.Check(beh, L.ORB_HIDECAPS,
			function() return D().hideEndCaps ~= false end,
			function(v) D().hideEndCaps = v; Changed() end,
			L.ORB_HIDECAPS_D)
		cbCaps:SetPoint("TOPLEFT", 36, -140)

		UI.Check(beh, L.ORB_TARGET,
			function() return D().showTarget ~= false end,
			function(v) D().showTarget = v; Changed() end,
			L.ORB_TARGET_D):SetPoint("TOPLEFT", 14, -178)

		local cbSwirl = UI.Check(beh, L.ORB_SWIRL,
			function() return D().swirl ~= false end,
			function(v) D().swirl = v; Changed() end,
			L.ORB_SWIRL_D)
		cbSwirl:SetPoint("TOPLEFT", 14, -216)

		UI.Check(beh, L.ORB_COMBO,
			function() return D().combo ~= false end,
			function(v) D().combo = v; Changed() end,
			L.ORB_COMBO_D):SetPoint("TOPLEFT", 14, -254)

		-- Cartão 3: Escala e ajuste fino de posição
		local pos = NS.CardAt(body, L.SEC_PB_SIZE, -492, 158)

		local sScale = UI.Slider(pos, L.ORB_SCALE, 70, 140, 2,
			function() return tonumber(D().scale) or 100 end,
			function(v) D().scale = v; Changed() end,
			function(v) return v .. "%" end)
		sScale:SetPoint("TOPLEFT", 14, -36)
		sScale:SetPoint("RIGHT", pos, "CENTER", -12, 0)

		local sOrb = UI.Slider(pos, L.ORB_SPHERE_SCALE, 70, 160, 2,
			function() return tonumber(D().orbScale) or 100 end,
			function(v) D().orbScale = v; Changed() end,
			function(v) return v .. "%" end)
		sOrb:SetPoint("TOPLEFT", pos, "TOP", 12, -36)
		sOrb:SetPoint("RIGHT", pos, "RIGHT", -14, 0)
		UI.track[#UI.track + 1] = {
			Update = function()
				local th = ThemeKey()
				local on = th ~= "off"
				local hasOrb = th == "diablo" or th == "split" or th == "pad_arpg"
				beh:SetAlpha(on and 1 or 0.45)
				pos:SetAlpha(on and 1 or 0.45)
				sOrb:SetShown(hasOrb)
				cbSwirl:SetAlpha(hasOrb and 1 or 0.42)
				cbCaps:SetAlpha((D().replaceBar == false) and 1 or 0.42)
			end,
		}

		local sX = UI.Slider(pos, L.PARTY_X, -400, 400, 2,
			function() return math.floor((tonumber(D().x) or 0) + 0.5) end,
			function(v) D().x = v; Changed() end,
			function(v) return v .. " px" end)
		sX:SetPoint("TOPLEFT", 14, -82)
		sX:SetPoint("RIGHT", pos, "CENTER", -12, 0)

		local sY = UI.Slider(pos, L.PARTY_Y, -160, 400, 2,
			function() return math.floor((tonumber(D().y) or 0) + 0.5) end,
			function(v) D().y = v; Changed() end,
			function(v) return v .. " px" end)
		sY:SetPoint("TOPLEFT", pos, "TOP", 12, -82)
		sY:SetPoint("RIGHT", pos, "RIGHT", -14, 0)

		local reset = UI.Button(pos, 180, 24, L.PB_RESET)
		reset:SetPoint("TOPLEFT", 14, -124)
		reset:SetScript("OnClick", function()
			local d = D()
			local th = ThemeKey()
			d.scale, d.orbScale, d.x, d.y, d.soulsPos = 100, 100, 0, 0, "topleft"
			if type(d.djPos) == "table" then d.djPos[th] = nil end
			if NS.db and NS.db.meter and type(NS.db.meter.themePos) == "table" then
				NS.db.meter.themePos[th] = nil
				if NS.Medidor and NS.Medidor.RefreshPos then pcall(NS.Medidor.RefreshPos) end
			end
			if NS.Chat and NS.Chat.ResetThemePos then pcall(NS.Chat.ResetThemePos, th) end
			Changed()
		end)
	end,
})

local prevLogin = NS.OnLogin
NS.OnLogin = function()
	if prevLogin then prevLogin() end
	if C_Timer and C_Timer.After then
		C_Timer.After(0, function() if not Locked() then OB.Layout() end end)
	else
		OB.Layout()
	end
end
