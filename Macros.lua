-- Engenhoca - Macros: monte uma macro clicando (a habilidade, em quem, e uns
-- extras), veja o texto pronto e crie na lista de macros do próprio jogo.
-- Depois é só arrastar para a barra. As abas Recargas e Barra já entendem
-- macro de uma habilidade (aparece como a habilidade).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local MC = {}
NS.Macros = MC
NS.DEFAULTS.macros = { made = {} } -- [nome da macro] = true: as que a Engenhoca criou

local function D() return NS.db.macros end
local ICON = 134400 -- o "?" do jogo: com #showtooltip vira o ícone da habilidade
local MAX_BODY = 255

-- o que está sendo montado
local state = { spell = nil, who = "mouseover", stop = false, altSelf = false, trinkets = false, recipe = "spell",
	customBody = nil, customName = nil, customIcon = nil,
	-- Sequência (/castsequence): cada aperto lança o próximo passo
	mode = "one", steps = {}, rsecs = 0, rtarget = true, rcombat = true, rshift = false, startattack = false,
	seqName = nil }
MC.state = state
MC.MAX_STEPS = 10

------------------------------------------------------------------------
-- O texto da macro
------------------------------------------------------------------------
local WHO_COND = {
	mouseover = "[@mouseover,exists,nodead]", tot = "[@targettarget,exists,nodead]", focus = "[@focus,exists,nodead]",
	self = "[@player]", cursor = "[@cursor]",
}
-- "reset=4/target/combat/shift" (nil = nunca volta sozinha ao 1º passo)
function MC.ResetText(st)
	local parts = {}
	if (tonumber(st.rsecs) or 0) > 0 then parts[#parts + 1] = tostring(math.floor(st.rsecs)) end
	if st.rtarget then parts[#parts + 1] = "target" end
	if st.rcombat then parts[#parts + 1] = "combat" end
	if st.rshift then parts[#parts + 1] = "shift" end
	return #parts > 0 and ("reset=" .. table.concat(parts, "/")) or nil
end
function MC.SeqBody(st)
	local steps = st.steps or {}
	if #steps == 0 then return nil end
	local lines = { "#showtooltip" }
	if st.stop then lines[#lines + 1] = "/stopcasting" end
	if st.startattack then lines[#lines + 1] = "/startattack" end
	if st.trinkets then
		lines[#lines + 1] = "/use 13"
		lines[#lines + 1] = "/use 14"
	end
	local who = st.who or "normal"
	local cond = WHO_COND[who]
	if cond and (who == "mouseover" or who == "tot" or who == "focus") then cond = cond .. "[]" end
	local names = {}
	for i, e in ipairs(steps) do names[i] = e.name end
	local parts = { "/castsequence" }
	if cond then parts[#parts + 1] = cond end
	local rs = MC.ResetText(st)
	if rs then parts[#parts + 1] = rs end
	parts[#parts + 1] = table.concat(names, ", ")
	lines[#lines + 1] = table.concat(parts, " ")
	return table.concat(lines, "\n")
end
function MC.AutoBody(st)
	st = st or state
	if st.mode == "seq" then return MC.SeqBody(st) end
	if st.recipe == "mount" then return "#showtooltip\n/run C_MountJournal.SummonByID(0)" end
	local sp = st.spell
	if not (sp and type(sp.name) == "string") then return nil end
	local lines = { "#showtooltip" }
	if st.stop then lines[#lines + 1] = "/stopcasting" end
	if st.trinkets then
		lines[#lines + 1] = "/use 13"
		lines[#lines + 1] = "/use 14"
	end
	local who = st.who or "normal"
	local conds = {}
	if st.altSelf and who ~= "self" then conds[#conds + 1] = "[mod:alt,@player]" end
	if WHO_COND[who] then conds[#conds + 1] = WHO_COND[who] end
	-- sem ninguém lá (mouse fora, sem foco...): no seu alvo, como sempre
	if #conds > 0 and (who == "mouseover" or who == "tot" or who == "focus" or who == "normal") then conds[#conds + 1] = "[]" end
	lines[#lines + 1] = "/cast " .. (#conds > 0 and (table.concat(conds) .. " ") or "") .. sp.name
	return table.concat(lines, "\n")
end
function MC.Body(st)
	st = st or state
	if type(st.customBody) == "string" and st.customBody ~= "" then return st.customBody end
	return MC.AutoBody(st)
end

-- nome da macro (o jogo aceita 16 letras): o nome da habilidade, cortado
local function Cut16(s)
	local out, n = {}, 0
	for ch in tostring(s):gmatch("[%z\1-\127\194-\244][\128-\191]*") do
		n = n + 1
		if n > 16 then break end
		out[n] = ch
	end
	return table.concat(out)
end
function MC.Name(st)
	st = st or state
	if type(st.customName) == "string" and st.customName ~= "" then return Cut16(st.customName) end
	if st.mode == "seq" then
		if type(st.seqName) == "string" and st.seqName ~= "" then return Cut16(st.seqName) end
		local e = st.steps and st.steps[1]
		return e and Cut16(L.MC_SEQ_NAME:format(e.name)) or nil
	end
	if st.recipe == "mount" then return Cut16(L.MC_MOUNT_NAME) end
	return st.spell and Cut16(st.spell.name) or nil
end

------------------------------------------------------------------------
-- Criar, achar, arrastar, apagar (só fora de combate: regra do jogo)
------------------------------------------------------------------------
local function InCombat() return InCombatLockdown and InCombatLockdown() end
local function IndexOf(name)
	if not (name and GetMacroIndexByName) then return nil end
	local ok, i = pcall(GetMacroIndexByName, name)
	return (ok and type(i) == "number" and i > 0) and i or nil
end
MC.IndexOf = IndexOf

-- devolve o número da macro e "created" | "updated"; ou false e o motivo
function MC.Create(st)
	st = st or state
	if InCombat() then return false, "combat" end
	local body = MC.Body(st)
	if not body then return false, "nospell" end
	if #body > MAX_BODY then return false, "long" end
	local name = MC.Name(st)
	local idx = IndexOf(name)
	if idx then
		-- já existe uma com esse nome: atualiza o texto
		if not pcall(EditMacro, idx, name, ICON, body) then return false, "fail" end
		D().made[name] = true
		return idx, "updated"
	end
	local okN, nAcc, nChar = pcall(GetNumMacros)
	nAcc, nChar = okN and tonumber(nAcc) or 0, okN and tonumber(nChar) or 0
	-- a habilidade é deste personagem: prefere a lista dele
	local perChar = nChar < (tonumber(rawget(_G, "MAX_CHARACTER_MACROS")) or 18)
	if not perChar and nAcc >= (tonumber(rawget(_G, "MAX_ACCOUNT_MACROS")) or 120) then return false, "full" end
	local ok, i = pcall(CreateMacro, name, ICON, body, perChar)
	if not ok or type(i) ~= "number" then return false, "fail" end
	D().made[name] = true
	return i, "created"
end

-- põe na sua mão para arrastar até a barra
function MC.Pickup(name)
	local i = IndexOf(name)
	if not i or InCombat() then return false end
	return (pcall(PickupMacro, i))
end

function MC.Delete(name)
	local i = IndexOf(name)
	D().made[name] = nil
	if not i or InCombat() then return false end
	return (pcall(DeleteMacro, i))
end

-- as macros que a Engenhoca criou e ainda existem (as que você apagou no jogo saem)
function MC.Made()
	local out = {}
	for name in pairs(D().made) do
		local i = IndexOf(name)
		if i then
			local ok, _, icon = pcall(GetMacroInfo, i)
			out[#out + 1] = { name = name, icon = ok and icon or ICON, index = i }
		else
			D().made[name] = nil
		end
	end
	table.sort(out, function(a, b) return a.name < b.name end)
	return out
end

-- todas as suas habilidades (ajuda e ataque), uma vez cada
function MC.Spells()
	local list, seen = {}, {}
	local CL = NS.Clicks
	for _, side in ipairs({ "help", "harm" }) do
		for _, e in ipairs(CL and CL.Spells and CL.Spells(side) or {}) do
			if not seen[e.name] then
				seen[e.name] = true
				list[#list + 1] = e
			end
		end
	end
	table.sort(list, function(a, b) return a.name < b.name end)
	return list
end

-- o que cada aperto faz, para mostrar ao lado
function MC.SeqExplain(st)
	st = st or state
	local steps = st.steps or {}
	if #steps == 0 then return nil end
	local out = {}
	for i, e in ipairs(steps) do out[#out + 1] = L.MC_SEQ_PRESS:format(i, e.name) end
	local back = {}
	if (tonumber(st.rsecs) or 0) > 0 then back[#back + 1] = L.MC_SEQ_BACK_IDLE:format(st.rsecs) end
	if st.rtarget then back[#back + 1] = L.MC_SEQ_R_TARGET end
	if st.rcombat then back[#back + 1] = L.MC_SEQ_R_COMBAT end
	if st.rshift then back[#back + 1] = L.MC_SEQ_R_SHIFT end
	out[#out + 1] = L.MC_SEQ_BACK:format(#back > 0 and table.concat(back, ", ") or L.MC_SEQ_NEVER)
	return table.concat(out, "\n")
end

-- Prontas por classe: só aparecem com as habilidades que você já conhece
-- (cada passo: o 1º número que você conhece da lista). Os nomes vêm do jogo.
MC.PRESETS = {
	WARRIOR = {
		{ key = "op", label = "MC_PRE_OP", name = "MC_PRE_OP_N", min = 3, secs = 4, target = true, combat = false,
			steps = { { 2457 }, { 7384 }, { 2458 } } },
	},
	SHAMAN = {
		{ key = "tot", label = "MC_PRE_TOT", name = "MC_PRE_TOT_N", min = 2, secs = 10, target = false, combat = true,
			steps = { { 8075, 8071 }, { 3599, 8190, 8227 }, { 5675, 5394 }, { 8512, 8835, 8177 } } },
	},
	ROGUE = {
		{ key = "cb", label = "MC_PRE_CB", name = "MC_PRE_CB_N", min = 4, secs = 0, target = true, combat = true,
			steps = { { 1752 }, { 1752 }, { 1752 }, { 2098 } } },
	},
	WARLOCK = {
		{ key = "dot", label = "MC_PRE_DOT", name = "MC_PRE_DOT_N", min = 2, secs = 0, target = true, combat = true,
			steps = { { 172 }, { 980 }, { 348 } } },
	},
	DRUID = {
		{ key = "dot", label = "MC_PRE_DOT", name = "MC_PRE_DOT_N", min = 2, secs = 0, target = true, combat = true,
			steps = { { 770 }, { 8921 } } },
	},
	HUNTER = {
		{ key = "mk", label = "MC_PRE_MK", name = "MC_PRE_MK_N", min = 2, secs = 0, target = true, combat = true,
			steps = { { 1130 }, { 1978 } } },
	},
	PRIEST = {
		{ key = "dot", label = "MC_PRE_DOT", name = "MC_PRE_DOT_N", min = 2, secs = 0, target = true, combat = true,
			steps = { { 589 }, { 14914 } } },
	},
}
local function KnownByName()
	local t = {}
	for _, e in ipairs(MC.Spells()) do t[e.name] = e end
	return t
end
local function NameOf(id)
	if C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, id)
		if ok and type(n) == "string" then return n end
	end
	local fn = rawget(_G, "GetSpellInfo")
	if fn then
		local ok, n = pcall(fn, id)
		if ok and type(n) == "string" then return n end
	end
end
-- as prontas da sua classe que dá para montar agora: { pr, steps = { e... } }
function MC.Presets()
	local cls
	if UnitClass then cls = select(2, UnitClass("player")) end
	local out = {}
	local list = cls and MC.PRESETS[cls]
	if not list then return out end
	local known = KnownByName()
	for _, pr in ipairs(list) do
		local steps = {}
		for _, alts in ipairs(pr.steps) do
			for _, id in ipairs(alts) do
				local e = known[NameOf(id) or ""]
				if e then
					steps[#steps + 1] = e
					break
				end
			end
		end
		if #steps >= (pr.min or 2) then out[#out + 1] = { pr = pr, steps = steps } end
	end
	return out
end
function MC.LoadPreset(p)
	state.mode = "seq"
	state.steps = {}
	for i, e in ipairs(p.steps) do state.steps[i] = e end
	state.rsecs = p.pr.secs or 0
	state.rtarget = p.pr.target and true or false
	state.rcombat = p.pr.combat and true or false
	state.rshift = false
	state.who = "normal"
	state.seqName = L[p.pr.name]
	state.customBody, state.customName, state.customIcon = nil, nil, nil
end

local REASON = { combat = "MC_ERR_COMBAT", nospell = "MC_ERR_NOSPELL", long = "MC_ERR_LONG", full = "MC_ERR_FULL", fail = "MC_ERR_FAIL" }

------------------------------------------------------------------------
-- A página
------------------------------------------------------------------------
local COLS, ROWS, CELL = 14, 3, 28

NS.AddPage({
	key = "macros", order = 30.2, title = L.MC_TAB, sub = L.MC_SUB, group = "actions", short = L.MC_TAB,
	icon = "Interface\\Icons\\INV_Scroll_03", desc = L.MC_DESC,
	build = function(body)
		local card = NS.CardAt(body, L.MC_SEC_BUILD, 0, 374)
		-- modo: uma habilidade ou uma sequência (cada aperto, o próximo passo)
		local modeRow = UI.Chips(card, 14, -32, 150, { { "one", L.MC_MODE_ONE }, { "seq", L.MC_MODE_SEQ } },
			function() return state.mode end,
			function(v)
				state.mode = v
				state.customBody, state.customName, state.customIcon = nil, nil, nil
				NS.Refresh()
			end)
		for _, ch in ipairs(modeRow) do
			ch:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(L.MC_MODE_SEQ, 1, 0.82, 0.2)
				GameTooltip:AddLine(L.MC_MODE_TT, 0.9, 0.9, 0.9, true)
				GameTooltip:Show()
			end)
			ch:SetScript("OnLeave", function() GameTooltip:Hide() end)
		end
		-- 1) a habilidade: procura + ícones (roda do mouse rola)
		local l1 = UI.Label(card, L.MC_STEP1, "GameFontHighlight", C.gold)
		l1:SetPoint("TOPLEFT", 14, -70)
		local sb = CreateFrame("Frame", nil, card)
		sb:SetSize(150, 20)
		sb:SetPoint("TOPRIGHT", card, "TOPRIGHT", NS.PREV_R, -66)
		UI.Box(sb, C.line, C.inset)
		local search = CreateFrame("EditBox", nil, sb)
		search:SetPoint("TOPLEFT", 6, 0)
		search:SetPoint("BOTTOMRIGHT", -6, 0)
		search:SetAutoFocus(false)
		search:SetFontObject("GameFontHighlightSmall")
		local hint = UI.Label(sb, L.MC_SEARCH, "GameFontDisableSmall", C.muted)
		hint:SetPoint("LEFT", 6, 0)
		local grid = CreateFrame("Frame", nil, card)
		grid:SetPoint("TOPLEFT", 14, -92)
		grid:SetSize(COLS * CELL, ROWS * CELL)
		grid:EnableMouseWheel(true)
		local cells, off, shown = {}, 0, {}
		local function Matches()
			local q = (search:GetText() or ""):lower()
			local out = {}
			for _, e in ipairs(MC.Spells()) do
				if q == "" or e.name:lower():find(q, 1, true) then out[#out + 1] = e end
			end
			return out
		end
		local function PaintGrid()
			shown = Matches()
			local maxOff = math.max(0, math.ceil(#shown / COLS) - ROWS)
			off = math.max(0, math.min(off, maxOff))
			for i = 1, COLS * ROWS do
				local c = cells[i]
				if not c then
					c = CreateFrame("Button", nil, grid)
					c:SetSize(CELL - 3, CELL - 3)
					c:SetPoint("TOPLEFT", ((i - 1) % COLS) * CELL, -math.floor((i - 1) / COLS) * CELL)
					UI.Box(c, C.line, { 0, 0, 0, 1 })
					c.icon = c:CreateTexture(nil, "ARTWORK")
					c.icon:SetPoint("TOPLEFT", 1, -1)
					c.icon:SetPoint("BOTTOMRIGHT", -1, 1)
					c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
					c:SetScript("OnClick", function(self)
						if state.mode == "seq" then
							-- sequência: entra no fim (a mesma pode entrar mais de uma vez)
							if #state.steps < MC.MAX_STEPS then state.steps[#state.steps + 1] = self.e end
							state.customBody, state.customName, state.customIcon = nil, nil, nil
							NS.Refresh()
							return
						end
						state.recipe, state.spell = "spell", self.e
						state.customBody, state.customName, state.customIcon = nil, nil, nil
						NS.Refresh()
					end)
					c:SetScript("OnEnter", function(self)
						if not self.e then return end
						GameTooltip:SetOwner(self, "ANCHOR_TOP")
						GameTooltip:SetText(self.e.name, 1, 1, 1)
						GameTooltip:Show()
					end)
					c:SetScript("OnLeave", function() GameTooltip:Hide() end)
					cells[i] = c
				end
				local e = shown[off * COLS + i]
				c.e = e
				c:SetShown(e ~= nil)
				if e then
					c.icon:SetTexture(e.icon or ICON)
					local sel
					if state.mode == "seq" then
						for _, x in ipairs(state.steps) do if x.name == e.name then sel = true break end end
					else
						sel = state.recipe == "spell" and state.spell and state.spell.name == e.name
					end
					UI.Paint(c.edge, sel and C.gold or C.line)
				end
			end
		end
		grid:SetScript("OnMouseWheel", function(_, d) off = off - d; PaintGrid() end)
		search:SetScript("OnTextChanged", function(self)
			hint:SetShown((self:GetText() or "") == "")
			off = 0
			PaintGrid()
		end)
		search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

		-- passos da sequência (só no modo Sequência): logo abaixo da grade
		local gridBottom = -92 - ROWS * CELL
		local stepsLbl = UI.Label(card, L.MC_SEQ_STEPS, "GameFontHighlightSmall", C.muted)
		stepsLbl:SetPoint("TOPLEFT", 14, gridBottom - 8)
		local stepsEmpty = UI.Label(card, L.MC_SEQ_EMPTY, "GameFontDisableSmall", C.muted)
		stepsEmpty:SetPoint("TOPLEFT", 14, gridBottom - 30)
		local stepBtns = {}
		for i = 1, MC.MAX_STEPS do
			local b = CreateFrame("Button", nil, card)
			b:SetSize(26, 26)
			b:SetPoint("TOPLEFT", 14 + (i - 1) * 32, gridBottom - 24)
			b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
			UI.Box(b, C.line, { 0, 0, 0, 1 })
			b.icon = b:CreateTexture(nil, "ARTWORK")
			b.icon:SetPoint("TOPLEFT", 1, -1)
			b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
			b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			b.num = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
			b.num:SetPoint("BOTTOMRIGHT", -1, 1)
			b.num:SetText(i)
			b:SetScript("OnClick", function(self, button)
				local st = state.steps
				if button == "RightButton" then
					table.remove(st, i)
				elseif i > 1 and st[i] then
					st[i - 1], st[i] = st[i], st[i - 1]
				end
				state.customBody = nil
				NS.Refresh()
			end)
			b:SetScript("OnEnter", function(self)
				local e = state.steps[i]
				if not e then return end
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(L.MC_SEQ_PRESS:format(i, e.name), 1, 1, 1)
				GameTooltip:AddLine(L.MC_SEQ_STEP_TT, 0.9, 0.9, 0.9, true)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			stepBtns[i] = b
		end
		local clearSteps = CreateFrame("Button", nil, card)
		clearSteps:SetSize(60, 16)
		clearSteps:SetPoint("TOPLEFT", 14 + MC.MAX_STEPS * 32, gridBottom - 29)
		clearSteps.t = UI.Label(clearSteps, L.MC_SEQ_CLEAR, "GameFontHighlightSmall", C.gold)
		clearSteps.t:SetPoint("LEFT", 0, 0)
		clearSteps:SetScript("OnClick", function()
			wipe(state.steps)
			state.seqName, state.customBody = nil, nil
			NS.Refresh()
		end)

		-- 2) em quem
		local y = gridBottom - 10
		local l2 = UI.Label(card, L.MC_STEP2, "GameFontHighlight", C.gold)
		l2:SetPoint("TOPLEFT", 14, y)
		local whoRow1 = UI.Chips(card, 14, y - 20, 132, { { "normal", L.MC_WHO_NORMAL }, { "mouseover", L.MC_WHO_MOUSE }, { "tot", L.MC_WHO_TOT } },
			function() return state.who end, function(v) state.who = v; state.customBody = nil; NS.Refresh() end)
		local whoRow2 = UI.Chips(card, 14, y - 50, 132, { { "self", L.MC_WHO_SELF }, { "cursor", L.MC_WHO_CURSOR }, { "focus", L.MC_WHO_FOCUS } },
			function() return state.who end, function(v) state.who = v; state.customBody = nil; NS.Refresh() end)
		for _, row in ipairs({ whoRow1, whoRow2 }) do
			for _, ch in ipairs(row) do
				ch:SetHeight(24)
				ch:SetScript("OnEnter", function(self)
					GameTooltip:SetOwner(self, "ANCHOR_TOP")
					GameTooltip:SetText(L.MC_STEP2, 1, 0.82, 0.2)
					GameTooltip:AddLine(L.MC_WHO_TT, 0.9, 0.9, 0.9, true)
					GameTooltip:Show()
				end)
				ch:SetScript("OnLeave", function() GameTooltip:Hide() end)
			end
		end

		-- 3) extras (uma habilidade) / 3) volta ao 1º passo + 4) extras (sequência)
		local l3 = UI.Label(card, L.MC_STEP3, "GameFontHighlight", C.gold)
		local function Chk(key, text)
			local ck = UI.Check(card, text, function() return state[key] end, function(v)
				state[key] = v and true or false
				state.customBody = nil
				NS.Refresh()
			end)
			ck:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
			return ck
		end
		local exOne = { Chk("stop", L.MC_EX_STOP), Chk("altSelf", L.MC_EX_ALT), Chk("trinkets", L.MC_EX_TRINK) }
		local lReset = UI.Label(card, L.MC_SEQ_RESET, "GameFontHighlight", C.gold)
		local idleLbl = UI.TipLabel(card, L.MC_SEQ_IDLE, L.MC_SEQ_IDLE_TT)
		local idleRow = UI.Chips(card, 0, 0, 52, { { 0, L.MC_SEQ_NEVER }, { 3, "3 s" }, { 5, "5 s" }, { 10, "10 s" }, { 30, "30 s" } },
			function() return tonumber(state.rsecs) or 0 end,
			function(v) state.rsecs = v; state.customBody = nil; NS.Refresh() end)
		local resetChk = { Chk("rtarget", L.MC_SEQ_R_TARGET), Chk("rcombat", L.MC_SEQ_R_COMBAT), Chk("rshift", L.MC_SEQ_R_SHIFT) }
		local lEx2 = UI.Label(card, L.MC_SEQ_EXTRAS, "GameFontHighlight", C.gold)
		local exSeq = { Chk("startattack", L.MC_EX_ATTACK), Chk("stop", L.MC_EX_STOP), Chk("trinkets", L.MC_EX_TRINK) }
		local seqOnly = { stepsLbl, lReset, idleLbl, lEx2, clearSteps }
		for _, t in ipairs({ idleRow, resetChk, exSeq }) do for _, w in ipairs(t) do seqOnly[#seqOnly + 1] = w end end
		local whoChips = {}
		for _, row in ipairs({ whoRow1, whoRow2 }) do for _, ch in ipairs(row) do whoChips[#whoChips + 1] = ch end end
		-- arruma tudo conforme o modo (a sequência tem os passos e a volta ao 1º)
		local function Arrange()
			local seq = state.mode == "seq"
			for _, w in ipairs(seqOnly) do w:SetShown(seq) end
			for _, w in ipairs(exOne) do w:SetShown(not seq) end
			l1:SetText(seq and L.MC_SEQ_STEP1 or L.MC_STEP1)
			local yy = seq and (gridBottom - 58) or (gridBottom - 10)
			l2:ClearAllPoints()
			l2:SetPoint("TOPLEFT", 14, yy)
			for k, ch in ipairs(whoChips) do
				ch:ClearAllPoints()
				ch:SetPoint("TOPLEFT", 14 + ((k - 1) % 3) * 140, yy - 20 - math.floor((k - 1) / 3) * 30)
			end
			yy = yy - 86
			local function Col(list, y0)
				for i, w in ipairs(list) do
					w:ClearAllPoints()
					w:SetPoint("TOPLEFT", 14, y0 - (i - 1) * 22)
					w:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
				end
				return y0 - #list * 22
			end
			local bottom
			if seq then
				lReset:ClearAllPoints()
				lReset:SetPoint("TOPLEFT", 14, yy)
				idleLbl:ClearAllPoints()
				idleLbl:SetPoint("TOPLEFT", 14, yy - 26)
				for k, ch in ipairs(idleRow) do
					ch:ClearAllPoints()
					ch:SetPoint("TOPLEFT", 96 + (k - 1) * 58, yy - 20)
				end
				local y2 = Col(resetChk, yy - 50)
				lEx2:ClearAllPoints()
				lEx2:SetPoint("TOPLEFT", 14, y2 - 8)
				bottom = Col(exSeq, y2 - 26)
				l3:Hide()
			else
				l3:Show()
				l3:ClearAllPoints()
				l3:SetPoint("TOPLEFT", 14, yy)
				bottom = Col(exOne, yy - 18)
			end
			card:SetHeight(math.max(260, -bottom + 14))
		end
		MC.Arrange = Arrange

		-- exemplo: a macro como vai ficar (ícone, nome, texto) e os botões
		local p = UI.Preview(card)
		local icon = p:CreateTexture(nil, "ARTWORK")
		icon:SetSize(36, 36)
		icon:SetPoint("TOPLEFT", 10, -24)
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		local nm = UI.Label(p, "", "GameFontNormal", C.gold)
		nm:SetPoint("LEFT", icon, "RIGHT", 8, 0)
		nm:SetPoint("RIGHT", p, "RIGHT", -8, 0)
		nm:SetWordWrap(false)
		-- sequência: o que cada aperto faz
		local explain = UI.Label(p, "", "GameFontHighlightSmall", C.text)
		explain:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -8)
		explain:SetPoint("RIGHT", p, "RIGHT", -8, 0)
		explain:SetJustifyH("LEFT")
		explain:SetSpacing(2)
		-- caixa editável do comando (atualiza ao vivo ao montar e permite ajustar na mão)
		local txtWrap = CreateFrame("Frame", nil, p)
		local function PlaceTxt(seq)
			txtWrap:ClearAllPoints()
			if seq then
				txtWrap:SetPoint("TOPLEFT", explain, "BOTTOMLEFT", 0, -8)
			else
				txtWrap:SetPoint("TOPLEFT", icon, "BOTTOMLEFT", 0, -8)
			end
			txtWrap:SetPoint("RIGHT", p, "RIGHT", -8, 0)
			txtWrap:SetPoint("BOTTOM", p, "BOTTOM", 0, 96)
		end
		PlaceTxt(false)
		UI.Box(txtWrap, C.line, { 0.04, 0.04, 0.04, 0.9 })
		local txtScroll = CreateFrame("ScrollFrame", nil, txtWrap)
		txtScroll:SetPoint("TOPLEFT", 6, -6)
		txtScroll:SetPoint("BOTTOMRIGHT", -6, 6)
		local txt = CreateFrame("EditBox", nil, txtScroll)
		txt:SetMultiLine(true)
		txt:SetAutoFocus(false)
		txt:SetMaxLetters(MAX_BODY)
		txt:SetFontObject("GameFontHighlightSmall")
		txt:SetTextColor(C.text[1], C.text[2], C.text[3])
		txt:SetWidth(NS.PREV_W - 32)
		txtScroll:SetScrollChild(txt)
		txtWrap:EnableMouse(true)
		txtWrap:SetScript("OnMouseDown", function() if txt:IsEnabled() then txt:SetFocus() end end)
		local txtPlaceholder = UI.Label(txtWrap, L.MC_PICK_HINT, "GameFontHighlightSmall", C.muted)
		txtPlaceholder:SetPoint("TOPLEFT", 6, -6)
		txtPlaceholder:SetPoint("RIGHT", txtWrap, "RIGHT", -6, 0)
		local editHint = UI.Label(p, L.MC_EDIT_HINT, "GameFontDisableSmall", C.muted)
		editHint:SetPoint("TOPLEFT", txtWrap, "BOTTOMLEFT", 0, -3)
		editHint:SetPoint("RIGHT", p, "RIGHT", -56, 0)
		editHint:SetWordWrap(false)
		local resetTxt = CreateFrame("Button", nil, p)
		resetTxt:SetSize(52, 14)
		resetTxt:SetPoint("TOPRIGHT", txtWrap, "BOTTOMRIGHT", 0, -2)
		resetTxt.t = UI.Label(resetTxt, L.MC_RESET_TXT, "GameFontHighlightSmall", C.gold)
		resetTxt.t:SetPoint("RIGHT", 0, 0)
		resetTxt:SetScript("OnClick", function()
			state.customBody = nil
			txt:ClearFocus()
			NS.Refresh()
		end)
		resetTxt:Hide()
		local syncTxt = false
		txt:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		local count = UI.Label(p, "", "GameFontDisableSmall", C.muted)
		count:SetPoint("BOTTOMRIGHT", -8, 66)
		local status = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
		status:SetPoint("BOTTOMLEFT", 8, 66)
		status:SetPoint("RIGHT", count, "LEFT", -6, 0)
		status:SetWordWrap(false)
		local create = UI.Button(p, NS.PREV_W - 16, 24, L.MC_CREATE, "primary")
		create:SetPoint("BOTTOM", 0, 36)
		local drag = UI.Button(p, NS.PREV_W - 16, 22, L.MC_DRAG)
		drag:SetPoint("BOTTOM", 0, 8)
		txt:SetScript("OnTextChanged", function(self, user)
			if syncTxt or not user then return end
			local t = self:GetText() or ""
			local auto = MC.AutoBody()
			state.customBody = (t ~= (auto or "")) and t or nil
			local n = #t
			count:SetText(n > 0 and (n .. "/" .. MAX_BODY) or "")
			if n > MAX_BODY then count:SetTextColor(1, 0.4, 0.35) else count:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end
			resetTxt:SetShown(state.customBody ~= nil and auto ~= nil)
			local ok = n > 0 and MC.Name() ~= nil and not InCombat()
			create:SetEnabled(ok)
			create:SetAlpha(ok and 1 or 0.45)
		end)
		create:SetScript("OnClick", function()
			local i, why = MC.Create()
			if i then
				status:SetText(why == "updated" and L.MC_UPDATED or L.MC_CREATED)
				status:SetTextColor(0.35, 0.95, 0.35)
			else
				status:SetText(L[REASON[why] or "MC_ERR_FAIL"])
				status:SetTextColor(1, 0.45, 0.35)
			end
			NS.Refresh()
		end)
		drag:RegisterForDrag("LeftButton")
		drag:SetScript("OnClick", function() MC.Pickup(MC.Name()) end)
		drag:SetScript("OnDragStart", function() MC.Pickup(MC.Name()) end)
		drag:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(L.MC_DRAG, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.MC_DRAG_TT, 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		drag:SetScript("OnLeave", function() GameTooltip:Hide() end)

		-- 2º cartão: prontas + as que a Engenhoca criou
		local c2 = NS.CardAt(body, L.MC_SEC_MINE, -384, 150)
		-- segue a altura do 1º cartão (a sequência é mais alta)
		c2:ClearAllPoints()
		c2:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -10)
		c2:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		local mount = UI.Button(c2, 170, 24, L.MC_MOUNT)
		mount:SetPoint("TOPLEFT", 14, -36)
		-- prontas da sua classe (sequências)
		local preBtns = {}
		local function PaintPresets()
			local list = MC.Presets()
			for i = 1, math.max(#list, #preBtns) do
				local b = preBtns[i]
				if not b and list[i] then
					b = UI.Button(c2, 190, 24, "")
					b:SetPoint("TOPLEFT", 14 + i * 198, -36)
					b:SetScript("OnClick", function(self)
						if self.p then
							MC.LoadPreset(self.p)
							NS.Refresh()
						end
					end)
					b:SetScript("OnEnter", function(self)
						if not self.p then return end
						GameTooltip:SetOwner(self, "ANCHOR_TOP")
						GameTooltip:SetText(L[self.p.pr.label], 1, 0.82, 0.2)
						GameTooltip:AddLine(L.MC_PRE_TT, 0.9, 0.9, 0.9, true)
						for k, e in ipairs(self.p.steps) do GameTooltip:AddLine(L.MC_SEQ_PRESS:format(k, e.name), 1, 1, 1) end
						GameTooltip:Show()
					end)
					b:SetScript("OnLeave", function() GameTooltip:Hide() end)
					preBtns[i] = b
				end
				if b then
					b.p = list[i]
					b:SetShown(list[i] ~= nil and i <= 2)
					if list[i] then b.text:SetText(L[list[i].pr.label]) end
				end
			end
		end
		mount:SetScript("OnClick", function()
			state.recipe = "mount"
			state.mode = "one"
			state.customBody, state.customName, state.customIcon = nil, nil, nil
			NS.Refresh()
		end)
		mount:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(L.MC_MOUNT, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.MC_MOUNT_TT, 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		mount:SetScript("OnLeave", function() GameTooltip:Hide() end)
		local mineLabel = UI.Label(c2, L.MC_MINE, "GameFontHighlightSmall", C.muted)
		mineLabel:SetPoint("TOPLEFT", 14, -72)
		local mine = {}
		local empty = UI.Label(c2, L.MC_MINE_NONE, "GameFontHighlightSmall", C.muted)
		empty:SetPoint("TOPLEFT", 14, -92)
		local function PaintMine()
			local list = MC.Made()
			empty:SetShown(#list == 0)
			for i = 1, math.max(#list, #mine) do
				local b = mine[i]
				if not b and list[i] then
					b = CreateFrame("Button", nil, c2)
					b:SetSize(32, 32)
					b:SetPoint("TOPLEFT", 14 + (i - 1) * 38, -90)
					b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
					b:RegisterForDrag("LeftButton")
					UI.Box(b, C.line, { 0, 0, 0, 1 })
					b.icon = b:CreateTexture(nil, "ARTWORK")
					b.icon:SetPoint("TOPLEFT", 1, -1)
					b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
					b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
					b:SetScript("OnDragStart", function(self) MC.Pickup(self.m.name) end)
					b:SetScript("OnClick", function(self, button)
						if button == "RightButton" then
							-- botão direito duas vezes: apaga (a primeira só avisa)
							if self.armed then
								MC.Delete(self.m.name)
								self.armed = nil
								NS.Refresh()
							else
								self.armed = true
								UI.Paint(self.edge, { 1, 0.3, 0.25 })
								if C_Timer and C_Timer.After then C_Timer.After(3, function() self.armed = nil; NS.Refresh() end) end
							end
						elseif IsShiftKeyDown and IsShiftKeyDown() and GetMacroInfo then
							local okM, mname, micon, mbody = pcall(GetMacroInfo, self.m.index)
							if okM and mname then
								state.customName = mname
								state.customIcon = micon
								state.customBody = type(mbody) == "string" and mbody or ""
								status:SetText("")
								NS.Refresh()
							end
						else
							MC.Pickup(self.m.name)
						end
					end)
					b:SetScript("OnEnter", function(self)
						GameTooltip:SetOwner(self, "ANCHOR_TOP")
						GameTooltip:SetText(self.m.name, 1, 1, 1)
						GameTooltip:AddLine(self.armed and L.MC_DEL_ARMED or L.MC_LOAD_TT, 0.9, 0.9, 0.9, true)
						GameTooltip:Show()
					end)
					b:SetScript("OnLeave", function() GameTooltip:Hide() end)
					mine[i] = b
				end
				if b then
					local m = list[i]
					b.m = m
					b:SetShown(m ~= nil and i <= 12)
					if m then
						b.icon:SetTexture(m.icon or ICON)
						if not b.armed then UI.Paint(b.edge, C.line) end
					end
				end
			end
		end

		UI.track[#UI.track + 1] = {
			Update = function()
				Arrange()
				PaintGrid()
				PaintMine()
				PaintPresets()
				local seq = state.mode == "seq"
				for i, b in ipairs(stepBtns) do
					local e = state.steps[i]
					b:SetShown(seq and e ~= nil)
					if e then b.icon:SetTexture(e.icon or ICON) end
				end
				stepsEmpty:SetShown(seq and #state.steps == 0)
				local ex = seq and MC.SeqExplain() or nil
				explain:SetText(ex or "")
				explain:SetShown(ex ~= nil)
				PlaceTxt(ex ~= nil)
				local bodyText = MC.Body()
				local name = MC.Name()
				if state.customIcon then
					icon:SetTexture(state.customIcon)
				elseif seq then
					icon:SetTexture(state.steps[1] and state.steps[1].icon or ICON)
				elseif state.recipe == "mount" then
					icon:SetTexture("Interface\\Icons\\Ability_Mount_RidingHorse")
				else
					icon:SetTexture(state.spell and state.spell.icon or ICON)
				end
				nm:SetText(name or L.MC_PICK)
				syncTxt = true
				txt:SetText(bodyText or "")
				syncTxt = false
				txt:SetEnabled(bodyText ~= nil)
				txtPlaceholder:SetShown(bodyText == nil)
				editHint:SetShown(bodyText ~= nil)
				resetTxt:SetShown(state.customBody ~= nil and MC.AutoBody() ~= nil)
				local n = bodyText and #bodyText or 0
				count:SetText(bodyText and (n .. "/" .. MAX_BODY) or "")
				if n > MAX_BODY then count:SetTextColor(1, 0.4, 0.35) else count:SetTextColor(C.muted[1], C.muted[2], C.muted[3]) end
				local ok = bodyText ~= nil and name ~= nil and n <= MAX_BODY and not InCombat()
				create:SetEnabled(ok)
				create:SetAlpha(ok and 1 or 0.45)
				create.text:SetText(name and IndexOf(name) and L.MC_UPDATE or L.MC_CREATE)
				local has = name and IndexOf(name)
				drag:SetEnabled(has and true or false)
				drag:SetAlpha(has and 1 or 0.45)
			end,
		}
	end,
})
