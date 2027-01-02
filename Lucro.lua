-- Engenhoca - Patrimônio (aba "Lucro" por dentro): tudo o que você tem
-- (bolsas + banco) e quanto dá vendendo cada coisa do melhor jeito (leilão
-- sem a taxa, ou comerciante). A etiqueta escolhe Guardar / Leiloar /
-- Vender, e "Anunciar próximo" põe no leilão o que está para Leiloar.
-- Aba na janela do leilão. O banco só dá para ler com ele aberto: a
-- Engenhoca guarda uma foto dele (por personagem) cada vez que você abre.
local _, NS = ...
local L, C, UI = NS.L, NS.C, NS.UI
local AH = NS.Leilao
local LU = {}
NS.Lucro = LU
local ICON_BAG, ICON_BANK

NS.DEFAULTS.ah.bank = {}      -- [personagem-reino] = { t = quando, items = { { id, count, bound, link } } }
NS.DEFAULTS.ah.profit = "all" -- "all" (Tudo) | "ah" (Leiloar: com a barra de anunciar)

local CUT = 0.95 -- o leilão fica com 5%
local function D() return NS.db.ah end
local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end
local function Now() return (time and time()) or 0 end
local function CharKey()
	return tostring(UnitName("player")) .. "-" .. tostring(GetRealmName and GetRealmName() or "")
end

------------------------------------------------------------------------
-- Ler bolsas e banco
------------------------------------------------------------------------
local BAGS = { 0, 1, 2, 3, 4 }
-- bolsa de reagentes (este cliente tem)
do
	local rb = Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag
	if type(rb) == "number" and rb > 4 then BAGS[#BAGS + 1] = rb end
end
-- os lugares do banco que o jogo tiver (banco, bolsas do banco, reagentes)
local function BankBags()
	local out, seen = {}, {}
	local function Add(i)
		if type(i) == "number" and not seen[i] then
			seen[i] = true
			out[#out + 1] = i
		end
	end
	local B = Enum and Enum.BagIndex
	local named = false
	if type(B) == "table" then
		for k, v in pairs(B) do
			-- (o banco da conta é de todos: fica de fora para não contar em dobro)
			if type(k) == "string" and k:find("Bank") and not k:find("Account") then
				Add(v)
				if k:find("BankBag") or k:find("CharacterBankTab") then named = true end
			end
		end
	end
	Add(rawget(_G, "BANK_CONTAINER") or -1)
	if not named then
		local nb = tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
		local nk = tonumber(rawget(_G, "NUM_BANKBAGSLOTS")) or 6
		for i = nb + 1, nb + nk do Add(i) end
	end
	return out
end
LU.BankBags = BankBags

-- devolve os itens e quantos lugares deu para ler
local function ReadBags(list)
	local out, slots = {}, 0
	local CC = C_Container
	if not (CC and CC.GetContainerNumSlots and CC.GetContainerItemInfo) then return out, 0 end
	for _, bag in ipairs(list) do
		local okN, n = pcall(CC.GetContainerNumSlots, bag)
		n = (okN and type(n) == "number" and not IsSecret(n)) and n or 0
		slots = slots + n
		for slot = 1, n do
			local ok, info = pcall(CC.GetContainerItemInfo, bag, slot)
			if ok and type(info) == "table" and type(info.itemID) == "number" and not IsSecret(info.itemID) then
				out[#out + 1] = {
					id = info.itemID, count = tonumber(info.stackCount) or 1, bound = info.isBound and true or false,
					link = type(info.hyperlink) == "string" and not IsSecret(info.hyperlink) and info.hyperlink or nil,
					icon = info.iconFileID, bag = bag, slot = slot,
				}
			end
		end
	end
	return out, slots
end

local bankOpen = false
-- foto do banco (só com ele aberto)
function LU.SaveBank()
	if not (NS.db and bankOpen) then return false end
	local items = {}
	local list, slots = ReadBags(BankBags())
	-- banco sem nenhum lugar legível: o jogo ainda não mandou (não apaga a foto)
	if slots == 0 then return false end
	for _, e in ipairs(list) do
		items[#items + 1] = { id = e.id, count = e.count, bound = e.bound or nil, link = e.link, icon = e.icon }
	end
	D().bank = type(D().bank) == "table" and D().bank or {}
	D().bank[CharKey()] = { t = Now(), items = items }
	LU.dirty, LU.ownDirty = true, true
	return true
end
-- etiqueta: o 1º clique marca Leiloar; depois Vender, Guardar, Leiloar...
-- (ligado a você: Vender / Guardar). Direito: volta ao automático (a
-- sugestão da Engenhoca). Vale para o item em todos os personagens.
function LU.CycleRule(g, reset)
	local d = D()
	d.rules = type(d.rules) == "table" and d.rules or {}
	if reset then
		d.rules[g.id] = nil
	elseif LU.AHView() and not g.bound then
		-- visão Leiloar: liga / desliga. Marcado: sai (volta a Guardar; se a
		-- sugestão automática for Leiloar, fica Guardar escolhido por você).
		-- Só sugerido: confirma Leiloar.
		if g.rule == "ah" then
			d.rules[g.id] = nil
			if AH.Classify(g.id, g.bound) == "ah" then d.rules[g.id] = "keep" end
		else
			d.rules[g.id] = "ah"
		end
	else
		local order = g.bound and { "sell", "keep" } or { "ah", "sell", "keep" }
		local nxt = order[1]
		for i, c in ipairs(order) do
			if c == g.rule then nxt = order[i % #order + 1] break end
		end
		d.rules[g.id] = nxt
	end
	if AH.SellDirty then AH.SellDirty() end
	if panel then panel.sig = nil end
	LU.dirty = true
	LU.Paint()
end

-- preço para anunciar: o de mercado menos 1 cobre (peça: o dela). Se o mais
-- barato agora é o seu, iguala o seu. Sem a conferida de agora: nil
function LU.PostPrice(g)
	local f = AH.FreshOf and AH.FreshOf(g.id)
	if not f then return nil end
	if f.mine and f.low then return f.low end
	local each = g.gk and AH.GearPrice and AH.GearPrice(g.gk) or nil
	each = each or (AH.Market(g.id))
	if not each then return nil end
	return math.max(1, math.floor(each) - 1)
end

-- o que VOCÊ marcou para Leiloar (borda dourada): nas bolsas (fila) e só no
-- banco (precisa pegar). A sugestão automática não entra: só é contada.
function LU.PostQueue(list)
	local q, bank, sug = {}, 0, 0
	for _, g in ipairs(list or {}) do
		if g.cat == "ah" and not g.bound then
			if g.rule ~= "ah" then
				if g.bag > 0 then sug = sug + 1 end
			elseif g.bag > 0 and g.slots then
				q[#q + 1] = g
			elseif g.bank > 0 then
				bank = bank + 1
			end
		end
	end
	return q, bank, sug
end

-- o que você tem e dá para vender (chaves do histórico): bolsas + banco
local owned, ownedAt = nil, 0
function LU.Owned()
	local now = GetTime and GetTime() or 0
	if owned and not LU.ownDirty and now - ownedAt < 60 then return owned end
	owned, ownedAt, LU.ownDirty = {}, now, false
	local function Add(e)
		if type(e) ~= "table" or type(e.id) ~= "number" or e.bound then return end
		local gk = AH.EquipLoc and AH.EquipLoc(e.id) and e.link and AH.GearKey and AH.GearKey(e.link) or nil
		owned[gk or ("id:" .. e.id)] = true
	end
	for _, e in ipairs(ReadBags(BAGS)) do Add(e) end
	for _, e in ipairs((LU.BankItems())) do Add(e) end
	return owned
end

function LU.Bank()
	local b = NS.db and type(D().bank) == "table" and D().bank[CharKey()]
	return type(b) == "table" and b or nil
end

-- o banco que o Syndicator (vem com o Baganator) guarda: já está lá mesmo
-- sem abrir o banco nesta sessão (só a API pública dele)
local function SynBank()
	local S = rawget(_G, "Syndicator")
	local api = type(S) == "table" and S.API
	if not (api and api.GetCurrentCharacter and api.GetByCharacterFullName) then return nil end
	local okC, name = pcall(api.GetCurrentCharacter)
	if not okC or type(name) ~= "string" then return nil end
	local okD, data = pcall(api.GetByCharacterFullName, name)
	if not okD or type(data) ~= "table" then return nil end
	local out = {}
	local function Take(slots)
		for _, it in ipairs(type(slots) == "table" and slots or {}) do
			if type(it) == "table" and type(it.itemID) == "number" then
				out[#out + 1] = { id = it.itemID, count = tonumber(it.itemCount) or 1, bound = it.isBound and true or false,
					link = type(it.itemLink) == "string" and it.itemLink or nil, icon = it.iconTexture }
			end
		end
	end
	for _, tab in ipairs(type(data.bankTabs) == "table" and data.bankTabs or {}) do Take(type(tab) == "table" and tab.slots) end
	for _, bag in ipairs(type(data.bank) == "table" and data.bank or {}) do Take(bag) end
	return out
end
LU.SynBank = SynBank

-- os itens do banco e de onde vieram: "syn" (Syndicator) | "own" (a foto) | nil
function LU.BankItems()
	local syn = SynBank()
	if syn and #syn > 0 then return syn, "syn" end
	local b = LU.Bank()
	if b and type(b.items) == "table" then return b.items, "own", b.t end
	return {}, nil
end

------------------------------------------------------------------------
-- Juntar e dar valor
------------------------------------------------------------------------
-- um por item (peça com variante: uma por variante; ligado a você: à parte)
function LU.Collect()
	local groups, order = {}, {}
	local function Add(e, where)
		local gk = AH.EquipLoc and AH.EquipLoc(e.id) and e.link and AH.GearKey and AH.GearKey(e.link) or nil
		local key = (gk or ("id:" .. e.id)) .. (e.bound and ":b" or "")
		local g = groups[key]
		if not g then
			g = { key = key, id = e.id, link = e.link, icon = e.icon, bound = e.bound and true or false, gk = gk, bag = 0, bank = 0 }
			groups[key] = g
			order[#order + 1] = g
		end
		g[where] = g[where] + (tonumber(e.count) or 1)
		if where == "bag" and not g.loc then g.loc = { e.bag, e.slot } end
		if where == "bag" and e.bag then
			g.slots = g.slots or {}
			g.slots[#g.slots + 1] = { bag = e.bag, slot = e.slot, count = tonumber(e.count) or 1 }
		end
		g.icon = g.icon or e.icon
		g.link = g.link or e.link
	end
	for _, e in ipairs(ReadBags(BAGS)) do Add(e, "bag") end
	for _, e in ipairs((LU.BankItems())) do
		if type(e) == "table" and type(e.id) == "number" then Add(e, "bank") end
	end
	local out = {}
	for _, g in ipairs(order) do
		g.count = g.bag + g.bank
		local info = AH.ItemInfo and AH.ItemInfo(g.id)
		g.quality = info and info.quality
		g.sellEach = info and tonumber(info.sell) or 0
		if not g.bound then
			-- vender: peça = o anúncio dela; item comum = o preço de mercado (15%)
			local each = g.gk and AH.GearPrice and AH.GearPrice(g.gk) or nil
			if not each then
				local m, t, low = AH.Market(g.id)
				each, g.low, g.seen = m, low, t
				g.approx = each ~= nil and g.gk ~= nil -- peça: o preço do item, não desta variante
			end
			g.ahEach = each
			g.hkey = g.gk or ("id:" .. g.id)
			-- o preço da última leitura entra no gráfico (no dia dela)
			if each and AH.HistSee then AH.HistSee(g.hkey, each, g.seen) end
		end
		g.ahNet = g.ahEach and math.floor(g.ahEach * CUT * g.count) or 0
		g.vendor = g.sellEach * g.count
		g.best = math.max(g.ahNet, g.vendor)
		g.how = (g.ahNet > g.vendor and "ah") or (g.vendor > 0 and "sell") or nil
		g.cat, g.why = AH.Classify(g.id, g.bound)
		local rules = D().rules
		g.rule = type(rules) == "table" and rules[g.id] or nil
		-- guardado para a rota das suas profissões: quanto a rota usa (etiqueta "Upar · 40")
		g.need = nil
		if g.cat == "keep" and not g.rule and NS.Prof and NS.Prof.Needs then
			local okN, needs = pcall(NS.Prof.Needs)
			local e = okN and type(needs) == "table" and needs[g.id]
			if e and (e.need or 0) > 0 then g.need = e.need end
		end
		if g.best > 0 then out[#out + 1] = g end
	end
	table.sort(out, function(a, b)
		if a.best ~= b.best then return a.best > b.best end
		return a.key < b.key
	end)
	return out
end

------------------------------------------------------------------------
-- A aba
------------------------------------------------------------------------
local panel, holder
local ROW_H, TOP, BOTTOM = 30, 98, 66
-- visão Leiloar: só o que vai a leilão, com a barra de anunciar embaixo
function LU.AHView() return NS.db ~= nil and D().profit == "ah" end
local function Bottom() return LU.AHView() and BOTTOM or 12 end
local COLS = { best = -16, vendor = -116, ah = -216, where = -316, tag = -436 }
local function Money(c) return AH.Money(c) end

-- mochila (bolsas) e saco de ouro do banqueiro (banco), do tamanho da letra
ICON_BAG = "|TInterface\\Buttons\\Button-Backpack-Up:14:14:0:0|t"
ICON_BANK = "|TInterface\\Minimap\\Tracking\\Banker:14:14:0:0|t"
local function RowTip(self)
	local g = self.g
	if not g then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if g.loc and GameTooltip.SetBagItem then
		GameTooltip:SetBagItem(g.loc[1], g.loc[2])
	elseif g.link then
		pcall(GameTooltip.SetHyperlink, GameTooltip, g.link)
	end
	GameTooltip:AddLine(" ")
	if g.bound then
		GameTooltip:AddLine(L.LU_TIP_BOUND, 0.8, 0.8, 0.8, true)
	elseif g.ahEach then
		local _, t = AH.Price(g.id)
		GameTooltip:AddLine(string.format(L.LU_TIP_AH, Money(g.ahEach), Money(math.floor(g.ahEach * CUT)), t and AH.Ago(t) or "?"), 1, 0.82, 0.3, true)
		if g.low and g.low < g.ahEach then
			GameTooltip:AddLine(string.format(L.LU_TIP_LOW, Money(g.low)), 0.6, 0.6, 0.6, true)
		end
		local tl, pct = AH.TrendLine(g.hkey)
		if tl then
			if pct > 0 then GameTooltip:AddLine(tl, 0.3, 1, 0.3, true) else GameTooltip:AddLine(tl, 1, 0.4, 0.35, true) end
		end
		if g.approx then GameTooltip:AddLine(L.LU_TIP_APPROX, 0.6, 0.6, 0.6, true) end
	else
		GameTooltip:AddLine(L.LU_TIP_AH_NONE, 0.6, 0.6, 0.6, true)
	end
	if g.sellEach > 0 then GameTooltip:AddLine(string.format(L.LU_TIP_VENDOR, Money(g.sellEach)), 0.8, 0.8, 0.8, true) end
	-- onde está, por extenso
	local wh = {}
	if (g.bag or 0) > 0 then wh[#wh + 1] = ICON_BAG .. " " .. string.format(L.LU_BAG, g.bag) end
	if (g.bank or 0) > 0 then wh[#wh + 1] = ICON_BANK .. " " .. string.format(L.LU_BANK, g.bank) end
	if #wh > 0 then GameTooltip:AddLine(table.concat(wh, "   "), 0.8, 0.8, 0.8) end
	if g.need then
		local left = (g.count or 0) - g.need
		GameTooltip:AddLine(string.format(L.LU_TIP_PROF, g.why or "", g.count or 0), 0.45, 0.85, 0.75, true)
		if left > 0 then GameTooltip:AddLine(string.format(L.LU_TIP_PROF_LEFT, left), 0.6, 0.6, 0.6, true) end
	elseif g.cat and AH.CatName then
		local c = AH.CAT_COLOR and AH.CAT_COLOR[g.cat] or { 1, 1, 1 }
		GameTooltip:AddLine(string.format(L.LU_TIP_CAT, AH.CatName(g.cat), g.why or ""), c[1], c[2], c[3], true)
	end
	if not g.bound and NS.Prof and NS.Prof.AucTip then
		NS.Prof.AucTip(GameTooltip, NS.Prof.LinkName(g.link) or LU.NameOf(g))
		GameTooltip:AddLine(" ")
	end
	GameTooltip:AddLine(LU.AHView() and L.LU_TIP_CLICK_AH or L.LU_TIP_CLICK, 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
	-- gráfico do preço por dia, embaixo da dica
	local up = NS.Upgrades
	if g.hkey and up and up.ShowChartFor then
		pcall(up.ShowChartFor, g.hkey, LU.NameOf(g), g.gk ~= nil)
	end
end

local function RowClick(self)
	local g = self.g
	if not g then return end
	if IsModifiedClick and IsModifiedClick("CHATLINK") and ChatEdit_InsertLink then
		if g.link then ChatEdit_InsertLink(g.link) end
		return
	end
	local name = C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(g.link or g.id)
	name = name or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(g.id))
	-- visão Leiloar: abre no Vender do jogo, já preenchido
	if LU.AHView() then
		LU.OpenSell(g)
		return
	end
	local up = NS.Upgrades
	if type(name) == "string" and up and up.SearchAH then up.SearchAH(name) end
end

-- Põe o item no "Vender" do jogo com preço (mercado - 1 cobre), quantidade
-- (a pilha toda) e duração escolhidos; você confere e clica em Criar Leilão.
-- (os nomes de dentro da janela do jogo variam: tudo protegido)
function LU.OpenSell(g)
	local f = rawget(_G, "AuctionHouseFrame")
	if not (f and g) then return false end
	if not (g.slots and g.slots[1]) then
		NS.Print(L.LU_SELL_BANK)
		return false
	end
	local IL = rawget(_G, "ItemLocation")
	local s = g.slots[1]
	local okL, loc = pcall(function() return IL and IL:CreateFromBagAndSlot(s.bag, s.slot) end)
	if not (okL and loc) then return false end
	local commodity = AH.IsCommodity and AH.IsCommodity(loc) or false
	local dur = tonumber(D().duration) or 2
	-- o jogo lembra a última duração escolhida: põe a nossa antes
	if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, "auctionHouseDurationDropdown", tostring(dur)) end
	local sf = commodity and f.CommoditiesSellFrame or f.ItemSellFrame
	local ok = false
	if f.SetPostItem then ok = pcall(f.SetPostItem, f, loc) end
	if not ok then
		local mode = rawget(_G, "AuctionHouseFrameDisplayMode")
		if mode then pcall(f.SetDisplayMode, f, commodity and mode.CommoditiesSell or mode.ItemSell) end
		if sf and sf.SetItem then ok = pcall(sf.SetItem, sf, loc) end
	end
	if not (ok and sf) then return false end
	local price = LU.PostPrice(g) or (g.ahEach and math.max(1, math.floor(g.ahEach) - 1)) or nil
	local qty = commodity and g.bag or (s.count or 1)
	local function Fill()
		local pi = sf.PriceInput
		if price and pi then
			if pi.SetAmount then pcall(pi.SetAmount, pi, price)
			elseif pi.MoneyInputFrame and pi.MoneyInputFrame.SetAmount then pcall(pi.MoneyInputFrame.SetAmount, pi.MoneyInputFrame, price) end
		end
		local qi = sf.QuantityInput
		if qi then
			if qi.SetQuantity then pcall(qi.SetQuantity, qi, qty)
			elseif qi.InputBox and qi.InputBox.SetNumber then pcall(qi.InputBox.SetNumber, qi.InputBox, qty) end
		end
		local dd = sf.DurationDropDown or sf.DurationDropdown
		if dd and dd.SetDuration then pcall(dd.SetDuration, dd, dur) end
		if sf.UpdatePostState then pcall(sf.UpdatePostState, sf) end
	end
	Fill()
	-- o jogo põe o preço dele quando a busca dele volta: põe o nosso de novo
	if C_Timer and C_Timer.After then
		C_Timer.After(0.6, Fill)
		C_Timer.After(1.5, Fill)
	end
	return true
end

local function NewRow()
	local r = CreateFrame("Button", nil, panel)
	r:SetHeight(ROW_H - 2)
	r:RegisterForClicks("LeftButtonUp")
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	r.bg:SetColorTexture(1, 1, 1, 0.03)
	r.hover = r:CreateTexture(nil, "BACKGROUND", nil, 1)
	r.hover:SetAllPoints()
	r.hover:SetColorTexture(1, 0.85, 0.5, 0.07)
	r.hover:Hide()
	-- o próximo do "Anunciar": faixa dourada à esquerda
	r.nextMark = r:CreateTexture(nil, "ARTWORK")
	r.nextMark:SetPoint("TOPLEFT")
	r.nextMark:SetPoint("BOTTOMLEFT")
	r.nextMark:SetWidth(3)
	r.nextMark:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.95)
	r.nextMark:Hide()
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(24, 24)
	r.icon:SetPoint("LEFT", 6, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.name = UI.Label(r, "", "GameFontHighlightSmall")
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.name:SetPoint("RIGHT", r, "RIGHT", COLS.tag - 76, 0)
	r.name:SetWordWrap(false)
	-- etiqueta: clique escolhe Guardar / Leiloar / Vender (direito: automático)
	local tb = CreateFrame("Button", nil, r)
	tb:SetSize(72, 20)
	tb:SetPoint("RIGHT", COLS.tag + 2, 0)
	tb:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	UI.Box(tb, C.line, { 0.10, 0.09, 0.08, 0.9 })
	r.tag = UI.Label(tb, "", "GameFontHighlightSmall")
	r.tag:SetPoint("CENTER")
	r.tag:SetJustifyH("CENTER")
	tb:SetScript("OnClick", function(self, button)
		if r.g then LU.CycleRule(r.g, button == "RightButton") end
		if self.IsMouseOver and self:IsMouseOver() then self:GetScript("OnEnter")(self) end
	end)
	tb:SetScript("OnEnter", function(self)
		local g = r.g
		if not g then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Engenhoca: " .. (g.cat and AH.CatName(g.cat) or "?"), 1, 0.82, 0.2)
		if g.why then GameTooltip:AddLine(g.why, 0.8, 0.8, 0.8, true) end
		GameTooltip:AddLine(" ")
		local tip = g.bound and L.LU_TAG_TT_BOUND or L.LU_TAG_TT
		if LU.AHView() and not g.bound then tip = g.rule == "ah" and L.LU_TAG_TT_OFF or L.LU_TAG_TT_ON end
		GameTooltip:AddLine(tip, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	tb:SetScript("OnLeave", function() GameTooltip:Hide() end)
	r.tagBtn = tb
	r.where = UI.Label(r, "", "GameFontDisableSmall", C.muted)
	r.where:SetPoint("RIGHT", COLS.where, 0)
	r.where:SetWidth(112)
	r.where:SetJustifyH("LEFT")
	for _, k in ipairs({ "ah", "vendor", "best" }) do
		local fs = UI.Label(r, "", k == "best" and "GameFontHighlight" or "GameFontHighlightSmall")
		fs:SetPoint("RIGHT", COLS[k], 0)
		fs:SetWidth(96)
		fs:SetJustifyH("RIGHT")
		r[k] = fs
	end
	r.trend = r:CreateTexture(nil, "OVERLAY")
	r.trend:SetSize(12, 12)
	r.trend:SetPoint("LEFT", r.ah, "RIGHT", 2, 0)
	r.trend:Hide()
	r:SetScript("OnEnter", function(self) self.hover:Show() RowTip(self) end)
	r:SetScript("OnLeave", function(self)
		self.hover:Hide()
		GameTooltip:Hide()
		if NS.Upgrades and NS.Upgrades.HideChart then NS.Upgrades.HideChart() end
	end)
	r:SetScript("OnClick", RowClick)
	return r
end

-- o nome: do link (pode vir vazio, "[]", enquanto o jogo não carregou o
-- item) ou pelo número; sem nenhum, pede ao jogo e mostra "..." por enquanto
local asked = {}
local function NameOf(g)
	local n = g.link and g.link:match("%[(.-)%]")
	if n and n ~= "" then return n end
	n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(g.id)
	if type(n) == "string" and n ~= "" then return n end
	if not asked[g.id] and C_Item and C_Item.RequestLoadItemDataByID then
		asked[g.id] = true
		pcall(C_Item.RequestLoadItemDataByID, g.id)
	end
	return "..."
end
LU.NameOf = NameOf

local function FillRow(r, g)
	r.g = g
	-- (a foto antiga do banco não tinha a imagem: o jogo sabe pelo número do item)
	if not g.icon then
		local fn = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
		local ok, ic = false, nil
		if fn then ok, ic = pcall(fn, g.id) end
		if ok and ic then g.icon = ic end
	end
	r.icon:SetTexture(g.icon or 134400)
	local name = NameOf(g)
	local col = g.quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[g.quality]
	r.name:SetText(name .. (g.count > 1 and ("  |cff9a8f7ax" .. g.count .. "|r") or ""))
	if col then r.name:SetTextColor(col.r, col.g, col.b) else r.name:SetTextColor(1, 1, 1) end
	if g.need then
		r.tag:SetText(string.format(L.LU_TAG_PROF, math.min(g.count, g.need), g.need))
		r.tag:SetTextColor(0.45, 0.85, 0.75)
	elseif g.cat and AH.CatName then
		local c = AH.CAT_COLOR and AH.CAT_COLOR[g.cat] or { 1, 1, 1 }
		r.tag:SetText(AH.CatName(g.cat))
		r.tag:SetTextColor(c[1], c[2], c[3])
	else
		r.tag:SetText("")
	end
	-- borda dourada: escolha sua (não a automática)
	UI.Paint(r.tagBtn.edge, g.rule and C.gold or C.line)
	-- onde está: ícone + nome + quantidade ("Bolsa 1", "Banco 164")
	local wh = {}
	if g.bag > 0 then wh[#wh + 1] = ICON_BAG .. " " .. string.format(L.LU_BAG, g.bag) end
	if g.bank > 0 then wh[#wh + 1] = ICON_BANK .. " " .. string.format(L.LU_BANK, g.bank) end
	r.where:SetText(table.concat(wh, "  "))
	-- o jeito escolhido fica claro; o outro, apagado
	local function Put(fs, v, on, pre)
		fs:SetText(v > 0 and ((pre or "") .. Money(v)) or "|cff6a6258—|r")
		local c = on and C.text or C.muted
		fs:SetTextColor(c[1], c[2], c[3])
		fs:SetAlpha(on and 1 or 0.55)
	end
	if g.bound then
		r.ah:SetText("|cff6a6258" .. L.LU_BOUND .. "|r")
		r.ah:SetAlpha(1)
		r.trend:Hide()
	else
		Put(r.ah, g.ahNet, g.how == "ah", g.approx and "~" or nil)
		-- subiu / desceu desde o dia anterior (vendendo: subir é bom)
		AH.TrendArrow(r.trend, g.ahEach and g.hkey, true)
	end
	Put(r.vendor, g.vendor, g.how == "sell")
	r.best:SetText(Money(g.best))
	r.best:SetTextColor(1, 0.82, 0.2)
	r:Show()
end

function LU.Paint()
	if not (panel and panel:IsShown()) then return end
	local all = LU.Collect()
	-- a ordem fica parada enquanto você olha: só item novo entra (no fim);
	-- refaz ao abrir a aba ou trocar Tudo / Sobrando
	if not panel.rank then
		panel.rank, panel.nextRank = {}, 0
	end
	for _, g in ipairs(all) do
		if not panel.rank[g.key] then
			panel.nextRank = panel.nextRank + 1
			panel.rank[g.key] = panel.nextRank
		end
	end
	table.sort(all, function(a, b) return panel.rank[a.key] < panel.rank[b.key] end)
	local ahView = LU.AHView()
	local list, sumAll, sumMarked = {}, 0, 0
	for _, g in ipairs(all) do
		sumAll = sumAll + g.best
		if g.rule == "ah" and not g.bound then sumMarked = sumMarked + g.ahNet end
		if not ahView or (g.cat == "ah" and not g.bound) then list[#list + 1] = g end
	end
	-- (mesma lista, mesma posição: não mexe na tela)
	local sig = { tostring(panel.off or 0), tostring(ahView), tostring(sumAll), tostring((panel:GetHeight() or 0)) }
	for _, g in ipairs(list) do
		sig[#sig + 1] = g.key .. ":" .. g.count .. ":" .. g.best .. ":" .. tostring(g.cat) .. ":" .. tostring(g.need) .. ":" .. NameOf(g)
			.. ":" .. tostring(g.hkey and AH.Trend and AH.Trend(g.hkey) or "")
	end
	sig = table.concat(sig, "|")
	LU.dirty = false
	if sig == panel.sig then return end
	panel.sig = sig
	panel.list = list
	panel.sum:SetText(string.format(L.LU_SUM, Money(sumAll), Money(sumMarked)))
	local items, src, t = LU.BankItems()
	if src == "syn" then
		panel.bank:SetText(string.format(L.LU_BANK_SYN, #items))
	elseif src == "own" then
		panel.bank:SetText(string.format(L.LU_BANK_AGO, AH.Ago(t)))
	else
		panel.bank:SetText(L.LU_BANK_NONE)
	end
	for _, ch in ipairs(panel.chips) do ch.Update() end
	-- a barra de anunciar só na visão Leiloar (na Tudo a lista ganha o espaço)
	panel.foot:SetShown(ahView)
	panel.postSum:SetShown(ahView)
	panel.post:SetShown(ahView)
	panel.durLabel:SetShown(ahView)
	for _, ch in ipairs(panel.durChips) do
		ch:SetShown(ahView)
		ch.Update()
	end
	panel.sb:ClearAllPoints()
	panel.sb:SetPoint("TOPRIGHT", -6, -TOP)
	panel.sb:SetPoint("BOTTOMRIGHT", -6, Bottom())
	panel.empty:SetText(ahView and L.LU_EMPTY_AH or L.LU_EMPTY)
	local h = (panel:GetHeight() or 400) - TOP - Bottom()
	local fit = math.max(1, math.floor(h / ROW_H))
	local maxOff = math.max(0, #list - fit)
	panel.off = math.max(0, math.min(panel.off or 0, maxOff))
	for i = 1, fit do
		local g = list[i + panel.off]
		local r = panel.rows[i]
		if g then
			if not r then
				r = NewRow()
				panel.rows[i] = r
			end
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", panel, "TOPLEFT", 10, -TOP - (i - 1) * ROW_H)
			r:SetPoint("RIGHT", panel, "RIGHT", maxOff > 0 and -20 or -10, 0)
			FillRow(r, g)
		elseif r then
			r:Hide()
		end
	end
	for i = fit + 1, #panel.rows do panel.rows[i]:Hide() end
	-- barrinha: só mostra onde a lista está
	local sb = panel.sb
	sb:SetShown(maxOff > 0)
	sb.maxOff, sb.fit, sb.trackH = maxOff, fit, h
	if maxOff > 0 then
		local th = math.max(20, math.floor(h * fit / #list))
		local ty = math.floor((h - th) * panel.off / maxOff + 0.5)
		sb.thumb:SetHeight(th)
		sb.thumb:ClearAllPoints()
		sb.thumb:SetPoint("TOP", sb, "TOP", 0, -ty)
		sb.thumbY, sb.thumbH = ty, th
	end
	panel.empty:SetShown(#list == 0)
	LU.PaintPost(all)
end

-- "Por 95o: voltou 2 de 3 · vendeu por 88o" (só para o que já voltou)
function LU.BackLine(g, price)
	local PR = NS.Prof
	if not (g and price and PR and PR.AucLine) then return nil end
	return PR.AucLine(PR.LinkName(g.link) or NameOf(g), price)
end

-- barra de baixo: quanto vai anunciar e o botão
function LU.PaintPost(all)
	if not panel then return end
	local q, inBank, sug = LU.PostQueue(all or panel.list)
	panel.queue = q
	local sum = 0
	for _, g in ipairs(q) do sum = sum + (g.ahNet or 0) end
	local txt
	if #q == 0 then
		txt = inBank > 0 and string.format(L.LU_POST_ONLYBANK, inBank) or L.LU_POST_NONE
	else
		txt = string.format(L.LU_POST_SUM, #q, Money(sum)) .. (inBank > 0 and string.format(L.LU_POST_BANK, inBank) or "")
	end
	if sug > 0 then txt = txt .. string.format(L.LU_POST_SUG, sug) end
	local first = q[1]
	local price = first and LU.PostPrice(first)
	-- o próximo já voltou do leilão: vem na frente
	local back, warn = LU.BackLine(first, price)
	if back then txt = (warn and "|cffff9e33" or "|cffd8cfc0") .. back .. "|r  ·  " .. txt end
	panel.postSum:SetText(txt)
	local ok = price ~= nil
	panel.post:SetEnabled(ok)
	panel.post:SetAlpha(ok and 1 or 0.45)
	panel.post.text:SetText(not first and L.LU_POST_EMPTY
		or (ok and string.format(L.LU_POST_BTN, LU.NameOf(first), 1, #q)) or L.LU_POST_WAIT)
	-- a linha do próximo a anunciar fica marcada
	for _, r in ipairs(panel.rows) do
		if r.nextMark then r.nextMark:SetShown(r:IsShown() and first ~= nil and r.g == first) end
	end
end

-- um anúncio por clique (o jogo exige)
function LU.PostNext()
	local g = panel and panel.queue and panel.queue[1]
	if not g then return false end
	local price = LU.PostPrice(g)
	if not price then return false end
	local ok = AH.Post({ id = g.id, count = g.bag, slots = g.slots, link = g.link }, price)
	if ok then
		if AH.ClearFresh then AH.ClearFresh(g.id) end -- (depois de anunciar, confere de novo)
		LU.dirty = true
	end
	return ok
end

local function Build()
	if panel then return panel end
	panel = CreateFrame("Frame", "EngenhocaLucro", holder)
	panel:SetAllPoints(holder)
	panel:Hide()
	panel.rows = {}
	local title = UI.Label(panel, L.LU_HEAD, "GameFontNormalLarge", C.gold)
	title:SetPoint("TOPLEFT", 72, -12) -- (à direita do retrato do leilão)
	local sub = UI.Label(panel, L.LU_SUB, "GameFontDisableSmall", C.muted)
	sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3)
	panel.sum = UI.Label(panel, "", "GameFontHighlight")
	panel.sum:SetPoint("TOPLEFT", 14, -50)
	local tipF = CreateFrame("Frame", nil, panel)
	tipF:SetAllPoints(panel.sum)
	tipF:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:SetText(L.LU_HEAD, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.LU_SUM_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	tipF:SetScript("OnLeave", function() GameTooltip:Hide() end)
	panel.bank = UI.Label(panel, "", "GameFontDisableSmall", C.muted)
	panel.bank:SetPoint("TOPLEFT", panel.sum, "BOTTOMLEFT", 0, -4)
	-- Tudo / Sobrando
	panel.chips = UI.Chips(panel, 0, 0, 90, { { "all", L.LU_ALL }, { "ah", L.LU_AHVIEW } },
		function() return D().profit == "ah" and "ah" or "all" end,
		function(v) D().profit = v; panel.off = 0; panel.rank = nil; panel.sig = nil; LU.Paint() end)
	for i, ch in ipairs(panel.chips) do
		ch:ClearAllPoints()
		ch:SetHeight(22)
		ch:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14 - (2 - i) * 96, -46)
		ch:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(i == 1 and L.LU_ALL or L.LU_AHVIEW, 1, 0.82, 0.2)
			GameTooltip:AddLine(i == 1 and L.LU_ALL_TT or L.LU_AHVIEW_TT, 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		ch:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	-- nomes das colunas
	local head = CreateFrame("Frame", nil, panel)
	head:SetPoint("TOPLEFT", 10, -TOP + 18)
	head:SetPoint("RIGHT", panel, "RIGHT", -18, 0)
	head:SetHeight(16)
	local function Col(text, x, w, just)
		local fs = UI.Label(head, text, "GameFontDisableSmall", C.gold)
		if x then fs:SetPoint("RIGHT", x, 0) else fs:SetPoint("LEFT", 36, 0) end
		if w then fs:SetWidth(w) end
		fs:SetJustifyH(just or "LEFT")
	end
	Col(L.LU_COL_ITEM)
	Col(L.LU_COL_TAG, COLS.tag, 70)
	Col(L.LU_COL_WHERE, COLS.where, 112)
	Col(L.LU_COL_AH, COLS.ah + 8, 96, "RIGHT")
	Col(L.LU_COL_VENDOR, COLS.vendor + 8, 96, "RIGHT")
	Col(L.LU_COL_BEST, COLS.best + 8, 96, "RIGHT")
	local line = head:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.35)
	line:SetPoint("BOTTOMLEFT", 0, -2)
	line:SetPoint("BOTTOMRIGHT", 0, -2)
	line:SetHeight(1)
	-- barra de baixo: anunciar o que está para Leiloar
	local foot = panel:CreateTexture(nil, "ARTWORK")
	foot:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.35)
	foot:SetPoint("BOTTOMLEFT", 10, BOTTOM - 6)
	foot:SetPoint("BOTTOMRIGHT", -10, BOTTOM - 6)
	foot:SetHeight(1)
	panel.foot = foot
	panel.postSum = UI.Label(panel, "", "GameFontHighlightSmall", C.muted)
	panel.postSum:SetPoint("BOTTOMLEFT", 14, 40)
	panel.postSum:SetPoint("RIGHT", panel, "RIGHT", -14, 0)
	-- duração (vale para o clique no item e para o Anunciar)
	panel.durLabel = UI.Label(panel, L.AH_DUR, "GameFontHighlightSmall", C.muted)
	panel.durLabel:SetPoint("BOTTOMLEFT", 14, 15)
	panel.durChips = UI.Chips(panel, 0, 0, 64, { { 1, L.AH_DUR_1 }, { 2, L.AH_DUR_2 }, { 3, L.AH_DUR_3 } },
		function() return tonumber(D().duration) or 2 end,
		function(v) D().duration = v; for _, ch in ipairs(panel.durChips) do ch.Update() end end)
	for i, ch in ipairs(panel.durChips) do
		ch:ClearAllPoints()
		ch:SetHeight(22)
		ch:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 74 + (i - 1) * 70, 9)
		ch:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(L.AH_DUR, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.LU_DUR_TT, 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		ch:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	panel.postSum:SetWordWrap(false)
	panel.post = UI.Button(panel, 270, 26, L.LU_POST_EMPTY, "primary")
	panel.post:SetPoint("BOTTOMRIGHT", -14, 9)
	panel.post.text:SetWidth(256) -- (nome comprido: o jogo corta com "...")
	panel.post.text:SetWordWrap(false)
	panel.post:SetScript("OnClick", function() LU.PostNext() LU.PaintPost() end)
	panel.post:SetScript("OnEnter", function(self)
		local g = panel.queue and panel.queue[1]
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.LU_POST_EMPTY, 1, 0.82, 0.2)
		local price = g and LU.PostPrice(g)
		if g and price then
			local qty = g.slots and g.slots[1] and g.slots[1].count or 1
			if AH.IsCommodity and g.slots and g.slots[1] then
				local IL = rawget(_G, "ItemLocation")
				local okL, loc = pcall(function() return IL and IL:CreateFromBagAndSlot(g.slots[1].bag, g.slots[1].slot) end)
				if okL and loc and AH.IsCommodity(loc) then qty = g.bag end
			end
			GameTooltip:AddLine(string.format(L.LU_POST_TT, LU.NameOf(g), qty, Money(price)), 0.9, 0.9, 0.9, true)
			local dep = AH.Deposit and AH.Deposit({ id = g.id, count = g.bag, slots = g.slots })
			if dep then GameTooltip:AddLine(string.format(L.LU_POST_DEP, Money(dep)), 0.7, 0.7, 0.7, true) end
			local back, warn = LU.BackLine(g, price)
			if back then GameTooltip:AddLine(back, 1, warn and 0.62 or 0.9, warn and 0.2 or 0.8, true) end
		end
		GameTooltip:AddLine(L.LU_POST_CLICK, 0.6, 0.6, 0.6, true)
		GameTooltip:Show()
	end)
	panel.post:SetScript("OnLeave", function() GameTooltip:Hide() end)
	panel.empty = UI.Label(panel, L.LU_EMPTY, "GameFontHighlightSmall", C.muted)
	panel.empty:SetPoint("TOPLEFT", 16, -TOP - 8)
	-- barrinha de rolagem: arrastar, clicar na trilha (uma página) ou a roda
	local sb = CreateFrame("Frame", nil, panel)
	sb:SetPoint("TOPRIGHT", -6, -TOP)
	sb:SetPoint("BOTTOMRIGHT", -6, BOTTOM)
	sb:SetWidth(8)
	sb.bg = sb:CreateTexture(nil, "BACKGROUND")
	sb.bg:SetAllPoints()
	sb.bg:SetColorTexture(1, 1, 1, 0.06)
	local thumb = CreateFrame("Button", nil, sb)
	thumb:SetWidth(8)
	thumb.tex = thumb:CreateTexture(nil, "ARTWORK")
	thumb.tex:SetAllPoints()
	thumb.tex:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.6)
	thumb:SetScript("OnEnter", function(self) self.tex:SetAlpha(1) end)
	thumb:SetScript("OnLeave", function(self) if not self.drag then self.tex:SetAlpha(0.8) end end)
	sb.thumb = thumb
	local function CursorY()
		local _, y = GetCursorPosition()
		local sc = sb.GetEffectiveScale and sb:GetEffectiveScale() or 1
		return (y or 0) / ((type(sc) == "number" and sc > 0) and sc or 1)
	end
	local function SetOffset(v)
		v = math.max(0, math.min(math.floor(v + 0.5), sb.maxOff or 0))
		if v ~= panel.off then
			panel.off = v
			LU.Paint()
		end
	end
	LU.SetOffset = SetOffset
	-- arrastar: conta a partir de onde começou (cursor e posição), sem vai-e-volta
	local function StopDrag()
		thumb.drag = nil
		thumb:SetScript("OnUpdate", nil)
		thumb.tex:SetAlpha(0.8)
	end
	thumb:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then return end
		self.drag = { y = CursorY(), off = panel.off or 0 }
		self:SetScript("OnUpdate", function()
			local d = self.drag
			if not d then return end
			if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then StopDrag() return end
			local range = (sb.trackH or 1) - (sb.thumbH or 0)
			if range <= 0 or (sb.maxOff or 0) <= 0 then return end
			SetOffset(d.off + (d.y - CursorY()) / range * sb.maxOff)
		end)
	end)
	thumb:SetScript("OnMouseUp", StopDrag)
	sb:EnableMouse(true)
	sb:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then return end
		local top = sb:GetTop()
		if not top then return end
		local y = top - CursorY()
		local page = math.max(1, (sb.fit or 1) - 1)
		if y < (sb.thumbY or 0) then SetOffset((panel.off or 0) - page)
		elseif y > (sb.thumbY or 0) + (sb.thumbH or 0) then SetOffset((panel.off or 0) + page) end
	end)
	panel.sb = sb
	panel:EnableMouseWheel(true)
	panel:SetScript("OnMouseWheel", function(_, d)
		panel.off = math.max(0, (panel.off or 0) - d * 3)
		LU.Paint()
	end)
	-- redesenha só quando algo mudou (bolsa, banco, preços, item carregou),
	-- no máximo uma vez por segundo
	local acc, sacc = 1, 0
	panel:SetScript("OnUpdate", function(_, e)
		acc, sacc = acc + e, sacc + e
		-- o preço de agora do próximo a anunciar (uma busca por vez)
		if sacc >= 0.5 then
			sacc = 0
			local q = panel.queue
			if LU.AHView() and q and q[1] and AH.NextSearch then
				local list = {}
				for i = 1, math.min(3, #q) do list[i] = { id = q[i].id, slots = q[i].slots } end
				AH.NextSearch(list)
			end
			LU.PaintPost()
		end
		if not LU.dirty or acc < 1 then return end
		acc = 0
		LU.Paint()
	end)
	return panel
end

local function OnShow()
	Build()
	panel:Show()
	-- "Atualizar preços" vem junto (a aba Melhorias pega de volta quando abre)
	local btn = AH.ScanButton and AH.ScanButton()
	if btn then
		btn:SetParent(holder)
		btn:SetFrameLevel((panel:GetFrameLevel() or 1) + 10)
		btn:ClearAllPoints()
		btn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -14, -14)
		btn:Show()
		if AH.UpdateButton then AH.UpdateButton() end
	end
	panel.off = 0
	panel.rank = nil
	panel.sig = nil
	LU.dirty = true
	LU.Paint()
end
local function OnHide()
	if panel then panel:Hide() end
end

-- leitura de preços terminou / peças mudaram: a aba refaz a conta
do
	local function Hook(t, k)
		local orig = t and t[k]
		if type(orig) ~= "function" then return end
		t[k] = function(...)
			LU.dirty = true
			return orig(...)
		end
	end
	Hook(AH, "Changed")
	Hook(NS.Upgrades, "AHChanged")
end

function LU.Attach()
	if holder or not (AH and AH.AddTab) then return end
	holder = AH.AddTab("Lucro", L.LU_TAB, L.LU_TITLE, OnShow, OnHide)
end

do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED",
		"PLAYERREAGENTBANKSLOTS_CHANGED", "BAG_UPDATE_DELAYED", "BAG_UPDATE", "BANK_TABS_CHANGED",
		"GET_ITEM_INFO_RECEIVED", "ITEM_DATA_LOAD_RESULT" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function(_, event)
		if not NS.db then return end
		if event == "AUCTION_HOUSE_SHOW" then
			-- 1.68.1: o padrão passou de 24 h para 8 h (uma vez só)
			if not D().durFix then
				D().durFix = 1
				if tonumber(D().duration) == 3 then D().duration = 2 end
			end
			LU.Attach()
		elseif event == "GET_ITEM_INFO_RECEIVED" or event == "ITEM_DATA_LOAD_RESULT" then
			-- um item carregou: se a aba está aberta, refaz (o limite de 1 por segundo segura a enxurrada)
			if panel and panel:IsShown() then LU.dirty = true end
		elseif event == "BANKFRAME_OPENED" then
			bankOpen = true
			LU.SaveBank()
			-- as abas do banco chegam depois: lê de novo
			if C_Timer and C_Timer.After then
				C_Timer.After(1, LU.SaveBank)
				C_Timer.After(3, LU.SaveBank)
			end
		elseif event == "BANKFRAME_CLOSED" then
			-- (ao fechar o jogo pode já devolver o banco vazio: não lê)
			bankOpen = false
			LU.dirty = true
		elseif bankOpen then
			-- (muitos avisos seguidos: uma leitura só, logo depois)
			if not ev.pend and C_Timer and C_Timer.After then
				ev.pend = true
				C_Timer.After(0.5, function() ev.pend = nil LU.SaveBank() end)
			elseif not C_Timer then
				LU.SaveBank()
			end
		elseif event ~= "BAG_UPDATE" then
			LU.dirty, LU.ownDirty = true, true
		end
	end)
end
