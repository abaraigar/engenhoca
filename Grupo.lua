-- Engenhoca - Quadros de grupo (você + 4) e de raide (até 40) da Engenhoca
-- Opção da aba Quadros > Grupo: "Quadros de grupo: do jogo / da Engenhoca".
-- Da Engenhoca: os quadros de grupo do jogo saem (só fora de combate) e
-- aparecem os nossos, no estilo HealBot/HealForever: barras lado a lado no
-- meio da tela, embaixo, com nome, vida (%), mana só de quem usa mana,
-- apagado fora de alcance, morto/desconectado e borda no seu alvo. Os
-- cliques de cura da aba Cliques valem neles. Raide: bloco próprio, mais abaixo.
-- Quando aparecem: sempre em grupo, ou só quando a sua especialização é de
-- cura. Quem decide é o próprio jogo (condição de macro no quadro seguro),
-- então vale em combate; a condição só muda fora de combate.
-- Valores secretos (vida, nome, alcance): vão direto para a barra/texto,
-- nunca testados num "if" (mesmo jeito dos quadros do TioUI, código nosso).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local G = {}
NS.Grupo = G

NS.DEFAULTS.party = {
	kind = "game",  -- "game" = quadros do jogo | "tio" = quadros da Engenhoca
	when = "group", -- "group" = sempre em grupo | "heal" = só com especialização de cura
	width = 110,
	height = 42,
	gap = 4,        -- espaço entre os quadros
	color = "class", -- cor da barra de vida: "class" (da classe) | "green" | "custom" (a escolhida)
	custom = { r = 0.2, g = 0.6, b = 1 },
	aggro = true,   -- contorno vermelho em quem está com a ameaça dos monstros
	gameCombat = false, -- quadros de grupo do jogo (e o painel do grupo na borda) somem em combate
	nameMode = "full",  -- nome: "full" (as duas partes: "Tio Parobeh") | "short" (só a 1ª)
	hpMode = "pct",     -- vida: "pct" (72%) | "num" (2,2 mil) | "both"
	showLevel = true,   -- nível antes do nome, só quando é diferente do seu
	debuffIcon = true,  -- ícone do debuff que você tira (canto de baixo da barra)
	myBuffs = false,    -- seus buffs de cura no membro do grupo (canto inferior direito, ex.: Contracorrente)
	totems = true,      -- xamã: seus totens em cada um (aceso = está com o buff, apagado = fora do alcance)
	keepGame = false,   -- mantém os quadros de grupo da Blizzard ativos junto com os da Engenhoca
	manaH = 5,          -- altura da barra de mana (3 fina, 6 média, 10 grossa)
	barStyle = "blizz", -- "blizz" | "flat" | "toon"
	orient = "h",       -- "h" (lado a lado) | "v" (um embaixo do outro)
	-- pos = { x, y } depois de arrastar; sem pos = lugar padrão (no meio,
	-- logo abaixo dos quadros do jogador e do alvo)
}

local UNITS = { "player", "party1", "party2", "party3", "party4" }
local GAP = 4 -- (padrão; o valor em uso vem de Gap())
local BAR_TEX = "Interface\\TargetingFrame\\UI-StatusBar"
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local GOLD = { 1, 0.82, 0.25 }
local AGGRO = { 1, 0.12, 0.08 }
local DEAD = { 0.35, 0.35, 0.35 }
local GREEN = { 0.15, 0.80, 0.25 }
local MANA = { 0.20, 0.45, 0.95 }
local RANGE_ALPHA = 0.4
local INC_MINE = { 0.45, 1, 0.55, 0.85 } -- a sua cura chegando
local INC_ALL = { 0.20, 0.65, 0.30, 0.55 } -- a dos outros
-- cores dos tipos de debuff (as mesmas do jogo)
local DISPEL = { Magic = { 0.20, 0.60, 1.00 }, Curse = { 0.60, 0.00, 1.00 }, Poison = { 0.00, 0.60, 0.00 }, Disease = { 0.60, 0.40, 0.00 } }
local DISPEL_ORDER = { "Magic", "Curse", "Poison", "Disease" }

-- especializações de cura (números padrão do jogo), se o jogo não disser o papel
local HEAL_SPECS = { [65] = true, [105] = true, [256] = true, [257] = true, [264] = true, [270] = true }

local function D() return NS.db.party end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
local function ManaH()
	local m = tonumber(NS.db and D().manaH) or 5
	if m <= 4 then return 3 end
	if m >= 8 then return 10 end
	return 6
end
local function IsVert() return NS.db and D().orient == "v" or false end
local THEME_TEX = "Interface\\AddOns\\Engenhoca\\Media\\Orbs\\hud_bar"
local function StyleKey()
	local st = NS.db and D().barStyle
	if st == "flat" or st == "toon" or st == "theme" then return st end
	return "blizz"
end
local function BarTex()
	local st = StyleKey()
	if st == "theme" then return THEME_TEX end
	if st == "flat" or st == "toon" then return NS.FLAT end
	return BAR_TEX
end
local function ThemePalette()
	if NS.Orbs and NS.Orbs.ThemePalette then return NS.Orbs.ThemePalette() end
	return { border = { 0.48, 0.38, 0.22, 0.95 }, accent = { 0.78, 0.62, 0.26, 0.75 }, bg = { 0.05, 0.045, 0.04, 0.92 } }
end
local function ApplyStyle(b)
	local tex = BarTex()
	local st = StyleKey()
	if b.health then b.health:SetStatusBarTexture(tex) end
	if b.incAll then b.incAll:SetStatusBarTexture(tex) end
	if b.incMine then b.incMine:SetStatusBarTexture(tex) end
	if b.power then
		b.power:SetStatusBarTexture(tex)
		b.power:SetHeight(ManaH())
	end
	if b.toonGloss then b.toonGloss:SetShown(st == "toon") end
	if b.toonEdge then b.toonEdge:SetShown(st == "toon") end
	local isTh = st == "theme"
	if b.themeFrame then
		b.themeFrame:SetShown(isTh)
		if isTh then
			local pal = ThemePalette()
			for _, e in ipairs(b.themeEdges) do
				e:SetColorTexture(pal.border[1], pal.border[2], pal.border[3], pal.border[4])
			end
			b.themeTop:SetColorTexture(pal.accent[1], pal.accent[2], pal.accent[3], pal.accent[4])
			if b.bgTex then b.bgTex:SetColorTexture(pal.bg[1], pal.bg[2], pal.bg[3], pal.bg[4]) end
		elseif b.bgTex then
			b.bgTex:SetColorTexture(0.05, 0.05, 0.05, 0.85)
		end
	end
end
local function Bool(v, default)
	if v == nil or IsSecret(v) then return default end
	return v and true or false
end
local function Locked() return InCombatLockdown and InCombatLockdown() or false end
local function Clamp(v, lo, hi) return math.max(lo, math.min(hi, tonumber(v) or lo)) end

local anchor, mover
local buttons = {}
local demo = {}
G.demo = demo
local pending = false
local hider

------------------------------------------------------------------------
-- Visual de um quadro (o mesmo nos de verdade e nos "de mentira")
------------------------------------------------------------------------
local function BuildVisual(b)
	-- tudo que se vê fica aqui (sem mouse: o clique é do botão)
	local c = CreateFrame("Frame", nil, b)
	c:SetAllPoints()
	if c.EnableMouse then c:EnableMouse(false) end
	b.content = c
	local bg = c:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	bg:SetColorTexture(0.05, 0.05, 0.05, 0.85)
	b.bgTex = bg
	UI.Border(c, { 0, 0, 0, 1 }, 0, "BORDER")
	-- moldura fina + filete superior do Modelo ativo ("Do modelo")
	local thF = CreateFrame("Frame", nil, c)
	thF:SetAllPoints()
	thF:SetFrameLevel(c:GetFrameLevel() + 2)
	local eT = thF:CreateTexture(nil, "OVERLAY"); eT:SetHeight(1); eT:SetPoint("TOPLEFT"); eT:SetPoint("TOPRIGHT")
	local eB = thF:CreateTexture(nil, "OVERLAY"); eB:SetHeight(1); eB:SetPoint("BOTTOMLEFT"); eB:SetPoint("BOTTOMRIGHT")
	local eL = thF:CreateTexture(nil, "OVERLAY"); eL:SetWidth(1); eL:SetPoint("TOPLEFT"); eL:SetPoint("BOTTOMLEFT")
	local eR = thF:CreateTexture(nil, "OVERLAY"); eR:SetWidth(1); eR:SetPoint("TOPRIGHT"); eR:SetPoint("BOTTOMRIGHT")
	local thTop = thF:CreateTexture(nil, "ARTWORK")
	thTop:SetHeight(2); thTop:SetPoint("TOPLEFT", 1, -1); thTop:SetPoint("TOPRIGHT", -1, -1)
	thF:Hide()
	b.themeFrame, b.themeEdges, b.themeTop = thF, { eT, eB, eL, eR }, thTop
	-- borda grossa extra + brilho no topo para o estilo "Estilizada"
	local te = CreateFrame("Frame", nil, c)
	te:SetAllPoints()
	te:SetFrameLevel(c:GetFrameLevel() + 1)
	UI.Border(te, { 0, 0, 0, 1 }, 1, "BORDER")
	te:Hide()
	b.toonEdge = te
	local hp = CreateFrame("StatusBar", nil, c)
	hp:SetStatusBarTexture(BarTex())
	hp:SetMinMaxValues(0, 1)
	hp:SetValue(1)
	hp.bg = hp:CreateTexture(nil, "BACKGROUND")
	hp.bg:SetAllPoints()
	hp.bg:SetColorTexture(0.12, 0.02, 0.02, 0.9)
	local gloss = hp:CreateTexture(nil, "OVERLAY")
	gloss:SetPoint("TOPLEFT", 0, 0)
	gloss:SetPoint("TOPRIGHT", 0, 0)
	gloss:SetHeight(6)
	gloss:SetColorTexture(1, 1, 1, 0.16)
	gloss:Hide()
	b.toonGloss = gloss
	b.health = hp
	-- cura chegando: começa onde a vida termina. "Todas" (mais fraca, inclui as
	-- dos outros) e por cima a SUA. O jogo diz os números (mesmo secretos).
	if hp.SetClipsChildren then hp:SetClipsChildren(true) end
	local function IncBar(color, level)
		local s = CreateFrame("StatusBar", nil, hp)
		s:SetStatusBarTexture(BAR_TEX)
		s:SetStatusBarColor(color[1], color[2], color[3], color[4])
		s:SetMinMaxValues(0, 1)
		s:SetValue(0)
		s:SetFrameLevel(hp:GetFrameLevel() + level)
		s:SetPoint("TOPLEFT", hp:GetStatusBarTexture(), "TOPRIGHT", 0, 0)
		s:SetPoint("BOTTOMLEFT", hp:GetStatusBarTexture(), "BOTTOMRIGHT", 0, 0)
		return s
	end
	b.incAll = IncBar(INC_ALL, 1)
	b.incMine = IncBar(INC_MINE, 2)
	local function IncWidth()
		local w = hp:GetWidth()
		if type(w) == "number" and w > 0 then
			b.incAll:SetWidth(w)
			b.incMine:SetWidth(w)
		end
	end
	hp:HookScript("OnSizeChanged", IncWidth)
	IncWidth()
	-- destaque de debuff (no exemplo; nos de verdade quem acende é o jogo)
	local fd = CreateFrame("Frame", nil, hp)
	fd:SetAllPoints()
	fd:SetFrameLevel(hp:GetFrameLevel() + 3)
	fd.tint = fd:CreateTexture(nil, "ARTWORK")
	fd.tint:SetAllPoints()
	fd:Hide()
	b.fakeDispel = fd
	-- ícone do debuff que você tira (no exemplo; nos de verdade quem põe é o jogo).
	-- Num quadro próprio ACIMA da barra (textura do fundo ficava escondida por ela)
	local dbf = CreateFrame("Frame", nil, c)
	dbf:SetAllPoints(hp)
	dbf:SetFrameLevel(hp:GetFrameLevel() + 6)
	if dbf.EnableMouse then dbf:EnableMouse(false) end
	b.fakeDebuff = dbf:CreateTexture(nil, "OVERLAY")
	b.fakeDebuffLayer = dbf
	b.fakeDebuff:SetSize(14, 14)
	b.fakeDebuff:SetPoint("BOTTOMLEFT", hp, "BOTTOMLEFT", 2, 2)
	b.fakeDebuff:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.fakeDebuff:Hide()
	b.fakeBuff = dbf:CreateTexture(nil, "OVERLAY")
	b.fakeBuff:SetSize(14, 14)
	b.fakeBuff:SetPoint("BOTTOMRIGHT", hp, "BOTTOMRIGHT", -2, 2)
	b.fakeBuff:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.fakeBuff:SetTexture("Interface\\Icons\\spell_nature_riptide")
	b.fakeBuff:Hide()
	b.fakeTot = {}
	for k, ic in ipairs({ "spell_nature_earthbindtotem", "spell_nature_manaregentotem", "spell_nature_invisibilitytotem" }) do
		local tx = dbf:CreateTexture(nil, "OVERLAY")
		tx:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		tx:SetTexture("Interface\\Icons\\" .. ic)
		tx:Hide()
		b.fakeTot[k] = tx
	end
	local pw = CreateFrame("StatusBar", nil, c)
	pw:SetStatusBarTexture(BAR_TEX)
	pw:SetMinMaxValues(0, 1)
	pw:SetValue(1)
	pw:SetStatusBarColor(MANA[1], MANA[2], MANA[3])
	pw:SetPoint("BOTTOMLEFT", 1, 1)
	pw:SetPoint("BOTTOMRIGHT", -1, 1)
	pw:SetHeight(ManaH())
	b.power = pw
	local over = CreateFrame("Frame", nil, c)
	over:SetAllPoints()
	over:SetFrameLevel(hp:GetFrameLevel() + 3)
	-- símbolo da classe no canto, o nome logo depois
	b.classIcon = over:CreateTexture(nil, "OVERLAY")
	b.classIcon:SetSize(14, 14)
	b.classIcon:SetPoint("TOPLEFT", 3, -3)
	b.classIcon:Hide()
	-- símbolo da função (tank / cura / dano) no outro canto
	b.roleIcon = over:CreateTexture(nil, "OVERLAY")
	b.roleIcon:SetSize(14, 14)
	b.roleIcon:SetPoint("TOPRIGHT", -3, -3)
	b.roleIcon:Hide()
	b.name = over:CreateFontString(nil, "OVERLAY")
	b.name:SetFont(FONT, 11, "OUTLINE")
	b.name:SetPoint("TOPLEFT", 4, -3)
	b.name:SetPoint("TOPRIGHT", -4, -3)
	b.name:SetJustifyH("LEFT")
	b.name:SetJustifyV("MIDDLE")
	b.name:SetHeight(14)
	b.name:SetWordWrap(false)
	-- % da vida no meio da barra
	b.hpText = over:CreateFontString(nil, "OVERLAY")
	b.hpText:SetFont(FONT, 12, "OUTLINE")
	b.hpText:SetPoint("CENTER", hp, "CENTER", 0, -2)
	b.hpText:SetJustifyH("CENTER")
	-- quanto a SUA cura vai curar (quando o jogo deixa ler o número)
	b.incText = over:CreateFontString(nil, "OVERLAY")
	b.incText:SetFont(FONT, 10, "OUTLINE")
	b.incText:SetPoint("BOTTOMRIGHT", hp, "BOTTOMRIGHT", -3, 2)
	b.incText:SetJustifyH("RIGHT")
	b.incText:SetTextColor(INC_MINE[1], INC_MINE[2], INC_MINE[3])
	-- borda dourada no seu alvo (duas linhas: 2 px)
	local tb = CreateFrame("Frame", nil, b)
	tb:SetAllPoints()
	tb:SetFrameLevel(over:GetFrameLevel() + 1)
	UI.Border(tb, GOLD, 0, "OVERLAY")
	UI.Border(tb, GOLD, 1, "OVERLAY")
	tb:Hide()
	b.targetFrame = tb
	-- contorno vermelho de ameaça (aggro): por fora da borda do alvo (2 px)
	local ag = CreateFrame("Frame", nil, b)
	ag:SetAllPoints()
	ag:SetFrameLevel(over:GetFrameLevel() + 2)
	UI.Border(ag, AGGRO, 2, "OVERLAY")
	UI.Border(ag, AGGRO, 3, "OVERLAY")
	ag:Hide()
	b.aggroFrame = ag
	b.hasMana = true
	return b
end

-- símbolo da classe (o do jogo; sem ele, o recorte da imagem antiga)
-- função de cada um: a marcada no grupo; a sua, se não marcou, vem da
-- sua especialização / árvore de talentos
local ROLE_RANK = { TANK = 1, HEALER = 2, DAMAGER = 3 }
local function RoleOf(u)
	local ok, r = pcall(UnitGroupRolesAssigned, u)
	if ok and type(r) == "string" and not IsSecret(r) and ROLE_RANK[r] then return r end
	if u == "player" then
		local up = NS.Upgrades
		local okR, mine = pcall(function() return up and up.Role and (up.Role()) end)
		if okR then
			if mine == "tank" then return "TANK" end
			if mine == "healer" then return "HEALER" end
			if mine then return "DAMAGER" end
		end
	end
	return nil
end
G.RoleOf = RoleOf

-- o nome fica entre os dois símbolos (presos pelo topo)
local function PlaceName(b)
	local ci, ri = b.classIcon, b.roleIcon
	b.name:ClearAllPoints()
	if ci and ci:IsShown() then
		b.name:SetPoint("TOPLEFT", ci, "TOPRIGHT", 3, 0)
	else
		b.name:SetPoint("TOPLEFT", 4, -3)
	end
	if ri and ri:IsShown() then
		b.name:SetPoint("TOPRIGHT", ri, "TOPLEFT", -2, 0)
	else
		b.name:SetPoint("TOPRIGHT", -4, -3)
	end
end

-- escudo / cruz / espadas (o do jogo; sem ele, o recorte da imagem do localizador)
local ROLE_ATLAS = { TANK = "roleicon-tiny-tank", HEALER = "roleicon-tiny-healer", DAMAGER = "roleicon-tiny-dps" }
local ROLE_SHEET = "Interface\\LFGFrame\\UI-LFG-ICON-PORTRAITROLES"
local ROLE_TC = { TANK = { 0, 19 / 64, 22 / 64, 41 / 64 }, HEALER = { 20 / 64, 39 / 64, 1 / 64, 20 / 64 },
	DAMAGER = { 20 / 64, 39 / 64, 22 / 64, 41 / 64 } }
local function SetRoleIcon(b, role)
	local t = b.roleIcon
	if not t then return end
	if not ROLE_ATLAS[role] then
		t:Hide()
	else
		local ok = t.SetAtlas and pcall(t.SetAtlas, t, ROLE_ATLAS[role])
		if ok and t.GetAtlas and t:GetAtlas() then
			t:SetTexCoord(0, 1, 0, 1)
		else
			t:SetTexture(ROLE_SHEET)
			local tc = ROLE_TC[role]
			if GetTexCoordsForRoleSmallCircle then
				local okT, a, b2, c, d = pcall(GetTexCoordsForRoleSmallCircle, role)
				if okT and d then tc = { a, b2, c, d } end
			end
			t:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
		end
		t:Show()
	end
	PlaceName(b)
end
G.SetRoleIcon = SetRoleIcon

local CLASS_SHEET = "Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES"
local function SetClassIcon(b, cls)
	local t = b.classIcon
	if not t then return end
	if type(cls) ~= "string" or IsSecret(cls) or cls == "" then
		t:Hide()
	else
		local ok = t.SetAtlas and pcall(t.SetAtlas, t, "classicon-" .. cls:lower())
		if ok and t.GetAtlas and t:GetAtlas() then
			t:SetTexCoord(0, 1, 0, 1)
		else
			local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
			t:SetTexture(CLASS_SHEET)
			if tc then t:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
		end
		t:Show()
	end
	PlaceName(b)
end
G.SetClassIcon = SetClassIcon

-- tamanho do símbolo, do nome e da % pela altura do quadro
local function Fonts(b, h)
	local fs = math.max(8, math.min(13, math.floor(h * 0.27)))
	b.name:SetFont(FONT, fs, "OUTLINE")
	b.hpText:SetFont(FONT, math.max(9, math.min(16, math.floor(h * 0.32))), "OUTLINE")
	b.classIcon:SetSize(fs + 3, fs + 3)
	b.roleIcon:SetSize(fs + 3, fs + 3)
	b.name:SetHeight(fs + 3)
	b.tfs = fs
	if G.TotemLayout then G.TotemLayout(b) end
	if b.fakeDebuff then b.fakeDebuff:SetSize(fs + 4, fs + 4) end
	if b.debuffBox then b.debuffBox:SetSize(fs + 4, fs + 4) end
	if b.fakeBuff then b.fakeBuff:SetSize(fs + 4, fs + 4) end
	if b.buffBox and b.buffSlots then
		local sz = fs + 4
		b.buffBox:SetSize(sz * #b.buffSlots + (#b.buffSlots - 1) * 2, sz)
		for k, s in ipairs(b.buffSlots) do
			s:SetSize(sz, sz)
			s:ClearAllPoints()
			s:SetPoint("BOTTOMRIGHT", b.buffBox, "BOTTOMRIGHT", -((k - 1) * (sz + 2)), 0)
		end
	end
end

-- vida em cima, mana embaixo; sem mana a vida ocupa o quadro todo
local function LayoutBars(b, mana)
	b.hasMana = mana
	b.health:ClearAllPoints()
	b.health:SetPoint("TOPLEFT", 1, -1)
	if mana then
		b.health:SetPoint("BOTTOMRIGHT", b.power, "TOPRIGHT", 0, 1)
		b.power:Show()
	else
		b.health:SetPoint("BOTTOMRIGHT", -1, 1)
		b.power:Hide()
	end
end

------------------------------------------------------------------------
-- Atualizações (podem em combate: nada aqui é seguro)
------------------------------------------------------------------------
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

local function ClassColor(u)
	local ok, _, cls = pcall(UnitClass, u)
	if ok and cls and not IsSecret(cls) and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls] then
		local cc = RAID_CLASS_COLORS[cls]
		return cc.r, cc.g, cc.b
	end
end

-- cor da barra de vida (a opção "Cor" da aba)
local function HealthColor(u, cls)
	local d = D()
	if d.color == "green" then return GREEN[1], GREEN[2], GREEN[3] end
	if d.color == "custom" and type(d.custom) == "table" then
		return tonumber(d.custom.r) or 0.2, tonumber(d.custom.g) or 0.6, tonumber(d.custom.b) or 1
	end
	local r, g, b
	if cls then
		local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
		if cc then r, g, b = cc.r, cc.g, cc.b end
	elseif u then
		r, g, b = ClassColor(u)
	end
	if not r then return GREEN[1], GREEN[2], GREEN[3] end
	return r, g, b
end
G.HealthColor = HealthColor

-- nível na frente do nome (dourado), só quando é diferente do seu
local function LevelTag(lvl)
	if not D().showLevel then return "" end
	local mine = UnitLevel and UnitLevel("player")
	if type(lvl) ~= "number" or IsSecret(lvl) or lvl <= 0 or lvl == mine then return "" end
	return "|cffffd100" .. lvl .. "|r "
end
G.LevelTag = LevelTag

-- o nome como escolhido: "Tio Parobeh" (completo) ou "Tio" (curto)
local function NameText(full)
	if type(full) ~= "string" then return full end
	if D().nameMode == "short" then return full:match("^(%S+)") or full end
	return full
end
G.NameText = NameText

local function UpdateName(b)
	local ok, name = pcall(UnitName, b.unit)
	if not ok or name == nil then
		b.name:SetText("")
		SetClassIcon(b, nil)
		SetRoleIcon(b, nil)
		return
	end
	local okL, lvl = pcall(UnitLevel, b.unit)
	local tag = LevelTag(okL and lvl or nil)
	local full = NS.FullName and NS.FullName(b.unit)
	if full then
		b.name:SetText(tag .. NameText(full))
	elseif not pcall(b.name.SetFormattedText, b.name, "%s%s", tag, name) then
		b.name:SetText(name) -- (pode ser secreto: vai direto)
	end
	b.name:SetTextColor(1, 1, 1)
	local okC, _, cls = pcall(UnitClass, b.unit)
	SetClassIcon(b, okC and cls or nil)
	SetRoleIcon(b, RoleOf(b.unit))
end

local function UpdateHealth(b)
	local u = b.unit
	local okH, cur = pcall(UnitHealth, u)
	local okM, max = pcall(UnitHealthMax, u)
	if okH and okM then
		pcall(b.health.SetMinMaxValues, b.health, 0, max)
		pcall(b.health.SetValue, b.health, cur)
	end
	local offline = not Bool(select(2, pcall(UnitIsConnected, u)), true)
	local okD, dead = pcall(UnitIsDeadOrGhost, u)
	dead = okD and Bool(dead, false)
	if offline or dead then
		b.health:SetStatusBarColor(DEAD[1], DEAD[2], DEAD[3])
		b.hpText:SetText(offline and L.PARTY_OFFLINE or L.PARTY_DEAD)
		b.hpText:SetTextColor(0.8, 0.8, 0.8)
		return
	end
	local r, g, bl = HealthColor(u)
	b.health:SetStatusBarColor(r, g, bl)
	b.hpText:SetTextColor(1, 1, 1)
	-- % da vida e/ou quanto tem: o jogo faz a conta mesmo com o valor secreto
	local mode = (b.raid and NS.db.raid.hpMode) or D().hpMode or "pct"
	local curve = UnitHealthPercent and PercentCurve()
	local abbr = rawget(_G, "AbbreviateNumbers")
	local done
	if mode == "num" then
		done = okH and abbr and pcall(function() b.hpText:SetText(abbr(cur)) end)
	elseif mode == "both" then
		done = okH and abbr and curve and pcall(function()
			b.hpText:SetFormattedText("%.0f%%  ·  %s", UnitHealthPercent(u, true, curve), abbr(cur))
		end)
	else
		done = curve and pcall(function()
			b.hpText:SetFormattedText("%.0f%%", UnitHealthPercent(u, true, curve))
		end)
	end
	if not done then
		if okH and okM and type(cur) == "number" and type(max) == "number" and not IsSecret(cur) and not IsSecret(max) and max > 0 then
			local pct = math.floor(cur / max * 100 + 0.5)
			if mode == "num" then b.hpText:SetText(G.Short(cur))
			elseif mode == "both" then b.hpText:SetFormattedText("%d%%  ·  %s", pct, G.Short(cur))
			else b.hpText:SetFormattedText("%d%%", pct) end
		else
			b.hpText:SetText("")
		end
	end
end

-- cura chegando (a sua e a de todos); o jogo diz o número, mesmo secreto
local function Short(n)
	if n >= 10000 then return string.format("%.0fk", n / 1000) end
	if n >= 1000 then return string.format("%.1fk", n / 1000) end
	return tostring(math.floor(n + 0.5))
end
G.Short = Short
local function UpdateHeal(b)
	local u = b.unit
	local fn = rawget(_G, "UnitGetIncomingHeals")
	local okD, dead = pcall(UnitIsDeadOrGhost, u)
	if not fn or (okD and Bool(dead, false)) then
		b.incAll:SetValue(0)
		b.incMine:SetValue(0)
		b.incText:SetText("")
		return
	end
	local okM, max = pcall(UnitHealthMax, u)
	local okA, all = pcall(fn, u)
	local okP, mine = pcall(fn, u, "player")
	for _, s in ipairs({ b.incAll, b.incMine }) do
		if okM then pcall(s.SetMinMaxValues, s, 0, max) end
	end
	if not pcall(b.incAll.SetValue, b.incAll, okA and all or 0) then b.incAll:SetValue(0) end
	if not pcall(b.incMine.SetValue, b.incMine, okP and mine or 0) then b.incMine:SetValue(0) end
	if okP and type(mine) == "number" and not IsSecret(mine) and mine > 0 then
		b.incText:SetText("+" .. Short(mine))
	else
		b.incText:SetText("")
	end
end
G.UpdateHeal = UpdateHeal

-- Debuff que a SUA classe tira: a barra ganha a cor do tipo (magia,
-- maldição, veneno, doença). Quem diz é o próprio jogo (filtro "HARMFUL|RAID"
-- = os que você consegue tirar), por um quadro de efeitos dele para cada
-- tipo: funciona em combate. Montado uma vez, fora de combate.
local function DispelWatch(b)
	if b.dispel or Locked() then return end
	b.dispel = {}
	local load = (C_AddOns and C_AddOns.LoadAddOn) or rawget(_G, "LoadAddOn")
	if load then pcall(load, "Blizzard_AuraContainer") end
	local holder = CreateFrame("Frame", nil, b.content)
	holder:SetAllPoints(b.health)
	holder:SetFrameLevel(b.health:GetFrameLevel() + 3)
	if holder.EnableMouse then holder:EnableMouse(false) end
	for _, dtype in ipairs(DISPEL_ORDER) do
		local col = DISPEL[dtype]
		local okC, c = pcall(CreateFrame, "AuraContainer", nil, holder, "CustomAuraContainerTemplate")
		if okC and c then
			local ok = pcall(function()
				c:SetAllPoints(holder)
				if c.SetEditModePreviewEnabled then c:SetEditModePreviewEnabled(false) end
				c:SetUnit(b.unit)
				local f = c:AddAuraSlot("d", "HARMFUL|RAID", { candidateFilters = { includeDispelTypes = { [dtype] = true } } })
				f:SetAllPoints(c)
				local bar = CreateFrame("StatusBar", nil, f)
				bar:SetAllPoints(f)
				f:SetApplicationBar(bar, { minApplications = 0, maxApplications = 1 })
				if c.EnableMouse then pcall(c.EnableMouse, c, false) end
				if f.EnableMouse then pcall(f.EnableMouse, f, false) end
				local tint = bar:CreateTexture(nil, "ARTWORK")
				tint:SetAllPoints()
				tint:SetColorTexture(col[1], col[2], col[3], 0.55)
				UI.Border(bar, { col[1], col[2], col[3], 1 }, 0, "OVERLAY")
				UI.Border(bar, { col[1], col[2], col[3], 1 }, 1, "OVERLAY")
				b.dispel[dtype] = c
			end)
			if not ok then pcall(c.Hide, c) end
		end
	end
end
G.DispelWatch = DispelWatch

-- ícone do debuff que você tira: um espaço de efeito do jogo (filtro
-- "HARMFUL|RAID") com uma textura onde o próprio jogo põe o ícone
local function DebuffIcon(b)
	if b.debuffBox or Locked() then return end
	local load = (C_AddOns and C_AddOns.LoadAddOn) or rawget(_G, "LoadAddOn")
	if load then pcall(load, "Blizzard_AuraContainer") end
	local okC, c = pcall(CreateFrame, "AuraContainer", nil, b.content, "CustomAuraContainerTemplate")
	if not (okC and c) then return end
	local ok = pcall(function()
		c:SetSize(14, 14)
		c:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", 2, 2)
		c:SetFrameLevel(b.health:GetFrameLevel() + 6)
		if c.SetEditModePreviewEnabled then c:SetEditModePreviewEnabled(false) end
		c:SetUnit(b.unit)
		local f = c:AddAuraSlot("icon", "HARMFUL|RAID",
			{ candidateFilters = { includeDispelTypes = { Magic = true, Curse = true, Poison = true, Disease = true } } })
		f:SetAllPoints(c)
		local tex = f:CreateTexture(nil, "ARTWORK")
		tex:SetAllPoints()
		tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		f:SetIcon(tex)
		if c.EnableMouse then pcall(c.EnableMouse, c, false) end
		if f.EnableMouse then pcall(f.EnableMouse, f, false) end
	end)
	if not ok then pcall(c.Hide, c) return end
	b.debuffBox = c
	c:SetShown(D().debuffIcon ~= false)
end
G.DebuffIcon = DebuffIcon

-- seus buffs úteis para cura no membro do grupo (Contracorrente, Rejuvenescer, Renovar, Escudo da Terra...):
-- usa "HELPFUL|PLAYER" com maxDuration = 60 (mostra HoTs/escudos/curas de até 60s como Contracorrente,
-- Renovar, Rejuvenescer, Recrescimento, Brotar da Vida, PW: Escudo, Vigília da Luz e ignora buffs longos
-- de 10-60 min como Escudo de Raios/Água, comida e elixires). Se o cliente não aceitar maxDuration, cai
-- para exclusão explícita dos escudos passivos.
local MAX_MY_BUFFS, MY_BUFF_PX = 3, 15
local PASSIVE_SELF_IDS = {
	-- Escudo de Raios (patentes 1-9) e Escudo de Água (patentes 1-9)
	[324] = true, [325] = true, [905] = true, [945] = true, [8134] = true, [10431] = true, [10432] = true, [25469] = true, [25472] = true,
	[52127] = true, [52129] = true, [52131] = true, [52134] = true, [52136] = true, [52138] = true, [24398] = true, [33736] = true, [408510] = true,
	-- Buffs longos de 30 min / 1 h comuns (Fortitude, Intelecto, Marca do Indomado, Fogo Interior)
	[1243] = true, [1244] = true, [1245] = true, [2791] = true, [10937] = true, [10938] = true, [21562] = true, [21564] = true,
	[588] = true, [7128] = true, [602] = true, [1006] = true, [10951] = true, [10952] = true,
	[1126] = true, [5232] = true, [6756] = true, [5234] = true, [8907] = true, [9884] = true, [9885] = true, [21849] = true, [21850] = true,
	[1459] = true, [1460] = true, [1461] = true, [10156] = true, [10157] = true, [23028] = true,
}
local buffDurFmt
local function BuffDurFmt()
	if buffDurFmt ~= nil then return buffDurFmt or nil end
	buffDurFmt = false
	if C_StringUtil and C_StringUtil.CreateNumericRuleFormatter and Enum and Enum.NumericRuleFormatRounding then
		local ok, fm = pcall(function()
			local f = C_StringUtil.CreateNumericRuleFormatter()
			local up = Enum.NumericRuleFormatRounding.Up
			f:SetBreakpoints({
				{ threshold = 0, step = 1, rounding = up, format = "%d" },
				{ threshold = 90, format = "%dm", components = { { div = 60, step = 1, rounding = up } } },
			})
			return f
		end)
		if ok and fm then buffDurFmt = fm end
	end
	return buffDurFmt or nil
end
local function InitMyBuff(ab)
	pcall(function()
		if PixelUtil and PixelUtil.SetSize then PixelUtil.SetSize(ab, MY_BUFF_PX, MY_BUFF_PX) else ab:SetSize(MY_BUFF_PX, MY_BUFF_PX) end
		if ab.EnableMouse then pcall(ab.EnableMouse, ab, false) end
		if ab.SetMouseMotionEnabled then pcall(ab.SetMouseMotionEnabled, ab, false) end
		local icon = ab:CreateTexture(nil, "ARTWORK")
		icon:SetAllPoints()
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		ab:SetIcon(icon)
		if ab.SetCooldown then
			local cd = CreateFrame("Cooldown", nil, ab, "CooldownFrameTemplate")
			cd:SetAllPoints()
			cd:SetDrawEdge(false)
			cd:SetReverse(true)
			if cd.SetHideCountdownNumbers then pcall(cd.SetHideCountdownNumbers, cd, true) end
			pcall(ab.SetCooldown, ab, cd)
		end
		local over = CreateFrame("Frame", nil, ab)
		over:SetAllPoints()
		over:SetFrameLevel(ab:GetFrameLevel() + 4)
		local tm = over:CreateFontString(nil, "OVERLAY")
		tm:SetFont(FONT, 9, "OUTLINE")
		tm:SetPoint("CENTER", 0, 0)
		tm:SetTextColor(1, 1, 1)
		if ab.SetDurationText then
			local fmt = BuffDurFmt()
			if not (fmt and pcall(ab.SetDurationText, ab, tm, { textFormatter = fmt })) then
				pcall(ab.SetDurationText, ab, tm)
			end
		end
		UI.Border(ab, { 0.35, 0.95, 0.45, 0.9 }, 0, "OVERLAY")
	end)
end

local function BuffIcons(b)
	if b.buffBox or Locked() then return end
	local load = (C_AddOns and C_AddOns.LoadAddOn) or rawget(_G, "LoadAddOn")
	if load then pcall(load, "Blizzard_AuraContainer") end
	local okC, c = pcall(CreateFrame, "AuraContainer", nil, b.content, "CustomAuraContainerTemplate")
	if not (okC and c) then return end
	local ok = pcall(function()
		local opts = { initializeFrame = InitMyBuff, candidateFilters = { maxDuration = 60 } }
		if _G.AuraContainerSortMethod then opts.sortMethod = _G.AuraContainerSortMethod.Expiration end
		local added = pcall(c.AddAuraGroup, c, "main", "HELPFUL|PLAYER", opts)
		if not added then
			opts.candidateFilters = { excludeSpellIDs = PASSIVE_SELF_IDS }
			added = pcall(c.AddAuraGroup, c, "main", "HELPFUL|PLAYER", opts)
		end
		if not added then
			opts.candidateFilters = nil
			c:AddAuraGroup("main", "HELPFUL|PLAYER", opts)
		end
		pcall(c.SetAuraGroupMaxFrameCount, c, "main", MAX_MY_BUFFS)
		pcall(c.SetAuraGroupLayout, c, "main", { elementWidth = MY_BUFF_PX, elementHeight = MY_BUFF_PX, elementSpacing = 2, lineSpacing = 2 })
		pcall(c.SetFlowLayoutMaximumLineSize, c, MAX_MY_BUFFS * (MY_BUFF_PX + 2))
		c:SetPoint("BOTTOMRIGHT", b.health, "BOTTOMRIGHT", -2, 2)
		c:SetFrameLevel(b.health:GetFrameLevel() + 6)
		if c.SetFlowLayoutAnchorPoint then pcall(c.SetFlowLayoutAnchorPoint, c, "BOTTOMRIGHT") end
		local flow = AnchorUtil and AnchorUtil.FlowDirection
		if flow and c.SetFlowLayoutGrowthDirection then
			pcall(c.SetFlowLayoutGrowthDirection, c, flow.Left, flow.Up)
		end
		if c.SetEditModePreviewEnabled then pcall(c.SetEditModePreviewEnabled, c, false) end
		if c.EnableMouse then pcall(c.EnableMouse, c, false) end
		c:SetUnit(b.unit)
		local on = D().myBuffs == true
		if c.SetEnabled then pcall(c.SetEnabled, c, on) end
		c:SetShown(on)
	end)
	if not ok then pcall(c.Hide, c) return end
	b.buffBox = c
end
G.BuffIcons = BuffIcons

-- Xamã: seus totens em cada membro do grupo, um ícone por elemento com buff
-- (Terra, Água, Ar; o de Fogo não dá buff). Aceso = a pessoa está com o buff
-- do totem (no alcance); apagado = sem o buff (longe). Quem acende é o próprio
-- jogo (quadro de efeitos), então vale em combate. Os buffs de cada totem são
-- os que a Engenhoca aprendeu no seu personagem (NS.db.totemBuffs, da fileira
-- de totens). Montado fora de combate; em combate só aparece/some.
local TOTEM_SLOTS = { 2, 3, 4 }
local function IsShaman()
	local ok, _, cls = pcall(UnitClass, "player")
	return ok and cls == "SHAMAN"
end
G.IsShaman = IsShaman
local function TotemSet(slot)
	local set, ids = {}, {}
	for sid, sl in pairs(NS.db and NS.db.totemBuffs or {}) do
		if sl == slot then set[sid] = true; ids[#ids + 1] = sid end
	end
	table.sort(ids)
	return set, table.concat(ids, ",")
end
-- canto de baixo à esquerda, colados na borda; o ícone de debuff vem logo depois
-- (o lugar dele só muda fora de combate: o quadro do jogo não deixa mexer em combate)
function G.TotemLayout(b)
	local fs = b.tfs or 11
	local on = not b.raid and D().totems ~= false and IsShaman()
	local function Put(list)
		local k = 0
		for _, f in ipairs(list) do
			if f then
				f:SetSize(fs, fs)
				f:ClearAllPoints()
				f:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", 2 + k * (fs + 2), 2)
				k = k + 1
			end
		end
		return k
	end
	local n = 0
	if b.totems then
		local fr = {}
		for i = 1, #TOTEM_SLOTS do fr[#fr + 1] = b.totems.pips[i] and b.totems.pips[i].f or false end
		n = Put(fr)
	end
	if b.fakeTot then n = math.max(n, Put(b.fakeTot)) end
	local dx = 2 + ((on and n > 0) and (n * (fs + 2) + 2) or 0)
	if b.fakeDebuff then
		b.fakeDebuff:ClearAllPoints()
		b.fakeDebuff:SetPoint("BOTTOMLEFT", b.health, "BOTTOMLEFT", dx, 2)
	end
	if b.debuffBox and not Locked() then
		pcall(b.debuffBox.ClearAllPoints, b.debuffBox)
		pcall(b.debuffBox.SetPoint, b.debuffBox, "BOTTOMLEFT", b.health, "BOTTOMLEFT", dx, 2)
	end
end
local function TotemPips(b)
	if Locked() or not IsShaman() then return end
	local N = NS.Cooldowns and NS.Cooldowns.Native
	if not (N and N.NewSafe and b.content) then return end
	if not b.totems then
		local h = CreateFrame("Frame", nil, b.content)
		h:SetAllPoints(b.health)
		h:SetFrameLevel(b.health:GetFrameLevel() + 6)
		if h.EnableMouse then h:EnableMouse(false) end
		b.totems = { holder = h, pips = {} }
	end
	local T = b.totems
	local made = false
	for i, slot in ipairs(TOTEM_SLOTS) do
		local set, key = TotemSet(slot)
		local p = T.pips[i]
		if key ~= "" then
			if not p then
				local f = CreateFrame("Frame", nil, T.holder)
				f:SetSize(11, 11)
				if f.EnableMouse then f:EnableMouse(false) end
				-- apagado por baixo (sem o buff); o aceso vem por cima, mostrado pelo jogo
				local dim = f:CreateTexture(nil, "ARTWORK")
				dim:SetAllPoints()
				dim:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				dim:SetDesaturated(true)
				dim:SetVertexColor(0.8, 0.45, 0.45)
				dim:SetAlpha(0.55)
				local ns = N.NewSafe(f, "ptotem" .. slot, 1, b.unit, "HELPFUL", { includeSpellIDs = set })
				if ns then
					local lit = ns.bar:CreateTexture(nil, "OVERLAY")
					lit:SetAllPoints(ns.bar)
					lit:SetTexCoord(0.08, 0.92, 0.08, 0.92)
					T.pips[i] = { f = f, dim = dim, lit = lit, s = ns, key = key, slot = slot }
					f:SetAlpha(0)
					made = true
				else
					f:Hide()
				end
			elseif p.key ~= key and N.SetCand(p.s, { includeSpellIDs = set }) then
				p.key = key
			end
		end
	end
	if made then G.TotemLayout(b) end
end
-- o totem deste elemento põe buff? (pelo nome: "Força da Terra" em "Totem de Força da Terra")
local buffNames = {}
local function TotemGivesBuff(slot, tn)
	if type(tn) ~= "string" or IsSecret(tn) then return true end -- (nome escondido: mostra)
	local getName = (C_Spell and C_Spell.GetSpellName) or rawget(_G, "GetSpellInfo")
	for sid, sl in pairs(NS.db and NS.db.totemBuffs or {}) do
		if sl == slot then
			local n = buffNames[sid]
			if n == nil and getName then
				local ok, v = pcall(getName, sid)
				n = (ok and type(v) == "string" and not IsSecret(v)) and v or false
				buffNames[sid] = n
			end
			if n and #n >= 4 and tn:find(n, 1, true) then return true end
		end
	end
	return false
end
-- totem no chão (e com buff) = aparece; sem totem = some
function G.UpdateTotems()
	if not (NS.db and IsShaman()) then return end
	local on = D().totems ~= false
	-- (o jogo diz "tem" até para espaço de totem vazio: o totem de verdade é o que tem
	-- duração. Em combate a duração vem escondida: pergunta se ela é zero, e o jogo decide)
	local st = {}
	for _, slot in ipairs(TOTEM_SLOTS) do
		local ok, have, tn, _, dur, icon = pcall(GetTotemInfo, slot)
		local s = { ok = ok, icon = icon }
		if ok and type(dur) == "number" and not IsSecret(dur) and not IsSecret(have) then
			s.active = (have and dur > 0) and true or false
		else
			local okD, d = pcall(GetTotemDuration, slot)
			if okD and d == nil then
				s.active = false
			elseif okD and d then
				local okZ, zero = pcall(d.IsZero, d)
				if okZ and IsSecret(zero) then s.zero = zero
				elseif okZ and zero ~= nil then s.active = not zero
				else s.active = true end
			else
				s.active = ok and have and not IsSecret(have) and true or false
			end
		end
		s.buff = (s.active ~= false) and TotemGivesBuff(slot, tn)
		st[slot] = s
	end
	for _, b in ipairs(buttons) do
		if not Locked() then pcall(TotemPips, b) end
		local T = b.totems
		if T then
			T.holder:SetShown(on)
			for _, p in pairs(T.pips) do
				local s = st[p.slot]
				if s.ok and s.icon ~= nil then
					pcall(p.dim.SetTexture, p.dim, s.icon)
					pcall(p.lit.SetTexture, p.lit, s.icon)
				end
				if not (s.ok and s.buff) or s.active == false then
					p.f:SetAlpha(0)
				elseif s.zero ~= nil then
					if not pcall(p.f.SetAlphaFromBoolean, p.f, s.zero, 0, 1) then p.f:SetAlpha(1) end
				else
					p.f:SetAlpha(1)
				end
			end
		end
	end
end

-- mana só de quem usa mana (tipo secreto ou desconhecido = mostra)
local function UpdatePower(b)
	local u = b.unit
	if b.raid and not NS.db.raid.mana then
		if b.hasMana then LayoutBars(b, false) end
		return
	end
	local ok, pt = pcall(UnitPowerType, u)
	local known = ok and type(pt) == "number" and not IsSecret(pt)
	local mana = not (known and pt ~= 0)
	if mana ~= b.hasMana then LayoutBars(b, mana) end
	if not mana then return end
	local ok1, cur = pcall(UnitPower, u)
	local ok2, max = pcall(UnitPowerMax, u)
	if ok1 and ok2 then
		pcall(b.power.SetMinMaxValues, b.power, 0, max)
		pcall(b.power.SetValue, b.power, cur)
	end
end

local function UpdateTarget(b)
	local ok, v = pcall(UnitIsUnit, b.unit, "target")
	local f = b.targetFrame
	if not ok then f:Hide() return end
	if IsSecret(v) then
		if f.SetAlphaFromBoolean and pcall(f.SetAlphaFromBoolean, f, v, 1, 0) then f:Show() else f:Hide() end
	else
		f:SetAlpha(1)
		f:SetShown(v and true or false)
	end
end

-- quem está com a ameaça dos monstros (2 = puxando, 3 = segurando).
-- Se o jogo esconder o número, usa o "está segurando o SEU alvo?" (o jogo
-- deixa acender por sim/não secreto, sem a Engenhoca saber a resposta)
local function UpdateThreat(b)
	local f = b.aggroFrame
	if not f then return end
	if not D().aggro then f:Hide() return end
	local ok, st = pcall(UnitThreatSituation, b.unit)
	if ok and st ~= nil and not IsSecret(st) then
		f:SetAlpha(1)
		f:SetShown(type(st) == "number" and st >= 2)
		return
	end
	if ok and st ~= nil then
		local ok2, tanking = pcall(UnitDetailedThreatSituation, b.unit, "target")
		if ok2 and tanking ~= nil and f.SetAlphaFromBoolean and pcall(f.SetAlphaFromBoolean, f, tanking, 1, 0) then
			f:Show()
			return
		end
	end
	f:Hide()
end
G.UpdateThreat = UpdateThreat

local function UpdateRange(b)
	local c = b.content
	local u = b.unit
	if u == "player" then c:SetAlpha(1) return end
	local ok, inRange, checked = pcall(UnitInRange, u)
	if not ok then c:SetAlpha(1) return end
	-- "checked" falso = o jogo não sabe (outra zona): não apaga
	if not IsSecret(checked) and checked == false then c:SetAlpha(1) return end
	if IsSecret(inRange) then
		if not (c.SetAlphaFromBoolean and pcall(c.SetAlphaFromBoolean, c, inRange, 1, RANGE_ALPHA)) then c:SetAlpha(1) end
	else
		c:SetAlpha(inRange and 1 or RANGE_ALPHA)
	end
end
G.UpdateRange = UpdateRange

local function UpdateButton(b)
	if not b.unit then return end
	pcall(UpdateName, b)
	pcall(UpdateHealth, b)
	pcall(UpdatePower, b)
	pcall(UpdateTarget, b)
	pcall(UpdateRange, b)
	pcall(UpdateHeal, b)
	pcall(UpdateThreat, b)
end
G.UpdateButton = UpdateButton

------------------------------------------------------------------------
-- Quadros seguros (cliques); só mudam fora de combate
------------------------------------------------------------------------
local function Size()
	local d = D()
	return Clamp(d.width, 70, 200), Clamp(d.height, 24, 70)
end

-- espaço entre os quadros (0 a 20)
local function Gap() return Clamp(D().gap == nil and 4 or D().gap, 0, 20) end
G.Gap = Gap

-- lugar padrão: no meio, logo abaixo dos quadros do jogador e do alvo
-- (com o ajuste de posição dos quadros ligado, 70 px abaixo da altura
-- deles; senão -265, a faixa que o usuário mostrou no print)
function G.DefaultPos()
	local f = NS.db and NS.db.frames
	if f and f.pos and f.pos.on and type(f.pos.y) == "number" then return 0, f.pos.y - 70 end
	return 0, -265
end

local function Pos()
	local p = D().pos
	if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then return p.x, p.y end
	return G.DefaultPos()
end

-- botão seguro de uma pessoa (usado no grupo e na raide)
local function BaseButton(name, parent, unit, raid)
	local b = CreateFrame("Button", name, parent, "SecureUnitButtonTemplate")
	b:RegisterForClicks("AnyUp")
	b:SetAttribute("useOnKeyDown", false) -- (o cliente age no "apertar"; sem isto o clique não faz nada)
	b:SetAttribute("unit", unit)
	b:SetAttribute("*type1", "target")
	b:SetAttribute("*type2", "togglemenu")
	b.unit, b.raid = unit, raid
	BuildVisual(b)
	LayoutBars(b, true)
	b:SetScript("OnEnter", function(self)
		if not GameTooltip_SetDefaultAnchor then return end
		GameTooltip_SetDefaultAnchor(GameTooltip, self)
		pcall(GameTooltip.SetUnit, GameTooltip, self.unit)
		-- nível dos itens (o que a inspeção do Histórico viu)
		local il = G.IlvlOf(self.unit)
		if il then GameTooltip:AddLine(string.format(L.PARTY_ILVL, il), 1, 0.82, 0.3) end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- só aparece quando a pessoa existe (o jogo decide, também em combate)
	if RegisterUnitWatch then pcall(RegisterUnitWatch, b) end
	return b
end

local function NewButton(i)
	local b = BaseButton("EngenhocaPartyButton" .. i, anchor, UNITS[i])
	pcall(DispelWatch, b)
	pcall(DebuffIcon, b)
	pcall(BuffIcons, b)
	return b
end

-- os cliques da aba Cliques valem nos nossos botões também
local function ShareClicks()
	if not NS.Clicks then return end
	local list = {}
	for _, b in ipairs(buttons) do list[#list + 1] = b end
	for _, b in ipairs(G.Raid and G.Raid.buttons or {}) do list[#list + 1] = b end
	NS.Clicks.extraFrames = list
	if NS.Clicks.Apply then NS.Clicks.Apply() end
end


-- nível dos itens de alguém do grupo: o seu, o do jogo; dos outros, o que a
-- inspeção do Histórico guardou (masmorra de agora ou a mais recente com ele)
function G.IlvlOf(unit)
	if unit == "player" and GetAverageItemLevel then
		local ok, _, eq = pcall(GetAverageItemLevel)
		if ok and type(eq) == "number" and not IsSecret(eq) and eq > 0 then return math.floor(eq + 0.5) end
	end
	local key = NS.FullName and NS.FullName(unit)
	local H = NS.Historico
	if not (key and H) then return nil end
	local runs = {}
	if H.Current and H.Current() then runs[1] = H.Current() end
	for _, r in ipairs(H.Runs and H.Runs() or {}) do runs[#runs + 1] = r end
	for i = 1, math.min(#runs, 6) do
		local p = runs[i].players and runs[i].players[key]
		if p and tonumber(p.ilvl) and p.ilvl > 0 then return math.floor(p.ilvl + 0.5) end
	end
	return nil
end

-- a ordem dos quadros: tank, cura, dano, sem função; empate = ordem do grupo
-- (você primeiro). Quem não está no grupo vai para o fim.
local function Order(roleOf, exists)
	local list = {}
	for i = 1, #UNITS do
		local here = exists(i)
		local r = here and roleOf(i) or nil
		list[#list + 1] = { i = i, here = here, rank = here and (ROLE_RANK[r] or 4) or 9 }
	end
	table.sort(list, function(a, b)
		if a.rank ~= b.rank then return a.rank < b.rank end
		return a.i < b.i
	end)
	local slot = {}
	for pos, e in ipairs(list) do slot[e.i] = pos end
	return slot
end
G.Order = Order

local function Build()
	if anchor or Locked() then return anchor ~= nil end
	anchor = CreateFrame("Frame", "EngenhocaPartyFrame", UIParent, "SecureHandlerStateTemplate")
	anchor:SetFrameStrata("MEDIUM")
	for i = 1, #UNITS do buttons[i] = NewButton(i) end
	ShareClicks()
	return true
end

-- especialização atual é de cura? (true / false / nil = não dá para saber)
local function HealSpecIndexes()
	if not (GetNumSpecializations and GetSpecializationInfo) then return nil end
	local okN, n = pcall(GetNumSpecializations)
	if not (okN and type(n) == "number" and n > 0) then return nil end
	local list = {}
	for i = 1, n do
		local role
		if GetSpecializationRole then
			local okR, r = pcall(GetSpecializationRole, i)
			if okR and type(r) == "string" then role = r end
		end
		local okI, id = pcall(GetSpecializationInfo, i)
		if role == "HEALER" or (role == nil and okI and HEAL_SPECS[id]) then list[#list + 1] = i end
	end
	return list
end
G.HealSpecIndexes = HealSpecIndexes

-- condição de macro dos nossos quadros (o jogo decide sozinho em combate)
function G.Condition()
	local d = D()
	if d.kind ~= "tio" then return "hide" end
	-- sempre: até sozinho (em raide ficam os do jogo)
	if d.when == "always" then return "[group:raid] hide; show" end
	if d.when == "heal" then
		-- (a árvore de talentos não muda em combate: decide aqui, fora dele)
		if not G.IsHealerNow() then return "hide" end
		return "[group:party,nogroup:raid] show; hide"
	end
	return "[group:party,nogroup:raid] show; hide"
end

-- você está de cura agora? No Forever as especializações são as três árvores
-- clássicas: vale a árvore com mais pontos (a mesma conta do "Auto" das
-- Melhorias); sem ela, a especialização que o jogo diz
function G.IsHealerNow()
	local up = NS.Upgrades
	-- só confia na árvore quando ela foi lida: sem ela o "Auto" chutava a primeira
	-- função da classe (xamã = elemental) e escondia os quadros de quem é cura
	if up and up.AutoRole and up.TreeKnown and up.TreeKnown() then
		local ok, r = pcall(up.AutoRole)
		if ok and type(r) == "string" then return r == "healer" end
	end
	local list = HealSpecIndexes()
	if not list then return true end
	local okS, cur = pcall(GetSpecialization)
	if not (okS and type(cur) == "number") then return true end
	for _, i in ipairs(list) do
		if i == cur then return true end
	end
	return false
end

-- "caixa" que o próprio jogo esconde em combate (condição de macro: vale
-- na luta, quando addon nenhum pode mexer em quadro)
local combatBox
local function CombatBox()
	if combatBox then return combatBox end
	combatBox = CreateFrame("Frame", "EngenhocaGamePartyBox", UIParent, "SecureHandlerStateTemplate")
	combatBox:SetAllPoints(UIParent)
	if RegisterStateDriver then RegisterStateDriver(combatBox, "visibility", "[combat] hide; show") end
	return combatBox
end
G.CombatBox = CombatBox

-- quadros de grupo do jogo: "hide" (saem: pai escondido), "combat" (dentro da
-- caixa que some em combate) ou nil (voltam ao pai de antes); só fora de combate
local function Stash(f, mode)
	if not f then return end
	if not hider then
		hider = CreateFrame("Frame")
		hider:Hide()
	end
	local want = (mode == "hide" and hider) or (mode == "combat" and CombatBox()) or nil
	local cur = f:GetParent()
	if want then
		if cur == want then return end
		if cur ~= hider and cur ~= combatBox then f.engenhocaParent = cur end
		pcall(f.SetParent, f, want)
	elseif (cur == hider or (combatBox and cur == combatBox)) and f.engenhocaParent then
		pcall(f.SetParent, f, f.engenhocaParent)
		f.engenhocaParent = nil
	end
end
G.Stash = Stash

local function GameFramesMode()
	local d = D()
	local m = d.gameFrames
	if m == "hide" or m == "combat" or m == "keep" then return m end
	if d.gameCombat then return "combat" end
	if d.keepGame then return "keep" end
	return "hide"
end

local function GameFrames(oursActive)
	local m = GameFramesMode()
	local eff
	if oursActive then
		eff = (m == "hide" and "hide") or (m == "combat" and "combat") or nil
	else
		eff = (m == "combat" and "combat") or nil
	end
	Stash(_G.PartyFrame, eff)
	Stash(_G.CompactPartyFrame, eff)
	for i = 1, 4 do Stash(_G["PartyMemberFrame" .. i], eff) end
	-- o painel do grupo na borda esquerda (marcadores, conferir prontidão): some em combate se escolhido
	Stash(_G.CompactRaidFrameManager, m == "combat" and "combat" or nil)
end

local function PresentCount()
	if mover and mover:IsShown() then return #UNITS end
	if IsInGroup and IsInGroup() then
		local n = GetNumSubgroupMembers and GetNumSubgroupMembers() or 0
		return math.min(#UNITS, math.max(1, n + 1))
	end
	return 1
end

function G.RefreshStyle()
	if not NS.db then return end
	for _, b in ipairs(buttons) do ApplyStyle(b) end
	for _, b in ipairs(demo) do ApplyStyle(b) end
	for _, b in ipairs(G.Raid and G.Raid.buttons or {}) do ApplyStyle(b) end
end

-- onde está a fileira de quadros (horizontal) agora: esquerda, direita, topo, em
-- coordenadas do centro da tela (o Quadros.lua sobe as suas peças para não cobrir)
function G.RowRect()
	if not NS.db or IsVert() then return nil end
	local frames = {}
	if demo[1] and demo[1]:IsShown() and not demo.game then
		frames = demo
	elseif anchor and anchor:IsVisible() and D().kind == "tio" then
		frames = { anchor }
	end
	local l, r, t
	local us = UIParent:GetEffectiveScale() or 1
	for _, f in ipairs(frames) do
		local k = (f:GetEffectiveScale() or us) / us
		local fl, fr, ft = f:GetLeft(), f:GetRight(), f:GetTop()
		if type(fl) == "number" and type(fr) == "number" and type(ft) == "number" then
			l = math.min(l or fl * k, fl * k)
			r = math.max(r or fr * k, fr * k)
			t = math.max(t or ft * k, ft * k)
		end
	end
	if not l then return nil end
	local cw, ch = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
	return l - cw, r - cw, t - ch
end

function G.IsDockable()
	if not NS.db then return false end
	local d = D()
	if d.kind ~= "tio" or IsVert() then return false end
	local inRaid = IsInRaid and IsInRaid()
	if inRaid then return false end
	-- "Mostrar de mentira": pede o lugar de um grupo cheio, para ver como fica de verdade
	local fake = demo[1] ~= nil and demo[1]:IsShown() and not demo.game
	local shown = fake
	if fake then
		-- (já mostrando)
	elseif d.when == "always" then
		shown = true
	elseif d.when == "heal" then
		shown = G.IsHealerNow() and (IsInGroup and IsInGroup() or false)
	else
		shown = IsInGroup and IsInGroup() or false
	end
	if not shown then return false end
	local w, h = Size()
	local gap = Gap()
	local count = fake and #UNITS or PresentCount()
	return true, anchor, h, count * w + (count - 1) * gap
end

local byUnit = {}
function G.Layout()
	if not NS.db then return end
	if Locked() then
		pending = true
		return
	end
	pending = false
	local d = D()
	local ours = d.kind == "tio"
	GameFrames(ours and (d.when ~= "heal" or G.IsHealerNow()))
	if not ours and not anchor then
		if NS.Orbs and NS.Orbs.OnPartyChanged then NS.Orbs.OnPartyChanged() end
		return
	end
	if not Build() then return end
	local w, h = Size()
	local vert = IsVert()
	local gap = Gap()
	local count = PresentCount()
	if vert then
		anchor:SetSize(w, count * h + (count - 1) * gap)
	else
		anchor:SetSize(count * w + (count - 1) * gap, h)
	end
	local dx, dy
	if NS.Orbs and NS.Orbs.PartyDockPos then dx, dy = NS.Orbs.PartyDockPos() end
	anchor:ClearAllPoints()
	if dx and dy and not vert then
		anchor:SetPoint("BOTTOM", UIParent, "BOTTOM", dx, dy)
	else
		local x, y = Pos()
		anchor:SetPoint("CENTER", UIParent, "CENTER", x, y)
	end
	local slot = Order(function(i) return RoleOf(UNITS[i]) end, function(i)
		if i == 1 then return true end
		local ok, e = pcall(UnitExists, UNITS[i])
		return ok and Bool(e, true)
	end)
	for i, b in ipairs(buttons) do
		b:SetSize(w, h)
		b:ClearAllPoints()
		local idx = (slot[i] or i) - 1
		if vert then
			b:SetPoint("TOPLEFT", anchor, "TOPLEFT", 0, -idx * (h + gap))
		else
			b:SetPoint("TOPLEFT", anchor, "TOPLEFT", idx * (w + gap), 0)
		end
		ApplyStyle(b)
		Fonts(b, h)
	end
	if RegisterStateDriver then RegisterStateDriver(anchor, "visibility", G.Condition()) end
	wipe(byUnit)
	for _, b in ipairs(buttons) do
		if b.unit then byUnit[b.unit] = b end
		pcall(DebuffIcon, b)
		if b.debuffBox then b.debuffBox:SetShown(D().debuffIcon ~= false) end
		pcall(BuffIcons, b)
		if b.buffBox then
			local on = D().myBuffs == true
			if b.buffBox.SetEnabled then pcall(b.buffBox.SetEnabled, b.buffBox, on) end
			b.buffBox:SetShown(on)
		end
		UpdateButton(b)
		pcall(G.TotemLayout, b)
	end
	pcall(G.UpdateTotems)
	if G.PlaceMover then G.PlaceMover() end
	if NS.Orbs and NS.Orbs.OnPartyChanged then NS.Orbs.OnPartyChanged() end
	if NS.UF and NS.UF.Reflow then pcall(NS.UF.Reflow) end
end
G.IsPending = function() return pending end

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER",
	"UNIT_NAME_UPDATE", "UNIT_CONNECTION", "UNIT_FLAGS", "UNIT_LEVEL", "PLAYER_TARGET_CHANGED", "GROUP_ROSTER_UPDATE",
	"PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_SPECIALIZATION_CHANGED", "UNIT_IN_RANGE_UPDATE",
	"UNIT_HEAL_PREDICTION", "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM",
	"UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "PLAYER_REGEN_DISABLED",
	"TRAIT_CONFIG_UPDATED", "PLAYER_TALENT_UPDATE", "CHARACTER_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED",
	"PLAYER_TOTEM_UPDATE" }) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, unit)
	-- talentos mudaram: a árvore com mais pontos pode ter mudado ("só curando")
	if event == "TRAIT_CONFIG_UPDATED" or event == "PLAYER_TALENT_UPDATE" or event == "CHARACTER_POINTS_CHANGED"
		or event == "ACTIVE_TALENT_GROUP_CHANGED" then
		if NS.Upgrades and NS.Upgrades.ResetTree then NS.Upgrades.ResetTree() end
		if NS.db then G.Layout() end
		return
	end
	if not (NS.db and anchor) then
		if NS.db and event == "PLAYER_REGEN_ENABLED" and pending then G.Layout() end
		return
	end
	if event == "PLAYER_TOTEM_UPDATE" then
		pcall(G.UpdateTotems)
		return
	end
	if event == "PLAYER_REGEN_ENABLED" then
		if pending then G.Layout() else pcall(G.UpdateTotems) end
		return
	end
	if event == "PLAYER_SPECIALIZATION_CHANGED" then
		if NS.Upgrades and NS.Upgrades.ResetTree then NS.Upgrades.ResetTree() end
		G.Layout() -- (a condição "só curando" muda; em combate espera)
		return
	end
	if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" or event == "ROLE_CHANGED_INFORM"
		or event == "PLAYER_ENTERING_WORLD" then
		G.Layout() -- (reordena: tank, cura, dano; em combate espera)
		-- ao entrar, os talentos chegam um pouco depois: confere o "só curando" de novo
		if event == "PLAYER_ENTERING_WORLD" and D().when == "heal" and C_Timer then
			C_Timer.After(3, function()
				if NS.Upgrades and NS.Upgrades.ResetTree then NS.Upgrades.ResetTree() end
				G.Layout()
			end)
		end
		return
	end
	if not anchor:IsShown() then return end
	if event == "PLAYER_TARGET_CHANGED" then
		for _, b in ipairs(buttons) do UpdateButton(b) end
		return
	end
	-- ameaça mudou (o aviso pode vir do monstro, não da pessoa): confere todos
	-- (vem de cada monstro, centenas por segundo num grupo grande: junta numa vez a cada 0,1 s)
	if event == "UNIT_THREAT_SITUATION_UPDATE" or event == "UNIT_THREAT_LIST_UPDATE" or event == "PLAYER_REGEN_DISABLED" then
		if G.threatQ then return end
		G.threatQ = true
		local function Run()
			G.threatQ = nil
			for _, b in ipairs(buttons) do pcall(UpdateThreat, b) end
		end
		if C_Timer and C_Timer.After then C_Timer.After(0.1, Run) else Run() end
		return
	end
	local b = (type(unit) == "string" and not (issecretvalue and issecretvalue(unit))) and byUnit[unit] or nil
	if not b then return end
	-- só a parte que mudou (antes redesenhava o quadro inteiro a cada aviso)
	if event == "UNIT_HEAL_PREDICTION" then pcall(UpdateHeal, b)
	elseif event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
		pcall(UpdateHealth, b)
		pcall(UpdateHeal, b)
	elseif event == "UNIT_POWER_UPDATE" or event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
		pcall(UpdatePower, b)
	elseif event == "UNIT_IN_RANGE_UPDATE" then
		pcall(UpdateRange, b)
	else
		UpdateButton(b)
	end
end)

-- alcance: o jogo não avisa sempre; confere duas vezes por segundo
local acc = 0
ev:SetScript("OnUpdate", function(_, e)
	acc = acc + e
	if acc < 0.5 then return end
	acc = 0
	if not anchor or not anchor:IsShown() then return end
	for _, b in ipairs(buttons) do
		if b:IsShown() then
			pcall(UpdateRange, b)
			pcall(UpdateThreat, b)
		end
	end
end)

------------------------------------------------------------------------
-- Arrastar (com "Travar posição" desligado e a aba aberta) e "de mentira"
------------------------------------------------------------------------
local pageOpen = false
local function DemoShown()
	return demo[1] ~= nil and demo[1]:IsShown()
end

function G.PlaceMover()
	if not mover then return end
	local w, h = Size()
	local x, y = Pos()
	local gap = Gap()
	mover:ClearAllPoints()
	if IsVert() then
		mover:SetSize(w + 8, #UNITS * h + (#UNITS - 1) * gap + 8)
	else
		mover:SetSize(#UNITS * w + (#UNITS - 1) * gap + 8, h + 8)
	end
	mover:SetPoint("CENTER", UIParent, "CENTER", x, y)
	-- (mover agora é pelo modo de edição: a moldura antiga não aparece)
	local show = false
	mover:SetShown(show and true or false)
end

local function BuildMover()
	if mover then return end
	mover = CreateFrame("Frame", "EngenhocaPartyMover", UIParent)
	mover:SetFrameStrata("HIGH")
	mover:SetMovable(true)
	mover:EnableMouse(true)
	mover:RegisterForDrag("LeftButton")
	mover:SetClampedToScreen(true)
	UI.Box(mover, C.gold, { 0, 0, 0, 0.15 })
	local tip = UI.Label(mover, L.PARTY_DRAG, "GameFontHighlightSmall", C.gold)
	tip:SetPoint("BOTTOM", mover, "TOP", 0, 3)
	mover:SetScript("OnDragStart", function(self)
		if Locked() or NS.db.button.locked then return end
		self:StartMoving()
	end)
	mover:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local cx, cy = self:GetCenter()
		local ux, uy = UIParent:GetCenter()
		if cx and ux then
			D().pos = { x = math.floor(cx - ux + 0.5), y = math.floor(cy - uy + 0.5) }
		end
		G.Layout()
		for i, f in ipairs(demo) do
			if f:IsShown() then G.PlaceDemo() break end
		end
	end)
	mover:Hide()
end

-- quadros "de mentira" (não seguros): mostram como fica, mesmo fora de grupo
local FAKE = {
	{ hp = 1.00, cls = nil, mana = true },
	{ hp = 0.72, cls = "WARRIOR", mana = false, name = "Grommash Brado", dispel = "Magic", role = "TANK", max = 4120,
		debuff = "Interface\\Icons\\Spell_Frost_FrostNova" },
	{ hp = 0.38, cls = "PRIEST", mana = true, name = "Liria Luz", inc = 0.22, incAll = 0.32, role = "HEALER", max = 2680, lvl = -3 },
	{ hp = 0.90, cls = "ROGUE", mana = false, name = "Vexis Sombra", far = true, role = "DAMAGER", max = 3010 },
	{ hp = 0, cls = "MAGE", mana = true, name = "Aldren Gelo", dead = true, role = "DAMAGER", max = 2450 },
}
-- lugar de cada um dos de mentira (você entra pela sua função)
local function FakeSlots()
	return Order(function(i) return i == 1 and RoleOf("player") or FAKE[i].role end, function() return true end)
end

-- Um quadro de mentira no jeito escolhido:
--   do jogo    = estilo raide do jogo: verde, só o nome (sem %), sem mana;
--   da Engenhoca = cor da classe, % de vida, mana só de quem usa.
local GAME_GREEN = { 0.0, 0.78, 0.0 }
local function PaintFake(f, fk, i, game)
	LayoutBars(f, (not game) and fk.mana)
	f.health:SetValue(fk.hp)
	f.power:SetValue(0.6)
	local cls = fk.cls
	if i == 1 then
		local ok, _, c = pcall(UnitClass, "player")
		cls = ok and c or "SHAMAN"
	end
	local cc = cls and RAID_CLASS_COLORS and RAID_CLASS_COLORS[cls]
	SetClassIcon(f, (not game) and cls or nil)
	SetRoleIcon(f, (not game) and (i == 1 and RoleOf("player") or fk.role) or nil)
	f.hpText:ClearAllPoints()
	if fk.dead then
		f.health:SetStatusBarColor(DEAD[1], DEAD[2], DEAD[3])
		f.hpText:SetText(L.PARTY_DEAD)
	elseif game then
		f.health:SetStatusBarColor(GAME_GREEN[1], GAME_GREEN[2], GAME_GREEN[3])
		f.hpText:SetText("")
	else
		local r, g, b = HealthColor(nil, cls)
		f.health:SetStatusBarColor(r, g, b)
		local pct = math.floor(fk.hp * 100 + 0.5)
		local max = fk.max or (UnitHealthMax and UnitHealthMax("player")) or 3000
		if type(max) ~= "number" or IsSecret(max) then max = 3000 end
		local num = Short(max * fk.hp)
		local mode = (f.raid and NS.db.raid.hpMode) or D().hpMode or "pct"
		f.hpText:SetText(mode == "num" and num or (mode == "both" and (pct .. "%  ·  " .. num) or (pct .. "%")))
	end
	f.hpText:SetPoint("CENTER", f.health, "CENTER", 0, -2)
	f.content:SetAlpha(fk.far and RANGE_ALPHA or 1)
	f.targetFrame:SetShown(i == 3)
	-- o tanque do exemplo está com a ameaça (contorno vermelho)
	if f.aggroFrame then f.aggroFrame:SetShown(not game and D().aggro and fk.role == "TANK" and not fk.dead) end
	-- cura chegando e debuff que você tira (só no jeito da Engenhoca)
	local ours = not game and not fk.dead
	f.incMine:SetValue(ours and fk.inc or 0)
	f.incAll:SetValue(ours and (fk.incAll or fk.inc) or 0)
	f.incText:SetText((ours and fk.inc) and ("+" .. math.floor(fk.inc * 100 + 0.5) .. "%") or "")
	if f.fakeDebuff then
		local show = ours and fk.debuff and D().debuffIcon ~= false
		if show then f.fakeDebuff:SetTexture(fk.debuff) end
		f.fakeDebuff:SetShown(show and true or false)
	end
	if f.fakeBuff then
		f.fakeBuff:SetShown(ours and (fk.role == "TANK" or i == 1) and D().myBuffs == true or false)
	end
	if f.fakeTot then
		-- exemplo: todos com Terra e Água; o 4º longe do totem de Ar (apagado)
		local tot = ours and not f.raid and IsShaman() and D().totems ~= false
		for k, tx in ipairs(f.fakeTot) do
			tx:SetShown(tot and true or false)
			local far = (i == 4 and k == 3)
			tx:SetDesaturated(far)
			if far then tx:SetVertexColor(0.8, 0.45, 0.45) else tx:SetVertexColor(1, 1, 1) end
			tx:SetAlpha(far and 0.55 or 1)
		end
		pcall(G.TotemLayout, f)
	end
	local dc = ours and fk.dispel and DISPEL[fk.dispel]
	if dc then
		f.fakeDispel.tint:SetColorTexture(dc[1], dc[2], dc[3], 0.55)
		f.fakeDispel:Show()
	else
		f.fakeDispel:Hide()
	end
end

-- onde o jogo põe os quadros de grupo dele (se der para saber)
local function GameSpot()
	local f = _G.CompactPartyFrame or _G.PartyFrame
	if f and f.GetLeft then
		local ok, l, t = pcall(function() return f:GetLeft(), f:GetTop() end)
		if ok and type(l) == "number" and type(t) == "number" and not IsSecret(l) then
			return "BOTTOMLEFT", l, t
		end
	end
	return "LEFT", 30, 120
end

function G.PlaceDemo()
	if demo.game then
		-- do jogo: um embaixo do outro, no lugar e no tamanho padrão do jogo
		local rel, x, y = GameSpot()
		for i, f in ipairs(demo) do
			f:SetSize(72, 36)
			f:ClearAllPoints()
			f:SetPoint("TOPLEFT", UIParent, rel, x, y - (i - 1) * 38)
		end
		return
	end
	local w, h = Size()
	local x, y = Pos()
	local vert = IsVert()
	local gap = Gap()
	local totalW = vert and w or (#UNITS * w + (#UNITS - 1) * gap)
	local totalH = vert and (#UNITS * h + (#UNITS - 1) * gap) or h
	local dx, dy
	if NS.Orbs and NS.Orbs.PartyDockPos then dx, dy = NS.Orbs.PartyDockPos() end
	local slot = FakeSlots()
	for i, f in ipairs(demo) do
		f:SetSize(w, h)
		f:ClearAllPoints()
		local idx = (slot[i] or i) - 1
		if vert then
			f:SetPoint("TOPLEFT", UIParent, "CENTER", x - totalW / 2, y + totalH / 2 - idx * (h + gap))
		elseif dx and dy then
			-- (com um Modelo ligado, no mesmo lugar dos de verdade: em cima do deck)
			f:SetPoint("TOPLEFT", UIParent, "BOTTOM", dx - totalW / 2 + idx * (w + gap), dy + h)
		else
			f:SetPoint("TOPLEFT", UIParent, "CENTER", x - totalW / 2 + idx * (w + gap), y + totalH / 2)
		end
		ApplyStyle(f)
		Fonts(f, h)
	end
end

function G.ShowDemo()
	if not NS.db then return end
	demo.game = D().kind ~= "tio"
	for i, fk in ipairs(FAKE) do
		local f = demo[i]
		if not f then
			f = CreateFrame("Frame", nil, UIParent)
			f:SetFrameStrata("DIALOG")
			BuildVisual(f)
			demo[i] = f
		end
		local game = D().kind ~= "tio"
		PaintFake(f, fk, i, game)
		local mine = (UnitLevel and UnitLevel("player")) or 50
		local lvlTag = game and "" or LevelTag(fk.lvl and (mine + fk.lvl) or mine)
		local nm = i == 1 and ((NS.FullName and NS.FullName("player")) or UnitName("player") or "") or fk.name
		f.name:SetText(lvlTag .. (game and (nm:match("^(%S+)") or nm) or NameText(nm)))
		if game then f.name:SetFont(FONT, 10, "OUTLINE") end
		f:Show()
	end
	-- o Modelo abre espaço para 5 (e o resto da tela se ajeita, como num grupo cheio)
	if NS.Orbs and NS.Orbs.Layout then pcall(NS.Orbs.Layout) end
	G.PlaceDemo()
	BuildMover()
	G.PlaceMover()
	if NS.UF and NS.UF.Reflow then pcall(NS.UF.Reflow) end
	local untilT = GetTime() + 8
	demo.untilT = untilT
	if C_Timer and C_Timer.After then
		C_Timer.After(8, function()
			if demo.untilT ~= untilT then return end
			for _, f in ipairs(demo) do f:Hide() end
			G.PlaceMover()
			if NS.Orbs and NS.Orbs.Layout then pcall(NS.Orbs.Layout) end
			if NS.UF and NS.UF.Reflow then pcall(NS.UF.Reflow) end
		end)
	end
end

function G.ResetPos()
	D().pos = nil
	D().gap = 4
	G.Layout()
	if DemoShown() then G.PlaceDemo() end
end

-- peça do modo de edição: a fileira dos 5 quadros
if NS.Movers then
	NS.Movers.Register({
		key = "party", name = L.MV_PARTY, order = 60,
		active = function() return D().kind == "tio" end,
		size = function()
			local w, h = Size()
			local gap = Gap()
			if IsVert() then return w, #UNITS * h + (#UNITS - 1) * gap end
			return #UNITS * w + (#UNITS - 1) * gap, h
		end,
		get = function()
			local M = NS.Movers
			local dx, dy
			if M and M.Dock then dx, dy = M.Dock("PartyDockPos") end
			if dx and dy and not IsVert() then
				local _, h = Size()
				return dx, -(UIParent:GetHeight() or 768) / 2 + dy + h / 2
			end
			return Pos()
		end,
		set = function(x, y)
			local freed = NS.Movers and NS.Movers.Release and NS.Movers.Release("party", "PartyDockPos")
			D().pos = { x = x, y = y }
			if freed and NS.Orbs and NS.Orbs.Layout then NS.Orbs.Layout() end
			G.Layout()
			if DemoShown() then G.PlaceDemo() end
		end,
		reset = function()
			if NS.Movers and NS.Movers.Unrelease and NS.Movers.Unrelease("party") then
				if NS.Orbs and NS.Orbs.Layout then NS.Orbs.Layout() end
				G.Layout()
				if DemoShown() then G.PlaceDemo() end
				return
			end
			D().pos = nil
			G.Layout()
			if DemoShown() then G.PlaceDemo() end
		end,
	})
end

------------------------------------------------------------------------
-- Raide e campos de batalha (até 40): o mesmo desenho dos quadros de grupo.
-- 40 botões fixos (raid1..raid40), e não o molde de raide do jogo: o molde lê os
-- nomes, que são secretos nos campos de batalha, e daria erro em execução de addon.
-- Cada botão mostra sempre a mesma vaga; quem existe aparece (o jogo decide, também
-- em combate). Fora de combate cada um vai para a coluna do seu grupo; as vagas
-- vazias ficam nos espaços livres, então quem entra no meio da luta nunca cai em cima
-- de outro. Cor, estilo, nome e ícones vêm da aba Grupo.
------------------------------------------------------------------------
NS.DEFAULTS.raid = {
	kind = "game",   -- "game" = quadros do jogo | "tio" = da Engenhoca
	orient = "cols", -- cada grupo numa coluna ("cols") ou numa linha ("rows")
	width = 88,
	height = 34,
	gap = 2,
	hpMode = "pct",  -- "pct" | "num" | "both"
	mana = false,    -- barra de mana de quem usa mana
	numbers = true,  -- número de cada grupo
	-- pos = { x, y } do centro do espaço de 40 pessoas; sem pos = canto de cima, à esquerda
}
do
	local R = {}
	G.Raid = R
	local MAX, LABEL = 40, 12
	local btns, fakes, nums, byRaid = {}, {}, {}, {}
	R.buttons, R.fakes = btns, fakes
	local box, fakeBox
	local late, lateFull, lastSig, live = false, false, nil, false
	local dirty, dirtyAll = {}, {}

	local function RD() return NS.db.raid end
	function R.On() return NS.db ~= nil and RD().kind == "tio" end
	local function RSize() return Clamp(RD().width, 60, 140), Clamp(RD().height, 28, 60) end
	local function RGap() return Clamp(RD().gap == nil and 2 or RD().gap, 0, 12) end
	local function Rows() return RD().orient == "rows" end

	-- tamanho com os 8 grupos (e o passo de um grupo para o outro)
	function R.FullSize()
		local w, h = RSize()
		local g = RGap()
		if Rows() then return 5 * w + 4 * g, 8 * h + 7 * (g + 4), h + g + 4 end
		return 8 * w + 7 * (g + 4), 5 * h + 4 * g, w + g + 4
	end
	function R.Pos()
		local p = RD().pos
		if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
			if NS.ScreenPos then return NS.ScreenPos(p) end
			return p.x, p.y
		end
		local W, H = R.FullSize()
		return math.floor(-(UIParent:GetWidth() or 1366) / 2 + 30 + W / 2), math.floor((UIParent:GetHeight() or 768) / 2 - 50 - H / 2)
	end

	-- vaga de cada um: grupo g, k-ésimo = (g - 1) * 5 + k. Grupos com gente primeiro;
	-- os botões sem ninguém ficam com as vagas que sobram
	function R.Slots(count, groupOf)
		local size, slot = {}, {}
		for i = 1, math.min(count, MAX) do
			local g = groupOf(i)
			if type(g) ~= "number" or IsSecret(g) or g < 1 or g > 8 then g = math.ceil(i / 5) end
			local k = (size[g] or 0) + 1
			if k <= 5 then
				size[g] = k
				slot[i] = (g - 1) * 5 + k
			end
		end
		local order, used = {}, 0
		for g = 1, 8 do if size[g] then used = used + 1; order[used] = g end end
		for g = 1, 8 do if not size[g] then order[#order + 1] = g end end
		local taken, free = {}, {}
		for _, s in pairs(slot) do taken[s] = true end
		for _, g in ipairs(order) do
			for k = 1, 5 do
				local s = (g - 1) * 5 + k
				if not taken[s] then free[#free + 1] = s end
			end
		end
		local f = 0
		for i = 1, MAX do
			if not slot[i] then f = f + 1; slot[i] = free[f] end
		end
		return slot, order, used
	end

	-- com menos de 8 grupos, encosta no lado da tela em que os quadros estão (no meio, centraliza)
	local function Align()
		local x, y = R.Pos()
		if Rows() then return y >= 0 and "start" or "end" end
		local W = R.FullSize()
		local room = (UIParent:GetWidth() or 1366) / 2 - W / 2
		local left, right = room + x, room - x -- distância até cada borda da tela
		return (left < right * 0.6 and "start") or (right < left * 0.6 and "end") or "center"
	end
	-- deslocamento de cada grupo dentro do espaço cheio
	function R.Offsets(order, used)
		local _, _, step = R.FullSize()
		local how = Align()
		if used == 0 then used = 8 end
		local off = {}
		for j, g in ipairs(order) do
			local col = j - 1
			if how == "end" then
				col = (j <= used) and (8 - used + j - 1) or (j - used - 1)
			elseif how == "center" then
				col = col + (8 - used) / 2
			end
			off[g] = col * step
		end
		return off
	end
	local function PutAt(f, rel, s, off)
		local w, h = RSize()
		local g, k = math.ceil(s / 5), (s - 1) % 5
		f:ClearAllPoints()
		if Rows() then
			f:SetPoint("TOPLEFT", rel, "TOPLEFT", k * (w + RGap()), -off[g])
		else
			f:SetPoint("TOPLEFT", rel, "TOPLEFT", off[g], -k * (h + RGap()))
		end
	end
	-- número dos grupos: em cima da coluna ou à esquerda da linha; o seu em dourado
	local function PutNumbers(list, rel, order, used, off, mine)
		for g = 1, 8 do
			if not list[g] then
				list[g] = rel:CreateFontString(nil, "OVERLAY")
				list[g]:SetFont(FONT, 10, "OUTLINE")
				list[g]:SetText(tostring(g))
			end
			list[g]:Hide()
		end
		if RD().numbers == false then return end
		local w, h = RSize()
		for j = 1, used do
			local g = order[j]
			local n = list[g]
			n:ClearAllPoints()
			if Rows() then
				n:SetPoint("RIGHT", rel, "TOPLEFT", -4, -off[g] - h / 2)
			else
				n:SetPoint("BOTTOM", rel, "TOPLEFT", off[g] + w / 2, 2)
			end
			if g == mine then n:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) else n:SetTextColor(0.7, 0.7, 0.7) end
			n:Show()
		end
	end

	-- debuff que você tira: um quadro de efeitos só, com uma cor por tipo (no grupo são
	-- quatro quadros por pessoa; com 40 pessoas pesaria)
	local function Tint(b)
		if b.dispel or Locked() then return end
		b.dispel = {}
		local load = (C_AddOns and C_AddOns.LoadAddOn) or rawget(_G, "LoadAddOn")
		if load then pcall(load, "Blizzard_AuraContainer") end
		local okC, c = pcall(CreateFrame, "AuraContainer", nil, b.content, "CustomAuraContainerTemplate")
		if not (okC and c) then return end
		local ok = pcall(function()
			c:SetAllPoints(b.health)
			c:SetFrameLevel(b.health:GetFrameLevel() + 3)
			if c.SetEditModePreviewEnabled then c:SetEditModePreviewEnabled(false) end
			c:SetUnit(b.unit)
			for _, dtype in ipairs(DISPEL_ORDER) do
				local col = DISPEL[dtype]
				local f = c:AddAuraSlot(dtype, "HARMFUL|RAID", { candidateFilters = { includeDispelTypes = { [dtype] = true } } })
				f:SetAllPoints(c)
				if f.EnableMouse then pcall(f.EnableMouse, f, false) end
				local bar = CreateFrame("StatusBar", nil, f)
				bar:SetAllPoints(f)
				f:SetApplicationBar(bar, { minApplications = 0, maxApplications = 1 })
				local tint = bar:CreateTexture(nil, "ARTWORK")
				tint:SetAllPoints()
				tint:SetColorTexture(col[1], col[2], col[3], 0.55)
				UI.Border(bar, { col[1], col[2], col[3], 1 }, 0, "OVERLAY")
			end
			if c.EnableMouse then pcall(c.EnableMouse, c, false) end
			b.dispel.all = c
		end)
		if not ok then pcall(c.Hide, c) end
	end

	local function RaidBuild()
		if box or Locked() then return box ~= nil end
		box = CreateFrame("Frame", "EngenhocaRaidFrame", UIParent, "SecureHandlerStateTemplate")
		box:SetFrameStrata("MEDIUM")
		R.box = box
		for i = 1, MAX do
			local b = BaseButton("EngenhocaRaidButton" .. i, box, "raid" .. i, true)
			btns[i] = b
			byRaid[b.unit] = b
			pcall(Tint, b)
			pcall(DebuffIcon, b)
			pcall(BuffIcons, b)
		end
		ShareClicks()
		return true
	end

	local function Look(b, h)
		ApplyStyle(b)
		Fonts(b, h)
		if b.debuffBox then b.debuffBox:SetShown(D().debuffIcon ~= false) end
		if b.buffBox then
			local on = D().myBuffs == true
			if b.buffBox.SetEnabled then pcall(b.buffBox.SetEnabled, b.buffBox, on) end
			b.buffBox:SetShown(on)
		end
	end

	function R.UpdateAll()
		if not (box and live) then return end
		for _, b in ipairs(btns) do
			if b:IsShown() then UpdateButton(b) end
		end
	end

	-- avisos do jogo: só ligados dentro de uma raide. Com 40 pessoas eles vêm às centenas
	-- por segundo, então juntamos e redesenhamos cada um no máximo 10 vezes por segundo
	local uev = CreateFrame("Frame")
	uev:Hide()
	local UNIT_EV = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_HEAL_PREDICTION", "UNIT_NAME_UPDATE", "UNIT_CONNECTION",
		"UNIT_FLAGS", "UNIT_IN_RANGE_UPDATE", "PLAYER_TARGET_CHANGED" }
	local POWER_EV = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }
	local LIGHT = { UNIT_HEALTH = true, UNIT_MAXHEALTH = true, UNIT_HEAL_PREDICTION = true }
	local function Listen(on)
		for _, e in ipairs(UNIT_EV) do pcall(on and uev.RegisterEvent or uev.UnregisterEvent, uev, e) end
		for _, e in ipairs(POWER_EV) do pcall((on and RD().mana) and uev.RegisterEvent or uev.UnregisterEvent, uev, e) end
		live = on
		uev:SetShown(on)
		if not on then wipe(dirty); wipe(dirtyAll) end
	end
	uev:SetScript("OnEvent", function(_, event, unit)
		if event == "PLAYER_TARGET_CHANGED" then
			for _, b in ipairs(btns) do if b:IsShown() then pcall(UpdateTarget, b) end end
			return
		end
		if IsSecret(unit) or type(unit) ~= "string" then return end
		local b = byRaid[unit]
		if not b then return end
		if event == "UNIT_IN_RANGE_UPDATE" then pcall(UpdateRange, b)
		elseif LIGHT[event] then dirty[b] = true
		else dirtyAll[b] = true end
	end)
	local wait, turn = 0, 0
	uev:SetScript("OnUpdate", function(_, e)
		wait = wait + e
		if wait < 0.1 then return end
		wait = 0
		for b in pairs(dirtyAll) do
			dirtyAll[b] = nil
			dirty[b] = nil
			UpdateButton(b)
		end
		for b in pairs(dirty) do
			dirty[b] = nil
			pcall(UpdateHealth, b)
			pcall(UpdateHeal, b)
		end
		-- alcance e ameaça: 8 pessoas de cada vez (todas a cada meio segundo)
		for _ = 1, 8 do
			turn = turn % MAX + 1
			local b = btns[turn]
			if b and b:IsShown() then
				pcall(UpdateRange, b)
				pcall(UpdateThreat, b)
			end
		end
	end)

	-- full = tamanho, estilo e lugar; sem full = só confere quem está em cada grupo
	function R.Layout(full)
		if not NS.db then return end
		if Locked() then
			late, lateFull = true, lateFull or full
			return
		end
		late, lateFull = false, false
		local ours = R.On()
		if ours and not RaidBuild() then return end
		Stash(_G.CompactRaidFrameContainer, ours and "hide" or nil)
		if not ours then
			if box then
				if RegisterStateDriver then RegisterStateDriver(box, "visibility", "hide") end
				Listen(false)
			end
			return
		end
		local inRaid = IsInRaid and IsInRaid() and true or false
		local count = inRaid and GetNumGroupMembers and GetNumGroupMembers() or 0
		if type(count) ~= "number" or IsSecret(count) then count = 0 end
		local sub = {}
		for i = 1, math.min(count, MAX) do
			local ok, _, _, g = pcall(GetRaidRosterInfo, i)
			sub[i] = ok and g or nil
		end
		local slot, order, used = R.Slots(count, function(i) return sub[i] end)
		local me = inRaid and UnitInRaid and UnitInRaid("player")
		local mine
		if type(me) == "number" and not IsSecret(me) and slot[me] then mine = math.ceil(slot[me] / 5) end
		local sig = table.concat(slot, ",") .. ":" .. used .. ":" .. tostring(mine)
		if full or sig ~= lastSig then
			lastSig = sig
			local w, h = RSize()
			local off = R.Offsets(order, used)
			if full then
				local W, H = R.FullSize()
				local x, y = R.Pos()
				box:SetSize(W, H)
				box:ClearAllPoints()
				box:SetPoint("CENTER", UIParent, "CENTER", x, y)
			end
			for i, b in ipairs(btns) do
				if full then
					b:SetSize(w, h)
					Look(b, h)
				end
				PutAt(b, box, slot[i], off)
			end
			PutNumbers(nums, box, order, used, off, mine)
		end
		if full and RegisterStateDriver then RegisterStateDriver(box, "visibility", "[group:raid] show; hide") end
		if full or inRaid ~= live then Listen(inRaid) end
		R.UpdateAll()
	end

	local queued = false
	local rev = CreateFrame("Frame")
	for _, e in ipairs({ "GROUP_ROSTER_UPDATE", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_ROLES_ASSIGNED" }) do
		pcall(rev.RegisterEvent, rev, e)
	end
	rev:SetScript("OnEvent", function(_, event)
		if not R.On() then
			if late and event == "PLAYER_REGEN_ENABLED" then R.Layout(lateFull) end
			return
		end
		if event == "PLAYER_REGEN_ENABLED" then
			if late then R.Layout(lateFull) end
			return
		end
		-- (ao entrar num campo de batalha vem um aviso por pessoa: junta num só)
		if queued then return end
		queued = true
		local function Run()
			queued = false
			R.Layout(false)
			if Locked() then
				-- em combate os lugares não mudam, mas quem está em cada vaga pode ter mudado
				if not live and box and IsInRaid and IsInRaid() then Listen(true) end
				R.UpdateAll()
			end
		end
		if C_Timer and C_Timer.After then C_Timer.After(0.3, Run) else Run() end
	end)

	-- raide de mentira (40 pessoas, por 8 segundos)
	local CLS = { "WARRIOR", "PRIEST", "ROGUE", "MAGE", "SHAMAN", "HUNTER", "DRUID", "PALADIN", "WARLOCK" }
	local NAMES = { "Liria Luz", "Vexis Sombra", "Aldren Gelo", "Grommash Brado", "Toruk Pedra", "Elara Flecha", "Nemo Galho", "Darian Alvor", "Morga Cinza" }
	local HAS_MANA = { PRIEST = true, MAGE = true, SHAMAN = true, HUNTER = true, DRUID = true, PALADIN = true, WARLOCK = true }
	local LIFE = { 1, 0.85, 0.62, 1, 0.94, 0.35, 1, 0.78, 0.5, 1, 0.97 }
	local function FakeMan(i)
		local c = CLS[(i - 1) % #CLS + 1]
		local m = { hp = LIFE[(i * 7) % #LIFE + 1], cls = c, mana = RD().mana and HAS_MANA[c], name = NAMES[(i * 4) % #NAMES + 1], max = 2400 + (i * 137) % 2600 }
		if i == 14 or i == 33 then m.dead, m.hp = true, 0 end
		if i == 8 or i == 27 then m.dispel, m.debuff = "Poison", "Interface\\Icons\\Spell_Nature_CorrosiveBreath" end
		if i == 21 then m.dispel, m.debuff = "Magic", "Interface\\Icons\\Spell_Frost_FrostNova" end
		if i % 11 == 0 then m.far = true end
		if i == 12 then m.inc, m.incAll = 0.2, 0.3 end
		return m
	end
	R.FakeMan = FakeMan
	function R.DemoShown() return fakeBox ~= nil and fakeBox:IsShown() end
	function R.PaintDemo()
		local W, H = R.FullSize()
		local x, y = R.Pos()
		local w, h = RSize()
		fakeBox:SetSize(W, H)
		fakeBox:ClearAllPoints()
		fakeBox:SetPoint("CENTER", UIParent, "CENTER", x, y)
		local slot, order, used = R.Slots(MAX, function(i) return math.ceil(i / 5) end)
		local off = R.Offsets(order, used)
		for i = 1, MAX do
			local f = fakes[i]
			if not f then
				f = CreateFrame("Frame", nil, fakeBox)
				f.raid = true
				BuildVisual(f)
				fakes[i] = f
			end
			local fk = FakeMan(i)
			f:SetSize(w, h)
			ApplyStyle(f)
			Fonts(f, h)
			PaintFake(f, fk, i + 100, false)
			f.targetFrame:SetShown(i == 7)
			f.name:SetText(NameText(fk.name))
			PutAt(f, fakeBox, slot[i], off)
		end
		fakeBox.nums = fakeBox.nums or {}
		PutNumbers(fakeBox.nums, fakeBox, order, used, off, 1)
	end
	function R.ShowDemo()
		if not NS.db then return end
		if not fakeBox then
			fakeBox = CreateFrame("Frame", nil, UIParent)
			fakeBox:SetFrameStrata("DIALOG")
		end
		R.PaintDemo()
		fakeBox:Show()
		local untilT = GetTime() + 8
		fakeBox.untilT = untilT
		if C_Timer and C_Timer.After then
			C_Timer.After(8, function() if fakeBox.untilT == untilT then fakeBox:Hide() end end)
		end
	end
	function R.HideDemo() if fakeBox then fakeBox:Hide() end end

	local function Moved()
		R.Layout(true)
		if R.DemoShown() then R.PaintDemo() end
	end
	if NS.Movers then
		NS.Movers.Register({
			key = "raid", name = L.MV_RAID, order = 61,
			active = function() return R.On() end,
			size = function() local W, H = R.FullSize() return W, H end,
			get = R.Pos,
			set = function(x, y)
				RD().pos = { x = x, y = y }
				if NS.StampPos then NS.StampPos(RD().pos) end
				Moved()
			end,
			reset = function() RD().pos = nil Moved() end,
		})
	end

	--------------------------------------------------------------------
	-- Página Raide (dentro de Quadros)
	--------------------------------------------------------------------
	-- exemplo: a raide em miniatura, com as cores e a direção escolhidas
	local function RaidPreview(card)
		local p = UI.Preview(card)
		local cells = {}
		for i = 1, MAX do
			local t = { bg = UI.Tex(p, "ARTWORK", { 0.12, 0.02, 0.02, 1 }), hp = UI.Tex(p, "OVERLAY", { 0, 1, 0, 1 }) }
			t.hp:SetPoint("TOPLEFT", t.bg)
			t.hp:SetPoint("BOTTOMLEFT", t.bg)
			cells[i] = t
		end
		local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
		info:SetPoint("BOTTOM", 0, 38)
		info:SetWidth(NS.PREV_W - 16)
		UI.track[#UI.track + 1] = { Update = function()
			local ours, rows = R.On(), Rows()
			local cw, ch = rows and 30 or 20, rows and 9 or 15
			for i, t in ipairs(cells) do
				local g, k = math.ceil(i / 5) - 1, (i - 1) % 5
				local fk = FakeMan(i)
				t.bg:ClearAllPoints()
				t.bg:SetSize(cw, ch)
				if rows then
					t.bg:SetPoint("TOPLEFT", p, "TOPLEFT", 21 + k * (cw + 2), -24 - g * (ch + 3))
				else
					t.bg:SetPoint("TOPLEFT", p, "TOPLEFT", 9 + g * (cw + 3), -30 - k * (ch + 2))
				end
				t.hp:SetWidth(math.max(0.1, cw * fk.hp))
				local r, gr, bl = 0, 0.6, 0
				if ours then r, gr, bl = HealthColor(nil, fk.cls) end
				t.hp:SetVertexColor(r, gr, bl, 1)
				t.hp:SetShown(not fk.dead)
			end
			info:SetText(ours and L.RAID_PV_TIO or L.PARTY_PV_GAME)
		end }
		UI.PreviewButton(p, L.RAID_DEMO, R.ShowDemo)
	end

	NS.AddPage({
		key = "raid", order = 10.45, title = L.RAID_TAB, sub = L.RAID_SUB, group = "frames", short = L.RAID_SHORT,
		icon = "Interface\\Icons\\Spell_Holy_PrayerofSpirit", desc = L.RAID_DESC,
		build = function(body)
			local function Changed()
				if Locked() then NS.Print(L.PARTY_NOCOMBAT) end
				R.Layout(true)
				if NS.Refresh then NS.Refresh() end
				if R.DemoShown() then R.PaintDemo() end
			end
			local function Row(card, y, label, w, options, key)
				UI.Label(card, label, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, y - 8)
				UI.Chips(card, 90, y, w, options, function() return RD()[key] end, function(v) RD()[key] = v Changed() end)
			end
			local card = NS.CardAt(body, L.SEC_RAID, 0, 196)
			Row(card, -36, L.PARTY_KIND, 130, { { "game", L.PARTY_KIND_GAME }, { "tio", L.PARTY_KIND_TIO } }, "kind")
			local how = UI.Label(card, L.RAID_HOW, "GameFontHighlightSmall", C.muted)
			how:SetPoint("TOPLEFT", 14, -76)
			how:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
			how:SetSpacing(2)
			RaidPreview(card)

			local show = NS.CardAt(body, L.SEC_PARTY_SHOW, -206, 176)
			local inn = CreateFrame("Frame", nil, show)
			inn:SetAllPoints()
			Row(inn, -36, L.RAID_ORIENT, 110, { { "cols", L.RAID_OR_COLS }, { "rows", L.RAID_OR_ROWS } }, "orient")
			Row(inn, -68, L.PARTY_HP, 110, { { "pct", L.PARTY_HP_PCT }, { "num", L.PARTY_HP_NUM }, { "both", L.PARTY_HP_BOTH } }, "hpMode")
			UI.Check(inn, L.RAID_NUM, function() return RD().numbers ~= false end, function(v)
				RD().numbers = v and true or false
				Changed()
			end):SetPoint("TOPLEFT", 14, -108)
			UI.Check(inn, L.RAID_MANA, function() return RD().mana == true end, function(v)
				RD().mana = v and true or false
				Changed()
			end):SetPoint("TOPLEFT", 14, -138)

			local pos = NS.CardAt(body, L.SEC_PARTY_SIZE, -392, 220)
			local sz = CreateFrame("Frame", nil, pos)
			sz:SetAllPoints()
			local function Dim(label, key, min, max, step, right, y)
				local s = UI.Slider(sz, label, min, max, step, function()
					local w, h = RSize()
					return (key == "width" and w) or (key == "height" and h) or RGap()
				end, function(v) RD()[key] = v Changed() end, function(v) return v .. " px" end)
				if right then
					s:SetPoint("TOPLEFT", sz, "TOP", 12, y)
					s:SetPoint("RIGHT", sz, "RIGHT", -14, 0)
				else
					s:SetPoint("TOPLEFT", 14, y)
					s:SetPoint("RIGHT", sz, "CENTER", -12, 0)
				end
			end
			Dim(L.PARTY_WIDTH, "width", 60, 140, 2, false, -36)
			Dim(L.PARTY_HEIGHT, "height", 28, 60, 2, true, -36)
			Dim(L.PARTY_GAP, "gap", 0, 12, 1, false, -80)
			if NS.Movers and NS.Movers.PosSliders then NS.Movers.PosSliders(sz, "raid", -124, 0, -14) end
			local move = UI.Button(sz, 170, 24, L.EDIT_BTN)
			move:SetPoint("TOPLEFT", 14, -180)
			move:SetScript("OnClick", function() if NS.Movers then NS.Movers.Start() end end)
			local back = UI.Button(sz, 170, 24, L.PARTY_RESET)
			back:SetPoint("LEFT", move, "RIGHT", 10, 0)
			back:SetScript("OnClick", function() RD().pos = nil Changed() end)

			local off1 = UI.Label(show, L.PARTY_SHOW_OFF, "GameFontHighlightSmall", C.muted)
			off1:SetPoint("TOPLEFT", 14, -40)
			off1:SetPoint("RIGHT", show, "RIGHT", -14, 0)
			local off2 = UI.Label(pos, L.PARTY_SHOW_OFF, "GameFontHighlightSmall", C.muted)
			off2:SetPoint("TOPLEFT", 14, -40)
			off2:SetPoint("RIGHT", pos, "RIGHT", -14, 0)
			UI.track[#UI.track + 1] = { Update = function()
				local on = R.On()
				inn:SetShown(on)
				sz:SetShown(on)
				off1:SetShown(not on)
				off2:SetShown(not on)
			end }
		end,
	})
end

------------------------------------------------------------------------
-- Página Grupo (dentro de Quadros)
------------------------------------------------------------------------
-- Exemplo 1: os 5 quadrinhos (vida, mana só de quem usa, um longe, um
-- morto, borda no alvo) e o "Mostrar de mentira" na tela
local function PartyPreview(card)
	local p = UI.Preview(card)
	local cells = {}
	for i, fk in ipairs(FAKE) do
		local f = CreateFrame("Frame", nil, p)
		BuildVisual(f)
		f:SetSize(34, 26)
		f.name:SetFont(FONT, 7, "OUTLINE")
		f.hpText:SetFont(FONT, 7, "OUTLINE")
		LayoutBars(f, fk.mana)
		f.power:SetHeight(3)
		cells[i] = f
	end
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("TOP", 0, -84)
	info:SetWidth(NS.PREV_W - 16)
	UI.track[#UI.track + 1] = {
		Update = function()
			local game = D().kind ~= "tio"
			for i, fk in ipairs(FAKE) do
				local f = cells[i]
				ApplyStyle(f)
				PaintFake(f, fk, i, game)
				SetClassIcon(f, nil)
				SetRoleIcon(f, nil)
				-- no mini-preview (34 px) mostra só a % curta para nunca vazar para fora da barrinha
				if fk.dead then f.hpText:SetText("")
				elseif not game then f.hpText:SetText(math.floor(fk.hp * 100 + 0.5) .. "%") end
				f.incText:SetText("") -- (no quadrinho pequeno não cabe: a barra verde-clara já mostra)
				f:ClearAllPoints()
				if game then
					-- do jogo: quadradinhos um embaixo do outro, só o nome
					f:SetSize(46, 16)
					f:SetPoint("TOPLEFT", p, "TOPLEFT", 14, -24 - (i - 1) * 18)
				else
					f:SetSize(34, 26)
					f:SetPoint("TOPLEFT", p, "TOPLEFT", 6 + ((FakeSlots()[i] or i) - 1) * 38, -48)
					if f.power then f.power:SetHeight(math.min(5, math.max(2, math.floor(ManaH() * 0.6)))) end
				end
				f.name:SetText(game and (i == 1 and (UnitName("player") or "") or fk.name or "") or "")
			end
			info:ClearAllPoints()
			info:SetPoint("TOP", 0, game and -120 or -84)
			local d = D()
			info:SetText(d.kind ~= "tio" and L.PARTY_PV_GAME or (d.when == "heal" and L.PARTY_PV_HEAL
				or (d.when == "always" and L.PARTY_PV_ALWAYS or L.PARTY_PV_GROUP)))
		end,
	}
	UI.PreviewButton(p, L.PARTY_DEMO, G.ShowDemo)
	-- o que é o verde-claro e a barra colorida: na dica do exemplo
	p:EnableMouse(true)
	p:SetScript("OnEnter", function(self)
		if D().kind ~= "tio" then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.PARTY_TAB, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.PARTY_HEAL_NOTE, 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	p:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- Exemplo 2: a tela em miniatura com o seu quadro, o do alvo e a faixa do grupo
local function PosPreview(card)
	local p = UI.Preview(card)
	local scr = CreateFrame("Frame", nil, p)
	local sw = NS.PREV_W - 40
	local sh = math.floor(sw * 9 / 16)
	scr:SetSize(sw, sh)
	scr:SetPoint("TOP", 0, -20)
	UI.Box(scr, C.dim, { 0.10, 0.12, 0.10, 1 })
	local me = UI.Tex(scr, "ARTWORK", { 0.2, 0.6, 0.25, 1 })
	local tg = UI.Tex(scr, "ARTWORK", { 0.75, 0.15, 0.12, 1 })
	local row = CreateFrame("Frame", nil, scr)
	UI.Box(row, C.gold, { 0.15, 0.7, 0.3, 0.8 })
	UI.track[#UI.track + 1] = {
		Update = function()
			local W, H = UIParent:GetWidth() or 1366, UIParent:GetHeight() or 768
			local k = sw / W
			local w, h = Size()
			local x, y = Pos()
			local fy = sh / 2 + 200 * k
			local fp = NS.db.frames.pos
			if fp and fp.on and type(fp.y) == "number" then fy = sh / 2 - fp.y * sh / H end
			me:ClearAllPoints()
			me:SetSize(26, 6)
			me:SetPoint("CENTER", scr, "TOPLEFT", sw / 2 - 34, -fy)
			tg:ClearAllPoints()
			tg:SetSize(26, 6)
			tg:SetPoint("CENTER", scr, "TOPLEFT", sw / 2 + 34, -fy)
			local gap = Gap()
			local rw = IsVert() and math.max(8, w * k) or math.max(20, (#UNITS * w + (#UNITS - 1) * gap) * k)
			local rh = IsVert() and math.max(14, (#UNITS * h + (#UNITS - 1) * gap) * k) or math.max(3, h * k)
			row:SetSize(rw, rh)
			row:ClearAllPoints()
			row:SetPoint("CENTER", scr, "TOPLEFT", sw / 2 + x * k, -(sh / 2 - y * sh / H))
		end,
	}
end

NS.AddPage({
	key = "party", order = 10.4, title = L.PARTY_TAB, sub = L.PARTY_SUB, group = "frames", short = L.PARTY_SHORT,
	icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing", desc = L.PARTY_DESC,
	build = function(body, f)
		local function Changed()
			if Locked() then NS.Print(L.PARTY_NOCOMBAT) end
			G.Layout()
			if G.Raid.On() then G.Raid.Layout(true) end -- (a raide usa a mesma aparência)
			NS.Refresh()
			if DemoShown() then G.ShowDemo() end -- (os de mentira mostram a escolha na hora)
		end
		local function ChipRow(card, y, label, w, options, key)
			UI.Label(card, label, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, y - 8)
			UI.Chips(card, 90, y, w, options,
				function() return D()[key] end,
				function(v)
					D()[key] = v
					Changed()
				end)
		end
		local card = NS.CardAt(body, L.SEC_PARTY, 0, 326)
		ChipRow(card, -36, L.PARTY_KIND, 130, { { "game", L.PARTY_KIND_GAME }, { "tio", L.PARTY_KIND_TIO } }, "kind")
		ChipRow(card, -68, L.PARTY_WHEN, 108, { { "always", L.PARTY_WHEN_ALWAYS }, { "group", L.PARTY_WHEN_GROUP },
			{ "heal", L.PARTY_WHEN_HEAL } }, "when")
		-- cor da barra de vida (só nos quadros da Engenhoca)
		local colorLabel = UI.Label(card, L.PARTY_COLOR, "GameFontHighlightSmall", C.muted)
		colorLabel:SetPoint("TOPLEFT", 14, -108)
		local function Picker()
			local d = D()
			local c = type(d.custom) == "table" and d.custom or { r = 0.2, g = 0.6, b = 1 }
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
		local chips = UI.Chips(card, 90, -100, 92, { { "class", L.PARTY_COLOR_CLASS }, { "green", L.PARTY_COLOR_GREEN },
			{ "custom", L.PARTY_COLOR_PICK } },
			function() return D().color or "class" end,
			function(v)
				D().color = v
				Changed()
				if v == "custom" then Picker() end
			end)
		local swatch = CreateFrame("Button", nil, card)
		swatch:SetSize(22, 22)
		swatch:SetPoint("LEFT", chips[#chips], "RIGHT", 8, 0)
		UI.Box(swatch, C.line, { 0, 0, 0, 1 })
		swatch.c = swatch:CreateTexture(nil, "ARTWORK")
		swatch.c:SetPoint("TOPLEFT", 2, -2)
		swatch.c:SetPoint("BOTTOMRIGHT", -2, 2)
		swatch.c:SetColorTexture(1, 1, 1, 1)
		swatch:SetScript("OnClick", Picker)
		swatch:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L.PARTY_COLOR_PICK, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.PARTY_COLOR_TT, 0.8, 0.8, 0.8, true)
			GameTooltip:Show()
		end)
		swatch:SetScript("OnLeave", function() GameTooltip:Hide() end)
		UI.track[#UI.track + 1] = {
			Update = function()
				local tio = D().kind == "tio" or G.Raid.On()
				colorLabel:SetShown(tio)
				for _, ch in ipairs(chips) do ch:SetShown(tio) end
				local custom = tio and D().color == "custom"
				swatch:SetShown(custom)
				if custom then
					local c = D().custom or {}
					swatch.c:SetColorTexture(tonumber(c.r) or 0.2, tonumber(c.g) or 0.6, tonumber(c.b) or 1, 1)
				end
			end,
		}
		local gfLbl = UI.Label(card, L.PARTY_GAME_FRAMES, "GameFontHighlightSmall", C.muted)
		gfLbl:SetPoint("TOPLEFT", 14, -142)
		local gfChips = UI.Chips(card, 90, -134, 108, {
			{ "hide", L.PB_P_HIDE }, { "combat", L.PB_P_COMBAT }, { "keep", L.PB_P_KEEP },
		}, GameFramesMode, function(v)
			D().gameFrames = v
			D().gameCombat = (v == "combat")
			D().keepGame = (v == "keep")
			Changed()
		end)
		local how = UI.Label(card, L.PARTY_HOW, "GameFontHighlightSmall", C.muted)
		how:SetPoint("TOPLEFT", 14, -176)
		how:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		how:SetSpacing(2)
		local ag = UI.Check(card, L.PARTY_AGGRO, function() return D().aggro end, function(v)
			D().aggro = v and true or false
			for _, b in ipairs(buttons) do pcall(UpdateThreat, b) end
			if DemoShown() then G.ShowDemo() end
			NS.Refresh()
		end)
		ag:SetPoint("TOPLEFT", 14, -274)
		ag:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		ag:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L.PARTY_AGGRO, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.PARTY_AGGRO_TT, 0.85, 0.85, 0.85, true)
			GameTooltip:Show()
		end)
		ag:HookScript("OnLeave", function() GameTooltip:Hide() end)
		UI.track[#UI.track + 1] = { Update = function()
			local tio = D().kind == "tio"
			ag:SetShown(tio or G.Raid.On())
			gfChips[1]:SetShown(tio) -- "Esconder" só faz sentido quando os quadros da Engenhoca estão ativos
		end }
		PartyPreview(card)

		-- o que aparece em cada quadro (só nos da Engenhoca)
		local show = NS.CardAt(body, L.SEC_PARTY_SHOW, -336, 332)
		local showIn = CreateFrame("Frame", nil, show)
		showIn:SetAllPoints()
		ChipRow(showIn, -36, L.PARTY_NAME, 100, { { "full", L.PARTY_NAME_FULL }, { "short", L.PARTY_NAME_SHORT } }, "nameMode")
		ChipRow(showIn, -68, L.PARTY_HP, 100, { { "pct", L.PARTY_HP_PCT }, { "num", L.PARTY_HP_NUM }, { "both", L.PARTY_HP_BOTH } }, "hpMode")
		UI.Label(showIn, L.PARTY_MANA, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -108)
		UI.Chips(showIn, 90, -100, 100, { { 3, L.PARTY_MANA_S }, { 6, L.PARTY_MANA_M }, { 10, L.PARTY_MANA_L } },
			function() return ManaH() end,
			function(v) D().manaH = v; Changed() end)
		UI.Label(showIn, L.PARTY_STYLE, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -140)
		UI.Chips(showIn, 90, -132, 82, {
			{ "blizz", L.PARTY_ST_BLIZZ }, { "flat", L.PARTY_ST_FLAT }, { "toon", L.PARTY_ST_TOON }, { "theme", L.PARTY_ST_THEME },
		}, StyleKey, function(v) D().barStyle = v; Changed() end)
		ChipRow(showIn, -164, L.PARTY_ORIENT, 100, { { "h", L.PARTY_OR_H }, { "v", L.PARTY_OR_V } }, "orient")
		local lv = UI.Check(showIn, L.PARTY_LEVEL, function() return D().showLevel ~= false end, function(v)
			D().showLevel = v and true or false
			Changed()
			if DemoShown() then G.ShowDemo() end
		end)
		lv:SetPoint("TOPLEFT", 14, -200)
		lv:SetPoint("RIGHT", showIn, "RIGHT", NS.PREV_R, 0)
		local di = UI.Check(showIn, L.PARTY_DEBUFF, function() return D().debuffIcon ~= false end, function(v)
			D().debuffIcon = v and true or false
			Changed()
			if DemoShown() then G.ShowDemo() end
		end)
		di:SetPoint("TOPLEFT", 14, -228)
		di:SetPoint("RIGHT", showIn, "RIGHT", NS.PREV_R, 0)
		local mb = UI.Check(showIn, L.PARTY_BUFFS, function() return D().myBuffs == true end, function(v)
			D().myBuffs = v and true or false
			Changed()
			if DemoShown() then G.ShowDemo() end
		end)
		mb:SetPoint("TOPLEFT", 14, -256)
		mb:SetPoint("RIGHT", showIn, "RIGHT", NS.PREV_R, 0)
		local tt = UI.Check(showIn, L.PARTY_TOTEMS, function() return D().totems ~= false end, function(v)
			D().totems = v and true or false
			Changed()
			pcall(G.UpdateTotems)
			if DemoShown() then G.ShowDemo() end
		end)
		tt:SetPoint("TOPLEFT", 14, -284)
		tt:SetPoint("RIGHT", showIn, "RIGHT", NS.PREV_R, 0)
		local tip = UI.Label(showIn, L.PARTY_SHOW_TIP, "GameFontHighlightSmall", C.muted)
		tip:SetPoint("TOPLEFT", 14, -310)
		tip:SetPoint("RIGHT", showIn, "RIGHT", NS.PREV_R, 0)
		local off = UI.Label(show, L.PARTY_SHOW_OFF, "GameFontHighlightSmall", C.muted)
		off:SetPoint("TOPLEFT", 14, -40)
		off:SetPoint("RIGHT", show, "RIGHT", -14, 0)
		UI.track[#UI.track + 1] = { Update = function()
			local tio = D().kind == "tio" or G.Raid.On()
			showIn:SetShown(tio)
			off:SetShown(not tio)
		end }
		local pos = NS.CardAt(body, L.SEC_PARTY_SIZE, -678, 224)
		local function Dim(label, key, min, max, x)
			local s = UI.Slider(pos, label, min, max, 2,
				function() return D()[key] end,
				function(v)
					D()[key] = v
					Changed()
					if DemoShown() then G.ShowDemo() end
				end,
				function(v) return v .. " px" end)
			if x == 0 then
				s:SetPoint("TOPLEFT", 14, -36)
				s:SetPoint("RIGHT", pos, "LEFT", 14 + 200, 0)
			else
				s:SetPoint("TOPLEFT", 14 + 220, -36)
				s:SetPoint("RIGHT", pos, "RIGHT", NS.PREV_R, 0)
			end
		end
		Dim(L.PARTY_WIDTH, "width", 70, 200, 0)
		Dim(L.PARTY_HEIGHT, "height", 24, 70, 1)
		-- lugar: centro da fileira em relação ao centro da tela (o mesmo que o
		-- modo de edição grava ao arrastar)
		local function PosSlider(label, which, min, max, col, y)
			local s2 = UI.Slider(pos, label, min, max, 2,
				function()
					local x0, y0 = Pos()
					return math.floor((which == "x" and x0 or y0) + 0.5)
				end,
				function(v)
					local x0, y0 = Pos()
					if which == "x" then x0 = v else y0 = v end
					D().pos = { x = x0, y = y0 }
					if Locked() then NS.Print(L.PARTY_NOCOMBAT) end
					G.Layout()
					if DemoShown() then G.PlaceDemo() end
				end,
				function(v) return v .. " px" end)
			if col == 0 then
				s2:SetPoint("TOPLEFT", 14, y)
				s2:SetPoint("RIGHT", pos, "LEFT", 14 + 200, 0)
			else
				s2:SetPoint("TOPLEFT", 14 + 220, y)
				s2:SetPoint("RIGHT", pos, "RIGHT", NS.PREV_R, 0)
			end
			G.sliders = G.sliders or {}
			G.sliders[which] = s2 -- (para o teste)
		end
		PosSlider(L.PARTY_X, "x", -700, 700, 0, -80)
		PosSlider(L.PARTY_Y, "y", -500, 400, 1, -80)
		local gapS = UI.Slider(pos, L.PARTY_GAP, 0, 20, 1,
			function() return Gap() end,
			function(v)
				D().gap = v
				Changed()
				if DemoShown() then G.ShowDemo() end
			end,
			function(v) return v .. " px" end)
		gapS:SetPoint("TOPLEFT", 14, -124)
		G.sliders = G.sliders or {}
		G.sliders.gap = gapS
		gapS:SetPoint("RIGHT", pos, "LEFT", 14 + 200, 0)
		-- (mover arrastando: botão "Mover peças na tela" do menu da esquerda)
		local back = UI.Button(pos, 170, 24, L.PARTY_RESET)
		back:SetPoint("TOPLEFT", 14, -180)
		back:SetScript("OnClick", function()
			if Locked() then NS.Print(L.PARTY_NOCOMBAT) end
			G.ResetPos()
			NS.Refresh()
		end)
		PosPreview(pos)

		-- a moldura de arrastar aparece com a aba aberta
		f:HookScript("OnShow", function()
			pageOpen = true
			BuildMover()
			G.PlaceMover()
		end)
		f:HookScript("OnHide", function()
			pageOpen = false
			if mover then G.PlaceMover() end
		end)
		UI.track[#UI.track + 1] = {
			Update = function()
				pageOpen = f:IsVisible() and true or false
				if pageOpen then BuildMover() end
				G.PlaceMover()
			end,
		}
	end,
})

local prevLogin = NS.OnLogin
NS.OnLogin = function()
	if prevLogin then prevLogin() end
	G.Layout()
	G.Raid.Layout(true)
end
