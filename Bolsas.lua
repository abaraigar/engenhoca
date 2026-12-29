-- Engenhoca - Bolsas e Banco: uma janela só com tudo das bolsas, separado em
-- seções (equipamento, consumível, missão, materiais...) e, como no Baganator,
-- as seções Leiloar / Vender / Descartar (a mesma conta da dica e do leilão).
-- Busca pelo nome, ouro e quanto vale o que está para leiloar/vender embaixo;
-- o ícone de bolsa no topo mostra os espaços das bolsas (arrastar uma bolsa
-- nova ali troca). Peças de um conjunto salvo ficam na seção Conjuntos.
--
-- O banco abre do mesmo jeito (as abas do banco do personagem juntas, em
-- seções), com o botão "Guardar materiais".
--
-- Os botões de item são os do PRÓPRIO jogo (ContainerFrameItemButtonTemplate):
-- clicar, usar, arrastar, dica, recarga e vender no comerciante funcionam
-- igual à bolsa normal. A bolsa do jogo continua existindo: quando ela tenta
-- aparecer (B, Shift+B, botões das bolsas, comerciante...), some e a nossa
-- aparece no lugar. Com o Baganator ligado, a nossa não assume (para não
-- abrir duas).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local BG = {}
NS.Bags = BG

NS.DEFAULTS.bags = {
	on = true,     -- a bolsa da Engenhoca no lugar da do jogo
	cols = 10,     -- itens por linha
	bankCols = 14, -- itens por linha no banco
	size = 36,     -- tamanho de cada item
	ilvl = true,   -- nível do item no equipamento
	sort = "quality", -- ordem dentro de cada seção: "quality" | "name" | "type" (vale para bolsas e banco)
	-- pos / bankPos = { point, x, y } depois de arrastar
}
local function D() return NS.db.bags end
local function Locked() return InCombatLockdown and InCombatLockdown() or false end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end

local GAP, PAD, HEAD_H, TOP, FOOT = 4, 12, 18, 62, 34
local BAGS = { 0, 1, 2, 3, 4 }
-- (bolsa de reagentes do jogo, se existir)
local REAGENT_BAG = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
if REAGENT_BAG then BAGS[#BAGS + 1] = REAGENT_BAG end
-- os espaços onde se põe bolsa (a mochila não troca)
local SLOT_BAGS = { 1, 2, 3, 4 }
if REAGENT_BAG then SLOT_BAGS[#SLOT_BAGS + 1] = REAGENT_BAG end

-- seções, na ordem em que aparecem
local SECTIONS = {
	{ key = "set", label = "BAG_S_SET" },
	{ key = "gear", label = "BAG_S_GEAR" },
	{ key = "cons", label = "BAG_S_CONS" },
	{ key = "quest", label = "BAG_S_QUEST" },
	{ key = "prof", label = "BAG_S_PROF", tip = "BAG_S_PROF_TT" },
	{ key = "trade", label = "BAG_S_TRADE", tip = "BAG_S_TRADE_TT" },
	{ key = "reag", label = "BAG_S_REAG" },
	{ key = "recipe", label = "BAG_S_RECIPE" },
	{ key = "misc", label = "BAG_S_MISC" },
	{ key = "key", label = "BAG_S_KEY" },
	{ key = "ah", label = "BAG_S_AH" },
	{ key = "sell", label = "BAG_S_SELL" },
	{ key = "discard", label = "BAG_S_DISCARD" },
}
BG.SECTIONS = SECTIONS
local SEC_COLOR = { set = { 0.5, 0.8, 1 }, prof = { 0.45, 0.85, 0.75 }, ah = { 1, 0.82, 0.3 }, sell = { 1, 0.45, 0.35 }, discard = { 0.7, 0.55, 0.95 } }

------------------------------------------------------------------------
-- O que tem nas bolsas / no banco
------------------------------------------------------------------------
local function Instant(id)
	local fn = (C_Item and C_Item.GetItemInfoInstant) or rawget(_G, "GetItemInfoInstant")
	if not fn then return nil end
	local ok, _, _, _, loc, _, cid, sid = pcall(fn, id)
	if ok then return cid, sid, loc end
end

-- seção de um item (classe do jogo; Leiloar/Vender/Descartar pela conta do
-- leilão). Peça de um conjunto salvo (gerenciador de equipamento): Conjuntos.
function BG.SectionOf(info, questInfo, inSet)
	if inSet then return "set" end
	local AH = NS.Leilao
	-- pedido por uma missão que você tem agora vem antes de tudo (mesmo que a rota
	-- de profissão também use: vender sem querer faria perder o progresso da missão)
	if AH and AH.ForActiveQuest then
		local okQ, q = pcall(AH.ForActiveQuest, info.itemID)
		if okQ and q then return "quest" end
	end
	if AH and AH.Classify then
		local ok, cat, why = pcall(AH.Classify, info.itemID, info.isBound)
		if ok and (cat == "ah" or cat == "sell" or cat == "discard") then return cat end
		-- a rota das suas profissões ainda vai usar (guia de Profissões)
		if ok and cat == "keep" and NS.Prof and NS.Prof.Needs then
			local okN, needs = pcall(NS.Prof.Needs)
			if okN and type(needs) == "table" and needs[info.itemID] then return "prof" end
		end
	end
	if questInfo and (questInfo.isQuestItem or questInfo.questID) then return "quest" end
	local cid, _, loc = Instant(info.itemID)
	if cid == 12 then return "quest" end
	if (cid == 2 or cid == 4) and loc and loc ~= "" and loc ~= "INVTYPE_BAG" and loc ~= "INVTYPE_NON_EQUIP_IGNORE" then return "gear" end
	if cid == 0 then return "cons" end
	if cid == 7 then return "trade" end
	if cid == 5 then return "reag" end
	if cid == 9 then return "recipe" end
	if cid == 13 then return "key" end
	return "misc"
end

-- as abas do banco do personagem (as compradas); sem a API nova, os lugares
-- de banco que o jogo tiver (a mesma lista do Patrimônio)
local function BankTabs()
	local out = {}
	local BT = Enum and Enum.BankType
	if C_Bank and C_Bank.FetchPurchasedBankTabData and BT and BT.Character then
		local ok, tabs = pcall(C_Bank.FetchPurchasedBankTabData, BT.Character)
		if ok and type(tabs) == "table" then
			for _, t in ipairs(tabs) do
				if type(t) == "table" and type(t.ID) == "number" then out[#out + 1] = t.ID end
			end
		end
	end
	if #out == 0 and NS.Lucro and NS.Lucro.BankBags then
		local ok, list = pcall(NS.Lucro.BankBags)
		if ok and type(list) == "table" then out = list end
	end
	return out
end
BG.BankTabs = BankTabs

-- Ordem dentro de cada seção (botão da vassoura no topo; clique: próxima,
-- botão direito: anterior). A Pedra de Regresso vem sempre primeiro.
local SORTS = { "quality", "name", "type" }
BG.SORTS = SORTS
local FIRST = { [6948] = true } -- Pedra de Regresso
local HEARTH_SPELL = 8690
local function IsFirst(id)
	if FIRST[id] then return true end
	local fn = (C_Item and C_Item.GetItemSpell) or rawget(_G, "GetItemSpell")
	if not fn then return false end
	local ok, _, spell = pcall(fn, id)
	return ok and spell == HEARTH_SPELL or false
end
local function SortMode()
	local m = NS.db and D().sort
	for _, k in ipairs(SORTS) do if k == m then return m end end
	return "quality"
end
BG.SortMode = SortMode

local function Before(a, b)
	if a.first ~= b.first then return a.first end
	local mode = SortMode()
	local qa, qb = tonumber(a.info.quality) or 0, tonumber(b.info.quality) or 0
	if mode == "type" then
		if a.cid ~= b.cid then return a.cid < b.cid end
		if a.sid ~= b.sid then return a.sid < b.sid end
		if qa ~= qb then return qa > qb end
	elseif mode == "quality" then
		if qa ~= qb then return qa > qb end
	end
	if a.name ~= b.name then return a.name < b.name end
	if a.bag ~= b.bag then return a.bag < b.bag end
	return a.slot < b.slot
end

-- Bolsa especial (só aceita um tipo de item): "ammo" (aljava/munição),
-- "soul", "keys", "prof" (profissão) ou "reagent". nil = bolsa comum.
-- (o jogo diz "inventário cheio" mesmo com espaço livre nelas)
local FAMILY = { { 3, "ammo" }, { 4, "soul" }, { 256, "keys" } }
function BG.SpecialBag(bag)
	if bag == 0 or bag == BACKPACK_CONTAINER then return nil end
	if REAGENT_BAG and bag == REAGENT_BAG then return "reagent" end
	local CC = C_Container
	if CC and CC.GetContainerNumFreeSlots then
		local ok, _, fam = pcall(CC.GetContainerNumFreeSlots, bag)
		if ok and type(fam) == "number" and not IsSecret(fam) and fam ~= 0 then
			local band = bit and bit.band
			if band then
				for _, f in ipairs(FAMILY) do
					if band(fam, f[1]) ~= 0 then return f[2] end
				end
			end
			return "prof"
		end
	end
	-- (sem a família: pela classe da bolsa equipada; 11 = aljava/munição)
	if CC and CC.ContainerIDToInventoryID and GetInventoryItemID then
		local okI, inv = pcall(CC.ContainerIDToInventoryID, bag)
		local id = okI and inv and GetInventoryItemID("player", inv)
		if id then
			local cid, sid = Instant(id)
			if cid == 11 then return "ammo" end
			if cid == 1 and sid and sid ~= 0 then return "prof" end
		end
	end
end

-- lista: { bag, slot, info, sec, name } (itens) e os espaços livres
-- (espaço livre de bolsa especial vem com .special)
function BG.Scan(list)
	list = list or BAGS
	local CC = C_Container
	local items, free = {}, {}
	if not (CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo) then return items, free end
	for _, bag in ipairs(list) do
		local okN, n = pcall(CC.GetContainerNumSlots, bag)
		local special = (okN and tonumber(n) or 0) > 0 and BG.SpecialBag(bag) or nil
		for slot = 1, (okN and tonumber(n) or 0) do
			local ok, info = pcall(CC.GetContainerItemInfo, bag, slot)
			if ok and type(info) == "table" and info.itemID then
				local okQ, q = false, nil
				if CC.GetContainerItemQuestInfo then okQ, q = pcall(CC.GetContainerItemQuestInfo, bag, slot) end
				local okS, inSet, setList = false, false, nil
				if CC.GetContainerItemEquipmentSetInfo then okS, inSet, setList = pcall(CC.GetContainerItemEquipmentSetInfo, bag, slot) end
				local name = info.itemName
				if not name and info.hyperlink then name = info.hyperlink:match("%[(.-)%]") end
				local cid, sid = Instant(info.itemID)
				items[#items + 1] = { bag = bag, slot = slot, info = info, quest = okQ and q or nil,
					sec = BG.SectionOf(info, okQ and q or nil, okS and inSet == true), name = name or "",
					cid = tonumber(cid) or 99, sid = tonumber(sid) or 99, first = IsFirst(info.itemID),
					setName = okS and inSet == true and type(setList) == "string" and setList:match("^%s*(.-)%s*$") or nil }
			else
				free[#free + 1] = { bag = bag, slot = slot, special = special }
			end
		end
	end
	-- dentro de cada seção: a ordem escolhida (a Pedra de Regresso primeiro)
	table.sort(items, Before)
	return items, free
end

------------------------------------------------------------------------
-- As janelas (bolsas e banco usam o mesmo desenho)
------------------------------------------------------------------------
local panes = {}
local function NewPane(kind, frame, prefix, bags)
	local p = { kind = kind, frame = frame, prefix = prefix, bags = bags, buttons = {}, heads = {}, pending = false }
	panes[#panes + 1] = p
	return p
end
local PB = NewPane("bags", "EngenhocaBags", "EngenhocaBagItem", function() return BAGS end)
local PK = NewPane("bank", "EngenhocaBank", "EngenhocaBankItem", BankTabs)
BG.panes = { bags = PB, bank = PK }

local syncing, GameOpen -- (definidos mais abaixo; usados pela janela)
local bankOpen = false
local CloseBankNow, PaintSlots

local function Size() return math.max(28, math.min(48, tonumber(D().size) or 36)) end
local function Cols(p)
	if p and p.kind == "bank" then return math.max(8, math.min(24, tonumber(D().bankCols) or 14)) end
	return math.max(6, math.min(16, tonumber(D().cols) or 10))
end

-- Usar item (clique direito): o jogo pergunta ao banco dele "que tipo de banco está
-- aberto?" mesmo com o banco FECHADO, porque o painel de dentro (BankPanel) continua
-- "mostrado" dentro da janela escondida. Se a última abertura do banco ficou manchada
-- (fechar/abrir as bolsas por aqui mancha o estado delas, e o banco lê isso ao abrir),
-- o tipo guardado vem manchado e usar receita/magia era bloqueado até o /reload
-- ("Engenhoca tentou executar uma ação...", UseContainerItem). Então, só durante o
-- clique e só com o banco fechado, o painel fica escondido: o jogo nem lê o tipo.
-- Como a janela de fora já está escondida, isto não dispara nada do banco.
local panelOff
local function PanelBack()
	local bp = panelOff
	if not bp then return end
	if InCombatLockdown() and bp:IsProtected() then return end -- (volta ao sair do combate)
	panelOff = nil
	bp:Show()
end
local function PanelHide()
	local bf = rawget(_G, "BankFrame")
	local bp = bf and bf.BankPanel
	if panelOff or not bp or bf:IsShown() or not bp:IsShown() then return end
	if InCombatLockdown() and bp:IsProtected() then return end
	panelOff = bp
	bp:Hide()
end
do
	-- em combate um painel protegido não pode ser mexido: esconde na entrada e devolve na saída
	local ev = CreateFrame("Frame")
	ev:RegisterEvent("PLAYER_REGEN_DISABLED")
	ev:RegisterEvent("PLAYER_REGEN_ENABLED")
	ev:SetScript("OnEvent", function(_, event)
		if event == "PLAYER_REGEN_ENABLED" then PanelBack() return end
		local bp = rawget(_G, "BankFrame") and BankFrame.BankPanel
		if bp and bp:IsProtected() then PanelHide() end
	end)
end

-- botão de item do jogo (um por espaço mostrado; criado fora de combate)
local function GetButton(p, i)
	local b = p.buttons[i]
	if b then return b end
	if Locked() then return nil end
	local ok, nb = pcall(CreateFrame, "ItemButton", p.prefix .. i, p.win.content, "ContainerFrameItemButtonTemplate")
	if not ok or not nb then
		nb = CreateFrame("Button", p.prefix .. i, p.win.content)
	end
	b = nb
	-- nível do item (equipamento), no canto de cima
	b.ilvlText = b:CreateFontString(nil, "OVERLAY")
	b.ilvlText:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
	b.ilvlText:SetPoint("TOPLEFT", 2, -2)
	b.ilvlText:SetTextColor(1, 1, 1)
	b.bugOwner = p
	b:HookScript("PreClick", function(_, button)
		if button ~= "RightButton" then return end
		PanelHide()
		if panelOff then C_Timer.After(0, PanelBack) end -- (garantia, se o PostClick não vier)
	end)
	b:HookScript("PostClick", PanelBack)
	p.buttons[i] = b
	return b
end

-- um quadro por bolsa, com o número dela (SetID): o botão do jogo acha a bolsa
-- pelo quadro-pai. Gravar a bolsa no próprio botão (SetBagID) deixava o valor
-- "do addon", e usar um item que lança magia era bloqueado pelo jogo
-- ("Engenhoca tentou executar uma ação que foi bloqueada").
local function Holder(p, bag)
	p.holders = p.holders or {}
	local h = p.holders[bag]
	if not h then
		h = CreateFrame("Frame", nil, p.win.content)
		h:SetAllPoints(p.win.content)
		h:SetID(bag)
		p.holders[bag] = h
	end
	return h
end

local function Fill(b, e)
	local info = e.info
	local p = b.bugOwner
	if p then
		local h = Holder(p, e.bag)
		if b:GetParent() ~= h then b:SetParent(h) end
	end
	b:SetID(e.slot)
	-- (se este cliente não ler a bolsa do quadro-pai, grava no botão como antes)
	local okB, got = false, nil
	if b.GetBagID then okB, got = pcall(b.GetBagID, b) end
	if not p or not okB or got ~= e.bag then
		if b.SetBagID then b:SetBagID(e.bag) else b.bagID = e.bag end
	end
	b.bugBag, b.bugSlot = e.bag, e.slot
	if SetItemButtonTexture then SetItemButtonTexture(b, info and info.iconFileID) end
	if SetItemButtonCount then SetItemButtonCount(b, info and info.stackCount or 0) end
	if SetItemButtonQuality then pcall(SetItemButtonQuality, b, info and info.quality, info and info.hyperlink) end
	if SetItemButtonDesaturated then SetItemButtonDesaturated(b, info and info.isLocked) end
	if b.SetHasItem then pcall(b.SetHasItem, b, info and info.iconFileID) end
	if b.UpdateQuestItem then
		local q = e.quest
		pcall(b.UpdateQuestItem, b, q and q.isQuestItem, q and q.questID, q and q.isActive)
	end
	if b.UpdateNewItem then pcall(b.UpdateNewItem, b, info and info.quality) end
	if b.UpdateJunkItem then pcall(b.UpdateJunkItem, b, info and info.quality, info and info.hasNoValue) end
	if b.UpdateCooldown then pcall(b.UpdateCooldown, b, info and info.iconFileID) end
	-- nível do item: só no equipamento
	local lv = ""
	if info and e.sec == "gear" and D().ilvl ~= false and info.hyperlink then
		local fn = C_Item and C_Item.GetDetailedItemLevelInfo or rawget(_G, "GetDetailedItemLevelInfo")
		local ok, il = pcall(fn, info.hyperlink)
		if ok and type(il) == "number" and not IsSecret(il) and il > 1 then lv = tostring(math.floor(il + 0.5)) end
	end
	b.ilvlText:SetText(lv)
	b:Show()
end

local function Head(p, i)
	local h = p.heads[i]
	if h then return h end
	local content = p.win.content
	h = UI.Label(content, "", "GameFontNormalSmall", C.gold)
	h.count = UI.Label(content, "", "GameFontHighlightSmall", C.muted)
	h.count:SetPoint("LEFT", h, "RIGHT", 6, 0)
	h.line = content:CreateTexture(nil, "ARTWORK")
	h.line:SetHeight(1)
	h.line:SetColorTexture(C.line[1], C.line[2], C.line[3], 0.7)
	-- dica do grupo (passar o mouse no título): só nos grupos que precisam explicar
	h.hit = CreateFrame("Frame", nil, content)
	h.hit:SetPoint("TOPLEFT", h, "TOPLEFT", -2, 2)
	h.hit:SetPoint("BOTTOMRIGHT", h.count, "BOTTOMRIGHT", 2, -2)
	h.hit:SetScript("OnEnter", function(self)
		if not h.tip then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
		GameTooltip:SetText(h:GetText() or "", 1, 0.82, 0.2)
		GameTooltip:AddLine(h.tip, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	h.hit:SetScript("OnLeave", function() GameTooltip:Hide() end)
	p.heads[i] = h
	return h
end

-- a busca: o que não bate fica apagado
local function Matches(e, q)
	if q == "" then return true end
	return (e.name or ""):lower():find(q, 1, true) ~= nil
end

-- aceso = bate com a busca e (passando o mouse num espaço de bolsa) é daquela bolsa
local function ApplyAlpha(p)
	for _, b in ipairs(p.buttons) do
		if b:IsShown() then
			local lit = b.bugMatch ~= false and (p.hoverBag == nil or b.bugBag == p.hoverBag)
			b:SetAlpha(lit and 1 or 0.25)
		end
	end
end

-- rolagem (só quando não cabe na tela)
local function SetScroll(win, v)
	local max = win.scrollMax or 0
	v = math.max(0, math.min(max, tonumber(v) or 0))
	win.scrollPos = v
	if win.scroll.SetVerticalScroll then win.scroll:SetVerticalScroll(v) end
	local th = win.thumb
	if max <= 0 then th:Hide() return end
	local viewH = win.viewH or 1
	local h = math.max(20, viewH * viewH / (viewH + max))
	th:SetHeight(h)
	th:ClearAllPoints()
	th:SetPoint("TOPLEFT", win.scroll, "TOPRIGHT", 4, -((viewH - h) * v / max))
	th:Show()
end

local function Layout(p)
	p = p or PB
	local win = p.win
	if not (win and win:IsShown()) then return end
	local items, free = BG.Scan(p.bags())
	local size, cols = Size(), Cols(p)
	local step = size + GAP
	local width = cols * step - GAP
	local q = (win.search:GetText() or ""):lower()
	-- agrupa
	local bySec = {}
	for _, e in ipairs(items) do
		bySec[e.sec] = bySec[e.sec] or {}
		table.insert(bySec[e.sec], e)
	end
	local y, bi, hi = 0, 0, 0
	local function Header(text, n, col, tip)
		hi = hi + 1
		local h = Head(p, hi)
		h:ClearAllPoints()
		h:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -y)
		h:SetTextColor(col[1], col[2], col[3])
		h:SetText(text)
		h.count:SetText(n)
		h.line:ClearAllPoints()
		h.line:SetPoint("LEFT", h.count, "RIGHT", 8, 0)
		h.line:SetPoint("RIGHT", win.content, "LEFT", width, 0)
		h:Show(); h.count:Show(); h.line:Show()
		h.tip = tip
		h.hit:EnableMouse(tip ~= nil)
		h.hit:Show()
		y = y + HEAD_H
	end
	-- peças de conjunto: uma seção com o nome de cada conjunto ("Conjunto Healer")
	local groups = {}
	for _, s in ipairs(SECTIONS) do
		local list = bySec[s.key]
		if list and #list > 0 and s.key == "set" then
			local by, names = {}, {}
			for _, e in ipairs(list) do
				local nm = e.setName ~= "" and e.setName or false
				if not by[nm] then by[nm] = {}; names[#names + 1] = nm end
				table.insert(by[nm], e)
			end
			table.sort(names, function(a, b)
				if not a or not b then return b == false and a ~= false end
				return a < b
			end)
			for _, nm in ipairs(names) do
				local title = L[s.label]
				if nm then title = (nm:find(",", 1, true) and L.BAG_S_SETS_N or L.BAG_S_SET_N):format(nm) end
				groups[#groups + 1] = { key = s.key, title = title, list = by[nm] }
			end
		elseif list and #list > 0 then
			groups[#groups + 1] = { key = s.key, title = L[s.label], list = list, tip = s.tip and L[s.tip] }
		end
	end
	for _, g in ipairs(groups) do
		local list = g.list
		do
			Header(g.title, #list, SEC_COLOR[g.key] or C.gold, g.tip)
			for k, e in ipairs(list) do
				local b = GetButton(p, bi + 1)
				if not b then
					if not p.pending then NS.Print(L.BAG_COMBAT_WAIT) end
					p.pending = true
					break
				end
				bi = bi + 1
				b:SetSize(size, size)
				b:ClearAllPoints()
				b:SetPoint("TOPLEFT", win.content, "TOPLEFT", ((k - 1) % cols) * step, -(y + math.floor((k - 1) / cols) * step))
				Fill(b, e)
				b.bugMatch = Matches(e, q)
			end
			y = y + math.ceil(#list / cols) * step + 6
		end
	end
	-- espaço livre: um botão (o 1º espaço vazio) para soltar itens, com quantos
	-- sobram. Só conta bolsa comum; o das especiais (aljava, reagentes...) vai
	-- à parte, porque o jogo diz "inventário cheio" mesmo com ele sobrando.
	local general, extra, order = {}, {}, {}
	for _, fr in ipairs(free) do
		if fr.special then
			if not extra[fr.special] then order[#order + 1] = fr.special end
			extra[fr.special] = (extra[fr.special] or 0) + 1
		else
			general[#general + 1] = fr
		end
	end
	local countText, tip = tostring(#general), nil
	if #order > 0 then
		local parts, lines = {}, { L.BAG_FREE_TIP }
		for _, k in ipairs(order) do
			parts[#parts + 1] = string.format("+%d %s", extra[k], L["BAG_SP_" .. k])
			lines[#lines + 1] = string.format("%s: %d", L["BAG_SPL_" .. k], extra[k])
		end
		countText = countText .. "   (" .. table.concat(parts, " · ") .. ")"
		tip = table.concat(lines, "\n")
	end
	Header(L.BAG_S_FREE, countText, #general == 0 and C.warn or C.muted, tip)
	free = (#general > 0) and general or free
	if free[1] then
		local b = GetButton(p, bi + 1)
		if b then
			bi = bi + 1
			b:SetSize(size, size)
			b:ClearAllPoints()
			b:SetPoint("TOPLEFT", win.content, "TOPLEFT", 0, -y)
			Fill(b, { bag = free[1].bag, slot = free[1].slot, info = nil, sec = "free" })
			if SetItemButtonCount then SetItemButtonCount(b, #general > 0 and #general or #free) end
			b.bugMatch = true
			y = y + step
		else
			p.pending = true
		end
	end
	-- sobras
	for i = bi + 1, #p.buttons do p.buttons[i]:Hide() end
	for i = hi + 1, #p.heads do p.heads[i]:Hide(); p.heads[i].count:Hide(); p.heads[i].line:Hide(); p.heads[i].hit:Hide() end
	ApplyAlpha(p)
	-- tamanho: até onde cabe na tela; o resto rola
	local screenH = tonumber(UIParent and UIParent:GetHeight()) or 768
	local maxH = math.max(160, screenH - TOP - FOOT - 80)
	local viewH = math.max(1, math.min(y, maxH))
	win.content:SetSize(width, math.max(1, y))
	win.scroll:SetSize(width, viewH)
	win.viewH = viewH
	win.scrollMax = math.max(0, y - viewH)
	SetScroll(win, win.scrollPos or 0)
	win:SetSize(width + PAD * 2, viewH + TOP + FOOT)
	if p.kind == "bags" then
		BG.PaintFoot(#free)
		PaintSlots()
	else
		BG.PaintBankFoot()
	end
end
function BG.Layout() Layout(PB) end
function BG.LayoutBank() Layout(PK) end

function BG.PaintFoot(nfree)
	local win = PB.win
	if not win then return end
	local AH = NS.Leilao
	local money = GetMoney and GetMoney() or 0
	local fmt = AH and AH.Money or function(c) return tostring(c) end
	win.money:SetText(fmt(money))
	local ah, vend = 0, 0
	if AH and AH.Baganator and AH.Baganator.Totals then
		local ok, a, v = pcall(AH.Baganator.Totals)
		if ok then ah, vend = a or 0, v or 0 end
	end
	win.worth:SetText(string.format(L.BAG_WORTH, fmt(math.floor(ah)), fmt(math.floor(vend))))
end

function BG.PaintBankFoot()
	local win = PK.win
	if not (win and win.worth) then return end
	local AH = NS.Leilao
	local fmt = AH and AH.Money or function(c) return tostring(c) end
	local ahAll, vendAll, ahMark, vendMark, top = 0, 0, 0, 0, {}
	if AH and AH.BankTotals then
		local ok, a, v, am, vm, tp = pcall(AH.BankTotals, BankTabs())
		if ok then ahAll, vendAll, ahMark, vendMark, top = a or 0, v or 0, am or 0, vm or 0, tp or {} end
	end
	win.bankVals = { ahAll, vendAll, ahMark, vendMark, top }
	win.worth:SetText(string.format(L.BANK_WORTH, fmt(math.floor(ahAll)), fmt(math.floor(vendAll))))
	if win.worthHit then win.worthHit:SetWidth(math.max(60, math.ceil((win.worth:GetStringWidth() or 120) + 8))) end
end

------------------------------------------------------------------------
-- Espaços das bolsas (abrem pelo ícone de bolsa no topo da janela): arrastar
-- uma bolsa ali troca; passar o mouse acende só os itens daquela bolsa
------------------------------------------------------------------------
local EMPTY_BAG = "Interface\\PaperDoll\\UI-PaperDoll-Slot-Bag"
local function InvOf(bag)
	local f = C_Container and C_Container.ContainerIDToInventoryID
	if not f then return nil end
	local ok, inv = pcall(f, bag)
	if ok and type(inv) == "number" then return inv end
end
local function NumSlots(bag)
	local f = C_Container and C_Container.GetContainerNumSlots
	local ok, n = false, 0
	if f then ok, n = pcall(f, bag) end
	return ok and tonumber(n) or 0
end
local function BagLabel(bag)
	if REAGENT_BAG and bag == REAGENT_BAG then return L.BAG_SLOT_REAG end
	return string.format(L.BAG_SLOT_N, bag)
end

local function SlotButton(parent, bag, i)
	local s = CreateFrame("Button", "EngenhocaBagSlot" .. i, parent)
	s:SetSize(24, 24)
	s.bag = bag
	s.icon = s:CreateTexture(nil, "ARTWORK")
	s.icon:SetAllPoints()
	s.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	s.num = s:CreateFontString(nil, "OVERLAY")
	s.num:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
	s.num:SetPoint("BOTTOMRIGHT", -1, 1)
	s.num:SetTextColor(1, 1, 1)
	local hl = s:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.15)
	if s.RegisterForDrag then s:RegisterForDrag("LeftButton") end
	if s.RegisterForClicks then s:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
	local function Put()
		local inv = InvOf(s.bag)
		if inv and PutItemInBag then pcall(PutItemInBag, inv) end
	end
	local function Take()
		local inv = InvOf(s.bag)
		if inv and PickupBagFromSlot then pcall(PickupBagFromSlot, inv) end
	end
	s:SetScript("OnClick", function()
		if CursorHasItem and CursorHasItem() then Put() else Take() end
	end)
	s:SetScript("OnReceiveDrag", Put)
	s:SetScript("OnDragStart", Take)
	s:SetScript("OnEnter", function(self)
		PB.hoverBag = self.bag
		ApplyAlpha(PB)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		local inv = InvOf(self.bag)
		local has = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
		if has and GameTooltip.SetInventoryItem then
			GameTooltip:SetInventoryItem("player", inv)
		else
			GameTooltip:AddLine(BagLabel(self.bag), 1, 0.82, 0)
			GameTooltip:AddLine(L.BAG_SLOT_EMPTY, 0.7, 0.7, 0.7)
		end
		GameTooltip:AddLine(L.BAG_SLOT_TT, 0.6, 0.8, 1, true)
		GameTooltip:Show()
	end)
	s:SetScript("OnLeave", function()
		PB.hoverBag = nil
		ApplyAlpha(PB)
		GameTooltip:Hide()
	end)
	return s
end

-- Banco por abas (este cliente): a 1ª aba do personagem é o próprio banco
-- (sem bolsa); as outras são os espaços de bolsa, cada uma do tamanho da
-- bolsa posta nela. Comprar espaço = comprar a próxima aba (C_Bank).
-- Sem a API nova: o jeito antigo (GetNumBankSlots / PurchaseSlot).
local function CharBank()
	local BT = Enum and Enum.BankType
	local B = Enum and Enum.BagIndex
	if C_Bank and BT and BT.Character and B and B.CharacterBankTab_1 then return BT.Character end
end
local function BankCall(fn, ...)
	local f = C_Bank and C_Bank[fn]
	if not f then return nil end
	local ok, a = pcall(f, ...)
	if ok then return a end
end

local function BankBagInvOf(idx, bag)
	local inv = InvOf(bag)
	if inv then return inv end
	local bt = CharBank()
	if bt then
		inv = BankCall("BankBagTypeAndIDToInvSlot", bt, idx)
		if type(inv) == "number" then return inv end
	elseif BankButtonIDToInvSlotID then
		local ok, v = pcall(BankButtonIDToInvSlotID, idx, 1)
		if ok and type(v) == "number" then return v end
	end
end

local function BankBagList()
	local out = {}
	local bt = CharBank()
	if bt then
		local B = Enum.BagIndex
		local max = tonumber(BankCall("FetchMaxNumBankTabs", bt)) or 0
		if max < 2 then max = 8 end
		for i = 2, max do
			local id = B["CharacterBankTab_" .. i]
			if type(id) == "number" then out[#out + 1] = id end
		end
		return out
	end
	local n = tonumber(rawget(_G, "NUM_BANKBAGSLOTS")) or 7
	local first = (Enum and Enum.BagIndex and Enum.BagIndex.BankBag_1)
		or ((tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4) + 1)
	for i = 1, n do out[i] = first + i - 1 end
	return out
end

-- quais espaços já são seus (abas compradas, ou os N primeiros no jeito antigo)
local function BankOwned()
	local bt = CharBank()
	if bt then
		local set, known = {}, false
		local ids = BankCall("FetchPurchasedBankTabIDs", bt)
		if type(ids) ~= "table" then
			local data = BankCall("FetchPurchasedBankTabData", bt)
			if type(data) == "table" then
				ids = {}
				for _, t in ipairs(data) do if type(t) == "table" then ids[#ids + 1] = t.ID end end
			end
		end
		if type(ids) == "table" then
			known = true
			for _, id in ipairs(ids) do if type(id) == "number" then set[id] = true end end
		end
		return function(_, bag) return (not known) or set[bag] == true end
	end
	local n
	if GetNumBankSlots then
		local ok, v = pcall(GetNumBankSlots)
		if ok and type(v) == "number" then n = v end
	end
	return function(idx) return n == nil or idx <= n end
end

-- a próxima compra: custo (nil = não há o que comprar ou o jogo não deixa)
local function NextBuy()
	local bt = CharBank()
	if bt then
		if BankCall("HasMaxBankTabs", bt) == true then return nil end
		local d = BankCall("FetchNextPurchasableBankTabData", bt)
		local cost = type(d) == "table" and tonumber(d.tabCost) or nil
		if cost then return cost, d.canAfford ~= false end
		return nil
	end
	if GetNumBankSlots and PurchaseSlot then
		local ok, num, full = pcall(GetNumBankSlots)
		if ok and not full then return (GetBankSlotCost and GetBankSlotCost(num)) or 0, true end
	end
end

local function CoinText(c)
	local fmt = GetCoinTextureString or function(v) return math.floor(v / 10000) .. "g" end
	return fmt(c or 0)
end

-- comprar mais um espaço: confirma com o preço; a aba nova vem pelo C_Bank
local function BuyBankSlot()
	local cost, afford = NextBuy()
	if not cost then return end
	if afford == false then NS.Print(L.BANK_BUY_POOR) return end
	-- (banco por abas: só a interface da Blizzard pode comprar; quem compra é o botão
	-- "Comprar" da janela, que aperta o botão de compra do próprio jogo)
	if CharBank() then
		NS.Print(L.BANK_BUY_USE)
		return
	end
	if BankFrame then BankFrame.nextSlotCost = cost end
	if StaticPopup_Show and StaticPopupDialogs and StaticPopupDialogs.CONFIRM_BUY_BANK_SLOT then
		StaticPopup_Show("CONFIRM_BUY_BANK_SLOT")
	else
		pcall(PurchaseSlot)
	end
end

local function BankSlotButton(parent, bag, idx)
	local s = CreateFrame("Button", "EngenhocaBankBagSlot" .. idx, parent)
	s:SetSize(26, 26)
	s.bag, s.idx = bag, idx
	UI.Box(s, C.line, { 0.08, 0.07, 0.06, 0.95 })
	s.icon = s:CreateTexture(nil, "ARTWORK")
	s.icon:SetPoint("TOPLEFT", 1, -1); s.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	s.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	s.num = s:CreateFontString(nil, "OVERLAY")
	s.num:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
	s.num:SetPoint("BOTTOMRIGHT", -2, 2)
	s.num:SetTextColor(1, 1, 1)
	local hl = s:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.16)
	if s.RegisterForDrag then s:RegisterForDrag("LeftButton") end
	if s.RegisterForClicks then s:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
	local function IsOwned() return BankOwned()(s.idx, s.bag) end
	local function Put()
		if not IsOwned() then return end
		local inv = BankBagInvOf(s.idx, s.bag)
		if inv and PutItemInBag then pcall(PutItemInBag, inv) end
	end
	local function Take()
		if not IsOwned() then return end
		local inv = BankBagInvOf(s.idx, s.bag)
		if inv and PickupBagFromSlot then pcall(PickupBagFromSlot, inv) end
	end
	s:SetScript("OnClick", function()
		if not IsOwned() then
			-- (só o próximo espaço vende: compra em ordem)
			if s.nextBuy then BuyBankSlot() end
			return
		end
		if CursorHasItem and CursorHasItem() then Put() else Take() end
	end)
	s:SetScript("OnReceiveDrag", Put)
	s:SetScript("OnDragStart", Take)
	s:SetScript("OnEnter", function(self)
		if IsOwned() then
			PK.hoverBag = self.bag
			ApplyAlpha(PK)
		end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		if not IsOwned() then
			GameTooltip:AddLine(string.format(L.BANK_SLOT_LOCKED, self.idx), 1, 0.35, 0.35)
			local cost = NextBuy()
			if cost and self.nextBuy then
				GameTooltip:AddLine(string.format(L.BANK_SLOT_BUY_TT, CoinText(cost)), 1, 0.85, 0.3, true)
			elseif cost then
				GameTooltip:AddLine(L.BANK_SLOT_ORDER, 0.7, 0.7, 0.7, true)
			end
		else
			local inv = BankBagInvOf(self.idx, self.bag)
			local has = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
			if has and GameTooltip.SetInventoryItem then
				GameTooltip:SetInventoryItem("player", inv)
			else
				GameTooltip:AddLine(string.format(L.BAG_SLOT_N, self.idx), 1, 0.82, 0)
				GameTooltip:AddLine(L.BAG_SLOT_EMPTY, 0.7, 0.7, 0.7)
			end
			GameTooltip:AddLine(L.BAG_SLOT_TT, 0.6, 0.8, 1, true)
		end
		GameTooltip:Show()
	end)
	s:SetScript("OnLeave", function()
		PK.hoverBag = nil
		ApplyAlpha(PK)
		GameTooltip:Hide()
	end)
	return s
end

function PaintSlots()
	local win = PB.win
	if win and win.slots then
		for _, s in ipairs(win.slots) do
			local inv = InvOf(s.bag)
			local tex = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
			s.icon:SetTexture(tex or EMPTY_BAG)
			s.icon:SetDesaturated(not tex)
			local n = NumSlots(s.bag)
			s.num:SetText(n > 0 and tostring(n) or "")
		end
	end
	local bwin = PK.win
	if bwin and bwin.slots then
		local owns = BankOwned()
		local cost = NextBuy()
		local firstLocked = true
		for _, s in ipairs(bwin.slots) do
			local owned = owns(s.idx, s.bag)
			s.nextBuy = (not owned) and cost ~= nil and firstLocked or false
			if not owned then firstLocked = false end
			local inv = owned and BankBagInvOf(s.idx, s.bag) or nil
			local tex = inv and GetInventoryItemTexture and GetInventoryItemTexture("player", inv)
			s.icon:SetTexture(tex or EMPTY_BAG)
			s.icon:SetDesaturated(not tex)
			if owned then
				s.icon:SetVertexColor(1, 1, 1, 1)
				local n = NumSlots(s.bag)
				s.num:SetText(n > 0 and tostring(n) or "")
			else
				s.icon:SetVertexColor(0.85, 0.25, 0.25, 0.75)
				s.num:SetText("X")
			end
		end
		if bwin.buyBtn then
			local showBuy = cost ~= nil
			bwin.buyBtn:SetShown(showBuy)
			if showBuy then bwin.buyBtn:SetText(L.BANK_BUY .. " " .. CoinText(cost)) end
			if bwin.fly then
				local baseW = #bwin.slots * 30 + 14
				bwin.fly:SetSize(showBuy and (baseW + 132) or baseW, 38)
			end
		end
	end
end
BG.PaintSlots = PaintSlots

------------------------------------------------------------------------
-- Montar uma janela
------------------------------------------------------------------------
local function SavePos(p)
	local p1, _, _, x, y = p.win:GetPoint(1)
	if p.kind == "bank" then D().bankPos = { p1 or "TOPLEFT", x or 40, y or -110 }
	else D().pos = { p1 or "BOTTOMRIGHT", x or -60, y or 120 } end
end

local function Tip(btn, title, text)
	btn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(title, 1, 0.82, 0)
		GameTooltip:AddLine(text, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Build(p)
	if p.win then return p.win end
	local win = CreateFrame("Frame", p.frame, UIParent)
	p.win = win
	win:SetFrameStrata("HIGH")
	-- (clicou: vem para a frente das outras janelas da mesma camada)
	win:SetToplevel(true)
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", function(self) self:StopMovingOrSizing(); SavePos(p) end)
	UI.Box(win, C.line, { 0.05, 0.045, 0.04, 0.96 })
	local pos = p.kind == "bank" and D().bankPos or D().pos
	if type(pos) == "table" then
		win:SetPoint(pos[1], UIParent, pos[1], pos[2], pos[3])
	elseif p.kind == "bank" then
		win:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 40, -110)
	else
		win:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -60, 120)
	end
	win:SetSize(420, 300)
	win:Hide()
	tinsert(UISpecialFrames, p.frame) -- Esc fecha
	-- título com o seu nome
	win.title = UI.Label(win, "", "GameFontNormal", C.gold)
	win.title:SetPoint("TOPLEFT", PAD, -10)
	local close = UI.CloseButton(win, 18)
	close:SetPoint("TOPRIGHT", -6, -6)
	close:SetScript("OnClick", function()
		if p.kind == "bank" then BG.CloseBank() else BG.Hide() end
	end)
	-- banco: o X aperta o X da janela do banco do jogo (fora da tela), e é o jogo que
	-- fecha o banco. Fechar pelo addon manchava a próxima abertura do banco
	local gameClose = p.kind == "bank" and rawget(_G, "BankFrame") and BankFrame.CloseButton
	if gameClose and not Locked() then
		local sc = CreateFrame("Button", "EngenhocaBankCloseSecure", close, "SecureActionButtonTemplate")
		sc:SetAllPoints(close)
		sc:SetFrameLevel(close:GetFrameLevel() + 3)
		sc:RegisterForClicks("AnyUp", "AnyDown")
		sc:SetAttribute("type", "click")
		sc:SetAttribute("clickbutton", gameClose)
		-- (o banco do jogo já estava fechado: só some com a nossa)
		sc:SetScript("PostClick", function(_, _, down)
			if down or bankOpen then return end
			if PK.win and PK.win:IsShown() then syncing = true; PK.win:Hide(); syncing = false end
		end)
		sc:SetScript("OnEnter", function() if close.LockHighlight then close:LockHighlight() end end)
		sc:SetScript("OnLeave", function() if close.UnlockHighlight then close:UnlockHighlight() end end)
	end
	-- ordenar (a vassoura do "organizar" do jogo): clique = próxima ordem, direito = anterior
	local so = CreateFrame("Button", nil, win)
	so:SetSize(18, 18)
	if so.RegisterForClicks then so:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
	so.icon = so:CreateTexture(nil, "ARTWORK")
	so.icon:SetAllPoints()
	so.icon:SetTexture("Interface\\Icons\\INV_Pet_Broom")
	so.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local shl = so:CreateTexture(nil, "HIGHLIGHT")
	shl:SetAllPoints()
	shl:SetColorTexture(1, 1, 1, 0.2)
	local function SortTip(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L.BAG_SORT, 1, 0.82, 0)
		local cur = SortMode()
		for _, k in ipairs(SORTS) do
			local on = k == cur
			GameTooltip:AddLine((on and "> " or "   ") .. L["BAG_SORT_" .. k], on and 1 or 0.6, on and 0.82 or 0.6, on and 0 or 0.6)
		end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.BAG_SORT_TT, 1, 1, 1, true)
		GameTooltip:Show()
	end
	so:SetScript("OnClick", function(self, button)
		local cur, i = SortMode(), 1
		for k, v in ipairs(SORTS) do if v == cur then i = k end end
		i = button == "RightButton" and (i - 2) % #SORTS + 1 or i % #SORTS + 1
		D().sort = SORTS[i]
		-- (as duas janelas usam a mesma ordem)
		for _, q in ipairs(panes) do if q.win and q.win:IsShown() then Layout(q) end end
		SortTip(self)
	end)
	so:SetScript("OnEnter", SortTip)
	so:SetScript("OnLeave", function() GameTooltip:Hide() end)
	win.sortBtn = so
	-- busca
	local sb = CreateFrame("Frame", nil, win)
	sb:SetHeight(20)
	sb:SetPoint("TOPLEFT", PAD, -32)
	sb:SetPoint("TOPRIGHT", -PAD, -32)
	UI.Box(sb, C.line, C.inset)
	local eb = CreateFrame("EditBox", nil, sb)
	eb:SetPoint("TOPLEFT", 6, 0)
	eb:SetPoint("BOTTOMRIGHT", -6, 0)
	eb:SetAutoFocus(false)
	eb:SetFontObject("GameFontHighlightSmall")
	local hint = UI.Label(sb, L.BAG_SEARCH, "GameFontDisableSmall", C.muted)
	hint:SetPoint("LEFT", 6, 0)
	eb:SetScript("OnTextChanged", function(self)
		hint:SetShown((self:GetText() or "") == "")
		Layout(p)
	end)
	eb:SetScript("OnEscapePressed", function(self) self:SetText(""); self:ClearFocus() end)
	eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	win.search = eb
	-- itens (rolam quando não cabem na tela)
	win.scroll = CreateFrame("ScrollFrame", nil, win)
	win.scroll:SetPoint("TOPLEFT", PAD, -TOP)
	win.content = CreateFrame("Frame", nil, win.scroll)
	win.content:SetSize(1, 1)
	if win.scroll.SetScrollChild then win.scroll:SetScrollChild(win.content) end
	if win.scroll.EnableMouseWheel then win.scroll:EnableMouseWheel(true) end
	win.scroll:SetScript("OnMouseWheel", function(_, delta)
		SetScroll(win, (win.scrollPos or 0) - delta * (Size() + GAP) * 2)
	end)
	win.thumb = win:CreateTexture(nil, "OVERLAY")
	win.thumb:SetWidth(3)
	win.thumb:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.6)
	win.thumb:Hide()
	-- rodapé
	local foot = win:CreateTexture(nil, "BORDER")
	foot:SetPoint("BOTTOMLEFT", 1, 1)
	foot:SetPoint("BOTTOMRIGHT", -1, 1)
	foot:SetHeight(28)
	foot:SetColorTexture(0, 0, 0, 0.35)
	if p.kind == "bags" then
		-- ouro e quanto vale o que está para leiloar / vender
		win.money = UI.Label(win, "", "GameFontHighlight", C.text)
		win.money:SetPoint("BOTTOMRIGHT", -PAD, 9)
		win.worth = UI.Label(win, "", "GameFontHighlightSmall", C.muted)
		win.worth:SetPoint("BOTTOMLEFT", PAD, 10)
		-- ícone de bolsa no topo (ao lado do X): abre o quadrinho com os espaços das bolsas
		local bb = CreateFrame("Button", "EngenhocaBagSlotsToggle", win)
		bb:SetSize(18, 18)
		bb:SetPoint("RIGHT", close, "LEFT", -8, 0)
		so:SetPoint("RIGHT", bb, "LEFT", -6, 0)
		bb.icon = bb:CreateTexture(nil, "ARTWORK")
		bb.icon:SetAllPoints()
		bb.icon:SetTexture("Interface\\Buttons\\Button-Backpack-Up")
		local bhl = bb:CreateTexture(nil, "HIGHLIGHT")
		bhl:SetAllPoints()
		bhl:SetColorTexture(1, 1, 1, 0.2)
		Tip(bb, L.BAG_SLOTS, L.BAG_SLOTS_TT)
		local fly = CreateFrame("Frame", nil, win)
		fly:SetFrameStrata("DIALOG")
		UI.Box(fly, C.line, { 0.05, 0.045, 0.04, 0.97 })
		fly:SetPoint("BOTTOMRIGHT", win, "TOPRIGHT", 0, 4)
		fly:Hide()
		win.fly = fly
		win.slots = {}
		local prev, w = nil, 8
		for i, bag in ipairs(SLOT_BAGS) do
			local s = SlotButton(fly, bag, i)
			-- (a de reagentes um pouco separada: só aceita bolsa de reagentes)
			local gap = (REAGENT_BAG and bag == REAGENT_BAG) and 12 or 4
			if prev then s:SetPoint("LEFT", prev, "RIGHT", gap, 0); w = w + gap
			else s:SetPoint("LEFT", fly, "LEFT", 8, 0) end
			w = w + 24
			win.slots[i] = s
			prev = s
		end
		fly:SetSize(w + 8, 36)
		bb:SetScript("OnClick", function()
			fly:SetShown(not fly:IsShown())
			if fly:IsShown() then PaintSlots() end
		end)
		win.slotsBtn = bb
	else
		-- banco: ícone de bolsas do banco (trocar/comprar espaço) + vassoura + guardar materiais
		local bb = CreateFrame("Button", "EngenhocaBankSlotsToggle", win)
		bb:SetSize(18, 18)
		bb:SetPoint("RIGHT", close, "LEFT", -8, 0)
		so:SetPoint("RIGHT", bb, "LEFT", -6, 0)
		bb.icon = bb:CreateTexture(nil, "ARTWORK")
		bb.icon:SetAllPoints()
		bb.icon:SetTexture("Interface\\Buttons\\Button-Backpack-Up")
		local bhl = bb:CreateTexture(nil, "HIGHLIGHT")
		bhl:SetAllPoints()
		bhl:SetColorTexture(1, 1, 1, 0.2)
		Tip(bb, L.BANK_SLOTS, L.BANK_SLOTS_TT)
		local fly = CreateFrame("Frame", nil, win)
		fly:SetFrameStrata("DIALOG")
		UI.Box(fly, C.line, { 0.05, 0.045, 0.04, 0.97 })
		fly:SetPoint("BOTTOMRIGHT", win, "TOPRIGHT", 0, 4)
		fly:Hide()
		win.fly = fly
		win.slots = {}
		local bList = BankBagList()
		local prev
		for i, bag in ipairs(bList) do
			local s = BankSlotButton(fly, bag, i)
			if prev then s:SetPoint("LEFT", prev, "RIGHT", 4, 0)
			else s:SetPoint("LEFT", fly, "LEFT", 8, 0) end
			win.slots[i] = s
			prev = s
		end
		local buy = UI.Button(fly, 124, 22, L.BANK_BUY, "primary")
		if prev then buy:SetPoint("LEFT", prev, "RIGHT", 8, 0) else buy:SetPoint("LEFT", fly, "LEFT", 8, 0) end
		buy:SetScript("OnClick", BuyBankSlot)
		-- banco por abas: a compra só vale vinda da interface da Blizzard. O jogo tem um
		-- modelo de botão feito para addons (BankPanelPurchaseButtonScriptTemplate): ele
		-- abre a confirmação com o preço usando o tipo de banco que a gente grava nele
		-- (atributo), e não o "tipo de banco ativo" da janela do jogo, que podia estar
		-- manchado e fazia a compra ser bloqueada ("Engenhoca tentou executar uma ação...")
		local okScript, scr = false, nil
		if CharBank() then
			okScript, scr = pcall(CreateFrame, "Button", "EngenhocaBankBuyScript", buy, "BankPanelPurchaseButtonScriptTemplate")
		end
		if okScript and scr and scr.GetBankTypeForTabPurchase then
			scr:SetAllPoints(buy)
			scr:SetFrameLevel(buy:GetFrameLevel() + 3)
			scr:RegisterForClicks("LeftButtonUp")
			scr:SetAttribute("overrideBankType", CharBank())
			scr:SetScript("OnEnter", function()
				if buy.LockHighlight then buy:LockHighlight() end
				local fn = buy:GetScript("OnEnter")
				if fn then fn(buy) end
			end)
			scr:SetScript("OnLeave", function()
				if buy.UnlockHighlight then buy:UnlockHighlight() end
				GameTooltip:Hide()
			end)
			buy.secure = scr
		elseif CharBank() then
			-- (cliente sem esse modelo: um botão seguro aperta o botão de compra do jogo;
			-- sem ele, a janela do banco do jogo volta para a tela para comprar por ela)
			local sec = CreateFrame("Button", "EngenhocaBankBuySecure", buy, "SecureActionButtonTemplate")
			sec:SetAllPoints(buy)
			sec:SetFrameLevel(buy:GetFrameLevel() + 3)
			sec:RegisterForClicks("AnyUp", "AnyDown")
			sec:SetAttribute("type", "click")
			sec:SetScript("PreClick", function(self)
				if InCombatLockdown and InCombatLockdown() then return end
				local gb = BG.GameBuyButton()
				self:SetAttribute("clickbutton", gb)
				if not gb then
					BG.ShowGameBank()
					NS.Print(L.BANK_BUY_GAME)
				end
			end)
			-- apertou e a confirmação do jogo não apareceu: compra pela janela dele
			sec:SetScript("PostClick", function(self, _, down)
				if down or not self:GetAttribute("clickbutton") or not (C_Timer and C_Timer.After) then return end
				C_Timer.After(0.4, function()
					local pop = rawget(_G, "StaticPopup1")
					if pop and pop:IsShown() then return end
					if InCombatLockdown and InCombatLockdown() then return end
					BG.ShowGameBank()
					NS.Print(L.BANK_BUY_GAME)
				end)
			end)
			sec:SetScript("OnEnter", function()
				if buy.LockHighlight then buy:LockHighlight() end
				local fn = buy:GetScript("OnEnter")
				if fn then fn(buy) end
			end)
			sec:SetScript("OnLeave", function()
				if buy.UnlockHighlight then buy:UnlockHighlight() end
				GameTooltip:Hide()
			end)
			buy.secure = sec
		end
		buy:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(L.BANK_BUY_TT_T, 1, 0.82, 0)
			GameTooltip:AddLine(L.BANK_BUY_TT, 1, 1, 1, true)
			GameTooltip:Show()
		end)
		buy:HookScript("OnLeave", function() GameTooltip:Hide() end)
		buy:Hide()
		win.buyBtn = buy
		fly:SetSize(#bList * 30 + 14, 38)
		bb:SetScript("OnClick", function()
			fly:SetShown(not fly:IsShown())
			if fly:IsShown() then PaintSlots() end
		end)
		win.slotsBtn = bb

		local dep = UI.Button(win, 140, 20, L.BANK_DEPOSIT, "primary")
		dep:SetPoint("BOTTOMLEFT", PAD - 4, 5)
		dep:SetScript("OnClick", function() BG.Deposit() end)
		Tip(dep, L.BANK_DEPOSIT, L.BANK_DEPOSIT_TT)
		win.depBtn = dep
		win.status = UI.Label(win, "", "GameFontHighlightSmall", C.muted)
		win.status:SetPoint("LEFT", dep, "RIGHT", 10, 0)
		win.worth = UI.Label(win, "", "GameFontHighlightSmall", C.muted)
		win.worth:SetPoint("BOTTOMRIGHT", -PAD, 10)
		local wh = CreateFrame("Frame", nil, win)
		wh:SetPoint("RIGHT", win.worth, "RIGHT", 4, 0)
		wh:SetHeight(20)
		wh:SetWidth(140)
		wh:EnableMouse(true)
		wh:SetScript("OnEnter", function(self)
			local AH = NS.Leilao
			local v = win.bankVals or { 0, 0, 0, 0, {} }
			if AH and AH.BankTooltip then
				AH.BankTooltip(self, v[1], v[2], v[3], v[4], v[5])
			end
		end)
		wh:SetScript("OnLeave", function() GameTooltip:Hide() end)
		win.worthHit = wh
	end
	win:SetScript("OnShow", function()
		local who = (NS.FullName and NS.FullName("player")) or UnitName("player") or ""
		win.title:SetText(string.format(p.kind == "bank" and L.BANK_TITLE or L.BAG_TITLE, who))
		Layout(p)
	end)
	win:SetScript("OnHide", function()
		if win.search then win.search:ClearFocus() end
		if win.fly then win.fly:Hide() end
		if syncing then return end
		-- fechou pela nossa janela (X, Esc): fecha a do jogo também
		-- (banco: o X aperta o X do próprio banco do jogo e o Esc fecha a janela dele;
		-- pedir ao jogo daqui, pelo addon, manchava a próxima abertura do banco)
		if p.kind ~= "bank" and GameOpen() then BG.CloseGameBags() end
	end)
	return win
end

------------------------------------------------------------------------
-- No lugar da bolsa do jogo. Quem decide se a bolsa está aberta é o
-- PRÓPRIO jogo (B, Shift+B, botões, comerciante, Esc...): a bolsa dele
-- continua abrindo e fechando normalmente, só que invisível e fora da tela;
-- a nossa janela só acompanha. (Antes a Engenhoca "alternava" sozinha a cada
-- função do jogo, e como uma chama a outra, abria e fechava no mesmo instante.)
------------------------------------------------------------------------
function BG.Active()
	return NS.db ~= nil and D().on ~= false and type(rawget(_G, "Baganator")) ~= "table"
end

-- a bolsa do jogo é uma das SUAS (não do banco)?
local function IsMyBagFrame(f)
	if f == rawget(_G, "ContainerFrameCombinedBags") then return true end
	local ok, id = false, nil
	if f.GetBagID then ok, id = pcall(f.GetBagID, f) end
	if not ok or type(id) ~= "number" then return false end
	for _, b in ipairs(BAGS) do if b == id then return true end end
	return false
end
BG.IsMyBagFrame = IsMyBagFrame

-- alguma das suas bolsas está aberta (para o jogo)?
function GameOpen()
	local comb = rawget(_G, "ContainerFrameCombinedBags")
	if comb and comb:IsShown() then return true end
	if IsBagOpen then
		for _, b in ipairs(BAGS) do
			local ok, v = pcall(IsBagOpen, b)
			if ok and v then return true end
		end
	end
	return false
end
BG.GameOpen = GameOpen

-- a do jogo fica invisível e fora da tela (sem pegar clique)
local placing = false
local function Away(f)
	placing = true
	if f.SetClampedToScreen then pcall(f.SetClampedToScreen, f, false) end
	f:SetAlpha(0)
	f:ClearAllPoints()
	f:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", -2000, -2000)
	f.bugAway = true
	placing = false
end
local function Back(f)
	if not f.bugAway then return end
	f.bugAway = nil
	f:SetAlpha(1)
end

syncing = false
function BG.Sync()
	if not NS.db then return end
	local want = BG.Active() and GameOpen()
	local win = PB.win
	if want then
		win = Build(PB)
		if not win:IsShown() then win:Show() end
	elseif win and win:IsShown() then
		syncing = true
		win:Hide()
		syncing = false
	end
end
local syncSoon = false
local function SyncSoon()
	if syncSoon then return end
	syncSoon = true
	local function Go() syncSoon = false; BG.Sync() end
	if C_Timer and C_Timer.After then C_Timer.After(0, Go) else Go() end
end
BG.SyncSoon = SyncSoon

-- fecha as SUAS bolsas do jogo, bolsa por bolsa (como o B do jogo faz). Não usa
-- CloseAllBags: chamado pelo addon, ele grava "quem abriu as bolsas" manchado, o
-- banco do jogo lê isso ao abrir, e daí comprar espaço ou guardar item com clique
-- direito era bloqueado ("Engenhoca tentou executar uma ação...")
function BG.CloseGameBags()
	if CloseBackpack then pcall(CloseBackpack) end
	if CloseBag then
		for _, b in ipairs(BAGS) do
			if b ~= 0 then pcall(CloseBag, b) end
		end
	end
end

-- abrir/fechar pela Engenhoca = pedir ao jogo (assim os dois ficam iguais)
function BG.Show()
	if not BG.Active() then return end
	if not GameOpen() and OpenAllBags then pcall(OpenAllBags) end
	BG.Sync()
	if not (PB.win and PB.win:IsShown()) then Build(PB):Show() end -- (sem a bolsa do jogo: abre direto)
end
function BG.Hide()
	if GameOpen() then BG.CloseGameBags() end
	local win = PB.win
	if win and win:IsShown() then syncing = true; win:Hide(); syncing = false end
end
function BG.Toggle()
	if PB.win and PB.win:IsShown() then BG.Hide() else BG.Show() end
end
function BG.IsShown() return PB.win ~= nil and PB.win:IsShown() end

-- depois que o jogo arruma as bolsas: as suas saem da tela; as do banco
-- (que ficavam presas em cima das suas) voltam ao canto de baixo à direita
local function AfterAnchors()
	if not BG.Active() then return end
	local mgr = rawget(_G, "ContainerFrameSettingsManager")
	local list = mgr and mgr.GetBagsShown and select(2, pcall(mgr.GetBagsShown, mgr))
	if type(list) ~= "table" then return end
	local prev
	for _, f in ipairs(list) do
		if IsMyBagFrame(f) then
			Away(f)
		else
			Back(f)
			f:ClearAllPoints()
			if prev then
				f:SetPoint("BOTTOMRIGHT", prev, "TOPRIGHT", 0, rawget(_G, "CONTAINER_SPACING") or 0)
			else
				local sc = (GetContainerScale and GetContainerScale()) or 1
				local x = (GetInitialContainerFrameOffsetX and GetInitialContainerFrameOffsetX() or 0) / sc
				local y = (rawget(_G, "CONTAINER_OFFSET_Y") or 70) / sc
				f:SetPoint("BOTTOMRIGHT", f:GetParent(), "BOTTOMRIGHT", -x, y)
			end
			prev = f
		end
	end
end
BG.AfterAnchors = AfterAnchors

local hooked = setmetatable({}, { __mode = "k" })
local function HookGameBags()
	local list = { rawget(_G, "ContainerFrameCombinedBags") }
	for i = 1, (rawget(_G, "NUM_CONTAINER_FRAMES") or 13) do list[#list + 1] = rawget(_G, "ContainerFrame" .. i) end
	for _, f in ipairs(list) do
		if f and not hooked[f] and f.HookScript then
			hooked[f] = true
			f:HookScript("OnShow", function(self)
				if BG.Active() and IsMyBagFrame(self) then Away(self) else Back(self) end
				SyncSoon()
			end)
			f:HookScript("OnHide", function() SyncSoon() end)
		end
	end
end

local fnHooked = false
local function HookFunctions()
	if fnHooked or not hooksecurefunc then return end
	if rawget(_G, "UpdateContainerFrameAnchors") then
		fnHooked = true
		hooksecurefunc("UpdateContainerFrameAnchors", function() pcall(AfterAnchors) end)
	end
end
BG.HookGameBags, BG.HookFunctions = HookGameBags, HookFunctions

------------------------------------------------------------------------
-- Banco: o do jogo continua aberto (invisível, fora da tela) e o nosso
-- aparece no lugar.
------------------------------------------------------------------------
local function BankFrameOf() return rawget(_G, "BankFrame") end

local function HookBankFrame(bf)
	if hooked[bf] then return end
	hooked[bf] = true
	-- o jogo recoloca os painéis (abrir o personagem, o mapa...): volta para fora da tela
	if hooksecurefunc then
		hooksecurefunc(bf, "SetPoint", function(self)
			if self.bugAway and not placing then Away(self) end
		end)
	end
	if bf.HookScript then
		bf:HookScript("OnShow", function(self)
			if bankOpen and BG.Active() then Away(self) end
		end)
	end
end

local function BankBack(bf)
	if not bf.bugAway then return end
	Back(bf)
	if bf.SetClampedToScreen then pcall(bf.SetClampedToScreen, bf, true) end
	placing = true
	bf:ClearAllPoints()
	bf:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 16, -116)
	placing = false
end

-- o botão de compra de aba da janela do banco do jogo (procura pelo nome / chave)
function BG.GameBuyButton()
	local bf = BankFrameOf()
	if not bf then return nil end
	local best
	local function Walk(f, depth)
		if depth > 7 or best then return end
		for _, c in ipairs({ f:GetChildren() }) do
			if c.GetObjectType and c:GetObjectType() == "Button" then
				local key = c.GetParentKey and c:GetParentKey()
				if key == "PurchaseButton" then best = c return end
			end
			Walk(c, depth + 1)
			if best then return end
		end
	end
	pcall(Walk, bf, 0)
	return best
end

-- a janela do banco do jogo de volta na tela (para comprar por ela)
function BG.ShowGameBank()
	local bf = BankFrameOf()
	if bf then BankBack(bf) end
end

function CloseBankNow()
	local fn = (C_Bank and C_Bank.CloseBankFrame) or rawget(_G, "CloseBankFrame")
	if fn then pcall(fn) end
	-- (só pede ao jogo para fechar: ele mesmo esconde a janela do banco. Antes a
	-- Engenhoca também chamava HideUIPanel nela, e isso manchava o gerenciador de
	-- janelas do jogo: na próxima vez que o banco abria, ele gravava o "tipo de
	-- banco" manchado, e daí em diante usar item da bolsa que lança magia era
	-- bloqueado ("Engenhoca tentou executar uma ação..."), visto no taint.log)
end

local function HideBankWin()
	if PK.win and PK.win:IsShown() then syncing = true; PK.win:Hide(); syncing = false end
end

function BG.OnBankOpen()
	bankOpen = true
	if not BG.Active() then return end
	local bf = BankFrameOf()
	if bf then HookBankFrame(bf); Away(bf) end
	local win = Build(PK)
	if win.status then win.status:SetText("") end
	if not win:IsShown() then win:Show() else Layout(PK) end
end

local depState
function BG.OnBankClose()
	bankOpen = false
	depState = nil
	local bf = BankFrameOf()
	if bf then BankBack(bf) end
	HideBankWin()
end

function BG.CloseBank()
	HideBankWin()
	if bankOpen then CloseBankNow() end
end

function BG.BankShown() return PK.win ~= nil and PK.win:IsShown() end

------------------------------------------------------------------------
-- Guardar materiais: leva das bolsas para o banco tudo que é material de
-- profissão e reagente (e tudo da bolsa de reagentes), primeiro completando
-- as pilhas que já estão no banco, depois nos espaços livres. Vai em levas:
-- espera o jogo destravar os itens antes da próxima.
------------------------------------------------------------------------
local function MaxStack(id)
	local f = C_Item and C_Item.GetItemMaxStackSizeByID
	if f then
		local ok, n = pcall(f, id)
		if ok and type(n) == "number" and not IsSecret(n) then return n end
	end
	local g = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	if g then
		local ok, _, _, _, _, _, _, _, n = pcall(g, id)
		if ok and type(n) == "number" and not IsSecret(n) then return n end
	end
	return 1
end

function BG.IsMaterial(e)
	-- reagente da SUA classe (Ankh do xamã, runas do mago, velas do sacerdote...): fica na bolsa
	local AH = NS.Leilao
	if AH and AH.ClassReagent then
		local ok, mine = pcall(AH.ClassReagent, e.info.itemID)
		if ok and mine then return false end
	end
	if REAGENT_BAG and e.bag == REAGENT_BAG then return true end
	local cid = Instant(e.info.itemID)
	return cid == 7 or cid == 5
end

local function SetStatus(t)
	if PK.win and PK.win.status then PK.win.status:SetText(t or "") end
end

local DepositStep
local function DepositLater()
	if C_Timer and C_Timer.After then C_Timer.After(0.3, function() DepositStep() end) end
end
local function DepositFinish(left)
	local st = depState
	depState = nil
	if not st then return end
	if left and left > 0 then
		SetStatus(string.format(L.BANK_FULL, left))
	elseif st.moved > 0 then
		SetStatus(string.format(L.BANK_DONE, st.moved))
	else
		SetStatus(L.BANK_NONE)
	end
	if PK.win and PK.win.depBtn then PK.win.depBtn:Enable() end
	BG.LayoutBank()
end

function DepositStep()
	local st = depState
	if not st then return end
	if not bankOpen then depState = nil return end
	st.rounds = st.rounds + 1
	if st.rounds > 80 then return DepositFinish() end
	local CC = C_Container
	if not (CC and CC.PickupContainerItem) then return DepositFinish() end
	-- você está segurando alguma coisa: espera
	if CursorHasItem and CursorHasItem() then return DepositLater() end
	local waiting = false
	local src = {}
	for _, e in ipairs((BG.Scan(BAGS))) do
		if BG.IsMaterial(e) then
			if e.info.isLocked then waiting = true else src[#src + 1] = e end
		end
	end
	local bankItems, bankFree = BG.Scan(BankTabs())
	for _, e in ipairs(bankItems) do if e.info.isLocked then waiting = true end end
	-- a leva anterior ainda está indo: espera o jogo terminar
	if waiting then return DepositLater() end
	if #src == 0 then return DepositFinish() end
	-- pilhas do banco que ainda cabem mais
	local partial = {}
	for _, e in ipairs(bankItems) do
		local id = e.info.itemID
		local room = MaxStack(id) - (tonumber(e.info.stackCount) or 1)
		if room > 0 then
			partial[id] = partial[id] or {}
			table.insert(partial[id], { bag = e.bag, slot = e.slot, room = room })
		end
	end
	local moved, fi = 0, 1
	for _, e in ipairs(src) do
		if moved >= 20 then break end
		local n = tonumber(e.info.stackCount) or 1
		local t
		local list = partial[e.info.itemID]
		if list then
			for k, pt in ipairs(list) do
				-- (cada lugar uma vez por leva: ele trava até o jogo confirmar)
				if pt.room >= n then t = pt; table.remove(list, k) break end
			end
		end
		if not t then
			t = bankFree[fi]
			fi = fi + 1
		end
		if not t then break end
		pcall(CC.PickupContainerItem, e.bag, e.slot)
		pcall(CC.PickupContainerItem, t.bag, t.slot)
		if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
		moved = moved + 1
		st.moved = st.moved + 1
	end
	-- nada coube: banco cheio
	if moved == 0 then return DepositFinish(#src) end
	SetStatus(L.BANK_MOVING)
	DepositLater()
end

function BG.Deposit()
	if not bankOpen or depState then return end
	depState = { moved = 0, rounds = 0 }
	if PK.win and PK.win.depBtn then PK.win.depBtn:Disable() end
	DepositStep()
end

-- Os botões de item do jogo não podem ser criados em combate: abrindo a bolsa
-- pela 1ª vez brigando, só os títulos apareciam ("bolsa preta"). Então eles
-- são criados antes, fora de combate (ao entrar no jogo, ao trocar de bolsa e
-- no último instante antes de o combate travar), um para cada espaço.
local function Prepare(p)
	if Locked() or not NS.db or D().on == false then return end
	local need = 1 -- (+1: o espaço livre)
	for _, bag in ipairs(p.bags()) do need = need + NumSlots(bag) end
	if #p.buttons >= need then return end
	Build(p)
	for i = #p.buttons + 1, need do
		local b = GetButton(p, i)
		if not b then break end
		b:Hide()
	end
end
BG.Prepare = Prepare

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "ITEM_LOCK_CHANGED", "BAG_UPDATE_COOLDOWN", "QUEST_ACCEPTED",
		"QUEST_REMOVED", "PLAYER_MONEY", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "GET_ITEM_INFO_RECEIVED", "BAG_NEW_ITEMS_UPDATED",
		"BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED", "PLAYERBANKBAGSLOTS_CHANGED", "BANK_TABS_CHANGED", "BAG_CONTAINER_UPDATE",
		"UNIT_INVENTORY_CHANGED", "EQUIPMENT_SETS_CHANGED" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	local soon = false
	local function Soon(slow)
		if soon then return end
		soon = true
		local function Go()
			soon = false
			for _, p in ipairs(panes) do pcall(Layout, p) end
		end
		if C_Timer and C_Timer.After then C_Timer.After(slow and 0.3 or 0.05, Go) else Go() end
	end
	ev:SetScript("OnEvent", function(_, event, unit)
		if not NS.db then return end
		if event == "PLAYER_LOGIN" then
			HookFunctions()
			HookGameBags()
			if C_Timer and C_Timer.After then C_Timer.After(2, function() pcall(Prepare, PB) end) end
			return
		end
		-- (entrando em combate: ainda dá tempo de criar o que falta)
		if event == "PLAYER_REGEN_DISABLED" then pcall(Prepare, PB) return end
		if event == "BAG_CONTAINER_UPDATE" or event == "BAG_UPDATE_DELAYED" then pcall(Prepare, PB) end
		HookFunctions()
		if event == "BANKFRAME_OPENED" then
			BG.OnBankOpen()
			-- (o conteúdo das abas chega um pouco depois)
			if C_Timer and C_Timer.After then C_Timer.After(0.5, Soon) end
			return
		end
		if event == "BANKFRAME_CLOSED" then BG.OnBankClose() return end
		if event == "UNIT_INVENTORY_CHANGED" and unit ~= "player" then return end
		if event == "PLAYER_MONEY" then
			if PB.win and PB.win:IsShown() then BG.PaintFoot() end
			if PK.win and PK.win.fly and PK.win.fly:IsShown() then PaintSlots() end
			return
		end
		if event == "PLAYERBANKBAGSLOTS_CHANGED" or event == "BANK_TABS_CHANGED" then
			PaintSlots()
			Soon()
			return
		end
		if event == "PLAYER_REGEN_ENABLED" then
			pcall(Prepare, PB)
			local any = false
			for _, p in ipairs(panes) do if p.pending then p.pending = false; any = true end end
			if any then Soon() end
			return
		end
		HookGameBags() -- (o jogo cria quadros de bolsa sob demanda)
		-- (recargas e dados de item chegam aos montes: refaz a janela no máximo ~3 vezes por segundo)
		local slow = event == "BAG_UPDATE_COOLDOWN" or event == "GET_ITEM_INFO_RECEIVED"
		if (PB.win and PB.win:IsShown()) or (PK.win and PK.win:IsShown()) then Soon(slow) end
	end)
end

------------------------------------------------------------------------
-- Página (grupo Itens)
------------------------------------------------------------------------
NS.AddPage({
	key = "bags", order = 50.1, title = L.BAG_TAB, sub = L.BAG_SUB, group = "items", short = L.BAG_TAB,
	icon = "Interface\\Icons\\INV_Misc_Bag_08", desc = L.BAG_DESC,
	build = function(body, f)
		NS.HeaderSwitch(f, function() return D().on ~= false end, function(v)
			D().on = v and true or false
			if not v then BG.Hide(); BG.CloseBank() end
			NS.Refresh()
		end)
		local card = NS.CardAt(body, L.BAG_SEC, 0, 250)
		local warn = UI.Label(card, L.BAG_BAGANATOR, "GameFontHighlightSmall", C.warn)
		warn:SetPoint("TOPLEFT", 14, -34)
		warn:SetPoint("RIGHT", card, "RIGHT", -14, 0)
		warn:SetJustifyH("LEFT")
		local sc = UI.Slider(card, L.BAG_COLS, 6, 16, 1, function() return Cols(PB) end,
			function(v) D().cols = v; BG.Layout() end, function(v) return tostring(v) end)
		sc:SetPoint("TOPLEFT", 14, -70)
		sc:SetWidth(200)
		local ss = UI.Slider(card, L.BAG_SIZE, 28, 48, 2, function() return Size() end,
			function(v) D().size = v; BG.Layout(); BG.LayoutBank() end, function(v) return v .. " px" end)
		ss:SetPoint("TOPLEFT", 234, -70)
		ss:SetWidth(200)
		local sk = UI.Slider(card, L.BANK_COLS, 8, 24, 1, function() return Cols(PK) end,
			function(v) D().bankCols = v; BG.LayoutBank() end, function(v) return tostring(v) end)
		sk:SetPoint("TOPLEFT", 14, -122)
		sk:SetWidth(200)
		local il = UI.Check(card, L.BAG_ILVL, function() return D().ilvl ~= false end, function(v)
			D().ilvl = v and true or false
			BG.Layout(); BG.LayoutBank()
			NS.Refresh()
		end)
		il:SetPoint("TOPLEFT", 14, -172)
		local open = UI.Button(card, 160, 24, L.BAG_OPEN)
		open:SetPoint("BOTTOMLEFT", 14, 14)
		open:SetScript("OnClick", function() BG.Show() end)
		UI.track[#UI.track + 1] = { Update = function()
			warn:SetShown(type(rawget(_G, "Baganator")) == "table")
		end }
	end,
})
