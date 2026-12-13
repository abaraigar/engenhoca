-- Engenhoca - Guia (primeiro login)
-- Quem instala do zero começa com a Engenhoca "quieta": tudo o que muda o jogo
-- vem desligado (fica igual ao jogo padrão). O guia mostra cada parte, em
-- passos, e o jogador liga só o que quiser. "Pular" a qualquer hora deixa
-- como está. Reabre com /engenhoca guia.
-- As chaves são as mesmas das abas (mudar aqui é mudar lá). Ligar = o valor
-- padrão da Engenhoca (NS.DEFAULTS); desligar = o valor "como o jogo".
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local G = {}
NS.Guide = G

-- cada item: { label, desc, keys = { { caminho, valor desligado } }, only = função (opcional) }
G.STEPS = {
	{ icon = "Interface\\Icons\\Trade_Engineering", title = "GD_W_TITLE", say = "GD_W_SAY", text = "GD_W_TEXT", welcome = true },
	{ icon = "Interface\\Icons\\Spell_Holy_MindVision", title = "GD_S1_TITLE", say = "GD_S1_SAY", items = {
		{ label = "GD_I_OUTLINE", desc = "GD_I_OUTLINE_D", keys = { { "enabled", false } } },
		{ label = "GD_I_PERF", desc = "GD_I_PERF_D", keys = { { "fps", false }, { "ping", false } } },
		{ label = "GD_I_SWING", desc = "GD_I_SWING_D", keys = { { "swing", false }, { "lag", false } } },
	} },
	{ icon = "Interface\\Icons\\Spell_Holy_FlashHeal", title = "GD_S2_TITLE", say = "GD_S2_SAY", items = {
		{ label = "GD_I_COLORS", desc = "GD_I_COLORS_D", keys = { { "frames.playerName", false }, { "frames.playerBorder", false },
			{ "frames.targetName", false }, { "frames.targetBorder", false } } },
		{ label = "GD_I_CLICKS", desc = "GD_I_CLICKS_D", keys = { { "clicks.enabled", false } } },
	} },
	{ icon = "Interface\\Icons\\Spell_Nature_TimeStop", title = "GD_S3_TITLE", say = "GD_S3_SAY", items = {
		{ label = "GD_I_CD", desc = "GD_I_CD_D", keys = { { "cooldowns.enabled", false }, { "cooldowns.buffGlow", false } } },
		{ label = "GD_I_CUT", desc = "GD_I_CUT_D", keys = { { "cut.on", false } } },
		{ label = "GD_I_METER", desc = "GD_I_METER_D", keys = { { "meter.kind", "game" } } },
	} },
	{ icon = "Interface\\Icons\\INV_Letter_15", title = "GD_S4_TITLE", say = "GD_S4_SAY", items = {
		{ label = "GD_I_CHAT", desc = "GD_I_CHAT_D", keys = { { "chat.on", false }, { "chat.shortChannels", false },
			{ "chat.rollTab", false }, { "chat.rollPeek", false }, { "chat.friendAlerts", "all" }, { "chat.combat", "all" } } },
		-- a tradução do chat é para quem lê em português
		{ label = "GD_I_GLOSS", desc = "GD_I_GLOSS_D", keys = { { "chat.gloss", false }, { "chat.phrases", false } },
			only = function() return NS.LANG == "pt" end },
	} },
	{ icon = "Interface\\Icons\\INV_Misc_Map_01", title = "GD_S5_TITLE", say = "GD_S5_SAY", items = {
		{ label = "GD_I_MAP", desc = "GD_I_MAP_D", keys = { { "map.enabled", false }, { "map.reveal", false }, { "map.zoneInfo", false } } },
		{ label = "GD_I_QUESTS", desc = "GD_I_QUESTS_D", keys = { { "quests.plateIcon", false }, { "quests.arrow", "off" },
			{ "quests.progress", false }, { "quests.itemGlow", false }, { "quests.useCorpse", false } } },
		{ label = "GD_I_FIND", desc = "GD_I_FIND_D", keys = { { "findBtn", false } } },
	} },
	{ icon = "Interface\\Icons\\INV_Misc_Coin_01", title = "GD_S6_TITLE", say = "GD_S6_SAY", items = {
		{ label = "GD_I_BAGS", desc = "GD_I_BAGS_D", keys = { { "bags.on", false }, { "ah.bags", false } } },
		{ label = "GD_I_AH", desc = "GD_I_AH_D", keys = { { "ah.tooltip", false }, { "ah.panel", false } } },
		{ label = "GD_I_UP", desc = "GD_I_UP_D", keys = { { "up.tab", false }, { "up.questMarks", false }, { "up.huntNotice", false } } },
		{ label = "GD_I_PROF", desc = "GD_I_PROF_D", keys = { { "prof.mini", false }, { "prof.helpers", false } } },
	} },
	{ icon = "Interface\\Icons\\INV_Gizmo_01", title = "GD_S7_TITLE", say = "GD_S7_SAY", items = {
		{ label = "GD_I_AUTOQ", desc = "GD_I_AUTOQ_D", keys = { { "auto.quests", false }, { "auto.gossip", false } } },
		{ label = "GD_I_AUTOV", desc = "GD_I_AUTOV_D", keys = { { "auto.junk", false }, { "auto.repair", false } } },
		{ label = "GD_I_AUTOR", desc = "GD_I_AUTOR_D", keys = { { "auto.res", false } } },
	} },
	{ icon = "Interface\\Icons\\Trade_Engineering", title = "GD_END_TITLE", say = "GD_END_SAY", finish = true },
}

-- desligados também na instalação nova, mas sem item no guia (ficam nas abas)
G.QUIET = {
	{ "leaveBeside", false }, { "frames.widget", false }, { "frames.itemLevels", false },
	{ "chat.learn", false }, { "chat.notebook", false },
}

------------------------------------------------------------------------
-- caminhos "a.b" no NS.db / NS.DEFAULTS
------------------------------------------------------------------------
local function Walk(root, path)
	local t, last = root, nil
	for part in path:gmatch("[^%.]+") do
		if last then
			if type(t[last]) ~= "table" then return nil end
			t = t[last]
		end
		last = part
	end
	return t, last
end
function G.Get(path)
	local t, k = Walk(NS.db, path)
	if t then return t[k] end
end
function G.Set(path, v)
	local t, k = Walk(NS.db, path)
	if t then t[k] = v end
end
function G.Default(path)
	local t, k = Walk(NS.DEFAULTS, path)
	if t then return t[k] end
end

function G.IsOn(item)
	local k = item.keys[1]
	return G.Get(k[1]) ~= k[2]
end
function G.SetOn(item, on)
	for _, k in ipairs(item.keys) do
		if on then G.Set(k[1], G.Default(k[1])) else G.Set(k[1], k[2]) end
	end
	-- contorno: ligou = a Engenhoca volta a cuidar do destaque do jogo
	if item.keys[1][1] == "enabled" then
		if on then
			NS.db.outline = true
			NS.db.outlineGame = nil
		else
			NS.db.outlineGame = true
		end
	end
end

-- instalação nova: tudo o que muda o jogo começa desligado
function G.Fresh(db)
	for _, st in ipairs(G.STEPS) do
		for _, it in ipairs(st.items or {}) do G.SetOn(it, false) end
	end
	for _, k in ipairs(G.QUIET) do G.Set(k[1], k[2]) end
	db.guide = "new"
end

------------------------------------------------------------------------
-- A janela
------------------------------------------------------------------------
local W, H = 560, 440
local f, step, snap

local function Snapshot()
	local t = { lang = NS.db.lang or "auto" }
	for _, st in ipairs(G.STEPS) do
		for _, it in ipairs(st.items or {}) do t[it.label] = G.IsOn(it) end
	end
	return t
end
function G.Changed()
	if not snap then return false end
	if (NS.db.lang or "auto") ~= snap.lang then return true end
	for _, st in ipairs(G.STEPS) do
		for _, it in ipairs(st.items or {}) do
			if G.IsOn(it) ~= snap[it.label] then return true end
		end
	end
	return false
end

local function Done()
	if NS.db then NS.db.guide = "done" end
	if f then f:Hide() end
end

local Paint

local function Build()
	f = CreateFrame("Frame", "BugigangaGuide", UIParent)
	f:SetSize(W, H)
	f:SetPoint("CENTER", 0, 40)
	f:SetFrameStrata("DIALOG")
	f:SetClampedToScreen(true)
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	UI.Shadow(f)
	UI.Box(f, C.line, C.bg)
	tinsert(UISpecialFrames, "BugigangaGuide") -- Esc fecha (= pular)
	f:SetScript("OnHide", function() if NS.db and NS.db.guide == "new" then NS.db.guide = "done" end end)

	f.head = UI.Label(f, "", "GameFontNormal", C.gold)
	f.head:SetPoint("TOPLEFT", 18, -14)
	f.count = UI.Label(f, "", "GameFontHighlightSmall", C.muted)
	f.count:SetPoint("TOPRIGHT", -44, -16)
	f.close = UI.CloseButton(f, 22)
	f.close:SetPoint("TOPRIGHT", -10, -10)
	f.close:SetScript("OnClick", Done)
	local line = UI.Tex(f, "ARTWORK", C.line)
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", 14, -38)
	line:SetPoint("TOPRIGHT", -14, -38)

	-- figura do passo
	f.iconBox = CreateFrame("Frame", nil, f)
	f.iconBox:SetSize(72, 72)
	f.iconBox:SetPoint("TOPLEFT", 22, -58)
	UI.Box(f.iconBox, C.gold, { 0, 0, 0, 1 })
	f.icon = f.iconBox:CreateTexture(nil, "ARTWORK")
	f.icon:SetPoint("TOPLEFT", 1, -1)
	f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

	local x = 22 + 72 + 20
	f.title = UI.Label(f, "", "GameFontNormalLarge", C.gold)
	f.title:SetPoint("TOPLEFT", x, -58)
	f.say = UI.Label(f, "", "GameFontHighlight", C.white)
	f.say:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
	f.say:SetPoint("RIGHT", f, "RIGHT", -24, 0)
	f.say:SetSpacing(2)
	f.text = UI.Label(f, "", "GameFontHighlightSmall", C.muted)
	f.text:SetPoint("RIGHT", f, "RIGHT", -24, 0)
	f.text:SetSpacing(2)
	f.x = x

	-- idioma (só no primeiro passo): troca na hora
	f.langLabel = UI.Label(f, "", "GameFontHighlight", C.text)
	f.langChips = UI.Chips(f, 0, 0, 92, {
		{ "auto", "Auto" }, { "pt", "Português" }, { "en", "English" }, { "es", "Español" },
	}, function() return NS.db.lang or "auto" end, function(v)
		NS.db.lang = v ~= "auto" and v or nil
		NS.SetLang(NS.db.lang)
		Paint()
	end)

	f.checks = {}

	-- rodapé
	local foot = UI.Tex(f, "ARTWORK", C.line)
	foot:SetHeight(1)
	foot:SetPoint("BOTTOMLEFT", 14, 52)
	foot:SetPoint("BOTTOMRIGHT", -14, 52)
	f.skip = UI.Button(f, 170, 28, "", "flat")
	f.skip:SetPoint("BOTTOMLEFT", 18, 14)
	f.skip:SetScript("OnClick", Done)
	f.next = UI.Button(f, 170, 28, "", "primary")
	f.next:SetPoint("BOTTOMRIGHT", -18, 14)
	f.back = UI.Button(f, 100, 28, "")
	f.back:SetPoint("RIGHT", f.next, "LEFT", -8, 0)
	f.back:SetScript("OnClick", function() step = math.max(1, step - 1); Paint() end)
	f.next:SetScript("OnClick", function()
		local st = G.STEPS[step]
		if st.finish then
			NS.db.guide = "done"
			if G.Changed() and ReloadUI then
				ReloadUI()
			else
				f:Hide()
				NS.ToggleMenu()
			end
			return
		end
		step = math.min(#G.STEPS, step + 1)
		Paint()
	end)
	-- bolinhas do progresso
	f.dots = {}
	for i = 1, #G.STEPS do
		local d = UI.Tex(f, "ARTWORK", C.line)
		d:SetSize(8, 8)
		d:SetPoint("BOTTOM", f, "BOTTOM", (i - (#G.STEPS + 1) / 2) * 14, 64)
		f.dots[i] = d
	end
end

local function Items(st)
	local out = {}
	for _, it in ipairs(st.items or {}) do
		if not it.only or it.only() then out[#out + 1] = it end
	end
	return out
end

Paint = function()
	local st = G.STEPS[step]
	f.head:SetText(L.GD_TITLE)
	f.count:SetText(string.format(L.GD_STEP, step, #G.STEPS))
	f.icon:SetTexture(st.icon)
	f.title:SetText(L[st.title])
	f.say:SetText(L[st.say])
	for i, d in ipairs(f.dots) do UI.Paint(d, i == step and C.gold or C.line) end

	local y = -58 - 26 - math.max(30, f.say:GetStringHeight() or 30) - 18
	-- texto embaixo da fala
	local txt
	if st.welcome then txt = L.GD_W_TEXT
	elseif st.finish then txt = G.Changed() and L.GD_END_CHANGED or L.GD_END_SAME end
	f.text:ClearAllPoints()
	f.text:SetPoint("TOPLEFT", f, "TOPLEFT", f.x, y)
	f.text:SetPoint("RIGHT", f, "RIGHT", -24, 0)
	f.text:SetText(txt or "")
	f.text:SetShown(txt ~= nil)
	if txt then y = y - (f.text:GetStringHeight() or 14) - 18 end

	-- idioma
	f.langLabel:SetShown(st.welcome == true)
	for _, b in ipairs(f.langChips) do b:SetShown(st.welcome == true) end
	if st.welcome then
		f.langLabel:SetText(L.GD_LANG)
		f.langLabel:ClearAllPoints()
		f.langLabel:SetPoint("TOPLEFT", f, "TOPLEFT", f.x, y)
		for i, b in ipairs(f.langChips) do
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", f, "TOPLEFT", f.x + (i - 1) % 2 * 100, y - 22 - math.floor((i - 1) / 2) * 32)
			b.Update()
		end
	end

	-- as chaves do passo
	for _, c in ipairs(f.checks) do c:Hide() end
	for i, it in ipairs(Items(st)) do
		local c = f.checks[i]
		if not c then
			c = UI.Check(f, "", function() return c.item and G.IsOn(c.item) end,
				function(v) if c.item then G.SetOn(c.item, v) end end, " ")
			c:SetWidth(W - f.x - 30)
			f.checks[i] = c
		end
		c.item = it
		c:ClearAllPoints()
		c:SetPoint("TOPLEFT", f, "TOPLEFT", f.x, y)
		c.label:SetText(L[it.label])
		if c.desc then c.desc:SetText(L[it.desc]) end
		c:Show()
		c.Update()
		y = y - 46
	end

	-- botões
	f.back:SetShown(step > 1)
	f.back.text:SetText(L.GD_BACK)
	if st.welcome then
		f.skip.text:SetText(L.GD_SKIP_ALL)
		f.next.text:SetText(L.GD_START)
	elseif st.finish then
		f.skip.text:SetText(L.GD_CLOSE)
		f.next.text:SetText(G.Changed() and L.GD_APPLY or L.GD_OPEN)
	else
		f.skip.text:SetText(L.GD_SKIP)
		f.next.text:SetText(L.GD_NEXT)
	end
end
G.Paint = function() if f then Paint() end end

function G.Open()
	if not NS.db then return end
	if not f then Build() end
	step = 1
	snap = Snapshot()
	Paint()
	f:Show()
end

-- primeiro login de quem instalou agora: abre sozinho (depois de a tela assentar)
do
	local ev = CreateFrame("Frame")
	ev:RegisterEvent("PLAYER_ENTERING_WORLD")
	ev:SetScript("OnEvent", function(self)
		self:UnregisterEvent("PLAYER_ENTERING_WORLD")
		if not (NS.db and NS.db.guide == "new") then return end
		if C_Timer and C_Timer.After then C_Timer.After(2, G.Open) else G.Open() end
	end)
end

NS.Slash = NS.Slash or {}
NS.Slash.guia = function() G.Open() end
NS.Slash.guide = NS.Slash.guia
NS.Slash["guía"] = NS.Slash.guia
