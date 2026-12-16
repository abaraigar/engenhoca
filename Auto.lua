-- Engenhoca - Automação
-- Missões (aceitar e entregar), conversa rápida com Alt, aceitar
-- ressurreição, reparar e vender lixo no vendedor.
-- * Shift segurado ao falar com o NPC: não faz nada (você decide).
-- * Missão que pede escolha de recompensa, ouro, moeda especial ou material
--   de profissão: para e deixa com você.
-- * Se o Leatrix Plus estiver ligado com o mesmo recurso, fica com ele (para
--   os dois não fazerem a mesma coisa ao mesmo tempo).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local Auto = {}
NS.Auto = Auto

NS.DEFAULTS.auto = { quests = true, skipRepeat = true, gossip = true, gossipMode = "always", res = true, repair = true, guild = true, junk = true,
	invite = "off" } -- invite: "off" | "friends" | "guild" (amigos e guilda)

------------------------------------------------------------------------
-- Ajudantes (também usados pelo Frames.lua)
------------------------------------------------------------------------
function NS.IsLoaded(name)
	if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) end
	if IsAddOnLoaded then return IsAddOnLoaded(name) end
end

-- o Leatrix Plus está carregado e com esta opção ligada?
function NS.LeatrixHas(key)
	if not NS.IsLoaded("Leatrix_Plus") then return false end
	return type(LeaPlusDB) == "table" and LeaPlusDB[key] == "On"
end

-- valor que dá para ler (não é "secreto")
function NS.Plain(v)
	if canaccessvalue then return canaccessvalue(v) and true or false end
	return not (issecretvalue and issecretvalue(v))
end
local Plain = NS.Plain

local function Money(v)
	if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then return C_CurrencyInfo.GetCoinTextureString(v) end
	if GetCoinTextureString then return GetCoinTextureString(v) end
	return tostring(v)
end

-- opção da Engenhoca -> opção equivalente do Leatrix Plus
local LEATRIX = {
	quests = "AutomateQuests", gossip = "AutomateGossip", res = "AutoAcceptRes",
	repair = "AutoRepairGear", junk = "AutoSellJunk",
}
Auto.LEATRIX = LEATRIX

local function On(key)
	local a = NS.db and NS.db.auto
	if not (a and a[key]) then return false end
	local lk = LEATRIX[key]
	return not (lk and NS.LeatrixHas(lk))
end
Auto.On = On

local function Hold() return IsShiftKeyDown and IsShiftKeyDown() end

------------------------------------------------------------------------
-- Convites de grupo: entra sozinho quando quem convida é seu amigo (e,
-- se quiser, da sua guilda). Shift segurado: você decide.
------------------------------------------------------------------------
local function BaseName(n) return type(n) == "string" and (n:match("^([^%-]+)") or n) or nil end
local function IsFriendOf(name, guid)
	local FL = C_FriendList
	if guid and FL and FL.IsFriend then
		local ok, r = pcall(FL.IsFriend, guid)
		if ok and r == true then return true end
	end
	if name and FL and FL.GetNumFriends and FL.GetFriendInfoByIndex then
		local okN, n = pcall(FL.GetNumFriends)
		for i = 1, (okN and type(n) == "number" and n or 0) do
			local ok, info = pcall(FL.GetFriendInfoByIndex, i)
			if ok and type(info) == "table" and BaseName(info.name) == BaseName(name) then return true end
		end
	end
	-- amigo do Battle.net jogando agora
	local BN = C_BattleNet
	if guid and BN and BN.GetGameAccountInfoByGUID then
		local ok, info = pcall(BN.GetGameAccountInfoByGUID, guid)
		if ok and type(info) == "table" then return true end
	end
	return false
end
local function IsGuildmate(name, guid)
	local fn = rawget(_G, "IsGuildMember")
	if guid and fn then
		local ok, r = pcall(fn, guid)
		if ok and r == true then return true end
	end
	local GI = C_GuildInfo
	if name and GI and GI.MemberExistsByName then
		local ok, r = pcall(GI.MemberExistsByName, name)
		if ok and r == true then return true end
	end
	return false
end
-- quem é: "friend" | "guild" | nil
function Auto.InviteWho(name, guid)
	if IsFriendOf(name, guid) then return "friend" end
	if IsGuildmate(name, guid) then return "guild" end
	return nil
end
-- (o Leatrix Plus também aceita convites: com ele ligado, a Engenhoca não age)
local function OnInvite(name, ...)
	local mode = NS.db.auto.invite or "off"
	if mode == "off" or Hold() or NS.LeatrixHas("AcceptPartyFriends") then return false end
	local guid = select(6, ...)
	if type(guid) ~= "string" or (issecretvalue and issecretvalue(guid)) then guid = nil end
	if type(name) ~= "string" or (issecretvalue and issecretvalue(name)) then return false end
	local who = Auto.InviteWho(name, guid)
	if not (who == "friend" or (who == "guild" and mode == "guild")) then return false end
	if not AcceptGroup then return false end
	pcall(AcceptGroup)
	if StaticPopup_Hide then pcall(StaticPopup_Hide, "PARTY_INVITE") end
	NS.Print(string.format(L.A_INVITE_DONE, name, who == "guild" and L.A_INVITE_W_GUILD or L.A_INVITE_W_FRIEND))
	return true
end
Auto.OnInvite = OnInvite

------------------------------------------------------------------------
-- Missões
------------------------------------------------------------------------
-- pede ouro para entregar?
local function NeedsGold()
	return GetQuestMoneyToGet and (GetQuestMoneyToGet() or 0) > 0
end

-- pede moeda especial ou material de profissão? (na tela de progresso)
local function NeedsSpecial()
	if NeedsGold() then return true end
	if GetNumQuestCurrencies and (GetNumQuestCurrencies() or 0) > 0 then return true end
	if GetNumQuestItems and GetQuestItemInfo and C_Item and C_Item.GetItemInfo then
		for i = 1, GetNumQuestItems() or 0 do
			local _, _, _, _, _, itemID = GetQuestItemInfo("required", i)
			if itemID then
				local reagent = select(17, C_Item.GetItemInfo(itemID))
				if reagent then return true end
			end
		end
	end
	return false
end

-- NPC com opções coloridas ou entre "< >" (pagar, escolher lado...): não mexe
local function SpecialNpc(options)
	for _, o in ipairs(options or {}) do
		local n = o.name
		if type(n) == "string" and Plain(n) and (n:find("|c", 1, true) or n:find("|C", 1, true) or n:find("<", 1, true)) then
			return true
		end
	end
	return false
end

-- conversa rápida: "always" = sempre (menos NPC especial), "alt" = só com Alt
-- (aí vale para qualquer NPC). Não repete a mesma opção em seguida, para não
-- ficar em volta num NPC que reabre a mesma conversa.
local lastPick, lastTime = nil, 0

local function QuickGossip(options)
	if not On("gossip") or #options ~= 1 then return end
	if (C_GossipInfo.GetNumAvailableQuests() or 0) > 0 or (C_GossipInfo.GetNumActiveQuests() or 0) > 0 then return end
	if NS.db.auto.gossipMode == "alt" then
		if not IsAltKeyDown() then return end
	elseif SpecialNpc(options) then
		return
	end
	local id = options[1].gossipOptionID
	local now = GetTime()
	if (id or "none") == lastPick and now - lastTime < 2 then return end
	lastPick, lastTime = id or "none", now
	if id then
		C_GossipInfo.SelectOption(id)
	elseif GossipFrame and GossipFrame.SelectGossipOption then
		GossipFrame:SelectGossipOption(1)
	end
end

-- missão repetível ou diária? (trocas, doações, buffs da Barreira do Inferno...)
local function SkipRepeat()
	local a = NS.db and NS.db.auto
	return a == nil or a.skipRepeat ~= false
end

local function QuestieRepeatable(qid)
	if not (qid and qid > 0) then return false end
	local ld = rawget(_G, "QuestieLoader")
	if type(ld) == "table" and ld.ImportModule then
		local okM, QDB = pcall(ld.ImportModule, ld, "QuestieDB")
		if okM and type(QDB) == "table" and QDB.IsRepeatable then
			local ok, r = pcall(QDB.IsRepeatable, qid)
			if ok and r == true then return true end
		end
	end
	return false
end

local function OnQuestLog(qid)
	if not (qid and qid > 0) then return nil end
	if C_QuestLog and C_QuestLog.IsOnQuest then
		local ok, v = pcall(C_QuestLog.IsOnQuest, qid)
		if ok and Plain(v) and type(v) == "boolean" then return v end
	end
	if GetQuestLogIndexByID then
		local ok, idx = pcall(GetQuestLogIndexByID, qid)
		if ok and Plain(idx) and type(idx) == "number" then return idx > 0 end
	end
	return nil
end

local function IsRepeatableQuest(qid, entry, isTurnIn)
	if type(entry) == "table" then
		if entry.repeatable == true then return true end
		if type(entry.frequency) == "number" and Plain(entry.frequency) and entry.frequency > 0 then return true end
		if type(entry.icon) == "string" and Plain(entry.icon)
			and (entry.icon:find("Daily", 1, true) or entry.icon:find("Repeatable", 1, true)) then
			return true
		end
		if not qid then qid = entry.questID end
	end
	if not qid and GetQuestID then
		local ok, id = pcall(GetQuestID)
		if ok and Plain(id) and type(id) == "number" and id > 0 then qid = id end
	end
	if qid and qid > 0 then
		if C_QuestLog and C_QuestLog.IsRepeatableQuest then
			local ok, r = pcall(C_QuestLog.IsRepeatableQuest, qid)
			if ok and Plain(r) and r == true then return true end
		end
		if QuestieRepeatable(qid) then return true end
		-- entrega direta de "?" azul (não está no seu diário de missões)
		if isTurnIn and OnQuestLog(qid) == false then return true end
	end
	if QuestIsDaily then
		local ok, d = pcall(QuestIsDaily)
		if ok and Plain(d) and d == true then return true end
	end
	if QuestIsWeekly then
		local ok, w = pcall(QuestIsWeekly)
		if ok and Plain(w) and w == true then return true end
	end
	return false
end

local function OnGossip()
	if Hold() or not C_GossipInfo then return end
	local options = C_GossipInfo.GetOptions and C_GossipInfo.GetOptions() or {}
	if On("quests") and not SpecialNpc(options) then
		local skip = SkipRepeat()
		for _, q in ipairs(C_GossipInfo.GetActiveQuests and C_GossipInfo.GetActiveQuests() or {}) do
			if q.isComplete and q.questID and not (skip and IsRepeatableQuest(q.questID, q, true)) then
				return C_GossipInfo.SelectActiveQuest(q.questID)
			end
		end
		for _, q in ipairs(C_GossipInfo.GetAvailableQuests and C_GossipInfo.GetAvailableQuests() or {}) do
			if q.questID and not (skip and IsRepeatableQuest(q.questID, q, false)) then
				return C_GossipInfo.SelectAvailableQuest(q.questID)
			end
		end
	end
	QuickGossip(options)
end

-- NPC antigo (tela de saudação em vez de conversa)
local function OnGreeting()
	if Hold() or not On("quests") then return end
	local skip = SkipRepeat()
	for i = 1, GetNumActiveQuests() or 0 do
		local title, done = GetActiveTitle(i)
		local qid = GetActiveQuestID and GetActiveQuestID(i) or nil
		if title and done and not (skip and IsRepeatableQuest(qid, nil, true)) then
			return SelectActiveQuest(i)
		end
	end
	for i = 1, GetNumAvailableQuests() or 0 do
		local _, freq, repeatable, _, qid = GetAvailableQuestInfo(i)
		local isRep = repeatable == true or (type(freq) == "number" and freq > 0) or IsRepeatableQuest(qid, nil, false)
		if not (skip and isRep) then return SelectAvailableQuest(i) end
	end
end

local function OnQuest(event, arg1)
	if Hold() or not On("quests") then return end
	local skip = SkipRepeat()
	if event == "QUEST_DETAIL" then
		if skip and IsRepeatableQuest(nil, nil, false) then return end
		if QuestGetAutoAccept and QuestGetAutoAccept() then
			CloseQuest() -- já foi aceita pelo jogo
		else
			AcceptQuest()
		end
	elseif event == "QUEST_ACCEPT_CONFIRM" then -- escolta iniciada por outro jogador
		ConfirmAcceptQuest()
		StaticPopup_Hide("QUEST_ACCEPT")
	elseif event == "QUEST_PROGRESS" then
		if skip and IsRepeatableQuest(nil, nil, true) then return end
		if IsQuestCompletable() and not NeedsSpecial() then CompleteQuest() end
	elseif event == "QUEST_COMPLETE" then
		if skip and IsRepeatableQuest(nil, nil, true) then return end
		if NeedsGold() then return end
		local n = GetNumQuestChoices() or 0
		if n <= 1 then GetQuestReward(n) end -- mais de uma recompensa: você escolhe
	elseif event == "QUEST_AUTOCOMPLETE" then
		if ShowQuestComplete and arg1 then pcall(ShowQuestComplete, arg1) end
	end
end

------------------------------------------------------------------------
-- Ressurreição
------------------------------------------------------------------------
local function OnRes(name)
	if not On("res") then return end
	if name and UnitAffectingCombat then
		local ok, busy = pcall(UnitAffectingCombat, name)
		if ok and Plain(busy) and busy then return end -- quem ressuscita está em combate
	end
	AcceptResurrect()
	for _, which in ipairs({ "RESURRECT", "RESURRECT_NO_SICKNESS", "RESURRECT_NO_TIMER" }) do
		StaticPopup_Hide(which)
	end
end

------------------------------------------------------------------------
-- Vendedor: reparar e vender lixo
------------------------------------------------------------------------
local merchantOpen = false
local function AtMerchant()
	return merchantOpen or (MerchantFrame and MerchantFrame:IsShown())
end

local function PayRepair(cost)
	if GetMoney() < cost then
		NS.Print(L.MSG_REPAIR_POOR:format(Money(cost)))
		return
	end
	RepairAllItems()
	NS.Print(L.MSG_REPAIR:format(Money(cost)))
end

local function Repair()
	if not (CanMerchantRepair and CanMerchantRepair()) then return end
	local cost, can = GetRepairAllCost()
	if not can or not cost or cost <= 0 then return end
	local a = NS.db.auto
	if a.guild and IsInGuild() and CanGuildBankRepair and CanGuildBankRepair() then
		local limit = GetGuildBankWithdrawMoney and GetGuildBankWithdrawMoney() or 0
		if limit < 0 or limit >= cost then
			RepairAllItems(true)
			-- confere logo depois: se a guilda não pagou (limite do dia), paga com o seu
			C_Timer.After(1, function()
				if not AtMerchant() then return end
				local left, still = GetRepairAllCost()
				if still and left and left > 0 then
					PayRepair(left)
				else
					NS.Print(L.MSG_REPAIR_GUILD:format(Money(cost)))
				end
			end)
			return
		end
	end
	PayRepair(cost)
end

local sell -- { passes, count, value, seen, triedAll }

local function LastBag()
	return NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4
end

local function ItemSellInfo(info)
	if not info then return nil, 0 end
	local fn = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
	local q, price = info.quality, 0
	if fn and (info.itemID or info.hyperlink) then
		local ok, _, _, iq, _, _, _, _, _, _, _, sellP = pcall(fn, info.itemID or info.hyperlink)
		if ok then
			if q == nil then q = iq end
			price = tonumber(sellP) or 0
		end
	end
	return q, price
end

local function StopSelling()
	if sell and sell.count > 0 then
		NS.Print(L.MSG_JUNK:format(sell.count, Money(sell.value)))
	end
	sell = nil
end

-- cada passada vende o lixo que estiver livre; repete enquanto houver
-- lixo (o servidor vende alguns por vez)
local function SellPass()
	if not sell then return end
	if not AtMerchant() then
		StopSelling()
		return
	end
	local useItem = (C_Container and C_Container.UseContainerItem) or rawget(_G, "UseContainerItem")
	local left = 0
	for bag = 0, LastBag() do
		local slots = C_Container and C_Container.GetContainerNumSlots and (C_Container.GetContainerNumSlots(bag) or 0) or 0
		for slot = 1, slots do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and not info.hasNoValue then
				local q, price = ItemSellInfo(info)
				if q == 0 then
					local okD, cur, max = pcall(C_Container.GetContainerItemDurability, bag, slot)
					local broken = okD and max and max > 0 and cur == 0 -- vendedor não compra quebrado
					if price > 0 and not broken then
						left = left + 1
						if not info.isLocked and useItem then
							local key = bag * 1000 + slot
							if not sell.seen[key] then
								sell.seen[key] = true
								sell.count = sell.count + 1
								sell.value = sell.value + price * (info.stackCount or 1)
							end
							pcall(useItem, bag, slot)
						end
					end
				end
			end
		end
	end
	-- se ainda sobrou lixo depois da 1ª passada, tenta o botão nativo do jogo
	if left > 0 and sell.passes == 1 and not sell.triedAll and C_MerchantFrame and C_MerchantFrame.SellAllJunkItems then
		sell.triedAll = true
		pcall(C_MerchantFrame.SellAllJunkItems)
	end
	sell.passes = sell.passes + 1
	if left == 0 or sell.passes >= 10 then
		StopSelling()
	else
		C_Timer.After(0.3, SellPass)
	end
end

local function SellJunk()
	if not ((C_Container and C_Container.UseContainerItem) or rawget(_G, "UseContainerItem")) then return end
	sell = { passes = 0, count = 0, value = 0, seen = {} }
	SellPass()
end

local function OnMerchant()
	merchantOpen = true
	if Hold() then return end
	-- espera um instante para a janela do vendedor terminar de abrir antes de reparar/vender
	local function Go()
		if not merchantOpen or Hold() then return end
		if On("repair") then Repair() end
		if On("junk") then SellJunk() end
	end
	if C_Timer and C_Timer.After then C_Timer.After(0.15, Go) else Go() end
end

------------------------------------------------------------------------
-- Eventos
------------------------------------------------------------------------
local QUEST_EVENTS = {
	QUEST_DETAIL = true, QUEST_ACCEPT_CONFIRM = true, QUEST_PROGRESS = true,
	QUEST_COMPLETE = true, QUEST_AUTOCOMPLETE = true,
}

local ev = CreateFrame("Frame")
for _, e in ipairs({
	"GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_ACCEPT_CONFIRM", "QUEST_PROGRESS",
	"QUEST_COMPLETE", "QUEST_AUTOCOMPLETE", "RESURRECT_REQUEST", "MERCHANT_SHOW",
	"MERCHANT_CLOSED", "UI_ERROR_MESSAGE", "PARTY_INVITE_REQUEST",
}) do
	pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, arg1, arg2, ...)
	if not NS.db then return end
	if event == "PARTY_INVITE_REQUEST" then
		pcall(OnInvite, arg1, arg2, ...)
	elseif event == "GOSSIP_SHOW" then
		OnGossip()
	elseif event == "QUEST_GREETING" then
		OnGreeting()
	elseif QUEST_EVENTS[event] then
		OnQuest(event, arg1)
	elseif event == "RESURRECT_REQUEST" then
		OnRes(arg1)
	elseif event == "MERCHANT_SHOW" then
		OnMerchant()
	elseif event == "MERCHANT_CLOSED" then
		merchantOpen = false
		if sell then StopSelling() end
	elseif event == "UI_ERROR_MESSAGE" then
		-- vendedor que não compra, ou ouro no limite: para de vender
		if sell and arg2 and (arg2 == ERR_VENDOR_DOESNT_BUY or arg2 == ERR_TOO_MUCH_GOLD) then StopSelling() end
	end
end)

------------------------------------------------------------------------
-- Aba Automação
------------------------------------------------------------------------
local NAMES = { quests = "A_QUESTS", gossip = "A_GOSSIP", res = "A_RES", repair = "A_REPAIR", junk = "A_JUNK" }

-- o que o Leatrix Plus ainda está fazendo no lugar da Engenhoca
function Auto.LeatrixList()
	local list = {}
	for _, k in ipairs({ "quests", "gossip", "res", "repair", "junk" }) do
		if NS.LeatrixHas(LEATRIX[k]) then list[#list + 1] = L[NAMES[k]] end
	end
	return list
end

local function Opt(key)
	return function() return NS.db.auto[key] end,
		function(v)
			NS.db.auto[key] = v and true or false
			NS.Refresh()
		end
end

local function CardAt(body, title, y, h)
	local card = UI.Card(body, title)
	card:SetPoint("TOPLEFT", 0, y)
	card:SetPoint("RIGHT", body, "RIGHT", 0, 0)
	card:SetHeight(h)
	return card
end
NS.CardAt = CardAt

local function Checks(card, list)
	local y = -40
	for _, o in ipairs(list) do
		local get, set = Opt(o[1])
		UI.Check(card, o[2], get, set, o[3]):SetPoint("TOPLEFT", 14, y)
		y = y - 40
	end
end

------------------------------------------------------------------------
-- Exemplos da aba Automação: o passo a passo, com cada linha acesa quando
-- a opção está ligada
------------------------------------------------------------------------
local function Steps(p, list)
	local rows = {}
	local y = -24
	for _, it in ipairs(list) do
		local r = CreateFrame("Frame", nil, p)
		r:SetSize(NS.PREV_W - 16, 22)
		r:SetPoint("TOPLEFT", 8, y)
		r.icon = r:CreateTexture(nil, "ARTWORK")
		r.icon:SetSize(18, 18)
		r.icon:SetPoint("LEFT")
		r.icon:SetTexture(it.icon)
		if it.crop then r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
		r.text = UI.Label(r, "", "GameFontHighlightSmall", C.text)
		r.text:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
		r.text:SetPoint("RIGHT", r, "RIGHT", 0, 0)
		r.text:SetWordWrap(false)
		r.it = it
		rows[#rows + 1] = r
		y = y - 24
	end
	return rows, y
end

local function PaintSteps(rows)
	for _, r in ipairs(rows) do
		local on = r.it.on()
		r:SetAlpha(on and 1 or 0.35)
		r.icon:SetDesaturated(not on)
		r.text:SetText(r.it.text())
	end
end

-- exemplo dos convites: quem convida e o que acontece
local function InvitePreview(card)
	local p = UI.Preview(card)
	local a = NS.db.auto
	local rows = Steps(p, {
		{ icon = "Interface\\Icons\\INV_Misc_GroupNeedMore", crop = true, on = function() return (a.invite or "off") ~= "off" end,
			text = function() return (a.invite or "off") ~= "off" and L.PV_INV_FRIEND or L.PV_INV_FRIEND_ASK end },
		{ icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01", crop = true, on = function() return a.invite == "guild" end,
			text = function() return a.invite == "guild" and L.PV_INV_GUILD or L.PV_INV_GUILD_ASK end },
		{ icon = "Interface\\Icons\\INV_Misc_QuestionMark", crop = true, on = function() return false end,
			text = function() return L.PV_INV_OTHER end },
	})
	UI.track[#UI.track + 1] = { Update = function() PaintSteps(rows) end }
end

local function QuestsPreview(card)
	local p = UI.Preview(card)
	local a = NS.db.auto
	local rows, y = Steps(p, {
		{ icon = "Interface\\GossipFrame\\AvailableQuestIcon", on = function() return a.quests end, text = function() return L.PV_Q_ACCEPT end },
		{ icon = "Interface\\GossipFrame\\ActiveQuestIcon", on = function() return a.quests end, text = function() return L.PV_Q_TURNIN end },
		{ icon = "Interface\\GossipFrame\\DailyQuestIcon", on = function() return a.quests and a.skipRepeat ~= false end, text = function() return L.PV_Q_SKIP_REP end },
		{ icon = "Interface\\GossipFrame\\GossipGossipIcon", on = function() return a.gossip end,
			text = function() return a.gossipMode == "alt" and L.PV_GOSSIP_ALT or L.PV_GOSSIP end },
		{ icon = "Interface\\Icons\\Spell_Holy_Resurrection", crop = true, on = function() return a.res end, text = function() return L.PV_RES end },
	})
	local shift = UI.Label(p, L.PV_SHIFT, "GameFontHighlightSmall", C.muted)
	shift:SetPoint("TOPLEFT", 8, y - 8)
	shift:SetPoint("RIGHT", p, "RIGHT", -8, 0)
	shift:SetSpacing(2)
	UI.track[#UI.track + 1] = { Update = function() PaintSteps(rows) end }
end
NS.Previews = NS.Previews or {}
NS.Previews.autoq = QuestsPreview -- (o guia mostra o mesmo exemplo)

-- itens cinza nas bolsas: quantos e quanto valem
local function JunkInBags()
	local count, value = 0, 0
	if not (C_Container and C_Item) then return 0, 0 end
	for bag = 0, LastBag() do
		for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and info.quality == 0 and not info.hasNoValue then
				local price = select(11, C_Item.GetItemInfo(info.itemID or info.hyperlink)) or 0
				if price > 0 then
					count = count + (info.stackCount or 1)
					value = value + price * (info.stackCount or 1)
				end
			end
		end
	end
	return count, value
end
Auto.JunkInBags = JunkInBags

local function MerchantPreview(card)
	local p = UI.Preview(card)
	local a = NS.db.auto
	local rows, y = Steps(p, {
		{ icon = "Interface\\Icons\\Trade_BlackSmithing", crop = true, on = function() return a.repair end, text = function() return L.PV_REPAIR end },
		{ icon = "Interface\\Icons\\INV_Shirt_GuildTabard_01", crop = true, on = function() return a.repair and a.guild end, text = function() return L.PV_REPAIR_GUILD end },
		{ icon = "Interface\\Icons\\INV_Misc_Bag_07", crop = true, on = function() return a.junk end, text = function() return L.PV_JUNK end },
	})
	local result = UI.Label(p, "", "GameFontHighlightSmall", C.gold)
	result:SetPoint("TOPLEFT", 8, y)
	result:SetPoint("RIGHT", p, "RIGHT", -8, 0)
	UI.PreviewButton(p, L.PV_JUNK_TEST, function()
		local n, v = JunkInBags()
		result:SetText(n > 0 and L.PV_JUNK_RESULT:format(n, Money(v)) or L.PV_JUNK_NONE)
	end)
	UI.track[#UI.track + 1] = { Update = function() PaintSteps(rows) end }
end
NS.Previews = NS.Previews or {}
NS.Previews.autov = MerchantPreview -- (o guia mostra o mesmo exemplo)

NS.AddPage({
	key = "auto", order = 80, title = L.AUTO_TAB, sub = L.AUTO_SUB,
	icon = "Interface\\Icons\\INV_Gizmo_01", desc = L.AUTO_DESC,
	build = function(body)
		local quests = CardAt(body, L.SEC_QUESTS, 0, 248)
		local getQ, setQ = Opt("quests")
		UI.Check(quests, L.A_QUESTS, getQ, setQ, L.A_QUESTS_DESC):SetPoint("TOPLEFT", 14, -40)
		local sr = UI.Check(quests, L.A_SKIP_REP, function() return NS.db.auto.skipRepeat ~= false end, function(v)
			NS.db.auto.skipRepeat = v and true or false
			NS.Refresh()
		end, L.A_SKIP_REP_DESC)
		sr:SetPoint("TOPLEFT", 42, -78)
		sr:SetPoint("RIGHT", quests, "RIGHT", NS.PREV_R, 0)
		local getG, setG = Opt("gossip")
		UI.Check(quests, L.A_GOSSIP, getG, setG, L.A_GOSSIP_DESC):SetPoint("TOPLEFT", 14, -118)
		-- quando a conversa rápida age: sempre ou só com Alt
		UI.Chips(quests, 42, -158, 130, { { "always", L.GOSSIP_ALWAYS }, { "alt", L.GOSSIP_ALT } },
			function() return NS.db.auto.gossipMode end,
			function(v)
				NS.db.auto.gossipMode = v
				NS.Refresh()
			end)
		local getRes, setRes = Opt("res")
		UI.Check(quests, L.A_RES, getRes, setRes, L.A_RES_DESC):SetPoint("TOPLEFT", 14, -198)
		QuestsPreview(quests)
		local merchant = CardAt(body, L.SEC_MERCHANT, -258, 168)
		Checks(merchant, {
			{ "repair", L.A_REPAIR, L.A_REPAIR_DESC },
			{ "guild", L.A_GUILD, L.A_GUILD_DESC },
			{ "junk", L.A_JUNK, L.A_JUNK_DESC },
		})
		MerchantPreview(merchant)
		-- convites de grupo
		local inv = CardAt(body, L.SEC_INVITE, -436, 138)
		local il = UI.TipLabel(inv, L.A_INVITE, L.A_INVITE_TT)
		il:SetPoint("TOPLEFT", 14, -34)
		UI.Chips(inv, 14, -54, 132, { { "off", L.A_INVITE_OFF }, { "friends", L.A_INVITE_FRIENDS }, { "guild", L.A_INVITE_GUILD } },
			function() return NS.db.auto.invite or "off" end,
			function(v)
				NS.db.auto.invite = v
				NS.Refresh()
			end)
		local inote = UI.Label(inv, L.A_INVITE_DESC, "GameFontHighlightSmall", C.muted)
		inote:SetPoint("TOPLEFT", 14, -90)
		inote:SetPoint("RIGHT", inv, "RIGHT", NS.PREV_R, 0)
		InvitePreview(inv)
		local note = UI.Label(body, "", "GameFontHighlightSmall", C.warn)
		note:SetPoint("TOPLEFT", 2, -584)
		note:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		note:SetSpacing(2)
		UI.track[#UI.track + 1] = {
			Update = function()
				local list = Auto.LeatrixList()
				note:SetText(#list > 0 and L.AUTO_LEATRIX:format(table.concat(list, ", ")) or "")
			end,
		}
	end,
})
