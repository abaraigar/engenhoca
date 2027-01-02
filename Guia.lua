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

-- cada item: { label, desc, keys = { { caminho, valor desligado } }, only = função (opcional),
-- pv = qual exemplo desenhado (o mesmo da aba, NS.Previews) }
G.STEPS = {
	{ icon = "Interface\\Icons\\Trade_Engineering", title = "GD_W_TITLE", say = "GD_W_SAY", text = "GD_W_TEXT", welcome = true },
	{ icon = "Interface\\Icons\\Spell_Holy_MindVision", title = "GD_S1_TITLE", say = "GD_S1_SAY", items = {
		{ label = "GD_I_OUTLINE", pv = "outline", desc = "GD_I_OUTLINE_D", keys = { { "enabled", false } } },
		{ label = "GD_I_PERF", pv = "perf", desc = "GD_I_PERF_D", keys = { { "fps", false }, { "ping", false } } },
		{ label = "GD_I_SWING", pv = "swing", desc = "GD_I_SWING_D", keys = { { "swing", false }, { "lag", false } } },
	} },
	{ icon = "Interface\\Icons\\Spell_Holy_FlashHeal", title = "GD_S2_TITLE", say = "GD_S2_SAY", items = {
		{ label = "GD_I_COLORS", pv = "colors", desc = "GD_I_COLORS_D", keys = { { "frames.playerName", false }, { "frames.playerBorder", false },
			{ "frames.targetName", false }, { "frames.targetBorder", false }, { "frames.partyColor", false } } },
		{ label = "GD_I_CLICKS", desc = "GD_I_CLICKS_D", keys = { { "clicks.enabled", false } } },
	} },
	{ icon = "Interface\\Icons\\Spell_Nature_TimeStop", title = "GD_S3_TITLE", say = "GD_S3_SAY", items = {
		{ label = "GD_I_CD", pv = "cd", desc = "GD_I_CD_D", keys = { { "cooldowns.enabled", false }, { "cooldowns.buffGlow", false } } },
		{ label = "GD_I_CUT", pv = "cut", desc = "GD_I_CUT_D", keys = { { "cut.on", false } } },
		{ label = "GD_I_METER", pv = "meter", desc = "GD_I_METER_D", keys = { { "meter.kind", "game" } } },
	} },
	{ icon = "Interface\\Icons\\INV_Letter_15", title = "GD_S4_TITLE", say = "GD_S4_SAY", items = {
		{ label = "GD_I_CHAT", pv = "chat", desc = "GD_I_CHAT_D", keys = { { "chat.on", false }, { "chat.shortChannels", false },
			{ "chat.rollTab", false }, { "chat.rollPeek", false }, { "chat.friendAlerts", "all" }, { "chat.combat", "all" } } },
		-- a tradução do chat é para quem lê em português
		{ label = "GD_I_GLOSS", desc = "GD_I_GLOSS_D", keys = { { "chat.gloss", false }, { "chat.phrases", false } },
			only = function() return NS.LANG == "pt" end },
		-- jogando em inglês ou espanhol: o contrário, ajuda com o português
		{ label = "GD_I_GLOSS_PT", desc = "GD_I_GLOSS_PT_D", keys = { { "chat.gloss", false } },
			only = function() return NS.LANG ~= "pt" end },
	} },
	{ icon = "Interface\\Icons\\INV_Misc_Map_01", title = "GD_S5_TITLE", say = "GD_S5_SAY", items = {
		{ label = "GD_I_MAP", pv = "map", desc = "GD_I_MAP_D", keys = { { "map.enabled", false }, { "map.reveal", false }, { "map.zoneInfo", false } } },
		{ label = "GD_I_QUESTS", pv = "quests", desc = "GD_I_QUESTS_D", keys = { { "quests.plateIcon", false }, { "quests.arrow", "off" },
			{ "quests.progress", false }, { "quests.itemGlow", false }, { "quests.useCorpse", false } } },
		{ label = "GD_I_FIND", pv = "find", desc = "GD_I_FIND_D", keys = { { "findBtn", false } } },
	} },
	{ icon = "Interface\\Icons\\INV_Misc_Coin_01", title = "GD_S6_TITLE", say = "GD_S6_SAY", items = {
		{ label = "GD_I_BAGS", desc = "GD_I_BAGS_D", keys = { { "bags.on", false }, { "ah.bags", false } } },
		{ label = "GD_I_AH", pv = "ah", desc = "GD_I_AH_D", keys = { { "ah.tooltip", false }, { "ah.panel", false } } },
		{ label = "GD_I_UP", pv = "up", desc = "GD_I_UP_D", keys = { { "up.tab", false }, { "up.questMarks", false }, { "up.huntNotice", false }, { "up.dgWin", false } } },
		{ label = "GD_I_PROF", desc = "GD_I_PROF_D", keys = { { "prof.mini", false }, { "prof.helpers", false } } },
		-- pesca: muda a tecla Espaço e o som enquanto a vara está na mão, então só com o "sim" do jogador
		{ label = "GD_I_FISH", desc = "GD_I_FISH_D", keys = { { "prof.fish", false } } },
	} },
	{ icon = "Interface\\Icons\\INV_Gizmo_01", title = "GD_S7_TITLE", say = "GD_S7_SAY", items = {
		{ label = "GD_I_AUTOQ", pv = "autoq", desc = "GD_I_AUTOQ_D", keys = { { "auto.quests", false }, { "auto.gossip", false } } },
		{ label = "GD_I_AUTOV", pv = "autov", desc = "GD_I_AUTOV_D", keys = { { "auto.junk", false }, { "auto.repair", false } } },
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
local W, H = 800, 470
local STAGE_W = NS.PREV_W + 24 -- (o exemplo fica a 12 da borda, como nos cartões)
local f, step, snap, shownItem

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

------------------------------------------------------------------------
-- O desenho ao lado (os exemplos das abas, montados só quando aparecem)
------------------------------------------------------------------------
-- enquanto o exemplo se desenha, as chaves da opção ficam "ligadas": o
-- guia mostra como fica com a opção, mesmo que ela esteja desligada
local function AsOn(item, fn)
	local old = {}
	for i, k in ipairs(item.keys) do old[i] = G.Get(k[1]); G.Set(k[1], G.Default(k[1])) end
	local ok, err = pcall(fn)
	for i, k in ipairs(item.keys) do G.Set(k[1], old[i]) end
	return ok, err
end

local function Refresh(view, item)
	if not (view and view.track) then return end
	AsOn(item, function()
		for _, w in ipairs(view.track) do
			if w.Update then pcall(w.Update) end
		end
	end)
end

local function View(item)
	local key = item and item.pv
	local build = key and NS.Previews and NS.Previews[key]
	if not build then return nil end
	local views = f.stage.views
	if views[key] ~= nil then return views[key] or nil end
	local card = CreateFrame("Frame", nil, f.stage)
	card:SetAllPoints()
	card.track = {}
	-- sem o "Desligado" por cima (aqui o exemplo mostra a opção ligada)
	local saveTrack, saveOff = UI.track, UI.PreviewOff
	UI.track = card.track
	UI.PreviewOff = function(p)
		local o = saveOff(p)
		o:Hide()
		o.Show, o.SetShown = function() end, function() end
		return o
	end
	local ok = AsOn(item, function() build(card) end)
	UI.track, UI.PreviewOff = saveTrack, saveOff
	if not ok then
		card:Hide()
		views[key] = false -- (deu erro: fica a figura do passo)
		return nil
	end
	views[key] = card
	return card
end

-- mostra o desenho da opção (nil = a figura do passo)
local function ShowItem(item, row)
	shownItem = item
	local view = View(item)
	for _, v in pairs(f.stage.views) do
		if v then v:SetShown(v == view) end
	end
	f.iconBox:SetShown(view == nil)
	if view then Refresh(view, item) end
	f.stageName:SetText(view and L[item.label] or "")
	f.mark:SetShown(row ~= nil)
	f.markBar:SetShown(row ~= nil)
	if row then
		f.mark:ClearAllPoints()
		f.mark:SetPoint("TOPLEFT", row, "TOPLEFT", -8, 4)
		f.mark:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 4, -4)
		f.markBar:ClearAllPoints()
		f.markBar:SetPoint("TOPLEFT", f.mark, "TOPLEFT")
		f.markBar:SetPoint("BOTTOMLEFT", f.mark, "BOTTOMLEFT")
	end
end
G.ShowItem = function(item) if f then ShowItem(item) end end
G.Shown = function() return shownItem end

local function Build()
	f = CreateFrame("Frame", "EngenhocaGuide", UIParent)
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
	tinsert(UISpecialFrames, "EngenhocaGuide") -- Esc fecha (= pular)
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

	-- à direita, o desenho: o exemplo da opção (o mesmo da aba) ou a figura do passo
	f.stage = CreateFrame("Frame", nil, f)
	f.stage:SetPoint("TOPRIGHT", -14, -46)
	f.stage:SetPoint("BOTTOMRIGHT", -14, 104)
	f.stage:SetWidth(STAGE_W)
	f.stage.views = {}
	f.iconBox = CreateFrame("Frame", nil, f.stage)
	f.iconBox:SetSize(96, 96)
	f.iconBox:SetPoint("CENTER", 0, 10)
	UI.Box(f.iconBox, C.gold, { 0, 0, 0, 1 })
	f.icon = f.iconBox:CreateTexture(nil, "ARTWORK")
	f.icon:SetPoint("TOPLEFT", 1, -1)
	f.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	-- de qual opção é o desenho
	f.stageName = UI.Label(f, "", "GameFontNormalSmall", C.gold)
	f.stageName:SetPoint("TOP", f.stage, "BOTTOM", 0, 2)
	f.stageName:SetWidth(STAGE_W - 8)
	-- marca da opção que está no desenho
	f.mark = UI.Tex(f, "BORDER", { 1, 0.82, 0, 0.07 }, 2)
	f.markBar = UI.Tex(f, "ARTWORK", C.gold)
	f.markBar:SetWidth(2)

	local x = 24
	f.right = -(STAGE_W + 14 + 18) -- borda direita do texto (antes do desenho)
	f.title = UI.Label(f, "", "GameFontNormalLarge", C.gold)
	f.title:SetPoint("TOPLEFT", x, -58)
	f.say = UI.Label(f, "", "GameFontHighlight", C.white)
	f.say:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
	f.say:SetPoint("RIGHT", f, "RIGHT", f.right, 0)
	f.say:SetSpacing(2)
	f.text = UI.Label(f, "", "GameFontHighlightSmall", C.muted)
	f.text:SetPoint("RIGHT", f, "RIGHT", f.right, 0)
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
	f.text:SetPoint("RIGHT", f, "RIGHT", f.right, 0)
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
				function(v)
					if not c.item then return end
					G.SetOn(c.item, v)
					ShowItem(c.item, c) -- (clicar também mostra o desenho dela)
				end, " ")
			c:SetWidth(W - f.x + f.right)
			-- passar o mouse: o desenho ao lado passa a ser o desta opção
			c:HookScript("OnEnter", function() if c.item then ShowItem(c.item, c) end end)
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
	-- o desenho da primeira opção (ou a figura do passo)
	local first = Items(st)[1]
	ShowItem(first, first and f.checks[1] or nil)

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

------------------------------------------------------------------------
-- /engenhoca desempenho: quem está pesando (o medidor de addons do próprio jogo)
-- /engenhoca desempenho medir: cronometra as funções da Engenhoca por uns minutos
-- e mostra as mais lentas (para achar engasgos que vêm de tempos em tempos)
-- O vigia (P.Watch) olha sozinho a cada 5 s e anota em EngenhocaDB.perfLog, fora das
-- opções: um registro por dia e versão, com o peso em cada lugar. Se a Engenhoca pesar
-- de verdade, liga a medição por 3 minutos, guarda as funções mais lentas e avisa.
------------------------------------------------------------------------
do
	local P = { on = false, stat = {}, since = 0 }
	NS.Perf = P
	local function Metric(name, key)
		local AP, E = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
		if not (AP and AP.GetAddOnMetric and E and E[key]) then return nil end
		local ok, v = pcall(AP.GetAddOnMetric, name, E[key])
		return ok and type(v) == "number" and v or nil
	end
	-- as funções medidas, da mais lenta para a mais leve (key: "max" ou "total")
	function P.Slowest(key)
		local list = {}
		for name, s in pairs(P.stat) do list[#list + 1] = { name = name, s = s } end
		table.sort(list, function(a, b) return a.s[key] > b.s[key] end)
		return list
	end
	local function Report()
		NS.Print("desempenho dos addons (medidor do jogo, desde que o jogo abriu):")
		if not (C_AddOnProfiler and C_AddOnProfiler.GetAddOnMetric) then
			print("   este jogo não tem o medidor de addons")
		else
			local rows = {}
			local n = (C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetNumAddOns()) or 0
			for i = 1, n do
				local okI, name = pcall(C_AddOns.GetAddOnInfo, i)
				local loaded = okI and name and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name)
				if loaded then
					local peak = Metric(name, "PeakTime") or 0
					rows[#rows + 1] = { name = name, peak = peak, o50 = Metric(name, "CountTimeOver50Ms") or 0,
						o10 = Metric(name, "CountTimeOver10Ms") or 0, avg = Metric(name, "RecentAverageTime") or 0 }
				end
			end
			table.sort(rows, function(a, b)
				if a.o50 ~= b.o50 then return a.o50 > b.o50 end
				return a.peak > b.peak
			end)
			for i = 1, math.min(8, #rows) do
				local r = rows[i]
				print(string.format("   %d. %s: travou >50ms %d vezes, >10ms %d | pior %.0f ms | média agora %.2f ms",
					i, r.name, r.o50, r.o10, r.peak, r.avg))
			end
		end
		P.PrintLog()
		if next(P.stat) then
			local list = P.Slowest("max")
			print(string.format("   Engenhoca, funções mais lentas (medindo há %ds):", math.floor(GetTime() - P.since)))
			for i = 1, math.min(10, #list) do
				local e = list[i]
				print(string.format("      %s: pior %.1f ms | %d vezes, %d acima de 10 ms | total %.0f ms",
					e.name, e.s.max, e.s.n, e.s.slow, e.s.total))
			end
		elseif not P.on then
			print("   para achar a parte da Engenhoca: /engenhoca desempenho medir (e jogue uns minutos)")
		end
	end
	local function Finish(name, t0, ...)
		local dt = debugprofilestop() - t0
		local s = P.stat[name]
		if not s then s = { max = 0, n = 0, slow = 0, total = 0 } P.stat[name] = s end
		s.n = s.n + 1
		s.total = s.total + dt
		if dt > s.max then s.max = dt end
		if dt > 10 then s.slow = s.slow + 1 end
		return ...
	end
	local SKIP = { L = true, UI = true, C = true, db = true, DEFAULTS = true, Slash = true, Perf = true, LangBig = true }
	-- troca as funções pelas cronometradas; devolve quantas
	local function Start()
		P.on, P.since, P.saved = true, GetTime(), {}
		for mname, mod in pairs(NS) do
			if type(mname) == "string" and type(mod) == "table" and not SKIP[mname] and mod ~= NS then
				for fname, fn in pairs(mod) do
					if type(fname) == "string" and type(fn) == "function" then
						local label = mname .. "." .. fname
						local new = function(...)
							if not P.on then return fn(...) end
							return Finish(label, debugprofilestop(), fn(...))
						end
						mod[fname] = new
						P.saved[#P.saved + 1] = { mod, fname, fn, new }
					end
				end
			end
		end
		return #P.saved
	end
	-- devolve as originais (quem foi trocada por outra no meio do caminho fica como está)
	local function Stop()
		P.on = false
		for _, s in ipairs(P.saved or {}) do
			if rawget(s[1], s[2]) == s[4] then s[1][s[2]] = s[3] end
		end
		P.saved = nil
	end
	local function Measure()
		if P.on then
			P.auto = nil -- (estava medindo sozinha: agora continua até o /reload)
			NS.Print("já está medindo; /engenhoca desempenho mostra o resultado")
			return
		end
		if not debugprofilestop then NS.Print("este jogo não deixa cronometrar") return end
		NS.Print(string.format("medindo %d funções. Jogue alguns minutos onde engasga e digite /engenhoca desempenho (um /reload para de medir)", Start()))
	end

	-- O vigia ---------------------------------------------------------------
	-- STEP: de quanto em quanto olha; CALM: depois de uma tela de carregamento não conta
	-- (todo addon trabalha muito ali); HEAVY: ms por quadro, média de 1 minuto;
	-- STALLS: engasgos nossos acima de 50 ms na sessão; TEST: quanto dura a medição
	local W = { STEP = 5, CALM = 20, MID = 1, HEAVY = 3, STALLS = 3, TEST = 180, DAYS = 14, EVENTS = 15, stalls = 0, last = {} }
	P.W = W
	local WINDOWS = { "WorldMapFrame", "AuctionHouseFrame", "MailFrame", "BankFrame", "MerchantFrame", "ProfessionsFrame",
		"EngenhocaMenu", "EngenhocaHistory", "EngenhocaProfRoute", "EngenhocaProfGuide", "EngenhocaReport" }
	local PLACES = { { "city", "cidade" }, { "world", "mundo" }, { "party", "masmorra" }, { "raid", "raide" }, { "pvp", "campo de batalha" }, { "arena", "arena" } }
	local function App(fn, key)
		local AP, E = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
		if not (AP and AP[fn] and E and E[key]) then return nil end
		local ok, v = pcall(AP[fn], E[key])
		return ok and type(v) == "number" and v or nil
	end
	local function Clean(v)
		if issecretvalue and issecretvalue(v) then return nil end
		return v
	end
	local function Place()
		local ok, _, kind = pcall(IsInInstance)
		kind = ok and Clean(kind) or "none"
		if kind ~= "party" and kind ~= "raid" and kind ~= "pvp" and kind ~= "arena" then
			local okR, rest = pcall(IsResting)
			kind = okR and Clean(rest) and "city" or "world"
		end
		return kind, InCombatLockdown() and true or false
	end
	-- o registro de hoje com esta versão
	local function Today()
		local db = NS.db
		if type(db) ~= "table" then return nil end
		if type(db.perfLog) ~= "table" then db.perfLog = {} end
		local log, day = db.perfLog, date("%Y-%m-%d")
		local r = log[1]
		if not (type(r) == "table" and r.day == day and r.v == NS.VERSION and type(r.at) == "table") then
			r = { day = day, v = NS.VERSION, at = {}, ev = {} }
			table.insert(log, 1, r)
			while #log > W.DAYS do table.remove(log) end
		end
		return r
	end
	-- "light" | "mid" | "heavy" e os ms por quadro de agora
	function P.Level()
		local ms = Metric("Engenhoca", "RecentAverageTime")
		if not ms then return nil end
		return ms >= W.HEAVY and "heavy" or ms >= W.MID and "mid" or "light", ms, W.stalls
	end
	local function Tell(r)
		if InCombatLockdown() then W.tell = r return end
		W.tell = nil
		NS.Print(L.PERF_HEAVY)
	end
	local function EndTest()
		if not (P.on and P.auto) then return end
		local r, by = P.auto, P.Slowest("total")
		P.auto = nil
		Stop()
		r.fn = {}
		-- as que mais somam e as que mais demoram de uma vez só
		for _, list in ipairs({ by, P.Slowest("max") }) do
			for i = 1, math.min(8, #list) do
				local s = list[i].s
				r.fn[list[i].name] = { n = s.n, max = s.max, total = s.total, slow = s.slow }
			end
		end
		r.test = math.floor(GetTime() - P.since)
		Tell(r)
	end
	local function Heavy(r, why)
		if W.done then return end
		W.done = true -- (uma vez por sessão)
		r.heavy = why
		if P.on or not debugprofilestop then Tell(r) return end
		P.auto = r
		Start()
		C_Timer.After(W.TEST, EndTest)
	end
	function P.Watch()
		if W.tell and not InCombatLockdown() then Tell(W.tell) end
		local ms, app = Metric("Engenhoca", "RecentAverageTime"), App("GetApplicationMetric", "RecentAverageTime")
		if not (ms and app) then return end
		-- os contadores do jogo só sobem: o que vale é quanto subiram desde a última olhada
		local now = { o10 = Metric("Engenhoca", "CountTimeOver10Ms") or 0, o50 = Metric("Engenhoca", "CountTimeOver50Ms") or 0,
			g50 = App("GetApplicationMetric", "CountTimeOver50Ms") or 0 }
		local was = W.was
		W.was = now
		if not was or GetTime() < (W.calm or 0) then wipe(W.last) return end
		local r = Today()
		if not r then return end
		local place, combat = Place()
		local key = place .. (combat and "+" or "")
		local s = r.at[key]
		if not s then
			s = { n = 0, ms = 0, all = 0, app = 0, fps = 0, top = 0, o10 = 0, o50 = 0, g50 = 0 }
			r.at[key] = s
		end
		s.n, s.ms, s.app = s.n + 1, s.ms + ms, s.app + app
		s.all = s.all + (App("GetOverallMetric", "RecentAverageTime") or ms)
		s.fps = s.fps + (GetFramerate and GetFramerate() or 0)
		if ms > s.top then s.top = ms end
		local d50 = math.max(0, now.o50 - was.o50)
		s.o10, s.o50, s.g50 = s.o10 + math.max(0, now.o10 - was.o10), s.o50 + d50, s.g50 + math.max(0, now.g50 - was.g50)
		if d50 > 0 then
			W.stalls = W.stalls + d50
			local open = {}
			for _, f in ipairs(WINDOWS) do
				local w = rawget(_G, f)
				if w and w.IsShown and Clean(w:IsShown()) then open[#open + 1] = f end
			end
			table.insert(r.ev, 1, { t = date("%H:%M:%S"), at = key, n = d50, open = table.concat(open, ",") })
			while #r.ev > W.EVENTS do table.remove(r.ev) end
		end
		-- (com a medição ligada o peso sobe um pouco: não serve para decidir)
		if P.on then wipe(W.last) return end
		W.last[#W.last + 1] = ms
		if #W.last > 60 / W.STEP then table.remove(W.last, 1) end
		if W.stalls >= W.STALLS then Heavy(r, "stall") return end
		if #W.last >= 60 / W.STEP then
			local sum = 0
			for _, v in ipairs(W.last) do sum = sum + v end
			if sum / #W.last >= W.HEAVY then Heavy(r, "avg") end
		end
	end
	function P.PrintLog()
		local r = NS.db and type(NS.db.perfLog) == "table" and NS.db.perfLog[1]
		if not (r and type(r.at) == "table" and next(r.at)) then return end
		print(string.format("   Engenhoca em %s (v%s), ms por quadro:", r.day, tostring(r.v)))
		for _, p in ipairs(PLACES) do
			for _, c in ipairs({ "", "+" }) do
				local s = r.at[p[1] .. c]
				if s and s.n > 0 then
					print(string.format("      %s%s: %.2f ms (todos os addons %.2f, o jogo inteiro %.1f) | %.0f fps | engasgos >50ms: %d nossos de %d",
						p[2], c == "+" and " em combate" or "", s.ms / s.n, s.all / s.n, s.app / s.n, s.fps / s.n, s.o50, s.g50))
				end
			end
		end
	end
	if C_Timer and C_Timer.NewTicker then
		local ev = CreateFrame("Frame")
		ev:RegisterEvent("PLAYER_ENTERING_WORLD")
		pcall(ev.RegisterEvent, ev, "LOADING_SCREEN_DISABLED")
		ev:SetScript("OnEvent", function()
			W.calm = GetTime() + W.CALM
			if not W.ticker then W.ticker = C_Timer.NewTicker(W.STEP, function() pcall(P.Watch) end) end
		end)
	end
	NS.Slash = NS.Slash or {}
	NS.Slash.desempenho = Report
	NS.Slash["desempenho medir"] = Measure
end
