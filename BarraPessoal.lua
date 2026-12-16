-- Engenhoca - Sua barra (vida + recurso só do seu personagem)
-- Uma barra limpa de vida e recurso (mana, fúria ou energia) perto do centro
-- da tela, no mesmo padrão visual da aba Grupo (Blizzard / Lisa / Estilizada),
-- com opção de esconder o retrato padrão do jogo em combate (ou sempre).
-- Valores secretos: vão direto para StatusBar / SetFormattedText / AbbreviateNumbers.
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local PB = {}
NS.PersonalBar = PB

NS.DEFAULTS.pbar = {
	enabled = false,
	when = "always",       -- "always" | "combat"
	portrait = "keep",     -- "keep" | "combat" | "hide"
	style = "blizz",       -- "blizz" | "flat" | "toon"
	color = "class",       -- "class" | "green" | "custom"
	custom = { r = 0.18, g = 0.78, b = 0.28 },
	hpMode = "both",       -- "pct" | "num" | "both"
	powMode = "num",       -- "num" | "pct" | "both" | "off"
	width = 210,
	hpH = 26,
	powH = 14,             -- 8 (Fina), 14 (Média), 20 (Grossa)
	x = 0,
	y = -135,
}

local BAR_TEX = "Interface\\TargetingFrame\\UI-StatusBar"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local GREEN = { 0.15, 0.80, 0.25 }
local FALLBACK_POW = {
	[0] = { 0.18, 0.48, 0.98 }, -- Mana
	[1] = { 0.90, 0.20, 0.20 }, -- Fúria
	[2] = { 1.00, 0.50, 0.25 }, -- Foco
	[3] = { 1.00, 0.88, 0.20 }, -- Energia
}

local function D() return NS.db.pbar end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
local function Locked() return InCombatLockdown and InCombatLockdown() or false end

local function StyleKey()
	local st = NS.db and D().style
	if st == "flat" or st == "toon" then return st end
	return "blizz"
end
local function BarTex()
	local st = StyleKey()
	if st == "flat" or st == "toon" then return NS.FLAT end
	return BAR_TEX
end
local function PowH()
	local h = tonumber(NS.db and D().powH) or 14
	if h <= 10 then return 8 end
	if h >= 17 then return 20 end
	return 14
end
local function Size()
	local w = math.max(110, math.min(380, tonumber(D().width) or 210))
	local hh = math.max(16, math.min(54, tonumber(D().hpH) or 26))
	local ph = PowH()
	return w, hh, ph, hh + ph + 3
end

local function Short(n)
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

local function HealthColor()
	local d = D()
	if d.color == "green" then return GREEN[1], GREEN[2], GREEN[3] end
	if d.color == "custom" and type(d.custom) == "table" then
		return tonumber(d.custom.r) or 0.18, tonumber(d.custom.g) or 0.78, tonumber(d.custom.b) or 0.28
	end
	local ok, _, cls = pcall(UnitClass, "player")
	local cc = ok and cls and not IsSecret(cls) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
	if cc then return cc.r, cc.g, cc.b end
	return GREEN[1], GREEN[2], GREEN[3]
end

local function PowerColor()
	local ok, pt, ptok = pcall(UnitPowerType, "player")
	if ok and not IsSecret(pt) then
		local pc = PowerBarColor and ((ptok and PowerBarColor[ptok]) or PowerBarColor[pt])
		if type(pc) == "table" and pc.r then return pc.r, pc.g, pc.b end
		local fb = FALLBACK_POW[pt]
		if fb then return fb[1], fb[2], fb[3] end
	end
	return 0.18, 0.48, 0.98
end

------------------------------------------------------------------------
-- Retrato padrão do jogador (Manter / Sumir em luta / Sempre esconder)
------------------------------------------------------------------------
local hider, combatBox
local function PortraitBox()
	if combatBox then return combatBox end
	combatBox = CreateFrame("Frame", "EngenhocaPlayerPortraitBox", UIParent, "SecureHandlerStateTemplate")
	combatBox:SetAllPoints(UIParent)
	if RegisterStateDriver then RegisterStateDriver(combatBox, "visibility", "[combat] hide; show") end
	return combatBox
end

local function SetFramePortraitMode(uf, mode)
	if not uf or Locked() then return end
	local want
	if mode == "hide" then
		if not hider then
			hider = CreateFrame("Frame")
			hider:Hide()
		end
		want = hider
	elseif mode == "combat" then
		want = PortraitBox()
	end
	local cur = uf:GetParent()
	if want then
		if cur == want then return end
		if cur ~= hider and cur ~= combatBox then uf.engPBarParent = cur end
		pcall(uf.SetParent, uf, want)
	elseif (cur == hider or (combatBox and cur == combatBox)) and uf.engPBarParent then
		pcall(uf.SetParent, uf, uf.engPBarParent)
		uf.engPBarParent = nil
	end
end

local function ApplyPortrait()
	if Locked() then return end
	local d = D()
	local m1 = (d.enabled and d.portrait) or "keep"
	local m2 = (NS.Orbs and NS.Orbs.PortraitMode and NS.Orbs.PortraitMode()) or "keep"
	local mode = (m1 == "hide" or m2 == "hide") and "hide" or ((m1 == "combat" or m2 == "combat") and "combat" or "keep")
	SetFramePortraitMode(rawget(_G, "PlayerFrame"), mode)
	local tm = (NS.Orbs and NS.Orbs.TargetPortraitMode and NS.Orbs.TargetPortraitMode()) or "keep"
	SetFramePortraitMode(rawget(_G, "TargetFrame"), tm)
end
PB.ApplyPortrait = ApplyPortrait

------------------------------------------------------------------------
-- Construção e estilo (compartilhado entre a barra real e o preview)
------------------------------------------------------------------------
local function ApplyStyle(f)
	local tex = BarTex()
	local st = StyleKey()
	if f.hp then f.hp:SetStatusBarTexture(tex) end
	if f.pow then f.pow:SetStatusBarTexture(tex) end
	if f.toonGloss then f.toonGloss:SetShown(st == "toon") end
	if f.toonEdge then f.toonEdge:SetShown(st == "toon") end
end

local function BuildVisual(f)
	local bg = f:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.05, 0.05, 0.88)
	UI.Border(f, { 0, 0, 0, 1 }, 0, "BORDER")
	local te = CreateFrame("Frame", nil, f)
	te:SetAllPoints()
	te:SetFrameLevel(f:GetFrameLevel() + 1)
	UI.Border(te, { 0, 0, 0, 1 }, 1, "BORDER")
	te:Hide()
	f.toonEdge = te

	local hp = CreateFrame("StatusBar", nil, f)
	hp:SetStatusBarTexture(BarTex())
	hp:SetMinMaxValues(0, 1)
	hp:SetValue(1)
	hp.bg = hp:CreateTexture(nil, "BACKGROUND")
	hp.bg:SetAllPoints()
	hp.bg:SetColorTexture(0.12, 0.03, 0.03, 0.90)
	local gloss = hp:CreateTexture(nil, "OVERLAY")
	gloss:SetPoint("TOPLEFT", 0, 0)
	gloss:SetPoint("TOPRIGHT", 0, 0)
	gloss:SetHeight(6)
	gloss:SetColorTexture(1, 1, 1, 0.16)
	gloss:Hide()
	f.toonGloss = gloss
	f.hp = hp

	local pow = CreateFrame("StatusBar", nil, f)
	pow:SetStatusBarTexture(BarTex())
	pow:SetMinMaxValues(0, 1)
	pow:SetValue(1)
	pow.bg = pow:CreateTexture(nil, "BACKGROUND")
	pow.bg:SetAllPoints()
	pow.bg:SetColorTexture(0.04, 0.06, 0.12, 0.90)
	f.pow = pow

	local over = CreateFrame("Frame", nil, f)
	over:SetAllPoints()
	over:SetFrameLevel(hp:GetFrameLevel() + 4)
	f.hpText = over:CreateFontString(nil, "OVERLAY")
	f.hpText:SetFont(FONT, 12, "OUTLINE")
	f.hpText:SetPoint("CENTER", hp, "CENTER", 0, 0)
	f.hpText:SetJustifyH("CENTER")
	f.hpText:SetTextColor(1, 1, 1)

	f.powText = over:CreateFontString(nil, "OVERLAY")
	f.powText:SetFont(FONT, 10, "OUTLINE")
	f.powText:SetPoint("CENTER", pow, "CENTER", 0, 0)
	f.powText:SetJustifyH("CENTER")
	f.powText:SetTextColor(1, 1, 1)
end

local function LayoutVisual(f, hh, ph)
	f.pow:ClearAllPoints()
	f.pow:SetPoint("BOTTOMLEFT", 1, 1)
	f.pow:SetPoint("BOTTOMRIGHT", -1, 1)
	f.pow:SetHeight(ph)
	f.hp:ClearAllPoints()
	f.hp:SetPoint("TOPLEFT", 1, -1)
	f.hp:SetPoint("BOTTOMRIGHT", f.pow, "TOPRIGHT", 0, 1)
	local hfs = math.max(9, math.min(16, math.floor(hh * 0.48)))
	local pfs = math.max(8, math.min(13, math.floor(ph * 0.68)))
	f.hpText:SetFont(FONT, hfs, "OUTLINE")
	f.powText:SetFont(FONT, pfs, "OUTLINE")
	ApplyStyle(f)
end

------------------------------------------------------------------------
-- A barra real
------------------------------------------------------------------------
local bar
local pending = false

local function UpdateHealth()
	if not bar then return end
	local okH, cur = pcall(UnitHealth, "player")
	local okM, max = pcall(UnitHealthMax, "player")
	if okH and okM then
		pcall(bar.hp.SetMinMaxValues, bar.hp, 0, max)
		pcall(bar.hp.SetValue, bar.hp, cur)
	end
	local r, g, b = HealthColor()
	bar.hp:SetStatusBarColor(r, g, b)
	local mode = D().hpMode or "both"
	local curve = UnitHealthPercent and PercentCurve()
	local abbr = rawget(_G, "AbbreviateNumbers")
	local done
	if mode == "num" then
		done = okH and abbr and pcall(function() bar.hpText:SetText(abbr(cur)) end)
	elseif mode == "both" then
		done = okH and abbr and curve and pcall(function()
			bar.hpText:SetFormattedText("%.0f%%  ·  %s", UnitHealthPercent("player", true, curve), abbr(cur))
		end)
	else
		done = curve and pcall(function()
			bar.hpText:SetFormattedText("%.0f%%", UnitHealthPercent("player", true, curve))
		end)
	end
	if not done then
		if okH and okM and type(cur) == "number" and type(max) == "number" and not IsSecret(cur) and not IsSecret(max) and max > 0 then
			local pct = math.floor(cur / max * 100 + 0.5)
			if mode == "num" then bar.hpText:SetText(Short(cur))
			elseif mode == "both" then bar.hpText:SetFormattedText("%d%%  ·  %s", pct, Short(cur))
			else bar.hpText:SetFormattedText("%d%%", pct) end
		else
			bar.hpText:SetText("")
		end
	end
end

local function UpdatePower()
	if not bar then return end
	local ok1, cur = pcall(UnitPower, "player")
	local ok2, max = pcall(UnitPowerMax, "player")
	if ok1 and ok2 then
		pcall(bar.pow.SetMinMaxValues, bar.pow, 0, max)
		pcall(bar.pow.SetValue, bar.pow, cur)
	end
	local r, g, b = PowerColor()
	bar.pow:SetStatusBarColor(r, g, b)
	local mode = D().powMode or "num"
	if mode == "off" or PowH() < 9 then
		bar.powText:SetText("")
		return
	end
	local abbr = rawget(_G, "AbbreviateNumbers")
	local curve = UnitPowerPercent and PercentCurve()
	local done
	if mode == "num" then
		done = ok1 and abbr and pcall(function() bar.powText:SetText(abbr(cur)) end)
	elseif mode == "pct" then
		done = curve and pcall(function()
			bar.powText:SetFormattedText("%.0f%%", UnitPowerPercent("player", nil, true, curve))
		end)
	elseif mode == "both" then
		done = ok1 and abbr and curve and pcall(function()
			bar.powText:SetFormattedText("%.0f%%  ·  %s", UnitPowerPercent("player", nil, true, curve), abbr(cur))
		end)
	end
	if not done then
		if ok1 and ok2 and type(cur) == "number" and type(max) == "number" and not IsSecret(cur) and not IsSecret(max) then
			local pct = max > 0 and math.floor(cur / max * 100 + 0.5) or 0
			if mode == "pct" then bar.powText:SetFormattedText("%d%%", pct)
			elseif mode == "both" then bar.powText:SetFormattedText("%d%%  ·  %s", pct, Short(cur))
			else bar.powText:SetText(Short(cur)) end
		else
			bar.powText:SetText("")
		end
	end
end

local function Build()
	if bar then return bar end
	if Locked() then return nil end
	bar = CreateFrame("Button", "EngenhocaPersonalBar", UIParent, "SecureUnitButtonTemplate")
	bar:SetFrameStrata("LOW")
	bar:SetAttribute("unit", "player")
	bar:SetAttribute("*type1", "target")
	bar:SetAttribute("*type2", "togglemenu")
	bar:RegisterForClicks("AnyUp")
	BuildVisual(bar)
	bar:Hide()
	return bar
end

function PB.Layout()
	if not NS.db then return end
	if Locked() then
		pending = true
		return
	end
	pending = false
	local d = D()
	ApplyPortrait()
	if not d.enabled then
		if bar then
			if RegisterStateDriver then RegisterStateDriver(bar, "visibility", "hide") else bar:Hide() end
		end
		return
	end
	if not Build() then return end
	local w, hh, ph, totalH = Size()
	bar:SetSize(w, totalH)
	bar:ClearAllPoints()
	bar:SetPoint("CENTER", UIParent, "CENTER", tonumber(d.x) or 0, tonumber(d.y) or -135)
	LayoutVisual(bar, hh, ph)
	local cond = d.when == "combat" and "[combat] show; hide" or "show"
	if RegisterStateDriver then RegisterStateDriver(bar, "visibility", cond) else bar:Show() end
	UpdateHealth()
	UpdatePower()
end

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "UPDATE_SHAPESHIFT_FORM" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
		if not (ev.RegisterUnitEvent and pcall(ev.RegisterUnitEvent, ev, e, "player")) then
			pcall(ev.RegisterEvent, ev, e)
		end
	end
	ev:SetScript("OnEvent", function(_, event, unit)
		if not NS.db then return end
		if event == "PLAYER_ENTERING_WORLD" then
			PB.Layout()
			return
		end
		if event == "PLAYER_REGEN_ENABLED" then
			if pending then PB.Layout() end
			return
		end
		if not (bar and D().enabled) then return end
		if IsSecret(unit) or (unit and unit ~= "player") then return end
		if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
			UpdateHealth()
		else
			UpdatePower()
		end
	end)
end

-- peça no "Mover peças na tela"
if NS.Movers then
	NS.Movers.Register({
		key = "pbar", name = L.MV_PBAR, order = 55,
		active = function() return NS.db and D().enabled == true or false end,
		size = function()
			local w, _, _, totalH = Size()
			return w, totalH
		end,
		get = function() return tonumber(D().x) or 0, tonumber(D().y) or -135 end,
		set = function(x, y)
			D().x, D().y = x, y
			PB.Layout()
		end,
		reset = function()
			D().x, D().y = 0, -135
			PB.Layout()
		end,
	})
end

------------------------------------------------------------------------
-- Aba "Sua barra" (dentro de Quadros)
------------------------------------------------------------------------
local function PBPreview(card)
	local p = UI.Preview(card)
	local box = CreateFrame("Frame", nil, p)
	box:SetPoint("CENTER", p, "CENTER", 0, 8)
	BuildVisual(box)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 14)
	info:SetWidth(NS.PREV_W - 16)
	info:SetJustifyH("CENTER")
	UI.track[#UI.track + 1] = {
		Update = function()
			local d = D()
			local ph = PowH()
			local hh = math.max(18, math.min(34, math.floor((tonumber(d.hpH) or 26) * 0.9)))
			local pph = math.max(6, math.floor(ph * 0.85))
			box:SetSize(NS.PREV_W - 28, hh + pph + 3)
			LayoutVisual(box, hh, pph)
			local r, g, b = HealthColor()
			box.hp:SetValue(0.78)
			box.hp:SetStatusBarColor(r, g, b)
			local hm = d.hpMode or "both"
			box.hpText:SetText(hm == "num" and "2.4k" or (hm == "both" and "78%  ·  2.4k" or "78%"))
			local pr, pg, pb = PowerColor()
			box.pow:SetValue(0.65)
			box.pow:SetStatusBarColor(pr, pg, pb)
			local pm = d.powMode or "num"
			if pm == "off" or pph < 8 then box.powText:SetText("")
			elseif pm == "pct" then box.powText:SetText("65%")
			elseif pm == "both" then box.powText:SetText("65%  ·  1.8k")
			else box.powText:SetText("1.8k") end
			box:SetAlpha(d.enabled and 1 or 0.4)
			info:SetText(not d.enabled and L.PB_PV_OFF or (d.when == "combat" and L.PB_PV_COMBAT or L.PB_PV_ALWAYS))
		end,
	}
end

NS.AddPage({
	key = "pbar", order = 10.3, title = L.PB_TAB, sub = L.PB_SUB, group = "frames", short = L.PB_SHORT,
	icon = "Interface\\Icons\\Spell_Holy_PowerWordShield", desc = L.PB_DESC,
	build = function(body, f)
		local function Changed()
			if Locked() then NS.Print(L.PB_NOCOMBAT) end
			PB.Layout()
			NS.Refresh()
		end
		NS.HeaderSwitch(f, function() return D().enabled == true end, function(v)
			D().enabled = v and true or false
			Changed()
		end)

		local card = NS.CardAt(body, L.SEC_PB, 0, 178)
		local function ChipRow(parent, y, label, w, options, key, tip)
			local lb = UI.Label(parent, label, "GameFontHighlightSmall", C.muted)
			lb:SetPoint("TOPLEFT", 14, y - 8)
			local chs = UI.Chips(parent, 90, y, w, options,
				function() return D()[key] end,
				function(v) D()[key] = v; Changed() end)
			if tip then
				for _, ch in ipairs(chs) do
					ch:HookScript("OnEnter", function(self)
						GameTooltip:SetOwner(self, "ANCHOR_TOP")
						GameTooltip:SetText(label, 1, 0.82, 0.2)
						GameTooltip:AddLine(tip, 0.85, 0.85, 0.85, true)
						GameTooltip:Show()
					end)
					ch:HookScript("OnLeave", function() GameTooltip:Hide() end)
				end
			end
			return chs
		end
		ChipRow(card, -36, L.PB_WHEN, 128, {
			{ "always", L.PB_WHEN_ALWAYS }, { "combat", L.PB_WHEN_COMBAT },
		}, "when")
		ChipRow(card, -68, L.PB_PORTRAIT, 106, {
			{ "keep", L.PB_P_KEEP }, { "combat", L.PB_P_COMBAT }, { "hide", L.PB_P_HIDE },
		}, "portrait", L.PB_PORTRAIT_TT)
		-- cor da barra de vida
		UI.Label(card, L.PARTY_COLOR, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -108)
		local function Picker()
			local d = D()
			local c = type(d.custom) == "table" and d.custom or { r = 0.18, g = 0.78, b = 0.28 }
			local old = { r = c.r, g = c.g, b = c.b }
			local function Set(r, g, b)
				d.custom = { r = r, g = g, b = b }
				d.color = "custom"
				Changed()
			end
			local function Now()
				local r, g, b = ColorPickerFrame:GetColorRGB()
				Set(r, g, b)
			end
			local function Cancel() Set(old.r, old.g, old.b) end
			if not ColorPickerFrame then return end
			if ColorPickerFrame.SetupColorPickerAndShow then
				ColorPickerFrame:SetupColorPickerAndShow({ r = c.r, g = c.g, b = c.b, hasOpacity = false,
					swatchFunc = Now, cancelFunc = Cancel })
			else
				ColorPickerFrame.hasOpacity = false
				ColorPickerFrame.func, ColorPickerFrame.cancelFunc = Now, Cancel
				ColorPickerFrame.previousValues = old
				if ColorPickerFrame.SetColorRGB then ColorPickerFrame:SetColorRGB(c.r, c.g, c.b) end
				ColorPickerFrame:Hide()
				ColorPickerFrame:Show()
			end
		end
		local cchips = UI.Chips(card, 90, -100, 92, {
			{ "class", L.PARTY_COLOR_CLASS }, { "green", L.PARTY_COLOR_GREEN }, { "custom", L.PARTY_COLOR_PICK },
		}, function() return D().color or "class" end, function(v)
			D().color = v
			Changed()
			if v == "custom" then Picker() end
		end)
		local swatch = CreateFrame("Button", nil, card)
		swatch:SetSize(22, 22)
		swatch:SetPoint("LEFT", cchips[#cchips], "RIGHT", 8, 0)
		UI.Box(swatch, C.line, { 0, 0, 0, 1 })
		swatch.c = swatch:CreateTexture(nil, "ARTWORK")
		swatch.c:SetPoint("TOPLEFT", 2, -2)
		swatch.c:SetPoint("BOTTOMRIGHT", -2, 2)
		swatch:SetScript("OnClick", Picker)
		UI.track[#UI.track + 1] = {
			Update = function()
				local custom = D().color == "custom"
				swatch:SetShown(custom)
				if custom then
					local c = D().custom or {}
					swatch.c:SetColorTexture(tonumber(c.r) or 0.18, tonumber(c.g) or 0.78, tonumber(c.b) or 0.28, 1)
				end
			end,
		}
		PBPreview(card)

		-- Visual e números
		local look = NS.CardAt(body, L.SEC_PB_LOOK, -188, 174)
		UI.Label(look, L.PARTY_STYLE, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -44)
		UI.Chips(look, 90, -36, 100, {
			{ "blizz", L.PARTY_ST_BLIZZ }, { "flat", L.PARTY_ST_FLAT }, { "toon", L.PARTY_ST_TOON },
		}, StyleKey, function(v) D().style = v; Changed() end)
		ChipRow(look, -68, L.PARTY_HP, 100, {
			{ "pct", L.PARTY_HP_PCT }, { "num", L.PARTY_HP_NUM }, { "both", L.PARTY_HP_BOTH },
		}, "hpMode")
		ChipRow(look, -100, L.PB_POW_TXT, 82, {
			{ "num", L.PB_POW_NUM }, { "pct", L.PB_POW_PCT }, { "both", L.PB_POW_BOTH }, { "off", L.PB_POW_OFF },
		}, "powMode")
		UI.Label(look, L.PB_POW_H, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -140)
		UI.Chips(look, 90, -132, 100, {
			{ 8, L.PARTY_MANA_S }, { 14, L.PARTY_MANA_M }, { 20, L.PARTY_MANA_L },
		}, PowH, function(v) D().powH = v; Changed() end)

		-- Tamanho e lugar
		local pos = NS.CardAt(body, L.SEC_PB_SIZE, -372, 174)
		local sw = UI.Slider(pos, L.PB_WIDTH, 110, 380, 2,
			function() return tonumber(D().width) or 210 end,
			function(v) D().width = v; Changed() end,
			function(v) return v .. " px" end)
		sw:SetPoint("TOPLEFT", 14, -36)
		sw:SetPoint("RIGHT", pos, "CENTER", -12, 0)
		local sh = UI.Slider(pos, L.PB_HEIGHT, 16, 54, 2,
			function() return tonumber(D().hpH) or 26 end,
			function(v) D().hpH = v; Changed() end,
			function(v) return v .. " px" end)
		sh:SetPoint("TOPLEFT", pos, "TOP", 12, -36)
		sh:SetPoint("RIGHT", pos, "RIGHT", -14, 0)
		local sx = UI.Slider(pos, L.PARTY_X, -700, 700, 2,
			function() return math.floor((tonumber(D().x) or 0) + 0.5) end,
			function(v) D().x = v; Changed() end,
			function(v) return v .. " px" end)
		sx:SetPoint("TOPLEFT", 14, -84)
		sx:SetPoint("RIGHT", pos, "CENTER", -12, 0)
		local sy = UI.Slider(pos, L.PARTY_Y, -500, 400, 2,
			function() return math.floor((tonumber(D().y) or -135) + 0.5) end,
			function(v) D().y = v; Changed() end,
			function(v) return v .. " px" end)
		sy:SetPoint("TOPLEFT", pos, "TOP", 12, -84)
		sy:SetPoint("RIGHT", pos, "RIGHT", -14, 0)
		local reset = UI.Button(pos, 180, 24, L.PB_RESET)
		reset:SetPoint("TOPLEFT", 14, -136)
		reset:SetScript("OnClick", function()
			local d = D()
			d.width, d.hpH, d.powH = 210, 26, 14
			d.x, d.y = 0, -135
			Changed()
		end)
	end,
})
