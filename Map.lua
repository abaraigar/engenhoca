-- Engenhoca - Mapa
-- Ícones no mapa-múndi: entradas de masmorra e raide, saídas de zona (seta
-- dourada com o nome do destino), pontos de voo da sua facção, barcos,
-- zepelins, bondes, portais e cemitérios. Posições em MapData.lua.
-- * Símbolos do próprio jogo, que todo jogador reconhece (sem desenhos
--   inventados): sombra suave atrás para contraste e brilho ao passar o mouse.
-- * Os ícones só desenham (não recebem o mouse), para nunca atrapalhar o mapa
--   do jogo. O "passar o mouse" é calculado pela posição do cursor.
-- * Clique numa saída/barco/portal: abre o mapa do destino com
--   C_Map.OpenWorldMap (o jogo troca o mapa sozinho; fora de combate).
-- * Se os ícones do Leatrix Maps estiverem ligados, a Engenhoca espera (para
--   não aparecer tudo em dobro).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local Map = {}
NS.Map = Map

NS.DEFAULTS.map = {
	enabled = true, dungeons = true, exits = true, flights = true, travel = true, spirits = true,
	labels = true, size = 100,
	zoneInfo = true, -- nível e pesca das zonas (embaixo do nome da região / barra do topo)
	guide = false,     -- painel "Onde pegar" ao lado do mapa (botão redondo no canto do mapa)
	guideMode = "now", -- "now" (o que sobe agora) | "all" (tudo)
	zoneTags = false,  -- nível de cada zona escrito no mapa do continente
	tagStyle = "side", -- "side" (na beira, com linha até a zona) | "over" (em cima da zona)
	tipDetail = "short", -- dica dos itens do Onde pegar: "short" (Shift = tudo) | "full" | "off"
	gatherPins = false, -- mapa da zona: TODOS os pontos de coleta sempre (desligado: só o que marcar no painel)
	reveal = true, darkness = 45, -- mapa inteiro: onde você não foi aparece, mais escuro
}

local PT = GetLocale and GetLocale() == "ptBR"
local CIRCLE = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

-- tipo -> opção que liga/desliga
local CATEGORY = {
	dungeon = "dungeons", raid = "dungeons", dunraid = "dungeons", exit = "exits",
	flight = "flights", travel = "travel", tram = "travel", portal = "travel", spirit = "spirits",
}

-- visual de cada tipo: símbolo do jogo (o primeiro da lista que existir; o
-- último de cada lista existe com certeza no Forever), cor do brilho,
-- tamanho e se mostra o nome do destino embaixo
local STYLE = {
	dungeon = { atlas = { "Dungeon" }, size = 30, color = { 0.45, 0.75, 1.00 }, kind = "TT_DUNGEON" },
	raid    = { atlas = { "Raid" }, size = 32, color = { 1.00, 0.60, 0.20 }, kind = "TT_RAID" },
	dunraid = { atlas = { "Raid" }, size = 32, color = { 0.80, 0.55, 1.00 }, kind = "TT_DUNRAID" },
	flight  = { atlas = { "TaxiNode_Neutral" }, size = 22, color = { 0.50, 0.90, 0.45 }, kind = "TT_FLIGHT" },
	-- barco/zepelim/bonde: tenta símbolos de navio/transporte; a bolinha azul é a reserva
	travel  = { atlas = { "Ships_TroopTransport-Map", "ShipMissionIcon-Combat-Map", "FlightMaster_Ferry",
		"FlightMaster_Ferry-Taxi", "poi-transport", "TaxiNode_Continent_Neutral", "Vehicle-TempleofKotmogu-CyanBall" },
		size = 32, color = { 0.35, 0.85, 0.95 }, kind = "TT_TRAVEL", label = true, halo = 0.18 },
	-- metrô (Altaforja <-> Ventobravo): o carrinho de mina do jogo; sem ele, uma engrenagem
	tram    = { atlas = { "Vehicle-SilvershardMines-MineCart", "Vehicle-SilvershardMines-MineCartBlue" }, atlasFirst = true,
		file = { "Interface\\Icons\\Trade_Engineering" }, size = 28, color = { 0.95, 0.75, 0.35 }, kind = "TT_TRAM", label = true },
	-- portal: o ícone do feitiço de portal da cidade (redondo, roxo), por facção
	portal  = { factionFile = { A = "Interface\\Icons\\Spell_Arcane_PortalStormWind", H = "Interface\\Icons\\Spell_Arcane_PortalOrgrimmar" },
		file = { "Interface\\Icons\\Spell_Arcane_PortalStormWind" }, atlas = { "MagePortalAlliance" },
		size = 22, color = { 0.85, 0.50, 1.00 }, kind = "TT_PORTAL", label = true, glowK = 1.25 },
	-- anjo da cura: o ícone do anjo do jogo (Espírito Guardião) em círculo; se não
	-- existir, a lápide em azul-claro (cor de espírito)
	spirit  = { file = { "Interface\\Icons\\Spell_Holy_GuardianSpirit" }, atlas = { "poi-graveyard-neutral", "Vehicle-TempleofKotmogu-GreenBall" },
		tint = { 0.65, 0.88, 1.00 }, size = 16, color = { 0.70, 0.90, 1.00 }, kind = "TT_SPIRIT", glowK = 1.25 },
	exit    = { atlas = { "Garr_LevelUpgradeArrow" }, size = 30, color = { 0.45, 0.95, 0.35 }, kind = "TT_EXIT", label = true, arrow = true },
}
-- voo e portal: o símbolo da facção do ponto
local FACTION_ATLAS = {
	flight = { A = "TaxiNode_Alliance", H = "TaxiNode_Horde" },
	portal = { A = "MagePortalAlliance", H = "MagePortalHorde" },
}
Map.STYLE = STYLE

local function D() return NS.db.map end

function Map.LeatrixIcons()
	return NS.IsLoaded("Leatrix_Maps") and type(LeaMapsDB) == "table" and LeaMapsDB.ShowPointsOfInterest == "On"
end

local function Active()
	return NS.db and D().enabled and not Map.LeatrixIcons()
end

local function HasAtlas(name)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- arquivo de imagem existe? (sem como perguntar ao jogo, confia que sim)
local function HasFile(path)
	if GetFileIDFromPath then return GetFileIDFromPath(path) ~= nil end
	return true
end

local fileFor = {}
local function FileOf(style)
	if not style.file then return false end
	if fileFor[style] == nil then
		fileFor[style] = false
		for _, f in ipairs(style.file) do
			if HasFile(f) then
				fileFor[style] = f
				break
			end
		end
	end
	return fileFor[style]
end

local atlasFor = {}
local function AtlasOf(style)
	if atlasFor[style] == nil then
		atlasFor[style] = false
		for _, a in ipairs(style.atlas) do
			if HasAtlas(a) then
				atlasFor[style] = a
				break
			end
		end
	end
	return atlasFor[style]
end

local function MyFaction()
	local f = UnitFactionGroup and UnitFactionGroup("player")
	return f == "Alliance" and "A" or f == "Horde" and "H" or nil
end

-- campos do MapData
local function Kind(e)
	if e[1] == "travel" and type(e[5]) == "string" and e[5]:find("^Tram") then return "tram" end
	return e[1]
end
local function Name(e) return PT and e[6] or e[5] end
local function Note(e) return PT and e[8] or e[7] end
local function Link(e) return e[12] end

local function Visible(e)
	local cat = CATEGORY[Kind(e)]
	if not (cat and D()[cat]) then return false end
	local fac = e[2]
	if fac == "A" or fac == "H" then return fac == MyFaction() end
	return true
end

-- Pontos de voo: o jogo e o Questie (mestre de voo, passarinho prateado) desenham
-- ícones pequenos. O da Engenhoca é maior e mais fácil de ver; onde caem no mesmo
-- lugar, os outros ficam invisíveis (sem mouse) só no mapa-múndi, e voltam se o
-- Engenhoca deixar de mostrar os voos. O minimapa não muda.
local hiddenGame = {}

local function OurFlights()
	local out = {}
	if not (WorldMapFrame and Active() and D().flights) then return out end
	local list = NS.MapData and NS.MapData[WorldMapFrame:GetMapID()]
	for _, e in ipairs(list or {}) do
		if Kind(e) == "flight" and Visible(e) then out[#out + 1] = e end
	end
	return out
end

-- é um ícone de voo de outro? (do jogo ou mestre de voo do Questie)
local function OtherFlight(pin)
	if pin.pinTemplate == "FlightPointPinTemplate" then return true end
	local icon = pin.icon
	local data = type(icon) == "table" and icon.data
	local tex = type(data) == "table" and data.Icon
	return type(tex) == "string" and tex:lower():find("flightmaster", 1, true) ~= nil
end

local function SetGone(pin, gone)
	pin:SetAlpha(gone and 0 or 1)
	if pin.EnableMouse then pin:EnableMouse(not gone) end
	local icon = pin.icon
	if type(icon) == "table" and icon.EnableMouse then icon:EnableMouse(not gone) end
end

function Map.HideGameFlights()
	if not WorldMapFrame then return end
	local ours = OurFlights()
	pcall(function()
		local iter
		if WorldMapFrame.EnumerateAllPins then
			iter = WorldMapFrame:EnumerateAllPins()
		else
			iter = WorldMapFrame:EnumeratePinsByTemplate("FlightPointPinTemplate")
		end
		for pin in iter do
			local covered = false
			if #ours > 0 and OtherFlight(pin) and pin.GetPosition then
				local x, y = pin:GetPosition()
				if x and y then
					for _, e in ipairs(ours) do
						local dx, dy = x * 100 - e[3], y * 100 - e[4]
						if dx * dx + dy * dy < 9 then covered = true break end -- até ~3% do mapa
					end
				end
			end
			if covered then
				SetGone(pin, true)
				hiddenGame[pin] = true
			elseif hiddenGame[pin] then
				SetGone(pin, false)
				hiddenGame[pin] = nil
			end
		end
	end)
end

-- Mestre de voo do Questie (passarinho prateado): com os voos da Engenhoca ligados,
-- desliga essa opção do Questie (mapa e minimapa) e guarda que fomos nós; com os
-- nossos desligados, devolve. Usa o próprio item do menu do Questie, que liga e
-- desliga os ícones dele. Repete até o Questie terminar de carregar.
local QFM = "Flight Master"

local function QuestieFlightItem()
	local loader = rawget(_G, "QuestieLoader")
	local menu = loader and loader:ImportModule("QuestieMenu")
	if not (menu and menu.buildTownsfolkMenu) then return nil end
	for _, item in ipairs(menu.buildTownsfolkMenu() or {}) do
		local icon = type(item) == "table" and item.icon
		if type(icon) == "string" and icon:lower():find("flightmaster", 1, true) then return item end
	end
end

function Map.QuestieFlights()
	local q = rawget(_G, "Questie")
	local prof = type(q) == "table" and type(q.db) == "table" and q.db.profile
	local cfg = type(prof) == "table" and prof.townsfolkConfig
	if not (type(cfg) == "table" and NS.db) then return false end
	local d = D()
	local want = Active() and d.flights -- os nossos aparecem?
	local flip
	if want and cfg[QFM] then
		flip, d.questieFlightOff = true, true
	elseif not want and d.questieFlightOff then
		d.questieFlightOff = nil
		flip = not cfg[QFM]
	end
	if flip then
		local ok, item = pcall(QuestieFlightItem)
		if ok and item and item.func then
			pcall(item.func)
		else
			cfg[QFM] = not cfg[QFM] -- sem o menu: só a opção (vale no próximo /reload)
		end
	end
	return true
end

-- o jogo e o Questie criam os ícones depois do nosso Refresh (às vezes centenas):
-- junta tudo e passa uma vez só no quadro seguinte
local hidePending
function Map.HideGameFlightsSoon()
	if hidePending then return end
	hidePending = true
	C_Timer.After(0, function()
		hidePending = nil
		Map.HideGameFlights()
	end)
end

------------------------------------------------------------------------
-- Ícones (só desenho)
------------------------------------------------------------------------
local pins, pool = {}, {}
local hovered

local function Canvas() return WorldMapFrame and WorldMapFrame:GetCanvas() end

-- p.ox/p.oy: pequeno afastamento (em pontos do mapa) quando ícones se encostam
local function Place(p)
	local canvas = Canvas()
	local s = p:GetScale()
	local x = canvas:GetWidth() * p.data[3] / 100 + (p.ox or 0)
	local y = canvas:GetHeight() * p.data[4] / 100 + (p.oy or 0)
	p:ClearAllPoints()
	p:SetPoint("CENTER", canvas, "TOPLEFT", x / s, -y / s)
end

-- Camada dos nossos ícones: a do mapa, no nível dos "pontos de área" do
-- próprio jogo, que fica ABAIXO dos ícones de missão (do jogo e do Questie,
-- que começa no 2016). Assim a missão escolhida sempre fica por cima.
local function PinLevel()
	local lvl = 2010
	pcall(function()
		local m = WorldMapFrame:GetPinFrameLevelsManager()
		local v = m and m:GetValidFrameLevel("PIN_FRAME_LEVEL_AREA_POI")
		if type(v) == "number" then lvl = v end
	end)
	return math.min(lvl, 2014)
end

local function NewPin()
	local canvas = Canvas()
	local p = CreateFrame("Frame", nil, canvas)
	p:SetFrameStrata((canvas and canvas.GetFrameStrata and canvas:GetFrameStrata()) or "HIGH")
	p:SetFrameLevel(PinLevel())
	p.tioPin = true
	-- sombra suave atrás (contraste em qualquer terreno) e brilho ao passar o mouse
	p.shadow = p:CreateTexture(nil, "BACKGROUND")
	p.shadow:SetTexture(CIRCLE)
	p.shadow:SetVertexColor(0, 0, 0, 0.3)
	p.shadow:SetPoint("CENTER")
	p.glow = p:CreateTexture(nil, "BORDER")
	p.glow:SetTexture(CIRCLE)
	p.glow:SetBlendMode("ADD")
	p.glow:SetPoint("CENTER")
	p.icon = p:CreateTexture(nil, "ARTWORK")
	p.icon:SetAllPoints()
	-- recorte redondo (para ícones quadrados, como o do anjo)
	p.mask = p:CreateMaskTexture()
	p.mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	p.mask:SetAllPoints(p.icon)
	p.label = p:CreateFontString(nil, "OVERLAY")
	p.label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
	p.label:SetPoint("TOP", p, "BOTTOM", 0, 0)
	return p
end

local function Paint(p, lit)
	local st = STYLE[Kind(p.data)]
	local c = st.color
	-- brilho: forte ao passar o mouse; um leve sempre aceso nos que pedem (barco)
	-- (ao passar o mouse: um brilho pequeno, quase todo atrás do ícone, só a borda
	-- aparece; redondos pequenos ganham um anel um pouco maior)
	local glow = lit and 0.45 or st.halo
	p.glow:SetShown(glow and true or false)
	if glow then
		p.glow:SetBlendMode(lit and "ADD" or "BLEND")
		local k = lit and (st.glowK or 0.85) or 1.0
		p.glow:SetSize(st.size * k, st.size * k)
		p.glow:SetVertexColor(c[1], c[2], c[3], glow)
	end
	local t = p.tint or { 1, 1, 1 } -- cores originais do jogo (a seta é verde)
	p.icon:SetVertexColor(t[1], t[2], t[3], 1)
	local lc = lit and C.white or c
	p.label:SetTextColor(lc[1], lc[2], lc[3])
	p:SetScale(p.base * (lit and 1.1 or 1))
	Place(p)
end

-- nome curto do destino: o nome do mapa no idioma do jogo
local function DestName(e)
	if Kind(e) == "exit" then return Name(e) end
	local link = Link(e)
	local info = link and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(link)
	return info and info.name or Name(e)
end

local function Setup(p, e, scale)
	p.data = e
	p.base = scale
	local kind = Kind(e)
	local st = STYLE[kind]
	p:SetSize(st.size, st.size)
	p.shadow:SetShown(not st.arrow)
	p.glow:SetSize(st.size * 1.3, st.size * 1.3)
	local file = FileOf(st)
	local ff = st.factionFile and st.factionFile[e[2]]
	if ff and HasFile(ff) then file = ff end
	if st.atlasFirst and AtlasOf(st) then file = nil end
	local round = file and true or false
	-- redondo: borda fina escura; os outros: só uma sombra leve no meio
	if round then
		p.shadow:SetSize(st.size + 3, st.size + 3)
		p.shadow:SetVertexColor(0, 0, 0, 0.75)
	else
		p.shadow:SetSize(st.size * 0.7, st.size * 0.7)
		p.shadow:SetVertexColor(0, 0, 0, 0.3)
	end
	if round ~= (p.masked or false) then
		if round then p.icon:AddMaskTexture(p.mask) else p.icon:RemoveMaskTexture(p.mask) end
		p.masked = round
	end
	p.tint = nil
	if file then
		p.icon:SetTexture(file)
		p.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	else
		local atlas = FACTION_ATLAS[kind] and FACTION_ATLAS[kind][e[2]]
		if not (atlas and HasAtlas(atlas)) then atlas = AtlasOf(st) end
		if atlas then
			p.icon:SetAtlas(atlas)
			p.tint = st.tint
		else
			p.icon:SetTexture(CIRCLE)
			p.icon:SetTexCoord(0, 1, 0, 1)
		end
	end
	p.icon:SetRotation(st.arrow and (e[11] or 0) or 0)
	local showLabel = st.label and D().labels and (kind == "exit" or Link(e) ~= nil)
	p.label:SetShown(showLabel and true or false)
	if showLabel then p.label:SetText(DestName(e)) end
	Paint(p, false)
end

local function PinScale()
	local cs = WorldMapFrame:GetCanvasScale() or 1
	return (D().size / 100) / cs
end

------------------------------------------------------------------------
-- Arrumação: ícones grudados se afastam um pouco e cada nome vai para o lado
-- livre (embaixo, em cima, à direita ou à esquerda). Tudo em pontos do mapa.
------------------------------------------------------------------------
local LABEL_SIDES = {
	{ "TOP", "BOTTOM", 0, 0 },    -- embaixo
	{ "BOTTOM", "TOP", 0, 0 },    -- em cima
	{ "LEFT", "RIGHT", 2, 0 },    -- à direita
	{ "RIGHT", "LEFT", -2, 0 },   -- à esquerda
}

local function Center(p)
	local canvas = Canvas()
	return canvas:GetWidth() * p.data[3] / 100 + (p.ox or 0), canvas:GetHeight() * p.data[4] / 100 + (p.oy or 0)
end

local function Spread()
	for _, p in ipairs(pins) do p.ox, p.oy = 0, 0 end
	for _ = 1, 4 do
		for i = 1, #pins do
			for j = i + 1, #pins do
				local a, b = pins[i], pins[j]
				local ax, ay = Center(a)
				local bx, by = Center(b)
				local need = (a:GetWidth() + b:GetWidth()) / 2 * a.base * 0.85
				local dx, dy = bx - ax, by - ay
				local d = math.sqrt(dx * dx + dy * dy)
				if d < need then
					if d < 0.01 then dx, dy, d = 1, 0, 1 end -- no mesmo ponto: lado a lado
					local push = (need - d) / 2
					local ux, uy = dx / d, dy / d
					a.ox, a.oy = a.ox - ux * push, a.oy - uy * push
					b.ox, b.oy = b.ox + ux * push, b.oy + uy * push
				end
			end
		end
	end
end

-- retângulo (esq, cima, dir, baixo) do nome num dos lados
local function LabelRect(p, side)
	local cx, cy = Center(p)
	local k = p.base
	local w, h = p.label:GetStringWidth() * k, 12 * k
	local r = p:GetWidth() / 2 * k
	if side == 1 then return cx - w / 2, cy + r, cx + w / 2, cy + r + h end
	if side == 2 then return cx - w / 2, cy - r - h, cx + w / 2, cy - r end
	if side == 3 then return cx + r + 2 * k, cy - h / 2, cx + r + 2 * k + w, cy + h / 2 end
	return cx - r - 2 * k - w, cy - h / 2, cx - r - 2 * k, cy + h / 2
end

local function Overlap(a, b)
	local w = math.min(a[3], b[3]) - math.max(a[1], b[1])
	local h = math.min(a[4], b[4]) - math.max(a[2], b[2])
	if w <= 0 or h <= 0 then return 0 end
	return w * h
end

Map.LabelRect = LabelRect -- (para os testes)

-- quanto o nome sai para fora do mapa (pedaço cortado pela borda)
local function Outside(box, W, H)
	local w, h = box[3] - box[1], box[4] - box[2]
	local inW = math.max(0, math.min(box[3], W) - math.max(box[1], 0))
	local inH = math.max(0, math.min(box[4], H) - math.max(box[2], 0))
	return w * h - inW * inH
end

-- empurra o retângulo para dentro do mapa; devolve o deslocamento
local function Inside(box, W, H)
	local dx, dy = 0, 0
	if box[1] < 0 then dx = -box[1] elseif box[3] > W then dx = W - box[3] end
	if box[2] < 0 then dy = -box[2] elseif box[4] > H then dy = H - box[4] end
	return dx, dy
end

local function Layout()
	Spread()
	local canvas = Canvas()
	local W, H = canvas:GetWidth(), canvas:GetHeight()
	local taken = {}
	for _, p in ipairs(pins) do
		local cx, cy = Center(p)
		local r = p:GetWidth() / 2 * p.base
		taken[#taken + 1] = { cx - r, cy - r, cx + r, cy + r }
	end
	for _, p in ipairs(pins) do
		if p.label:IsShown() then
			local best, bestHit, bestBox
			for side = 1, #LABEL_SIDES do
				local box = { LabelRect(p, side) }
				-- cortado pela borda pesa muito mais que encostar em outro ícone
				local hit = Outside(box, W, H) * 20
				for _, t in ipairs(taken) do hit = hit + Overlap(box, t) end
				if not bestHit or hit < bestHit then best, bestHit, bestBox = side, hit, box end
				if hit == 0 then break end
			end
			-- se ainda sobrar um pedaço para fora, desliza o nome para dentro
			local dx, dy = Inside(bestBox, W, H)
			local k = p.base
			local sd = LABEL_SIDES[best]
			p.label:ClearAllPoints()
			p.label:SetPoint(sd[1], p, sd[2], sd[3] + dx / k, sd[4] - dy / k)
			p.labelSide = best
			taken[#taken + 1] = { bestBox[1] + dx, bestBox[2] + dy, bestBox[3] + dx, bestBox[4] + dy }
		end
	end
	for _, p in ipairs(pins) do Place(p) end
end

local tip
local function HideTip()
	local p = hovered
	hovered = nil
	if p then Paint(p, false) end
	if tip then tip:Hide() end
end

function Map.Rescale()
	if not WorldMapFrame then return end
	local s = PinScale()
	for _, p in ipairs(pins) do
		p.base = s
		Paint(p, p == hovered)
	end
	Layout()
	if Map.UpdateGatherPins then pcall(Map.UpdateGatherPins) end
	if Map.GuideDraw then pcall(Map.GuideDraw) end
end

function Map.Refresh()
	HideTip()
	for _, p in ipairs(pins) do
		p:Hide()
		pool[#pool + 1] = p
	end
	wipe(pins)
	if not (WorldMapFrame and Active()) then return end
	local list = NS.MapData and NS.MapData[WorldMapFrame:GetMapID()]
	if not list then return end
	local s = PinScale()
	for _, e in ipairs(list) do
		if Visible(e) then
			local p = table.remove(pool) or NewPin()
			Setup(p, e, s)
			p:Show()
			pins[#pins + 1] = p
		end
	end
	Layout()
end
local refreshIcons = Map.Refresh
function Map.Refresh()
	refreshIcons()
	Map.QuestieFlights()
	Map.HideGameFlights()
	if Map.Reveal then Map.Reveal() end
end

------------------------------------------------------------------------
-- Mapa inteiro: as partes onde você ainda não foi também aparecem, só que
-- mais escuras. O jogo desenha as partes exploradas num "pino" do mapa; o
-- Engenhoca põe, nesse mesmo pino, as que faltam (lista em MapData.lua).
------------------------------------------------------------------------
local revealOf = {}   -- pino do jogo -> { tex = {texturas}, n = quantas em uso }
local revealHooked = {}

function Map.LeatrixReveal()
	return NS.IsLoaded("Leatrix_Maps") and type(LeaMapsDB) == "table" and LeaMapsDB.RevealMap == "On"
end

local function RevealOn()
	return NS.db and D().enabled and D().reveal and not Map.LeatrixReveal()
end

local function ClearReveal(pin)
	local r = revealOf[pin]
	if not r then return end
	for i = 1, r.n do
		r.tex[i]:Hide()
		r.tex[i]:SetTexture(nil)
	end
	r.n = 0
end

local function NextTex(pin)
	local r = revealOf[pin]
	if not r then
		r = { tex = {}, n = 0 }
		revealOf[pin] = r
	end
	r.n = r.n + 1
	local t = r.tex[r.n]
	if not t then
		t = pin:CreateTexture(nil, "ARTWORK", nil, -1)
		r.tex[r.n] = t
	end
	return t
end

-- tamanho em pixels do pedaço i (de "count") e do arquivo que o contém
-- (arquivos têm lado potência de 2, mínimo 16)
local function Piece(total, tile, i, count)
	if i < count then return tile, tile end
	local px = total % tile
	if px == 0 then px = tile end
	local file = 16
	while file < px do file = file * 2 end
	return px, file
end

Map.revealCount = 0 -- (diagnóstico) quantas partes desenhou no último mapa

local function DrawReveal(pin)
	ClearReveal(pin)
	Map.revealCount = 0
	if not RevealOn() then return end
	local map = pin.GetMap and pin:GetMap()
	local mapID = map and map:GetMapID()
	if not (mapID and C_Map.GetMapArtID) then return end
	local zone = NS.RevealData and NS.RevealData[C_Map.GetMapArtID(mapID)]
	if not zone then return end
	-- partes já exploradas (o jogo já desenha)
	local seen = {}
	local explored = C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures(mapID)
	for _, t in ipairs(explored or {}) do
		seen[t.textureWidth .. ":" .. t.textureHeight .. ":" .. t.offsetX .. ":" .. t.offsetY] = true
	end
	local layer = 1
	local box = map.GetCanvasContainer and map:GetCanvasContainer()
	-- (logo ao entrar no jogo o mapa ainda não tem os níveis de zoom: daria erro)
	if box and box.GetCurrentLayerIndex and box.zoomLevels then layer = box:GetCurrentLayerIndex() or 1 end
	local layers = C_Map.GetMapArtLayers(mapID)
	local info = layers and layers[layer]
	if not info then return end
	local tw, th = info.tileWidth, info.tileHeight
	local v = 1 - D().darkness / 100 -- quanto mais escuro, menor
	for key, files in pairs(zone) do
		if not seen[key] then
			local w, h, x, y = strsplit(":", key)
			w, h, x, y = tonumber(w), tonumber(h), tonumber(x), tonumber(y)
			local ids = { strsplit(",", files) }
			local cols, rows = math.ceil(w / tw), math.ceil(h / th)
			for row = 1, rows do
				local ph, fh = Piece(h, th, row, rows)
				for col = 1, cols do
					local pw, fw = Piece(w, tw, col, cols)
					local t = NextTex(pin)
					t:SetSize(pw, ph)
					t:SetTexCoord(0, pw / fw, 0, ph / fh)
					t:ClearAllPoints()
					t:SetPoint("TOPLEFT", pin, "TOPLEFT", x + tw * (col - 1), -(y + th * (row - 1)))
					t:SetTexture(tonumber(ids[(row - 1) * cols + col]), nil, nil, "TRILINEAR")
					t:SetVertexColor(v, v, v, 1)
					t:Show()
					Map.revealCount = Map.revealCount + 1
				end
			end
		end
	end
end

function Map.Reveal()
	if not (WorldMapFrame and WorldMapFrame.EnumeratePinsByTemplate) then return end
	local iter, st, ctl = WorldMapFrame:EnumeratePinsByTemplate("MapExplorationPinTemplate")
	if not iter then return end
	for pin in iter, st, ctl do
		if not revealHooked[pin] then
			revealHooked[pin] = true
			-- o jogo redesenha as partes exploradas: redesenha as que faltam junto
			if pin.RefreshOverlays then hooksecurefunc(pin, "RefreshOverlays", DrawReveal) end
			if pin.RemoveAllData then hooksecurefunc(pin, "RemoveAllData", ClearReveal) end
		end
		DrawReveal(pin)
	end
end

------------------------------------------------------------------------
-- Passar o mouse e clicar
------------------------------------------------------------------------
local function LevelText(e)
	local lo, hi = e[9], e[10]
	if not hi then return nil end
	local txt = (lo and lo ~= hi) and L.TT_LEVELS:format(lo, hi) or L.TT_LEVEL:format(hi)
	-- cor pela dificuldade para o seu nível (verde fácil ... vermelho difícil)
	local c = GetQuestDifficultyColor and GetQuestDifficultyColor(math.floor(((lo or hi) + hi) / 2))
	if c then return txt, c.r, c.g, c.b end
	return txt, 1, 1, 1
end

------------------------------------------------------------------------
-- Dungeon Journal (addon ForeverDungeonJournal): clicar numa masmorra ou
-- raide abre a página dela, se o addon estiver ligado.
------------------------------------------------------------------------
local JOURNAL_KIND = { dungeon = true, raid = true, dunraid = true }
local journalKey = {} -- nome -> página do journal (false = não tem)

local function Journal()
	local fdj = _G.ForeverDungeonJournal_NS
	if NS.IsLoaded("ForeverDungeonJournal") and type(fdj) == "table" and type(fdj.DB) == "table"
		and type(fdj.OpenBossPage) == "function" then
		return fdj
	end
end

-- "The Hall of Thanes" / "Dire Maul (East)" -> "hallofthanes" / "diremauleast"
local function Bare(x)
	return (x:lower():gsub("^the%s+", ""):gsub("[%s%p]", ""))
end

-- página do journal para o nome do mapa (nome em inglês, como o journal usa)
local function JournalPage(e)
	local fdj = JOURNAL_KIND[Kind(e)] and Journal()
	local name = fdj and e[5]
	if type(name) ~= "string" then return nil end
	if journalKey[name] ~= nil then return journalKey[name] or nil end
	local found
	if fdj.DB[name] then found = name end
	local want = Bare(name)
	local short = Bare((name:gsub("%s*%b()", ""))) -- sem "(Main Gate)"
	local first -- (masmorra com alas: a primeira em ordem alfabética)
	for key in pairs(fdj.DB) do
		if found then break end
		if type(key) == "string" then
			local b = Bare(key)
			if b == want then found = key
			elseif b:sub(1, #short) == short and (not first or key < first) then first = key end
		end
	end
	-- apelidos do próprio journal (ex.: "Temple of Atal'Hakkar" -> "Sunken Temple")
	if not found and type(fdj.DUNGEON_SEARCH_ALIASES) == "table" then
		for key, list in pairs(fdj.DUNGEON_SEARCH_ALIASES) do
			if fdj.DB[key] and type(list) == "table" then
				for _, a in ipairs(list) do
					if type(a) == "string" and Bare(a) == want then found = key break end
				end
			end
			if found then break end
		end
	end
	found = found or first
	journalKey[name] = found or false
	return found
end
Map.JournalPage = JournalPage -- (para os testes)

-- Encaixa o Journal colado ao mapa (direita; sem espaço, esquerda). Só quando
-- aberto pelo mapa: ao fechar o Journal ele volta para onde estava (se você o
-- arrastar, fica onde você soltar).
local docked -- pontos originais do Journal enquanto está encaixado
local dockHooked

local function SavePoints(f)
	local t = {}
	for i = 1, f:GetNumPoints() do t[i] = { f:GetPoint(i) } end
	return t
end

local function Undock(f)
	if not docked then return end
	local pts = docked
	docked = nil
	if #pts == 0 then return end
	f:ClearAllPoints()
	for _, pt in ipairs(pts) do f:SetPoint(unpack(pt)) end
end

-- devolve true se coube ao lado do mapa
local function Dock(f)
	local map = WorldMapFrame
	if not (map:IsShown() and map:GetRight() and f:GetWidth()) then return false end
	if map.IsMaximized and map:IsMaximized() then return false end
	local ms, fs, us = map:GetEffectiveScale(), f:GetEffectiveScale(), UIParent:GetEffectiveScale()
	local screen = UIParent:GetRight() * us
	local left, right, top = map:GetLeft() * ms, map:GetRight() * ms, map:GetTop() * ms
	local w, gap = f:GetWidth() * fs, 4 * us
	local x
	if right + gap + w <= screen then x = right + gap
	elseif left - gap - w >= 0 then x = left - gap - w
	else return false end
	if not dockHooked then
		dockHooked = true
		f:HookScript("OnHide", function(self) Undock(self) end)
		f:HookScript("OnDragStop", function() docked = nil end)
	end
	if not docked then docked = SavePoints(f) end
	f:ClearAllPoints()
	f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / fs, top / fs)
	return true
end

local function OpenJournal(page)
	local fdj = Journal()
	if not fdj then return end
	local f = _G.ForeverDungeonJournalFrame
	if fdj.ToggleJournal and not (f and f:IsShown()) then pcall(fdj.ToggleJournal) end
	pcall(fdj.OpenBossPage, page, 1)
	f = _G.ForeverDungeonJournalFrame
	-- ao lado do mapa; sem espaço (mapa em tela cheia), fecha o mapa
	local ok, fits = pcall(Dock, f)
	if not (f and ok and fits) and WorldMapFrame:IsShown() and HideUIPanel then HideUIPanel(WorldMapFrame) end
end

-- under: a dica de outro addon/do jogo já aberta no mesmo lugar (a nossa vai embaixo dela)
local function ShowTip(p, under)
	if not tip then
		tip = CreateFrame("GameTooltip", "EngenhocaMapTip", UIParent, "GameTooltipTemplate")
		tip:SetFrameStrata("TOOLTIP")
	end
	local e = p.data
	local st = STYLE[Kind(e)]
	local c = st.color
	tip.under = under
	if under then
		tip:SetOwner(p, "ANCHOR_NONE")
		tip:ClearAllPoints()
		tip:SetPoint("TOPLEFT", GameTooltip, "BOTTOMLEFT", 0, -2)
	else
		tip:SetOwner(p, "ANCHOR_RIGHT")
	end
	tip:AddLine(Name(e), c[1], c[2], c[3])
	tip:AddLine(L[st.kind], 0.8, 0.8, 0.8)
	local lv, r, g, b = LevelText(e)
	if lv then tip:AddLine(lv, r, g, b) end
	-- observação (ex.: "Norte"), sem repetir o tipo ("Masmorra")
	local note = Note(e)
	if note and note ~= L.TT_DUNGEON and note ~= L.TT_RAID then tip:AddLine(note, 1, 1, 1, true) end
	if Link(e) then tip:AddLine(L.TT_OPEN_MAP, C.muted[1], C.muted[2], C.muted[3])
	elseif JournalPage(e) then tip:AddLine(L.TT_OPEN_JOURNAL, C.muted[1], C.muted[2], C.muted[3]) end
	if NS.Travel then tip:AddLine(L.TR_HINT, C.muted[1], C.muted[2], C.muted[3]) end
	tip:Show()
end

-- ícone embaixo do cursor (o mais perto, dentro do tamanho dele)
local function PinAt(mx, my)
	local canvas = Canvas()
	local w, h = canvas:GetWidth(), canvas:GetHeight()
	local best, bestD
	for _, p in ipairs(pins) do
		local cx, cy = Center(p)
		local dx = cx - mx * w
		local dy = cy - my * h
		local d = dx * dx + dy * dy
		local r = p:GetWidth() * p.base * 0.6
		if d <= r * r and (not bestD or d < bestD) then best, bestD = p, d end
	end
	return best
end

-- o X do Diário de Masmorras (ForeverDungeonJournal) embaixo do mouse?
local function IsFDJ(f) return type(f) == "table" and rawget(f, "_fdjKey") ~= nil end
local function FocusFDJ()
	local ok, f
	if GetMouseFoci then
		local t
		ok, t = pcall(GetMouseFoci)
		f = ok and type(t) == "table" and t[1] or nil
	elseif GetMouseFocus then
		ok, f = pcall(GetMouseFocus)
	end
	return IsFDJ(f)
end
Map.FocusFDJ = FocusFDJ

-- outra dica aberta no mapa agora: "fdj" (o X do Diário: as nossas linhas vão
-- nela) ou o dono dela (a nossa vai embaixo, para não ficar uma por cima da outra)
local function OtherTip()
	local gt = GameTooltip
	if not (gt and gt:IsShown() and gt.GetOwner) then return nil end
	local o = gt:GetOwner()
	if type(o) ~= "table" or o == tip or o == UIParent or o == WorldMapFrame then return nil end
	if IsFDJ(o) then return "fdj" end
	return o
end

local function Hover()
	if not (WorldMapFrame:IsShown() and #pins > 0 and WorldMapFrame.ScrollContainer:IsMouseOver()) then
		if hovered then HideTip() end
		return
	end
	local mx, my = WorldMapFrame:GetNormalizedCursorPosition()
	local p = mx and PinAt(mx, my)
	if p ~= hovered then
		HideTip()
		if p then
			hovered = p
			Paint(p, true)
		end
	end
	if not (hovered and hovered.data) then return end
	local o = OtherTip()
	if o == "fdj" then
		if tip and tip:IsShown() then tip:Hide() end
	elseif o then
		if not (tip and tip:IsShown() and tip.under == o) then ShowTip(hovered, o) end
	elseif not (tip and tip:IsShown() and not tip.under) then
		ShowTip(hovered)
	end
end

-- nível do ícone embaixo do mouse (para a dica do X do Diário de Masmorras)
function Map.CursorPinLevel()
	if not (WorldMapFrame and WorldMapFrame:IsShown() and #pins > 0) then return nil end
	local mx, my = WorldMapFrame:GetNormalizedCursorPosition()
	local p = mx and PinAt(mx, my)
	if p and p.data then return LevelText(p.data) end
end

local function Click()
	local p = hovered
	if not p or InCombatLockdown() then return end
	-- em cima do X do Diário de Masmorras: quem cuida do clique é o próprio X
	-- (Shift = só a seta, sem abrir o mapa da masmorra)
	if FocusFDJ() then return end
	-- Shift+clique: caminho até aqui (a pé, voos que você conhece, barcos)
	if IsShiftKeyDown and IsShiftKeyDown() and NS.Travel and NS.Travel.Go then
		local e = p.data
		HideTip()
		NS.Travel:Go({ map = WorldMapFrame:GetMapID(), x = e[3] / 100, y = e[4] / 100, label = Name(e) }, Kind(e))
		return
	end
	if Link(p.data) and C_Map.OpenWorldMap then
		C_Map.OpenWorldMap(Link(p.data))
		return
	end
	local page = JournalPage(p.data)
	if page then
		HideTip()
		OpenJournal(page)
	end
end

------------------------------------------------------------------------
-- Zonas: nível e pesca. O cliente do Forever não traz o nível das zonas
-- (UiMap/AreaTable sem ContentTuning), então a lista é nossa.
-- [mapa] = { nível mín., nível máx., pesca (perícia da zona) }
-- Pesca: com a perícia da zona você já pega; sem peixe escapar = zona + 95.
------------------------------------------------------------------------
local ZONES = {
	-- Reinos do Leste
	[1426] = { 1, 10, -70 }, [1429] = { 1, 10, -70 }, [1420] = { 1, 10, -70 },
	[1432] = { 10, 20, -20 }, [1436] = { 10, 20, -20 }, [1421] = { 10, 20, -20 },
	[1433] = { 15, 25, 55 }, [1431] = { 18, 30, 55 }, [1437] = { 20, 30, 55 }, [1424] = { 20, 30, 55 },
	[1416] = { 30, 40, 130 }, [1417] = { 30, 40, 130 }, [1434] = { 30, 45, 130 }, [1435] = { 35, 45, 130 },
	[1418] = { 35, 45 }, [1425] = { 40, 50, 205 }, [1427] = { 43, 50 }, [1419] = { 45, 55 },
	[1428] = { 50, 58, 330 }, [1422] = { 51, 58, 205 }, [1423] = { 53, 60, 330 }, [1430] = { 55, 60, 330 },
	-- Kalimdor
	[1411] = { 1, 10, -70 }, [1412] = { 1, 10, -70 }, [1438] = { 1, 10, -70 },
	[1439] = { 10, 20, -20 }, [1413] = { 10, 25, -20 }, [1442] = { 15, 27, 55 }, [1440] = { 18, 30, 55 },
	[1441] = { 25, 35, 130 }, [1443] = { 30, 40, 130 }, [1445] = { 35, 45, 130 },
	[1444] = { 40, 50, 205 }, [1446] = { 40, 50, 205 }, [1447] = { 45, 55, 205 }, [1448] = { 48, 55, 205 },
	[1449] = { 48, 55, 205 }, [1450] = { nil, nil, 205 }, [1452] = { 53, 60, 330 }, [1451] = { 55, 60, 330 },
	-- cidades (só pesca)
	[1453] = { nil, nil, -20 }, [1455] = { nil, nil, -20 }, [1458] = { nil, nil, -20 },
	[1454] = { nil, nil, -20 }, [1456] = { nil, nil, -20 }, [1457] = { nil, nil, -20 },
	-- zonas novas do WoW Forever
	[2482] = { 55, 60, 330 }, -- Monte Hyjal
	[2521] = { 1, 12, -70 },  -- Ilha de Zefras
	[2548] = { 35, 45, 130 }, -- Sendas do Rio
	[2652] = { 35, 45, 130 }, -- Shen'dralas
}
Map.ZONES = ZONES

-- nível (mín., máx.) e pesca (pega com, sem escapar com) de um mapa
function Map.ZoneInfo(map)
	local z = ZONES[map]
	if not z then return nil end
	local fish = z[3]
	return z[1], z[2], fish and math.max(1, fish) or nil, fish and math.max(1, fish + 95) or nil
end

-- continente de um mapa (sobe pelos pais até o tipo "continente")
local function ContinentOf(map)
	local guard = 0
	while map and guard < 8 do
		local ok, info = pcall(C_Map.GetMapInfo, map)
		if not (ok and info) then return nil end
		if info.mapType == 2 then return map end
		map = info.parentMapID
		guard = guard + 1
	end
end
Map.ContinentOf = ContinentOf

local function PlayerContinent()
	if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
	local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
	return ok and m and ContinentOf(m) or nil
end

-- zonas boas para uma faixa de nível (ex.: couro pesado = bichos 25-40): as do
-- seu continente primeiro, depois as que mais se encaixam na faixa
function Map.ZonesFor(lo, hi, max)
	local here = PlayerContinent()
	local mid = (lo + hi) / 2
	local list = {}
	for map, z in pairs(ZONES) do
		if z[1] and z[2] >= lo and z[1] <= hi then
			local fit = math.abs((z[1] + z[2]) / 2 - mid)
			local same = here and ContinentOf(map) == here
			list[#list + 1] = { map = map, fit = fit + (same and 0 or 100) }
		end
	end
	table.sort(list, function(a, b) if a.fit ~= b.fit then return a.fit < b.fit end return a.map < b.map end)
	local out = {}
	for i = 1, math.min(max or 3, #list) do out[i] = list[i].map end
	return out
end

function Map.ZoneName(map)
	local ok, info = pcall(C_Map.GetMapInfo, map)
	return ok and info and info.name or ("#" .. tostring(map))
end

-- sua perícia em pesca (ou nil)
local function FishingSkill()
	if not (GetProfessions and GetProfessionInfo) then return nil end
	local ok, _, _, _, fishing = pcall(GetProfessions)
	if not (ok and fishing) then return nil end
	local okI, _, _, rank, maxRank = pcall(GetProfessionInfo, fishing)
	if not okI then return nil end
	return tonumber(rank), tonumber(maxRank)
end

-- linhas da dica de uma zona (nível, pesca e o que farmar ali para as suas profissões)
function Map.ZoneTip(tt, map)
	local lo, hi, fish, clean = Map.ZoneInfo(map)
	tt:AddLine(Map.ZoneName(map), C.gold[1], C.gold[2], C.gold[3])
	if lo and hi then
		local txt = lo ~= hi and L.TT_LEVELS:format(lo, hi) or L.TT_LEVEL:format(hi)
		local c = GetQuestDifficultyColor and GetQuestDifficultyColor(math.floor((lo + hi) / 2))
		if c then tt:AddLine(txt, c.r, c.g, c.b) else tt:AddLine(txt, 1, 1, 1) end
	end
	if fish then
		local mine, cap = FishingSkill()
		local r, g, b = 0.85, 0.85, 0.85
		if mine then
			if mine >= clean then r, g, b = C.on[1], C.on[2], C.on[3]
			elseif mine >= fish then r, g, b = 1, 0.82, 0.2
			else r, g, b = C.enemy[1], C.enemy[2], C.enemy[3] end
		end
		tt:AddLine(string.format(L.MAP_FISH, fish, clean), 0.9, 0.9, 0.9)
		tt:AddLine(mine and string.format(L.MAP_FISH_MINE, mine) or L.MAP_FISH_NONE, r, g, b)
		-- até onde sobe aqui: na pesca a zona não tem teto (só decide se o peixe foge);
		-- o teto é o nível de Pesca que você aprendeu
		if mine and mine >= fish then
			if cap and mine >= cap then
				tt:AddLine(string.format(L.MAP_FISH_CAP, cap), 1, 0.82, 0.2, true)
			elseif mine >= clean then
				tt:AddLine(string.format(L.MAP_FISH_UPTO, cap or 300), C.on[1], C.on[2], C.on[3], true)
			else
				tt:AddLine(string.format(L.MAP_FISH_UPTO_ESC, cap or 300, clean), 1, 0.82, 0.2, true)
			end
			tt:AddLine(L.MAP_FISH_WHY, 0.6, 0.6, 0.6, true)
		end
	end
	local PR = NS.Prof
	local okF, farm = false, nil
	if PR and PR.FarmHere then okF, farm = pcall(PR.FarmHere, map) end
	if okF and type(farm) == "table" and #farm > 0 then
		tt:AddLine(" ")
		tt:AddLine(L.MAP_FARM, C.gold[1], C.gold[2], C.gold[3])
		for i = 1, math.min(5, #farm) do
			local f = farm[i]
			tt:AddDoubleLine("  " .. f.name .. "  |cff9a8f7ax" .. math.ceil(f.left) .. "|r",
				(f.profs ~= "" and (f.profs .. " · ") or "") .. f.how, 1, 1, 1, C.muted[1], C.muted[2], C.muted[3])
		end
	else
		farm = nil
	end
	return lo ~= nil or fish ~= nil or farm ~= nil
end

-- No mapa de uma zona: nível e pesca na barra do topo (mouse em cima = detalhes).
-- (No continente, a linha fica embaixo do nome da região: Map.AreaLine.)
local zbadge

local function Badge()
	if zbadge then return zbadge end
	local sc = WorldMapFrame.ScrollContainer
	local b = CreateFrame("Frame", "EngenhocaMapZone", WorldMapFrame)
	b:SetFrameLevel(sc:GetFrameLevel() + 50)
	b:SetSize(10, 22)
	b:SetPoint("BOTTOMLEFT", sc, "BOTTOMLEFT", 8, 8)
	UI.Box(b, C.line, { 0.05, 0.045, 0.04, 0.85 })
	b.text = UI.Label(b, "", "GameFontHighlightSmall", C.text)
	b.text:SetPoint("LEFT", 8, 0)
	b:EnableMouse(true)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
		Map.ZoneTip(GameTooltip, self.map)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	zbadge = b
	return b
end

-- o fim da trilha "Mundo › Reinos do Leste › Pantanal" na barra do topo
local function NavEnd()
	local nav = rawget(WorldMapFrame, "NavBar")
	if type(nav) ~= "table" or not nav.GetRight then return end
	local last, lastR
	local list = rawget(nav, "navList")
	for _, btn in ipairs(type(list) == "table" and list or {}) do
		local r = type(btn) == "table" and btn.IsShown and btn:IsShown() and btn:GetRight()
		if r and (not lastR or r > lastR) then last, lastR = btn, r end
	end
	return nav, last, lastR
end

-- na barra do topo, logo depois do nome da zona (não cobre nada do mapa);
-- se a trilha for comprida e não couber, no canto de baixo como antes
local function PlaceBadge(b)
	local sc = WorldMapFrame.ScrollContainer
	local nav, last, lastR = NavEnd()
	local navR = nav and nav:GetRight()
	b:ClearAllPoints()
	if last and navR and lastR + 10 + (b:GetWidth() or 0) <= navR - 4 then
		b:SetFrameLevel(math.max(nav:GetFrameLevel() or 0, sc:GetFrameLevel() or 0) + 50)
		b:SetPoint("LEFT", last, "RIGHT", 10, 0)
		b.onNav = true
	else
		b:SetFrameLevel(sc:GetFrameLevel() + 50)
		b:SetPoint("BOTTOMLEFT", sc, "BOTTOMLEFT", 8, 8)
		b.onNav = false
	end
end

function Map.UpdateBadge()
	if not (WorldMapFrame and WorldMapFrame.ScrollContainer) then return end
	local map = WorldMapFrame:GetMapID()
	local lo, hi, fish, clean = Map.ZoneInfo(map)
	if not (lo or fish) or (NS.db and (D().zoneInfo == false or D().enabled == false)) then
		if zbadge then zbadge:Hide() end
		return
	end
	local b = Badge()
	b.map = map
	local parts = {}
	if lo and hi then parts[#parts + 1] = string.format(L.MAP_LV_SHORT, lo, hi) end
	if fish then parts[#parts + 1] = string.format(L.MAP_FISH_TAG, fish) end
	b.text:SetText(table.concat(parts, "  ·  "))
	b:SetWidth(math.floor((b.text:GetStringWidth() or 100) + 16))
	PlaceBadge(b)
	b:Show()
	-- (a trilha do topo se arruma depois da troca de mapa: confere no próximo quadro)
	if C_Timer and C_Timer.After then
		C_Timer.After(0, function() if b:IsShown() then pcall(PlaceBadge, b) end end)
	end
end

Map.Hovered = function() return hovered end -- (para os testes)
Map.HideTip = function() HideTip() end

------------------------------------------------------------------------
-- Painel "Onde pegar" ao lado do mapa (botão redondo no canto do mapa).
-- Lista o que sobe agora (ou tudo): a coleta que você tem (esfolar, ervas,
-- minério, pesca) e os materiais da rota das suas profissões.
--  * mouse numa linha: mostra no mapa onde fica (zonas no continente; pontos
--    no mapa da zona)
--  * clique: deixa marcado no mapa; botão direito: levar até lá
-- Por cima do mapa, por padrão, só o que você marcou (e, se quiser, o nível e
-- a pesca de cada zona). O clique no mapa continua sendo do mapa.
------------------------------------------------------------------------
local co = { marks = {}, used = 0, tags = {}, tagsUsed = 0, off = 0 }
local CO_ICON = "Interface\\Icons\\INV_Misc_Map_01"
local FISH_ICON = "Interface\\Icons\\Trade_Fishing"
local G_W, G_ITEM, G_HEAD, G_NOTE = 270, 30, 20, 18
local LIT = { 1, 0.82, 0.3 }

local function GuideOn() return NS.db and D().guide == true and D().enabled ~= false end
Map.GuideOn = GuideOn

local function IsContinent(map)
	local ok, info = pcall(C_Map.GetMapInfo, map)
	return ok and info and info.mapType == 2
end
-- o mapa do mundo (os dois continentes juntos)
local function IsWorld(map)
	local ok, info = pcall(C_Map.GetMapInfo, map)
	return ok and info and info.mapType == 1
end

-- centro (0..1) de uma zona no mapa do continente
function Map.ZoneCenter(zone, cont)
	if not (C_Map and C_Map.GetMapRectOnMap) then return nil end
	local ok, x1, x2, y1, y2 = pcall(C_Map.GetMapRectOnMap, zone, cont)
	if ok and x1 and x2 and y1 and y2 and x2 > x1 then return (x1 + x2) / 2, (y1 + y2) / 2 end
end

local function MyLevel()
	local ok, lv = pcall(UnitLevel, "player")
	return ok and type(lv) == "number" and lv or 1
end
-- zona recomendada para o seu nível: você já entra (até 3 níveis abaixo do
-- começo dela) e ainda não passou do fim
local function ZoneRec(m)
	local lo, hi = Map.ZoneInfo(m)
	if not (lo and hi) then return false end
	local lv = MyLevel()
	return lo <= lv + 3 and hi >= lv
end
Map.ZoneRec = ZoneRec
-- zona do seu nível para cima
local function ZoneOK(m)
	local _, hi = Map.ZoneInfo(m)
	return not hi or hi >= MyLevel()
end
Map.ZoneOK = ZoneOK

local function LvText(m)
	local lo, hi = Map.ZoneInfo(m)
	if not (lo and hi) then return "" end
	local txt = lo ~= hi and (lo .. "-" .. hi) or tostring(hi)
	local c = GetQuestDifficultyColor and GetQuestDifficultyColor(math.floor((lo + hi) / 2))
	if c then return string.format("|cff%02x%02x%02x%s|r", c.r * 255, c.g * 255, c.b * 255, txt) end
	return txt
end

-- o continente do mapa aberto (zona: o dela; mundo: o seu)
local function ViewContinent(map)
	if not map then return nil end
	if IsContinent(map) then return map end
	return ContinentOf(map) or PlayerContinent()
end

------------------------------------------------------------------------
-- Coleta: sua perícia e o que dá para pegar
------------------------------------------------------------------------
local GATHER_KINDS = { "herb", "mine", "skin", "fish" }
local function GatherSkill(kind)
	if kind == "fish" then return FishingSkill() end
	local PR = NS.Prof
	local g = PR and PR.GATHER and PR.GATHER[kind]
	if not (g and GetProfessions and GetProfessionInfo) then return nil end
	local ok, p1, p2 = pcall(GetProfessions)
	if not ok then return nil end
	for _, i in ipairs({ p1 or false, p2 or false }) do
		if i then
			local okI, _, _, rank, _, _, _, line = pcall(GetProfessionInfo, i)
			if okI and line == g.line then return tonumber(rank) end
		end
	end
	return nil
end
Map.GatherSkill = GatherSkill

-- subir agora: o melhor (o de perícia mais alta que você já pega; couro: só os
-- comuns, que vêm de todo bicho do nível) e mais 2 que ainda dão perícia.
-- Tudo: a lista inteira (o que pede mais perícia que a sua fica em vermelho).
local SKIN_MAIN = { [2318] = true, [2319] = true, [4234] = true, [4304] = true, [8170] = true }
local function GatherPick(kind, S, all)
	local PR = NS.Prof
	local g = PR and PR.GATHER and PR.GATHER[kind]
	local list = g and g.list or {}
	if all or not S then return list end
	local best
	for _, e in ipairs(list) do
		if e[2] <= S and (kind ~= "skin" or SKIN_MAIN[e[1]]) and (not best or e[2] >= best[2]) then best = e end
	end
	local more = {}
	for _, e in ipairs(list) do
		if e ~= best and e[2] <= S and e[2] + 100 > S then more[#more + 1] = e end
	end
	table.sort(more, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
	local out = { best }
	for i = 1, math.min(2, #more) do out[#out + 1] = more[i] end
	return out
end
Map.GatherPick = GatherPick

-- pesca: as zonas do continente que a sua perícia pesca (todas, em "Tudo")
local function FishZones(cont, all)
	if not (C_Map and C_Map.GetMapChildrenInfo and cont) then return {} end
	local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
	local ok, kids = pcall(C_Map.GetMapChildrenInfo, cont, zoneType, false)
	if not (ok and type(kids) == "table") then return {} end
	local S = FishingSkill()
	local list = {}
	for _, k in ipairs(kids) do
		local lo, _, fish, clean = Map.ZoneInfo(k.mapID)
		-- (pesca não liga para o nível da zona: as de nível baixo são justamente as boas)
		if fish and (all or not S or fish <= S) then
			list[#list + 1] = { map = k.mapID, fish = fish, clean = clean, city = lo == nil,
				calm = S and clean and S >= clean or false, can = not S or fish <= S }
		end
	end
	-- primeiro onde nenhum peixe foge (todo lance conta), depois as que você pesca
	-- com fuga (a mais alta primeiro), as que ainda não pesca, e as cidades por último
	table.sort(list, function(a, b)
		if a.can ~= b.can then return a.can end
		if a.calm ~= b.calm then return a.calm end
		if a.city ~= b.city then return b.city end
		if a.fish ~= b.fish then if S then return a.fish > b.fish end return a.fish < b.fish end
		return a.map < b.map
	end)
	return list, S
end
Map.FishZones = FishZones

local function FishText(z, S)
	if not S then return string.format(L.MAP_FISH_SHORT, z.fish, z.clean or z.fish) end
	if S < z.fish then return "|cffff6a50" .. string.format(L.MAP_FISH_NEED, z.fish) .. "|r" end
	if z.clean and S >= z.clean then return "|cff70e070" .. string.format(L.MAP_FISH_CALM, z.fish) .. "|r" end
	-- (no Classic: pega se perícia - zona + 5 >= sorteio de 1 a 100)
	local esc = math.max(0, math.min(100, 100 - (S - z.fish + 5)))
	return "|cffffd060" .. string.format(L.MAP_FISH_ESC, z.fish, esc) .. "|r"
end

------------------------------------------------------------------------
-- Um material: zonas (as do seu nível primeiro) e como pega em cada uma
------------------------------------------------------------------------
local function ItemZones(id, cont)
	local PR = NS.Prof
	if not (PR and PR.Where) then return {}, nil end
	local okW, w = pcall(PR.Where, id)
	if not (okW and type(w) == "table") then return {}, nil end
	-- sem lugar certo (couro, tecido...): todas as zonas da faixa de nível
	local src = (w.byLevel and w.lo and w.hi) and Map.ZonesFor(w.lo, w.hi, 60) or w.zones or {}
	local up, low = {}, {}
	for _, m in ipairs(src) do
		if not cont or ContinentOf(m) == cont then table.insert(ZoneOK(m) and up or low, m) end
	end
	for _, m in ipairs(low) do up[#up + 1] = m end
	return up, w
end

local function HowIn(w, zone)
	if not w then return nil end
	if w.kind == "drop" or w.skinned then
		for _, n in ipairs(w.npcs or {}) do
			if n.map == zone then return n.name .. (n.rate and string.format("  %.1f%%", n.rate) or "") end
		end
	end
	if w.kind == "skin" or w.kind == "cloth" then return string.format(L["PROF_W_" .. w.kind], w.lo or 1, w.hi or 60) end
	if w.kind == "mine" or w.kind == "herb" then return L["PROF_W_" .. w.kind] end
	return nil
end

------------------------------------------------------------------------
-- As linhas do painel
-- { kind = "head"|"item"|"zone"|"note", key, text, sub, icon, right, ... }
------------------------------------------------------------------------
local function ItemRow(rows, id, cont, right, sec)
	local PR = NS.Prof
	local zones, w = ItemZones(id, cont)
	local sub
	if zones[1] then
		local how = HowIn(w, zones[1])
		sub = Map.ZoneName(zones[1]) .. "  " .. LvText(zones[1]) .. (how and ("  · " .. how) or "")
		if #zones > 1 then sub = sub .. "  · " .. string.format(L.MAP_CO_MORE, #zones - 1) end
	else
		sub = L.MAP_G_NOT_HERE
	end
	rows[#rows + 1] = { kind = "item", id = id, key = "i:" .. id, text = PR.ItemName(id), icon = PR.ItemIcon and PR.ItemIcon(id) or nil,
		right = right, sub = sub, sec = sec }
end

-- busca: sem maiúsculas e sem acento ("escama de dragao" acha "Escama de Dragão")
local DEACC = { ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["é"] = "e", ["ê"] = "e", ["í"] = "i", ["ó"] = "o",
	["ô"] = "o", ["õ"] = "o", ["ú"] = "u", ["ü"] = "u", ["ç"] = "c", ["ñ"] = "n", ["Á"] = "a", ["À"] = "a", ["Â"] = "a",
	["Ã"] = "a", ["É"] = "e", ["Ê"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ô"] = "o", ["Õ"] = "o", ["Ú"] = "u", ["Ç"] = "c" }
local function Fold(t)
	t = tostring(t or "")
	for k, v in pairs(DEACC) do t = t:gsub(k, v) end
	-- (só A-Z: o lower() do Lua pode estragar as letras com acento, dependendo do sistema)
	t = t:gsub("[A-Z]", string.lower)
	return (t:gsub("^%s+", ""):gsub("%s+$", ""))
end
Map.Fold = Fold
local G_FIND_MAX = 40
local folded = {} -- id -> nome sem acento (só os que o jogo já carregou)
local function FindItems(q)
	local PR, PD = NS.Prof, NS.ProfData
	local seen, out = {}, {}
	local function Try(id)
		if seen[id] then return end
		seen[id] = true
		local f = folded[id]
		if not f then
			local n = PR.ItemName(id)
			if n == "item " .. tostring(id) then return end -- (o jogo ainda não tem o nome: pede e volta depois)
			f = Fold(n)
			folded[id] = f
		end
		local at = f:find(q, 1, true)
		if at then out[#out + 1] = { id = id, f = f, at = at } end
	end
	for _, kind in ipairs(GATHER_KINDS) do
		local g = PR.GATHER and PR.GATHER[kind]
		for _, e in ipairs(g and g.list or {}) do Try(e[1]) end
	end
	for id in pairs(PD and PD.items or {}) do Try(id) end
	-- o nome começa com o que você digitou primeiro; depois em ordem alfabética
	table.sort(out, function(a, b)
		if (a.at == 1) ~= (b.at == 1) then return a.at == 1 end
		if a.f ~= b.f then return a.f < b.f end
		return a.id < b.id
	end)
	return out
end
Map.FindItems = FindItems

-- coleta no nível máximo: o que dá mais ouro, no mundo todo (esfolar: as zonas; ervas
-- e minérios: os que valem mais). Devolve "skin" | "item" e quando o preço foi visto;
-- nil = sem preço do leilão (fica a lista de sempre)
local function GoldRows(rows, kind, sec)
	local PR = NS.Prof
	if not (PR and PR.GatherMaxed and PR.GatherMaxed(kind)) then return nil end
	if kind == "skin" then
		local g = PR.SkinGold()
		for _, z in ipairs(g and g.list or {}) do
			rows[#rows + 1] = { kind = "skin", map = z.map, key = "k:" .. z.map, icon = PR.ItemIcon(z.icon), sec = sec,
				text = Map.ZoneName(z.map) .. "  " .. LvText(z.map), sub = PR.SkinSub(z), right = "|cff6fd36a~|r" .. PR.AboutMoney(z.v) }
		end
		if g and #g.list > 0 then return "skin", g.t end
	end
	local list, t = PR.GatherItems(kind)
	for _, e in ipairs(list) do ItemRow(rows, e.id, nil, PR.AboutMoney(e.v), sec) end
	if #list > 0 then return "item", t end
end

local RowFromKey -- (mais abaixo)
local function GuideRows(cont, here)
	local rows, PR = {}, NS.Prof
	if not PR then return rows end
	-- procurando um item: só o que achou
	local q = Fold(co.q)
	if #q >= 2 then
		local found = FindItems(q)
		for i, e in ipairs(found) do
			if i > G_FIND_MAX then break end
			ItemRow(rows, e.id, cont, nil, "find")
		end
		if #found > G_FIND_MAX then
			rows[#rows + 1] = { kind = "note", text = string.format(L.MAP_G_FIND_MORE, #found - G_FIND_MAX) }
		elseif #found == 0 then
			rows[#rows + 1] = { kind = "note", text = L.MAP_G_FIND_NONE }
		end
		return rows
	end
	local all = D().guideMode == "all"
	local shut = D().guideShut or {}
	local function Head(key, text, defShut)
		local closed = shut[key]
		if closed == nil then closed = defShut or false end
		rows[#rows + 1] = { kind = "head", key = key, text = text, shut = closed }
		return not closed
	end
	-- o que está marcado (aparece no mapa): sempre à vista, para desmarcar
	do
		local keys = {}
		for k in pairs(D().guidePins or {}) do keys[#keys + 1] = k end
		if #keys > 0 then
			table.sort(keys)
			if Head("pins", L.MAP_G_PINS .. "  |cffffffff" .. #keys .. "|r") then
				for _, k in ipairs(keys) do
					local id = tonumber(k:match("^i:(%d+)$"))
					if id then
						ItemRow(rows, id, cont, nil, "pins")
					else
						local r = RowFromKey(k)
						if r then
							r.sub = r.map and LvText(r.map) or nil
							r.sec = "pins"
							rows[#rows + 1] = r
						end
					end
				end
			end
		end
	end
	-- a coleta que você tem
	for _, kind in ipairs(GATHER_KINDS) do
		local S = GatherSkill(kind)
		local gold = S and not all and PR.GatherMaxed and PR.GatherMaxed(kind)
		if S and Head("g:" .. kind, L["MAP_CO_G_" .. kind] .. "  |cffffffff" .. S .. "|r"
			.. (gold and ("  |cff9a8f7a" .. L.GOLD_BTN .. "|r") or "")) then
			if kind == "fish" then
				local list = FishZones(cont, all)
				local function ZRow(z)
					rows[#rows + 1] = { kind = "zone", map = z.map, key = "z:" .. z.map, icon = FISH_ICON,
						text = Map.ZoneName(z.map) .. "  " .. LvText(z.map), sub = FishText(z, S), sec = "g:fish" }
				end
				-- (no mapa de uma zona com água: ela primeiro, para marcar onde pescar aqui)
				local hz
				if here and here ~= cont then
					local _, _, fish, clean = Map.ZoneInfo(here)
					if fish then
						hz = { map = here, fish = fish, clean = clean }
						ZRow(hz)
					end
				end
				local n = 0
				for _, z in ipairs(list) do
					if not all and n >= 3 then break end
					if not (hz and z.map == hz.map) then
						ZRow(z)
						n = n + 1
					end
				end
				if #list == 0 and not hz then rows[#rows + 1] = { kind = "note", text = L.MAP_CO_FISH_NONE } end
			elseif not (gold and GoldRows(rows, kind, "g:" .. kind)) then
				if gold then rows[#rows + 1] = { kind = "note", text = L.GATHER_NOSCAN } end
				local list = GatherPick(kind, S, all)
				for _, e in ipairs(list) do
					local c = e[2] > S and "|cffff6a50" or "|cff9a8f7a"
					ItemRow(rows, e[1], cont, c .. e[2] .. "|r", "g:" .. kind)
				end
				if #list == 0 then rows[#rows + 1] = { kind = "note", text = L.MAP_CO_G_NONE } end
			end
		end
	end
	-- a rota das profissões de criar: o passo de agora (ou tudo o que falta)
	if all then
		local okF, list = false, nil
		if PR.FarmIn then okF, list = pcall(PR.FarmIn, function() return true end) end
		local by = {}
		for _, f in ipairs(okF and type(list) == "table" and list or {}) do
			local ln = f.lines and f.lines[1]
			if ln then by[ln] = by[ln] or {}; table.insert(by[ln], f) end
		end
		for _, ln in ipairs(PR.LINES or {}) do
			if by[ln] and Head("p:" .. ln, PR.Name(ln) .. "  |cff9a8f7a" .. L.MAP_G_ROUTE .. "|r") then
				for _, f in ipairs(by[ln]) do ItemRow(rows, f.id, cont, "|cff9a8f7ax" .. math.ceil(f.left or 0) .. "|r", "p:" .. ln) end
			end
		end
	else
		local okN, now = false, nil
		if PR.FarmNow then okN, now = pcall(PR.FarmNow) end
		for _, e in ipairs(okN and type(now) == "table" and now or {}) do
			if #e.items > 0 and Head("p:" .. e.line, PR.Name(e.line) .. "  |cffffffff" .. e.skill .. "|r  |cff9a8f7a" .. tostring(e.recipe or "") .. "|r") then
				for _, f in ipairs(e.items) do ItemRow(rows, f.id, cont, "|cff9a8f7ax" .. math.ceil(f.left or 0) .. "|r", "p:" .. e.line) end
			end
		end
	end
	-- a coleta que você não tem (só em "Tudo", fechada)
	if all then
		for _, kind in ipairs(GATHER_KINDS) do
			if kind ~= "fish" and not GatherSkill(kind) and Head("g:" .. kind, L["MAP_CO_G_" .. kind] .. "  |cff9a8f7a" .. L.MAP_CO_G_NOSKILL .. "|r", true) then
				for _, e in ipairs(PR.GATHER and PR.GATHER[kind] and PR.GATHER[kind].list or {}) do
					ItemRow(rows, e[1], cont, "|cff9a8f7a" .. e[2] .. "|r", "g:" .. kind)
				end
			end
		end
	end
	if #rows == 0 then rows[1] = { kind = "note", text = L.MAP_G_EMPTY } end
	return rows
end
Map.GuideRows = GuideRows

-- marca no mapa (o painel "Onde pegar" mostra) e abre o mapa em open
-- (guia da janela da profissão: clique na linha / "Ver no mapa")
function Map.ShowOnMap(keys, open)
	if not NS.db then return end
	D().guidePins = D().guidePins or {}
	for _, k in ipairs(keys or {}) do D().guidePins[k] = true end
	D().guide = true
	if InCombatLockdown and InCombatLockdown() then return end
	if WorldMapFrame and WorldMapFrame:IsShown() and open then
		pcall(WorldMapFrame.SetMapID, WorldMapFrame, open)
	elseif C_Map and C_Map.OpenWorldMap then
		pcall(C_Map.OpenWorldMap, open)
	end
	pcall(Map.GuideUpdate)
end
-- o melhor lugar de um material (a zona do seu nível primeiro) e o continente dele
function Map.BestZone(id)
	local zones = ItemZones(id, nil)
	local z = zones[1]
	return z, z and ContinentOf(z) or nil
end

-- só uma coleta (para o guia junto da janela da profissão): os materiais que
-- sobem a perícia agora (ou todos) e onde pegar; pesca: as zonas (a sua primeiro)
function Map.GatherRows(kind, all)
	local rows = {}
	local S = GatherSkill(kind)
	local cont = PlayerContinent()
	local gold, seen
	if not all then gold, seen = GoldRows(rows, kind, "g:" .. kind) end
	if gold then return rows, S, gold, seen end
	if kind == "fish" then
		local okH, here = false, nil
		if C_Map and C_Map.GetBestMapForUnit then okH, here = pcall(C_Map.GetBestMapForUnit, "player") end
		here = okH and here or nil
		local function ZRow(z)
			rows[#rows + 1] = { kind = "zone", map = z.map, key = "z:" .. z.map, icon = FISH_ICON,
				text = Map.ZoneName(z.map) .. "  " .. LvText(z.map), sub = FishText(z, S) }
		end
		local hz
		if here then
			local _, _, fish, clean = Map.ZoneInfo(here)
			if fish then hz = { map = here, fish = fish, clean = clean }; ZRow(hz) end
		end
		local n = 0
		for _, z in ipairs(FishZones(cont, all)) do
			if not all and n >= 3 then break end
			if not (hz and z.map == hz.map) then ZRow(z); n = n + 1 end
		end
	else
		for _, e in ipairs(GatherPick(kind, S, all)) do
			local c = (S and e[2] > S) and "|cffff6a50" or "|cff9a8f7a"
			ItemRow(rows, e[1], cont, c .. e[2] .. "|r", "g:" .. kind)
		end
	end
	return rows, S
end

-- uma linha marcada (só a chave fica salva)
function RowFromKey(key)
	local PR = NS.Prof
	local t, v = tostring(key):match("^(%a):(%d+)$")
	v = tonumber(v)
	if not v then return nil end
	if t == "i" and PR then return { kind = "item", id = v, key = key, text = PR.ItemName(v), icon = PR.ItemIcon and PR.ItemIcon(v) or nil } end
	if t == "z" then return { kind = "zone", map = v, key = key, icon = FISH_ICON, text = Map.ZoneName(v) } end
	if t == "k" and PR then
		local z = PR.SkinZone and PR.SkinZone(v)
		return { kind = "skin", map = v, key = key, icon = PR.ItemIcon and PR.ItemIcon(z and z.icon or 8170) or nil, text = Map.ZoneName(v) }
	end
end

------------------------------------------------------------------------
-- No mapa: marcadores (o que você marcou e a linha sob o mouse) e, se quiser,
-- o nível e a pesca de cada zona. Numa camada por cima do mapa que não pega
-- clique (só o mouse por cima, para a dica).
------------------------------------------------------------------------
local function CoLayer()
	if co.layer then return co.layer end
	local sc = WorldMapFrame.ScrollContainer
	local f = CreateFrame("Frame", "EngenhocaMapCallouts", sc)
	f:SetAllPoints(sc)
	if f.SetClipsChildren then f:SetClipsChildren(true) end -- (nada sai do mapa)
	-- por cima dos ícones do mapa (missões começam no 2016)
	f:SetFrameLevel(math.max(sc:GetFrameLevel() + 60, PinLevel() + 100))
	co.layer = f
	return f
end

-- ponto do mapa aberto (0..1) -> posição na camada (x da esquerda, y de cima)
local function CoPoint(nx, ny)
	local canvas, layer = Canvas(), co.layer
	local cl, ct = canvas:GetLeft(), canvas:GetTop()
	local ll, lt = layer:GetLeft(), layer:GetTop()
	local ces, les = canvas:GetEffectiveScale(), layer:GetEffectiveScale()
	if not (cl and ct and ll and lt and ces and les) then
		return nx * layer:GetWidth(), ny * layer:GetHeight() -- (sem medidas: o mapa ocupa a área toda)
	end
	local sx = (cl + canvas:GetWidth() * nx) * ces
	local sy = (ct - canvas:GetHeight() * ny) * ces
	return sx / les - ll, lt - sy / les
end
Map.CoPoint = CoPoint

local function OutlineFont(fs, size)
	pcall(function()
		local font = fs:GetFont()
		fs:SetFont(font or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
	end)
end

-- dica dos itens: curta (Shift mostra tudo), completa ou nenhuma
local function TipMode()
	local m = D().tipDetail or "short"
	if m == "short" and IsShiftKeyDown and IsShiftKeyDown() then return "full" end
	return m
end
Map.TipMode = TipMode
local function MarkEnter(self)
	if self.item and TipMode() == "off" then return end
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local PR = NS.Prof
	if self.item and PR then
		GameTooltip:AddLine(PR.ItemName(self.item), 1, 1, 1)
		if PR.WhereTip then pcall(PR.WhereTip, GameTooltip, self.item, TipMode() == "short") end
	elseif self.skin and PR then
		PR.SkinTip(GameTooltip, self.skin)
	elseif self.zone then
		Map.ZoneTip(GameTooltip, self.zone)
	end
	GameTooltip:Show()
end

local function Mark(i)
	local m = co.marks[i]
	if m then return m end
	local layer = CoLayer()
	m = CreateFrame("Frame", nil, layer)
	m:SetSize(16, 16)
	m.ring = m:CreateTexture(nil, "BACKGROUND")
	m.ring:SetTexture(CIRCLE)
	m.ring:SetPoint("CENTER")
	m.icon = m:CreateTexture(nil, "ARTWORK")
	m.icon:SetAllPoints()
	m.mask = m:CreateMaskTexture()
	m.mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	m.mask:SetAllPoints(m.icon)
	if m.icon.AddMaskTexture then m.icon:AddMaskTexture(m.mask) end
	m.tag = m:CreateFontString(nil, "OVERLAY")
	OutlineFont(m.tag, 11)
	m.tag:SetPoint("LEFT", m, "RIGHT", 4, 0)
	if m.tag.SetJustifyH then m.tag:SetJustifyH("LEFT") end
	-- só o mouse por cima (a dica); o clique continua sendo do mapa
	if m.SetMouseMotionEnabled then
		m:SetMouseMotionEnabled(true)
		if m.SetMouseClickEnabled then m:SetMouseClickEnabled(false) end
	end
	m:SetScript("OnEnter", MarkEnter)
	m:SetScript("OnLeave", function() GameTooltip:Hide() end)
	co.marks[i] = m
	return m
end

-- Nível das zonas: etiqueta pequena na beira do mapa, com uma linha até um
-- alfinete no meio da zona (não tampa o mapa). Clique: abre a zona.
-- Botão direito: a seta da Engenhoca leva até lá.
local TAG_X, TAG_H = 42, 15 -- (à direita da coluna de botões redondos)
local function LvColor(m)
	local lo, hi = Map.ZoneInfo(m)
	local c = lo and hi and GetQuestDifficultyColor and GetQuestDifficultyColor(math.floor((lo + hi) / 2))
	if c then return c.r, c.g, c.b end
	return C.gold[1], C.gold[2], C.gold[3]
end

local function NewLine(layer, sub, thick, r, g, b, a)
	if not layer.CreateLine then return nil end
	local ln = layer:CreateLine(nil, sub)
	if not ln then return nil end
	ln:SetThickness(thick)
	ln:SetColorTexture(r, g, b, a)
	return ln
end

local function TagPaint(t, lit)
	local r, g, b = LvColor(t.map)
	if t.line then t.line:SetColorTexture(r, g, b, lit and 1 or 0.65) end
	t.dot:SetVertexColor(r, g, b, 1)
	local e = lit and C.gold or C.line
	if D().tagStyle == "over" then
		t.edge:SetColorTexture(e[1], e[2], e[3], lit and 0.9 or 0)
		t.fill:SetColorTexture(0.04, 0.04, 0.04, lit and 0.85 or 0.48)
	else
		t.edge:SetColorTexture(e[1], e[2], e[3], 1)
		t.fill:SetColorTexture(0.05, 0.045, 0.04, 0.88)
	end
end

local function TagEnter(self)
	TagPaint(self, true)
	GameTooltip:SetOwner(self, self.left and "ANCHOR_RIGHT" or "ANCHOR_LEFT")
	GameTooltip:AddLine(Map.ZoneName(self.map), 1, 1, 1)
	local lo, hi = Map.ZoneInfo(self.map)
	if lo and hi then GameTooltip:AddLine(string.format(L.MAP_LV_SHORT, lo, hi), LvColor(self.map)) end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.MAP_TAG_CLICK, C.muted[1], C.muted[2], C.muted[3])
	GameTooltip:AddLine(L.MAP_TAG_GO, C.muted[1], C.muted[2], C.muted[3])
	GameTooltip:Show()
end

local function TagClick(self, button)
	if button == "RightButton" then
		local T = NS.Travel
		if T and T.Go then pcall(T.Go, T, { map = self.map, x = 0.5, y = 0.5, label = Map.ZoneName(self.map) }) end
		return
	end
	if not (InCombatLockdown and InCombatLockdown()) then pcall(WorldMapFrame.SetMapID, WorldMapFrame, self.map) end
end

local function Tag(i)
	local t = co.tags[i]
	if t then return t end
	local layer = CoLayer()
	t = CreateFrame("Button", nil, layer)
	t:SetFrameLevel(layer:GetFrameLevel() + 3)
	t:SetHeight(TAG_H)
	UI.Box(t, C.line, { 0.05, 0.045, 0.04, 0.88 })
	t.text = UI.Label(t, "", "GameFontHighlightSmall", C.text)
	pcall(function()
		local font, _, flags = t.text:GetFont()
		if font then t.text:SetFont(font, 9.5, flags) end
	end)
	t.text:SetPoint("LEFT", 5, 0)
	if t.text.SetWordWrap then t.text:SetWordWrap(false) end
	t.shadow = NewLine(layer, "BACKGROUND", 3, 0, 0, 0, 0.5)
	t.line = NewLine(layer, "ARTWORK", 1.2, 1, 1, 1, 0.65)
	t.dotBg = layer:CreateTexture(nil, "ARTWORK")
	t.dotBg:SetTexture(CIRCLE)
	t.dotBg:SetVertexColor(0, 0, 0, 0.8)
	t.dotBg:SetSize(9, 9)
	t.dot = layer:CreateTexture(nil, "OVERLAY")
	t.dot:SetTexture(CIRCLE)
	t.dot:SetSize(6, 6)
	if t.RegisterForClicks then t:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
	t:SetScript("OnEnter", TagEnter)
	t:SetScript("OnLeave", function(self)
		TagPaint(self, false)
		GameTooltip:Hide()
	end)
	t:SetScript("OnClick", TagClick)
	co.tags[i] = t
	return t
end

local function TagHide(t)
	t:Hide()
	if t.line then t.line:Hide() end
	if t.shadow then t.shadow:Hide() end
	t.dot:Hide()
	t.dotBg:Hide()
end

-- cada lado em pilha, na ordem de cima para baixo das zonas, sem encostar
local function TagLayout()
	local layer = co.layer
	if not layer or co.tagsUsed == 0 then return end
	local W, H = layer:GetWidth(), layer:GetHeight()
	local top0 = (co.banner and co.banner:IsShown()) and 36 or 6
	-- em cima da zona: a etiqueta no meio dela, sem linha (se encostar noutra, desce)
	if D().tagStyle == "over" then
		local placed = {}
		local list = {}
		for i = 1, co.tagsUsed do list[#list + 1] = co.tags[i] end
		for _, t in ipairs(list) do t.px, t.py = CoPoint(t.nx, t.ny) end
		table.sort(list, function(a, b) return a.py < b.py end)
		for _, t in ipairs(list) do
			local w = t:GetWidth()
			if t.px < 0 or t.px > W or t.py < 0 or t.py > H then
				TagHide(t)
			else
				local x = math.max(2, math.min(W - w - 2, t.px - w / 2))
				local y = math.max(top0, math.min(H - TAG_H - 2, t.py - TAG_H / 2))
				for _ = 1, 6 do
					local hit = false
					for _, o in ipairs(placed) do
						if x < o[1] + o[3] and o[1] < x + w and y < o[2] + TAG_H + 1 and o[2] < y + TAG_H + 1 then
							hit = true
							y = o[2] + TAG_H + 2
						end
					end
					if not hit then break end
				end
				placed[#placed + 1] = { x, y, w }
				t.left = t.px < W / 2
				t:ClearAllPoints()
				t:SetPoint("TOPLEFT", layer, "TOPLEFT", x, -y)
				if t.line then t.line:Hide() end
				if t.shadow then t.shadow:Hide() end
				t.dot:Hide(); t.dotBg:Hide()
				t:Show()
			end
		end
		return
	end
	local sides = { {}, {} }
	for i = 1, co.tagsUsed do
		local t = co.tags[i]
		local x, y = CoPoint(t.nx, t.ny)
		t.px, t.py = x, y
		if x < 0 or x > W or y < 0 or y > H then
			TagHide(t)
		else
			t.left = x < W / 2
			table.insert(sides[t.left and 1 or 2], t)
		end
	end
	for s, list in ipairs(sides) do
		table.sort(list, function(a, b) return a.py < b.py end)
		local top = top0
		for _, t in ipairs(list) do
			t.ty = math.max(t.py - TAG_H / 2, top)
			top = t.ty + TAG_H + 2
		end
		local bottom = H - 6
		for k = #list, 1, -1 do
			local t = list[k]
			if t.ty + TAG_H > bottom then t.ty = bottom - TAG_H end
			bottom = t.ty - 2
		end
		for _, t in ipairs(list) do
			if t.ty < top0 - 4 then
				TagHide(t) -- (não coube)
			else
				t:ClearAllPoints()
				local ex
				if s == 1 then
					t:SetPoint("TOPLEFT", layer, "TOPLEFT", TAG_X, -t.ty)
					ex = TAG_X + t:GetWidth()
				else
					t:SetPoint("TOPRIGHT", layer, "TOPRIGHT", -6, -t.ty)
					ex = W - 6 - t:GetWidth()
				end
				local ey = t.ty + TAG_H / 2
				for _, ln in ipairs({ t.shadow, t.line }) do
					ln:SetStartPoint("TOPLEFT", layer, ex, -ey)
					ln:SetEndPoint("TOPLEFT", layer, t.px, -t.py)
					ln:Show()
				end
				for _, d in ipairs({ t.dotBg, t.dot }) do
					d:ClearAllPoints()
					d:SetPoint("CENTER", layer, "TOPLEFT", t.px, -t.py)
					d:Show()
				end
				t:Show()
			end
		end
	end
end

-- faixa no alto (ex.: "não tem neste continente")
local function Banner(text, icon)
	local layer = CoLayer()
	if not co.banner then
		local f = CreateFrame("Frame", nil, layer)
		f:SetSize(10, 24)
		f:SetPoint("TOP", layer, "TOP", 0, -6)
		f:SetFrameLevel(layer:GetFrameLevel() + 4)
		UI.Box(f, C.line, { 0.05, 0.045, 0.04, 0.92 })
		f.icon = f:CreateTexture(nil, "ARTWORK")
		f.icon:SetSize(18, 18)
		f.icon:SetPoint("LEFT", 4, 0)
		f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		f.text = UI.Label(f, "", "GameFontHighlightSmall", C.text)
		co.banner = f
	end
	local f = co.banner
	if not text then f:Hide() return end
	f.icon:SetShown(icon ~= nil)
	if icon then f.icon:SetTexture(icon) end
	f.text:ClearAllPoints()
	f.text:SetPoint("LEFT", icon and 26 or 10, 0)
	f.text:SetText(text)
	f:SetWidth(math.floor((f.text:GetStringWidth() or 200) + (icon and 36 or 20)))
	f:Show()
end

local function MarkLayout()
	local layer = co.layer
	if not layer then return end
	for i = 1, co.used do
		local m = co.marks[i]
		local x, y = CoPoint(m.nx, m.ny)
		m:ClearAllPoints()
		m:SetPoint("CENTER", layer, "TOPLEFT", x + (m.ox or 0), -y)
	end
	TagLayout()
end

function Map.GuideDraw()
	for i = 1, co.used do co.marks[i]:Hide() end
	for i = 1, co.tagsUsed do TagHide(co.tags[i]) end
	co.used, co.tagsUsed, co.key = 0, 0, nil
	if co.banner then co.banner:Hide() end
	if not (WorldMapFrame and WorldMapFrame.ScrollContainer and NS.db and D().enabled ~= false) then
		if co.layer then co.layer:Hide() end
		return
	end
	local map = WorldMapFrame:GetMapID()
	if not map then return end
	local layer = CoLayer()
	layer:Show()
	local PR = NS.Prof
	local cont = IsContinent(map) and map or nil
	-- mapa do mundo: os marcadores e o nível também (das zonas dos dois continentes)
	local world = not cont and IsWorld(map) or false
	local view = cont or (world and map) or nil
	local count = {}
	local function Put(nx, ny, icon, lit, item, zone, tag, skin)
		if co.used >= 300 then return end
		co.used = co.used + 1
		local m = Mark(co.used)
		m.nx, m.ny, m.item, m.zone, m.skin = nx, ny, item, zone, skin
		-- (mais de um no centro da mesma zona, no continente/mundo: lado a lado;
		-- no mapa da zona cada ponto fica no lugar exato dele)
		local k = (view and zone) and (zone .. (lit and "l" or "")) or nil
		local n = k and (count[k] or 0) or 0
		if k then count[k] = n + 1 end
		local k2 = (tonumber(D().size) or 100) / 100
		m.ox = n * 18 * k2
		m.icon:SetTexture(icon or FISH_ICON)
		local sz = math.floor((lit and 20 or 16) * k2 + 0.5)
		m:SetSize(sz, sz)
		m.ring:SetSize(sz + 6, sz + 6)
		if lit then m.ring:SetVertexColor(LIT[1], LIT[2], LIT[3], 1) else m.ring:SetVertexColor(0, 0, 0, 0.75) end
		m:SetFrameLevel(layer:GetFrameLevel() + (lit and 6 or 2))
		m.tag:SetText(tag or "")
		m.tag:SetShown(tag ~= nil)
		m:Show()
	end
	local function ShowRow(r, lit)
		if r.kind == "item" then
			if view then
				local zones, w = ItemZones(r.id, cont)
				for i, z in ipairs(zones) do
					if not lit and i > 3 then break end -- (marcado: as 3 melhores)
					local nx, ny = Map.ZoneCenter(z, view)
					if nx then
						local how = lit and HowIn(w, z)
						Put(nx, ny, r.icon, lit, r.id, z,
							lit and (Map.ZoneName(z) .. "  " .. LvText(z) .. (how and ("\n|cffd8d0c0" .. how .. "|r") or "")) or nil)
					end
				end
				if lit and #zones == 0 then Banner(string.format(L.MAP_CO_ITEM_NONE, tostring(r.text)), r.icon) end
			elseif PR and PR.Spots then
				local okS, pts = pcall(PR.Spots, r.id, map)
				for _, p in ipairs(okS and pts or {}) do Put(p[1], p[2], r.icon, lit, r.id, nil) end
			end
		elseif r.kind == "skin" then
			-- onde esfolar: a zona no continente, os bichos no mapa dela
			if view then
				local nx, ny = Map.ZoneCenter(r.map, view)
				if nx then
					local z = PR and PR.SkinZone(r.map)
					Put(nx, ny, r.icon, lit, nil, r.map, lit and (Map.ZoneName(r.map) .. "  " .. LvText(r.map)
						.. (z and ("\n|cffd8d0c0" .. PR.SkinSub(z) .. "|r") or "")) or nil, r.map)
				end
			elseif map == r.map and PR then
				for _, p in ipairs(PR.SkinSpots(map)) do Put(p[1], p[2], r.icon, lit, nil, nil, nil, map) end
			end
		elseif r.kind == "zone" then
			if view then
				local nx, ny = Map.ZoneCenter(r.map, view)
				if nx then
					local _, _, fish, clean = Map.ZoneInfo(r.map)
					Put(nx, ny, FISH_ICON, lit, nil, r.map, lit and (Map.ZoneName(r.map) .. "  " .. LvText(r.map)
						.. (fish and ("\n" .. FishText({ fish = fish, clean = clean }, FishingSkill())) or "")) or nil)
				end
			elseif map == r.map then
				local PD = NS.ProfData
				for _, e in ipairs(PD and PD.pins and PD.pins[map] or {}) do
					if e[1] == "spot" then
						local pts = e[4]
						for i = 1, #pts - 5, 6 do
							Put(tonumber(pts:sub(i, i + 2)) / 1000, tonumber(pts:sub(i + 3, i + 5)) / 1000, FISH_ICON, lit, nil, map)
						end
					end
				end
			end
		end
	end
	for key in pairs(D().guidePins or {}) do
		local r = RowFromKey(key)
		if r then ShowRow(r, false) end
	end
	if co.lit and GuideOn() then ShowRow(co.lit, true) end
	-- nível de cada zona (se quiser): etiqueta na beira com linha até a zona
	-- (no mapa do mundo só o nível, para a etiqueta ser estreita)
	if view and D().zoneTags and C_Map.GetMapChildrenInfo then
		local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
		local ok, kids = pcall(C_Map.GetMapChildrenInfo, view, zoneType, world and true or false)
		local seen = {}
		-- "Para subir agora": só as zonas do seu nível; "Tudo": todas
		local onlyRec = (D().guideMode or "now") ~= "all"
		for _, k in ipairs(ok and type(kids) == "table" and kids or {}) do
			local lo = not seen[k.mapID] and (not onlyRec or ZoneRec(k.mapID)) and Map.ZoneInfo(k.mapID)
			seen[k.mapID] = true
			local nx, ny
			if lo then nx, ny = Map.ZoneCenter(k.mapID, view) end
			if nx then
				co.tagsUsed = co.tagsUsed + 1
				local t = Tag(co.tagsUsed)
				local over = D().tagStyle == "over"
				t.nx, t.ny, t.map = nx, ny, k.mapID
				t.text:SetText((world or over) and LvText(k.mapID) or (Map.ZoneName(k.mapID) .. "  " .. LvText(k.mapID)))
				t.text:ClearAllPoints()
				if over then
					pcall(function()
						local font = t.text:GetFont()
						if font then t.text:SetFont(font, 9, "OUTLINE") end
					end)
					t.text:SetPoint("CENTER", 0, 0)
					t:SetHeight(13)
					t:SetWidth(math.floor((t.text:GetStringWidth() or 28) + 8))
				else
					pcall(function()
						local font = t.text:GetFont()
						if font then t.text:SetFont(font, 9.5, "") end
					end)
					t.text:SetPoint("LEFT", 5, 0)
					t:SetHeight(TAG_H)
					t:SetWidth(math.floor((t.text:GetStringWidth() or 80) + 10))
				end
				TagPaint(t, false)
			end
		end
	end
	MarkLayout()
end

-- o mapa foi arrastado / mudou o zoom: refaz as posições (só se mudou)
local coAt = 0
function Map.GuideTick()
	if not (co.layer and co.layer:IsShown() and (co.used > 0 or co.tagsUsed > 0)) then
		-- (o botão ainda não achou a coluna de botões: tenta de novo)
		if co.btn and co.btn:IsShown() and not co.btn.placed then Map.PlaceButton(co.btn) end
		return
	end
	local now = GetTime and GetTime() or 0
	if now >= coAt and now - coAt < 0.1 then return end
	coAt = now
	local canvas = Canvas()
	local key = table.concat({ tostring(canvas:GetLeft()), tostring(canvas:GetTop()), tostring(canvas:GetWidth()),
		tostring(co.layer:GetWidth()), tostring(co.layer:GetHeight()) }, ":")
	if key ~= co.key then
		co.key = key
		MarkLayout()
	end
end

------------------------------------------------------------------------
-- O painel
------------------------------------------------------------------------
local function PaintTex(tex, c, a) tex:SetColorTexture(c[1], c[2], c[3], a or 1) end

local function GuideTipRow(r)
	local p = co.panel
	local d, PR = r.data, NS.Prof
	local mode = TipMode()
	if mode == "off" and (d.kind == "item" or d.kind == "zone" or d.kind == "skin") then GameTooltip:Hide() return end
	GameTooltip:SetOwner(r, "ANCHOR_NONE")
	GameTooltip:ClearAllPoints()
	-- do lado que tem espaço (colado na beira da tela, a dica caía por cima do painel)
	local left = p:GetLeft() or 0
	local right = (UIParent:GetWidth() or 1024) - (p:GetRight() or 0)
	-- (na altura da linha do mouse, fora do painel: não tampa os itens)
	local dy = (r:GetTop() or 0) - (p:GetTop() or 0)
	if left > right then GameTooltip:SetPoint("TOPRIGHT", p, "TOPLEFT", -4, dy)
	else GameTooltip:SetPoint("TOPLEFT", p, "TOPRIGHT", 4, dy) end
	if d.kind == "item" and PR then
		GameTooltip:AddLine(d.text, 1, 1, 1)
		if PR.WhereTip then pcall(PR.WhereTip, GameTooltip, d.id, mode == "short") end
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.MAP_G_CLICK_ITEM, C.muted[1], C.muted[2], C.muted[3], true)
		if mode == "short" then GameTooltip:AddLine(L.MAP_TIP_SHIFT, C.muted[1], C.muted[2], C.muted[3], true) end
	elseif d.kind == "skin" and PR then
		PR.SkinTip(GameTooltip, d.map)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.MAP_G_CLICK_ZONE, C.muted[1], C.muted[2], C.muted[3], true)
	elseif d.kind == "zone" then
		Map.ZoneTip(GameTooltip, d.map)
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(L.MAP_G_CLICK_ZONE, C.muted[1], C.muted[2], C.muted[3], true)
	elseif d.kind == "head" then
		GameTooltip:AddLine(d.shut and L.MAP_G_OPEN or L.MAP_G_SHUT, 1, 1, 1)
	else
		GameTooltip:Hide()
		return
	end
	GameTooltip:Show()
end

-- Shift com o mouse numa linha: troca a dica curta pela completa na hora
do
	local ev = CreateFrame("Frame")
	pcall(ev.RegisterEvent, ev, "MODIFIER_STATE_CHANGED")
	ev:SetScript("OnEvent", function()
		local r = co.hover
		if r and r:IsVisible() and r.data and GameTooltip:IsOwned(r) then pcall(GuideTipRow, r) end
	end)
end
local function RowEnter(r)
	if not r.data then return end
	co.hover = r
	if r.data.kind == "item" or r.data.kind == "zone" or r.data.kind == "skin" then
		co.lit = r.data
		Map.GuideDraw()
	end
	GuideTipRow(r)
end

local function RowLeave(r)
	co.hover = nil
	GameTooltip:Hide()
	if co.lit then
		co.lit = nil
		Map.GuideDraw()
	end
end

local function RowClick(r, button)
	local d = r.data
	if not d then return end
	if d.kind == "head" then
		D().guideShut = D().guideShut or {}
		D().guideShut[d.key] = not d.shut
		Map.GuideFill()
		return
	end
	if d.kind ~= "item" and d.kind ~= "zone" and d.kind ~= "skin" then return end
	if button == "RightButton" then
		if d.kind == "item" then
			local PR = NS.Prof
			if PR and PR.WhereGo then pcall(PR.WhereGo, d.id) end
		elseif not (InCombatLockdown and InCombatLockdown()) then
			pcall(WorldMapFrame.SetMapID, WorldMapFrame, d.map)
		end
		return
	end
	D().guidePins = D().guidePins or {}
	D().guidePins[d.key] = (not D().guidePins[d.key]) or nil
	Map.GuideFill()
	Map.GuideDraw()
end

-- rolar a lista (roda do mouse em qualquer parte do painel, ou a barra)
local function GuideScroll(delta)
	co.off = math.max(0, (co.off or 0) - delta * 3)
	Map.GuideFill()
end

local function GuideRow(p, i)
	local r = p.rows[i]
	if r then return r end
	r = CreateFrame("Button", nil, p.list)
	if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
	r.hl = r:CreateTexture(nil, "HIGHLIGHT")
	r.hl:SetAllPoints()
	r.hl:SetColorTexture(1, 1, 1, 0.06)
	r.box = r:CreateTexture(nil, "BORDER")
	r.box:SetSize(11, 11)
	r.mark = r:CreateTexture(nil, "ARTWORK")
	r.mark:SetSize(5, 5)
	r.mark:SetPoint("CENTER", r.box, "CENTER")
	r.icon = r:CreateTexture(nil, "ARTWORK")
	r.icon:SetSize(18, 18)
	r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	r.text = UI.Label(r, "", "GameFontHighlightSmall", C.text)
	if r.text.SetWordWrap then r.text:SetWordWrap(false) end
	r.sub = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	if r.sub.SetWordWrap then r.sub:SetWordWrap(false) end
	pcall(function()
		local font, _, flags = r.sub:GetFont()
		if font then r.sub:SetFont(font, 9.5, flags) end
	end)
	r.right = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r:SetScript("OnEnter", RowEnter)
	r:SetScript("OnLeave", RowLeave)
	r:SetScript("OnClick", RowClick)
	-- (a roda em cima da linha também rola)
	if r.EnableMouseWheel then r:EnableMouseWheel(true) end
	r:SetScript("OnMouseWheel", function(_, delta) GuideScroll(delta) end)
	p.rows[i] = r
	return r
end

local function RowHeight(d)
	return d.kind == "head" and G_HEAD or (d.kind == "note" and G_NOTE or G_ITEM)
end

-- preenche as linhas que cabem a partir da rolagem
function Map.GuideFill()
	local p = co.panel
	if not (p and p:IsShown()) then return end
	local map = WorldMapFrame:GetMapID()
	co.rows = GuideRows(ViewContinent(map), map)
	local rows = co.rows
	local H = math.max(60, (p:GetHeight() or 400) - 116)
	-- rolagem máxima: o fim da lista encosta embaixo
	local h, maxOff = 0, 0
	for i = #rows, 1, -1 do
		h = h + RowHeight(rows[i])
		if h > H then maxOff = i break end
	end
	co.off = math.max(0, math.min(co.off or 0, maxOff))
	local y, n = 0, 0
	local pins = D().guidePins or {}
	for i = co.off + 1, #rows do
		local d = rows[i]
		local rh = RowHeight(d)
		if y + rh > H then break end
		n = n + 1
		local r = GuideRow(p, n)
		r.data = d
		r:ClearAllPoints()
		r:SetPoint("TOPLEFT", p.list, "TOPLEFT", 0, -y)
		r:SetPoint("RIGHT", p.list, "RIGHT", 0, 0)
		r:SetHeight(rh)
		r.box:Hide(); r.mark:Hide(); r.icon:Hide(); r.sub:Hide()
		r.text:ClearAllPoints(); r.right:ClearAllPoints(); r.box:ClearAllPoints(); r.icon:ClearAllPoints(); r.sub:ClearAllPoints()
		r.right:SetPoint("RIGHT", r, "RIGHT", -4, 0)
		if d.kind == "head" then
			r.text:SetPoint("LEFT", 4, 0)
			r.text:SetPoint("RIGHT", r.right, "LEFT", -4, 0)
			r.text:SetText(d.text)
			r.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
			r.right:SetText(d.shut and "+" or "-")
		elseif d.kind == "note" then
			r.text:SetPoint("LEFT", 22, 0)
			r.text:SetPoint("RIGHT", r, "RIGHT", -4, 0)
			r.text:SetText(d.text)
			r.text:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
			r.right:SetText("")
		else
			-- caixinha (marcado no mapa) · ícone · nome / onde
			r.box:SetPoint("LEFT", 4, 0)
			PaintTex(r.box, C.line)
			r.box:Show()
			PaintTex(r.mark, C.gold)
			r.mark:SetShown(pins[d.key] and true or false)
			r.icon:SetPoint("LEFT", 20, 0)
			r.icon:SetTexture(d.icon or FISH_ICON)
			r.icon:Show()
			r.right:ClearAllPoints()
			r.right:SetPoint("TOPRIGHT", r, "TOPRIGHT", -4, -3)
			r.right:SetText(d.right or "")
			r.text:SetPoint("TOPLEFT", 43, -3)
			r.text:SetPoint("RIGHT", r.right, "LEFT", -4, 0)
			r.text:SetText(d.text or "")
			r.text:SetTextColor(C.text[1], C.text[2], C.text[3])
			r.sub:SetPoint("TOPLEFT", r.text, "BOTTOMLEFT", 0, -2)
			r.sub:SetPoint("RIGHT", r, "RIGHT", -4, 0)
			r.sub:SetText(d.sub or "")
			r.sub:Show()
		end
		r:Show()
		y = y + rh
	end
	for i = n + 1, #p.rows do p.rows[i]:Hide() end
	-- barra de rolagem (só se não couber tudo): arrasta, clica, roda
	local sb = p.bar
	co.syncing = true
	if sb.SetMinMaxValues then sb:SetMinMaxValues(0, math.max(1, maxOff)) end
	if sb.SetValue then sb:SetValue(co.off) end
	co.syncing = false
	local frac = maxOff > 0 and H / (H + maxOff * G_ITEM) or 1
	if sb.thumb then sb.thumb:SetHeight(math.max(18, (H - 4) * frac)) end
	sb:SetShown(maxOff > 0)
	-- chips e caixinha de baixo
	for _, b in ipairs(p.chips) do b.Paint() end
	p.tags.mark:SetShown(D().zoneTags and true or false)
	-- "Desmarcar (12)": quantos estão marcados; nada marcado, some
	if p.clear then
		local np = 0
		for _ in pairs(D().guidePins or {}) do np = np + 1 end
		p.clear.text:SetText(np > 0 and string.format(L.MAP_G_CLEAR_N, np) or "")
		p.clear.text:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
		p.clear:SetShown(np > 0)
	end
	if p.find then p.find.Paint() end
	p.clear:SetShown(next(pins) ~= nil)
end

local function Chip(p, key, text, x)
	local b = CreateFrame("Button", nil, p)
	b:SetSize(124, 20)
	b:SetPoint("TOPLEFT", x, -32)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetAllPoints()
	b.text = UI.Label(b, text, "GameFontHighlightSmall", C.text)
	b.text:SetPoint("CENTER")
	b.Paint = function()
		local sel = (D().guideMode or "now") == key
		if sel then b.bg:SetColorTexture(C.gold[1] * 0.25, C.gold[2] * 0.25, C.gold[3] * 0.25, 1)
		else b.bg:SetColorTexture(1, 1, 1, 0.05) end
		local c = sel and C.gold or C.muted
		b.text:SetTextColor(c[1], c[2], c[3])
	end
	b:SetScript("OnClick", function()
		D().guideMode = key
		co.off = 0
		Map.GuideFill()
		Map.GuideDraw() -- (o nível das zonas no mapa segue: só as do seu nível / todas)
	end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
		GameTooltip:AddLine(key == "now" and L.MAP_G_NOW_TT or L.MAP_G_ALL_TT, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return b
end

local function GuidePanel()
	if co.panel then return co.panel end
	local p = CreateFrame("Frame", "EngenhocaMapGuide", WorldMapFrame)
	p:SetWidth(G_W)
	p:SetFrameLevel(CoLayer():GetFrameLevel() + 40)
	p:EnableMouse(true)
	UI.Box(p, C.gold, { 0.06, 0.05, 0.04, 0.96 })
	p.title = UI.Label(p, L.MAP_G_TITLE, "GameFontNormal", C.gold)
	p.title:SetPoint("TOPLEFT", 10, -9)
	p.close = CreateFrame("Button", nil, p)
	p.close:SetSize(18, 18)
	p.close:SetPoint("TOPRIGHT", -5, -6)
	p.close.text = UI.Label(p.close, "x", "GameFontHighlight", C.muted)
	p.close.text:SetPoint("CENTER")
	p.close:SetScript("OnClick", function() D().guide = false; Map.GuideUpdate() end)
	p.chips = { Chip(p, "now", L.MAP_G_NOW, 8), Chip(p, "all", L.MAP_G_ALL, 138) }
	-- procurar item (qualquer material: onde pegar)
	local fb = CreateFrame("Frame", nil, p)
	fb:SetHeight(20)
	fb:SetPoint("TOPLEFT", 8, -57)
	fb:SetPoint("TOPRIGHT", -8, -57)
	UI.Box(fb, C.line, { 0, 0, 0, 0.45 })
	local eb = CreateFrame("EditBox", nil, fb)
	eb:SetPoint("TOPLEFT", 8, 0)
	eb:SetPoint("BOTTOMRIGHT", -22, 0)
	eb:SetAutoFocus(false)
	eb:SetFontObject("GameFontHighlightSmall")
	if eb.SetMaxLetters then eb:SetMaxLetters(40) end
	fb.hint = UI.Label(fb, L.MAP_G_FIND, "GameFontDisableSmall", C.muted)
	fb.hint:SetPoint("LEFT", 8, 0)
	fb.x = CreateFrame("Button", nil, fb)
	fb.x:SetSize(18, 18)
	fb.x:SetPoint("RIGHT", -2, 0)
	fb.x.text = UI.Label(fb.x, "x", "GameFontHighlightSmall", C.muted)
	fb.x.text:SetPoint("CENTER")
	fb.Paint = function()
		local has = (eb:GetText() or "") ~= ""
		fb.hint:SetShown(not has and not (eb.HasFocus and eb:HasFocus()))
		fb.x:SetShown(has)
	end
	eb:SetScript("OnTextChanged", function(self)
		local t = self:GetText() or ""
		if t == (co.q or "") then return end
		co.q = t
		co.off = 0
		Map.GuideFill()
	end)
	eb:SetScript("OnEditFocusGained", function() fb.Paint() end)
	eb:SetScript("OnEditFocusLost", function() fb.Paint() end)
	eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	fb.x:SetScript("OnClick", function()
		eb:SetText("")
		eb:ClearFocus()
		co.q = ""
		co.off = 0
		Map.GuideFill()
	end)
	fb.x:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(L.MAP_G_FIND_CLEAR, 1, 1, 1)
		GameTooltip:Show()
	end)
	fb.x:SetScript("OnLeave", function() GameTooltip:Hide() end)
	fb.eb = eb
	p.find = fb
	p.list = CreateFrame("Frame", nil, p)
	p.list:SetPoint("TOPLEFT", 6, -82)
	p.list:SetPoint("BOTTOMRIGHT", -10, 34)
	-- barra de rolagem de verdade (Slider vertical: arrastar a alça, clicar no trilho)
	local sb = CreateFrame("Slider", nil, p)
	sb:SetWidth(8)
	sb:SetPoint("TOPRIGHT", p.list, "TOPRIGHT", 7, 0)
	sb:SetPoint("BOTTOMRIGHT", p.list, "BOTTOMRIGHT", 7, 0)
	if sb.SetOrientation then sb:SetOrientation("VERTICAL") end
	if sb.SetValueStep then sb:SetValueStep(1) end
	if sb.SetObeyStepOnDrag then sb:SetObeyStepOnDrag(true) end
	sb.track = sb:CreateTexture(nil, "BACKGROUND")
	sb.track:SetAllPoints()
	sb.track:SetColorTexture(1, 1, 1, 0.06)
	sb.thumb = sb:CreateTexture(nil, "ARTWORK")
	sb.thumb:SetSize(8, 30)
	sb.thumb:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.7)
	if sb.SetThumbTexture then sb:SetThumbTexture(sb.thumb) end
	sb:SetScript("OnValueChanged", function(_, v)
		if co.syncing then return end
		local nv = math.floor((v or 0) + 0.5)
		if nv ~= co.off then
			co.off = nv
			Map.GuideFill()
		end
	end)
	if sb.EnableMouseWheel then sb:EnableMouseWheel(true) end
	sb:SetScript("OnMouseWheel", function(_, delta) GuideScroll(delta) end)
	sb:Hide()
	p.bar = sb
	p.rows = {}
	if p.EnableMouseWheel then p:EnableMouseWheel(true) end
	p:SetScript("OnMouseWheel", function(_, delta) GuideScroll(delta) end)
	-- nome de item que o jogo ainda não tinha ("item 15417"): refaz quando chegar
	p:RegisterEvent("GET_ITEM_INFO_RECEIVED")
	p:SetScript("OnEvent", function(self)
		if not self:IsShown() or self.pending then return end
		self.pending = true
		local function Again() self.pending = false; Map.GuideFill() end
		if C_Timer and C_Timer.After then C_Timer.After(0.3, Again) else Again() end
	end)
	-- embaixo: o nível e a pesca de cada zona no mapa; desmarcar tudo
	local tags = CreateFrame("Button", nil, p)
	tags:SetSize(180, 20)
	tags:SetPoint("BOTTOMLEFT", 8, 8)
	tags.box = tags:CreateTexture(nil, "BORDER")
	tags.box:SetSize(11, 11)
	tags.box:SetPoint("LEFT", 0, 0)
	PaintTex(tags.box, C.line)
	tags.mark = tags:CreateTexture(nil, "ARTWORK")
	tags.mark:SetSize(5, 5)
	tags.mark:SetPoint("CENTER", tags.box, "CENTER")
	PaintTex(tags.mark, C.gold)
	tags.text = UI.Label(tags, L.MAP_G_TAGS, "GameFontHighlightSmall", C.text)
	tags.text:SetPoint("LEFT", 17, 0)
	tags:SetScript("OnClick", function()
		D().zoneTags = not D().zoneTags
		Map.GuideFill()
		Map.GuideDraw()
	end)
	tags:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(L.MAP_G_TAGS, 1, 1, 1)
		GameTooltip:AddLine(L.MAP_G_TAGS_TT, C.muted[1], C.muted[2], C.muted[3], true)
		GameTooltip:Show()
	end)
	tags:SetScript("OnLeave", function() GameTooltip:Hide() end)
	p.tags = tags
	local clear = CreateFrame("Button", nil, p)
	clear:SetSize(70, 20)
	clear:SetPoint("BOTTOMRIGHT", -8, 8)
	clear.text = UI.Label(clear, L.MAP_G_CLEAR, "GameFontHighlightSmall", C.muted)
	clear.text:SetPoint("RIGHT", 0, 0)
	clear:SetScript("OnClick", function()
		D().guidePins = {}
		Map.GuideFill()
		Map.GuideDraw()
	end)
	p.clear = clear
	p:Hide()
	co.panel = p
	return p
end

-- ao lado esquerdo do mapa se couber; senão por cima da beira do mapa
local function GuidePlace(p)
	p:ClearAllPoints()
	local left = WorldMapFrame:GetLeft()
	local sc = WorldMapFrame.ScrollContainer
	-- tela cheia: não sobra lado de fora (ficava cortado na beira da tela)
	local max = WorldMapFrame.IsMaximized and WorldMapFrame:IsMaximized()
	if not max and left and left >= G_W + 6 then
		co.outside = true
		p:SetPoint("TOPRIGHT", WorldMapFrame, "TOPLEFT", -2, 0)
		p:SetPoint("BOTTOMRIGHT", WorldMapFrame, "BOTTOMLEFT", -2, 0)
	else
		co.outside = false
		p:SetPoint("TOPLEFT", sc, "TOPLEFT", 40, -4)
		p:SetPoint("BOTTOMLEFT", sc, "BOTTOMLEFT", 40, 4)
	end
end

------------------------------------------------------------------------
-- Painel ligado: o mapa (em janela) abre um pouco mais para a direita, para o
-- painel caber do lado de fora. Muda na mesma hora em que o mapa abre (antes de
-- a tela ser desenhada: sem piscar). Se você arrastou o mapa para um lugar seu
-- (Janelas), vale o seu lugar. Desligou o painel: volta para onde o jogo põe.
------------------------------------------------------------------------
local nudge = {}
Map.Nudge = nudge -- (para os testes)
function Map.GuideNudge()
	local f = WorldMapFrame
	if nudge.busy or not (f and f:IsShown()) then return end
	if (f.IsMaximized and f:IsMaximized()) or (NS.Windows and NS.Windows.Saved and NS.Windows.Saved(f)) then
		nudge.home = nil
		return
	end
	if not GuideOn() then
		local h = nudge.home
		nudge.home = nil
		if h then
			nudge.busy = true
			pcall(function()
				f:ClearAllPoints()
				f:SetPoint(h[1], h[2] or UIParent, h[3] or h[1], h[4] or 0, h[5] or 0)
			end)
			nudge.busy = false
		end
		return
	end
	local left, top, right = f:GetLeft(), f:GetTop(), f:GetRight()
	if not (left and top and right) then return end
	local need = G_W + 8 - left
	if need <= 0 then return end
	-- só se couber inteiro na tela (senão o painel fica por cima da beira do mapa)
	local us, fs = UIParent:GetEffectiveScale() or 1, f:GetEffectiveScale() or 1
	if right + need > (UIParent:GetWidth() or 0) * us / fs - 4 then return end
	nudge.home = { f:GetPoint(1) }
	nudge.busy = true
	pcall(function()
		f:ClearAllPoints()
		f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left + need, top)
	end)
	nudge.busy = false
end

------------------------------------------------------------------------
-- O botão redondo (na coluna de botões do mapa)
------------------------------------------------------------------------
local function PlaceButton(b)
	local sc = WorldMapFrame.ScrollContainer
	local sl, st = sc:GetLeft(), sc:GetTop()
	local lowest, lowB
	local function Check(f)
		if f == b or f == co.layer or f == co.panel or f == zbadge or type(f) ~= "table" or not (f.IsShown and f:IsShown()) then return end
		local l, t, bt = f:GetLeft(), f:GetTop(), f:GetBottom()
		local w, h = f:GetWidth(), f:GetHeight()
		if not (l and t and bt and w and h and sl and st) then return end
		if w >= 16 and w <= 48 and h >= 16 and h <= 48 and math.abs(l - sl) < 40 and t <= st + 4 and t > st - 260 then
			if not lowB or bt < lowB then lowest, lowB = f, bt end
		end
	end
	for _, f in ipairs(WorldMapFrame.overlayFrames or {}) do Check(f) end
	for _, f in ipairs({ sc:GetChildren() }) do Check(f) end
	for _, f in ipairs({ WorldMapFrame:GetChildren() }) do Check(f) end
	b:ClearAllPoints()
	if lowest then
		b:SetPoint("TOP", lowest, "BOTTOM", 0, -2)
	else
		b:SetPoint("TOPLEFT", sc, "TOPLEFT", 4, -4)
	end
	b.placed = lowest ~= nil
end
Map.PlaceButton = PlaceButton

local function BtnTip(b)
	GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
	GameTooltip:AddLine(L.MAP_G_TITLE, C.gold[1], C.gold[2], C.gold[3])
	GameTooltip:AddLine(L.MAP_G_TT, 0.9, 0.9, 0.9, true)
	GameTooltip:AddLine(" ")
	local c = GuideOn() and C.on or C.muted
	GameTooltip:AddLine(GuideOn() and L.MAP_G_BTN_ON or L.MAP_G_BTN_OFF, c[1], c[2], c[3])
	GameTooltip:Show()
end

local function GuideButton()
	if co.btn then return co.btn end
	local sc = WorldMapFrame.ScrollContainer
	local b = CreateFrame("Button", "EngenhocaMapCalloutsButton", sc)
	b:SetSize(31, 31)
	b:SetFrameLevel(CoLayer():GetFrameLevel() + 10)
	b.bg = b:CreateTexture(nil, "BACKGROUND")
	b.bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	b.bg:SetSize(24, 24)
	b.bg:SetPoint("CENTER", 0, 1)
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetTexture(CO_ICON)
	b.icon:SetSize(18, 18)
	b.icon:SetPoint("CENTER", 0, 1)
	b.mask = b:CreateMaskTexture()
	b.mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	b.mask:SetAllPoints(b.icon)
	if b.icon.AddMaskTexture then b.icon:AddMaskTexture(b.mask) end
	-- aceso quando o painel está aberto
	b.glow = b:CreateTexture(nil, "BORDER")
	b.glow:SetTexture(CIRCLE)
	b.glow:SetBlendMode("ADD")
	b.glow:SetVertexColor(1, 0.82, 0.3, 0.55)
	b.glow:SetSize(30, 30)
	b.glow:SetPoint("CENTER", 0, 1)
	b.border = b:CreateTexture(nil, "OVERLAY")
	b.border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	b.border:SetSize(50, 50)
	b.border:SetPoint("TOPLEFT")
	b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
	if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
	b:SetScript("OnClick", function(self)
		D().guide = not GuideOn()
		Map.GuideUpdate()
		BtnTip(self)
	end)
	b:SetScript("OnEnter", BtnTip)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	co.btn = b
	return b
end

-- botão, painel e marcadores do mapa aberto
function Map.GuideUpdate()
	if not (WorldMapFrame and WorldMapFrame.ScrollContainer and NS.db) then return end
	local map = WorldMapFrame:GetMapID()
	pcall(Map.GuideNudge)
	if D().enabled == false or not map then
		if co.btn then co.btn:Hide() end
		if co.panel then co.panel:Hide() end
		if co.layer then co.layer:Hide() end
		return
	end
	local b = GuideButton()
	PlaceButton(b)
	b:Show()
	b.glow:SetShown(GuideOn())
	local p = GuidePanel()
	if GuideOn() then
		GuidePlace(p)
		p:Show()
		Map.GuideFill()
	else
		p:Hide()
		co.lit = nil
	end
	Map.GuideDraw()
end
Map.Callouts = co -- (para os testes)

------------------------------------------------------------------------
-- O nível e a pesca embaixo do nome da região (o nome grande que o jogo mostra
-- ao passar o mouse); sem achar esse nome, fica a dica de sempre.
------------------------------------------------------------------------
local areaLabel, areaText, zoneByName
local function AreaLabel()
	if areaLabel then return areaLabel end
	-- (procura de novo até achar: o jogo cria o nome depois)
	for dp in pairs(WorldMapFrame.dataProviders or {}) do
		local lb = type(dp) == "table" and rawget(dp, "Label")
		local nm = type(lb) == "table" and rawget(lb, "Name")
		if type(nm) == "table" and nm.GetText then areaLabel = lb break end
	end
	return areaLabel
end

function Map.AreaLine()
	local lb = AreaLabel()
	if not lb then return false end
	if not areaText then
		areaText = lb:CreateFontString(nil, "OVERLAY")
		OutlineFont(areaText, 13)
		if areaText.SetJustifyH then areaText:SetJustifyH("CENTER") end
	end
	local name = lb:IsShown() and lb.Name:IsShown() and lb.Name:GetText()
	if not zoneByName then
		zoneByName = {}
		for id in pairs(ZONES) do zoneByName[Map.ZoneName(id)] = id end
	end
	local zone = name and zoneByName[name]
	if not zone or D().zoneInfo == false or D().enabled == false then areaText:Hide() return true end
	local lo, hi, fish, clean = Map.ZoneInfo(zone)
	local parts = {}
	if lo and hi then parts[#parts + 1] = string.format(L.MAP_LV_SHORT, lo, hi) end
	if fish then parts[#parts + 1] = FishText({ fish = fish, clean = clean }, FishingSkill()) end
	local desc = rawget(lb, "Description")
	local below = (type(desc) == "table" and desc.IsShown and desc:IsShown() and (desc:GetText() or "") ~= "") and desc or lb.Name
	areaText:ClearAllPoints()
	areaText:SetPoint("TOP", below, "BOTTOM", 0, -2)
	areaText:SetText(table.concat(parts, "  ·  "))
	areaText:Show()
	return true
end
Map.AreaTextFS = function() return areaText end -- (para os testes)

------------------------------------------------------------------------
-- Coleta no mapa da zona: cardumes de peixe (se você pesca), ervas e minérios
-- (das profissões que você tem, os que ainda dão perícia). Pontos do banco do
-- Classic (ProfissoesDados: D.pins).
------------------------------------------------------------------------
local gp = { list = {}, used = 0 }
local GP_MAX, GP_SIZE = 400, 14
local function GatherPinsOn() return NS.db and D().enabled ~= false and D().gatherPins ~= false end

local function GPTip(self)
	GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
	local PR = NS.Prof
	local name = PR and PR.ItemName and PR.ItemName(self.item) or tostring(self.item)
	if self.kind == "spot" then
		GameTooltip:AddLine(L.MAP_GP_SPOT, 1, 1, 1)
		local _, _, fish, clean = Map.ZoneInfo(self.map)
		if fish then GameTooltip:AddLine(FishText({ fish = fish, clean = clean }, FishingSkill())) end
	elseif self.kind == "fish" then
		GameTooltip:AddLine(L.MAP_GP_FISH, 1, 1, 1)
		GameTooltip:AddLine(name, C.muted[1], C.muted[2], C.muted[3])
	else
		GameTooltip:AddLine(name, 1, 1, 1)
		GameTooltip:AddLine(string.format(L.MAP_GP_NODE, L["MAP_CO_G_" .. self.kind], self.req), C.muted[1], C.muted[2], C.muted[3])
	end
	GameTooltip:AddLine(L.MAP_GP_FROM, C.muted[1], C.muted[2], C.muted[3])
	GameTooltip:Show()
end

local function GPPin(i)
	local p = gp.list[i]
	if p then return p end
	local canvas = Canvas()
	p = CreateFrame("Frame", nil, canvas)
	p:SetSize(GP_SIZE, GP_SIZE)
	p:SetFrameStrata((canvas.GetFrameStrata and canvas:GetFrameStrata()) or "HIGH")
	p:SetFrameLevel(PinLevel())
	p.bg = p:CreateTexture(nil, "BACKGROUND")
	p.bg:SetTexture(CIRCLE)
	p.bg:SetVertexColor(0, 0, 0, 0.65)
	p.bg:SetPoint("CENTER")
	p.bg:SetSize(GP_SIZE + 3, GP_SIZE + 3)
	p.icon = p:CreateTexture(nil, "ARTWORK")
	p.icon:SetAllPoints()
	p.mask = p:CreateMaskTexture()
	p.mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
	p.mask:SetAllPoints(p.icon)
	if p.icon.AddMaskTexture then p.icon:AddMaskTexture(p.mask) end
	-- só o mouse por cima (a dica); o clique/arrastar continua sendo do mapa
	if p.SetMouseMotionEnabled then
		p:SetMouseMotionEnabled(true)
		if p.SetMouseClickEnabled then p:SetMouseClickEnabled(false) end
	else
		p:EnableMouse(true)
	end
	p:SetScript("OnEnter", GPTip)
	p:SetScript("OnLeave", function() GameTooltip:Hide() end)
	gp.list[i] = p
	return p
end

function Map.UpdateGatherPins()
	for i = 1, gp.used do gp.list[i]:Hide() end
	gp.used = 0
	if not (WorldMapFrame and GatherPinsOn()) then return end
	local map = WorldMapFrame:GetMapID()
	local PD, PR = NS.ProfData, NS.Prof
	local list = map and PD and PD.pins and PD.pins[map]
	if not list then return end
	local canvas = Canvas()
	local W, H = canvas:GetWidth(), canvas:GetHeight()
	local s = PinScale()
	local skill = {}
	for _, e in ipairs(list) do
		local kind, item, req, pts = e[1], e[2], e[3], e[4]
		local sk = kind == "spot" and "fish" or kind
		if skill[sk] == nil then skill[sk] = GatherSkill(sk) or false end
		skill[kind] = skill[sk]
		local S = skill[kind]
		if S and (kind == "fish" or kind == "spot" or (req <= S and req + 100 > S)) then
			-- anzol: onde pescar (beira d'água); cardume: o peixe dele
			local icon = (kind ~= "spot" and PR and PR.ItemIcon and item > 0 and PR.ItemIcon(item)) or FISH_ICON
			for i = 1, #pts - 5, 6 do
				if gp.used >= GP_MAX then break end
				local x, y = tonumber(pts:sub(i, i + 2)) / 1000, tonumber(pts:sub(i + 3, i + 5)) / 1000
				gp.used = gp.used + 1
				local p = GPPin(gp.used)
				p.kind, p.item, p.req, p.map = kind, item, req, map
				p.icon:SetTexture(icon)
				p:SetScale(s)
				p:ClearAllPoints()
				p:SetPoint("CENTER", canvas, "TOPLEFT", W * x / s, -H * y / s)
				p:Show()
			end
		end
	end
end
Map.GatherPins = gp -- (para os testes)

------------------------------------------------------------------------
-- Ligar no mapa do jogo
------------------------------------------------------------------------
local hooked
local function Hook()
	if hooked or not (WorldMapFrame and WorldMapFrame.GetCanvas) then return end
	hooked = true
	local function Changed()
		Map.Refresh()
		pcall(Map.UpdateBadge)
		pcall(Map.GuideUpdate)
		pcall(Map.UpdateGatherPins)
	end
	hooksecurefunc(WorldMapFrame, "OnMapChanged", Changed)
	-- o jogo e o Questie criam ícones de voo depois do nosso Refresh: esconde de novo
	if WorldMapFrame.AcquirePin then
		hooksecurefunc(WorldMapFrame, "AcquirePin", Map.HideGameFlightsSoon)
	end
	if WorldMapFrame.OnCanvasScaleChanged then hooksecurefunc(WorldMapFrame, "OnCanvasScaleChanged", Map.Rescale) end
	WorldMapFrame:HookScript("OnSizeChanged", Map.Rescale)
	-- tela cheia / janela: o painel muda de lugar (depois de o jogo ajeitar o mapa)
	local function Replace()
		if C_Timer and C_Timer.After then C_Timer.After(0, function() pcall(Map.GuideUpdate) end)
		else pcall(Map.GuideUpdate) end
	end
	for _, fn in ipairs({ "Maximize", "Minimize" }) do
		if type(WorldMapFrame[fn]) == "function" then hooksecurefunc(WorldMapFrame, fn, Replace) end
	end
	WorldMapFrame:HookScript("OnSizeChanged", Replace)
	WorldMapFrame:HookScript("OnShow", Changed)
	hooksecurefunc(WorldMapFrame, "SetPoint", function() if not nudge.busy then pcall(Map.GuideNudge) end end)
	WorldMapFrame:HookScript("OnHide", function()
		HideTip()
		co.lit = nil
	end)
	-- clique: o mapa tem ícones de outros addons e do jogo que recebem o mouse e
	-- "roubam" o clique; por isso a Engenhoca olha o botão do mouse direto (apertou
	-- e soltou em cima do nosso ícone, sem arrastar o mapa)
	local downMap, downX, downY, wasDown
	local function ClickPoll()
		local down = IsMouseButtonDown and IsMouseButtonDown("LeftButton")
		if down and not wasDown then
			if hovered then
				downMap = WorldMapFrame:GetMapID()
				downX, downY = GetCursorPosition()
			else
				downMap = nil
			end
		elseif wasDown and not down and downMap then
			local start = downMap
			downMap = nil
			local x, y = GetCursorPosition()
			if math.abs(x - downX) <= 5 and math.abs(y - downY) <= 5
				and WorldMapFrame:GetMapID() == start and hovered then
				Click()
			end
		end
		wasDown = down
	end
	Map.ClickPoll = ClickPoll -- (para os testes)
	local areaAt = 0
	local function AreaTick()
		local now = GetTime and GetTime() or 0
		if now >= areaAt and now - areaAt < 0.1 then return end
		areaAt = now
		pcall(Map.AreaLine)
	end
	local driver = CreateFrame("Frame", nil, WorldMapFrame)
	driver:SetScript("OnUpdate", function()
		Hover()
		ClickPoll()
		Map.GuideTick()
		AreaTick()
	end)

	Map.Refresh()
end

function Map.Apply()
	Hook()
	if WorldMapFrame and WorldMapFrame:IsShown() then Map.Refresh(); pcall(Map.UpdateBadge); pcall(Map.GuideUpdate); pcall(Map.UpdateGatherPins) end
end

local prevLogin = NS.OnLogin
NS.OnLogin = function()
	if prevLogin then prevLogin() end
	-- (2.14.4: a coleta no mapa da zona passou a vir do painel; quem tinha o padrão antigo, ligado, fica desligado)
	if NS.db and NS.db.map and not NS.db.map.gp2 then
		NS.db.map.gp2 = true
		NS.db.map.gatherPins = false
	end
	Map.Apply()
	-- o Questie termina de carregar depois: tenta algumas vezes
	local tries = 0
	local function Try()
		tries = tries + 1
		if not Map.QuestieFlights() and tries < 10 and C_Timer and C_Timer.After then C_Timer.After(3, Try) end
	end
	Try()
end

-- mapa carregado depois (em alguns clientes ele só carrega ao abrir)
local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(_, _, name)
	if name == "Blizzard_WorldMap" and NS.db then Map.Apply() end
end)

-- /engenhoca icones: quais símbolos do jogo existem neste cliente
local function IconReport()
	NS.Print(L.DIAG_ICONS)
	local seen, names = {}, {}
	for _, st in pairs(STYLE) do
		for _, a in ipairs(st.atlas) do
			if not seen[a] then seen[a] = true; names[#names + 1] = a end
		end
	end
	for _, f in pairs(FACTION_ATLAS) do
		for _, a in pairs(f) do
			if not seen[a] then seen[a] = true; names[#names + 1] = a end
		end
	end
	table.sort(names)
	for _, a in ipairs(names) do
		print("   " .. a .. ": " .. (HasAtlas(a) and "sim" or "NÃO"))
	end
	local kinds = {}
	for k in pairs(STYLE) do kinds[#kinds + 1] = k end
	table.sort(kinds)
	for _, k in pairs(STYLE) do
		local files = {}
		for _, f in ipairs(k.file or {}) do files[#files + 1] = f end
		for _, f in pairs(k.factionFile or {}) do files[#files + 1] = f end
		for _, f in ipairs(files) do
			print("   " .. f .. ": " .. (GetFileIDFromPath and (HasFile(f) and "sim" or "NÃO") or "(não dá para conferir)"))
		end
	end
	for _, k in ipairs(kinds) do
		print("   -> " .. k .. " usa: " .. tostring(FileOf(STYLE[k]) or AtlasOf(STYLE[k]) or "(nenhum)"))
	end
end
-- /engenhoca revelar: o mapa aberto tem as partes não exploradas na lista?
local function RevealReport()
	local id = WorldMapFrame and WorldMapFrame:GetMapID()
	local art = id and C_Map.GetMapArtID and C_Map.GetMapArtID(id)
	local zone = art and NS.RevealData and NS.RevealData[art]
	local n = 0
	for _ in pairs(zone or {}) do n = n + 1 end
	print(("Engenhoca mapa inteiro: ligado=%s  Leatrix revelando=%s  mapa=%s arte=%s  áreas na lista=%d  desenhadas agora=%d"):format(
		tostring(D().enabled and D().reveal), tostring(Map.LeatrixReveal()), tostring(id), tostring(art), n, Map.revealCount))
end

NS.Slash = NS.Slash or {}
NS.Slash.revelar = RevealReport
NS.Slash.reveal = RevealReport
NS.Slash.icones = IconReport
NS.Slash.icons = IconReport

------------------------------------------------------------------------
-- Exemplos da aba Mapa: um pedacinho de mapa com os ícones de verdade
------------------------------------------------------------------------
local PARCH_TOP, PARCH_BOT = { 0.50, 0.41, 0.27, 1 }, { 0.38, 0.30, 0.19, 1 }

local function Parchment(p, inset)
	local bg = p:CreateTexture(nil, "BORDER", nil, 1)
	bg:SetPoint("TOPLEFT", inset, -inset - 16)
	bg:SetPoint("BOTTOMRIGHT", -inset, inset)
	UI.Gradient(bg, "VERTICAL", PARCH_BOT, PARCH_TOP)
	return bg
end

-- ícone de exemplo, desenhado igual ao do mapa (mesmos símbolos e cores)
local function SampleIcon(parent, kind, faction, text, rotation)
	local st = STYLE[kind]
	local f = CreateFrame("Frame", nil, parent)
	f.kind = kind
	f:SetSize(st.size, st.size)
	local icon = f:CreateTexture(nil, "ARTWORK")
	icon:SetAllPoints()
	local file = FileOf(st)
	local ff = st.factionFile and st.factionFile[faction]
	if ff and HasFile(ff) then file = ff end
	if st.atlasFirst and AtlasOf(st) then file = nil end
	if file then
		icon:SetTexture(file)
		icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		if f.CreateMaskTexture then
			local mask = f:CreateMaskTexture()
			mask:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
			mask:SetAllPoints(icon)
			icon:AddMaskTexture(mask)
		end
	else
		local atlas = FACTION_ATLAS[kind] and FACTION_ATLAS[kind][faction]
		if not (atlas and HasAtlas(atlas)) then atlas = AtlasOf(st) end
		if atlas then
			icon:SetAtlas(atlas)
			if st.tint then icon:SetVertexColor(st.tint[1], st.tint[2], st.tint[3]) end
		else
			icon:SetTexture(CIRCLE)
		end
	end
	if st.arrow then pcall(icon.SetRotation, icon, rotation or 0) end
	if text then
		f.label = f:CreateFontString(nil, "OVERLAY")
		f.label:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "OUTLINE")
		f.label:SetPoint("TOP", f, "BOTTOM", 0, 0)
		f.label:SetText(text)
		f.label:SetTextColor(st.color[1], st.color[2], st.color[3])
	end
	return f
end

local function IconsPreview(card)
	local p = UI.Preview(card)
	local bg = Parchment(p, 1)
	local area = CreateFrame("Frame", nil, p)
	area:SetAllPoints(bg)
	local fac = MyFaction() or "A"
	local list = {
		{ SampleIcon(area, "dungeon", nil), 0.22, 0.28 },
		{ SampleIcon(area, "exit", nil, L.PV_MAP_EXIT, -0.8), 0.80, 0.22 },
		{ SampleIcon(area, "flight", fac), 0.52, 0.50 },
		{ SampleIcon(area, "travel", fac, L.PV_MAP_BOAT), 0.22, 0.66 },
		{ SampleIcon(area, "spirit", nil), 0.80, 0.68 },
	}
	local off = UI.PreviewOff(p)
	local open = UI.PreviewButton(p, L.PV_MAP_OPEN, function()
		if InCombatLockdown() then return end
		if ToggleWorldMap then ToggleWorldMap() elseif WorldMapFrame and ShowUIPanel then ShowUIPanel(WorldMapFrame) end
	end)
	open:SetFrameLevel(off:GetFrameLevel() + 1)
	UI.track[#UI.track + 1] = {
		Update = function()
			local w, h = NS.PREV_W - 2, card:GetHeight() - 24 - 17
			local k = D().size / 100
			for _, it in ipairs(list) do
				local f = it[1]
				f:SetShown(D()[CATEGORY[f.kind]] and true or false)
				f:SetScale(k)
				f:ClearAllPoints()
				f:SetPoint("CENTER", area, "TOPLEFT", w * it[2] / k, -(h - 30) * it[3] / k)
				if f.label then f.label:SetShown(D().labels and true or false) end
			end
			off:SetShown(not D().enabled)
		end,
	}
end
NS.Previews = NS.Previews or {}
NS.Previews.map = IconsPreview -- (o guia mostra o mesmo exemplo)

-- Aparência: metade "explorada" e metade "onde não fui" (escurecida, ou
-- escondida se a opção estiver desligada), com um ícone no tamanho escolhido
local function LookPreview(card)
	local p = UI.Preview(card)
	local half = (NS.PREV_W - 2) / 2
	local left = p:CreateTexture(nil, "BORDER", nil, 1)
	left:SetPoint("TOPLEFT", 1, -17)
	left:SetPoint("BOTTOMLEFT", 1, 1)
	left:SetWidth(half)
	UI.Gradient(left, "VERTICAL", PARCH_BOT, PARCH_TOP)
	local right = p:CreateTexture(nil, "BORDER", nil, 1)
	right:SetPoint("TOPLEFT", left, "TOPRIGHT")
	right:SetPoint("BOTTOMLEFT", left, "BOTTOMRIGHT")
	right:SetWidth(half)
	UI.Gradient(right, "VERTICAL", PARCH_BOT, PARCH_TOP)
	-- "relevo" (morrinhos e traços) dos dois lados; no lado escondido some
	local marks = {}
	for row = 0, 2 do
		for col = 0, 5 do
			local m = UI.Tex(p, "BORDER", { 0.24, 0.17, 0.09, 0.6 }, 2)
			m:SetSize(14 + ((row + col) % 3) * 6, 2)
			local x = 8 + col * 32 + (row % 2) * 10
			m:SetPoint("TOPLEFT", x, -34 - row * 22 - (col % 2) * 6)
			m.right = x > half
			marks[#marks + 1] = m
		end
	end
	local shade = UI.Tex(p, "BORDER", { 0, 0, 0, 1 }, 3)
	shade:SetAllPoints(right)
	local divider = UI.Tex(p, "BORDER", { 0.95, 0.85, 0.55, 0.7 }, 4)
	divider:SetWidth(1)
	divider:SetPoint("TOP", left, "TOPRIGHT", 0, 0)
	divider:SetPoint("BOTTOM", left, "BOTTOMRIGHT", 0, 0)
	-- faixa escura atrás dos nomes das metades, para ler bem
	local band = UI.Tex(p, "BORDER", { 0, 0, 0, 0.55 }, 5)
	band:SetPoint("BOTTOMLEFT", 1, 1)
	band:SetPoint("BOTTOMRIGHT", -1, 1)
	band:SetHeight(20)
	local l1 = UI.Label(p, L.PV_EXPLORED, "GameFontHighlightSmall", C.white)
	l1:SetPoint("BOTTOM", left, "BOTTOM", 0, 6)
	local l2 = UI.Label(p, "", "GameFontHighlightSmall", C.white)
	l2:SetPoint("BOTTOM", right, "BOTTOM", 0, 6)
	local dun = SampleIcon(p, "dungeon", nil)
	local exit = SampleIcon(p, "exit", nil, L.PV_MAP_EXIT, -0.8)
	UI.track[#UI.track + 1] = {
		Update = function()
			local k = D().size / 100
			dun:SetScale(k)
			dun:ClearAllPoints()
			dun:SetPoint("CENTER", p, "TOPLEFT", half * 0.5 / k, -92 / k)
			exit:SetScale(k)
			exit:ClearAllPoints()
			exit:SetPoint("CENTER", p, "TOPLEFT", (half * 1.5) / k, -86 / k)
			exit.label:SetShown(D().labels and true or false)
			local rev = D().reveal
			shade:SetShown(rev and true or false)
			shade:SetAlpha(D().darkness / 100)
			for _, m in ipairs(marks) do
				if m.right then m:SetShown(rev and true or false) end
			end
			l2:SetText(rev and L.PV_UNEXPLORED or L.PV_HIDDEN)
		end,
	}
end

------------------------------------------------------------------------
-- Aba Mapa
------------------------------------------------------------------------
local function Opt(key)
	return function() return D()[key] end,
		function(v)
			D()[key] = v and true or false
			Map.Apply()
			NS.Refresh()
		end
end

NS.AddPage({
	key = "map", order = 60.1, title = L.MAP_TAB, sub = L.MAP_SUB, group = "map", short = L.MAP_SHORT,
	icon = "Interface\\Icons\\INV_Misc_Map_01", desc = L.MAP_DESC,
	build = function(body, f)
		NS.HeaderSwitch(f, function() return D().enabled end, function(v)
			D().enabled = v
			Map.Apply()
			NS.Refresh()
		end)

		local icons = NS.CardAt(body, L.SEC_MAP_ICONS, 0, 300)
		local y = -40
		for _, o in ipairs({
			{ "dungeons", L.M_DUNGEONS }, { "exits", L.M_EXITS }, { "flights", L.M_FLIGHTS },
			{ "travel", L.M_TRAVEL }, { "spirits", L.M_SPIRITS },
		}) do
			local get, set = Opt(o[1])
			UI.Check(icons, o[2], get, set):SetPoint("TOPLEFT", 14, y)
			y = y - 26
		end
		do
			-- (explicação na dica: texto longo embaixo encavalava no de baixo)
			local function Tip(chk, title, tt)
				chk:HookScript("OnEnter", function(self)
					GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
					GameTooltip:AddLine(title, 1, 1, 1)
					GameTooltip:AddLine(tt, C.muted[1], C.muted[2], C.muted[3], true)
					GameTooltip:Show()
				end)
				chk:HookScript("OnLeave", function() GameTooltip:Hide() end)
				return chk
			end
			local get, set = Opt("zoneInfo")
			Tip(UI.Check(icons, L.MAP_ZONEINFO, get, set), L.MAP_ZONEINFO, L.MAP_ZONEINFO_TT):SetPoint("TOPLEFT", 14, y)
			y = y - 26
			local tg = UI.Check(icons, L.MAP_G_TAGS, function() return D().zoneTags end, function(v)
				D().zoneTags = v and true or false
				pcall(Map.GuideFill)
				pcall(Map.GuideDraw)
				NS.Refresh()
			end)
			Tip(tg, L.MAP_G_TAGS, L.MAP_G_TAGS_TT):SetPoint("TOPLEFT", 14, y)
			y = y - 26
			local sl = UI.Label(icons, L.MAP_TAGSTYLE, "GameFontHighlightSmall", C.muted)
			sl:SetPoint("TOPLEFT", 28, y - 6)
			UI.Chips(icons, 84, y, 166, { { "side", L.MAP_TAGSTYLE_SIDE }, { "over", L.MAP_TAGSTYLE_OVER } },
				function() return D().tagStyle == "over" and "over" or "side" end,
				function(v)
					D().tagStyle = v
					pcall(Map.GuideDraw)
					NS.Refresh()
				end)
			y = y - 34
			get, set = Opt("gatherPins")
			Tip(UI.Check(icons, L.MAP_GP, get, set), L.MAP_GP, L.MAP_GP_TT):SetPoint("TOPLEFT", 14, y)
		end
		IconsPreview(icons)

		local look = NS.CardAt(body, L.SEC_MAP_LOOK, -310, 236)
		local size = UI.Slider(look, L.M_SIZE, 60, 160, 10,
			function() return D().size end,
			function(v)
				D().size = v
				Map.Rescale()
			end,
			function(v) return string.format("%d%%", v) end)
		size:SetPoint("TOPLEFT", 14, -40)
		size:SetPoint("RIGHT", look, "RIGHT", NS.PREV_R, 0)
		local get, set = Opt("labels")
		UI.Check(look, L.M_LABELS, get, set):SetPoint("TOPLEFT", 14, -88)
		get, set = Opt("reveal")
		UI.Check(look, L.M_REVEAL, get, set):SetPoint("TOPLEFT", 14, -114)
		local dark = UI.Slider(look, L.M_DARKNESS, 10, 80, 5,
			function() return D().darkness end,
			function(v)
				D().darkness = v
				Map.Reveal()
			end,
			function(v) return string.format("%d%%", v) end)
		dark:SetPoint("TOPLEFT", 14, -146)
		dark:SetPoint("RIGHT", look, "RIGHT", NS.PREV_R, 0)
		local tl = UI.TipLabel(look, L.MAP_TIPD, L.MAP_TIPD_TT)
		tl:SetPoint("TOPLEFT", 14, -204)
		UI.Chips(look, 110, -196, 84, { { "short", L.MAP_TIPD_SHORT }, { "full", L.MAP_TIPD_FULL }, { "off", L.MAP_TIPD_OFF } },
			function() return D().tipDetail or "short" end, function(v)
				D().tipDetail = v
				NS.Refresh()
			end)
		LookPreview(look)

		local note = UI.Label(body, "", "GameFontHighlightSmall", C.warn)
		note:SetPoint("TOPLEFT", 2, -558)
		note:SetPoint("RIGHT", body, "RIGHT", 0, 0)
		note:SetSpacing(2)
		local open = UI.Button(body, 220, 26, L.BTN_MAP_LEATRIX)
		open:SetScript("OnClick", function()
			if SlashCmdList and SlashCmdList.Leatrix_Maps then SlashCmdList.Leatrix_Maps("") end
		end)
		UI.track[#UI.track + 1] = {
			Update = function()
				local icons, rev = Map.LeatrixIcons(), D().reveal and Map.LeatrixReveal()
				local t = {}
				if icons then t[#t + 1] = L.MAP_LEATRIX end
				if rev then t[#t + 1] = L.MAP_LEATRIX_REVEAL end
				note:SetText(table.concat(t, "\n\n"))
				open:ClearAllPoints()
				open:SetPoint("TOPLEFT", note, "BOTTOMLEFT", 0, -10)
				open:SetShown((icons or rev) and true or false)
			end,
		}
	end,
})
