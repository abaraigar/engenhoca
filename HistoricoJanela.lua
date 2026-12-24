-- Engenhoca - Janela do Histórico: as masmorras gravadas (grupo, lutas,
-- saques, equipamento e talentos de cada um) e os Recordes (pódio de DPS e
-- HPS, seus e do grupo, com a foto do momento). Os dados vêm do
-- Historico.lua; aqui é só o desenho.
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local HW = {}
NS.HistWin = HW

local LIST_W = 200
local PAD = 16

local function HI() return NS.Historico end
local function D() return NS.db.hist end

------------------------------------------------------------------------
-- Pedacinhos
------------------------------------------------------------------------
local function Compact(n)
	if NS.Medidor and NS.Medidor.Compact then return NS.Medidor.Compact(n) end
	return tostring(math.floor((n or 0) + 0.5))
end
local function Dec(v)
	local s = string.format("%.1f", v or 0)
	if L.DECIMAL == "," then s = s:gsub("%.", ",") end
	return s
end
local function Dur(sec)
	sec = math.floor((sec or 0) + 0.5)
	local f = math.floor
	if sec >= 3600 then return string.format("%d:%02d:%02d", f(sec / 3600), f((sec % 3600) / 60), sec % 60) end
	return string.format("%d:%02d", f(sec / 60), sec % 60)
end
local function When(t)
	if not t or not date then return "" end
	local ok, s = pcall(date, "%d/%m %H:%M", t)
	return ok and s or ""
end
local function ClassHex(class)
	local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if not cc then return "|cffd8d0c0" end
	return string.format("|cff%02x%02x%02x", math.floor(cc.r * 255 + 0.5), math.floor(cc.g * 255 + 0.5), math.floor(cc.b * 255 + 0.5))
end
local function Named(name, class) return ClassHex(class) .. tostring(name or "?") .. "|r" end

local function Tip(owner, title, ...)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(title, 1, 0.82, 0.2)
	for _, l in ipairs({ ... }) do GameTooltip:AddLine(l, 0.9, 0.9, 0.9, true) end
	GameTooltip:Show()
end
local function Hide() GameTooltip:Hide() end

local function ItemID(s) return tonumber(type(s) == "string" and s:match("item:(%d+)") or nil) end
local function ItemIcon(s)
	local id = ItemID(s)
	if not id then return 134400 end
	local fn = (C_Item and C_Item.GetItemIconByID) or rawget(_G, "GetItemIcon")
	local ok, ic = pcall(fn or function() end, id)
	return ok and ic or 134400
end
local function ItemQuality(s)
	local id = ItemID(s)
	if not (id and C_Item and C_Item.GetItemQualityByID) then return nil end
	local ok, q = pcall(C_Item.GetItemQualityByID, id)
	return ok and type(q) == "number" and q or nil
end

-- botão de "voltar" no alto de uma visão de detalhe
local function BackButton(parent, onClick)
	local b = UI.Button(parent, 90, 22, "« " .. L.HW_BACK)
	b.text:SetFontObject("GameFontHighlightSmall")
	b:SetPoint("TOPLEFT", 0, 0)
	b:SetScript("OnClick", onClick)
	return b
end

-- linha de texto reaproveitável dentro de um quadro (pool simples)
local function Pool(parent, make)
	local p = { list = {}, n = 0 }
	function p.Reset() for _, o in ipairs(p.list) do o:Hide() end p.n = 0 end
	function p.Get()
		p.n = p.n + 1
		local o = p.list[p.n]
		if not o then o = make(parent); p.list[p.n] = o end
		o:Show()
		return o
	end
	return p
end

------------------------------------------------------------------------
-- Equipamento (grade de ícones com a dica do item), talentos e buffs
------------------------------------------------------------------------
local GEAR_ORDER = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }
local function GearGrid(parent)
	local g = CreateFrame("Frame", nil, parent)
	g:SetSize(9 * 34, 2 * 34)
	g.icons = {}
	for i, slot in ipairs(GEAR_ORDER) do
		local b = CreateFrame("Button", nil, g)
		b:SetSize(30, 30)
		b:SetPoint("TOPLEFT", ((i - 1) % 9) * 34, -math.floor((i - 1) / 9) * 34)
		UI.Box(b, C.line, C.inset)
		b.tex = b:CreateTexture(nil, "ARTWORK")
		b.tex:SetPoint("TOPLEFT", 2, -2)
		b.tex:SetPoint("BOTTOMRIGHT", -2, 2)
		b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b:SetScript("OnEnter", function(self)
			if not self.item then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			pcall(GameTooltip.SetHyperlink, GameTooltip, self.item)
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", Hide)
		b.slot = slot
		g.icons[i] = b
	end
	function g.Set(gear)
		local any = false
		for _, b in ipairs(g.icons) do
			local s = gear and (gear[b.slot] or gear[tostring(b.slot)])
			b.item = s
			if s then
				any = true
				b.tex:SetTexture(ItemIcon(s))
				b.tex:SetDesaturated(false)
				local q = ItemQuality(s)
				local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
				if c then b.edge:SetVertexColor(c.r, c.g, c.b, 1) else UI.Paint(b.edge, C.line) end
			else
				b.tex:SetTexture(nil)
				UI.Paint(b.edge, C.line)
			end
		end
		return any
	end
	return g
end

local function TreesText(trees)
	if type(trees) ~= "table" or #trees == 0 then return nil end
	local parts = {}
	for _, t in ipairs(trees) do parts[#parts + 1] = string.format("%s |cffffffff%d|r", t.n or "?", t.p or 0) end
	return table.concat(parts, "  ·  ")
end

local STAT_SHOW = { "HP", "MANA", "STR", "AGI", "STA", "INT", "SPI", "AP", "SP", "HEAL", "CRIT", "SCRIT", "ARMOR" }
local function StatsText(st)
	if type(st) ~= "table" then return nil end
	local parts = {}
	for _, k in ipairs(STAT_SHOW) do
		local v = st[k]
		if v and v > 0 then
			local name = (k == "SCRIT" and L.HW_SCRIT) or (k == "CRIT" and L.HW_CRIT) or L["UP_ST_" .. k] or k
			local val = (k == "CRIT" or k == "SCRIT") and (Dec(v) .. "%") or Compact(v)
			parts[#parts + 1] = name .. " |cffffffff" .. val .. "|r"
		end
	end
	return #parts > 0 and table.concat(parts, "   ") or nil
end

local function BuffRow(parent)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(12 * 26, 24)
	f.icons = {}
	for i = 1, 24 do
		local b = CreateFrame("Button", nil, f)
		b:SetSize(22, 22)
		b:SetPoint("TOPLEFT", ((i - 1) % 12) * 26, -math.floor((i - 1) / 12) * 26)
		b.tex = b:CreateTexture(nil, "ARTWORK")
		b.tex:SetAllPoints()
		b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		b:SetScript("OnEnter", function(self)
			if not self.buff then return end
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if not (self.buff.id and pcall(GameTooltip.SetSpellByID, GameTooltip, self.buff.id)) then
				GameTooltip:SetText(self.buff.n or "?", 1, 1, 1)
			end
			GameTooltip:Show()
		end)
		b:SetScript("OnLeave", Hide)
		f.icons[i] = b
	end
	function f.Set(buffs)
		local n = 0
		for i, b in ipairs(f.icons) do
			local bf = buffs and buffs[i]
			b.buff = bf
			b:SetShown(bf ~= nil)
			if bf then n = i; b.tex:SetTexture(bf.i or 134400) end
		end
		f:SetHeight(n > 12 and 50 or 24)
		return n
	end
	return f
end

------------------------------------------------------------------------
-- "Armory": os itens em volta do boneco (com o nível de cada um), as
-- armas embaixo e, ao lado, os talentos escolhidos (ícones por árvore).
-- O boneco: o seu (vestido com os itens do momento), o da pessoa se ela
-- estiver perto (grupo, alvo...), senão os itens dela no seu boneco.
------------------------------------------------------------------------
local LEFT_SLOTS = { 1, 2, 3, 15, 5, 4, 19, 9 }
local RIGHT_SLOTS = { 10, 6, 7, 8, 11, 12, 13, 14 }
local WEAPON_SLOTS = { 16, 17, 18 }
local SLOT_STEP = 36
local MODEL_W = 178
HW.ARMORY_W = SLOT_STEP * 2 + MODEL_W + 8

local function ItemLevel(s)
	local fn = (C_Item and C_Item.GetDetailedItemLevelInfo) or rawget(_G, "GetDetailedItemLevelInfo")
	if not (fn and s) then return nil end
	local ok, lv = pcall(fn, s)
	return ok and type(lv) == "number" and lv > 0 and lv or nil
end

local function ArmorySlot(parent, slot)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(32, 32)
	UI.Box(b, C.line, C.inset)
	b.tex = b:CreateTexture(nil, "ARTWORK")
	b.tex:SetPoint("TOPLEFT", 2, -2)
	b.tex:SetPoint("BOTTOMRIGHT", -2, 2)
	b.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.lvl = b:CreateFontString(nil, "OVERLAY")
	b.lvl:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 10, "OUTLINE")
	b.lvl:SetPoint("BOTTOMRIGHT", -1, 2)
	b.slot = slot
	b:SetScript("OnEnter", function(self)
		if not self.item then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetHyperlink, GameTooltip, self.item)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", Hide)
	return b
end

-- alguém perto com esse nome? (para desenhar o boneco dele)
local function UnitNamed(who)
	if not who then return nil end
	local tokens = { "target", "focus", "mouseover", "party1", "party2", "party3", "party4" }
	for i = 1, 40 do tokens[#tokens + 1] = "raid" .. i end
	for _, t in ipairs(tokens) do
		local okE, ex = pcall(UnitExists, t)
		if okE and ex == true then
			local full = NS.FullName and NS.FullName(t)
			local okN, name = pcall(UnitName, t)
			if full == who or (okN and type(name) == "string" and not (issecretvalue and issecretvalue(name)) and name == who) then return t end
		end
	end
	return nil
end
HW.UnitNamed = UnitNamed

function HW.Armory(parent)
	local a = CreateFrame("Frame", nil, parent)
	a:SetSize(HW.ARMORY_W, 9 * SLOT_STEP + 4)
	a.slots = {}
	for i, slot in ipairs(LEFT_SLOTS) do
		local b = ArmorySlot(a, slot)
		b:SetPoint("TOPLEFT", 0, -(i - 1) * SLOT_STEP)
		a.slots[#a.slots + 1] = b
	end
	for i, slot in ipairs(RIGHT_SLOTS) do
		local b = ArmorySlot(a, slot)
		b:SetPoint("TOPLEFT", SLOT_STEP + MODEL_W + 8, -(i - 1) * SLOT_STEP)
		a.slots[#a.slots + 1] = b
	end
	local wx = SLOT_STEP + math.floor((MODEL_W + 8 - 3 * SLOT_STEP) / 2) + 2
	for i, slot in ipairs(WEAPON_SLOTS) do
		local b = ArmorySlot(a, slot)
		b:SetPoint("TOPLEFT", wx + (i - 1) * SLOT_STEP, -8 * SLOT_STEP - 2)
		a.slots[#a.slots + 1] = b
	end
	-- o boneco no meio (arrastar gira; rodinha aproxima)
	local box = CreateFrame("Frame", nil, a)
	box:SetPoint("TOPLEFT", SLOT_STEP + 2, 0)
	box:SetSize(MODEL_W + 2, 8 * SLOT_STEP - 4)
	UI.Box(box, C.line, { 0.025, 0.022, 0.02, 0.95 })
	local glow = box:CreateTexture(nil, "BORDER")
	glow:SetPoint("BOTTOMLEFT", 1, 1)
	glow:SetPoint("BOTTOMRIGHT", -1, 1)
	glow:SetHeight(90)
	UI.Gradient(glow, "VERTICAL", { C.gold[1], C.gold[2], C.gold[3], 0.12 }, { C.gold[1], C.gold[2], C.gold[3], 0 })
	a.box = box
	local okM, m = pcall(CreateFrame, "DressUpModel", nil, box)
	if okM and m then
		m:SetPoint("TOPLEFT", 1, -1)
		m:SetPoint("BOTTOMRIGHT", -1, 1)
		m:EnableMouse(true)
		m:EnableMouseWheel(true)
		m.facing, m.zoom = 0, 0
		m:SetScript("OnMouseDown", function(self)
			local okC, x = pcall(GetCursorPosition)
			self.dragX = okC and x or nil
			self:SetScript("OnUpdate", function(me)
				local ok2, nx = pcall(GetCursorPosition)
				if not (ok2 and nx and me.dragX) then return end
				me.facing = (me.facing or 0) + (nx - me.dragX) / 60
				me.dragX = nx
				pcall(me.SetFacing, me, me.facing)
			end)
		end)
		m:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
		m:SetScript("OnMouseWheel", function(self, delta)
			self.zoom = math.max(0, math.min(0.9, (self.zoom or 0) + delta * 0.1))
			pcall(self.SetPortraitZoom, self, self.zoom)
		end)
		a.model = m
	end
	a.note = UI.Label(box, "", "GameFontHighlightSmall", C.muted)
	a.note:SetPoint("BOTTOMLEFT", 4, 4)
	a.note:SetPoint("RIGHT", box, "RIGHT", -4, 0)
	a.note:SetJustifyH("CENTER")
	a.empty = UI.Label(box, L.HW_NO_GEAR, "GameFontHighlightSmall", C.muted)
	a.empty:SetPoint("LEFT", 10, 10)
	a.empty:SetPoint("RIGHT", box, "RIGHT", -10, 0)
	a.empty:SetJustifyH("CENTER")
	a.empty:SetSpacing(2)
	a.ilvl = UI.Label(box, "", "GameFontNormal", C.gold)
	a.ilvl:SetPoint("TOP", 0, -6)
	-- pessoa longe: o brasão da classe no lugar do boneco (o jogo só desenha
	-- quem está perto; vestir o SEU boneco fazia todo mundo virar anão)
	a.crest = box:CreateTexture(nil, "ARTWORK")
	a.crest:SetSize(84, 84)
	a.crest:SetPoint("CENTER", 0, 26)
	a.crest:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
	a.crest:Hide()
	a.race = UI.Label(box, "", "GameFontHighlight", C.text)
	a.race:SetPoint("TOP", a.crest, "BOTTOM", 0, -8)
	a.race:SetPoint("LEFT", box, "LEFT", 6, 0)
	a.race:SetPoint("RIGHT", box, "RIGHT", -6, 0)
	a.race:SetJustifyH("CENTER")

	-- d = { gear, ilvl, who, isMe }
	function a.Set(d)
		local gear = d.gear
		local any = false
		for _, b in ipairs(a.slots) do
			local s = gear and (gear[b.slot] or gear[tostring(b.slot)])
			b.item = s
			if s then
				any = true
				b.tex:SetTexture(ItemIcon(s))
				local q = ItemQuality(s)
				local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
				if c then b.edge:SetVertexColor(c.r, c.g, c.b, 1) else UI.Paint(b.edge, C.line) end
				local lv = (b.slot ~= 4 and b.slot ~= 19) and ItemLevel(s) or nil
				b.lvl:SetText(lv and tostring(lv) or "")
				if c then b.lvl:SetTextColor(c.r, c.g, c.b) else b.lvl:SetTextColor(1, 1, 1) end
			else
				b.tex:SetTexture(nil)
				b.lvl:SetText("")
				UI.Paint(b.edge, C.line)
			end
		end
		a.ilvl:SetText(d.ilvl and ("iLvl " .. d.ilvl) or "")
		a.empty:SetShown(not any)
		-- o boneco
		local m = a.model
		local token = d.isMe and "player" or UnitNamed(d.who)
		local note = ""
		local drawn = false
		if m and token then
			-- o boneco da própria pessoa (você, ou ela perto), vestido com os itens daquele dia
			m:Show()
			drawn = pcall(m.SetUnit, m, token)
			if drawn and any then
				pcall(m.Undress, m)
				for _, b in ipairs(a.slots) do
					if b.item then pcall(m.TryOn, m, b.item) end
				end
			end
			if drawn then pcall(m.SetFacing, m, m.facing or 0) else m:Hide() end
		elseif m then
			m:Hide()
		end
		local tc = not drawn and d.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[d.class]
		a.crest:SetShown(tc and true or false)
		if tc then a.crest:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
		local cname = d.class and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[d.class]
		a.race:SetText(tc and ((d.race and (d.race .. " · ") or "") .. (cname or "")) or "")
		if not drawn then note = L.HW_MODEL_FAR end
		a.note:SetText(note)
		a.empty:SetText(token and L.HW_NO_GEAR_NEAR or L.HW_NO_GEAR)
		-- sem itens e sem brasão: só o aviso no meio; com brasão, o aviso vai embaixo
		a.empty:ClearAllPoints()
		a.empty:SetPoint("LEFT", 10, tc and -70 or 10)
		a.empty:SetPoint("RIGHT", a.box, "RIGHT", -10, 0)
		return any
	end
	return a
end

-- os talentos: uma coluna por árvore, com os ícones escolhidos (pontos no canto)
local function SpellIcon(id)
	if C_Spell and C_Spell.GetSpellTexture then
		local ok, t = pcall(C_Spell.GetSpellTexture, id)
		if ok and t then return t end
	end
	local fn = rawget(_G, "GetSpellTexture")
	local ok, t = pcall(fn or function() end, id)
	return ok and t or 134400
end

-- dica de um talento: a magia e quantos pontos
local function TalentTip(self)
	local nd = self.node
	if not nd then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	if not (nd.s and pcall(GameTooltip.SetSpellByID, GameTooltip, nd.s)) then GameTooltip:SetText("?") end
	local on = (nd.r or 0) > 0
	GameTooltip:AddLine(string.format(L.HW_TAL_RANK, nd.r or 0, nd.m or 1), on and 0.4 or 0.6, on and 1 or 0.6, on and 0.4 or 0.6)
	GameTooltip:Show()
end

-- Talentos em grade, como a janela de talentos do jogo (e como no TioUI):
-- uma coluna por árvore, todos os talentos no lugar deles; os escolhidos
-- acesos (borda dourada = completo, verde = pontos parciais), os outros apagados
local function TalentGrid(parent)
	local t = CreateFrame("Frame", nil, parent)
	if t.SetClipsChildren then t:SetClipsChildren(true) end
	t.cols = {}
	local GAP = 4
	function t.Set(trees, width, maxH)
		local n = #trees
		-- grade igual em todas as árvores
		local rows, ncols, top = 1, 1, 0
		local grids = {}
		for i, tr in ipairs(trees) do
			grids[i] = HI().GridNodes(tr) or {}
			top = math.max(top, tonumber(tr.p) or 0)
			for _, nd in ipairs(grids[i]) do
				rows = math.max(rows, nd.row)
				ncols = math.max(ncols, nd.col)
			end
		end
		local colW = math.floor((width - (n - 1) * 12) / math.max(n, 1))
		local cell = math.floor(math.min((colW - (ncols - 1) * GAP) / ncols, ((maxH or 230) - 30 - (rows - 1) * GAP) / rows))
		cell = math.max(14, math.min(30, cell))
		local colH = 30 + rows * (cell + GAP)
		if maxH and colH > maxH then colH = maxH end
		local gridW = ncols * cell + (ncols - 1) * GAP
		for i = 1, math.max(n, #t.cols) do
			local col, tr = t.cols[i], trees[i]
			if tr and not col then
				col = CreateFrame("Frame", nil, t)
				col.hover = CreateFrame("Frame", nil, col)
				col.hover:SetPoint("TOPLEFT")
				col.hover:SetPoint("TOPRIGHT")
				col.hover:SetHeight(22)
				col.hover:EnableMouse(true)
				col.ico = col.hover:CreateTexture(nil, "ARTWORK")
				col.ico:SetSize(18, 18)
				col.ico:SetPoint("LEFT", 0, 0)
				col.ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
				col.num = UI.Label(col.hover, "", "GameFontNormal", C.gold)
				col.num:SetPoint("RIGHT", 0, 0)
				col.num:SetJustifyH("RIGHT")
				col.head = UI.Label(col.hover, "", "GameFontNormalSmall", C.gold)
				col.head:SetPoint("LEFT", col.ico, "RIGHT", 5, 0)
				col.head:SetPoint("RIGHT", col.num, "LEFT", -4, 0)
				col.head:SetJustifyH("LEFT")
				col.head:SetWordWrap(false)
				col.line = col.hover:CreateTexture(nil, "BORDER")
				col.line:SetPoint("BOTTOMLEFT")
				col.line:SetPoint("BOTTOMRIGHT")
				col.line:SetHeight(1)
				UI.Gradient(col.line, "HORIZONTAL", { C.gold[1], C.gold[2], C.gold[3], 0.7 }, { C.gold[1], C.gold[2], C.gold[3], 0.05 })
				-- título: a lista do que foi escolhido nessa árvore
				col.hover:SetScript("OnEnter", function(self)
					local tree = col.tree
					if not tree then return end
					GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
					GameTooltip:SetText((tree.n or "?") .. "  " .. (tree.p or 0), 1, 0.82, 0.2)
					for _, nd in ipairs(col.nodes or {}) do
						if (nd.r or 0) > 0 then
							local icon = nd.s and SpellIcon(nd.s)
							local name = nd.s and C_Spell and C_Spell.GetSpellName and select(2, pcall(C_Spell.GetSpellName, nd.s))
							GameTooltip:AddDoubleLine((icon and ("|T" .. icon .. ":14:14:0:0|t ") or "") .. (type(name) == "string" and name or "?"),
								nd.r .. "/" .. (nd.m or nd.r), 1, 1, 1, 0.8, 0.8, 0.8)
						end
					end
					GameTooltip:Show()
				end)
				col.hover:SetScript("OnLeave", Hide)
				col.bg = col:CreateTexture(nil, "BACKGROUND")
				col.bg:SetColorTexture(0, 0, 0, 0.25)
				col.cells = {}
				t.cols[i] = col
			end
			if col then
				col:SetShown(tr ~= nil)
				if tr then
					local list = grids[i]
					local main = top > 0 and (tonumber(tr.p) or 0) == top
					col.tree, col.nodes = tr, list
					col:ClearAllPoints()
					col:SetPoint("TOPLEFT", t, "TOPLEFT", (i - 1) * (colW + 12), 0)
					col:SetSize(colW, colH)
					col.head:SetText(tr.n or "?")
					col.num:SetText(tostring(tr.p or 0))
					local hc = main and C.gold or C.muted
					col.head:SetTextColor(main and 1 or hc[1], main and 0.82 or hc[2], main and 0.2 or hc[3])
					col.num:SetTextColor(main and 1 or hc[1], main and 0.82 or hc[2], main and 0.2 or hc[3])
					local first = list[1]
					col.ico:SetTexture(first and first.s and SpellIcon(first.s) or 134400)
					col.ico:SetDesaturated(not main)
					local x0 = math.floor((colW - gridW) / 2)
					col.bg:ClearAllPoints()
					col.bg:SetPoint("TOPLEFT", col, "TOPLEFT", 0, -26)
					col.bg:SetPoint("BOTTOMRIGHT", col, "BOTTOMRIGHT", 0, 0)
					for j = 1, math.max(#list, #col.cells) do
						local c, nd = col.cells[j], list[j]
						if nd and not c then
							c = CreateFrame("Button", nil, col)
							UI.Box(c, C.line, { 0, 0, 0, 0.8 })
							c.tex = c:CreateTexture(nil, "ARTWORK")
							c.tex:SetPoint("TOPLEFT", 1, -1)
							c.tex:SetPoint("BOTTOMRIGHT", -1, 1)
							c.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
							c.rank = c:CreateFontString(nil, "OVERLAY")
							c.rank:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
							c.rank:SetPoint("BOTTOMRIGHT", 0, 1)
							c:SetScript("OnEnter", TalentTip)
							c:SetScript("OnLeave", Hide)
							col.cells[j] = c
						end
						if c then
							c:SetShown(nd ~= nil)
							if nd then
								c.node = nd
								c:SetSize(cell, cell)
								c:ClearAllPoints()
								c:SetPoint("TOPLEFT", col, "TOPLEFT", x0 + (nd.col - 1) * (cell + GAP), -30 - (nd.row - 1) * (cell + GAP))
								c.tex:SetTexture(nd.s and SpellIcon(nd.s) or 134400)
								local r, m = nd.r or 0, nd.m or 1
								local on = r > 0
								c.tex:SetDesaturated(not on)
								c.tex:SetAlpha(on and 1 or 0.35)
								if not on then
									UI.Paint(c.edge, C.line)
									c.rank:SetText("")
								elseif r >= m then
									c.edge:SetVertexColor(1, 0.82, 0.2, 1)
									c.rank:SetText(m > 1 and tostring(r) or "")
									c.rank:SetTextColor(1, 0.82, 0.2)
								else
									c.edge:SetVertexColor(0.3, 0.9, 0.3, 1)
									c.rank:SetText(tostring(r))
									c.rank:SetTextColor(0.5, 1, 0.5)
								end
							end
						end
					end
				end
			end
		end
		t:SetHeight(colH)
		return colH
	end
	return t
end

function HW.Talents(parent)
	local w = CreateFrame("Frame", nil, parent)
	w:SetHeight(20)
	w.grid = TalentGrid(w)
	w.grid:SetPoint("TOPLEFT")
	w.grid:SetPoint("RIGHT")
	w.list = HW.TalentIcons(w)
	w.list:SetPoint("TOPLEFT")
	w.list:SetPoint("RIGHT")
	w.cols = w.list.cols
	-- gravado nesta versão: grade; de antes: só os ícones escolhidos
	function w.Set(trees, width, maxH)
		local useGrid = type(trees) == "table" and #trees > 0
		for _, tr in ipairs(type(trees) == "table" and trees or {}) do
			if not HI().GridNodes(tr) then useGrid = false break end
		end
		w.grid:SetShown(useGrid)
		w.list:SetShown(not useGrid)
		local h
		if useGrid then
			h = w.grid.Set(trees, width or 380, maxH)
			w.cols = w.grid.cols
		else
			h = w.list.Set(trees, width)
			w.cols = w.list.cols
		end
		w:SetHeight(h)
		return h
	end
	return w
end

function HW.TalentIcons(parent)
	local t = CreateFrame("Frame", nil, parent)
	t:SetHeight(20)
	t.cols = {}
	t.none = UI.Label(t, L.HW_NO_TREES, "GameFontHighlightSmall", C.muted)
	t.none:SetPoint("TOPLEFT", 0, 0)
	function t.Set(trees, width)
		width = width or 380
		local n = type(trees) == "table" and #trees or 0
		t.none:SetShown(n == 0)
		local colW = n > 0 and math.floor((width - (n - 1) * 10) / n) or width
		local perRow = math.max(1, math.floor((colW + 3) / 27))
		local tallest = 0
		for i = 1, math.max(n, #t.cols) do
			local col = t.cols[i]
			local tr = trees and trees[i]
			if tr and not col then
				col = CreateFrame("Frame", nil, t)
				col.head = UI.Label(col, "", "GameFontNormalSmall", C.gold)
				col.head:SetPoint("TOPLEFT", 0, 0)
				col.icons = {}
				t.cols[i] = col
			end
			if col then
				col:SetShown(tr ~= nil)
				if tr then
					col:ClearAllPoints()
					col:SetPoint("TOPLEFT", t, "TOPLEFT", (i - 1) * (colW + 10), 0)
					col:SetSize(colW, 20)
					col.head:SetText((tr.n or "?") .. "  |cffffffff" .. (tr.p or 0) .. "|r")
					local list = tr.tal or {}
					for j = 1, math.max(#list, #col.icons) do
						local ic = col.icons[j]
						local tl = list[j]
						if tl and not ic then
							ic = CreateFrame("Button", nil, col)
							ic:SetSize(24, 24)
							UI.Box(ic, C.line, C.inset)
							ic.tex = ic:CreateTexture(nil, "ARTWORK")
							ic.tex:SetPoint("TOPLEFT", 1, -1)
							ic.tex:SetPoint("BOTTOMRIGHT", -1, 1)
							ic.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
							ic.rank = ic:CreateFontString(nil, "OVERLAY")
							ic.rank:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 9, "OUTLINE")
							ic.rank:SetPoint("BOTTOMRIGHT", 0, 1)
							ic:SetScript("OnEnter", function(self)
								if not self.spell then return end
								GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
								if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.spell) then GameTooltip:SetText("?") end
								GameTooltip:Show()
							end)
							ic:SetScript("OnLeave", Hide)
							col.icons[j] = ic
						end
						if ic then
							ic:SetShown(tl ~= nil)
							if tl then
								ic.spell = tl.s
								ic.tex:SetTexture(SpellIcon(tl.s))
								ic.rank:SetText((tl.m and tl.m > 1) and (tl.r .. "/" .. tl.m) or "")
								local full = not tl.m or tl.r >= tl.m
								if full then ic.rank:SetTextColor(1, 0.82, 0.2) else ic.rank:SetTextColor(0.5, 1, 0.5) end
								ic:ClearAllPoints()
								ic:SetPoint("TOPLEFT", col, "TOPLEFT", ((j - 1) % perRow) * 27, -18 - math.floor((j - 1) / perRow) * 27)
							end
						end
					end
					local rows = math.ceil(#list / perRow)
					local h = 18 + rows * 27
					if #list == 0 then h = 18 end
					tallest = math.max(tallest, h)
				end
			end
		end
		t:SetHeight(math.max(20, tallest))
		return math.max(20, tallest)
	end
	return t
end

------------------------------------------------------------------------
-- Contas de uma masmorra
------------------------------------------------------------------------
-- filtro: "all" | "boss" | "trash"
local function Include(f, filter)
	if filter == "boss" then return f.boss ~= nil end
	if filter == "trash" then return f.boss == nil end
	return true
end

-- por pessoa: dano, cura, interrupções, mortes e o tempo das lutas que contam
-- o que reportar: a luta aberta na aba Lutas; senão, a masmorra toda (com o filtro)
function HW.ReportRows(metric)
	local state = HW.state
	local runs = HI() and HI().MyRuns() or {}
	local run = runs[state.sel]
	if not run then return nil, L.RP_EMPTY end
	local key = metric == "heal" and "heal" or "dmg"
	local label = metric == "heal" and L.RP_HEAL or L.RP_DMG
	local out = {}
	local f = state.sub == "fights" and state.openFight and run.fights and run.fights[state.openFight]
	if f then
		local du = math.max(1, tonumber(f.dur) or 1)
		for who, p in pairs(f.players or {}) do
			local v = key == "heal" and ((p.heal or 0) + (p.absorb or 0)) or (p.dmg or 0)
			if v > 0 then out[#out + 1] = { name = who, total = v, ps = v / du } end
		end
		table.sort(out, function(a, b) return a.total > b.total end)
		return label .. " · " .. (f.boss or L.RP_FIGHT) .. " · " .. (run.name or "?") .. " (" .. Dur(f.dur) .. ")", out
	end
	local list, dur = HW.Totals(run, state.filter)
	for _, t in ipairs(list) do
		local v = key == "heal" and t.heal or t.dmg
		if v > 0 then out[#out + 1] = { name = t.who, total = v, ps = key == "heal" and t.hps or t.dps } end
	end
	table.sort(out, function(a, b) return a.total > b.total end)
	local filt = state.filter == "boss" and (" · " .. L.HW_F_BOSS) or (state.filter == "trash" and (" · " .. L.HW_F_TRASH) or "")
	return label .. " · " .. (run.name or "?") .. filt .. " (" .. Dur(dur) .. ")", out
end

function HW.Totals(run, filter)
	local per, dur = {}, 0
	for _, f in ipairs(run and run.fights or {}) do
		if Include(f, filter) then
			dur = dur + (tonumber(f.dur) or 0)
			for key, p in pairs(f.players or {}) do
				local t = per[key] or { who = key, dmg = 0, heal = 0, int = 0, disp = 0, deaths = 0, taken = 0 }
				t.dmg = t.dmg + (p.dmg or 0)
				t.heal = t.heal + (p.heal or 0) + (p.absorb or 0)
				t.int = t.int + (p.int or 0)
				t.disp = t.disp + (p.disp or 0)
				t.deaths = t.deaths + (p.deaths or 0)
				t.taken = t.taken + (p.taken or 0)
				t.class = t.class or p.class
				t.spec = p.spec or t.spec
				per[key] = t
			end
		end
	end
	local list = {}
	for key, t in pairs(per) do
		local rp = run.players and run.players[key] or {}
		t.class = t.class or rp.class
		t.ilvl, t.level, t.me = rp.ilvl, rp.level, rp.me
		t.dps = dur > 0 and t.dmg / dur or 0
		t.hps = dur > 0 and t.heal / dur or 0
		list[#list + 1] = t
	end
	table.sort(list, function(a, b) return a.dmg > b.dmg end)
	return list, dur
end

local function RunInfo(run)
	local bosses, kills = 0, 0
	for _, f in ipairs(run.fights or {}) do
		if f.boss then bosses = bosses + 1; if f.kill then kills = kills + 1 end end
	end
	local length = math.max(0, (run.last or run.stop or run.start or 0) - (run.start or 0))
	local people = 0
	for _ in pairs(run.players or {}) do people = people + 1 end
	return kills, bosses, length, people
end

------------------------------------------------------------------------
-- A janela
------------------------------------------------------------------------
local win = {} -- as partes montadas dentro das páginas "Histórico" e "Recordes"
local state = { tab = "runs", sel = 1, sub = "group", filter = "all", offset = 0, who = "group", metric = "dps", rkind = "all", rmode = "run" }
HW.state = state
HW.win = win

-- página "Histórico": lista das masmorras à esquerda, detalhe à direita
function HW.BuildRuns(parent)
	local runs = CreateFrame("Frame", nil, parent)
	runs:SetAllPoints()
	win.runs = runs
	win.count = UI.Label(runs, "", "GameFontHighlightSmall", C.muted)
	win.count:SetPoint("TOPLEFT", 2, 0)
	local list = CreateFrame("Frame", nil, runs)
	list:SetPoint("TOPLEFT", 0, -18)
	list:SetPoint("BOTTOMLEFT")
	list:SetWidth(LIST_W)
	UI.Box(list, C.line, { 0.03, 0.027, 0.022, 0.9 })
	list:EnableMouseWheel(true)
	list:SetScript("OnMouseWheel", function(_, delta)
		state.offset = math.max(0, state.offset - delta * 2)
		HW.PaintList()
	end)
	win.list = list
	list.rows = {}
	list.empty = UI.Label(list, L.HW_EMPTY, "GameFontHighlightSmall", C.muted)
	list.empty:SetPoint("TOPLEFT", 10, -10)
	list.empty:SetPoint("RIGHT", list, "RIGHT", -10, 0)
	list.empty:SetSpacing(2)
	list.bar = list:CreateTexture(nil, "OVERLAY")
	list.bar:SetWidth(3)
	list.bar:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.5)

	local det = CreateFrame("Frame", nil, runs)
	det:SetPoint("TOPLEFT", runs, "TOPLEFT", LIST_W + 14, 0)
	det:SetPoint("BOTTOMRIGHT")
	win.det = det
	det.name = UI.Label(det, "", "GameFontNormalLarge", C.gold)
	det.name:SetPoint("TOPLEFT", 0, -2)
	det.name:SetPoint("RIGHT", det, "RIGHT", -96, 0)
	det.name:SetWordWrap(false)
	-- reportar no chat: a luta aberta (aba Lutas) ou a masmorra (respeita o filtro)
	det.rep = UI.Button(det, 90, 20, L.RP_BTN)
	det.rep:SetPoint("TOPRIGHT", 0, 0)
	det.rep.text:SetFontObject("GameFontHighlightSmall")
	det.rep:SetScript("OnClick", function(self) if NS.Report then NS.Report.Open(self, HW.ReportRows, true) end end)
	det.info = UI.Label(det, "", "GameFontHighlightSmall", C.muted)
	det.info:SetPoint("TOPLEFT", det.name, "BOTTOMLEFT", 0, -3)
	det.info:SetPoint("RIGHT", det, "RIGHT", 0, 0)
	det.subs = UI.Chips(det, 0, -46, 90, { { "group", L.HW_SUB_GROUP }, { "fights", L.HW_SUB_FIGHTS }, { "loot", L.HW_SUB_LOOT } },
		function() return state.sub end, function(v) state.sub = v; state.player, state.fight = nil, nil; HW.PaintDetail() end)
	det.filters = UI.Chips(det, 0, -78, 84, { { "all", L.HW_F_ALL }, { "boss", L.HW_F_BOSS }, { "trash", L.HW_F_TRASH } },
		function() return state.filter end, function(v) state.filter = v; HW.PaintDetail() end)
	det.filterNote = UI.Label(det, L.HW_F_NOTE, "GameFontHighlightSmall", C.muted)
	det.filterNote:SetPoint("LEFT", det.filters[3], "RIGHT", 10, 0)
	det.filterNote:SetPoint("RIGHT", det, "RIGHT", 0, 0)
	det.empty = UI.Label(det, L.HW_PICK, "GameFontHighlightSmall", C.muted)
	det.empty:SetPoint("TOPLEFT", 0, -6)
	-- corpo de cada sub-aba
	det.body = CreateFrame("Frame", nil, det)
	det.body:SetPoint("TOPLEFT", 0, -110)
	det.body:SetPoint("BOTTOMRIGHT")
	runs:SetScript("OnShow", function() state.tab = "runs"; HW.Paint() end)
	return runs
end

-- página "Recordes": o pódio
function HW.BuildRecords(parent)
	local rec = CreateFrame("Frame", nil, parent)
	rec:SetAllPoints()
	win.rec = rec
	-- o que: Dano | Cura | Tanque · de quem: Grupo | Você · quais lutas: Tudo | Chefes | Monstros
	rec.metric = UI.Chips(rec, 0, 0, 80, { { "dps", L.HW_R_T_DPS }, { "hps", L.HW_R_T_HPS }, { "tank", L.HW_R_T_TANK } },
		function() return state.metric or "dps" end, function(v) state.metric = v; state.record = nil; HW.Paint() end)
	rec.who = UI.Chips(rec, 276, 0, 68, { { "group", L.HW_R_GROUP }, { "me", L.HW_R_ME } },
		function() return state.who end, function(v) state.who = v; state.record = nil; HW.Paint() end)
	rec.kind = UI.Chips(rec, 436, 0, 74, { { "all", L.HW_F_ALL }, { "boss", L.HW_F_BOSS }, { "trash", L.HW_F_TRASH } },
		function() return state.rkind or "all" end, function(v) state.rkind = v; state.record = nil; HW.Paint() end)
	-- cabeçalho da lista: ícone, nome e o que conta; à direita "os 10 melhores"
	local head = CreateFrame("Frame", nil, rec)
	head:SetPoint("TOPLEFT", 0, -36)
	head:SetPoint("RIGHT", rec, "RIGHT", 0, 0)
	head:SetHeight(30)
	head.icon = head:CreateTexture(nil, "ARTWORK")
	head.icon:SetSize(24, 24)
	head.icon:SetPoint("LEFT", 0, 0)
	head.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	head.title = UI.Label(head, "", "GameFontNormal", C.gold)
	head.title:SetPoint("LEFT", head.icon, "RIGHT", 8, 0)
	head.sub = UI.Label(head, "", "GameFontHighlightSmall", C.muted)
	head.sub:SetPoint("LEFT", head.title, "RIGHT", 8, 0)
	head.sub:Hide() -- (o que conta virou a escolha ao lado e a dica dela)
	-- a média da masmorra vem primeiro (a principal); a melhor luta é o pico
	head.modes = UI.Chips(head, 96, 2, 126, { { "run", L.HW_R_M_RUN }, { "fight", L.HW_R_M_FIGHT } },
		function() return state.rmode or "run" end, function(v) state.rmode = v; state.record = nil; HW.Paint() end)
	for i, ch in ipairs(head.modes) do
		ch:SetHeight(22)
		ch:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(i == 2 and L.HW_R_M_FIGHT or L.HW_R_M_RUN, 1, 0.82, 0.2)
			GameTooltip:AddLine(i == 2 and L.HW_R_M_FIGHT_TT or string.format(L.HW_R_M_RUN_TT, RUN_MIN_DUR / 60), 0.9, 0.9, 0.9, true)
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(string.format(L.HW_R_FROM, NS.Historico and NS.Historico.REC_MIN_DUR or 20), 0.6, 0.6, 0.6, true)
			GameTooltip:Show()
		end)
		ch:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	-- critério da aba Tanque: Aggro % (padrão) | DPS | Dano/s
	local tkTips = { L.HW_R_TK_AGGRO_TT, L.HW_R_TK_DPS_TT, L.HW_R_TK_TAKEN_TT }
	local tkTitles = { L.HW_R_TK_AGGRO, L.HW_R_TK_DPS, L.HW_R_TK_TAKEN }
	head.tankBy = UI.Chips(head, 368, 2, 64, {
		{ "aggro", L.HW_R_TK_AGGRO }, { "dps", L.HW_R_TK_DPS }, { "taken", L.HW_R_TK_TAKEN },
	}, function() return state.tankBy or "aggro" end, function(v) state.tankBy = v; state.record = nil; HW.Paint() end)
	for i, ch in ipairs(head.tankBy) do
		ch:SetHeight(22)
		ch:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:SetText(tkTitles[i], 1, 0.82, 0.2)
			GameTooltip:AddLine(tkTips[i], 0.9, 0.9, 0.9, true)
			GameTooltip:Show()
		end)
		ch:SetScript("OnLeave", function() GameTooltip:Hide() end)
	end
	head.top = UI.Label(head, L.HW_R_TOP10, "GameFontHighlightSmall", C.muted)
	head.top:SetPoint("RIGHT", 0, 0)
	head.accent = head:CreateTexture(nil, "ARTWORK")
	head.accent:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -2)
	head.accent:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, -2)
	head.accent:SetHeight(2)
	rec.head = head
	rec.rows = {}
	-- sem nada: um aviso só
	local empty = CreateFrame("Frame", nil, rec)
	empty:SetPoint("TOPLEFT", 0, -80)
	empty:SetPoint("RIGHT", rec, "RIGHT", 0, 0)
	empty:SetHeight(220)
	UI.Box(empty, C.line, { 0.045, 0.04, 0.036, 0.75 })
	empty.icon = empty:CreateTexture(nil, "ARTWORK")
	empty.icon:SetSize(44, 44)
	empty.icon:SetPoint("TOP", 0, -44)
	empty.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	empty.icon:SetDesaturated(true)
	empty.icon:SetAlpha(0.35)
	empty.text = UI.Label(empty, L.HW_R_EMPTY_COL, "GameFontNormal", C.muted)
	empty.text:SetPoint("TOP", empty.icon, "BOTTOM", 0, -12)
	empty.hint = UI.Label(empty, "", "GameFontHighlightSmall", C.muted)
	empty.hint:SetPoint("TOP", empty.text, "BOTTOM", 0, -8)
	empty.hint:SetWidth(360)
	empty.hint:SetJustifyH("CENTER")
	empty:Hide()
	rec.empty = empty
	-- uma linha curta, conforme a escolha (o resto fica na dica dos botões)
	rec.note = UI.Label(rec, "", "GameFontHighlightSmall", C.muted)
	rec.note:SetPoint("BOTTOMLEFT", 0, 0)
	rec.note:SetPoint("RIGHT", rec, "RIGHT", 0, 0)
	rec.detail = CreateFrame("Frame", nil, rec)
	rec.detail:SetPoint("TOPLEFT", 0, 0)
	rec.detail:SetPoint("BOTTOMRIGHT", 0, 20)
	rec.detail:Hide()
	rec:SetScript("OnShow", function() state.tab = "records"; HW.Paint() end)
	return rec
end

------------------------------------------------------------------------
-- Lista das masmorras
------------------------------------------------------------------------
local ROW_H = 44
local function ListRow(list, i)
	local r = list.rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, list)
	r:SetHeight(ROW_H - 2)
	r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * ROW_H)
	r:SetPoint("RIGHT", list, "RIGHT", -8, 0)
	r.sel = r:CreateTexture(nil, "BACKGROUND")
	r.sel:SetAllPoints()
	r.sel:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.12)
	r.mark = r:CreateTexture(nil, "ARTWORK")
	r.mark:SetPoint("TOPLEFT")
	r.mark:SetPoint("BOTTOMLEFT")
	r.mark:SetWidth(2)
	r.mark:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.05)
	r.name = UI.Label(r, "", "GameFontNormal", C.gold)
	r.name:SetPoint("TOPLEFT", 8, -5)
	r.name:SetPoint("RIGHT", r, "RIGHT", -70, 0)
	r.name:SetWordWrap(false)
	r.date = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.date:SetPoint("TOPRIGHT", -4, -6)
	r.date:SetJustifyH("RIGHT")
	r.info = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.info:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -4)
	r.info:SetPoint("RIGHT", r, "RIGHT", -4, 0)
	r.info:SetWordWrap(false)
	r:SetScript("OnClick", function(self)
		state.sel = self.index
		state.player, state.fight = nil, nil
		HW.PaintList()
		HW.PaintDetail()
	end)
	list.rows[i] = r
	return r
end

function HW.PaintList()
	local list = win.list
	local runs = HI() and HI().MyRuns() or {}
	local fit = math.max(1, math.floor(((list:GetHeight() or 400) - 8) / ROW_H))
	state.offset = math.max(0, math.min(state.offset, math.max(0, #runs - fit)))
	list.empty:SetShown(#runs == 0)
	for i = 1, math.max(fit, #list.rows) do
		local idx = state.offset + i
		local run = runs[idx]
		local r = (i <= fit) and ListRow(list, i) or list.rows[i]
		if r then
			r:SetShown(run ~= nil and i <= fit)
			if run and i <= fit then
				r.index = idx
				local kills, bosses, length = RunInfo(run)
				r.name:SetText(run.name or "?")
				r.date:SetText(When(run.start))
				local parts = {}
				if run.diff and run.diff ~= "" then parts[#parts + 1] = run.diff end
				if bosses > 0 then parts[#parts + 1] = string.format(L.HW_BOSSES, kills, bosses) end
				parts[#parts + 1] = string.format(L.HW_FIGHTS_N, #(run.fights or {}))
				if length > 0 then parts[#parts + 1] = Dur(length) end
				r.info:SetText(table.concat(parts, "  ·  "))
				local on = idx == state.sel
				r.sel:SetShown(on)
				r.mark:SetShown(on)
			end
		end
	end
	-- barrinha: onde a lista está
	if #runs > fit then
		local h = (list:GetHeight() or 400) - 8
		local th = math.max(20, h * fit / #runs)
		list.bar:ClearAllPoints()
		list.bar:SetPoint("TOPRIGHT", list, "TOPRIGHT", -2, -4 - (h - th) * state.offset / math.max(1, #runs - fit))
		list.bar:SetHeight(th)
		list.bar:Show()
	else
		list.bar:Hide()
	end
end

------------------------------------------------------------------------
-- Lista "acordeão": clicar numa linha abre embaixo dela (luta → pessoas →
-- habilidades; pessoa → habilidades; item → rolagens). A rodinha do mouse
-- rola a lista inteira, de linha em linha.
------------------------------------------------------------------------
local PLUS, MINUS = "Interface\\Buttons\\UI-PlusButton-Up", "Interface\\Buttons\\UI-MinusButton-Up"
local function Chevron(parent)
	local t = parent:CreateTexture(nil, "ARTWORK")
	t:SetSize(12, 12)
	t:SetTexture(PLUS)
	return t
end
local function SetOpen(chev, on) chev:SetTexture(on and MINUS or PLUS) end

local function AccList(body, top)
	local a = { kinds = {}, top = top or 20 }
	a.wheel = CreateFrame("Frame", nil, body)
	a.wheel:SetAllPoints()
	a.wheel:EnableMouseWheel(true)
	a.wheel:SetScript("OnMouseWheel", function(_, delta)
		a.off = math.max(0, (a.off or 0) - delta * 3)
		HW.PaintDetail()
	end)
	-- barra de rolagem: arrastar a barrinha dourada rola; clicar no trilho
	-- (acima/abaixo dela) pula uma página
	a.bar = CreateFrame("Button", nil, body)
	a.bar:SetWidth(14)
	a.bar:SetFrameLevel(a.wheel:GetFrameLevel() + 10)
	a.bar:RegisterForClicks("LeftButtonUp")
	a.track = a.bar:CreateTexture(nil, "BORDER")
	a.track:SetWidth(3)
	a.track:SetPoint("TOPRIGHT", a.bar, "TOPRIGHT", -1, 0)
	a.track:SetPoint("BOTTOMRIGHT", a.bar, "BOTTOMRIGHT", -1, 0)
	a.track:SetColorTexture(1, 1, 1, 0.06)
	a.thumb = a.bar:CreateTexture(nil, "ARTWORK")
	a.thumb:SetWidth(3)
	a.thumb:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.7)
	local function Hot(on)
		a.thumb:SetWidth(on and 5 or 3)
		a.thumb:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], on and 1 or 0.7)
	end
	local function CursorY()
		local _, y = GetCursorPosition()
		local s = a.bar:GetEffectiveScale() or 1
		return (y or 0) / (s > 0 and s or 1)
	end
	local function SetOff(n)
		n = math.max(0, math.min(a.maxOff or 0, math.floor(n + 0.5)))
		if n ~= a.off then
			a.off = n
			HW.PaintDetail()
		end
	end
	a.SetOff = SetOff
	a.bar:SetScript("OnEnter", function() Hot(true) end)
	a.bar:SetScript("OnLeave", function() if not a.drag then Hot(false) end end)
	a.bar:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" or not a.maxOff or a.maxOff <= 0 then return end
		local top = a.bar:GetTop()
		if not top then return end
		local y = top - CursorY()                       -- distância do topo do trilho
		local tTop = (a.avail - a.tH) * a.off / math.max(1, a.maxOff)
		if y >= tTop and y <= tTop + a.tH then
			-- pegou a barrinha: arrasta
			a.drag = { y = CursorY(), off = a.off }
			Hot(true)
			self:SetScript("OnUpdate", function(me)
				local d = a.drag
				if not d then return end
				-- soltou o botão fora da barra (ou a lista sumiu): termina o arrasto
				if (IsMouseButtonDown and not IsMouseButtonDown("LeftButton")) or not me:IsVisible() then
					a.drag = nil
					me:SetScript("OnUpdate", nil)
					Hot(false)
					return
				end
				local span = math.max(1, a.avail - a.tH)
				SetOff(d.off + (d.y - CursorY()) / span * a.maxOff)
			end)
		elseif y < tTop then
			SetOff(a.off - math.max(1, a.page or 1)) -- trilho acima: uma página para cima
		else
			SetOff(a.off + math.max(1, a.page or 1)) -- trilho abaixo: uma página para baixo
		end
	end)
	a.bar:SetScript("OnMouseUp", function(self)
		a.drag = nil
		self:SetScript("OnUpdate", nil)
		if not self:IsMouseOver() then Hot(false) end
	end)
	a.bar:Hide()
	a.more = UI.Label(body, "", "GameFontHighlightSmall", C.muted)
	a.more:SetJustifyH("LEFT")
	function a.Kind(name, make, h) a.kinds[name] = { pool = Pool(body, make), h = h } end
	function a.Hide()
		for _, k in pairs(a.kinds) do k.pool.Reset() end
		-- (o arrasto continua: cada passo redesenha a lista, que passa por aqui;
		-- quem termina o arrasto é soltar o botão do mouse)
		a.wheel:Hide(); a.bar:Hide(); a.more:Hide()
	end
	-- a lista mudou de dono (outra masmorra, outro filtro): volta ao topo
	function a.Key(key) if a.key ~= key then a.key, a.off = key, 0 end end
	-- lines = { { kind = "...", paint = function(row) end }, ... }
	function a.Draw(lines, foot)
		for _, k in pairs(a.kinds) do k.pool.Reset() end
		a.wheel:Show()
		local bh = body:GetHeight()
		if not (type(bh) == "number" and bh > 60) then bh = 300 end
		local avail = bh - a.top - 22
		local function H(i) return a.kinds[lines[i].kind].h + 2 end
		-- o mais para baixo que dá para rolar: o fim da lista encosta no rodapé
		local maxOff, acc = #lines, 0
		for i = #lines, 1, -1 do
			acc = acc + H(i)
			if acc > avail then break end
			maxOff = i - 1
		end
		local off = math.max(0, math.min(a.off or 0, maxOff))
		a.off = off
		local last, used = off, 0
		for i = off + 1, #lines do
			if used + H(i) > avail then break end
			used, last = used + H(i), i
		end
		local scroll = off > 0 or last < #lines
		local y = -a.top
		for i = off + 1, last do
			local K = a.kinds[lines[i].kind]
			local r = K.pool.Get()
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
			r:SetPoint("RIGHT", body, "RIGHT", scroll and -8 or 0, 0)
			lines[i].paint(r)
			y = y - K.h - 2
		end
		a.bar:SetShown(scroll)
		a.maxOff, a.avail, a.page = maxOff, avail, math.max(1, last - off - 1)
		if scroll then
			a.bar:ClearAllPoints()
			a.bar:SetPoint("TOPRIGHT", body, "TOPRIGHT", 0, -a.top)
			a.bar:SetHeight(avail)
			local tH = math.max(16, avail * (last - off) / #lines)
			a.tH = tH
			a.thumb:ClearAllPoints()
			a.thumb:SetPoint("TOPRIGHT", a.bar, "TOPRIGHT", -1, -(avail - tH) * off / math.max(1, maxOff))
			a.thumb:SetHeight(tH)
		end
		a.more:ClearAllPoints()
		a.more:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y - 4)
		a.more:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		local t = foot or ""
		if scroll then t = (t ~= "" and (t .. "  ·  ") or "") .. L.HW_SCROLL_MORE end
		a.more:SetText(t)
		a.more:Show()
	end
	return a
end

-- nome e ícone de uma magia
local function SpellNameIcon(id)
	local name, icon
	if C_Spell and C_Spell.GetSpellInfo then
		local ok, info = pcall(C_Spell.GetSpellInfo, id)
		if ok and type(info) == "table" then name, icon = info.name, info.iconID end
	end
	if not name and C_Spell and C_Spell.GetSpellName then
		local ok, n = pcall(C_Spell.GetSpellName, id)
		if ok then name = n end
	end
	if not name then
		local fn = rawget(_G, "GetSpellInfo")
		if fn then
			local ok, n, _, ic = pcall(fn, id)
			if ok then name, icon = n, icon or ic end
		end
	end
	return type(name) == "string" and name or ("#" .. tostring(id)), icon or SpellIcon(id)
end
HW.SpellNameIcon = SpellNameIcon

-- as habilidades de alguém (numa luta, ou somadas em várias): a cura junta os escudos
local function SpellsFor(plist, key)
	local h = HI()
	local by, list = {}, {}
	if not h then return list end
	if plist and plist.sp then plist = { plist } end
	local keys = key == "heal" and { "heal", "absorb" } or { key }
	for _, p in ipairs(plist or {}) do
		for _, k in ipairs(keys) do
			for _, e in ipairs(h.SpellList(p.sp and p.sp[k])) do by[e[1]] = (by[e[1]] or 0) + e[2] end
		end
	end
	for id, v in pairs(by) do list[#list + 1] = { id = id, v = v } end
	table.sort(list, function(a, b) return a.v > b.v end)
	return list
end
HW.SpellsFor = SpellsFor

-- linha de texto (aviso, ou link: "Ver equipamento e talentos ›")
local function NoteLine(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(18)
	r.text = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.text:SetPoint("LEFT", 34, 0)
	r.text:SetPoint("RIGHT", r, "RIGHT", -4, 0)
	r.text:SetJustifyH("LEFT")
	r.text:SetWordWrap(false)
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(1, 1, 1, 0.05)
	r:SetScript("OnClick", function(self) if self.onClick then self.onClick() end end)
	return r
end

-- cabeçalho das habilidades: "Dano" à esquerda, "Cura" à direita
local SP_RIGHT = 250
local function SpellHead(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(14)
	r.l = UI.Label(r, L.HW_C_DMG, "GameFontDisableSmall", C.muted)
	r.l:SetPoint("LEFT", 34, 0)
	r.r = UI.Label(r, L.HW_C_HEAL, "GameFontDisableSmall", C.muted)
	r.r:SetPoint("LEFT", SP_RIGHT, 0)
	return r
end

-- uma habilidade: ícone, nome, total e % (barrinha atrás na cor da classe)
local function SpellCell(parent)
	local c = CreateFrame("Button", nil, parent)
	c:SetHeight(16)
	c.bar = c:CreateTexture(nil, "BACKGROUND")
	c.bar:SetPoint("TOPLEFT", 18, 0)
	c.bar:SetPoint("BOTTOMLEFT", 18, 0)
	c.bar:SetTexture(NS.FLAT)
	c.icon = c:CreateTexture(nil, "ARTWORK")
	c.icon:SetSize(15, 15)
	c.icon:SetPoint("LEFT")
	c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	c.value = UI.Label(c, "", "GameFontHighlightSmall", C.text)
	c.value:SetPoint("RIGHT", -2, 0)
	c.value:SetJustifyH("RIGHT")
	c.name = UI.Label(c, "", "GameFontHighlightSmall", C.text)
	c.name:SetPoint("LEFT", c.icon, "RIGHT", 4, 0)
	c.name:SetPoint("RIGHT", c.value, "LEFT", -4, 0)
	c.name:SetJustifyH("LEFT")
	c.name:SetWordWrap(false)
	c:SetScript("OnEnter", function(self)
		if not self.id then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.id) then GameTooltip:SetText(self.name:GetText() or "?") end
		GameTooltip:Show()
	end)
	c:SetScript("OnLeave", Hide)
	function c.Set(e, total, top, cc, du)
		c:SetShown(e ~= nil)
		if not e then return end
		local nm, ic = SpellNameIcon(e.id)
		c.id = e.id
		c.icon:SetTexture(ic)
		c.name:SetText(nm)
		local pct = total > 0 and math.floor(e.v / total * 100 + 0.5) or 0
		c.value:SetText(Compact(e.v) .. "  |cff9a8f7a" .. pct .. "%|r")
		local w = c:GetWidth()
		if not (type(w) == "number" and w > 30) then w = 200 end
		c.bar:SetWidth(math.max(1, (w - 18) * e.v / math.max(1, top)))
		c.bar:SetVertexColor(cc and cc.r or 0.7, cc and cc.g or 0.55, cc and cc.b or 0.25, 0.22)
		c.tipDu = du
	end
	return c
end
local function SpellPair(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(16)
	r.L = SpellCell(r)
	r.L:SetPoint("LEFT", 34, 0)
	r.L:SetWidth(SP_RIGHT - 34 - 10)
	r.R = SpellCell(r)
	r.R:SetPoint("LEFT", SP_RIGHT, 0)
	r.R:SetPoint("RIGHT", r, "RIGHT", -4, 0)
	return r
end

-- põe as linhas das habilidades (dano | cura) de alguém na lista
local SP_MAX = 8
local function AddSpells(a, lines, plist, class, dmgTotal, healTotal)
	local d, h = SpellsFor(plist, "dmg"), SpellsFor(plist, "heal")
	if #d == 0 and #h == 0 then
		lines[#lines + 1] = { kind = "note", paint = function(r)
			r.onClick = nil
			r.text:SetText(L.HW_SP_NONE)
			r.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
		end }
		return
	end
	local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	lines[#lines + 1] = { kind = "sphead", paint = function() end }
	for i = 1, math.min(SP_MAX, math.max(#d, #h)) do
		lines[#lines + 1] = { kind = "spells", paint = function(r)
			r.L.Set(d[i], dmgTotal or 0, d[1] and d[1].v or 1, cc)
			r.R.Set(h[i], healTotal or 0, h[1] and h[1].v or 1, cc)
		end }
	end
end

------------------------------------------------------------------------
-- Detalhe: Grupo (cada pessoa abre as habilidades da masmorra inteira)
------------------------------------------------------------------------
local COLS = {
	{ k = "dps", label = "HW_C_DPS", x = 214, w = 50 },
	{ k = "dmg", label = "HW_C_DMG", x = 268, w = 52 },
	{ k = "hps", label = "HW_C_HPS", x = 314, w = 44 },
	{ k = "heal", label = "HW_C_HEAL", x = 366, w = 50 },
	{ k = "int", label = "HW_C_INT", x = 410, w = 40 },
	{ k = "deaths", label = "HW_C_DEATHS", x = 458, w = 44 },
}
HW.COLS = COLS

local function GroupRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(22)
	r.bar = r:CreateTexture(nil, "BACKGROUND")
	r.bar:SetPoint("TOPLEFT")
	r.bar:SetPoint("BOTTOMLEFT")
	r.bar:SetTexture(NS.FLAT)
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.06)
	r.chev = Chevron(r)
	r.chev:SetPoint("LEFT", 3, 0)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetPoint("LEFT", 18, 0)
	r.name = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
	r.name:SetWidth(94)
	r.name:SetWordWrap(false)
	r.ilvl = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.ilvl:SetPoint("RIGHT", r, "LEFT", 158, 0)
	r.ilvl:SetJustifyH("RIGHT")
	r.cols = {}
	for i, c in ipairs(COLS) do
		local fs = UI.Label(r, "", "GameFontHighlightSmall", i == 1 and C.white or C.text)
		fs:SetPoint("RIGHT", r, "LEFT", c.x, 0)
		fs:SetJustifyH("RIGHT")
		fs:SetWidth(c.w)
		r.cols[i] = fs
	end
	r:SetScript("OnClick", function(self)
		state.openWho = (state.openWho ~= self.who) and self.who or nil
		HW.PaintDetail()
	end)
	r:SetScript("OnEnter", function(self) Tip(self, self.who or "?", L.HW_ROW_TT) end)
	r:SetScript("OnLeave", Hide)
	return r
end

local function PaintGroup(body, run)
	body.group = body.group or {}
	local g = body.group
	if not g.head then
		g.head = CreateFrame("Frame", nil, body)
		g.head:SetHeight(16)
		g.head:SetPoint("TOPLEFT")
		g.head:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		local n = UI.Label(g.head, L.HW_C_NAME, "GameFontDisableSmall", C.muted)
		n:SetPoint("LEFT", 41, 0)
		local il = UI.Label(g.head, "iLvl", "GameFontDisableSmall", C.muted)
		il:SetPoint("RIGHT", g.head, "LEFT", 158, 0)
		for _, c in ipairs(COLS) do
			local fs = UI.Label(g.head, L[c.label], "GameFontDisableSmall", C.muted)
			fs:SetPoint("RIGHT", g.head, "LEFT", c.x, 0)
		end
		g.acc = AccList(body, 20)
		g.acc.Kind("person", GroupRow, 22)
		g.acc.Kind("note", NoteLine, 18)
		g.acc.Kind("sphead", SpellHead, 14)
		g.acc.Kind("spells", SpellPair, 16)
		g.rows = g.acc.kinds.person.pool
	end
	g.head:Show()
	g.acc.Key(tostring(run.start) .. ":" .. tostring(state.filter))
	local list, dur = HW.Totals(run, state.filter)
	local top = list[1] and list[1].dmg or 0
	local bw = body:GetWidth()
	if not (type(bw) == "number" and bw > 100) then bw = 540 end
	local lines = {}
	for _, t in ipairs(list) do
		local open = state.openWho == t.who
		lines[#lines + 1] = { kind = "person", paint = function(r)
			r.who = t.who
			SetOpen(r.chev, open)
			local cc = t.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[t.class]
			r.bar:SetVertexColor(cc and cc.r or 0.6, cc and cc.g or 0.5, cc and cc.b or 0.3, open and 0.32 or 0.22)
			r.bar:SetWidth((top > 0) and math.max(1, bw * t.dmg / top) or 1)
			if t.spec then r.icon:SetTexture(t.spec); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			else UI.ClassIcon(r.icon, t.class) end
			r.name:SetText(Named(t.who, t.class) .. (t.me and (" |cff9a8f7a(" .. L.HW_YOU .. ")|r") or ""))
			r.ilvl:SetText(t.ilvl and tostring(t.ilvl) or "—")
			local vals = { Dec(t.dps), Compact(t.dmg), Dec(t.hps), Compact(t.heal), tostring(t.int), tostring(t.deaths) }
			for c = 1, #COLS do r.cols[c]:SetText(vals[c]) end
			if t.deaths > 0 then r.cols[6]:SetTextColor(1, 0.4, 0.4) else r.cols[6]:SetTextColor(C.text[1], C.text[2], C.text[3]) end
		end }
		if open then
			-- a ficha (equipamento e talentos) e as habilidades somadas das lutas do filtro
			lines[#lines + 1] = { kind = "note", paint = function(r)
				r.onClick = function() state.player = t.who; HW.PaintDetail() end
				r.text:SetText(L.HW_OPEN_SHEET)
				r.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
			end }
			local plist = {}
			for _, f in ipairs(run.fights or {}) do
				if Include(f, state.filter) and f.players and f.players[t.who] then plist[#plist + 1] = f.players[t.who] end
			end
			AddSpells(g.acc, lines, plist, t.class, t.dmg, t.heal)
		end
	end
	g.acc.Draw(lines, #list > 0 and string.format(L.HW_GROUP_FOOT, Dur(dur)) or L.HW_NONE_FILTER)
	HW.lastGroup = list -- (para o teste)
end

------------------------------------------------------------------------
-- Detalhe: uma pessoa (equipamento, talentos, números da masmorra)
------------------------------------------------------------------------
-- o que os itens dão, somado (como o painel "Atributos" da inspeção):
-- força/agilidade viram poder de ataque e armadura pela regra da classe
local function GearStats(gear, class)
	local up = NS.Upgrades
	if type(gear) ~= "table" or not (up and up.StatDiff) then return nil end
	local st, any = {}, false
	for slot, s in pairs(gear) do
		local sl = tonumber(slot)
		if sl and sl ~= 4 and sl ~= 19 and type(s) == "string" then
			local link = s:find("|H", 1, true) and s or ("|cffffffff|H" .. s .. "|h[?]|h|r")
			local ok, d = pcall(up.StatDiff, link, {})
			if ok and type(d) == "table" then
				for k, v in pairs(d) do
					if type(v) == "number" and (k ~= "DPS" or sl == 16) then
						st[k] = (st[k] or 0) + v
						any = true
					end
				end
			end
		end
	end
	if not any then return nil end
	if up.Derive then
		local copy = {}
		for k, v in pairs(st) do copy[k] = v end
		pcall(up.Derive, copy, class)
		for _, k in ipairs({ "AP", "ARMOR" }) do
			if copy[k] and math.abs(copy[k]) >= 0.5 then st[k] = copy[k] end
		end
	end
	return st
end
HW.GearStats = GearStats

-- linhas "nome ... valor" de uma tabela de atributos
local STAT_ROWS = { "HP", "MANA", "STR", "AGI", "STA", "INT", "SPI", "AP", "SP", "HEAL", "CRIT", "SCRIT", "HIT",
	"HASTE", "MP5", "ARMOR", "DEF", "DODGE", "PARRY", "BLOCK", "DPS" }
local PRIMARY = { STR = true, AGI = true, STA = true, INT = true, SPI = true }
local function StatRows(st, pct)
	local rows = {}
	if type(st) ~= "table" then return rows end
	for _, k in ipairs(STAT_ROWS) do
		local v = tonumber(st[k])
		if v and (math.abs(v) >= 0.5 or (k == "DPS" and v > 0) or (PRIMARY[k] and v ~= 0)) then
			local name = (k == "SCRIT" and L.HW_SCRIT) or (k == "CRIT" and pct and L.HW_CRIT) or L["UP_ST_" .. k] or k
			local val
			if k == "DPS" then val = Dec(v)
			elseif pct and (k == "CRIT" or k == "SCRIT") then val = Dec(v) .. "%"
			else val = Compact(v) end
			rows[#rows + 1] = { name, val }
		end
	end
	return rows
end
HW.StatRows = StatRows

-- cartão com título e linhas (ou ícones de buffs)
local CARD_ROW = 15
local function InfoCard(parent)
	local c = CreateFrame("Frame", nil, parent)
	UI.Box(c, C.line, { 0.06, 0.052, 0.045, 0.92 })
	c.title = UI.Label(c, "", "GameFontNormalSmall", C.gold)
	c.title:SetPoint("TOPLEFT", 10, -8)
	c.title:SetPoint("RIGHT", c, "RIGHT", -10, 0)
	c.title:SetWordWrap(false)
	local line = c:CreateTexture(nil, "BORDER")
	line:SetPoint("TOPLEFT", 10, -24)
	line:SetPoint("TOPRIGHT", -10, -24)
	line:SetHeight(1)
	UI.Gradient(line, "HORIZONTAL", { C.gold[1], C.gold[2], C.gold[3], 0.6 }, { C.gold[1], C.gold[2], C.gold[3], 0.05 })
	c.empty = UI.Label(c, "", "GameFontHighlightSmall", C.muted)
	c.empty:SetPoint("TOPLEFT", 10, -32)
	c.empty:SetPoint("RIGHT", c, "RIGHT", -10, 0)
	c.empty:SetJustifyH("LEFT")
	c.rows = {}
	c.buffs = BuffRow(c)
	c.buffs:SetPoint("TOPLEFT", 10, -32)
	-- (6 por linha cabem no cartão)
	for i, b in ipairs(c.buffs.icons) do
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", ((i - 1) % 6) * 27, -math.floor((i - 1) / 6) * 27)
	end
	local function Row(i)
		local r = c.rows[i]
		if r then return r end
		r = {}
		r.name = UI.Label(c, "", "GameFontHighlightSmall", C.muted)
		r.name:SetPoint("TOPLEFT", 10, -32 - (i - 1) * CARD_ROW)
		r.name:SetWordWrap(false)
		r.val = UI.Label(c, "", "GameFontHighlightSmall", C.white or C.text)
		r.val:SetPoint("TOPRIGHT", -10, -32 - (i - 1) * CARD_ROW)
		r.val:SetJustifyH("RIGHT")
		r.name:SetPoint("RIGHT", r.val, "LEFT", -6, 0)
		c.rows[i] = r
		return r
	end
	-- rows = { {nome, valor}, ... }; cabem as que couberem na altura
	function c.SetRows(title, rows, emptyText)
		c.title:SetText(title or "")
		c.buffs:Hide()
		local h = c:GetHeight()
		if not (type(h) == "number" and h > 40) then h = 180 end
		local fit = math.max(1, math.floor((h - 36) / CARD_ROW))
		local n = math.min(#rows, fit)
		for i = 1, math.max(n, #c.rows) do
			local r = (i <= n) and Row(i) or c.rows[i]
			if r then
				local show = i <= n
				r.name:SetShown(show)
				r.val:SetShown(show)
				if show then
					r.name:SetText(rows[i][1])
					r.val:SetText(rows[i][2])
				end
			end
		end
		c.empty:SetText(#rows == 0 and (emptyText or "") or "")
		c.empty:SetShown(#rows == 0)
		return n
	end
	function c.SetBuffs(title, buffs, emptyText)
		c.title:SetText(title or "")
		for _, r in ipairs(c.rows) do r.name:Hide(); r.val:Hide() end
		local n = c.buffs.Set(buffs)
		c.buffs:SetShown(n > 0)
		c.empty:SetText(n == 0 and (emptyText or "") or "")
		c.empty:SetShown(n == 0)
		return n
	end
	return c
end
HW.InfoCard = InfoCard

-- tela de detalhe no estilo armory (pessoa da masmorra ou momento do recorde):
-- à esquerda o boneco com os itens; à direita os talentos em grade e, embaixo,
-- dois cartões lado a lado (atributos | números da masmorra ou buffs)
local RIGHT_H = 464 - 54
local function DetailView(parent, onBack)
	local v = CreateFrame("Frame", nil, parent)
	v:SetAllPoints()
	BackButton(v, onBack)
	v.title = UI.Label(v, "", "GameFontNormalLarge", C.gold)
	v.title:SetPoint("TOPLEFT", 104, -2)
	v.title:SetPoint("RIGHT", v, "RIGHT", 0, 0)
	v.title:SetWordWrap(false)
	v.info = UI.Label(v, "", "GameFontHighlightSmall", C.text)
	v.info:SetPoint("TOPLEFT", 0, -32)
	v.info:SetPoint("RIGHT", v, "RIGHT", 0, 0)
	v.info:SetWordWrap(false)
	v.armory = HW.Armory(v)
	v.armory:SetPoint("TOPLEFT", 0, -54)
	local rx = HW.ARMORY_W + 22
	v.right = CreateFrame("Frame", nil, v)
	v.right:SetPoint("TOPLEFT", rx, -54)
	v.right:SetPoint("BOTTOMRIGHT")
	v.talT = UI.Label(v.right, L.HW_TALENTS, "GameFontNormal", C.gold)
	v.talT:SetPoint("TOPLEFT", 0, 0)
	v.tal = HW.Talents(v.right)
	v.tal:SetPoint("TOPLEFT", 0, -20)
	v.tal:SetPoint("RIGHT", v.right, "RIGHT", 0, 0)
	v.cardA = InfoCard(v.right)
	v.cardB = InfoCard(v.right)
	-- d = { title, info, gear, ilvl, who, isMe, class, race, trees,
	--       statsTitle, stats, statsPct, statsEmpty,
	--       numsTitle, nums = { {nome, valor} }  ou  buffsTitle, buffs, noBuffs }
	function v.Set(d)
		v.title:SetText(d.title or "")
		v.info:SetText(d.info or "")
		v.armory.Set(d)
		local w = v.right:GetWidth()
		if not (type(w) == "number" and w > 50) then w = 676 - rx end
		local trees = HI().WithLayout and HI().WithLayout(d.trees, d.class) or d.trees
		local th = v.tal.Set(trees, w, 206)
		local top = -20 - th - 12
		local ch = math.max(120, RIGHT_H + top)
		local cw = math.floor((w - 10) / 2)
		v.cardA:ClearAllPoints()
		v.cardA:SetPoint("TOPLEFT", v.right, "TOPLEFT", 0, top)
		v.cardA:SetSize(cw, ch)
		v.cardB:ClearAllPoints()
		v.cardB:SetPoint("TOPLEFT", v.right, "TOPLEFT", cw + 10, top)
		v.cardB:SetSize(cw, ch)
		v.cardA.SetRows(d.statsTitle or L.HW_ATTR, StatRows(d.stats, d.statsPct), d.statsEmpty or L.HW_ATTR_NONE)
		if d.nums then
			v.cardB.SetRows(d.numsTitle or L.HW_NUMBERS, d.nums, L.HW_NONE_FILTER)
		else
			v.cardB.SetBuffs(d.buffsTitle or L.HW_BUFFS_THEN, d.buffs, d.noBuffs or L.HW_NO_BUFFS)
		end
	end
	return v
end
HW.DetailView = DetailView

-- uma pessoa da masmorra: armory na página toda (a lista volta com "Voltar")
local function PaintPlayer(run, who)
	if not win.pl then
		win.pl = DetailView(win.runs, function() state.player = nil; HW.Paint() end)
	end
	local v = win.pl
	v:Show()
	local rp = run.players and run.players[who] or {}
	local t
	for _, x in ipairs(HW.Totals(run, "all")) do if x.who == who then t = x end end
	local cls = rp.class or (t and t.class)
	local parts = {}
	if rp.level then parts[#parts + 1] = string.format(L.HW_LEVEL, rp.level) end
	if rp.role and rp.role ~= "NONE" then parts[#parts + 1] = L["HW_ROLE_" .. rp.role] or rp.role end
	parts[#parts + 1] = run.name or "?"
	if rp.seen then parts[#parts + 1] = string.format(L.HW_SEEN, When(rp.seen)) end
	local nums = t and {
		{ L.HW_N_DMG, Compact(t.dmg) }, { L.HW_N_DPS, Dec(t.dps) },
		{ L.HW_N_HEAL, Compact(t.heal) }, { L.HW_N_HPS, Dec(t.hps) },
		{ L.HW_N_TAKEN, Compact(t.taken) }, { L.HW_N_INT, tostring(t.int) },
		{ L.HW_N_DISP, tostring(t.disp) }, { L.HW_N_DEATHS, (t.deaths > 0 and "|cffff6666" or "") .. t.deaths .. (t.deaths > 0 and "|r" or "") },
	} or {}
	v.Set({
		title = Named(who, cls) .. (rp.me and ("  |cff9a8f7a(" .. L.HW_YOU .. ")|r") or ""),
		info = table.concat(parts, "  ·  "),
		gear = rp.gear, ilvl = rp.ilvl, who = who, isMe = rp.me, trees = rp.trees,
		class = cls, race = rp.race,
		statsTitle = L.HW_ATTR, stats = GearStats(rp.gear, cls),
		numsTitle = L.HW_NUMBERS, nums = nums,
	})
end

------------------------------------------------------------------------
-- Detalhe: Lutas. Cada luta abre as pessoas (dano | cura); cada pessoa
-- abre as habilidades dela naquela luta
------------------------------------------------------------------------
local function FightRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(24)
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.06)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	r.bg:SetColorTexture(1, 1, 1, 0.025)
	r.chev = Chevron(r)
	r.chev:SetPoint("LEFT", 3, 0)
	r.name = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.name:SetPoint("LEFT", 20, 0)
	r.name:SetWidth(138)
	r.name:SetWordWrap(false)
	r.dur = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.dur:SetPoint("RIGHT", r, "LEFT", 200, 0)
	r.dur:SetJustifyH("RIGHT")
	r.dps = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.dps:SetPoint("LEFT", 212, 0)
	r.dps:SetWidth(124)
	r.dps:SetWordWrap(false)
	r.hps = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.hps:SetPoint("LEFT", 342, 0)
	r.hps:SetWidth(118)
	r.hps:SetWordWrap(false)
	r:SetScript("OnClick", function(self)
		state.openFight = (state.openFight ~= self.index) and self.index or nil
		state.openPerson = nil
		HW.PaintDetail()
	end)
	return r
end

local function Best(f, key)
	local bk, bv, bc
	for who, p in pairs(f.players or {}) do
		local v = key == "heal" and ((p.heal or 0) + (p.absorb or 0)) or (p[key] or 0)
		if v > 0 and (not bv or v > bv) then bk, bv, bc = who, v, p.class end
	end
	return bk, bv, bc
end

-- uma pessoa dentro da luta: barrinha de dano e de cura lado a lado
local PCOL_W = 140
local function PersonLine(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(20)
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.06)
	r.chev = Chevron(r)
	r.chev:SetSize(10, 10)
	r.chev:SetPoint("LEFT", 20, 0)
	r.name = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.name:SetPoint("LEFT", 34, 0)
	r.name:SetWidth(114)
	r.name:SetWordWrap(false)
	local function Col(x)
		local bar = r:CreateTexture(nil, "BACKGROUND")
		bar:SetPoint("LEFT", x, 0)
		bar:SetHeight(16)
		bar:SetTexture(NS.FLAT)
		local fs = UI.Label(r, "", "GameFontHighlightSmall", C.text)
		fs:SetPoint("LEFT", x + 4, 0)
		fs:SetWidth(PCOL_W - 6)
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(false)
		return bar, fs
	end
	r.dBar, r.dmg = Col(158)
	r.hBar, r.heal = Col(158 + PCOL_W + 8)
	r:SetScript("OnClick", function(self)
		state.openPerson = (state.openPerson ~= self.who) and self.who or nil
		HW.PaintDetail()
	end)
	r:SetScript("OnEnter", function(self) Tip(self, self.who or "?", L.HW_SP_CLICK) end)
	r:SetScript("OnLeave", Hide)
	return r
end

local function PaintFights(body, run)
	body.fl = body.fl or {}
	local v = body.fl
	if not v.acc then
		v.head = CreateFrame("Frame", nil, body)
		v.head:SetHeight(16)
		v.head:SetPoint("TOPLEFT")
		v.head:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		UI.Label(v.head, L.HW_F_FIGHT, "GameFontDisableSmall", C.muted):SetPoint("LEFT", 20, 0)
		local d = UI.Label(v.head, L.HW_F_DUR, "GameFontDisableSmall", C.muted)
		d:SetPoint("RIGHT", v.head, "LEFT", 200, 0)
		UI.Label(v.head, L.HW_F_TOPDPS, "GameFontDisableSmall", C.muted):SetPoint("LEFT", 212, 0)
		UI.Label(v.head, L.HW_F_TOPHPS, "GameFontDisableSmall", C.muted):SetPoint("LEFT", 342, 0)
		v.acc = AccList(body, 20)
		v.acc.Kind("fight", FightRow, 24)
		v.acc.Kind("person", PersonLine, 20)
		v.acc.Kind("note", NoteLine, 18)
		v.acc.Kind("sphead", SpellHead, 14)
		v.acc.Kind("spells", SpellPair, 16)
		v.rows = v.acc.kinds.fight.pool
		v.people = v.acc.kinds.person.pool
		v.spells = v.acc.kinds.spells.pool
		v.notes = v.acc.kinds.note.pool
	end
	v.head:Show()
	local key = tostring(run.start) .. ":" .. tostring(state.filter)
	if v.acc.key ~= key then state.openFight, state.openPerson = nil, nil end
	v.acc.Key(key)
	local lines, n = {}, 0
	for i, f in ipairs(run.fights or {}) do
		if Include(f, state.filter) then
			n = n + 1
			local open = state.openFight == i
			local du = math.max(1, tonumber(f.dur) or 1)
			lines[#lines + 1] = { kind = "fight", paint = function(r)
				r.index = i
				SetOpen(r.chev, open)
				r.bg:SetColorTexture(1, 1, 1, open and 0.07 or 0.025)
				if f.boss then
					r.name:SetText("|TInterface\\TargetingFrame\\UI-TargetingFrame-Skull:14:14|t " .. f.boss
						.. (f.kill and " |TInterface\\RaidFrame\\ReadyCheck-Ready:14:14|t" or (f.kill == false and (" |cffff6060" .. L.HW_WIPE .. "|r") or "")))
					r.name:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
				else
					r.name:SetText(string.format(L.HW_TRASH_N, i))
					r.name:SetTextColor(C.text[1], C.text[2], C.text[3])
				end
				r.dur:SetText(Dur(f.dur))
				local dw, dv, dc = Best(f, "dmg")
				local hw, hv, hc = Best(f, "heal")
				r.dps:SetText(dw and (Named(dw, dc) .. "  " .. Dec(dv / du)) or "—")
				r.hps:SetText(hw and (Named(hw, hc) .. "  " .. Dec(hv / du)) or "—")
			end }
			if open then
				-- quem lutou: por dano (quem só curou vem depois, pela cura)
				local people, topD, topH = {}, 1, 1
				for who, p in pairs(f.players or {}) do
					local dmg, heal = p.dmg or 0, (p.heal or 0) + (p.absorb or 0)
					if dmg > 0 or heal > 0 then
						people[#people + 1] = { who = who, p = p, dmg = dmg, heal = heal }
						topD, topH = math.max(topD, dmg), math.max(topH, heal)
					end
				end
				table.sort(people, function(a, b) if a.dmg ~= b.dmg then return a.dmg > b.dmg end return a.heal > b.heal end)
				for _, e in ipairs(people) do
					local popen = state.openPerson == e.who
					lines[#lines + 1] = { kind = "person", paint = function(r)
						r.who = e.who
						SetOpen(r.chev, popen)
						r.name:SetText(Named(e.who, e.p.class))
						local cc = e.p.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[e.p.class]
						for _, x in ipairs({ { r.dBar, r.dmg, e.dmg, topD }, { r.hBar, r.heal, e.heal, topH } }) do
							x[1]:SetShown(x[3] > 0)
							x[1]:SetWidth(math.max(1, PCOL_W * x[3] / x[4]))
							x[1]:SetVertexColor(cc and cc.r or 0.7, cc and cc.g or 0.55, cc and cc.b or 0.25, 0.45)
							x[2]:SetText(x[3] > 0 and (Compact(x[3]) .. "  |cffd8d0c0(" .. Dec(x[3] / du) .. ")|r") or "|cff6f665a—|r")
						end
					end }
					if popen then AddSpells(v.acc, lines, e.p, e.p.class, e.dmg, e.heal) end
				end
				if #people == 0 then
					lines[#lines + 1] = { kind = "note", paint = function(r)
						r.onClick = nil
						r.text:SetText(L.HW_NONE_FILTER)
						r.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
					end }
				end
			end
		end
	end
	v.acc.Draw(lines, n == 0 and L.HW_NONE_FILTER or L.HW_FIGHT_TT)
end

------------------------------------------------------------------------
-- Detalhe: Saques
------------------------------------------------------------------------
local KIND = { need = "HW_K_NEED", greed = "HW_K_GREED", tm = "HW_K_TM", pass = "HW_K_PASS" }
local KIND_PRIO = { need = 3, tm = 2, greed = 1 } -- necessidade vence transmog, que vence ganância
local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12|t"

-- um item por linha: o jogo avisava a cada rolagem (e o "recebeu o saque"
-- também virava linha). Junta as repetidas do mesmo saque (mesmo item, até
-- 5 min, sem dois ganhadores diferentes).
function HW.LootList(loot)
	local out = {}
	for _, l in ipairs(loot or {}) do
		local into
		for i = #out, 1, -1 do
			local o = out[i]
			if o.item == l.item and math.abs((o.at or 0) - (l.at or 0)) < 300
				and (o.drop == nil or l.drop == nil or o.drop == l.drop)
				and not (o.who and l.who and o.who ~= l.who and o.rolls and l.rolls) then
				into = o
				break
			end
		end
		if into then
			if l.rolls and #l.rolls >= #(into.rolls or {}) then into.rolls = l.rolls end
			into.who = into.who or l.who
			into.boss = into.boss or l.boss
			into.drop = into.drop or l.drop
		else
			out[#out + 1] = { item = l.item, who = l.who, boss = l.boss, at = l.at, rolls = l.rolls, drop = l.drop }
		end
	end
	return out
end

-- rolagens do menor para o maior (pela regra do jogo); quem levou por último
function HW.SortedRolls(l)
	local winner, rolled, passed = nil, {}, {}
	for _, ro in ipairs(l.rolls or {}) do
		if ro.win or (l.who and ro.who == l.who and ro.roll) then winner = winner or ro
		elseif ro.roll then rolled[#rolled + 1] = ro
		else passed[#passed + 1] = ro end
	end
	table.sort(rolled, function(a, b)
		local pa, pb = KIND_PRIO[a.kind or ""] or 0, KIND_PRIO[b.kind or ""] or 0
		if pa ~= pb then return pa < pb end
		return (a.roll or 0) < (b.roll or 0)
	end)
	return rolled, winner, passed
end

local function LootRow(parent)
	local r = CreateFrame("Button", nil, parent)
	r:SetHeight(26)
	local hl = r:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.06)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetAllPoints()
	r.bg:SetColorTexture(1, 1, 1, 0)
	r.chev = Chevron(r)
	r.chev:SetPoint("LEFT", 3, 0)
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(22, 22)
	r.icon:SetPoint("LEFT", 18, 0)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.item = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.item:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
	r.item:SetWidth(154)
	r.item:SetWordWrap(false)
	r.who = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.who:SetPoint("LEFT", 204, 0)
	r.who:SetWidth(100)
	r.who:SetWordWrap(false)
	r.rolls = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.rolls:SetPoint("LEFT", 310, 0)
	r.rolls:SetPoint("RIGHT", r, "RIGHT", -4, 0)
	r.rolls:SetWordWrap(false)
	r:SetScript("OnClick", function(self)
		state.openLoot = (state.openLoot ~= self.index) and self.index or nil
		HW.PaintDetail()
	end)
	-- mouse: o item (as rolagens ficam na linha aberta)
	r:SetScript("OnEnter", function(self)
		local l = self.loot
		if not l then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		pcall(GameTooltip.SetHyperlink, GameTooltip, l.item)
		if l.rolls and #l.rolls > 0 then
			GameTooltip:AddLine(" ")
			GameTooltip:AddLine(L.HW_L_CLICK, 0.6, 0.6, 0.6, true)
		end
		GameTooltip:Show()
	end)
	r:SetScript("OnLeave", Hide)
	return r
end

-- uma rolagem: nome, tipo e o número (quem levou: estrela e dourado)
local function RollLine(parent)
	local r = CreateFrame("Frame", nil, parent)
	r:SetHeight(16)
	r.bg = r:CreateTexture(nil, "BACKGROUND")
	r.bg:SetPoint("TOPLEFT", 30, 0)
	r.bg:SetPoint("BOTTOMRIGHT")
	r.bg:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.12)
	r.star = r:CreateTexture(nil, "ARTWORK")
	r.star:SetSize(12, 12)
	r.star:SetPoint("LEFT", 36, 0)
	r.star:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")
	r.name = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	r.name:SetPoint("LEFT", 52, 0)
	r.name:SetWidth(150)
	r.name:SetWordWrap(false)
	r.kind = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.kind:SetPoint("LEFT", 204, 0)
	r.kind:SetWidth(100)
	r.kind:SetWordWrap(false)
	r.num = UI.Label(r, "", "GameFontHighlightSmall", C.white)
	r.num:SetPoint("RIGHT", r, "LEFT", 340, 0)
	r.num:SetJustifyH("RIGHT")
	r.took = UI.Label(r, "", "GameFontHighlightSmall", C.gold)
	r.took:SetPoint("LEFT", 350, 0)
	return r
end

local function PaintLoot(body, run)
	body.lt = body.lt or {}
	local v = body.lt
	if not v.acc then
		v.head = CreateFrame("Frame", nil, body)
		v.head:SetHeight(16)
		v.head:SetPoint("TOPLEFT")
		v.head:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		UI.Label(v.head, L.HW_L_ITEM, "GameFontDisableSmall", C.muted):SetPoint("LEFT", 46, 0)
		UI.Label(v.head, L.HW_L_WHO, "GameFontDisableSmall", C.muted):SetPoint("LEFT", 204, 0)
		UI.Label(v.head, L.HW_L_ROLLS, "GameFontDisableSmall", C.muted):SetPoint("LEFT", 310, 0)
		v.acc = AccList(body, 20)
		v.acc.Kind("loot", LootRow, 26)
		v.acc.Kind("roll", RollLine, 16)
		v.acc.Kind("note", NoteLine, 18)
		v.rows = v.acc.kinds.loot.pool
		v.rollRows = v.acc.kinds.roll.pool
		v.notes = v.acc.kinds.note.pool
		v.empty = UI.Label(body, L.HW_L_NONE, "GameFontHighlightSmall", C.muted)
		v.empty:SetPoint("TOPLEFT", 0, -24)
	end
	v.head:Show()
	local key = tostring(run.start)
	if v.acc.key ~= key then state.openLoot = nil end
	v.acc.Key(key)
	local loot = HW.LootList(run.loot)
	HW.lastLoot = loot -- (para o teste)
	v.empty:SetShown(#loot == 0)
	local lines = {}
	for i, l in ipairs(loot) do
		local open = state.openLoot == i
		local rolled, winner, passed = HW.SortedRolls(l)
		local n = #(l.rolls or {})
		lines[#lines + 1] = { kind = "loot", paint = function(r)
			r.index, r.loot = i, l
			SetOpen(r.chev, open)
			r.chev:SetShown(n > 0)
			r.bg:SetColorTexture(1, 1, 1, open and 0.06 or 0)
			r.icon:SetTexture(ItemIcon(l.item))
			r.item:SetText(l.item or "?")
			local rp = run.players and run.players[l.who or ""] or {}
			local wc = (winner and winner.class) or rp.class
			r.who:SetText(l.who and (Named(l.who, wc) .. (winner and (" " .. STAR) or "")) or "—")
			-- resumo: o número de quem levou, o tipo e quantos rolaram
			if n > 0 then
				local k = winner and winner.kind and L[KIND[winner.kind] or ""] or nil
				local head = winner and ("|cffffd100" .. tostring(winner.roll or "") .. "|r" .. (k and ("  " .. k) or "")) or L.HW_L_NOWIN
				r.rolls:SetText(head .. "  |cff808080(" .. n .. ")|r")
			else
				r.rolls:SetText(l.boss and ("|cff9a8f7a" .. l.boss .. "|r") or "")
			end
		end }
		if open and n > 0 then
			-- do menor para o maior; quem levou por último
			local order = {}
			for _, ro in ipairs(rolled) do order[#order + 1] = ro end
			if winner then order[#order + 1] = winner end
			for _, ro in ipairs(order) do
				local won = ro == winner
				lines[#lines + 1] = { kind = "roll", paint = function(r)
					r.bg:SetShown(won)
					r.star:SetShown(won)
					r.name:SetText(Named(ro.who, ro.class))
					r.kind:SetText(ro.kind and L[KIND[ro.kind] or ""] or "")
					r.num:SetText(ro.roll and tostring(ro.roll) or "—")
					if won then r.num:SetTextColor(1, 0.82, 0.2) else r.num:SetTextColor(1, 1, 1) end
					r.took:SetText(won and L.HW_L_TOOK or "")
				end }
			end
			if #passed > 0 then
				local names = {}
				for _, p in ipairs(passed) do names[#names + 1] = Named(p.who, p.class) end
				lines[#lines + 1] = { kind = "note", paint = function(r)
					r.onClick = nil
					r.text:SetText(string.format(L.HW_L_PASSED, table.concat(names, ", ")))
					r.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
				end }
			end
		end
	end
	v.acc.Draw(lines, #loot > 0 and L.HW_L_FOOT or "")
end

------------------------------------------------------------------------
-- Detalhe: junta tudo
------------------------------------------------------------------------
local function HideBody(body)
	for _, k in ipairs({ "group", "pl", "fl", "one", "lt" }) do
		local v = body[k]
		if v then
			if v.frame then v.frame:Hide() end
			if v.head then v.head:Hide() end
			if v.rows then v.rows.Reset() end
			if v.foot then v.foot:Hide() end
			if v.more then v.more:Hide() end
			if v.empty then v.empty:Hide() end
			if v.acc then v.acc.Hide() end
		end
	end
end

function HW.PaintDetail()
	local det = win.det
	local runs = HI() and HI().MyRuns() or {}
	local run = runs[state.sel]
	if run and HI().MergeNames then pcall(HI().MergeNames, run) end
	HideBody(det.body)
	-- uma pessoa aberta: o armory ocupa a página (a lista e o detalhe somem)
	local person = run and state.sub == "group" and state.player
	win.list:SetShown(not person)
	det:SetShown(not person)
	win.count:SetShown(not person)
	if win.pl then win.pl:SetShown(person and true or false) end
	if person then
		PaintPlayer(run, state.player)
		return
	end
	local has = run ~= nil
	det.empty:SetShown(not has)
	det.name:SetShown(has)
	det.info:SetShown(has)
	if det.rep then det.rep:SetShown(has and state.sub ~= "loot") end
	for _, b in ipairs(det.subs) do b:SetShown(has) end
	local showFilter = has and (state.sub == "group" or state.sub == "fights") and not state.player and not state.fight
	for _, b in ipairs(det.filters) do b:SetShown(showFilter) end
	det.filterNote:SetShown(showFilter)
	for _, b in ipairs(det.subs) do b.Update() end
	for _, b in ipairs(det.filters) do b.Update() end
	if not has then return end
	local kills, bosses, length, people = RunInfo(run)
	det.name:SetText(run.name or "?")
	local parts = {}
	if run.diff and run.diff ~= "" then parts[#parts + 1] = run.diff end
	parts[#parts + 1] = When(run.start)
	if length > 0 then parts[#parts + 1] = Dur(length) end
	if bosses > 0 then parts[#parts + 1] = string.format(L.HW_BOSSES, kills, bosses) end
	parts[#parts + 1] = string.format(L.HW_PEOPLE, people)
	det.info:SetText(table.concat(parts, "  ·  "))
	-- o corpo começa mais alto quando não tem filtro
	det.body:ClearAllPoints()
	det.body:SetPoint("TOPLEFT", 0, showFilter and -110 or -80)
	det.body:SetPoint("BOTTOMRIGHT")
	if state.sub == "group" then
		PaintGroup(det.body, run)
	elseif state.sub == "fights" then
		PaintFights(det.body, run)
	else
		PaintLoot(det.body, run)
	end
end

------------------------------------------------------------------------
-- Recordes
------------------------------------------------------------------------
local MEDAL = { { 1, 0.82, 0.2 }, { 0.80, 0.82, 0.86 }, { 0.80, 0.52, 0.28 } }
-- cor e ícone de cada pódio
local METRIC = {
	dps = { color = { 0.95, 0.38, 0.24 }, icon = "Interface\\Icons\\Ability_DualWield", unit = "DPS" },
	hps = { color = { 0.36, 0.86, 0.46 }, icon = "Interface\\Icons\\Spell_Holy_FlashHeal", unit = "HPS" },
	tank = { color = { 0.38, 0.62, 0.98 }, icon = "Interface\\Icons\\Ability_Defend" },
}
local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"

local function Medal(parent, n, size)
	size = size or 36
	local m = CreateFrame("Frame", nil, parent)
	m:SetSize(size, size)
	local t = m:CreateTexture(nil, "ARTWORK")
	t:SetAllPoints()
	m.tex = t
	local c = MEDAL[n] or { 0.26, 0.24, 0.22 }
	t:SetColorTexture(c[1], c[2], c[3], 1)
	if m.CreateMaskTexture and t.AddMaskTexture then
		local mask = m:CreateMaskTexture()
		mask:SetAllPoints()
		mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		t:AddMaskTexture(mask)
	end
	m.num = m:CreateFontString(nil, "OVERLAY")
	m.num:SetFont(FONT, math.floor(size * 0.5), "")
	m.num:SetPoint("CENTER", 0, 0)
	m.num:SetText(tostring(n))
	m.num:SetTextColor(0.12, 0.09, 0.04)
	-- troca a posição (a mesma medalha serve a qualquer linha)
	function m.Set(k)
		local cc = MEDAL[k] or { 0.26, 0.24, 0.22 }
		m.tex:SetColorTexture(cc[1], cc[2], cc[3], 1)
		m.num:SetText(tostring(k))
		if MEDAL[k] then m.num:SetTextColor(0.12, 0.09, 0.04) else m.num:SetTextColor(0.85, 0.82, 0.76) end
	end
	return m
end

-- nome da especialização de um recorde: pelos talentos vistos (a árvore com
-- mais pontos) ou, sem eles, pelo ícone que o medidor do jogo guardou
local specByIcon
local function SpecFromIcon(icon)
	if type(icon) ~= "number" then return nil end
	if not specByIcon then
		specByIcon = {}
		local num = rawget(_G, "GetNumSpecializationsForClassID")
		local info = rawget(_G, "GetSpecializationInfoForClassID")
		if num and info then
			for cid = 1, 13 do
				local ok, n = pcall(num, cid)
				for i = 1, (ok and tonumber(n) or 0) do
					local ok2, _, name, _, ic = pcall(info, cid, i)
					if ok2 and type(name) == "string" and ic then specByIcon[ic] = name end
				end
			end
		end
	end
	return specByIcon[icon]
end
function HW.SpecOf(e)
	if type(e) ~= "table" then return nil end
	local trees = e.snap and e.snap.trees
	if not trees and e.run and HI() then
		for _, r in ipairs(HI().Runs()) do
			if r.start == e.run then
				local rp = r.players and r.players[e.who]
				trees = rp and rp.trees
				break
			end
		end
	end
	local best, bp = nil, 0
	for _, t in ipairs(type(trees) == "table" and trees or {}) do
		local pts = tonumber(t.p) or 0
		if pts > bp and type(t.n) == "string" then best, bp = t.n, pts end
	end
	return best or SpecFromIcon(e.spec)
end

-- dica com tudo do recorde (o cartão mostra o resumo)
local function RecTip(self)
	local e = self.e
	if not e then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local valStr = (self.metric == "tank" and (self.tankBy or "aggro") == "aggro") and (Dec(e.v) .. "%") or Dec(e.v)
	GameTooltip:SetText(valStr .. " " .. (self.unitText or ""), 1, 0.82, 0.2)
	GameTooltip:AddLine(Named(e.who, e.class), 1, 1, 1)
	local spec = HW.SpecOf(e)
	if spec then GameTooltip:AddDoubleLine(L.HW_R_TIP_SPEC, spec, 0.7, 0.7, 0.7, 1, 1, 1) end
	if e.boss then GameTooltip:AddDoubleLine(L.HW_R_TIP_BOSS, e.boss, 0.7, 0.7, 0.7, 1, 1, 1) end
	if e.dungeon then GameTooltip:AddDoubleLine(L.HW_R_TIP_WHERE, e.dungeon .. ((e.diff and e.diff ~= "") and (" (" .. e.diff .. ")") or ""), 0.7, 0.7, 0.7, 1, 1, 1) end
	GameTooltip:AddDoubleLine(L.HW_R_TIP_WHEN, When(e.at), 0.7, 0.7, 0.7, 1, 1, 1)
	GameTooltip:AddDoubleLine(L.HW_R_TIP_DUR, Dur(e.dur), 0.7, 0.7, 0.7, 1, 1, 1)
	if self.metric == "tank" then
		if e.aggro then
			GameTooltip:AddDoubleLine(L.HW_R_TK_TIP_AGGRO, string.format(L.HW_R_TIP_SHARE, math.floor(e.aggro + 0.5))
				.. "  |cff9a8f7a(" .. Compact(e.total or 0) .. " / " .. Compact(e.allTaken or 0) .. ")|r", 0.7, 0.7, 0.7, 0.45, 0.85, 1)
		end
		if e.takenPs then
			GameTooltip:AddDoubleLine(L.HW_R_TK_TIP_DTPS, Dec(e.takenPs) .. " " .. L.HW_R_TANK_UNIT, 0.7, 0.7, 0.7, 1, 1, 1)
		end
		if e.tankDps and e.tankDps > 0 then
			GameTooltip:AddDoubleLine(L.HW_R_TK_TIP_DPS, Dec(e.tankDps) .. " DPS  |cff9a8f7a(" .. Compact(e.tankDmg or 0) .. ")|r", 0.7, 0.7, 0.7, 1, 0.85, 0.4)
		end
		local d = e.deaths or 0
		GameTooltip:AddDoubleLine(L.HW_N_DEATHS, tostring(d), 0.7, 0.7, 0.7, d > 0 and 1 or 0.45, d > 0 and 0.4 or 0.9, d > 0 and 0.4 or 0.45)
		if (e.int or 0) > 0 then
			GameTooltip:AddDoubleLine(L.HW_N_INT, tostring(e.int), 0.7, 0.7, 0.7, 1, 1, 1)
		end
	elseif e.total then
		local share = e.share and ("  |cff9a8f7a(" .. string.format(L.HW_R_TIP_SHARE, math.floor(e.share * 100 + 0.5)) .. ")|r") or ""
		GameTooltip:AddDoubleLine(e.isRun and L.HW_R_TIP_TOTAL_RUN or L.HW_R_TIP_TOTAL, Compact(e.total) .. share, 0.7, 0.7, 0.7, 1, 1, 1)
	end
	if e.my or e.level then GameTooltip:AddDoubleLine(L.HW_R_TIP_LEVEL, tostring(e.my or e.level), 0.7, 0.7, 0.7, 1, 1, 1) end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.HW_R_OPEN_TT, 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end

local function OpenRecord(self)
	if not self.e then return end
	state.record = { e = self.e, metric = self.metric, rank = self.rank, tankBy = self.tankBy }
	HW.Paint()
end

-- O ranking: das lutas gravadas (últimas 100 masmorras), de todos os tempos.
-- who: "me" (as suas lutas, todas) | "group" (cada pessoa uma vez, o melhor dela)
-- kind: "all" | "boss" | "trash". Os 10 melhores.
local REC_ROWS = 10
local rankCache = {}
-- mode: "fight" (a melhor luta) | "run" (a média de cada masmorra: total ÷
-- tempo de luta somado, como na aba Masmorras; só com 1 min ou mais de luta)
local RUN_MIN_DUR = 60
HW.RUN_MIN_DUR = RUN_MIN_DUR
function HW.Ranking(metric, who, kind, mode, tankBy)
	local h = HI()
	if not (h and h.FightValue) then return {} end
	mode = mode == "run" and "run" or "fight"
	tankBy = (metric == "tank") and (tankBy or "aggro") or ""
	local runs = h.MyRuns()
	local nf = 0
	for _, r in ipairs(runs) do nf = nf + #(r.fights or {}) end
	local key = table.concat({ metric, who, kind, mode, tankBy, #runs, nf, tostring(runs[1] and runs[1].start or 0) }, "|")
	if rankCache.key == key then return rankCache.list end
	local all = {}
	if mode == "run" then
		for _, r in ipairs(runs) do
			local list, dur = HW.Totals(r, kind)
			if dur >= RUN_MIN_DUR then
				-- tanque da masmorra: a função marcada; sem ela, quem aguentou a maior parte do dano
				local tank, allTaken, best = nil, 0, 0
				local sum = 0
				for _, t in ipairs(list) do
					sum = sum + ((metric == "dps" and t.dmg) or (metric == "hps" and t.heal) or t.taken or 0)
					allTaken = allTaken + (t.taken or 0)
					local rp = r.players and r.players[t.who] or {}
					if rp.role == "TANK" then tank = t.who end
				end
				if not tank then
					for _, t in ipairs(list) do
						if (t.taken or 0) > best then tank, best = t.who, t.taken end
					end
					if not (allTaken > 0 and best / allTaken >= 0.35) then tank = nil end
				end
				for _, t in ipairs(list) do
					local rp = r.players and r.players[t.who] or {}
					if who ~= "me" or rp.me then
						local total = metric == "dps" and t.dmg or (metric == "hps" and t.heal or ((t.who == tank) and t.taken or 0))
						if total and total > 0 then
							local v = total / dur
							local aggro = (metric == "tank" and allTaken > 0) and (total / allTaken * 100) or nil
							local tankDps = (metric == "tank") and ((t.dmg or 0) / dur) or nil
							local okTank = true
							if metric == "tank" then
								if tankBy == "aggro" then
									okTank = (#list >= 2 and aggro ~= nil)
									v = aggro or 0
								elseif tankBy == "dps" then
									okTank = (tankDps or 0) > 0
									v = tankDps or 0
								end
							end
							if okTank then
								all[#all + 1] = { v = v, total = total, dur = dur, at = r.start, run = r.start, dungeon = r.name,
									diff = r.diff, who = t.who, class = t.class or rp.class, spec = t.spec or rp.spec,
									level = rp.level, me = rp.me, isRun = true, share = sum > 0 and total / sum or nil,
									aggro = aggro, takenPs = metric == "tank" and (total / dur) or nil,
									tankDps = tankDps, tankDmg = metric == "tank" and (t.dmg or 0) or nil,
									deaths = t.deaths or 0, int = t.int or 0, allTaken = allTaken }
							end
						end
					end
				end
			end
		end
	end
	for _, r in ipairs(mode == "fight" and runs or {}) do
		for _, f in ipairs(r.fights or {}) do
			local isBoss = f.boss and true or false
			if kind == "all" or (kind == "boss") == isBoss then
				-- o total do grupo na luta (para a parte de cada um)
				local sum, allTaken, nPlayers = 0, 0, 0
				for _, p in pairs(f.players or {}) do
					nPlayers = nPlayers + 1
					allTaken = allTaken + (p.taken or 0)
					sum = sum + ((metric == "dps" and (p.dmg or 0)) or (metric == "hps" and ((p.heal or 0) + (p.absorb or 0))) or (p.taken or 0))
				end
				for k, p in pairs(f.players or {}) do
					local rp = r.players and r.players[k] or {}
					if who ~= "me" or rp.me then
						local v, total = h.FightValue(f, p, metric, k, rp)
						if v then
							local aggro = (metric == "tank" and allTaken > 0) and (total / allTaken * 100) or nil
							local tankDps = (metric == "tank" and f.dur and f.dur > 0) and ((p.dmg or 0) / f.dur) or nil
							local okTank = true
							if metric == "tank" then
								if tankBy == "aggro" then
									okTank = (nPlayers >= 2 and aggro ~= nil)
									v = aggro or 0
								elseif tankBy == "dps" then
									okTank = (tankDps or 0) > 0
									v = tankDps or 0
								end
							end
							if okTank then
								all[#all + 1] = { v = v, total = total, dur = f.dur, at = f.at, run = r.start, dungeon = r.name,
									diff = r.diff, boss = f.boss, who = k, class = p.class or rp.class, spec = p.spec or rp.spec,
									level = rp.level, me = rp.me, share = sum > 0 and total / sum or nil,
									aggro = aggro, takenPs = metric == "tank" and (total / math.max(1, f.dur or 1)) or nil,
									tankDps = tankDps, tankDmg = metric == "tank" and (p.dmg or 0) or nil,
									deaths = p.deaths or 0, int = p.int or 0, allTaken = allTaken }
							end
						end
					end
				end
			end
		end
	end
	table.sort(all, function(x, y)
		if metric == "tank" and tankBy == "aggro" and math.abs((x.v or 0) - (y.v or 0)) < 0.05 then
			if (x.deaths or 0) ~= (y.deaths or 0) then return (x.deaths or 0) < (y.deaths or 0) end
			return (x.tankDps or 0) > (y.tankDps or 0)
		end
		return x.v > y.v
	end)
	local out, seen = {}, {}
	for _, e in ipairs(all) do
		if who ~= "group" or not seen[e.who] then
			seen[e.who] = true
			out[#out + 1] = e
			if #out >= REC_ROWS then break end
		end
	end
	-- a foto do momento (equipamento, atributos, buffs), se ficou guardada com o recorde
	local recs = h.Records and h.Records() or {}
	for _, e in ipairs(out) do
		for _, side in ipairs({ "me", "group" }) do
			for _, list in pairs(recs[side] and recs[side][metric] or {}) do
				for _, sv in ipairs(type(list) == "table" and list or {}) do
					if sv.snap and sv.run == e.run and sv.at == e.at and sv.who == e.who then e.snap = sv.snap end
				end
			end
		end
	end
	rankCache.key, rankCache.list = key, out
	return out
end

-- uma linha do ranking: medalha, brasão, quem/onde, o valor e a barra (quanto do 1º)
local REC_ROW_H = 34
local function RankRow(parent)
	local c = CreateFrame("Button", nil, parent)
	c:SetHeight(REC_ROW_H)
	c.bg = c:CreateTexture(nil, "BACKGROUND")
	c.bg:SetAllPoints()
	c.bg:SetColorTexture(1, 1, 1, 0.025)
	c.glow = c:CreateTexture(nil, "BORDER")
	c.glow:SetAllPoints()
	local hl = c:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.06)
	c.medal = Medal(c, 1, 24)
	c.medal:SetPoint("LEFT", 8, 1)
	c.crest = c:CreateTexture(nil, "ARTWORK")
	c.crest:SetSize(20, 20)
	c.crest:SetPoint("LEFT", c.medal, "RIGHT", 8, 0)
	c.crest:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
	c.unit = UI.Label(c, "", "GameFontHighlightSmall", C.muted)
	c.unit:SetPoint("RIGHT", -10, 1)
	c.unit:SetWidth(46)
	c.unit:SetJustifyH("LEFT")
	c.value = c:CreateFontString(nil, "OVERLAY")
	c.value:SetFont(FONT, 15, "")
	c.value:SetTextColor(1, 1, 1)
	c.value:SetPoint("RIGHT", c.unit, "LEFT", -4, 0)
	c.who = UI.Label(c, "", "GameFontNormal", C.text)
	c.who:SetPoint("TOPLEFT", c.crest, "TOPRIGHT", 8, 3)
	c.who:SetPoint("RIGHT", c.value, "LEFT", -12, 0)
	c.who:SetJustifyH("LEFT")
	c.who:SetWordWrap(false)
	c.where = UI.Label(c, "", "GameFontHighlightSmall", C.muted)
	c.where:SetPoint("TOPLEFT", c.who, "BOTTOMLEFT", 0, -2)
	c.where:SetPoint("RIGHT", c.value, "LEFT", -12, 0)
	c.where:SetJustifyH("LEFT")
	c.where:SetWordWrap(false)
	c.bar = c:CreateTexture(nil, "ARTWORK")
	c.bar:SetPoint("BOTTOMLEFT", 1, 0)
	c.bar:SetHeight(2)
	c:SetScript("OnClick", OpenRecord)
	c:SetScript("OnEnter", RecTip)
	c:SetScript("OnLeave", Hide)
	return c
end

local function PaintRecordDetail(rec, sel)
	local e = sel.e
	if not rec.view then
		rec.view = DetailView(rec.detail, function() state.record = nil; HW.Paint() end)
	end
	rec.detail:Show()
	local metric = sel.metric or "dps"
	local tankBy = sel.tankBy or state.tankBy or "aggro"
	local unit = metric == "dps" and "DPS" or (metric == "hps" and "HPS"
		or (tankBy == "aggro" and L.HW_R_TK_AGGRO_U or (tankBy == "dps" and "DPS" or L.HW_R_TANK_UNIT)))
	local valFmt = (metric == "tank" and tankBy == "aggro") and (Dec(e.v) .. "%") or Dec(e.v)
	local parts = { Named(e.who, e.class) }
	if e.boss then parts[#parts + 1] = e.boss end
	if e.dungeon then parts[#parts + 1] = e.dungeon .. ((e.diff and e.diff ~= "") and (" (" .. e.diff .. ")") or "") end
	parts[#parts + 1] = When(e.at)
	parts[#parts + 1] = string.format(L.HW_R_DUR, Dur(e.dur))
	parts[#parts + 1] = string.format(L.HW_R_TOTAL, Compact(e.total or 0))
	if e.level then parts[#parts + 1] = string.format(L.HW_LEVEL, e.level) end
	-- a foto do momento: a sua completa; a dos outros, o que a inspeção viu
	local snap = e.snap
	local gear = snap and snap.gear
	local isMe = snap and snap.stats ~= nil
	local found
	if e.run then
		for _, r in ipairs(HI().Runs()) do
			if r.start == e.run then
				local rp = r.players and r.players[e.who]
				if rp then
					found = rp
					isMe = isMe or rp.me
					gear = gear or rp.gear
				end
			end
		end
	end
	local cls = e.class or (found and found.class)
	local trees = (snap and snap.trees) or (found and found.trees)
	local ilvl = (snap and snap.ilvl) or (found and found.ilvl)
	-- atributos: a sua ficha daquele momento; dos outros, a soma dos itens
	local stats, pct, stTitle = snap and snap.stats, true, L.HW_STATS_THEN
	if not stats then stats, pct, stTitle = GearStats(gear, cls), false, L.HW_ATTR end
	rec.view.Set({
		title = string.format(L.HW_R_TITLE, sel.rank or 1, valFmt, unit),
		info = table.concat(parts, "  ·  "),
		gear = gear, ilvl = ilvl, who = e.who, isMe = isMe, trees = trees,
		class = cls, race = found and found.race,
		statsTitle = stTitle, stats = stats, statsPct = pct,
		statsEmpty = isMe and L.HW_NO_SNAP or L.HW_NO_STATS,
		buffsTitle = L.HW_BUFFS_THEN, buffs = snap and snap.buffs or nil,
		noBuffs = (snap and snap.stats) and L.HW_NO_BUFFS or (isMe and L.HW_NO_SNAP_BUFFS or L.HW_NO_BUFFS_OTHER),
	})
end

function HW.PaintRecords()
	local rec = win.rec
	for _, set in ipairs({ rec.metric, rec.who, rec.kind }) do
		for _, bt in ipairs(set) do bt.Update() end
	end
	local function Bar(show)
		for _, set in ipairs({ rec.metric, rec.who, rec.kind }) do
			for _, bt in ipairs(set) do bt:SetShown(show) end
		end
		rec.head:SetShown(show)
	end
	if state.record then
		Bar(false)
		for _, r in ipairs(rec.rows) do r:Hide() end
		rec.empty:Hide()
		if rec.why then rec.why:Hide() end
		PaintRecordDetail(rec, state.record)
		return
	end
	rec.detail:Hide()
	Bar(true)
	local metric = state.metric or "dps"
	local mc = METRIC[metric].color
	rec.head.icon:SetTexture(METRIC[metric].icon)
	rec.head.title:SetText(L["HW_R_T_" .. metric:upper()])
	-- deixa claro que é a melhor LUTA (a aba Masmorras mostra a média da masmorra)
	rec.head.sub:SetText(((state.who == "group") and L.HW_R_BEST_EACH or L.HW_R_BEST_MINE) .. "  ·  " .. L["HW_R_S_" .. metric:upper()])
	for _, b in ipairs(rec.head.modes or {}) do b.Update() end
	for _, b in ipairs(rec.head.tankBy or {}) do
		b:SetShown(metric == "tank")
		b.Update()
	end
	UI.Gradient(rec.head.accent, "HORIZONTAL", { mc[1], mc[2], mc[3], 0.9 }, { mc[1], mc[2], mc[3], 0.05 })
	local mode = state.rmode or "run"
	local tankBy = state.tankBy or "aggro"
	rec.note:SetText(mode == "run" and string.format(L.HW_R_NOTE_RUN, RUN_MIN_DUR / 60)
		or string.format(L.HW_R_NOTE_FIGHT, NS.Historico and NS.Historico.REC_MIN_DUR or 20))
	local list = HW.Ranking(metric, state.who or "group", state.rkind or "all", mode, tankBy)
	local unitText = metric == "tank"
		and (tankBy == "aggro" and L.HW_R_TK_AGGRO_U or (tankBy == "dps" and "DPS" or L.HW_R_TANK_UNIT))
		or (METRIC[metric].unit or L.HW_R_TANK_UNIT)
	local top = list[1] and list[1].v or 0
	local _, myClass = UnitClass("player")
	local w = rec:GetWidth()
	if not (type(w) == "number" and w > 100) then w = 676 end
	for i = 1, REC_ROWS do
		local r = rec.rows[i]
		if not r then
			r = RankRow(rec)
			r:SetPoint("TOPLEFT", rec, "TOPLEFT", 0, -74 - (i - 1) * (REC_ROW_H + 2))
			r:SetPoint("RIGHT", rec, "RIGHT", 0, 0)
			rec.rows[i] = r
		end
		local e = list[i]
		r:SetShown(e ~= nil)
		if e then
			r.e, r.metric, r.rank, r.unitText, r.tankBy = e, metric, i, unitText, tankBy
			r.medal.Set(i)
			local cls = e.class or (e.me and myClass)
			local tc = cls and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
			r.crest:SetShown(tc and true or false)
			if tc then r.crest:SetTexCoord(tc[1], tc[2], tc[3], tc[4]) end
			local place = e.dungeon or "?"
			local spec = HW.SpecOf(e)
			local tail
			if metric == "tank" then
				local d = e.deaths or 0
				local dStr = d == 0 and ("|cff73d973" .. L.HW_R_TK_DEATHS0 .. "|r") or ("|cffff6666" .. string.format(L.HW_R_TK_DEATHS, d) .. "|r")
				local mid = tankBy == "aggro"
					and (Dec(e.takenPs or 0) .. " " .. L.HW_R_TANK_UNIT .. "  ·  " .. Dec(e.tankDps or 0) .. " DPS")
					or (tankBy == "dps"
						and (math.floor((e.aggro or 0) + 0.5) .. "% " .. L.HW_R_TK_AGGRO_U .. "  ·  " .. Dec(e.takenPs or 0) .. " " .. L.HW_R_TANK_UNIT)
						or (math.floor((e.aggro or 0) + 0.5) .. "% " .. L.HW_R_TK_AGGRO_U .. "  ·  " .. Dec(e.tankDps or 0) .. " DPS"))
				tail = mid .. "  ·  " .. dStr
			else
				tail = string.format(L.HW_R_IN, Compact(e.total or 0), Dur(e.dur))
			end
			if state.who == "group" then
				-- nome e, em cinza, a especialização ("Buggsy Bugshot · Sobrevivência")
				local nm = e.me and Named(L.HW_YOU_CAP, cls) or Named(e.who, e.class)
				r.who:SetText(nm .. (spec and ("  |cff8f8678·  " .. spec .. "|r") or ""))
				r.where:SetText((e.boss and (e.boss .. "  ·  ") or "") .. place .. "  ·  " .. When(e.at) .. "  ·  " .. tail)
			else
				-- as suas: o que você enfrentou em destaque; a especialização abre a 2ª linha
				r.who:SetText(e.boss or place)
				r.where:SetText((spec and (spec .. "  ·  ") or "") .. (e.boss and (place .. "  ·  ") or "") .. When(e.at) .. "  ·  " .. tail)
			end
			r.value:SetText((metric == "tank" and tankBy == "aggro") and (Dec(e.v) .. "%") or Dec(e.v))
			r.unit:SetText(unitText)
			local barRatio = (metric == "tank" and tankBy == "aggro") and math.min(1, (e.v or 0) / 100) or (top > 0 and math.min(1, e.v / top) or 0)
			r.bar:SetColorTexture(mc[1], mc[2], mc[3], 0.75)
			r.bar:SetWidth(math.max(2, (w - 2) * barRatio))
			-- o 1º lugar brilha na cor da categoria
			if i == 1 then
				UI.Gradient(r.glow, "HORIZONTAL", { mc[1], mc[2], mc[3], 0.22 }, { mc[1], mc[2], mc[3], 0.0 })
				r.glow:Show()
			else
				r.glow:Hide()
			end
		end
	end
	-- vazio: um aviso só, com o porquê
	rec.empty:SetShown(#list == 0)
	if #list == 0 then
		rec.empty.icon:SetTexture(METRIC[metric].icon)
		rec.empty.hint:SetText(L["HW_R_EMPTY_" .. metric:upper()])
	end
	local h = HI()
	if not rec.why then
		rec.why = UI.Label(rec, "", "GameFontHighlightSmall", C.warn)
		rec.why:SetPoint("BOTTOMLEFT", rec.note, "TOPLEFT", 0, 6)
		rec.why:SetPoint("RIGHT", rec, "RIGHT", 0, 0)
	end
	if #list == 0 and (state.rkind or "all") == "all" and h and h.FightCounts then
		local n, ok = h.FightCounts()
		rec.why:SetText(n == 0 and L.HW_R_WHY_NONE or string.format(L.HW_R_WHY, n, ok, h.REC_MIN_DUR or 20))
		rec.why:Show()
	else
		rec.why:Hide()
	end
end

------------------------------------------------------------------------
-- Abrir / pintar
------------------------------------------------------------------------
function HW.Paint()
	local runs = HI() and HI().MyRuns() or {}
	if win.runs and win.runs:IsVisible() then
		win.count:SetText(string.format(L.HW_SUB, #runs, (HI().MyKey and HI().MyKey()) or "?"))
		HW.PaintList()
		HW.PaintDetail()
	end
	if win.rec and win.rec:IsVisible() then HW.PaintRecords() end
end

------------------------------------------------------------------------
-- O mesmo conteúdo mora em dois lugares: nas abas da Engenhoca e numa
-- janela só do histórico (aberta pelo livro do medidor). Monta uma vez e
-- "muda de casa" para onde for aberto.
------------------------------------------------------------------------
local holder
local function Views()
	if win.runs then return end
	holder = CreateFrame("Frame", nil, UIParent)
	holder:SetSize(676, 464)
	holder:Hide()
	HW.BuildRuns(holder)
	HW.BuildRecords(holder)
end

function HW.Host(which, parent)
	Views()
	local v = which == "records" and win.rec or win.runs
	local other = which == "records" and win.runs or win.rec
	if v:GetParent() ~= parent then
		v:SetParent(parent)
		v:ClearAllPoints()
		v:SetAllPoints(parent)
	end
	if other:GetParent() == parent then other:Hide() end
	v:Show()
	state.tab = which
	pcall(HW.Paint)
end

-- a janela só do histórico: título, abas Masmorras | Recordes e o conteúdo
local box
local function WinTab(parent, key, text)
	local t = CreateFrame("Button", nil, parent)
	t:SetHeight(28)
	t.text = UI.Label(t, text, "GameFontNormalLarge", C.muted)
	t.text:SetPoint("CENTER", 0, 2)
	t:SetWidth(math.max(80, math.ceil(t.text:GetStringWidth() or 80) + 24))
	t.line = t:CreateTexture(nil, "ARTWORK")
	t.line:SetHeight(2)
	t.line:SetPoint("BOTTOMLEFT", 6, 0)
	t.line:SetPoint("BOTTOMRIGHT", -6, 0)
	t.line:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 1)
	local hl = t:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.05)
	t.key = key
	t:SetScript("OnClick", function() HW.OpenWindow(key) end)
	return t
end

local function BuildBox()
	if box then return box end
	box = CreateFrame("Frame", "EngenhocaHistory", UIParent)
	box:SetSize(676 + 2 * PAD, 464 + 76)
	box:SetPoint("CENTER", 0, 20)
	box:SetFrameStrata("DIALOG")
	box:SetClampedToScreen(true)
	box:SetMovable(true)
	box:EnableMouse(true)
	box:RegisterForDrag("LeftButton")
	box:SetScript("OnDragStart", function(self) self:StartMoving() end)
	box:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end
	end)
	UI.Box(box, C.line, { 0.05, 0.045, 0.04, 0.97 })
	UI.Shadow(box)
	if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EngenhocaHistory") end
	local close = UI.CloseButton(box, 22)
	close:SetPoint("TOPRIGHT", -8, -8)
	close:SetScript("OnClick", function() box:Hide() end)
	-- abas no alto, como as da Engenhoca
	box.tabs = { WinTab(box, "runs", L.HW_TAB_RUNS), WinTab(box, "records", L.HW_TAB_RECORDS) }
	box.tabs[1]:SetPoint("TOPLEFT", PAD - 6, -12)
	box.tabs[2]:SetPoint("LEFT", box.tabs[1], "RIGHT", 6, 0)
	local line = box:CreateTexture(nil, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", PAD, -48)
	line:SetPoint("TOPRIGHT", -PAD, -48)
	UI.Gradient(line, "HORIZONTAL", C.gold, { C.gold[1], C.gold[2], C.gold[3], 0 })
	box.host = CreateFrame("Frame", nil, box)
	box.host:SetPoint("TOPLEFT", PAD, -60)
	box.host:SetSize(676, 464)
	box:Hide()
	return box
end

function HW.OpenWindow(tab)
	if not NS.db then return end
	BuildBox()
	box.tab = tab or box.tab or "runs"
	box:Show()
	for _, t in ipairs(box.tabs) do
		local on = t.key == box.tab
		t.line:SetShown(on)
		local c = on and C.gold or C.muted
		t.text:SetTextColor(c[1], c[2], c[3])
	end
	HW.Host(box.tab, box.host)
end

-- o livro do medidor: abre/fecha a janela
function HW.ToggleWindow(tab)
	BuildBox()
	if box:IsShown() and (not tab or tab == box.tab) then box:Hide() else HW.OpenWindow(tab) end
end

-- abre na janela do histórico (Masmorras ou Recordes)
function HW.Open(tab) HW.OpenWindow(tab == "records" and "records" or "runs") end
HW.Toggle = function(tab) HW.ToggleWindow(tab == "records" and "records" or "runs") end

-- uma luta nova gravada: a aba aberta mostra na hora
function HW.Changed()
	pcall(HW.Paint)
end

------------------------------------------------------------------------
-- As abas do grupo "Medidor": Medidor | Histórico | Recordes
------------------------------------------------------------------------
NS.AddPage({
	key = "history", order = 40.2, title = L.HW_TITLE, sub = L.MT_SUB, group = "meter", short = L.HW_TITLE,
	icon = "Interface\\Icons\\INV_Misc_Book_09", desc = L.HW_DESC,
	build = function(body)
		HW.Host("runs", body)
		body:HookScript("OnShow", function() HW.Host("runs", body) end)
	end,
})
NS.AddPage({
	key = "records", order = 40.3, title = L.HW_TAB_RECORDS, sub = L.MT_SUB, group = "meter", short = L.HW_TAB_RECORDS,
	icon = "Interface\\Icons\\INV_Misc_Book_09", desc = L.HW_R_DESC,
	build = function(body)
		HW.Host("records", body)
		body:HookScript("OnShow", function() HW.Host("records", body) end)
	end,
})

NS.Slash = NS.Slash or {}
NS.Slash["historico"] = function() HW.Toggle("runs") end
NS.Slash["histórico"] = NS.Slash["historico"]
NS.Slash["recordes"] = function() HW.Toggle("records") end
