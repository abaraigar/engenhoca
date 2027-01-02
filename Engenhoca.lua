-- Engenhoca
-- Janela com abas na lateral:
--   Cliques  = curar/dissipar/marcar clicando na barra de vida (Clicks.lua)
--   Contorno = destaque nativo do personagem (CVars findYourself*)
--   Tela     = contador de FPS/ping e posições
-- Botão flutuante: clique abre a janela, direito liga/desliga o contorno.
local ADDON, NS = ...
local L = NS.L
NS.VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version"))
	or (GetAddOnMetadata and GetAddOnMetadata(ADDON, "Version"))
	or "1.0.73"

-- Detecta se o modo Controle nativo do WoW Forever (ou ConsolePort) está ativo
function NS.IsGamepadActive()
	if C_GamePad and C_GamePad.IsEnabled then
		local ok, en = pcall(C_GamePad.IsEnabled)
		if ok and en then return true end
	end
	if GetCVarBool then
		local ok, en = pcall(GetCVarBool, "GamePadEnable")
		if ok and en then return true end
	end
	if rawget(_G, "ConsolePort") ~= nil then return true end
	return false
end

-- Interface de Controle do jogo NA TELA (cruzes no lugar da barra clássica)?
-- GamePadEnable / C_GamePad.IsEnabled ficam ligados mesmo jogando no teclado, então o sinal é o que
-- o jogo mostra: no Controle ele esconde a barra 1 clássica (ActionButton1). Em veículo, batalha de
-- mascote ou com a interface escondida (Alt+Z) a barra some por outro motivo -> vale a última resposta.
local padUICache = nil
function NS.IsPadUI()
	if rawget(_G, "ConsolePort") ~= nil then return true end
	local ab1 = rawget(_G, "ActionButton1")
	if ab1 and ab1.IsVisible then
		local uip = rawget(_G, "UIParent")
		local HV, HO = rawget(_G, "HasVehicleActionBar"), rawget(_G, "HasOverrideActionBar")
		local special = (uip and uip.IsVisible and not uip:IsVisible())
			or (HV and HV()) or (HO and HO())
			or (C_PetBattles and C_PetBattles.IsInBattle and C_PetBattles.IsInBattle())
		if not special then
			padUICache = not ab1:IsVisible()
			return padUICache
		end
		if padUICache ~= nil then return padUICache end
	end
	return NS.IsGamepadActive()
end

local FLAT = "Interface\\Buttons\\WHITE8X8"
local ICON = "Interface\\Icons\\Trade_Engineering" -- (engrenagem: "Engenhoca")

local C = {
	gold    = { 0.86, 0.68, 0.30 },
	dim     = { 0.42, 0.32, 0.15 },
	line    = { 0.24, 0.19, 0.12 },
	text    = { 0.93, 0.89, 0.80 },
	muted   = { 0.62, 0.57, 0.48 },
	white   = { 1.00, 0.96, 0.88 },
	bg      = { 0.07, 0.06, 0.05, 0.97 },
	bgTop   = { 0.095, 0.082, 0.068, 0.98 },
	bgBot   = { 0.045, 0.040, 0.034, 0.98 },
	sideTop = { 0.050, 0.043, 0.036, 1 },
	sideBot = { 0.022, 0.019, 0.016, 1 },
	panel   = { 0.13, 0.11, 0.09, 1 },
	panelTop = { 0.110, 0.094, 0.077, 0.96 },
	panelBot = { 0.070, 0.060, 0.050, 0.96 },
	btnTop  = { 0.170, 0.145, 0.115, 1 },
	goldTop = { 0.80, 0.60, 0.22, 1 },
	goldBot = { 0.44, 0.31, 0.10, 1 },
	inset   = { 0.03, 0.03, 0.02, 1 },
	knob    = { 0.96, 0.93, 0.86 },
	on      = { 0.42, 0.82, 0.38 },
	off     = { 0.40, 0.37, 0.33 },
	ally    = { 0.40, 0.85, 0.45 },
	enemy   = { 0.95, 0.36, 0.30 },
	warn    = { 1.00, 0.62, 0.20 },
}
NS.C = C
NS.FLAT = FLAT

local DEFAULTS = {
	enabled = true,
	mode = "always", -- "always" | "combat"
	outline = true,
	circle = false,
	icon = false,
	-- show = false: a Engenhoca fica no minimapa (botão de addons do jogo);
	-- o botão flutuante virou opção (um atalho a mais na tela)
	button = { show = false, locked = false, point = "LEFT", rel = "LEFT", x = 12, y = -60 },
	fps = true,
	ping = true,
	perf = { point = "TOPLEFT", rel = "TOPLEFT", x = 12, y = -12 },
	lag = true, -- atraso do servidor e tempo do lançamento na barra do jogo
	iconAt = "map", -- ícone da Engenhoca: "map" (borda do minimapa) | "float" (solto na tela) | "both"
	mapAngle = 200, -- lugar do ícone em volta do minimapa (graus)
	perfScale = 1, -- tamanho do contador de FPS e ping
	barScale = 1,  -- tamanho das barras de combate (barrinha de ataque e textos)
	castbar = "game", -- barra de lançamento: "game" (a do jogo) | "tio" (a da Engenhoca)
	castPos = { x = 8, y = -219 }, -- centro da barra da Engenhoca em relação ao centro da tela
	swing = true, -- barra do ataque automático
	leaveBeside = true, -- botão de sair do voo na linha da barra de posturas (auras, formas...)
	-- barras da classe: on = no lugar escolhido; x = do meio da tela, y = do chão da tela
	classBars = { stance = { on = false, x = 0, y = 0 }, totem = { on = false, x = 0, y = 0 }, pet = { on = false, x = 0, y = 0 } },
	camera = {}, -- zoom / speed: nil = não mexe (fica o do jogo)
	clicks = { enabled = true, res = true }, -- res: clique de cura num aliado morto ressuscita
	chars = {}, -- cliques de cada personagem (Clicks.lua)
}
NS.DEFAULTS = DEFAULTS

local db

-- nome completo de quem está numa unidade. No Forever os nomes têm duas
-- partes ("Tio Ed"): UnitName devolve "Tio" e a 2ª parte onde viria o reino.
-- (o medidor, o saque e o chat usam o nome inteiro)
function NS.FullName(unit)
	if not unit then return nil end
	local ok, name, rest = pcall(UnitName, unit)
	if not ok or type(name) ~= "string" or (issecretvalue and (issecretvalue(name) or issecretvalue(rest))) then return nil end
	if type(rest) == "string" and rest ~= "" and not rest:find("[%-]") then return name .. " " .. rest end
	return name
end

function NS.Print(msg)
	DEFAULT_CHAT_FRAME:AddMessage("|cffdbad4cEngenhoca:|r " .. msg)
end
local Print = NS.Print

-- Lugar guardado pelo centro (x, y em relação ao meio da tela). Notebook 16:10 e
-- monitor 16:9 têm a mesma altura de interface mas larguras diferentes: o que fica
-- perto de uma borda (a seta junto do minimapa) escorregava para fora do lugar.
-- NS.StampPos grava junto o tamanho da tela; NS.ScreenPos devolve o lugar mantendo a
-- distância até a borda mais perto (perto do meio, fica igual). Sem tamanho
-- gravado (guardado antes), vale a tela larga comum (16:9).
function NS.StampPos(pos)
	if type(pos) == "table" and UIParent then
		pos.w = math.floor((UIParent:GetWidth() or 0) + 0.5)
		pos.h = math.floor((UIParent:GetHeight() or 0) + 0.5)
	end
	return pos
end
function NS.ScreenPos(p)
	local x, y = tonumber(p and p.x) or 0, tonumber(p and p.y) or 0
	local W, H = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
	local sw = tonumber(p and p.w) or H * 16 / 9
	local sh = tonumber(p and p.h) or H
	if sw > 0 and math.abs(x) > sw / 4 then x = x + (x > 0 and 1 or -1) * (W - sw) / 2 end
	if sh > 0 and math.abs(y) > sh / 4 then y = y + (y > 0 and 1 or -1) * (H - sh) / 2 end
	return x, y
end

local function CopyDefaults(src, dst)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			CopyDefaults(v, dst[k])
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
end

------------------------------------------------------------------------
-- Peças de desenho (usadas também pelo Clicks.lua)
------------------------------------------------------------------------
local UI = {}
NS.UI = UI
UI.track = nil -- lista onde os controles com Update são guardados

local function Track(w)
	if UI.track then UI.track[#UI.track + 1] = w end
	return w
end

function UI.Tex(parent, layer, color, sub)
	local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
	t:SetTexture(FLAT)
	if color then t:SetVertexColor(color[1], color[2], color[3], color[4] or 1) end
	return t
end
local Tex = UI.Tex

function UI.Paint(t, color, alpha)
	t:SetVertexColor(color[1], color[2], color[3], alpha or color[4] or 1)
end

-- Degradê. Em "VERTICAL" a primeira cor é a de BAIXO.
function UI.Gradient(tex, orientation, c1, c2)
	tex:SetTexture(FLAT)
	tex:SetVertexColor(1, 1, 1, 1)
	if CreateColor and tex.SetGradient then
		local ok = pcall(tex.SetGradient, tex, orientation,
			CreateColor(c1[1], c1[2], c1[3], c1[4] or 1), CreateColor(c2[1], c2[2], c2[3], c2[4] or 1))
		if ok then return end
	end
	if tex.SetGradientAlpha then
		local ok = pcall(tex.SetGradientAlpha, tex, orientation,
			c1[1], c1[2], c1[3], c1[4] or 1, c2[1], c2[2], c2[3], c2[4] or 1)
		if ok then return end
	end
	tex:SetVertexColor(c1[1], c1[2], c1[3], c1[4] or 1)
end

-- Borda de 4 texturas. offset > 0 = para fora.
function UI.Border(frame, color, offset, layer, sub)
	offset = offset or 0
	local function Edge()
		return Tex(frame, layer or "BORDER", color, sub)
	end
	local top, bottom, left, right = Edge(), Edge(), Edge(), Edge()
	top:SetPoint("TOPLEFT", -offset, offset)
	top:SetPoint("TOPRIGHT", offset, offset)
	top:SetHeight(1)
	bottom:SetPoint("BOTTOMLEFT", -offset, -offset)
	bottom:SetPoint("BOTTOMRIGHT", offset, -offset)
	bottom:SetHeight(1)
	left:SetPoint("TOPLEFT", top, "BOTTOMLEFT")
	left:SetPoint("BOTTOMLEFT", bottom, "TOPLEFT")
	left:SetWidth(1)
	right:SetPoint("TOPRIGHT", top, "BOTTOMRIGHT")
	right:SetPoint("BOTTOMRIGHT", bottom, "TOPRIGHT")
	right:SetWidth(1)
	return { top, bottom, left, right }
end

-- Sombra suave em volta
function UI.Shadow(frame)
	for i, a in ipairs({ 0.45, 0.28, 0.15, 0.07, 0.03 }) do
		UI.Border(frame, { 0, 0, 0, a }, i, "BACKGROUND", -8)
	end
end

-- Fundo com borda de 1 px (cores sólidas, dá para recolorir)
function UI.Box(f, edge, fill)
	f.edge = Tex(f, "BACKGROUND", edge)
	f.edge:SetAllPoints()
	f.fill = Tex(f, "BORDER", fill)
	f.fill:SetPoint("TOPLEFT", 1, -1)
	f.fill:SetPoint("BOTTOMRIGHT", -1, 1)
end
local Box = UI.Box

function UI.Label(parent, text, font, color)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetText(text or "")
	local c = color or C.text
	fs:SetTextColor(c[1], c[2], c[3])
	fs:SetJustifyH("LEFT")
	return fs
end
local Label = UI.Label

-- Cartão: fundo em degradê com borda fina e título opcional
function UI.Card(parent, title)
	local f = CreateFrame("Frame", nil, parent)
	f.edge = Tex(f, "BACKGROUND", C.line)
	f.edge:SetAllPoints()
	f.fill = f:CreateTexture(nil, "BORDER")
	f.fill:SetPoint("TOPLEFT", 1, -1)
	f.fill:SetPoint("BOTTOMRIGHT", -1, 1)
	UI.Gradient(f.fill, "VERTICAL", C.panelBot, C.panelTop)
	if title then
		f.title = Label(f, title, "GameFontNormal", C.gold)
		f.title:SetPoint("TOPLEFT", 14, -12)
	end
	return f
end

-- Botão. style: nil = comum, "primary" = dourado, "flat" = cor sólida
-- (para quem recolore o fundo, como as abas Aliados/Inimigos).
function UI.Button(parent, w, h, text, style)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(w, h)
	if style == "flat" then
		Box(b, C.line, C.panel)
	else
		b.edge = Tex(b, "BACKGROUND", style == "primary" and C.gold or C.line)
		b.edge:SetAllPoints()
		b.fill = b:CreateTexture(nil, "BORDER")
		b.fill:SetPoint("TOPLEFT", 1, -1)
		b.fill:SetPoint("BOTTOMRIGHT", -1, 1)
		if style == "primary" then
			UI.Gradient(b.fill, "VERTICAL", C.goldBot, C.goldTop)
		else
			UI.Gradient(b.fill, "VERTICAL", C.panelBot, C.btnTop)
		end
	end
	b.text = Label(b, text, "GameFontHighlight", style == "primary" and C.white or C.text)
	b.text:SetPoint("CENTER")
	b.text:SetJustifyH("CENTER")
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture(FLAT)
	hl:SetVertexColor(1, 1, 1, 0.07)
	hl:SetAllPoints(b.fill)
	return b
end
local Button = UI.Button

-- "X" desenhado (não depende da fonte); vermelho ao passar o mouse
function UI.CloseButton(parent, size)
	size = size or 22
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(size, size)
	b.bg = Tex(b, "BACKGROUND", { 1, 1, 1, 0 })
	b.bg:SetAllPoints()
	local bars, rotated = {}, true
	for _, angle in ipairs({ 45, -45 }) do
		local t = Tex(b, "ARTWORK", C.muted)
		t:SetSize(math.floor(size * 0.62), 2)
		t:SetPoint("CENTER")
		if not pcall(t.SetRotation, t, math.rad(angle)) then rotated = false end
		bars[#bars + 1] = t
	end
	local fallback
	if not rotated then
		for _, t in ipairs(bars) do t:Hide() end
		fallback = Label(b, "x", "GameFontHighlight", C.muted)
		fallback:SetPoint("CENTER")
	end
	local function Color(c)
		for _, t in ipairs(bars) do UI.Paint(t, c) end
		if fallback then fallback:SetTextColor(c[1], c[2], c[3]) end
	end
	b:SetScript("OnEnter", function()
		Color(C.enemy)
		b.bg:SetVertexColor(1, 1, 1, 0.06)
	end)
	b:SetScript("OnLeave", function()
		Color(C.muted)
		b.bg:SetVertexColor(1, 1, 1, 0)
	end)
	return b
end

-- Caixa de marcar, com explicação opcional embaixo
function UI.Check(parent, text, get, set, desc)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(400, desc and 36 or 22)
	local box = CreateFrame("Frame", nil, b)
	box:SetSize(18, 18)
	box:SetPoint("TOPLEFT", 0, -1)
	Box(box, C.line, C.inset)
	-- a marca mora DENTRO da caixinha (a caixinha é um quadro filho e
	-- ficaria por cima de qualquer textura do botão)
	local mark = box:CreateTexture(nil, "ARTWORK")
	mark:SetPoint("TOPLEFT", 4, -4)
	mark:SetPoint("BOTTOMRIGHT", -4, 4)
	UI.Gradient(mark, "VERTICAL", C.goldBot, C.goldTop)
	local fs = Label(b, text)
	fs:SetPoint("TOPLEFT", box, "TOPRIGHT", 10, -2)
	b.label = fs
	if desc then
		local d = Label(b, desc, "GameFontHighlightSmall", C.muted)
		d:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -3)
		d:SetPoint("RIGHT", b, "RIGHT", 0, 0)
		b.desc = d
	end
	-- a marca se redesenha na hora, mesmo que a página não chame NS.Refresh
	b:SetScript("OnClick", function() set(not get()); b.Update() end)
	b:SetScript("OnEnter", function() UI.Paint(box.edge, C.gold) end)
	b:SetScript("OnLeave", function() UI.Paint(box.edge, C.line) end)
	b.Update = function() mark:SetShown(get() and true or false) end
	return Track(b)
end

-- Escolha única em botões lado a lado
function UI.Chips(parent, x, y, w, options, get, set)
	local list = {}
	for _, o in ipairs(options) do
		local b = Button(parent, w, 26, o[2], "flat")
		b:SetPoint("TOPLEFT", x, y)
		b:SetScript("OnClick", function() set(o[1]) end)
		b.Update = function()
			local sel = get() == o[1]
			UI.Paint(b.edge, sel and C.gold or C.line)
			if sel then
				b.fill:SetVertexColor(C.gold[1] * 0.2, C.gold[2] * 0.2, C.gold[3] * 0.2, 1)
			else
				UI.Paint(b.fill, C.panel)
			end
			local c = sel and C.gold or C.muted
			b.text:SetTextColor(c[1], c[2], c[3])
		end
		Track(b)
		list[#list + 1] = b
		x = x + w + 8
	end
	return list
end

-- Chave liga/desliga (bolinha que desliza) com o texto ao lado
function UI.Switch(parent, get, set)
	local sw = CreateFrame("Button", nil, parent)
	sw:SetSize(128, 24)
	local track = CreateFrame("Frame", nil, sw)
	track:SetSize(42, 20)
	track:SetPoint("RIGHT")
	Box(track, C.line, C.inset)
	local knob = Tex(track, "ARTWORK", C.knob)
	knob:SetSize(14, 14)
	sw.text = Label(sw, "", "GameFontHighlight")
	sw.text:SetPoint("RIGHT", track, "LEFT", -8, 0)
	sw.text:SetJustifyH("RIGHT")
	sw:SetScript("OnClick", function() set(not get()); sw.Update() end)
	sw.Update = function()
		local on = get() and true or false
		local c = on and C.on or C.off
		UI.Paint(track.edge, c)
		track.fill:SetVertexColor(c[1] * 0.35, c[2] * 0.35, c[3] * 0.35, 1)
		knob:ClearAllPoints()
		if on then
			knob:SetPoint("RIGHT", -3, 0)
			UI.Paint(knob, C.knob)
		else
			knob:SetPoint("LEFT", 3, 0)
			UI.Paint(knob, C.muted)
		end
		sw.text:SetText(on and L.ON or L.OFF)
		sw.text:SetTextColor(c[1], c[2], c[3])
	end
	return Track(sw)
end

-- Tecla desenhada ("Shift", "Ctrl"...)
function UI.KeyCap(parent, text)
	local k = CreateFrame("Frame", nil, parent)
	Box(k, C.line, C.panel)
	local shine = Tex(k, "ARTWORK", { 1, 1, 1, 0.06 })
	shine:SetPoint("TOPLEFT", 1, -1)
	shine:SetPoint("TOPRIGHT", -1, -1)
	shine:SetHeight(1)
	k.text = Label(k, text, "GameFontHighlightSmall", C.text)
	k.text:SetPoint("CENTER", 0, 0)
	k:SetSize(math.max(30, math.ceil(k.text:GetStringWidth()) + 14), 18)
	return k
end

-- Barra deslizante: nome à esquerda, valor à direita, trilho dourado.
-- fmt(v) devolve o texto do valor. Rodinha do mouse também ajusta.
function UI.Slider(parent, text, min, max, step, get, set, fmt)
	local f = CreateFrame("Frame", nil, parent)
	f:SetSize(400, 40)
	local label = Label(f, text)
	label:SetPoint("TOPLEFT", 0, 0)
	local value = Label(f, "", "GameFontNormal", C.gold)
	value:SetPoint("TOPRIGHT", 0, 0)
	value:SetJustifyH("RIGHT")

	local s = CreateFrame("Slider", nil, f)
	s:SetOrientation("HORIZONTAL")
	s:SetPoint("TOPLEFT", 0, -20)
	s:SetPoint("TOPRIGHT", 0, -20)
	s:SetHeight(16)
	s:SetMinMaxValues(min, max)
	s:SetValueStep(step)
	if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
	local track = Tex(s, "BACKGROUND", C.inset)
	track:SetPoint("LEFT", 0, 0)
	track:SetPoint("RIGHT", 0, 0)
	track:SetHeight(6)
	local edge = Tex(s, "BACKGROUND", C.line, -1)
	edge:SetPoint("TOPLEFT", track, "TOPLEFT", -1, 1)
	edge:SetPoint("BOTTOMRIGHT", track, "BOTTOMRIGHT", 1, -1)
	s:SetThumbTexture(FLAT)
	local thumb = s:GetThumbTexture()
	thumb:SetSize(10, 16)
	thumb:SetVertexColor(C.knob[1], C.knob[2], C.knob[3], 1)
	local fill = s:CreateTexture(nil, "ARTWORK")
	fill:SetPoint("TOPLEFT", track, "TOPLEFT", 0, 0)
	fill:SetPoint("BOTTOMRIGHT", thumb, "CENTER", 0, -3)
	UI.Gradient(fill, "HORIZONTAL", C.goldBot, C.goldTop)

	local busy = false
	local function Show(v) value:SetText(fmt and fmt(v) or tostring(v)) end
	s:SetScript("OnValueChanged", function(_, v)
		if busy then return end
		v = math.floor(v / step + 0.5) * step
		set(v)
		f.Update()
	end)
	s:EnableMouseWheel(true)
	s:SetScript("OnMouseWheel", function(_, delta)
		local v = math.min(max, math.max(min, (s:GetValue() or min) + delta * step))
		s:SetValue(v)
	end)
	f.Update = function()
		local v = get()
		busy = true
		s:SetValue(v)
		busy = false
		Show(v)
	end
	f.slider = s
	f._padSlider = { s = s, min = min, max = max, step = step }
	return Track(f)
end

------------------------------------------------------------------------
-- Exemplos: um quadro à direita de cada cartão mostrando como a opção
-- funciona (desenho ao vivo, muda junto com as opções) e, quando faz
-- sentido, um botão de teste embaixo.
------------------------------------------------------------------------
NS.PREV_W = 200
NS.PREV_R = -(NS.PREV_W + 26) -- borda direita dos controles num cartão com exemplo

-- quadro do exemplo; sem "free", ocupa a direita do cartão
function UI.Preview(parent, free)
	local p = CreateFrame("Frame", nil, parent)
	if not free then
		p:SetPoint("TOPRIGHT", -12, -12)
		p:SetPoint("BOTTOMRIGHT", -12, 12)
	end
	p:SetWidth(NS.PREV_W)
	Box(p, C.line, { 0.035, 0.030, 0.025, 1 })
	if p.SetClipsChildren then p:SetClipsChildren(true) end
	p.caption = Label(p, L.EXAMPLE, "GameFontHighlightSmall", C.dim)
	p.caption:SetPoint("TOPLEFT", 7, -5)
	return p
end

-- botão de teste no pé do exemplo
function UI.PreviewButton(p, text, onClick)
	local b = Button(p, NS.PREV_W - 16, 22, text)
	b:SetPoint("BOTTOM", 0, 8)
	b:SetScript("OnClick", onClick)
	return b
end

-- texto "Desligado" por cima de um exemplo (some a opção está ligada)
function UI.PreviewOff(p)
	local f = CreateFrame("Frame", nil, p)
	f:SetAllPoints()
	f:SetFrameLevel(p:GetFrameLevel() + 20)
	local t = Tex(f, "OVERLAY", { 0, 0, 0, 0.6 })
	t:SetAllPoints()
	local l = Label(f, L.OFF, "GameFontNormal", C.muted)
	l:SetPoint("CENTER")
	return f
end

-- pergunta Sim/Não. A janela da Engenhoca fica na camada DIALOG, a mesma da
-- pergunta do jogo, e as duas no meio da tela: sem subir a pergunta, ela
-- abria escondida atrás da janela (trocar o idioma "não fazia nada")
function NS.Confirm(text, onYes)
	if not StaticPopup_Show then return nil end
	local d = StaticPopup_Show("ENGENHOCA_CONFIRM", text, nil, onYes)
	if d and d.SetFrameStrata then
		if not d.bugiHooked and d.HookScript then
			d.bugiHooked = true
			d:HookScript("OnHide", function(self)
				if self.bugiStrata then self:SetFrameStrata(self.bugiStrata); self.bugiStrata = nil end
			end)
		end
		d.bugiStrata = d.bugiStrata or (d.GetFrameStrata and d:GetFrameStrata()) or "DIALOG"
		d:SetFrameStrata("FULLSCREEN_DIALOG")
		if d.Raise then d:Raise() end
	end
	return d
end

-- ícone redondo da classe
function UI.ClassIcon(tex, class)
	tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
	local c = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[class or ""]
	if c then tex:SetTexCoord(c[1], c[2], c[3], c[4]) else tex:SetTexCoord(0, 0.25, 0, 0.25) end
end

-- "Mostrar onde está": uma moldura dourada pulsando em volta de um quadro
local pingF
function NS.Ping(target)
	if not (target and target:IsShown()) then return end
	if not pingF then
		pingF = CreateFrame("Frame", nil, UIParent)
		pingF:SetFrameStrata("TOOLTIP")
		UI.Border(pingF, C.gold, 0, "OVERLAY")
		UI.Border(pingF, C.gold, 1, "OVERLAY")
		pingF:SetScript("OnUpdate", function(self, e)
			self.t = self.t + e
			if self.t > 2.4 then
				self:Hide()
				return
			end
			local k = (self.t % 0.8) / 0.8
			local pad = 4 + 18 * (1 - k)
			self:ClearAllPoints()
			self:SetPoint("TOPLEFT", self.target, "TOPLEFT", -pad, pad)
			self:SetPoint("BOTTOMRIGHT", self.target, "BOTTOMRIGHT", pad, -pad)
			self:SetAlpha(0.3 + 0.7 * k)
		end)
	end
	pingF.target, pingF.t = target, 0
	pingF:Show()
end

------------------------------------------------------------------------
-- Contorno (recurso nativo do jogo)
------------------------------------------------------------------------
local function GetCV(k)
	if C_CVar and C_CVar.GetCVar then
		local ok, v = pcall(C_CVar.GetCVar, k)
		if ok then return v end
	end
end

local function SetCV(k, v)
	if GetCV(k) == v then return end
	if C_CVar and C_CVar.SetCVar then
		pcall(C_CVar.SetCVar, k, v)
	elseif SetCVar then
		pcall(SetCVar, k, v)
	end
end

local function ApplyOutline()
	-- instalação nova com o contorno desligado: o jogo manda (a Engenhoca não mexe)
	if db.enabled then db.outlineGame = nil elseif db.outlineGame then return end
	if not (db.outline or db.circle or db.icon) then db.outline = true end
	local on = db.enabled and "1" or "0"
	local combat = (db.mode == "combat") and "1" or "0"
	SetCV("findYourselfModeOutline", db.outline and "1" or "0")
	SetCV("findYourselfModeCircle", db.circle and "1" or "0")
	SetCV("findYourselfModeIcon", db.icon and "1" or "0")
	SetCV("findYourselfAnywhere", on)
	SetCV("findYourselfInRaid", on)
	SetCV("findYourselfInBG", on)
	SetCV("findYourselfAnywhereOnlyInCombat", combat)
	SetCV("findYourselfInRaidOnlyInCombat", combat)
	SetCV("findYourselfInBGOnlyInCombat", combat)
end

-- "Ver no jogo por 5 s": liga o destaque agora (mesmo no modo "só em
-- combate" ou desligado) e depois volta ao que está escolhido
local outlineTest = 0
local function TestOutline()
	outlineTest = outlineTest + 1
	local mine = outlineTest
	SetCV("findYourselfModeOutline", db.outline and "1" or "0")
	SetCV("findYourselfModeCircle", db.circle and "1" or "0")
	SetCV("findYourselfModeIcon", db.icon and "1" or "0")
	SetCV("findYourselfAnywhere", "1")
	SetCV("findYourselfAnywhereOnlyInCombat", "0")
	if C_Timer and C_Timer.After then
		C_Timer.After(5, function() if mine == outlineTest then ApplyOutline() end end)
	end
end
NS.TestOutline = TestOutline

local ApplyPerf  -- mais abaixo
local ApplySwing -- mais abaixo

local function Changed()
	ApplyOutline()
	ApplyPerf()
	if ApplySwing then ApplySwing() end
	if NS.PlaceLeave then NS.PlaceLeave() end
	if NS.PlaceLoot then NS.PlaceLoot() end
	NS.Refresh()
end

------------------------------------------------------------------------
-- Câmera (configurações do próprio jogo): distância máxima e velocidade do
-- zoom. Só mexe depois que você muda algo aqui; "Padrão do jogo" devolve.
-- Limite da distância: 2,6 (~39 m). O jogo aceita gravar mais (4.0), mas a
-- câmera para em 39 m do mesmo jeito (visto no Forever: com 4.0 gravado, a
-- distância salva do personagem ficou em 39,0). Por isso a barra para em 2,6.
------------------------------------------------------------------------
local CAM_ZOOM, CAM_SPEED = "cameraDistanceMaxZoomFactor", "cameraZoomSpeed"
local CAM_FALLBACK = { [CAM_ZOOM] = 1.9, [CAM_SPEED] = 20 }
local CAM_LIMIT = 2.6

local function CamDefault(k)
	if C_CVar and C_CVar.GetCVarDefault then
		local ok, v = pcall(C_CVar.GetCVarDefault, k)
		if ok and tonumber(v) then return tonumber(v) end
	end
	return CAM_FALLBACK[k]
end

local function CamGet(k)
	return tonumber(GetCV(k)) or CamDefault(k)
end

local function CamWrite(k, v)
	SetCV(k, k == CAM_ZOOM and string.format("%.1f", v) or tostring(math.floor(v + 0.5)))
end

local function ApplyCamera()
	local cam = db.camera
	-- valor acima do limite (gravado por versão antiga) volta para o limite
	if cam.zoom and cam.zoom > CAM_LIMIT then cam.zoom = CAM_LIMIT end
	if cam.zoom then CamWrite(CAM_ZOOM, cam.zoom) end
	if cam.speed then CamWrite(CAM_SPEED, cam.speed) end
end

local function CamLimit() return CAM_LIMIT end

local function SetZoom(v)
	CamWrite(CAM_ZOOM, math.min(v, CamLimit()))
	db.camera.zoom = CamGet(CAM_ZOOM)
end

local function SetZoomSpeed(v)
	CamWrite(CAM_SPEED, v)
	db.camera.speed = CamGet(CAM_SPEED)
end

local function ResetCamera()
	CamWrite(CAM_ZOOM, CamDefault(CAM_ZOOM))
	CamWrite(CAM_SPEED, CamDefault(CAM_SPEED))
	db.camera.zoom, db.camera.speed = nil, nil
	NS.Refresh()
end

NS.Camera = { Apply = ApplyCamera, SetZoom = SetZoom, SetSpeed = SetZoomSpeed, Reset = ResetCamera,
	Get = CamGet, Limit = CamLimit, ZOOM = CAM_ZOOM, SPEED = CAM_SPEED }

local function ToggleOutline()
	db.enabled = not db.enabled
	Changed()
	Print(db.enabled and L.MSG_ON or L.MSG_OFF)
end

------------------------------------------------------------------------
-- Botão flutuante
------------------------------------------------------------------------
local float

local function PlaceButton()
	local b = db.button
	float:ClearAllPoints()
	float:SetPoint(b.point or "LEFT", UIParent, b.rel or b.point or "LEFT", b.x or 0, b.y or 0)
end

local function BuildButton()
	float = CreateFrame("Button", nil, UIParent)
	float:SetSize(40, 40)
	float:SetFrameStrata("HIGH")
	float:SetClampedToScreen(true)
	float:SetMovable(true)
	float:EnableMouse(true)
	float:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	float:RegisterForDrag("LeftButton")

	Box(float, C.gold, { 0, 0, 0, 1 })
	float.icon = float:CreateTexture(nil, "ARTWORK")
	float.icon:SetTexture(ICON)
	float.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	float.icon:SetPoint("TOPLEFT", 2, -2)
	float.icon:SetPoint("BOTTOMRIGHT", -2, 2)
	local hl = float:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture(FLAT)
	hl:SetVertexColor(1, 1, 1, 0.15)
	hl:SetAllPoints(float.icon)

	-- (mover: só no modo de edição, pela moldura dourada)
	float:SetScript("OnDragStart", function() end)
	float:SetScript("OnClick", function(_, mouse)
		if mouse == "RightButton" then
			ToggleOutline()
		else
			NS.ToggleMenu()
		end
	end)
	float:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine(L.TITLE, C.gold[1], C.gold[2], C.gold[3])
		GameTooltip:AddLine(L.OUTLINE .. ": " .. (db.enabled and L.ON or L.OFF), 1, 1, 1)
		GameTooltip:AddLine(L.TT_LEFT, C.muted[1], C.muted[2], C.muted[3])
		GameTooltip:AddLine(L.TT_RIGHT, C.muted[1], C.muted[2], C.muted[3])
		GameTooltip:Show()
	end)
	float:SetScript("OnLeave", function() GameTooltip:Hide() end)

	PlaceButton()
	NS.ApplyButton()
end

function NS.ApplyButton()
	if float then float:SetShown(db.button.show == true) end
end

-- No minimapa: o botão de addons do próprio jogo (compartimento). O .toc
-- aponta para estas funções. Clique abre a janela; direito liga/desliga o
-- contorno (o mesmo do botão flutuante).
function Engenhoca_OnAddonCompartmentClick(_, mouse)
	if mouse == "RightButton" then
		ToggleOutline()
	else
		NS.ToggleMenu()
	end
end

function Engenhoca_OnAddonCompartmentEnter(_, frame)
	GameTooltip:SetOwner(frame or UIParent, "ANCHOR_LEFT")
	GameTooltip:AddLine(L.TITLE, C.gold[1], C.gold[2], C.gold[3])
	GameTooltip:AddLine(L.OUTLINE .. ": " .. (db.enabled and L.ON or L.OFF), 1, 1, 1)
	GameTooltip:AddLine(L.TT_LEFT, C.muted[1], C.muted[2], C.muted[3])
	GameTooltip:AddLine(L.TT_RIGHT, C.muted[1], C.muted[2], C.muted[3])
	GameTooltip:Show()
end

function Engenhoca_OnAddonCompartmentLeave()
	GameTooltip:Hide()
end

-- Ícone redondo na borda do minimapa (o jeito clássico dos addons; o
-- MinimapButtonButton também recolhe). Arrasta em volta do minimapa.
local mapBtn
local function IconAt() return db.iconAt or "map" end

local function PlaceMapBtn()
	if not (mapBtn and Minimap) then return end
	local a = math.rad(tonumber(db.mapAngle) or 200)
	local r = (Minimap:GetWidth() or 140) / 2 + 8
	mapBtn:ClearAllPoints()
	mapBtn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function BuildMapBtn()
	if mapBtn or not Minimap then return end
	mapBtn = CreateFrame("Button", "EngenhocaMinimapButton", Minimap)
	mapBtn:SetSize(31, 31)
	mapBtn:SetFrameStrata("MEDIUM")
	mapBtn:SetFrameLevel((Minimap:GetFrameLevel() or 1) + 8)
	mapBtn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	mapBtn:RegisterForDrag("LeftButton")
	local bg = mapBtn:CreateTexture(nil, "BACKGROUND")
	bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	bg:SetSize(20, 20)
	bg:SetPoint("TOPLEFT", 7, -5)
	local icon = mapBtn:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ICON)
	icon:SetSize(18, 18)
	icon:SetPoint("TOPLEFT", 7, -6)
	if icon.SetMask then pcall(icon.SetMask, icon, "Interface\\CharacterFrame\\TempPortraitAlphaMask") end
	mapBtn.icon = icon
	local border = mapBtn:CreateTexture(nil, "OVERLAY")
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetSize(53, 53)
	border:SetPoint("TOPLEFT")
	mapBtn:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	mapBtn:SetScript("OnClick", function(_, mouse)
		if mouse == "RightButton" then ToggleOutline() else NS.ToggleMenu() end
	end)
	mapBtn:SetScript("OnEnter", function(self) Engenhoca_OnAddonCompartmentEnter("Engenhoca", self) end)
	mapBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- arrastar: o ícone corre pela borda do minimapa
	-- (como nos outros addons, o ícone do minimapa sempre arrasta: a trava
	-- "Travar posição" é das peças soltas na tela)
	mapBtn:SetScript("OnDragStart", function(self)
		self:SetScript("OnUpdate", function()
			local mx, my = Minimap:GetCenter()
			local cx, cy = GetCursorPosition()
			local s = Minimap:GetEffectiveScale() or 1
			if mx and cx then
				db.mapAngle = math.floor(math.deg((math.atan2 or math.atan)(cy / s - my, cx / s - mx)) + 0.5)
				PlaceMapBtn()
			end
		end)
	end)
	mapBtn:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
	PlaceMapBtn()
end

-- onde fica o ícone da Engenhoca: no minimapa, solto na tela, ou os dois
function NS.ApplyIcons()
	local at = IconAt()
	db.button.show = (at == "float" or at == "both")
	NS.ApplyButton()
	if at == "map" or at == "both" then
		BuildMapBtn()
		if mapBtn then mapBtn:Show() end
	elseif mapBtn then
		mapBtn:Hide()
	end
end


------------------------------------------------------------------------
-- Contador de FPS e ping (verde = bom, amarelo = médio, vermelho = ruim)
------------------------------------------------------------------------
local perf
local PERF_FONT = "Fonts\\FRIZQT__.TTF"
local GOOD = { 0.40, 0.92, 0.45 }
local MID = { 1.00, 0.80, 0.25 }
local BAD = { 1.00, 0.32, 0.26 }

local function FpsColor(v)
	if v >= 50 then return GOOD elseif v >= 30 then return MID end
	return BAD
end

local function PingColor(v)
	if v <= 100 then return GOOD elseif v <= 230 then return MID end
	return BAD
end

local function Fps()
	return GetFramerate and math.floor(GetFramerate() + 0.5) or 0
end

local function NetStats()
	if not GetNetStats then return 0, 0, 0, 0 end
	local ok, inKB, outKB, home, world = pcall(GetNetStats)
	if not ok then return 0, 0, 0, 0 end
	return inKB or 0, outKB or 0, home or 0, world or 0
end

-- "◆ 60 fps": losango colorido, número e unidade. O número tem largura
-- fixa para o painel não ficar tremendo.
local function NewSeg(unit, sample)
	local s = CreateFrame("Frame", nil, perf)
	s:SetHeight(16)
	s.dot = Tex(s, "ARTWORK")
	s.dot:SetSize(6, 6)
	s.dot:SetPoint("LEFT", 1, 0)
	pcall(s.dot.SetRotation, s.dot, math.rad(45))
	s.value = s:CreateFontString(nil, "OVERLAY")
	s.value:SetFont(PERF_FONT, 13, "OUTLINE")
	s.value:SetText(sample)
	local vw = math.ceil(s.value:GetStringWidth()) + 1
	s.value:SetWidth(vw)
	s.value:SetJustifyH("RIGHT")
	s.value:SetPoint("LEFT", s.dot, "RIGHT", 4, 0)
	s.value:SetText("")
	s.unit = s:CreateFontString(nil, "OVERLAY")
	s.unit:SetFont(PERF_FONT, 10, "OUTLINE")
	s.unit:SetTextColor(C.muted[1], C.muted[2], C.muted[3])
	s.unit:SetText(unit)
	s.unit:SetPoint("BOTTOMLEFT", s.value, "BOTTOMRIGHT", 3, 1)
	s:SetWidth(1 + 6 + 4 + vw + 3 + math.ceil(s.unit:GetStringWidth()))
	return s
end

local function SetSeg(s, v, color)
	s.value:SetText(v)
	s.value:SetTextColor(color[1], color[2], color[3])
	s.dot:SetVertexColor(color[1], color[2], color[3], 1)
end

local function PerfTooltip(self)
	local inKB, outKB, home, world = NetStats()
	local fps = Fps()
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
	GameTooltip:SetText(L.PERF, C.gold[1], C.gold[2], C.gold[3])
	local function Line(text, value, color)
		GameTooltip:AddDoubleLine(text, value, 0.85, 0.85, 0.85, color[1], color[2], color[3])
	end
	local white = { 1, 1, 1 }
	Line(L.TIP_FPS, fps, FpsColor(fps))
	Line(L.TIP_WORLD, world .. " ms", PingColor(world))
	Line(L.TIP_HOME, home .. " ms", PingColor(home))
	Line(L.TIP_DOWN, string.format("%.1f KB/s", inKB), white)
	Line(L.TIP_UP, string.format("%.1f KB/s", outKB), white)
	-- o peso da própria Engenhoca (o vigia fica no Guia.lua)
	if NS.Perf and NS.Perf.Level then
		local lv, ms, stalls = NS.Perf.Level()
		if lv then
			Line(L.TIP_WEIGHT, string.format("%s (%.1f ms)", lv == "heavy" and L.WEIGHT_HEAVY or lv == "mid" and L.WEIGHT_MID or L.WEIGHT_LIGHT, ms),
				lv == "heavy" and BAD or lv == "mid" and MID or GOOD)
			if stalls > 0 then Line(L.TIP_STALLS, stalls, stalls >= 3 and BAD or MID) end
		end
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine(L.TT_PERF, C.muted[1], C.muted[2], C.muted[3], true)
	GameTooltip:Show()
end

local function UpdatePerf()
	if db.fps then
		local v = Fps()
		SetSeg(perf.fpsSeg, v, FpsColor(v))
	end
	if db.ping then
		local _, _, _, world = NetStats()
		SetSeg(perf.pingSeg, world, PingColor(world))
	end
	if GameTooltip:IsOwned(perf) then PerfTooltip(perf) end
end

local function PerfScale() return math.max(0.6, math.min(2.5, tonumber(db.perfScale) or 1)) end

local function PlacePerf()
	local p = db.perf
	perf:SetScale(PerfScale())
	perf:ClearAllPoints()
	local isDefault = (not p.point or p.point == "TOPLEFT") and (p.x == nil or p.x == 12) and (p.y == nil or p.y == -12)
	if isDefault and NS.IsPadUI and NS.IsPadUI() then
		perf:SetPoint("TOP", UIParent, "TOP", 0, -6)
		return
	end
	perf:SetPoint(p.point or "TOPLEFT", UIParent, p.rel or p.point or "TOPLEFT", p.x or 12, p.y or -12)
end
NS.PlacePerf = PlacePerf

local function BuildPerf()
	perf = CreateFrame("Button", nil, UIParent)
	perf:SetFrameStrata("MEDIUM")
	perf:SetHeight(24)
	perf:SetClampedToScreen(true)
	perf:SetMovable(true)
	perf:EnableMouse(true)
	perf:RegisterForDrag("LeftButton")
	perf:RegisterForClicks("RightButtonUp")
	Box(perf, C.dim, { 0.06, 0.05, 0.04, 0.82 })

	perf.fpsSeg = NewSeg("fps", "999")
	perf.pingSeg = NewSeg("ms", "9999")
	perf.sep = Tex(perf, "ARTWORK", C.dim)
	perf.sep:SetSize(1, 12)

	-- (mover: só no modo de edição, pela moldura dourada)
	perf:SetScript("OnClick", function() NS.ToggleMenu("screen") end)
	perf:SetScript("OnEnter", function(self)
		UI.Paint(self.edge, C.gold)
		PerfTooltip(self)
	end)
	perf:SetScript("OnLeave", function(self)
		UI.Paint(self.edge, C.dim)
		if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
	end)

	local elapsed = 1
	perf:SetScript("OnUpdate", function(_, e)
		elapsed = elapsed + e
		if elapsed < 0.5 then return end
		elapsed = 0
		UpdatePerf()
	end)
end

ApplyPerf = function()
	if not (db.fps or db.ping) then
		if perf then perf:Hide() end
		return
	end
	if not perf then BuildPerf() end
	local list = {}
	perf.fpsSeg:SetShown(db.fps and true or false)
	perf.pingSeg:SetShown(db.ping and true or false)
	if db.fps then list[#list + 1] = perf.fpsSeg end
	if db.ping then list[#list + 1] = perf.pingSeg end
	local x = 9
	for i, s in ipairs(list) do
		if i > 1 then
			perf.sep:ClearAllPoints()
			perf.sep:SetPoint("LEFT", perf, "LEFT", x + 8, 0)
			x = x + 18
		end
		s:ClearAllPoints()
		s:SetPoint("LEFT", perf, "LEFT", x, 0)
		x = x + s:GetWidth()
	end
	perf.sep:SetShown(#list > 1)
	perf:SetWidth(x + 9)
	PlacePerf()
	perf:Show()
	UpdatePerf()
end

------------------------------------------------------------------------
-- Atraso do servidor na barra de lançamento do jogo
-- Pedaço vermelho no fim da barra = o tempo entre apertar a magia e o
-- servidor começar o lançamento. Quando o preenchimento chega nele, já dá
-- para apertar a próxima. A barra do jogo não é mexida: a faixa é um quadro
-- nosso, só ancorado por cima dela.
------------------------------------------------------------------------
local lagFrame
local sentAt

local function Num(v)
	if type(v) ~= "number" or (issecretvalue and issecretvalue(v)) then return nil end
	return v
end

local myHold, myBar -- barra de lançamento da Engenhoca (montada mais abaixo)

-- a barra de lançamento do jogo
local function GameCastBar()
	return _G.PlayerCastingBarFrame or _G.CastingBarFrame
end

-- a barra de lançamento em uso: a da Engenhoca (quando escolhida) ou a do jogo
local function CastBar()
	if db and db.castbar == "tio" and myHold then return myHold end
	return GameCastBar()
end
-- (o Quadros.lua põe a barra do alvo em cima desta, no "Lançamento: No meio")
NS.CastBarFrame = CastBar

-- nome e posição da barra de lançamento (para o /engenhoca ataque)
local function CastBarInfo()
	local bar = CastBar()
	if not bar then return "nenhuma" end
	local name = (bar.GetName and bar:GetName()) or "sem nome"
	local ok, l, b = pcall(function() return bar:GetLeft(), bar:GetBottom() end)
	return ("%s em %s, %s (aparecendo: %s)"):format(tostring(name), tostring(ok and Num(l) and math.floor(l) or "?"),
		tostring(ok and Num(b) and math.floor(b) or "?"), tostring(bar:IsShown()))
end

-- Segundos de atraso: medido (apertou -> começou) ou, sem isso, o ping
local function MeasureLag()
	local lag = sentAt and (GetTime() - sentAt) or nil
	sentAt = nil
	if lag and lag > 0 and lag < 2 then return lag end
	local _, _, home, world = NetStats()
	local ms = Num(world) or Num(home)
	if ms and ms > 0 then return ms / 1000 end
	return nil
end

local function ShowLag(isChannel)
	if db.castbar == "tio" then return end -- (a da Engenhoca tem os dela)
	local bar = GameCastBar()
	if not (db.lag and bar and lagFrame) then return end
	local ok, name, startMS, endMS, _
	if isChannel then
		ok, name, _, _, startMS, endMS = pcall(UnitChannelInfo, "player")
	else
		ok, name, _, _, startMS, endMS = pcall(UnitCastingInfo, "player")
	end
	-- (nome secreto = tempos secretos: não dá para medir; nada de testar o nome em si)
	if ok and issecretvalue and issecretvalue(name) then ok = false end
	startMS, endMS = Num(startMS), Num(endMS)
	local lag = MeasureLag()
	local okW, w = pcall(bar.GetWidth, bar)
	w = okW and Num(w) or nil
	if not (ok and name and startMS and endMS and endMS > startMS and lag and w and w > 0) then
		lagFrame:Hide()
		return
	end
	local len = (endMS - startMS) / 1000
	-- canalizada esvazia da direita para a esquerda: o fim fica à esquerda
	local side = isChannel and "LEFT" or "RIGHT"
	lagFrame:ClearAllPoints()
	lagFrame:SetPoint("TOP" .. side, bar, "TOP" .. side)
	lagFrame:SetPoint("BOTTOM" .. side, bar, "BOTTOM" .. side)
	lagFrame:SetWidth(math.max(1, w * math.min(1, lag / len)))
	pcall(lagFrame.SetFrameStrata, lagFrame, bar:GetFrameStrata())
	pcall(lagFrame.SetFrameLevel, lagFrame, bar:GetFrameLevel() + 5)
	lagFrame.bar = bar
	lagFrame.channel = isChannel
	lagFrame.shownAt = GetTime()
	lagFrame:Show()
end

-- Tempo do lançamento escrito na barra: "falta / total" (relê a cada
-- quadro, então acompanha quando a magia atrasa por levar dano)
local timeFrame
local castChannel = false

local function CastTimes()
	local sec = issecretvalue or function() return false end
	local ok, name, _, _, s, e = pcall(UnitCastingInfo, "player")
	if not (ok and (sec(name) or name)) then
		ok, name, _, _, s, e = pcall(UnitChannelInfo, "player")
	end
	s, e = Num(s), Num(e)
	-- (os tempos já dizem se há lançamento; Num devolve nil para valor secreto)
	if not (ok and s and e and e > s) then return nil end
	return math.max(0, e / 1000 - GetTime()), (e - s) / 1000
end

local function Sec(v)
	local t = string.format("%.1f", v)
	if L.DECIMAL == "," then t = t:gsub("%.", ",") end
	return t
end

local function ShowTime()
	if db.castbar == "tio" then return end
	local bar = GameCastBar()
	if not (db.lag and bar and timeFrame) then return end
	timeFrame:ClearAllPoints()
	timeFrame:SetAllPoints(bar)
	pcall(timeFrame.SetFrameStrata, timeFrame, bar:GetFrameStrata())
	pcall(timeFrame.SetFrameLevel, timeFrame, bar:GetFrameLevel() + 6)
	timeFrame.bar = bar
	timeFrame.shownAt = GetTime()
	timeFrame.elapsed = 1
	timeFrame.text:SetText("")
	timeFrame:Show()
end

local function HideCast()
	lagFrame:Hide()
	timeFrame:Hide()
end

local function BuildTime()
	timeFrame = CreateFrame("Frame", nil, UIParent)
	timeFrame:Hide()
	timeFrame.text = timeFrame:CreateFontString(nil, "OVERLAY")
	timeFrame.text:SetFont(PERF_FONT, 11, "OUTLINE")
	timeFrame.text:SetTextColor(1, 1, 1)
	timeFrame.text:SetPoint("RIGHT", -6, 0)
	timeFrame.text:SetJustifyH("RIGHT")
	timeFrame:SetScript("OnUpdate", function(self, e)
		local bar = self.bar
		if not db.lag or not bar or (not bar:IsVisible() and GetTime() - (self.shownAt or 0) > 0.3) then
			self:Hide()
			return
		end
		self.elapsed = (self.elapsed or 0) + e
		if self.elapsed < 0.05 then return end
		self.elapsed = 0
		local left, total = CastTimes()
		self.text:SetText(left and (Sec(left) .. " / " .. Sec(total)) or "")
	end)
end

local function BuildLag()
	BuildTime()
	lagFrame = CreateFrame("Frame", nil, UIParent)
	lagFrame:Hide()
	local t = Tex(lagFrame, "OVERLAY", { 1, 0.08, 0.08, 0.65 })
	t:SetAllPoints()
	-- some junto com a barra do jogo (depois de um instante, porque a barra
	-- pode aparecer logo depois de nós no mesmo evento)
	lagFrame:SetScript("OnUpdate", function(self)
		local bar = self.bar
		if not db.lag or not bar or (not bar:IsVisible() and GetTime() - (self.shownAt or 0) > 0.3) then
			self:Hide()
		end
	end)

	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_CHANNEL_START",
		"UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_FAILED",
		"UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_SUCCEEDED" }) do
		if not (ev.RegisterUnitEvent and pcall(ev.RegisterUnitEvent, ev, e, "player")) then
			ev:RegisterEvent(e)
		end
	end
	ev:SetScript("OnEvent", function(_, event, unit)
		if unit ~= "player" then return end
		if event == "UNIT_SPELLCAST_SENT" then
			sentAt = GetTime()
		elseif event == "UNIT_SPELLCAST_START" then
			castChannel = false
			ShowLag(false)
			ShowTime()
		elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
			castChannel = true
			ShowLag(true)
			ShowTime()
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			-- a canalizada também dá "SUCCEEDED" logo no começo
			if not castChannel then HideCast() end
		else
			HideCast()
		end
	end)
end

------------------------------------------------------------------------
-- Barra do ataque automático: barrinha fina logo acima da barra de
-- lançamento, só enquanto você ataca. Sabe quando o ataque começa e para
-- (PLAYER_ENTER/LEAVE_COMBAT e o tiro automático) e enche no ritmo da arma.
-- Cada golpe de verdade (PLAYER_SWING ou o registro de combate) acerta o
-- começo. Creme = corpo a corpo, verde = à distância. A barra grossa do
-- jogo (showSwingTimer) fica desligada enquanto a nossa estiver ligada.
------------------------------------------------------------------------
local swing
local SWING_COLOR = { 0.95, 0.90, 0.75 }
local RANGED_COLOR = { 0.45, 0.85, 0.40 }
local SWING_CVAR = "showSwingTimer"
local AUTO_SHOT = { [75] = true, [5019] = true } -- Tiro Automático, Atirar (varinha)
local swingDiag = { count = 0, log = 0 }
local meleeOn, rangedOn = false, false
local playerGUID

local function Plain(v)
	return not (issecretvalue and issecretvalue(v))
end

local function MeleeSpeed()
	if not UnitAttackSpeed then return end
	local ok, main = pcall(UnitAttackSpeed, "player")
	main = ok and Num(main)
	if main and main > 0 then return main end
end

local function RangedSpeed()
	if not UnitRangedDamage then return end
	local ok, speed = pcall(UnitRangedDamage, "player")
	speed = ok and Num(speed)
	if speed and speed > 0 then return speed end
end

local function SpeedOf(ranged)
	if ranged then return RangedSpeed() or MeleeSpeed() end
	return MeleeSpeed()
end

-- a barra de lançamento do jogo serve de apoio? (está na tela, não foi
-- escondida nem jogada para fora por outro addon que tem barra própria)
local function CastBarUsable(bar)
	if not (bar and bar.GetLeft) then return false, "não achei a barra de lançamento" end
	local ok, why = pcall(function()
		local l, b, w = bar:GetLeft(), bar:GetBottom(), bar:GetWidth()
		if not (Num(l) and Num(b) and Num(w) and w > 20) then return "sem posição" end
		local k = (bar:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
		local sw, sh = UIParent:GetWidth() or 0, UIParent:GetHeight() or 0
		l, b = l * k, b * k
		if l < -10 or b < -10 or l > sw or b > sh then return "fora da tela" end
		-- a barra em uso fica da metade da tela para baixo; lá no alto é uma
		-- barra antiga do jogo, parada e sem uso
		if b > sh * 0.7 and bar ~= myHold then return ("no alto da tela (%d, %d): não parece a barra em uso"):format(l, b) end
		local par = bar:GetParent()
		if par and par ~= UIParent and par.IsVisible and not par:IsVisible() then return "escondida por outro addon" end
		local a = bar.GetEffectiveAlpha and bar:GetEffectiveAlpha()
		if bar:IsShown() and Num(a) and a < 0.05 then return "invisível (transparente)" end
		return true
	end)
	if ok and why == true then return true, "presa na barra de lançamento do jogo" end
	return false, "barra de lançamento do jogo " .. tostring(ok and why or "deu erro") .. ": usando o lugar reserva"
end

local swingWhere = "ainda não mostrou"
local function PlaceSwing()
	swing:ClearAllPoints()
	local bar = CastBar()
	local usable, where = CastBarUsable(bar)
	swingWhere = where
	if usable then
		swing:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 6)
		swing:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 6)
	else
		local ox, oy
		if NS.Orbs and NS.Orbs.CastDockPos then ox, oy = NS.Orbs.CastDockPos() end
		if ox and oy then
			swing:SetPoint("BOTTOM", UIParent, "BOTTOM", ox, oy + 26)
		else
			local sp = db.swingPos
			if type(sp) == "table" and type(sp.x) == "number" and type(sp.y) == "number" then
				swing:SetPoint("CENTER", UIParent, "CENTER", sp.x, sp.y)
			else
				swing:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220)
			end
		end
		swing:SetWidth(220)
	end
end

local function StartSwing(dur, ranged)
	if not (swing and db.swing) then return end
	ranged = ranged and true or false
	dur = dur or SpeedOf(ranged)
	if not dur or dur <= 0 then return end
	local c = ranged and RANGED_COLOR or SWING_COLOR
	swing:SetStatusBarColor(c[1], c[2], c[3])
	swing.start, swing.dur, swing.ranged = GetTime(), dur, ranged
	PlaceSwing()
	swing:SetValue(0)
	swing:Show()
end

-- barra de lançamento de mentira para o teste: "Cura" enchendo, a faixa
-- vermelha do atraso no fim e o "falta / total" (as duas opções da aba)
local testCast
local function TestCast()
	if not db.lag then
		if testCast then testCast:Hide() end
		return
	end
	if not testCast then
		testCast = CreateFrame("StatusBar", nil, UIParent)
		testCast:SetStatusBarTexture(FLAT)
		testCast:SetStatusBarColor(1, 0.7, 0)
		testCast:SetMinMaxValues(0, 1)
		local bg = Tex(testCast, "BACKGROUND", { 0, 0, 0, 0.75 })
		bg:SetAllPoints()
		UI.Border(testCast, { 0, 0, 0, 1 }, 1, "BORDER")
		testCast.lag = Tex(testCast, "OVERLAY", { 1, 0.08, 0.08, 0.65 })
		testCast.lag:SetPoint("TOPRIGHT")
		testCast.lag:SetPoint("BOTTOMRIGHT")
		testCast.name = testCast:CreateFontString(nil, "OVERLAY")
		testCast.name:SetFont(PERF_FONT, 11, "OUTLINE")
		testCast.name:SetPoint("LEFT", 6, 0)
		testCast.time = testCast:CreateFontString(nil, "OVERLAY")
		testCast.time:SetFont(PERF_FONT, 11, "OUTLINE")
		testCast.time:SetPoint("RIGHT", -6, 0)
		testCast:SetScript("OnUpdate", function(self)
			if GetTime() > (self.untilT or 0) then
				self:Hide()
				return
			end
			-- uma "Cura" de 2,2 s atrás da outra
			local total = 2.2
			local d = (GetTime() - self.start) % (total + 0.4)
			if d > total then
				self:SetAlpha(0)
				return
			end
			self:SetAlpha(1)
			self:SetValue(d / total)
			self.time:SetText(Sec(total - d) .. " / " .. Sec(total))
		end)
	end
	testCast.name:SetText(L.PV_CAST_SPELL)
	if NS.ApplyBarScale then NS.ApplyBarScale() end
	-- no lugar da sua barra de lançamento (se ela estiver na tela) ou logo
	-- abaixo da barrinha de ataque, no lugar reserva
	testCast:ClearAllPoints()
	local bar = CastBar()
	if CastBarUsable(bar) then
		testCast:SetAllPoints(bar)
	else
		testCast:SetPoint("TOPLEFT", swing, "BOTTOMLEFT", 0, -6)
		testCast:SetPoint("TOPRIGHT", swing, "BOTTOMRIGHT", 0, -6)
		testCast:SetHeight(math.floor(14 * math.max(0.6, math.min(2.5, tonumber(db.barScale) or 1)) + 0.5))
	end
	testCast:SetFrameStrata("FULLSCREEN_DIALOG")
	local lag = MeasureLag() or 0.15
	local w = testCast:GetWidth()
	if not (Num(w) and w > 0) then w = 220 end
	testCast.lag:SetWidth(math.max(2, w * math.min(1, lag / 2.2)))
	testCast.start = GetTime()
	testCast.untilT = GetTime() + 6
	testCast:Show()
end

-- tamanho das barras de combate: espessura da barrinha de ataque e os
-- textos de tempo (na barrinha e na barra de lançamento)
local function BarScale() return math.max(0.6, math.min(2.5, tonumber(db.barScale) or 1)) end
function NS.ApplyBarScale()
	if NS.LayoutCast then NS.LayoutCast() end
	local k = BarScale()
	if swing then
		swing:SetHeight(math.max(2, math.floor(4 * k + 0.5)))
		swing.spark:SetSize(2, 8 * k)
		swing.time:SetFont(PERF_FONT, math.floor(9 * k + 0.5), "OUTLINE")
	end
	if timeFrame then timeFrame.text:SetFont(PERF_FONT, math.floor(11 * k + 0.5), "OUTLINE") end
	if testCast then
		testCast.name:SetFont(PERF_FONT, math.floor(11 * k + 0.5), "OUTLINE")
		testCast.time:SetFont(PERF_FONT, math.floor(11 * k + 0.5), "OUTLINE")
	end
end

-- botão de teste: as duas barras por uns 6 s, por cima de tudo (a janela
-- da Engenhoca pode estar na frente da barra de lançamento): a de ataque no
-- ritmo da sua arma, com a moldura dourada piscando, e a de lançamento de
-- mentira com o atraso e o tempo
function NS.TestSwing()
	if not swing then return end
	local tio = NS.CastIsTio and NS.CastIsTio()
	if not (db.swing or db.lag or tio) then
		Print(L.MSG_BARS_OFF)
		return
	end
	PlaceSwing()
	if db.swing then
		swing.testUntil = GetTime() + 6
		swing:SetFrameStrata("FULLSCREEN_DIALOG")
		StartSwing(SpeedOf(false) or 2, false)
		NS.Ping(swing)
	end
	if tio then NS.TestMyCast() else TestCast() end
end

local function StopSwing(ranged)
	if swing and swing:IsShown() and swing.ranged == ranged then swing:Hide() end
end

ApplySwing = function()
	if db.swing then
		-- a do jogo é grossa e fica sempre na tela: deixa só a nossa
		if GetCV(SWING_CVAR) ~= nil then SetCV(SWING_CVAR, "0") end
	elseif swing then
		swing:Hide()
	end
end

-- tipo do golpe: número do Enum.PlayerSwingType ou texto ("OffHand"...)
local function KindIs(kind, name)
	if kind == nil or not Plain(kind) then return false end
	local ST = Enum and Enum.PlayerSwingType
	if ST and ST[name] ~= nil and kind == ST[name] then return true end
	return type(kind) == "string" and kind:lower():find(name:lower(), 1, true) ~= nil
end

local function OnSwing(a, b)
	swingDiag.count = swingDiag.count + 1
	swingDiag.duration, swingDiag.kind = a, b
	swingDiag.secret = not (Plain(a) and Plain(b))
	-- o esperado é (duração, tipo); aceita também (tipo, duração) e milissegundos
	local na, nb = Num(a), Num(b)
	local dur, kind = nil, b
	if na and na > 0.3 then
		dur = na
	elseif nb and nb > 0.3 then
		dur, kind = nb, a
	end
	if dur and dur > 50 then dur = dur / 1000 end
	-- a mão secundária tem o próprio ritmo; a barra segue a principal
	if KindIs(kind, "OffHand") then return end
	local ranged = KindIs(kind, "Ranged") or (rangedOn and not meleeOn)
	StartSwing(dur, ranged)
end

-- registro de combate: SWING_DAMAGE / SWING_MISSED do próprio jogador
local function OnCombatLog()
	if not (swing and db.swing) then return end
	local _, sub, _, src = CombatLogGetCurrentEventInfo()
	if not (Plain(sub) and Plain(src)) then return end
	if sub ~= "SWING_DAMAGE" and sub ~= "SWING_MISSED" then return end
	if src ~= playerGUID then return end
	local t = { CombatLogGetCurrentEventInfo() }
	local off = (sub == "SWING_DAMAGE") and t[21] or t[13]
	if Plain(off) and off == true then return end
	swingDiag.log = swingDiag.log + 1
	StartSwing(nil, false)
end

local function BuildSwing()
	swing = CreateFrame("StatusBar", nil, UIParent)
	swing:SetHeight(4)
	swing:SetStatusBarTexture(FLAT)
	swing:SetMinMaxValues(0, 1)
	swing:SetFrameStrata("MEDIUM")
	local bg = Tex(swing, "BACKGROUND", { 0, 0, 0, 0.55 })
	bg:SetAllPoints()
	UI.Border(swing, { 0, 0, 0, 0.9 }, 1, "BORDER")
	swing.spark = Tex(swing, "OVERLAY", { 1, 1, 1, 0.95 })
	swing.spark:SetSize(2, 8)
	swing.spark:SetPoint("CENTER", swing:GetStatusBarTexture(), "RIGHT", 0, 0)
	swing.time = swing:CreateFontString(nil, "OVERLAY")
	swing.time:SetFont(PERF_FONT, 9, "OUTLINE")
	swing.time:SetTextColor(1, 1, 1, 0.9)
	swing.time:SetPoint("LEFT", swing, "RIGHT", 4, 0)
	swing:Hide()
	swing:SetScript("OnUpdate", function(self)
		if not db.swing or not self.dur then
			self:Hide()
			return
		end
		local d = GetTime() - (self.start or 0)
		if d >= self.dur then
			-- ainda atacando: começa o próximo no ritmo da arma (o golpe de
			-- verdade, quando chegar, acerta o começo); parou: some
			local testing = self.testUntil and GetTime() < self.testUntil
			if not testing and self.testUntil then
				self.testUntil = nil
				self:SetFrameStrata("MEDIUM")
			end
			local going = testing or (self.ranged and rangedOn) or (not self.ranged and meleeOn)
			local nd = going and SpeedOf(self.ranged)
			if not nd then
				self:Hide()
				return
			end
			self.start, self.dur, d = GetTime(), nd, 0
		end
		self:SetValue(d / self.dur)
		self.time:SetText(Sec(self.dur - d))
	end)

	local ev = CreateFrame("Frame")
	local function Reg(e) return (pcall(ev.RegisterEvent, ev, e)) end
	swingDiag.registered = Reg("PLAYER_SWING")
	Reg("PLAYER_ENTER_COMBAT")
	Reg("PLAYER_LEAVE_COMBAT")
	Reg("START_AUTOREPEAT_SPELL")
	Reg("STOP_AUTOREPEAT_SPELL")
	Reg("PLAYER_ENTERING_WORLD")
	if not (ev.RegisterUnitEvent and pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player")) then
		Reg("UNIT_SPELLCAST_SUCCEEDED")
	end
	if CombatLogGetCurrentEventInfo then
		swingDiag.logRegistered = Reg("COMBAT_LOG_EVENT_UNFILTERED")
	end
	playerGUID = UnitGUID("player")
	ev:SetScript("OnEvent", function(_, event, a, b, c)
		if event == "PLAYER_SWING" then
			OnSwing(a, b)
		elseif event == "COMBAT_LOG_EVENT_UNFILTERED" then
			if meleeOn and swing and db.swing then pcall(OnCombatLog) end
		elseif event == "PLAYER_ENTER_COMBAT" then
			meleeOn = true
			if not (swing:IsShown() and not swing.ranged) then StartSwing(nil, false) end
		elseif event == "PLAYER_LEAVE_COMBAT" then
			meleeOn = false
			StopSwing(false)
		elseif event == "START_AUTOREPEAT_SPELL" then
			rangedOn = true
			if not (swing:IsShown() and swing.ranged) then StartSwing(nil, true) end
		elseif event == "STOP_AUTOREPEAT_SPELL" then
			rangedOn = false
			StopSwing(true)
			if meleeOn and not swing:IsShown() then StartSwing(nil, false) end
		elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
			if a == "player" and Plain(c) and AUTO_SHOT[c] then StartSwing(nil, true) end
		elseif event == "PLAYER_ENTERING_WORLD" then
			playerGUID = UnitGUID("player")
			meleeOn, rangedOn = false, false
			swing:Hide()
		end
	end)
	ApplySwing()
	NS.ApplyBarScale()
end

------------------------------------------------------------------------
-- Barra de lançamento da Engenhoca (opção "da Engenhoca"; a do jogo some
-- enquanto ela estiver escolhida e volta ao escolher "do jogo").
-- O seu lançamento: ícone, nome, faísca, cores (lançando laranja,
-- canalizando verde, terminou verde, falhou/interrompido vermelho), a
-- faixa vermelha do atraso no fim, "falta / total" e, embaixo, a linha
-- fininha da recarga global. A barrinha de ataque fica presa em cima.
-- Mesmo jeito da barra do TioUI (código nosso), aparado ao básico.
------------------------------------------------------------------------
local CAST_W, CAST_H = 260, 22
local CAST_POS = { x = 8, y = -219 } -- (o lugar que você montou no TioUI)
local CAST_SPARK = "Interface\\CastingBar\\UI-CastingBar-Spark"
local COL_CAST = { 1.00, 0.70, 0.15 }
local COL_CHANNEL = { 0.30, 0.80, 0.35 }
local COL_OK = { 0.35, 0.90, 0.35 }
local COL_FAIL = { 0.85, 0.15, 0.12 }
local COL_GCD = { 0.75, 0.85, 1.00 }
local COL_EDGE = { 0.55, 0.45, 0.20, 1 }
local T_INTERP = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
local T_ELAPSED = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.ElapsedTime
local T_REMAIN = Enum and Enum.StatusBarTimerDirection and Enum.StatusBarTimerDirection.RemainingTime
local myGCD
local gameHidden, gameHooked = false, false
local GAME_CAST_EVENTS = {
	"UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
	"UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED",
	"UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP",
	"UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
}

local function IsSecretV(v) return issecretvalue and issecretvalue(v) or false end
local function Has(v) return IsSecretV(v) or (v ~= nil and v ~= false) end
local function IsTio() return db and db.castbar == "tio" end
NS.CastIsTio = IsTio

-- a barra do jogo: some (sem os eventos dela, como o Quartz/TioUI) ou volta
local function SetGameCastHidden(hidden)
	local f = GameCastBar()
	if not f then return end
	if hidden then
		if gameHidden then return end
		gameHidden = true
		pcall(f.UnregisterAllEvents, f)
		pcall(f.Hide, f)
		if not gameHooked then
			gameHooked = true
			pcall(f.HookScript, f, "OnShow", function(self)
				if gameHidden then self:Hide() end
			end)
		end
	else
		if not gameHidden then return end
		gameHidden = false
		for _, e in ipairs(GAME_CAST_EVENTS) do
			if not (f.RegisterUnitEvent and pcall(f.RegisterUnitEvent, f, e, "player")) then pcall(f.RegisterEvent, f, e) end
		end
		pcall(f.RegisterEvent, f, "PLAYER_ENTERING_WORLD")
	end
end
NS.GameCastHidden = function() return gameHidden end

local function CastScale() return math.max(0.6, math.min(2.5, tonumber(db.barScale) or 1)) end

local origGameCastPts
local gameCastHooked = false
local function ColumnBase()
	if db.castFree then return nil end
	local CD = NS.Cooldowns
	return CD and CD.ColumnBase and CD.ColumnBase() or nil
end
local function PlaceCastHold()
	if not myHold then return end
	local ox, oy
	if NS.Orbs and NS.Orbs.CastDockPos then ox, oy = NS.Orbs.CastDockPos() end
	myHold:ClearAllPoints()
	-- coluna do meio: logo acima da Barra de destaque (sem cair em cima dela)
	local base = ColumnBase()
	if base then
		myHold:SetPoint("BOTTOM", base, "TOP", 0, 8)
	elseif ox and oy then
		myHold:SetPoint("BOTTOM", UIParent, "BOTTOM", ox, oy)
	else
		local p = db.castPos or CAST_POS
		myHold:SetPoint("CENTER", UIParent, "CENTER", tonumber(p.x) or CAST_POS.x, tonumber(p.y) or CAST_POS.y)
	end
end

-- Coluna do meio, de baixo para cima: Barra de destaque -> barra de
-- lançamento -> auto-ataque -> Rotação. Só a barra de lançamento da
-- Engenhoca entra (a do jogo não pode ser movida em combate).
-- NS.ColumnTop: o topo da coluna, onde a Rotação se apoia (nil = sem coluna)
function NS.ColumnTop()
	if not (myHold and db and db.castbar == "tio" and ColumnBase()) then return nil end
	if swing and db.swing then
		local ok, _, rel = pcall(swing.GetPoint, swing, 1)
		if ok and rel == myHold then return swing end
	end
	return myHold
end
function NS.PlaceColumn()
	if not db then return end
	pcall(PlaceCastHold)
	if swing and PlaceSwing then pcall(PlaceSwing) end
	local R = NS.Rotation
	if R and R.Place then pcall(R.Place) end
end

function NS.PlaceCastAbove(ox, oy)
	PlaceCastHold()
	local gb = GameCastBar()
	if gb and not (InCombatLockdown and InCombatLockdown()) and (not db or db.castbar ~= "tio") then
		if not gameCastHooked and gb.HookScript then
			gameCastHooked = true
			pcall(gb.HookScript, gb, "OnShow", function()
				local cx, cy
				if NS.Orbs and NS.Orbs.CastDockPos then cx, cy = NS.Orbs.CastDockPos() end
				if cx and cy and not (InCombatLockdown and InCombatLockdown()) then
					local s = (gb:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
					if s <= 0 then s = 1 end
					pcall(gb.ClearAllPoints, gb)
					pcall(gb.SetPoint, gb, "BOTTOM", UIParent, "BOTTOM", cx / s, cy / s)
					if swing and PlaceSwing then PlaceSwing() end
				end
			end)
		end
		if ox and oy then
			if not origGameCastPts and gb.GetNumPoints then
				origGameCastPts = {}
				for i = 1, gb:GetNumPoints() or 0 do
					local p, rt, rp, x, y = gb:GetPoint(i)
					if p then origGameCastPts[#origGameCastPts + 1] = { p, rt, rp, x, y } end
				end
			end
			local s = (gb:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
			if s <= 0 then s = 1 end
			pcall(gb.ClearAllPoints, gb)
			pcall(gb.SetPoint, gb, "BOTTOM", UIParent, "BOTTOM", ox / s, oy / s)
		elseif origGameCastPts then
			pcall(gb.ClearAllPoints, gb)
			for _, pt in ipairs(origGameCastPts) do
				pcall(gb.SetPoint, gb, pt[1], pt[2], pt[3], pt[4], pt[5])
			end
			origGameCastPts = nil
		end
	end
	if swing and PlaceSwing then PlaceSwing() end
	local R = NS.Rotation
	if R and R.Place then pcall(R.Place) end
end

-- tamanho: 260 x 22 vezes o "Tamanho" das barras de combate
function NS.LayoutCast()
	if not myHold then return end
	local k = CastScale()
	local w, h = math.floor(CAST_W * k + 0.5), math.max(10, math.floor(CAST_H * k + 0.5))
	myHold:SetSize(w, h)
	myBar.iconF:SetSize(h, h)
	myBar.text:SetFont(PERF_FONT, math.floor(11 * k + 0.5), "OUTLINE")
	myBar.time:SetFont(PERF_FONT, math.floor(11 * k + 0.5), "OUTLINE")
	myBar.spark:SetSize(math.floor(14 * k + 0.5), h * 2.2)
	myGCD:SetHeight(math.max(2, math.floor(3 * k + 0.5)))
	myHold.phText:SetFont(PERF_FONT, 11, "OUTLINE")
end

local function ClearTimer(bar)
	if bar.ClearTimerDuration then pcall(bar.ClearTimerDuration, bar) end
end

local CastFinish
local function CastUpdate(self, elapsed)
	local now = GetTime()
	if self.holdUntil then
		if now >= self.holdUntil then
			self.holdUntil = nil
			self:Hide()
		else
			self:SetAlpha(math.min(1, (self.holdUntil - now) / 0.35))
		end
		return
	end
	if not self.casting then
		self:Hide()
		return
	end
	if self.secretMode then
		-- a barra anda sozinha; aqui só o texto (o valor secreto vai direto)
		local d = self.duration
		if db.lag and d and d.GetRemainingDuration then
			local ok, t = pcall(function() return string.format("%.1f", d:GetRemainingDuration()) end)
			if ok then self.time:SetText(t) end
		else
			self.time:SetText("")
		end
	else
		local total = self.endTime - self.startTime
		local left = math.max(0, self.endTime - now)
		self:SetValue(self.isChannel and left or math.min(total, now - self.startTime))
		self.time:SetText(db.lag and (Sec(left) .. " / " .. Sec(total)) or "")
		if self.fake and now >= self.endTime then return CastFinish("success") end
	end
	-- conferência: o evento de fim pode se perder
	if self.fake then return end
	self.checkIn = (self.checkIn or 0.25) - (elapsed or 0)
	if self.checkIn <= 0 then
		self.checkIn = 0.25
		local ok1, n1 = pcall(UnitCastingInfo, "player")
		local ok2, n2 = pcall(UnitChannelInfo, "player")
		if not ((ok1 and Has(n1)) or (ok2 and Has(n2))) then
			if not self.secretMode and not self.isChannel and now >= self.endTime - 0.1 then
				CastFinish("success")
			else
				CastFinish(nil)
			end
		end
	end
end

-- kind: "success" | "failed" | "interrupted" | nil (só esconde)
CastFinish = function(kind)
	local bar = myBar
	bar.casting, bar.secretMode, bar.fake = false, false, false
	ClearTimer(bar)
	bar:SetMinMaxValues(0, 1)
	bar.spark:Hide()
	bar.lag:Hide()
	bar.time:SetText("")
	if kind == nil then
		bar.holdUntil = nil
		bar:Hide()
		return
	end
	local hold
	if kind == "success" then
		bar:SetValue(bar.isChannel and 0 or 1)
		if not bar.isChannel then bar:SetStatusBarColor(COL_OK[1], COL_OK[2], COL_OK[3]) end
		hold = 0.35
	else
		bar:SetValue(1)
		bar:SetStatusBarColor(COL_FAIL[1], COL_FAIL[2], COL_FAIL[3])
		bar.text:SetText(kind == "failed" and L.CAST_FAILED or L.CAST_INTERRUPTED)
		hold = 0.9
	end
	bar.lastKind = kind
	bar.holdUntil = GetTime() + hold
	bar:SetAlpha(1)
	bar:Show()
end

-- faixa vermelha do atraso: no fim (canalizada: no começo, ela esvazia)
local function ShowMyLag(len, isChannel)
	local bar = myBar
	bar.lag:Hide()
	if not db.lag then return end
	local lag = MeasureLag()
	if not (len and lag and len > 0 and lag > 0 and lag < 2) then return end
	local w = bar:GetWidth()
	if not (Num(w) and w > 0) then return end
	local side = isChannel and "LEFT" or "RIGHT"
	bar.lag:ClearAllPoints()
	bar.lag:SetPoint("TOP" .. side, bar, "TOP" .. side)
	bar.lag:SetPoint("BOTTOM" .. side, bar, "BOTTOM" .. side)
	bar.lag:SetWidth(math.max(1, w * math.min(1, lag / len)))
	bar.lag:Show()
end

local function CastStart(event)
	local bar = myBar
	local isChannel = false
	local ok, name, _, tex, s, e = pcall(UnitCastingInfo, "player")
	if not (ok and Has(name)) then
		ok, name, _, tex, s, e = pcall(UnitChannelInfo, "player")
		isChannel = true
		if not (ok and Has(name)) then
			if bar.casting then CastFinish(nil) end
			return
		end
	end
	local isStart = event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
	bar.holdUntil, bar.fake = nil, false
	bar.casting, bar.isChannel, bar.checkIn = true, isChannel, 0.25
	bar:SetAlpha(1)
	if IsSecretV(tex) or tex then bar.icon:SetTexture(tex) else bar.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark") end
	bar.text:SetText(name)
	if IsSecretV(s) or IsSecretV(e) then
		local dur
		if bar.SetTimerDuration and UnitCastingDuration and UnitChannelDuration then
			local okD, d = pcall(isChannel and UnitChannelDuration or UnitCastingDuration, "player")
			if okD then dur = d end
		end
		if not dur then
			CastFinish(nil)
			return
		end
		bar.duration, bar.secretMode = dur, true
		pcall(bar.SetTimerDuration, bar, dur, T_INTERP, isChannel and T_REMAIN or T_ELAPSED)
		if isStart then ShowMyLag(nil, isChannel) end
	else
		ClearTimer(bar)
		bar.secretMode = false
		bar.startTime, bar.endTime = s / 1000, e / 1000
		bar:SetMinMaxValues(0, math.max(0.1, bar.endTime - bar.startTime))
		if isStart then ShowMyLag(bar.endTime - bar.startTime, isChannel) end
	end
	local c = isChannel and COL_CHANNEL or COL_CAST
	bar:SetStatusBarColor(c[1], c[2], c[3])
	bar.spark:Show()
	bar:Show()
	CastUpdate(bar, 0)
end

local function CastStop(event)
	if not myBar.casting then return end
	-- ainda lançando? (foi só uma tentativa que falhou no meio)
	local ok1, n1 = pcall(UnitCastingInfo, "player")
	local ok2, n2 = pcall(UnitChannelInfo, "player")
	if (ok1 and Has(n1)) or (ok2 and Has(n2)) then return CastStart(event) end
	if event == "UNIT_SPELLCAST_FAILED" then
		CastFinish("failed")
	elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
		CastFinish("interrupted")
	else
		CastFinish("success")
	end
end

-- linha da recarga global: começa quando o jogo diz que a magia está nela
local function GCDUpdate(self)
	local now = GetTime()
	if self.secret then
		local ok, cd = pcall(C_Spell.GetSpellCooldown, self.spell)
		if not ok or type(cd) ~= "table" or IsSecretV(cd.isOnGCD) or not cd.isOnGCD then self:Hide() end
		return
	end
	if not self.start or now >= self.start + self.dur then
		self:Hide()
		return
	end
	self:SetValue((now - self.start) / self.dur)
end

local function ShowGCD(start, dur)
	myGCD.secret = false
	ClearTimer(myGCD)
	myGCD:SetMinMaxValues(0, 1)
	myGCD.start, myGCD.dur = start, dur
	myGCD:Show()
	GCDUpdate(myGCD)
end

local function CheckGCD(spellID)
	if not (IsTio() and myGCD and spellID ~= nil) or IsSecretV(spellID) then return end
	if not (C_Spell and C_Spell.GetSpellCooldown) then return end
	local ok, cd = pcall(C_Spell.GetSpellCooldown, spellID)
	if not ok or type(cd) ~= "table" then return end
	local s, l = cd.startTime, cd.duration
	if not IsSecretV(s) and not IsSecretV(l) and type(s) == "number" and type(l) == "number" then
		-- recarga curta da magia = a recarga global
		if l > 0 and l <= 1.5 then ShowGCD(s, l) end
		return
	end
	-- tempos escondidos: o jogo diz se é a global e dá a duração para a barra
	if IsSecretV(cd.isOnGCD) or not cd.isOnGCD then return end
	if not (myGCD.SetTimerDuration and C_Spell.GetSpellCooldownDuration) then return end
	local ok2, d = pcall(C_Spell.GetSpellCooldownDuration, spellID)
	if not (ok2 and d) then return end
	myGCD.secret, myGCD.spell = true, spellID
	pcall(myGCD.SetTimerDuration, myGCD, d, T_INTERP, T_ELAPSED)
	myGCD:Show()
end

-- teste (botão "Testar as barras"): lançamentos de mentira na NOSSA barra,
-- com atraso, tempo e a recarga global, por uns 6 s
-- magia dos exemplos: a primeira com tempo de lançamento nas suas barras
-- (nome, ícone); nil se não achar
function NS.ExampleSpell()
	local CDm = NS.Cooldowns
	local list = CDm and CDm.BarSpells and CDm.BarSpells() or {}
	for _, id in ipairs(list) do
		local ok, info = pcall(function() return C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(id) end)
		local ct = ok and info and info.castTime
		if type(ct) == "number" and not (issecretvalue and issecretvalue(ct)) and ct > 0
			and type(info.name) == "string" and not (issecretvalue and issecretvalue(info.name)) then
			return info.name, info.iconID
		end
	end
end

local function FakeCast()
	local bar = myBar
	local now = GetTime()
	bar.holdUntil, bar.casting, bar.fake, bar.isChannel, bar.secretMode = nil, true, true, false, false
	ClearTimer(bar)
	bar.startTime, bar.endTime = now, now + 2.2
	bar:SetMinMaxValues(0, 2.2)
	bar:SetStatusBarColor(COL_CAST[1], COL_CAST[2], COL_CAST[3])
	local exName, exIcon = NS.ExampleSpell()
	bar.icon:SetTexture(exIcon or "Interface\\Icons\\INV_Misc_QuestionMark")
	bar.text:SetText(exName or L.PV_CAST_SPELL)
	sentAt = now - 0.15 -- (atraso de mentira, se o jogo não der o ping)
	ShowMyLag(2.2, false)
	bar.spark:Show()
	bar:SetAlpha(1)
	bar:Show()
	ShowGCD(now, 1.5)
	CastUpdate(bar, 0)
end

local function FakeHoldTick(self)
	local u = self.fakeUntil
	if not u then self:SetScript("OnUpdate", nil); return end
	local now = GetTime()
	if now >= u then
		self.fakeUntil = nil
		self:SetFrameStrata("MEDIUM")
		self:SetScript("OnUpdate", nil)
		return
	end
	if not myBar.casting and not myBar.holdUntil then FakeCast() end
end

function NS.TestMyCast()
	if not myHold then return end
	myHold.fakeUntil = GetTime() + 6
	myHold:SetFrameStrata("FULLSCREEN_DIALOG")
	myHold:SetScript("OnUpdate", FakeHoldTick)
	FakeCast()
end

-- arrastar (com "Travar posição" desligado e a aba aberta)
function NS.CastPlaceholder(on)
	if not myHold then return end
	-- (mover agora é pelo modo de edição: a moldura antiga não aparece)
	local show = false
	myHold.ph:SetShown(show and true or false)
	myHold:EnableMouse(show and true or false)
end

local function BuildCast()
	if myHold then return end
	myHold = CreateFrame("Frame", "EngenhocaCastBar", UIParent)
	myHold:SetFrameStrata("MEDIUM")
	myHold:SetMovable(true)
	myHold:SetClampedToScreen(true)
	myHold:RegisterForDrag("LeftButton")
	myHold:EnableMouse(false)
	myHold:SetScript("OnDragStart", function() end)
	myHold:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local cx, cy = self:GetCenter()
		local ux, uy = UIParent:GetCenter()
		if cx and ux then
			db.castPos = { x = math.floor(cx - ux + 0.5), y = math.floor(cy - uy + 0.5) }
		end
		PlaceCastHold()
		if PlaceSwing and swing then PlaceSwing() end
	end)
	-- moldura para arrastar (só com a aba aberta e a posição destravada)
	local ph = CreateFrame("Frame", nil, myHold)
	ph:SetPoint("TOPLEFT", -4, 4)
	ph:SetPoint("BOTTOMRIGHT", 4, -4)
	UI.Box(ph, C.gold, { 0, 0, 0, 0.45 })
	myHold.phText = ph:CreateFontString(nil, "OVERLAY")
	myHold.phText:SetFont(PERF_FONT, 11, "OUTLINE")
	myHold.phText:SetPoint("CENTER")
	myHold.phText:SetText(L.CAST_DRAG)
	ph:Hide()
	myHold.ph = ph

	myBar = CreateFrame("StatusBar", nil, myHold)
	myBar:SetAllPoints()
	myBar:SetStatusBarTexture(FLAT)
	myBar:SetMinMaxValues(0, 1)
	Tex(myBar, "BACKGROUND", { 0.04, 0.035, 0.03, 0.85 }):SetAllPoints()
	UI.Border(myBar, COL_EDGE, 1, "BORDER")
	local iconF = CreateFrame("Frame", nil, myBar)
	iconF:SetPoint("RIGHT", myBar, "LEFT", -4, 0)
	Tex(iconF, "BACKGROUND", { 0, 0, 0, 1 }):SetAllPoints()
	UI.Border(iconF, COL_EDGE, 1, "BORDER")
	myBar.icon = iconF:CreateTexture(nil, "ARTWORK")
	myBar.icon:SetPoint("TOPLEFT", 1, -1)
	myBar.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	myBar.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	myBar.iconF = iconF
	myBar.time = myBar:CreateFontString(nil, "OVERLAY")
	myBar.time:SetPoint("RIGHT", myBar, "RIGHT", -5, 0)
	myBar.time:SetJustifyH("RIGHT")
	myBar.text = myBar:CreateFontString(nil, "OVERLAY")
	myBar.text:SetPoint("LEFT", myBar, "LEFT", 5, 0)
	myBar.text:SetPoint("RIGHT", myBar.time, "LEFT", -4, 0)
	myBar.text:SetJustifyH("LEFT")
	if myBar.text.SetWordWrap then myBar.text:SetWordWrap(false) end
	myBar.spark = myBar:CreateTexture(nil, "OVERLAY", nil, 2)
	myBar.spark:SetTexture(CAST_SPARK)
	myBar.spark:SetBlendMode("ADD")
	myBar.spark:SetPoint("CENTER", myBar:GetStatusBarTexture(), "RIGHT", 0, 0)
	myBar.lag = myBar:CreateTexture(nil, "OVERLAY", nil, 1)
	myBar.lag:SetTexture(FLAT)
	myBar.lag:SetVertexColor(1, 0.08, 0.08, 0.80)
	myBar.lag:Hide()
	myBar:Hide()
	myBar:SetScript("OnUpdate", CastUpdate)

	myGCD = CreateFrame("StatusBar", nil, myHold)
	myGCD:SetPoint("TOPLEFT", myHold, "BOTTOMLEFT", 0, -3)
	myGCD:SetPoint("TOPRIGHT", myHold, "BOTTOMRIGHT", 0, -3)
	myGCD:SetStatusBarTexture(FLAT)
	myGCD:SetStatusBarColor(COL_GCD[1], COL_GCD[2], COL_GCD[3])
	myGCD:SetMinMaxValues(0, 1)
	Tex(myGCD, "BACKGROUND", { 0, 0, 0, 0.6 }):SetAllPoints()
	myGCD:Hide()
	myGCD:SetScript("OnUpdate", GCDUpdate)

	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED",
		"UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START",
		"UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_SUCCEEDED" }) do
		if not (ev.RegisterUnitEvent and pcall(ev.RegisterUnitEvent, ev, e, "player")) then pcall(ev.RegisterEvent, ev, e) end
	end
	pcall(ev.RegisterEvent, ev, "PLAYER_ENTERING_WORLD")
	ev:SetScript("OnEvent", function(_, event, unit, _, spellID)
		if not IsTio() then return end
		if event == "PLAYER_ENTERING_WORLD" then
			CastFinish(nil)
			return
		end
		if unit ~= "player" then return end
		if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_SUCCEEDED" then CheckGCD(spellID) end
		if event == "UNIT_SPELLCAST_SUCCEEDED" then return end
		if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START"
			or event == "UNIT_SPELLCAST_DELAYED" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE" then
			CastStart(event)
		else
			CastStop(event)
		end
	end)
	PlaceCastHold()
	NS.LayoutCast()
end

-- "Barra de lançamento: do jogo / da Engenhoca"
function NS.ApplyCastbar()
	if not db then return end
	-- "Estilo dos quadros" com a barra de lançamento no quadro: ela fica no lugar desta
	if NS.UF and NS.UF.OwnsPlayerCast and NS.UF.OwnsPlayerCast() then
		SetGameCastHidden(true)
		if myHold then
			CastFinish(nil)
			myGCD:Hide()
			myHold:Hide()
		end
		if swing and PlaceSwing then PlaceSwing() end
		return
	end
	if IsTio() then
		BuildCast()
		SetGameCastHidden(true)
		myHold:Show()
		PlaceCastHold()
		NS.LayoutCast()
	else
		SetGameCastHidden(false)
		if myHold then
			CastFinish(nil)
			myGCD:Hide()
			myHold:Hide()
		end
	end
	if swing and PlaceSwing then PlaceSwing() end
end

function NS.ResetCastPos()
	db.castPos = { x = CAST_POS.x, y = CAST_POS.y }
	PlaceCastHold()
	if swing and PlaceSwing then PlaceSwing() end
end


-- /engenhoca ataque: o que o jogo está mandando (para achar o problema)
local function SwingReport()
	Print(L.DIAG_SWING)
	local function V(v)
		if not Plain(v) then return "(secreto)" end
		return tostring(v)
	end
	print("   " .. SWING_CVAR .. " = " .. V(GetCV(SWING_CVAR)) .. "   |   opção = " .. tostring(db.swing))
	print("   atacando: corpo a corpo = " .. tostring(meleeOn) .. ", à distância = " .. tostring(rangedOn)
		.. "   |   velocidade = " .. V(MeleeSpeed()) .. " / " .. V(RangedSpeed()))
	print("   PLAYER_SWING registrado = " .. tostring(swingDiag.registered) .. "   |   avisos recebidos = " .. swingDiag.count)
	if swingDiag.count > 0 then
		print("   último: " .. V(swingDiag.duration) .. " (" .. type(swingDiag.duration) .. "), "
			.. V(swingDiag.kind) .. ", secreto = " .. tostring(swingDiag.secret))
	end
	print("   registro de combate = " .. tostring(swingDiag.logRegistered) .. "   |   golpes vistos = " .. swingDiag.log)
	print("   barra visível = " .. tostring(swing and swing:IsShown()) .. "   |   lugar: " .. swingWhere)
	print("   barra de lançamento achada: " .. CastBarInfo())
end
NS.Slash = NS.Slash or {}
NS.Slash.ataque = SwingReport
NS.Slash.swing = SwingReport

------------------------------------------------------------------------
-- Janela com abas
------------------------------------------------------------------------
local WIN_W, WIN_H, SIDE_W = 712 + 220, 588, 200 -- (+220: coluna dos exemplos)
local win
local pages = {}
local current

-- Cada aba: { key, order, title, sub, icon, desc, build = function(body, frame) end }
-- Com group = "chave": a aba entra num grupo (um item só no menu lateral) e
-- aparece como uma das abas de cima dentro dele (short = nome curto).
function NS.AddPage(p)
	NS.LocTrack(p, { "title", "sub", "desc", "short", "name" })
	pages[#pages + 1] = p
	table.sort(pages, function(a, b) return (a.order or 99) < (b.order or 99) end)
end

local groups = {}
-- grupo: { key, order, title, sub, icon }
function NS.AddGroup(g)
	NS.LocTrack(g, { "title", "sub", "desc", "short", "name" })
	groups[g.key] = g
end

local function GroupPages(key)
	local out = {}
	for _, q in ipairs(pages) do
		if q.group == key then out[#out + 1] = q end
	end
	return out
end

local function PaintTab(t)
	local sel = current ~= nil and (current == t.page or (t.group ~= nil and current.group == t.group.key))
	t.bar:SetShown(sel)
	t.bg:SetShown(sel)
	local c = sel and C.gold or C.text
	t.label:SetTextColor(c[1], c[2], c[3])
	t.icon:SetDesaturated(not sel)
	t.icon:SetAlpha(sel and 1 or 0.7)
	UI.Paint(t.iconFrame.edge, sel and C.gold or C.line)
end

local function BuildPage(p)
	local f = CreateFrame("Frame", nil, win)
	f:SetPoint("TOPLEFT", SIDE_W + 28, -22)
	f:SetPoint("BOTTOMRIGHT", -28, 22)
	if p.group then
		-- abas de cima do grupo (a desta página acesa). Não podem passar por
		-- baixo do "Ligado" do canto: se não couberem, a letra diminui.
		local pages = GroupPages(p.group)
		local room = (f:GetWidth() or 0) > 0 and (f:GetWidth() - 150) or 560
		local font, pad = "GameFontNormalLarge", 20
		local function Total(fnt, pd)
			local probe = Label(f, "", fnt)
			local sum = 0
			for _, q in ipairs(pages) do
				probe:SetText(q.short or q.title)
				sum = sum + math.floor((probe:GetStringWidth() or 80) + pd) + 4
			end
			probe:Hide()
			return sum
		end
		if Total(font, pad) > room then
			font = "GameFontNormal"
			if Total(font, pad) > room then pad = 12 end
		end
		local x = 0
		f.subTabs = {}
		for _, q in ipairs(pages) do
			local b = CreateFrame("Button", nil, f)
			local lbl = Label(b, q.short or q.title, font, q == p and C.gold or C.muted)
			lbl:SetPoint("LEFT", pad / 2, 1)
			local w = math.floor((lbl:GetStringWidth() or 80) + pad)
			b:SetSize(w, 28)
			b:SetPoint("TOPLEFT", x, 4)
			local under = Tex(b, "ARTWORK", q == p and C.gold or C.line)
			under:SetHeight(q == p and 2 or 1)
			under:SetPoint("BOTTOMLEFT", 6, 0)
			under:SetPoint("BOTTOMRIGHT", -6, 0)
			if q ~= p then
				local hl = b:CreateTexture(nil, "HIGHLIGHT")
				hl:SetTexture(FLAT)
				hl:SetVertexColor(1, 1, 1, 0.05)
				hl:SetAllPoints()
				b:SetScript("OnClick", function() NS.ShowPage(q) end)
			end
			f.subTabs[#f.subTabs + 1] = { btn = b, page = q }
			x = x + w + 4
		end
	else
		local title = Label(f, p.title, "GameFontNormalLarge", C.gold)
		title:SetPoint("TOPLEFT", 0, -2)
	end
	local desc = Label(f, p.desc, "GameFontHighlightSmall", C.muted)
	desc:SetPoint("TOPLEFT", 0, -30)
	desc:SetPoint("RIGHT", f, "RIGHT", 0, 0)
	desc:SetSpacing(2)
	local line = f:CreateTexture(nil, "ARTWORK")
	line:SetHeight(1)
	line:SetPoint("TOPLEFT", 0, -64)
	line:SetPoint("TOPRIGHT", 0, -64)
	UI.Gradient(line, "HORIZONTAL", C.gold, { C.gold[1], C.gold[2], C.gold[3], 0 })
	-- o corpo rola quando o conteúdo passa da janela (o que cabe fica igual)
	local sf = CreateFrame("ScrollFrame", nil, f)
	sf:SetPoint("TOPLEFT", 0, -80)
	sf:SetPoint("BOTTOMRIGHT", 0, 0)
	local VIEW_W, VIEW_H = WIN_W - SIDE_W - 56, WIN_H - 44 - 80
	f.body = CreateFrame("Frame", nil, sf)
	f.body:SetSize(VIEW_W, VIEW_H)
	sf:SetScrollChild(f.body)
	f.scroll = sf
	-- barrinha na margem direita (arrastar, clicar na trilha, rodinha)
	local bar = CreateFrame("Frame", nil, f)
	bar:SetWidth(6)
	bar:SetPoint("TOPLEFT", sf, "TOPRIGHT", 12, 0)
	bar:SetPoint("BOTTOMLEFT", sf, "BOTTOMRIGHT", 12, 0)
	local track = bar:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	track:SetColorTexture(1, 1, 1, 0.05)
	local thumb = CreateFrame("Button", nil, bar)
	thumb:SetPoint("TOPLEFT")
	thumb:SetPoint("TOPRIGHT")
	thumb:SetHeight(40)
	local tt = thumb:CreateTexture(nil, "ARTWORK")
	tt:SetAllPoints()
	tt:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.55)
	bar:Hide()
	local maxScroll = 0
	local function Place()
		local v = math.max(0, math.min(sf:GetVerticalScroll() or 0, maxScroll))
		if maxScroll <= 0 then return end
		local th = math.max(24, math.floor(VIEW_H * VIEW_H / (VIEW_H + maxScroll)))
		thumb:SetHeight(th)
		thumb:ClearAllPoints()
		local y = math.floor((VIEW_H - th) * v / maxScroll + 0.5)
		thumb:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -y)
		thumb:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, -y)
	end
	local function ScrollTo(v)
		v = math.max(0, math.min(v, maxScroll))
		sf:SetVerticalScroll(v)
		Place()
	end
	-- altura do conteúdo: o ponto mais baixo do que está à mostra
	local function Fit()
		local top = f.body:GetTop()
		if not top then return end
		local low = 0
		for _, ch in ipairs({ f.body:GetChildren() }) do
			if ch:IsShown() then
				local b = ch:GetBottom()
				if b then low = math.max(low, top - b) end
			end
		end
		local h = math.min(3000, math.max(VIEW_H, math.ceil(low)))
		if math.abs((f.body:GetHeight() or 0) - h) > 1 then f.body:SetHeight(h) end
		maxScroll = h - VIEW_H
		bar:SetShown(maxScroll > 1)
		if maxScroll <= 1 then maxScroll = 0 end
		ScrollTo(sf:GetVerticalScroll() or 0)
	end
	f.FitBody = Fit
	f.ScrollTo = ScrollTo
	f.GetMaxScroll = function() return maxScroll end
	sf:EnableMouseWheel(true)
	sf:SetScript("OnMouseWheel", function(_, d)
		if maxScroll > 0 then ScrollTo((sf:GetVerticalScroll() or 0) - d * 50) end
	end)
	thumb:SetScript("OnMouseDown", function(self)
		local _, y0 = GetCursorPosition()
		local sc = self:GetEffectiveScale() or 1
		local v0 = sf:GetVerticalScroll() or 0
		self:SetScript("OnUpdate", function()
			if not IsMouseButtonDown("LeftButton") then self:SetScript("OnUpdate", nil) return end
			local _, y = GetCursorPosition()
			local range = VIEW_H - (self:GetHeight() or 40)
			if range > 0 then ScrollTo(v0 + ((y0 - y) / sc) / range * maxScroll) end
		end)
	end)
	thumb:SetScript("OnMouseUp", function(self) self:SetScript("OnUpdate", nil) end)
	bar:EnableMouse(true)
	bar:SetScript("OnMouseDown", function()
		local _, y = GetCursorPosition()
		y = y / (bar:GetEffectiveScale() or 1)
		local tTop, tBot = thumb:GetTop(), thumb:GetBottom()
		if tTop and y > tTop then ScrollTo((sf:GetVerticalScroll() or 0) - VIEW_H * 0.8)
		elseif tBot and y < tBot then ScrollTo((sf:GetVerticalScroll() or 0) + VIEW_H * 0.8) end
	end)
	-- confere de tempos em tempos (cartões mudam de altura com as opções)
	local acc = 1
	f:SetScript("OnUpdate", function(_, e)
		acc = acc + e
		if acc < 0.5 then return end
		acc = 0
		Fit()
	end)
	p.frame = f
	p.widgets = {}
	UI.track = p.widgets
	p.build(f.body, f)
	UI.track = nil
end

local function ShowPage(p)
	if not p then return end
	if not p.frame then BuildPage(p) end
	current = p
	if p.group and groups[p.group] then groups[p.group].last = p end
	for _, q in ipairs(pages) do
		if q.frame then q.frame:SetShown(q == p) end
	end
	for _, t in ipairs(win.tabs) do PaintTab(t) end
	NS.Refresh()
	if NS.PadNavOnPage then NS.PadNavOnPage(p) end
end
NS.ShowPage = ShowPage

local function BuildWindow()
	win = CreateFrame("Frame", "EngenhocaMenu", UIParent)
	win:SetSize(WIN_W, WIN_H)
	win:SetPoint("CENTER")
	win:SetFrameStrata("DIALOG")
	win:SetClampedToScreen(true)
	win:SetMovable(true)
	win:EnableMouse(true)
	win:RegisterForDrag("LeftButton")
	win:SetScript("OnDragStart", win.StartMoving)
	win:SetScript("OnDragStop", win.StopMovingOrSizing)
	win:Hide()
	tinsert(UISpecialFrames, "EngenhocaMenu") -- Esc fecha

	UI.Shadow(win)
	local edge = Tex(win, "BACKGROUND", { 0, 0, 0, 1 })
	edge:SetAllPoints()
	local bg = win:CreateTexture(nil, "BACKGROUND", nil, 1)
	bg:SetPoint("TOPLEFT", 1, -1)
	bg:SetPoint("BOTTOMRIGHT", -1, 1)
	UI.Gradient(bg, "VERTICAL", C.bgBot, C.bgTop)
	UI.Border(win, C.line, -1, "BORDER", 2)

	-- lateral
	local side = win:CreateTexture(nil, "BORDER")
	side:SetPoint("TOPLEFT", 2, -2)
	side:SetPoint("BOTTOMLEFT", 2, 2)
	side:SetWidth(SIDE_W - 2)
	UI.Gradient(side, "VERTICAL", C.sideBot, C.sideTop)
	local sideLine = Tex(win, "ARTWORK", C.line)
	sideLine:SetWidth(1)
	sideLine:SetPoint("TOPLEFT", SIDE_W, -2)
	sideLine:SetPoint("BOTTOMLEFT", SIDE_W, 2)

	local logoFrame = CreateFrame("Frame", nil, win)
	logoFrame:SetSize(36, 36)
	logoFrame:SetPoint("TOPLEFT", 18, -18)
	Box(logoFrame, C.gold, { 0, 0, 0, 1 })
	local logo = logoFrame:CreateTexture(nil, "ARTWORK")
	logo:SetTexture(ICON)
	logo:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	logo:SetPoint("TOPLEFT", 1, -1)
	logo:SetPoint("BOTTOMRIGHT", -1, 1)
	local name = Label(win, L.TITLE, "GameFontNormalLarge", C.gold)
	name:SetPoint("TOPLEFT", logoFrame, "TOPRIGHT", 12, -2)
	local ver = Label(win, "v" .. NS.VERSION, "GameFontHighlightSmall", C.muted)
	ver:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -6)
	-- idioma: um botão com cara de botão ao lado da versão; clicar abre a
	-- lista (Auto / Português / English / Español) e pede para recarregar
	local lang = CreateFrame("Button", nil, win)
	lang:SetHeight(16)
	lang:SetPoint("LEFT", ver, "RIGHT", 10, 0)
	Box(lang, C.line, { 0.06, 0.05, 0.04, 1 })
	lang.text = Label(lang, "", "GameFontHighlightSmall", C.gold)
	lang.text:SetPoint("LEFT", 5, 0)
	lang.arrow = lang:CreateTexture(nil, "ARTWORK")
	lang.arrow:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
	lang.arrow:SetSize(10, 10)
	lang.arrow:SetPoint("LEFT", lang.text, "RIGHT", 2, -1)
	local function LangName(code)
		if code == "auto" then
			local g = NS.AutoLang and NS.AutoLang() or NS.LANG
			return L.LANG_AUTO .. " (" .. (NS.LANG_NAMES[g] or g) .. ")"
		end
		return NS.LANG_NAMES[code] or code
	end
	-- o idioma escolhido (que vale depois de recarregar) e se falta recarregar
	local function Chosen()
		local c = NS.db and NS.db.lang
		return c or (NS.AutoLang and NS.AutoLang()) or NS.LANG
	end
	local function Pending() return Chosen() ~= NS.LANG end
	local function LangPaint()
		-- só a sigla (PT / EN / ES): o nome inteiro fica na lista e na dica
		lang.text:SetText(Chosen():upper())
		local c = Pending() and C.white or C.gold
		lang.text:SetTextColor(c[1], c[2], c[3])
		lang:SetWidth(math.max(30, lang.text:GetStringWidth() + 5 + 2 + 10 + 4))
	end
	LangPaint()
	-- a lista (o próprio quadro, sem a pergunta do jogo: escolher marca a
	-- opção e mostra "Recarregar agora" embaixo)
	local ROWS_H = #NS.LANG_ORDER * 22 + 8
	local menu = CreateFrame("Frame", nil, lang)
	menu:SetFrameStrata("FULLSCREEN_DIALOG")
	menu:SetPoint("TOPLEFT", lang, "BOTTOMLEFT", 0, -2)
	menu:SetSize(176, ROWS_H)
	Box(menu, C.gold, { 0.05, 0.04, 0.03, 0.98 })
	menu:EnableMouse(true)
	menu:Hide()
	menu.rows = {}
	menu.note = Label(menu, "", "GameFontHighlightSmall", C.muted)
	menu.note:SetPoint("TOPLEFT", 10, -ROWS_H - 4)
	menu.note:SetWidth(156)
	menu.reload = UI.Button(menu, 160, 24, "", "primary")
	menu.reload:SetPoint("BOTTOM", 0, 8)
	menu.reload:SetScript("OnClick", function() if ReloadUI then ReloadUI() end end)
	local MenuPaint
	local function Pick(code)
		if not NS.db then return end
		NS.db.lang = code ~= "auto" and code or nil
		LangPaint()
		MenuPaint()
		if not Pending() then menu:Hide() end -- (voltou ao idioma de agora: nada a recarregar)
	end
	for i, code in ipairs(NS.LANG_ORDER) do
		local r = CreateFrame("Button", nil, menu)
		r:SetSize(168, 22)
		r:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 22)
		if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
		r.hl = Tex(r, "BACKGROUND", { 1, 0.82, 0, 0.12 })
		r.hl:SetAllPoints()
		r.hl:Hide()
		r.check = r:CreateTexture(nil, "ARTWORK")
		r.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
		r.check:SetSize(16, 16)
		r.check:SetPoint("LEFT", 2, 0)
		r.text = Label(r, "", "GameFontHighlightSmall", C.text)
		r.text:SetPoint("LEFT", 22, 0)
		r.code = code
		r:SetScript("OnEnter", function() r.hl:Show() end)
		r:SetScript("OnLeave", function() r.hl:Hide() end)
		r:SetScript("OnClick", function() Pick(code) end)
		menu.rows[i] = r
	end
	MenuPaint = function()
		local cur = NS.db and NS.db.lang or "auto"
		for _, r in ipairs(menu.rows) do
			r.text:SetText(LangName(r.code))
			r.check:SetShown(r.code == cur)
			local c = r.code == cur and C.gold or C.text
			r.text:SetTextColor(c[1], c[2], c[3])
		end
		local pend = Pending()
		menu.note:SetShown(pend)
		menu.reload:SetShown(pend)
		if pend then
			menu.note:SetText(L.LANG_PENDING)
			menu.reload.text:SetText(L.LANG_RELOAD_NOW)
			menu:SetHeight(ROWS_H + 4 + (menu.note:GetStringHeight() or 12) + 6 + 24 + 8)
		else
			menu:SetHeight(ROWS_H)
		end
	end
	-- clicar fora fecha (IsMouseOver é do próprio quadro; o MouseIsOver
	-- global pode faltar, e aí a lista fechava antes do clique contar)
	local function Over(fr) return fr and fr.IsMouseOver and fr:IsMouseOver() end
	menu:SetScript("OnShow", function(self)
		if self.RegisterEvent then pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end
	end)
	menu:SetScript("OnHide", function(self)
		if self.UnregisterEvent then pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end
	end)
	menu:SetScript("OnEvent", function(self)
		if Over(self) or Over(lang) then return end
		self:Hide()
	end)
	lang:SetScript("OnClick", function()
		if menu:IsShown() then menu:Hide() return end
		MenuPaint()
		menu:Show()
		GameTooltip:Hide()
	end)
	lang:SetScript("OnEnter", function(self)
		UI.Paint(self.edge, C.gold)
		if menu:IsShown() then return end
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(L.LANG_TITLE .. ": " .. LangName(NS.db and NS.db.lang or "auto"), C.gold[1], C.gold[2], C.gold[3])
		GameTooltip:AddLine(L.LANG_TIP, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	lang:SetScript("OnLeave", function(self)
		UI.Paint(self.edge, C.line)
		GameTooltip:Hide()
	end)
	lang.menu = menu
	win.lang = lang
	local logoLine = win:CreateTexture(nil, "ARTWORK")
	logoLine:SetHeight(1)
	logoLine:SetPoint("TOPLEFT", 18, -70)
	logoLine:SetPoint("TOPRIGHT", win, "TOPLEFT", SIDE_W - 18, -70)
	UI.Gradient(logoLine, "HORIZONTAL", C.line, { C.line[1], C.line[2], C.line[3], 0 })

	win.tabs = {}
	local y = -84
	-- itens do menu: abas soltas + um item por grupo, na ordem
	local items, seen = {}, {}
	for _, p in ipairs(pages) do
		local g = p.group and groups[p.group]
		if g then
			if not seen[g.key] then
				seen[g.key] = true
				items[#items + 1] = { title = g.title, sub = g.sub, icon = g.icon, order = g.order or p.order, group = g }
			end
		else
			items[#items + 1] = { title = p.title, sub = p.sub, icon = p.icon, order = p.order, page = p }
		end
	end
	table.sort(items, function(a, b) return (a.order or 99) < (b.order or 99) end)
	-- os itens cabem até o botão "Mover peças na tela" (em cima dele, com folga):
	-- com muitos, cada um fica um pouco mais baixo (54 é o normal, 44 o mínimo)
	local room = WIN_H - 84 - 68
	local step = math.max(44, math.min(54, math.floor(room / math.max(1, #items))))
	for _, p in ipairs(items) do
		local t = CreateFrame("Button", nil, win)
		t:SetSize(SIDE_W - 4, step - 4)
		t:SetPoint("TOPLEFT", 2, y)
		t.page = p.page
		t.group = p.group
		t.bg = t:CreateTexture(nil, "BACKGROUND")
		t.bg:SetAllPoints()
		UI.Gradient(t.bg, "HORIZONTAL", { C.gold[1], C.gold[2], C.gold[3], 0.18 }, { C.gold[1], C.gold[2], C.gold[3], 0 })
		t.bar = Tex(t, "ARTWORK", C.gold)
		t.bar:SetWidth(3)
		t.bar:SetPoint("TOPLEFT", 0, -6)
		t.bar:SetPoint("BOTTOMLEFT", 0, 6)
		t.iconFrame = CreateFrame("Frame", nil, t)
		t.iconFrame:SetSize(30, 30)
		t.iconFrame:SetPoint("LEFT", 16, 0)
		Box(t.iconFrame, C.line, { 0, 0, 0, 1 })
		t.icon = t.iconFrame:CreateTexture(nil, "ARTWORK")
		t.icon:SetTexture(p.icon)
		t.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		t.icon:SetPoint("TOPLEFT", 1, -1)
		t.icon:SetPoint("BOTTOMRIGHT", -1, 1)
		t.label = Label(t, p.title, "GameFontHighlight")
		t.label:SetPoint("TOPLEFT", t.iconFrame, "TOPRIGHT", 11, -1)
		t.sub = Label(t, p.sub or "", "GameFontHighlightSmall", C.muted)
		t.sub:SetPoint("TOPLEFT", t.label, "BOTTOMLEFT", 0, -3)
		t.sub:SetPoint("RIGHT", t, "RIGHT", -8, 0)
		t.sub:SetWordWrap(false)
		local hl = t:CreateTexture(nil, "HIGHLIGHT")
		hl:SetTexture(FLAT)
		hl:SetVertexColor(1, 1, 1, 0.04)
		hl:SetAllPoints()
		t:SetScript("OnClick", function()
			if p.group then
				ShowPage(p.group.last or GroupPages(p.group.key)[1])
			else
				ShowPage(p.page)
			end
		end)
		win.tabs[#win.tabs + 1] = t
		y = y - step
	end

	local foot = Label(win, L.FOOT, "GameFontHighlightSmall", C.muted)
	foot:SetPoint("BOTTOMLEFT", 18, 14)
	foot:SetPoint("RIGHT", win, "LEFT", SIDE_W - 14, 0)
	-- mover as peças da Engenhoca na tela (modo de edição)
	local edit = Button(win, SIDE_W - 36, 26, L.EDIT_BTN)
	edit:SetPoint("BOTTOMLEFT", 18, 34)
	edit:SetScript("OnClick", function() if NS.Movers then NS.Movers.Start() end end)
	win.editBtn = edit

	local close = UI.CloseButton(win, 24)
	close:SetPoint("TOPRIGHT", -10, -10)
	close:SetFrameLevel(win:GetFrameLevel() + 20)
	close:SetScript("OnClick", function() win:Hide() end)
	win.closeBtn = close

	win:SetScript("OnShow", function()
		NS.Refresh()
		if NS.PadNavSync then NS.PadNavSync(true) end
	end)
	win:SetScript("OnHide", function()
		if NS.PadNavSync then NS.PadNavSync(false) end
		if NS.CastPlaceholder then NS.CastPlaceholder(false) end
		if NS.OnMenuHide then NS.OnMenuHide() end
	end)
	if NS.AttachPadNav then NS.AttachPadNav(win) end
end

local function FindPage(key)
	for _, p in ipairs(pages) do
		if p.key == key then return p end
	end
end

-- Abre/fecha a janela. Com uma aba: abre nela (ou fecha se já está nela).
function NS.ToggleMenu(key)
	if not win then BuildWindow() end
	local want = key and FindPage(key) or current or pages[1]
	if win:IsShown() and (not key or current == want) then
		win:Hide()
		return
	end
	win:Show()
	ShowPage(want)
end

function NS.Refresh()
	if float then
		local c = db.enabled and C.gold or C.off
		UI.Paint(float.edge, c)
		float.icon:SetDesaturated(not db.enabled)
		float.icon:SetAlpha(db.enabled and 1 or 0.6)
	end
	if win and win:IsShown() and current and current.widgets then
		for _, w in ipairs(current.widgets) do w.Update() end
	end
end

-- Chave no topo da página (à direita do título, longe do X de fechar)
function NS.HeaderSwitch(frame, get, set)
	local sw = UI.Switch(frame, get, set)
	sw:SetPoint("TOPRIGHT", -26, 0)
	frame.headerSwitch = sw
	return sw
end

------------------------------------------------------------------------
-- Navegação completa pelo Controle (GamePad) em TODOS os menus da Engenhoca
-- Descoberta espacial 2D automática: funciona na lateral, sub-abas, idioma,
-- checkboxes, chips, chaves, sliders, caixas de texto e rolagem (R-Stick).
------------------------------------------------------------------------
do
	local padWin, padCursor, padBar, padHint
	local focused = nil -- { obj, kind, zone }
	local stickTick = CreateFrame("Frame")
	stickTick:Hide()
	local lsDir, lsNext = nil, 0
	local rsY = 0
	local pulseAcc = 0

	local HINTS = {
		pt = {
			normal = "|cffffd447[D-Pad]|r Navegar   |cffffd447[A]|r Selecionar   |cffffd447[B]|r Voltar/Fechar   |cffffd447[LB/RB]|r Sub-abas   |cffffd447[LT/RT]|r Categorias   |cffffd447[Y]|r Ligar/Desligar   |cffffd447[R-Stick]|r Rolar",
			slider = "|cffffd447[Esq/Dir]|r Ajustar valor   |cffffd447[Cima/Baixo]|r Outra opção   |cffffd447[B]|r Voltar   |cffffd447[LB/RB]|r Sub-abas   |cffffd447[LT/RT]|r Categorias",
		},
		en = {
			normal = "|cffffd447[D-Pad]|r Navigate   |cffffd447[A]|r Select   |cffffd447[B]|r Back/Close   |cffffd447[LB/RB]|r Sub-tabs   |cffffd447[LT/RT]|r Categories   |cffffd447[Y]|r Toggle   |cffffd447[R-Stick]|r Scroll",
			slider = "|cffffd447[Left/Right]|r Adjust value   |cffffd447[Up/Down]|r Next option   |cffffd447[B]|r Back   |cffffd447[LB/RB]|r Sub-tabs   |cffffd447[LT/RT]|r Categories",
		},
		es = {
			normal = "|cffffd447[D-Pad]|r Navegar   |cffffd447[A]|r Seleccionar   |cffffd447[B]|r Volver/Cerrar   |cffffd447[LB/RB]|r Sub-pestañas   |cffffd447[LT/RT]|r Categorías   |cffffd447[Y]|r Activar   |cffffd447[R-Stick]|r Desplazar",
			slider = "|cffffd447[Izq/Der]|r Ajustar valor   |cffffd447[Arriba/Abajo]|r Otra opción   |cffffd447[B]|r Volver   |cffffd447[LB/RB]|r Sub-pestañas   |cffffd447[LT/RT]|r Categorías",
		},
	}

	local function HintText(kind)
		local lang = (NS.LANG == "en" or NS.LANG == "es") and NS.LANG or "pt"
		local t = HINTS[lang] or HINTS.pt
		return (kind == "slider") and t.slider or t.normal
	end

	local function PadSound(id)
		if PlaySound then pcall(PlaySound, id or 856) end
	end

	local function ObjVisible(f)
		if not f or not f.IsVisible or not f:IsVisible() then return false end
		local a = f.GetEffectiveAlpha and f:GetEffectiveAlpha() or 1
		if a < 0.08 then return false end
		local w, h = f.GetWidth and f:GetWidth() or 0, f.GetHeight and f:GetHeight() or 0
		return w >= 14 and h >= 14
	end

	local function RectOf(f)
		if not (f and f.GetRect) then return nil end
		local ok, l, b, w, h = pcall(f.GetRect, f)
		if not (ok and l and b and w and h and w > 0 and h > 0) then return nil end
		local sc = (f.GetEffectiveScale and f:GetEffectiveScale()) or 1
		l, b, w, h = l * sc, b * sc, w * sc, h * sc
		return l, b, l + w, b + h, l + w * 0.5, b + h * 0.5
	end

	local function AddItem(list, seen, obj, kind, zone)
		if not obj or seen[obj] or not ObjVisible(obj) then return end
		local l, b, r, t, cx, cy = RectOf(obj)
		if not l then return end
		seen[obj] = true
		list[#list + 1] = { obj = obj, kind = kind, zone = zone, l = l, b = b, r = r, t = t, cx = cx, cy = cy }
	end

	local function WalkBody(frame, list, seen, depth)
		if not frame or depth > 8 or not frame.IsVisible or not frame:IsVisible() then return end
		if (frame.GetEffectiveAlpha and frame:GetEffectiveAlpha() or 1) < 0.08 then return end
		if frame._padSlider then
			AddItem(list, seen, frame, "slider", "body")
			return
		end
		local ot = frame.GetObjectType and frame:GetObjectType() or ""
		if ot == "Button" then
			local en = (not frame.IsEnabled) or frame:IsEnabled()
			local hasClick = frame.GetScript and (frame:GetScript("OnClick") or frame:GetScript("OnMouseDown"))
			if en and hasClick then
				AddItem(list, seen, frame, "button", "body")
				return
			end
		elseif ot == "EditBox" then
			local en = (not frame.IsEnabled) or frame:IsEnabled()
			if en then
				AddItem(list, seen, frame, "edit", "body")
				return
			end
		end
		if frame.GetChildren then
			for _, ch in ipairs({ frame:GetChildren() }) do
				WalkBody(ch, list, seen, depth + 1)
			end
		end
	end

	local function CollectFocusables()
		local list, seen = {}, {}
		if not (padWin and padWin:IsShown()) then return list end
		-- Se o menu suspenso de idioma estiver aberto, foca exclusivamente nele!
		if padWin.lang and padWin.lang.menu and padWin.lang.menu:IsShown() then
			local m = padWin.lang.menu
			for _, r in ipairs(m.rows or {}) do AddItem(list, seen, r, "button", "popup") end
			if m.reload and m.reload:IsShown() then AddItem(list, seen, m.reload, "button", "popup") end
			return list
		end
		-- 1) Lateral: idioma, categorias e "Mover peças na tela"
		if padWin.lang then AddItem(list, seen, padWin.lang, "button", "sidebar") end
		for _, t in ipairs(padWin.tabs or {}) do AddItem(list, seen, t, "button", "sidebar") end
		if padWin.editBtn then AddItem(list, seen, padWin.editBtn, "button", "sidebar") end
		-- 2) Cabeçalho da página ativa: sub-abas e chave Ligado/Desligado
		local pf = current and current.frame
		if pf and pf:IsShown() then
			for _, st in ipairs(pf.subTabs or {}) do
				AddItem(list, seen, st.btn, "button", "header")
			end
			if pf.headerSwitch then AddItem(list, seen, pf.headerSwitch, "button", "header") end
			-- 3) Corpo da página ativa (todos os cartões, caixas, chips, sliders e botões)
			if pf.body then WalkBody(pf.body, list, seen, 0) end
		end
		return list
	end

	local function EnsureInView(item)
		if not (item and item.zone == "body" and current and current.frame) then return end
		local pf = current.frame
		local sf = pf.scroll
		if not (sf and pf.ScrollTo and pf.GetMaxScroll) then return end
		local maxS = pf.GetMaxScroll() or 0
		if maxS <= 1 then return end
		local _, sb, _, st = RectOf(sf)
		local _, ib, _, it = RectOf(item.obj)
		if not (sb and st and ib and it) then return end
		local sc = (sf:GetEffectiveScale() or 1)
		local cur = sf:GetVerticalScroll() or 0
		local pad = 22 * sc
		if it > st - pad then
			pf.ScrollTo(cur - (it - (st - pad)) / sc)
		elseif ib < sb + pad then
			pf.ScrollTo(cur + ((sb + pad) - ib) / sc)
		end
	end

	local function PaintCursor()
		if not padCursor then return end
		if not (padWin and padWin:IsShown() and NS.IsGamepadActive and NS.IsGamepadActive() and focused and ObjVisible(focused.obj)) then
			padCursor:Hide()
			return
		end
		local obj = focused.obj
		local pad = (focused.zone == "sidebar" and obj ~= padWin.lang) and 1 or 3
		padCursor:ClearAllPoints()
		padCursor:SetPoint("TOPLEFT", obj, "TOPLEFT", -pad, pad)
		padCursor:SetPoint("BOTTOMRIGHT", obj, "BOTTOMRIGHT", pad, -pad)
		padCursor:Show()
		if padHint then padHint:SetText(HintText(focused.kind)) end
	end

	local function SetFocusItem(item, silent)
		focused = item
		if item then
			EnsureInView(item)
			PaintCursor()
			if not silent then PadSound(856) end
		else
			if padCursor then padCursor:Hide() end
		end
	end

	local function ActiveSidebarItem(list)
		for _, it in ipairs(list) do
			if it.zone == "sidebar" then
				local t = it.obj
				if (t.page and t.page == current) or (t.group and current and current.group == t.group.key) then
					return it
				end
			end
		end
		for _, it in ipairs(list) do
			if it.zone == "sidebar" and it.obj ~= padWin.lang then return it end
		end
		return list[1]
	end

	local function FirstBodyItem(list)
		local best = nil
		for _, it in ipairs(list) do
			if it.zone == "body" then
				if not best or it.t > best.t + 12 or (math.abs(it.t - best.t) <= 12 and it.l < best.l) then
					best = it
				end
			end
		end
		return best
	end

	local function FindEntry(list, obj)
		for _, it in ipairs(list) do
			if it.obj == obj then return it end
		end
		return nil
	end

	local function StepSlider(item, dir)
		local ps = item and item.obj and item.obj._padSlider
		if not (ps and ps.s) then return false end
		local cur = ps.s:GetValue() or ps.min
		local nxt = math.min(ps.max, math.max(ps.min, cur + dir * ps.step))
		ps.s:SetValue(nxt)
		PadSound(856)
		return true
	end

	local function MoveFocus(dx, dy)
		local list = CollectFocusables()
		if #list == 0 then return end
		local cur = focused and FindEntry(list, focused.obj) or nil
		if not cur then
			SetFocusItem(ActiveSidebarItem(list), false)
			return
		end
		-- Slider: esquerda/direita ajusta direto o valor!
		if cur.kind == "slider" and dx ~= 0 and dy == 0 then
			StepSlider(cur, dx)
			return
		end
		-- Lateral -> Direita: entra direto no primeiro controle da página!
		if cur.zone == "sidebar" and dx > 0 then
			local target = FirstBodyItem(list)
			if not target then
				for _, it in ipairs(list) do
					if it.zone == "header" then target = it; break end
				end
			end
			if target then SetFocusItem(target, false); return end
		end
		-- Busca espacial 2D na direção (dx, dy)
		local function BestIn(zoneFilter)
			local best, bestScore = nil, math.huge
			for _, it in ipairs(list) do
				if it.obj ~= cur.obj and (not zoneFilter or zoneFilter(it)) then
					local vx, vy = it.cx - cur.cx, it.cy - cur.cy
					local primary = vx * dx + vy * dy
					if primary > 4 then
						local perp = math.abs(vx * dy - vy * dx)
						local score = primary + perp * 2.6
						if score < bestScore then
							bestScore = score
							best = it
						end
					end
				end
			end
			return best
		end
		-- Primeiro tenta dentro da mesma zona; se for header/body permite cruzar verticalmente entre header <-> body
		local nxt = BestIn(function(it) return it.zone == cur.zone end)
		if not nxt and dy ~= 0 and (cur.zone == "body" or cur.zone == "header") then
			nxt = BestIn(function(it) return it.zone == "body" or it.zone == "header" end)
		end
		-- Corpo/Cabeçalho -> Esquerda sem mais controles: volta limpo para a categoria ativa na lateral!
		if not nxt and dx < 0 and (cur.zone == "body" or cur.zone == "header") then
			nxt = ActiveSidebarItem(list)
		end
		if nxt then SetFocusItem(nxt, false) end
	end

	local function CycleSidebar(dir)
		if not (padWin and padWin.tabs and #padWin.tabs > 0) then return end
		local idx = 1
		for i, t in ipairs(padWin.tabs) do
			if (t.page and t.page == current) or (t.group and current and current.group == t.group.key) then
				idx = i; break
			end
		end
		local n = #padWin.tabs
		local nxt = ((idx - 1 + dir) % n) + 1
		local btn = padWin.tabs[nxt]
		if btn and btn:GetScript("OnClick") then
			pcall(btn:GetScript("OnClick"), btn, "LeftButton")
			PadSound(841)
		end
	end

	local function CycleSubTab(dir)
		if not (current and current.group) then
			CycleSidebar(dir)
			return
		end
		local gp = GroupPages(current.group)
		if #gp <= 1 then
			CycleSidebar(dir)
			return
		end
		local idx = 1
		for i, q in ipairs(gp) do
			if q == current then idx = i; break end
		end
		local nxt = ((idx - 1 + dir) % #gp) + 1
		ShowPage(gp[nxt])
		PadSound(841)
	end

	local function ActivateFocused()
		local list = CollectFocusables()
		local cur = focused and FindEntry(list, focused.obj) or nil
		if not cur then
			SetFocusItem(ActiveSidebarItem(list), false)
			return
		end
		local obj = cur.obj
		if cur.kind == "slider" then
			local ps = obj._padSlider
			if ps and ps.s then
				local v = (ps.s:GetValue() or ps.min) + ps.step
				if v > ps.max then v = ps.min end
				ps.s:SetValue(v)
				PadSound(856)
			end
			return
		elseif cur.kind == "edit" then
			if obj.SetFocus then pcall(obj.SetFocus, obj) end
			PadSound(856)
			return
		end
		-- Botão / Check / Chip / Switch / Aba / Sub-aba
		if obj.Click then
			pcall(obj.Click, obj, "LeftButton")
		elseif obj.GetScript then
			local fn = obj:GetScript("OnClick") or obj:GetScript("OnMouseDown")
			if fn then pcall(fn, obj, "LeftButton") end
		end
		PadSound(856)
		-- Se abriu o dropdown de idioma, foca o primeiro item dele imediatamente
		if padWin.lang and padWin.lang.menu and padWin.lang.menu:IsShown() then
			local mlist = CollectFocusables()
			if mlist[1] then SetFocusItem(mlist[1], true) end
		else
			if C_Timer and C_Timer.After then
				C_Timer.After(0, PaintCursor)
			else
				PaintCursor()
			end
		end
	end

	local function HandleBack()
		-- 1) Se alguma caixa de texto tem foco, tira o foco dela
		local curFocus = GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() or nil
		if curFocus and curFocus.ClearFocus then
			pcall(curFocus.ClearFocus, curFocus)
			PadSound(856)
			return
		end
		-- 2) Se o menu de idioma está aberto, fecha ele primeiro
		if padWin.lang and padWin.lang.menu and padWin.lang.menu:IsShown() then
			padWin.lang.menu:Hide()
			local list = CollectFocusables()
			SetFocusItem(FindEntry(list, padWin.lang) or ActiveSidebarItem(list), false)
			return
		end
		-- 3) Se está dentro do conteúdo da página, volta 1 nível para a lateral; se já na lateral, fecha a janela!
		if focused and (focused.zone == "body" or focused.zone == "header") then
			local list = CollectFocusables()
			SetFocusItem(ActiveSidebarItem(list), false)
			return
		end
		PadSound(856)
		padWin:Hide()
	end

	local function OnPadButton(_, btn)
		if not (padWin and padWin:IsShown() and NS.IsGamepadActive and NS.IsGamepadActive()) then return end
		if btn == "PADDUP" then
			MoveFocus(0, 1)
		elseif btn == "PADDDOWN" then
			MoveFocus(0, -1)
		elseif btn == "PADDLEFT" then
			MoveFocus(-1, 0)
		elseif btn == "PADDRIGHT" then
			MoveFocus(1, 0)
		elseif btn == "PAD1" then
			ActivateFocused()
		elseif btn == "PAD2" then
			HandleBack()
		elseif btn == "PADLSHOULDER" then
			CycleSubTab(-1)
		elseif btn == "PADRSHOULDER" then
			CycleSubTab(1)
		elseif btn == "PADLTRIGGER" then
			CycleSidebar(-1)
		elseif btn == "PADRTRIGGER" then
			CycleSidebar(1)
		elseif btn == "PAD4" then
			local sw = current and current.frame and current.frame.headerSwitch
			if sw and ObjVisible(sw) then
				if sw.Click then pcall(sw.Click, sw, "LeftButton") end
				PadSound(856)
			end
		end
	end

	local function OnPadStick(_, stick, x, y, len)
		if not (padWin and padWin:IsShown() and NS.IsGamepadActive and NS.IsGamepadActive()) then return end
		if stick == "Left" or stick == "Movement" then
			if (len or 0) < 0.55 then
				lsDir = nil
			else
				local dir
				if math.abs(x) >= math.abs(y) then
					dir = (x > 0) and "R" or "L"
				else
					dir = (y > 0) and "U" or "D"
				end
				if dir ~= lsDir then
					lsDir = dir
					lsNext = (GetTime and GetTime() or 0) + 0.30
					if dir == "U" then MoveFocus(0, 1)
					elseif dir == "D" then MoveFocus(0, -1)
					elseif dir == "L" then MoveFocus(-1, 0)
					elseif dir == "R" then MoveFocus(1, 0) end
				end
			end
		elseif stick == "Right" or stick == "Camera" or stick == "Look" then
			rsY = ((len or 0) >= 0.28) and (y or 0) or 0
		end
	end

	stickTick:SetScript("OnUpdate", function(_, el)
		if not (padWin and padWin:IsShown() and NS.IsGamepadActive and NS.IsGamepadActive()) then
			stickTick:Hide()
			return
		end
		-- Pulso suave do anel dourado de foco
		if padCursor and padCursor:IsShown() then
			pulseAcc = pulseAcc + el * 4.2
			local a = 0.72 + 0.28 * math.sin(pulseAcc)
			padCursor:SetAlpha(a)
		end
		-- Repetição confortável no analógico esquerdo
		if lsDir then
			local now = GetTime and GetTime() or 0
			if now >= lsNext then
				lsNext = now + 0.14
				if lsDir == "U" then MoveFocus(0, 1)
				elseif lsDir == "D" then MoveFocus(0, -1)
				elseif lsDir == "L" then MoveFocus(-1, 0)
				elseif lsDir == "R" then MoveFocus(1, 0) end
			end
		end
		-- Rolagem suave no analógico direito
		if rsY ~= 0 and current and current.frame and current.frame.scroll and current.frame.ScrollTo then
			local maxS = current.frame.GetMaxScroll and current.frame.GetMaxScroll() or 0
			if maxS > 1 then
				local cur = current.frame.scroll:GetVerticalScroll() or 0
				current.frame.ScrollTo(cur - rsY * 360 * el)
				PaintCursor()
			end
		end
	end)

	function NS.PadNavOnPage()
		if not (padWin and padWin:IsShown() and NS.IsGamepadActive and NS.IsGamepadActive()) then return end
		local keepZone = focused and focused.zone or "sidebar"
		if C_Timer and C_Timer.After then
			C_Timer.After(0, function()
				if not (padWin and padWin:IsShown()) then return end
				local list = CollectFocusables()
				if keepZone == "body" or keepZone == "header" then
					SetFocusItem(FirstBodyItem(list) or ActiveSidebarItem(list), true)
				else
					SetFocusItem(ActiveSidebarItem(list), true)
				end
			end)
		end
	end

	function NS.PadNavSync(shown)
		if not padWin then return end
		local on = shown and padWin:IsShown() and NS.IsGamepadActive and NS.IsGamepadActive() or false
		-- em combate não captura o controle (o jogador precisa das habilidades!)
		if on and InCombatLockdown and InCombatLockdown() then on = false end
		if padWin.EnableGamePadButton then pcall(padWin.EnableGamePadButton, padWin, on) end
		if padWin.EnableGamePadStick then pcall(padWin.EnableGamePadStick, padWin, on) end
		if padBar then padBar:SetShown(on) end
		lsDir, rsY = nil, 0
		if on then
			stickTick:Show()
			if C_Timer and C_Timer.After then
				C_Timer.After(0, function()
					if padWin and padWin:IsShown() then
						local list = CollectFocusables()
						SetFocusItem(ActiveSidebarItem(list), true)
					end
				end)
			end
		else
			stickTick:Hide()
			focused = nil
			if padCursor then padCursor:Hide() end
		end
	end

	function NS.AttachPadNav(w)
		padWin = w
		if not padCursor then
			padCursor = CreateFrame("Frame", nil, w)
			padCursor:SetFrameStrata("TOOLTIP")
			padCursor:SetFrameLevel(200)
			padCursor:EnableMouse(false)
			local fill = padCursor:CreateTexture(nil, "BACKGROUND")
			fill:SetAllPoints()
			fill:SetColorTexture(1.0, 0.84, 0.25, 0.12)
			UI.Border(padCursor, { 1.0, 0.84, 0.25, 1.0 }, 0, "OVERLAY", 7)
			UI.Border(padCursor, { 0.0, 0.0, 0.0, 0.85 }, -2, "BORDER", 6)
			padCursor:Hide()
		end
		if not padBar then
			padBar = CreateFrame("Frame", nil, w)
			padBar:SetSize(WIN_W, 26)
			padBar:SetPoint("TOP", w, "BOTTOM", 0, -4)
			padBar:SetFrameStrata("DIALOG")
			UI.Box(padBar, C.gold, { 0.05, 0.04, 0.035, 0.96 })
			padHint = Label(padBar, HintText("normal"), "GameFontHighlightSmall", C.text)
			padHint:SetPoint("CENTER", 0, 0)
			padBar:Hide()
		end
		if w.SetScript then
			pcall(w.SetScript, w, "OnGamePadButtonDown", OnPadButton)
			pcall(w.SetScript, w, "OnGamePadStick", OnPadStick)
		end
		local gpEv = CreateFrame("Frame")
		pcall(gpEv.RegisterEvent, gpEv, "GAME_PAD_ACTIVE_CHANGED")
		pcall(gpEv.RegisterEvent, gpEv, "GAME_PAD_CONNECTED")
		pcall(gpEv.RegisterEvent, gpEv, "GAME_PAD_DISCONNECTED")
		pcall(gpEv.RegisterEvent, gpEv, "PLAYER_REGEN_DISABLED")
		pcall(gpEv.RegisterEvent, gpEv, "PLAYER_REGEN_ENABLED")
		gpEv:SetScript("OnEvent", function(_, ev)
			if not (padWin and padWin:IsShown()) then return end
			if ev == "PLAYER_REGEN_DISABLED" then
				-- entrou em luta com o menu aberto: solta o controle na hora
				if padWin.EnableGamePadButton then pcall(padWin.EnableGamePadButton, padWin, false) end
				if padWin.EnableGamePadStick then pcall(padWin.EnableGamePadStick, padWin, false) end
				if padBar then padBar:Hide() end
				if padCursor then padCursor:Hide() end
				stickTick:Hide()
				return
			end
			NS.PadNavSync(true)
		end)
	end
end

-- Diagnóstico leve (0% CPU parado): se o cliente bloquear alguma ação da Engenhoca,
-- registra o nome exato da função para corrigirmos na hora.
do
	local tf = CreateFrame("Frame")
	local lastAt = 0
	pcall(tf.RegisterEvent, tf, "ADDON_ACTION_FORBIDDEN")
	pcall(tf.RegisterEvent, tf, "ADDON_ACTION_BLOCKED")
	tf:SetScript("OnEvent", function(_, ev, addon, fn)
		if addon ~= ADDON then return end
		local now = GetTime and GetTime() or 0
		NS._lastTaint = { ev = ev, fn = tostring(fn or "?"), at = now }
		-- guarda os últimos no arquivo salvo (para lermos depois sem depender do chat):
		-- quando, a função, o que estava sob o mouse e a pergunta do jogo aberta
		if NS.db then
			local rec = { when = date and date("%Y-%m-%d %H:%M:%S") or "?", ev = tostring(ev), fn = tostring(fn or "?") }
			pcall(function()
				local foci = GetMouseFoci and GetMouseFoci()
				local f = type(foci) == "table" and foci[1] or (GetMouseFocus and GetMouseFocus())
				if f and f.GetName then rec.mouse = f:GetName() or (f.GetParent and f:GetParent() and f:GetParent():GetName()) end
				local pops = {}
				for i = 1, 4 do
					local p = rawget(_G, "StaticPopup" .. i)
					if p and p:IsShown() and type(p.which) == "string" then pops[#pops + 1] = p.which end
				end
				if #pops > 0 then rec.popup = table.concat(pops, ",") end
				-- o "tipo de banco" do jogo está manchado? (ver PanelHide em Bolsas.lua)
				local bp = rawget(_G, "BankFrame") and BankFrame.BankPanel
				if bp and issecurevariable then
					local clean, who = issecurevariable(bp, "bankType")
					rec.bank = clean and "limpo" or ("manchado: " .. tostring(who))
					rec.bankShown = bp:IsShown() and true or false
				end
			end)
			local list = type(NS.db.blocked) == "table" and NS.db.blocked or {}
			table.insert(list, 1, rec)
			while #list > 15 do table.remove(list) end
			NS.db.blocked = list
		end
		if now - lastAt >= 8 then
			lastAt = now
			if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
				DEFAULT_CHAT_FRAME:AddMessage("|cffffcc00Engenhoca [diag]:|r " .. tostring(ev) .. " -> " .. tostring(fn or "?"))
			end
		end
	end)
end

-- Erro de Lua ligado à Engenhoca: guarda de onde veio. O registro do jogo às vezes sai sem
-- arquivo nem linha (aconteceu num campo de batalha, um erro por quadro), então anotamos
-- a pilha inteira e os quadros na tela que trabalham a cada quadro. Só na 1ª vez de cada
-- erro por sessão; as repetições só somam no contador. Fica em EngenhocaDB.errs.
do
	local seen, busy = {}, false
	local function Str(v, max)
		if v == nil or (issecretvalue and issecretvalue(v)) then return nil end
		return tostring(v):sub(1, max)
	end
	local function Tickers()
		local out, f = {}, EnumerateFrames and EnumerateFrames()
		while f and #out < 150 do
			pcall(function()
				if f:IsVisible() and f:GetScript("OnUpdate") then
					local src = f.GetSourceLocation and Str(f:GetSourceLocation(), 90)
					out[#out + 1] = (Str(f:GetDebugName(), 90) or "?") .. (src and (" @ " .. src) or "")
				end
			end)
			f = EnumerateFrames(f)
		end
		return out
	end
	local function Note(msg, stack)
		local m = Str(msg, 300)
		if not (m and NS.db) then return end
		local rec = seen[m]
		if rec then rec.n = rec.n + 1 return end
		local st = Str(stack, 1500)
		if not (m:find(ADDON, 1, true) or (st and st:find(ADDON, 1, true))) then return end
		rec = { n = 1, msg = m, stack = st, v = NS.VERSION, when = date and date("%Y-%m-%d %H:%M:%S") or "?" }
		seen[m] = rec
		local list = type(NS.db.errs) == "table" and NS.db.errs or {}
		table.insert(list, 1, rec)
		while #list > 10 do table.remove(list) end
		NS.db.errs = list
		pcall(function() rec.full = Str(debugstack(1, 40, 40), 4000) end)
		pcall(function()
			local _, kind = IsInInstance()
			rec.where = Str(kind, 20)
			rec.combat = InCombatLockdown() and true or false
			rec.secret = C_Secrets and C_Secrets.ShouldAurasBeSecret and Str(C_Secrets.ShouldAurasBeSecret(), 10) or nil
		end)
		pcall(function()
			local foci = GetMouseFoci and GetMouseFoci()
			local f = type(foci) == "table" and foci[1]
			if f then rec.mouse = Str(f:GetDebugName(), 120) end
		end)
		pcall(function() rec.tick = Tickers() end)
		-- trava: o aviso de entrada do campo de batalha, quando falha, repete a cada quadro.
		-- Para só ele; o jogo liga de novo no próximo campo.
		if rec.where == "pvp" and m:find("attempted to iterate", 1, true) then
			pcall(function()
				local bg = rawget(_G, "BattlegroundChatFilters")
				if bg and bg:GetScript("OnUpdate") then bg:SetScript("OnUpdate", nil) rec.stopped = true end
			end)
		end
	end
	local ef = rawget(_G, "ScriptErrorsFrame")
	if ef and ef.DisplayMessageInternal and hooksecurefunc then
		pcall(hooksecurefunc, ef, "DisplayMessageInternal", function(_, msg, _, stack)
			if busy then return end
			busy = true
			pcall(Note, msg, stack)
			busy = false
		end)
	end
	NS._NoteError = Note -- (para os testes)
end

------------------------------------------------------------------------
-- Exemplos das abas Personagem e Tela
------------------------------------------------------------------------
local function HasAtlas(name)
	return C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil
end

-- Contorno: o seu personagem em 3D girando devagar. Atrás dele a mesma
-- figura pintada numa cor só e um pouco maior (imita o contorno do jogo),
-- o anel no chão e a estrela em cima, conforme as opções.
local function OutlinePreview(card)
	local p = UI.Preview(card)
	local area = CreateFrame("Frame", nil, p)
	area:SetPoint("TOPLEFT", 4, -26)
	area:SetPoint("BOTTOMRIGHT", -4, 38)

	-- (o contorno de verdade só existe no mundo do jogo; aqui ele é imitado
	-- com um brilho dourado em volta do boneco)
	local model
	pcall(function()
		model = CreateFrame("PlayerModel", nil, area)
		model:SetAllPoints()
		model:SetFrameLevel(area:GetFrameLevel() + 2)
	end)
	local glows = {}
	for i, g in ipairs({ { 92, 150, 0.22 }, { 64, 128, 0.30 } }) do
		local t = area:CreateTexture(nil, "BACKGROUND", nil, i)
		t:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask")
		t:SetBlendMode("ADD")
		t:SetVertexColor(1, 0.80, 0.30, g[3])
		t:SetSize(g[1], g[2])
		t:SetPoint("CENTER", 0, -2)
		glows[i] = t
	end

	-- anel no chão: pontinhos numa elipse
	local ring = CreateFrame("Frame", nil, area)
	ring:SetFrameLevel((model and model:GetFrameLevel() or area:GetFrameLevel()) + 1)
	ring:SetSize(96, 26)
	ring:SetPoint("BOTTOM", 0, -6)
	for i = 0, 35 do
		local a = i / 36 * math.pi * 2
		local d = Tex(ring, "OVERLAY", { 1.00, 0.85, 0.30, 0.95 })
		d:SetSize(3, 3)
		d:SetPoint("CENTER", math.cos(a) * 44, math.sin(a) * 10)
	end

	-- estrela acima da cabeça (o jogo hoje mostra uma estrela, não seta)
	local arrowF = CreateFrame("Frame", nil, area)
	arrowF:SetFrameLevel(ring:GetFrameLevel())
	arrowF:SetSize(18, 18)
	arrowF:SetPoint("TOP", 0, 6)
	local arrow = arrowF:CreateTexture(nil, "OVERLAY")
	arrow:SetAllPoints()
	arrow:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcon_1")

	local mode = Label(p, "", "GameFontHighlightSmall", C.warn)
	mode:SetPoint("TOPRIGHT", -7, -5)
	mode:SetJustifyH("RIGHT")
	local off = UI.PreviewOff(p)

	local loaded = false
	local facing = 0
	p:SetScript("OnShow", function() loaded = false end)
	p:SetScript("OnUpdate", function(_, e)
		if not model then return end
		if not loaded then
			loaded = true
			pcall(model.SetUnit, model, "player")
		end
		facing = (facing + e * 0.6) % (math.pi * 2)
		pcall(model.SetFacing, model, facing)
	end)

	local test = UI.PreviewButton(p, L.PV_TEST_OUTLINE, TestOutline)
	test:SetFrameLevel(off:GetFrameLevel() + 1)

	Track({
		Update = function()
			for _, t in ipairs(glows) do t:SetShown(db.outline and true or false) end
			ring:SetShown(db.circle and true or false)
			arrowF:SetShown(db.icon and true or false)
			mode:SetText(db.mode == "combat" and L.COMBAT or "")
			off:SetShown(not db.enabled)
		end,
	})
end
NS.Previews = NS.Previews or {}
NS.Previews.outline = OutlinePreview -- (o guia mostra o mesmo exemplo)

-- Câmera: cena de lado. Céu, chão, o seu personagem em 3D de costas para a
-- câmera, a câmera desenhada com o "cone" de visão até ele e uma régua de
-- metros embaixo. A câmera vai até a distância máxima e volta, na
-- velocidade do zoom escolhida (metros por segundo).
local function CameraPreview(card)
	local p = UI.Preview(card)
	local W = NS.PREV_W
	local RULER, GROUND_TOP = 34, 56

	-- céu e chão
	local sky = p:CreateTexture(nil, "BORDER", nil, 1)
	sky:SetPoint("TOPLEFT", 1, -1)
	sky:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -1, GROUND_TOP)
	UI.Gradient(sky, "VERTICAL", { 0.16, 0.22, 0.30, 1 }, { 0.05, 0.07, 0.12, 1 })
	local ground = p:CreateTexture(nil, "BORDER", nil, 1)
	ground:SetPoint("TOPLEFT", p, "BOTTOMLEFT", 1, GROUND_TOP)
	ground:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", -1, RULER + 4)
	UI.Gradient(ground, "VERTICAL", { 0.16, 0.12, 0.07, 1 }, { 0.24, 0.30, 0.13, 1 })
	local grass = Tex(p, "BORDER", { 0.40, 0.52, 0.22, 1 }, 2)
	grass:SetHeight(2)
	grass:SetPoint("BOTTOMLEFT", 1, GROUND_TOP - 1)
	grass:SetPoint("BOTTOMRIGHT", -1, GROUND_TOP - 1)
	p.caption:SetTextColor(0.55, 0.62, 0.72)

	-- você (3D), de costas para a câmera
	local HERO_X = 30
	local model
	pcall(function()
		model = CreateFrame("PlayerModel", nil, p)
		model:SetSize(46, 66)
		model:SetPoint("BOTTOM", p, "BOTTOMLEFT", HERO_X, GROUND_TOP - 6)
	end)
	local heroTop = GROUND_TOP - 6 + 60

	-- régua de metros: 0 no personagem, até a distância máxima
	local MAXM = CAM_LIMIT * 15
	local x0, x1 = HERO_X, W - 18
	local function XOf(m) return x0 + (x1 - x0) * m / MAXM end
	local line = Tex(p, "ARTWORK", C.dim)
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT", x0, RULER)
	line:SetPoint("BOTTOMRIGHT", p, "BOTTOMLEFT", x1, RULER)
	for m = 0, MAXM, 10 do
		local t = Tex(p, "ARTWORK", C.dim)
		t:SetSize(1, 4)
		t:SetPoint("BOTTOM", p, "BOTTOMLEFT", XOf(m), RULER)
		local n = Label(p, tostring(m), "GameFontHighlightSmall", C.dim)
		n:SetPoint("TOP", p, "BOTTOMLEFT", XOf(m), RULER - 2)
	end
	local mark = Tex(p, "OVERLAY", C.gold)
	mark:SetSize(2, 8)

	-- a câmera: corpo, visor em cima e a lente redonda virada para você
	local cam = CreateFrame("Frame", nil, p)
	cam:SetSize(30, 22)
	cam:SetFrameLevel(p:GetFrameLevel() + 5)
	local body = cam:CreateTexture(nil, "ARTWORK")
	body:SetSize(20, 13)
	body:SetPoint("RIGHT", 0, -2)
	UI.Gradient(body, "VERTICAL", { 0.20, 0.20, 0.22, 1 }, { 0.55, 0.55, 0.58, 1 })
	local top = Tex(cam, "ARTWORK", { 0.45, 0.45, 0.48, 1 })
	top:SetSize(7, 4)
	top:SetPoint("BOTTOMRIGHT", body, "TOPRIGHT", -3, 0)
	local rec = Tex(cam, "OVERLAY", { 1, 0.25, 0.2, 1 })
	rec:SetSize(2, 2)
	rec:SetPoint("TOPRIGHT", body, "TOPRIGHT", -2, -2)
	local CIRC = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
	local lensRim = cam:CreateTexture(nil, "ARTWORK", nil, 1)
	lensRim:SetTexture(CIRC)
	lensRim:SetVertexColor(C.gold[1], C.gold[2], C.gold[3], 1)
	lensRim:SetSize(12, 12)
	lensRim:SetPoint("RIGHT", body, "LEFT", 3, 0)
	local lens = cam:CreateTexture(nil, "ARTWORK", nil, 2)
	lens:SetTexture(CIRC)
	lens:SetVertexColor(0.10, 0.16, 0.30, 1)
	lens:SetSize(8, 8)
	lens:SetPoint("CENTER", lensRim, "CENTER")
	local shine = cam:CreateTexture(nil, "ARTWORK", nil, 3)
	shine:SetTexture(CIRC)
	shine:SetVertexColor(0.8, 0.9, 1, 0.8)
	shine:SetSize(3, 3)
	shine:SetPoint("CENTER", lensRim, "CENTER", -1, 1)

	-- "cone" de visão: duas linhas de pontinhos da lente até a cabeça e os pés
	local cone = {}
	for i = 1, 2 do
		cone[i] = {}
		for j = 1, 14 do
			local d = Tex(p, "ARTWORK", { 1, 0.85, 0.35, 0.18 + 0.03 * j }, 1)
			d:SetSize(2, 2)
			cone[i][j] = d
		end
	end

	local dist = Label(p, "", "GameFontNormalSmall", C.gold)
	local info = Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 6)
	info:SetJustifyH("CENTER")

	local loaded = false
	p:SetScript("OnShow", function() loaded = false end)
	local d, goingOut, wait = 2, true, 0
	p:SetScript("OnUpdate", function(_, e)
		if model and not loaded then
			loaded = true
			pcall(model.SetUnit, model, "player")
			pcall(model.SetFacing, model, math.pi / 2)
		end
		local far = math.min(CamGet(CAM_ZOOM), CAM_LIMIT) * 15
		local speed = math.max(1, CamGet(CAM_SPEED))
		if wait > 0 then
			wait = wait - e
		else
			local target = goingOut and far or 2
			local step = speed * e
			if math.abs(target - d) <= step then
				d, goingOut, wait = target, not goingOut, 0.8
			else
				d = d + (target > d and step or -step)
			end
		end
		local cx = XOf(d) + 16
		local cy = heroTop + 4 + 34 * d / MAXM
		cam:ClearAllPoints()
		cam:SetPoint("CENTER", p, "BOTTOMLEFT", cx, cy)
		local lx, ly = cx - 12, cy - 1
		local aims = { { HERO_X, heroTop - 8 }, { HERO_X, GROUND_TOP } }
		for i, aim in ipairs(aims) do
			for j, dot in ipairs(cone[i]) do
				local t = j / (#cone[i] + 1)
				dot:ClearAllPoints()
				dot:SetPoint("CENTER", p, "BOTTOMLEFT", lx + (aim[1] + 10 - lx) * t, ly + (aim[2] - ly) * t)
			end
		end
		mark:ClearAllPoints()
		mark:SetPoint("BOTTOM", p, "BOTTOMLEFT", XOf(d), RULER - 2)
		dist:ClearAllPoints()
		dist:SetPoint("BOTTOM", cam, "TOP", 0, 2)
		dist:SetText(L.PV_CAM_D:format(math.floor(d + 0.5)))
		info:SetText(L.PV_CAM:format(math.floor(far + 0.5), math.floor(speed + 0.5)))
	end)
end

-- FPS e ping: o mesmo contador, ao vivo, e o que as cores querem dizer
local function PerfPreview(card)
	local p = UI.Preview(card)
	local box = CreateFrame("Frame", nil, p)
	box:SetSize(132, 22)
	box:SetPoint("TOP", 0, -22)
	Box(box, C.dim, { 0.06, 0.05, 0.04, 0.9 })
	local txt = box:CreateFontString(nil, "OVERLAY")
	txt:SetFont(PERF_FONT, 12, "OUTLINE")
	txt:SetPoint("CENTER")
	local legend = Label(p, "", "GameFontHighlightSmall", C.muted)
	legend:SetPoint("TOP", box, "BOTTOM", 0, -6)
	local function Hex(c)
		local f = math.floor
		return string.format("|cff%02x%02x%02x", f(c[1] * 255 + 0.5), f(c[2] * 255 + 0.5), f(c[3] * 255 + 0.5))
	end
	legend:SetText(Hex(GOOD) .. L.PV_GOOD .. "|r  " .. Hex(MID) .. L.PV_MID .. "|r  " .. Hex(BAD) .. L.PV_BAD .. "|r")
	local t = 1
	p:SetScript("OnUpdate", function(_, e)
		t = t + e
		if t < 0.5 then return end
		t = 0
		local parts = {}
		if db.fps then
			local v = Fps()
			parts[#parts + 1] = Hex(FpsColor(v)) .. v .. "|r fps"
		end
		if db.ping then
			local _, _, _, world = NetStats()
			parts[#parts + 1] = Hex(PingColor(world)) .. world .. "|r ms"
		end
		txt:SetText(#parts > 0 and table.concat(parts, "  |  ") or L.OFF)
	end)
	UI.PreviewButton(p, L.PV_FLASH, function() if perf then NS.Ping(perf) end end)
end
NS.Previews = NS.Previews or {}
NS.Previews.perf = PerfPreview -- (o guia mostra o mesmo exemplo)

-- Barra de lançamento: uma magia de mentira enchendo, com o pedaço vermelho
-- do atraso e o tempo; em cima, a barrinha do ataque automático
local function CastPreview(card)
	local p = UI.Preview(card)
	local W = NS.PREV_W - 30
	local bar = CreateFrame("StatusBar", nil, p)
	bar:SetSize(W, 12)
	bar:SetPoint("TOP", 0, -46)
	bar:SetStatusBarTexture(FLAT)
	bar:SetStatusBarColor(1, 0.7, 0)
	bar:SetMinMaxValues(0, 1)
	Tex(bar, "BACKGROUND", { 0, 0, 0, 0.6 }):SetAllPoints()
	UI.Border(bar, { 0, 0, 0, 1 }, 1, "BORDER")
	local lag = Tex(bar, "OVERLAY", { 1, 0.08, 0.08, 0.65 })
	lag:SetPoint("TOPRIGHT")
	lag:SetPoint("BOTTOMRIGHT")
	lag:SetWidth(W * 0.12)
	local time = bar:CreateFontString(nil, "OVERLAY")
	time:SetFont(PERF_FONT, 9, "OUTLINE")
	time:SetPoint("RIGHT", -3, 0)
	local spell = bar:CreateFontString(nil, "OVERLAY")
	spell:SetFont(PERF_FONT, 9, "OUTLINE")
	spell:SetPoint("LEFT", 3, 0)
	spell:SetText(L.PV_SPELL)
	-- só na barra da Engenhoca: ícone à esquerda, moldura e a linha da recarga global
	local iconF = CreateFrame("Frame", nil, p)
	iconF:SetPoint("RIGHT", bar, "LEFT", -3, 0)
	Tex(iconF, "BACKGROUND", { 0, 0, 0, 1 }):SetAllPoints()
	local ico = iconF:CreateTexture(nil, "ARTWORK")
	ico:SetPoint("TOPLEFT", 1, -1)
	ico:SetPoint("BOTTOMRIGHT", -1, 1)
	ico:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	ico:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
	-- a magia do exemplo: a primeira com tempo de lançamento nas suas barras
	local function PickSpell() return NS.ExampleSpell() end
	local picked = false
	p:HookScript("OnShow", function() picked = false end)
	local tioEdge = UI.Border(bar, { 0.55, 0.45, 0.20, 1 }, 1, "BORDER", 1)
	local gcdP = CreateFrame("StatusBar", nil, p)
	gcdP:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -3)
	gcdP:SetPoint("TOPRIGHT", bar, "BOTTOMRIGHT", 0, -3)
	gcdP:SetHeight(2)
	gcdP:SetStatusBarTexture(FLAT)
	gcdP:SetStatusBarColor(0.75, 0.85, 1.00)
	gcdP:SetMinMaxValues(0, 1)
	Tex(gcdP, "BACKGROUND", { 0, 0, 0, 0.6 }):SetAllPoints()

	local sw = CreateFrame("StatusBar", nil, p)
	sw:SetHeight(4)
	sw:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 6)
	sw:SetPoint("BOTTOMRIGHT", bar, "TOPRIGHT", 0, 6)
	sw:SetStatusBarTexture(FLAT)
	sw:SetStatusBarColor(SWING_COLOR[1], SWING_COLOR[2], SWING_COLOR[3])
	sw:SetMinMaxValues(0, 1)
	Tex(sw, "BACKGROUND", { 0, 0, 0, 0.55 }):SetAllPoints()
	local spark = Tex(sw, "OVERLAY", { 1, 1, 1, 0.95 })
	spark:SetSize(2, 8)
	spark:SetPoint("CENTER", sw:GetStatusBarTexture(), "RIGHT", 0, 0)
	local swt = sw:CreateFontString(nil, "OVERLAY")
	swt:SetFont(PERF_FONT, 8, "OUTLINE")
	swt:SetPoint("BOTTOMRIGHT", sw, "TOPRIGHT", 0, 2)

	local CAST, SWING = 2.2, 2.6
	local ct, st = 0, 0
	p:SetScript("OnUpdate", function(_, e)
		if not picked then
			picked = true
			local name, icon = PickSpell()
			spell:SetText(name or L.PV_SPELL)
			ico:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
		end
		ct = (ct + e) % (CAST + 0.5)
		st = (st + e) % SWING
		local k = math.min(1, ct / CAST)
		bar:SetValue(k)
		gcdP:SetValue(math.min(1, ct / 1.5))
		time:SetText(db.lag and (Sec(CAST * (1 - k)) .. " / " .. Sec(CAST)) or "")
		sw:SetValue(st / SWING)
		swt:SetText(Sec(SWING - st))
	end)
	local test = UI.PreviewButton(p, L.PV_SWING_TEST, NS.TestSwing)
	Track({
		Update = function()
			lag:SetShown(db.lag and true or false)
			sw:SetShown(db.swing and true or false)
			local tio = db.castbar == "tio"
			test:SetShown((db.swing or db.lag or tio) and true or false)
			-- a da Engenhoca: mais alta, com ícone, moldura e a recarga global
			local h = tio and 16 or 12
			bar:SetHeight(h)
			bar:SetWidth(tio and (W - h - 3) or W)
			bar:ClearAllPoints()
			bar:SetPoint("TOP", tio and ((h + 3) / 2) or 0, -46)
			iconF:SetSize(h, h)
			iconF:SetShown(tio)
			for _, t in ipairs(tioEdge) do t:SetShown(tio) end
			gcdP:SetShown(tio)
		end,
	})
end
NS.Previews = NS.Previews or {}
NS.Previews.swing = CastPreview -- (o guia mostra o mesmo exemplo)

-- Botão e contador: o botão em miniatura e o que cada clique faz
local function ButtonPreview(card)
	local p = UI.Preview(card)
	local b = CreateFrame("Frame", nil, p)
	b:SetSize(30, 30)
	b:SetPoint("TOPLEFT", 12, -24)
	Box(b, C.gold, { 0, 0, 0, 1 })
	local icon = b:CreateTexture(nil, "ARTWORK")
	icon:SetTexture(ICON)
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	icon:SetPoint("TOPLEFT", 2, -2)
	icon:SetPoint("BOTTOMRIGHT", -2, 2)
	local l1 = Label(p, L.TT_LEFT, "GameFontHighlightSmall", C.text)
	l1:SetPoint("TOPLEFT", b, "TOPRIGHT", 8, 0)
	l1:SetPoint("RIGHT", p, "RIGHT", -6, 0)
	local l2 = Label(p, L.TT_RIGHT, "GameFontHighlightSmall", C.muted)
	l2:SetPoint("TOPLEFT", l1, "BOTTOMLEFT", 0, -3)
	l2:SetPoint("RIGHT", p, "RIGHT", -6, 0)
	UI.PreviewButton(p, L.PV_FLASH, function()
		if float then NS.Ping(float) end
	end)
end

------------------------------------------------------------------------
-- Abas Contorno e Tela
------------------------------------------------------------------------
local function Bool(key, sub)
	local function t() return sub and db[sub] or db end
	return function() return t()[key] end,
		function(v) t()[key] = v and true or false; Changed() end
end

local function CardAt(body, title, y, h)
	local card = UI.Card(body, title)
	card:SetPoint("TOPLEFT", 0, y)
	card:SetPoint("RIGHT", body, "RIGHT", 0, 0)
	card:SetHeight(h)
	return card
end

local function Dec(v, fmt)
	local t = string.format(fmt or "%.1f", v)
	if L.DECIMAL == "," then t = t:gsub("%.", ",") end
	return t
end

NS.AddPage({
	key = "outline", order = 70.3, title = L.PERSON_TAB, sub = L.PERSON_SUB, group = "screen", short = L.PERSON_SHORT, icon = ICON, desc = L.PERSON_DESC,
	build = function(body)
		-- Contorno: chave no próprio cartão
		local card = CardAt(body, L.OUTLINE, 0, 194)
		UI.Switch(card, function() return db.enabled end, function(v)
			db.enabled = v
			Changed()
		end):SetPoint("TOPRIGHT", NS.PREV_R, -8) -- (à esquerda do exemplo)
		UI.Chips(card, 14, -36, 150, { { "always", L.ALWAYS }, { "combat", L.COMBAT } },
			function() return db.mode end, function(v) db.mode = v; Changed() end)
		local y = -72
		for _, st in ipairs({
			{ "outline", L.S_OUTLINE, L.S_OUTLINE_DESC },
			{ "circle", L.S_CIRCLE, L.S_CIRCLE_DESC },
			{ "icon", L.S_ICON, L.S_ICON_DESC },
		}) do
			local get, set = Bool(st[1])
			UI.Check(card, st[2], get, set, st[3]):SetPoint("TOPLEFT", 14, y)
			y = y - 36
		end
		OutlinePreview(card)

		-- Câmera
		local cam = CardAt(body, L.CAMERA, -204, 172)
		local zoom = UI.Slider(cam, L.CAM_ZOOM, 1.0, CamLimit(), 0.1,
			function() return CamGet(CAM_ZOOM) end,
			function(v) SetZoom(v); NS.Refresh() end,
			function(v) return L.CAM_ZOOM_FMT:format(Dec(v), math.floor(v * 15 + 0.5)) end)
		zoom:SetPoint("TOPLEFT", 14, -36)
		zoom:SetPoint("RIGHT", cam, "RIGHT", NS.PREV_R, 0)
		local speed = UI.Slider(cam, L.CAM_SPEED, 1, 50, 1,
			function() return CamGet(CAM_SPEED) end,
			function(v) SetZoomSpeed(v); NS.Refresh() end,
			function(v) return tostring(math.floor(v + 0.5)) end)
		speed:SetPoint("TOPLEFT", 14, -84)
		speed:SetPoint("RIGHT", cam, "RIGHT", NS.PREV_R, 0)
		local far = Button(cam, 150, 26, L.CAM_FAR)
		far:SetPoint("TOPLEFT", 14, -132)
		far:SetScript("OnClick", function() SetZoom(CamLimit()); NS.Refresh() end)
		local reset = Button(cam, 150, 26, L.CAM_RESET)
		reset:SetPoint("LEFT", far, "RIGHT", 10, 0)
		reset:SetScript("OnClick", ResetCamera)
		CameraPreview(cam)
	end,
})

-- Cartão "Ficha do personagem" (nível dos itens): a página Melhorias usa
function NS.SheetCard(body, y)
	-- Ficha do personagem: o nível de cada item equipado (mora na página Melhorias)
	local sheet = CardAt(body, L.SHEET, y, 78)
	UI.Check(sheet, L.SHEET_ILVL, function() return db.frames.itemLevels ~= false end, function(v)
		db.frames.itemLevels = v and true or false
		if NS.Frames and NS.Frames.UpdateItemLevels then NS.Frames.UpdateItemLevels() end
		NS.Refresh()
	end, L.SHEET_ILVL_DESC):SetPoint("TOPLEFT", 14, -36)
	-- exemplo: três itens com o número na cor da qualidade
	local p = UI.Preview(sheet)
	local items = {
		{ "Interface\\Icons\\INV_Helmet_03", "52", { 0.64, 0.21, 0.93 } },
		{ "Interface\\Icons\\INV_Chest_Chain_05", "48", { 0, 0.44, 0.87 } },
		{ "Interface\\Icons\\INV_Sword_04", "45", { 0.12, 1, 0 } },
	}
	local nums = {}
	for i, it in ipairs(items) do
		local b = CreateFrame("Frame", nil, p)
		b:SetSize(30, 30)
		b:SetPoint("LEFT", p, "LEFT", 26 + (i - 1) * 50, -4)
		Box(b, C.line, { 0, 0, 0, 1 })
		local t = b:CreateTexture(nil, "ARTWORK")
		t:SetPoint("TOPLEFT", 1, -1)
		t:SetPoint("BOTTOMRIGHT", -1, 1)
		t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		t:SetTexture(it[1])
		local n = b:CreateFontString(nil, "OVERLAY")
		n:SetFont(STANDARD_TEXT_FONT or PERF_FONT, 11, "OUTLINE")
		n:SetPoint("BOTTOMRIGHT", -1, 2)
		n:SetText(it[2])
		n:SetTextColor(it[3][1], it[3][2], it[3][3])
		nums[#nums + 1] = n
	end
	UI.track[#UI.track + 1] = {
		Update = function()
			for _, n in ipairs(nums) do n:SetShown(db.frames.itemLevels ~= false) end
		end,
	}
end

------------------------------------------------------------------------
-- Botão de sair do voo: com barra de posturas (auras do paladino, formas
-- do druida, posturas do guerreiro...) ele fica na MESMA linha, à direita
-- do último ícone, em vez de ficar embaixo/em cima dela. O jogo recoloca o
-- botão quando quer; a gente coloca de novo logo depois.
------------------------------------------------------------------------
local function LastStance()
	local last
	for i = 1, 10 do
		-- (StanceButton = nome novo; ShapeshiftButton = nome antigo)
		local b = rawget(_G, "StanceButton" .. i) or rawget(_G, "ShapeshiftButton" .. i)
		if b and b.IsVisible and b:IsVisible() then last = b end
	end
	return last
end
NS.HasStanceBar = function()
	if GetNumShapeshiftForms then
		local ok, n = pcall(GetNumShapeshiftForms)
		if ok and type(n) == "number" and not (issecretvalue and issecretvalue(n)) then return n > 0 end
	end
	return LastStance() ~= nil
end

local leaveBusy, leaveHooked
function NS.PlaceLeave()
	local btn = rawget(_G, "MainMenuBarVehicleLeaveButton")
	if not btn or leaveBusy or not db then return end
	if InCombatLockdown and InCombatLockdown() and btn.IsProtected and btn:IsProtected() then return end
	if not leaveHooked and hooksecurefunc then
		leaveHooked = true
		-- o jogo mexeu: guarda onde ele pôs e coloca de novo ao lado das posturas
		hooksecurefunc(btn, "SetPoint", function(self)
			if leaveBusy then return end
			local pt = { self:GetPoint(1) }
			if pt[1] then self.tioGame = pt end
			if C_Timer and C_Timer.After then C_Timer.After(0, NS.PlaceLeave) end
		end)
		if btn.HookScript then btn:HookScript("OnShow", function() NS.PlaceLeave() end) end
	end
	local last = db.leaveBeside and LastStance()
	local lp = db.leavePos
	-- com um Modelo de interface ligado: o lugar dele (à esquerda dos totens / posturas;
	-- sem essa linha, à esquerda de onde aparece a barra de lançamento)
	local dock = NS.Orbs and NS.Orbs.leaveDock
	leaveBusy = true
	if type(lp) == "table" and tonumber(lp.x) and tonumber(lp.y) then
		-- lugar escolhido no "Mover peças na tela" (vale mais que "ao lado das posturas")
		if not btn.tioGame then
			local pt = { btn:GetPoint(1) }
			if pt[1] then btn.tioGame = pt end
		end
		local k = (btn:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
		btn:ClearAllPoints()
		btn:SetPoint("CENTER", UIParent, "CENTER", lp.x / k, lp.y / k)
		btn.tioMoved = true
	elseif dock then
		if not btn.tioGame then
			local pt = { btn:GetPoint(1) }
			if pt[1] then btn.tioGame = pt end
		end
		local left = dock.stance and NS.Orbs.StanceLeftmost and NS.Orbs.StanceLeftmost()
		btn:ClearAllPoints()
		if left then
			btn:SetPoint("RIGHT", left, "LEFT", -8, 0)
		else
			-- (à esquerda de onde a barra de lançamento aparece, na mesma linha)
			local k = (btn:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
			btn:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOM", (dock.x - 118) / k, dock.y / k)
		end
		btn.tioMoved = true
	elseif last then
		if not btn.tioGame then
			local pt = { btn:GetPoint(1) }
			if pt[1] then btn.tioGame = pt end
		end
		btn:ClearAllPoints()
		btn:SetPoint("LEFT", last, "RIGHT", 8, 0)
		btn.tioMoved = true
	elseif btn.tioMoved and btn.tioGame then
		-- desligou (ou sem barra): volta para onde o jogo tinha posto
		btn:ClearAllPoints()
		btn:SetPoint(unpack(btn.tioGame))
		btn.tioMoved = nil
	end
	leaveBusy = false
end
do
	local ev = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_SHAPESHIFT_FORMS", "PLAYER_REGEN_ENABLED" }) do
		pcall(ev.RegisterEvent, ev, e)
	end
	ev:SetScript("OnEvent", function()
		if C_Timer and C_Timer.After then C_Timer.After(0.2, NS.PlaceLeave) else NS.PlaceLeave() end
	end)
end

-- /engenhoca voo: o que o jogo responde sobre o botão de sair do voo e a barra de posturas
local function LeaveReport()
	NS.Print("Botão de sair do voo e barra de posturas:")
	print("   opção ligada: " .. tostring(db and db.leaveBeside))
	local function Desc(f)
		if not f then return "não existe" end
		local name = f.GetName and f:GetName() or "?"
		local shown = f.IsVisible and f:IsVisible()
		local p, rel, rp, x, y = f:GetPoint(1)
		local relName = rel and rel.GetName and rel:GetName() or tostring(rel)
		local prot = f.IsProtected and f:IsProtected()
		return string.format("%s  visível=%s  ponto=%s %s %s %s %s  protegido=%s", tostring(name), tostring(shown),
			tostring(p), tostring(relName), tostring(rp), tostring(x and math.floor(x + 0.5)), tostring(y and math.floor(y + 0.5)), tostring(prot))
	end
	print("   botão de sair: " .. Desc(rawget(_G, "MainMenuBarVehicleLeaveButton")))
	local last = LastStance()
	print("   último ícone de postura achado: " .. (last and last:GetName() or "nenhum"))
	-- outros quadros com nome parecido que estão na tela
	local seen = 0
	if EnumerateFrames then
		local f = EnumerateFrames()
		while f and seen < 12 do
			local n = f.GetName and f:GetName()
			if type(n) == "string" and (n:find("Leave") or n:find("Vehicle") or n:find("Stance") or n:find("Shapeshift"))
				and f.IsVisible and f:IsVisible() then
				print("   na tela: " .. Desc(f))
				seen = seen + 1
			end
			f = EnumerateFrames(f)
		end
	end
end
NS.Slash = NS.Slash or {}
NS.Slash.voo = LeaveReport

-- /engenhoca mouse: tudo o que pega clique debaixo do mouse (de cima para baixo);
-- serve para achar quadro invisível que tampa botão
NS.Slash.mouse = function()
	local STRATA = { WORLD = 0, BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5,
		FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
	local function Num(v)
		local ok, r = pcall(function() return math.floor(v + 0.5) end)
		return ok and r or "?"
	end
	local function Name(f)
		local ok, n = pcall(function() return f.GetDebugName and f:GetDebugName() end)
		if ok and type(n) == "string" and n ~= "" then return n end
		n = f.GetName and f:GetName()
		if type(n) == "string" then return n end
		local p = f.GetParent and f:GetParent()
		local pn = p and p.GetName and p:GetName()
		return "(sem nome, pai " .. tostring(pn or "?") .. ")"
	end
	local function Catches(f)
		local ok, r = pcall(function()
			if not (f.IsVisible and f:IsVisible() and f.IsMouseOver and f:IsMouseOver()) then return false end
			if f.IsMouseClickEnabled then return f:IsMouseClickEnabled() == true end
			return f.IsMouseEnabled and f:IsMouseEnabled() == true
		end)
		return ok and r == true
	end
	local list = {}
	local f = EnumerateFrames and EnumerateFrames()
	while f do
		if Catches(f) then list[#list + 1] = f end
		f = EnumerateFrames(f)
	end
	table.sort(list, function(a, b)
		local sa = STRATA[a:GetFrameStrata()] or 0
		local sb = STRATA[b:GetFrameStrata()] or 0
		if sa ~= sb then return sa > sb end
		return (a:GetFrameLevel() or 0) > (b:GetFrameLevel() or 0)
	end)
	NS.Print("O que pega o clique debaixo do mouse (o de cima ganha):")
	if #list == 0 then print("   nada") end
	local function Line(q)
		local okA, a = pcall(q.GetEffectiveAlpha, q)
		local okS, sc = pcall(q.GetEffectiveScale, q)
		return string.format("%s  %s/%s  %sx%s  opacidade=%s  escala=%s", Name(q), tostring(q:GetFrameStrata()),
			tostring(q:GetFrameLevel()), Num(q:GetWidth()), Num(q:GetHeight()),
			okA and tostring(Num((a or 0) * 100)) .. "%" or "?", okS and string.format("%.2f", sc or 0) or "?")
	end
	local rec = { when = date and date("%Y-%m-%d %H:%M:%S") or "?", clicks = {}, shown = {} }
	for i = 1, math.min(#list, 10) do
		local ln = Line(list[i])
		rec.clicks[#rec.clicks + 1] = ln
		print(string.format("   %d. %s", i, ln))
	end
	-- (também o que só aparece ali, sem pegar clique: desenho por cima de botão)
	local seen = {}
	for _, q in ipairs(list) do seen[q] = true end
	local vis = {}
	f = EnumerateFrames and EnumerateFrames()
	while f do
		if not seen[f] then
			local ok, r = pcall(function()
				return f:IsVisible() and f:IsMouseOver() and (f:GetEffectiveAlpha() or 0) > 0.05
					and (f:GetWidth() or 0) < 400 and (f:GetHeight() or 0) < 400
			end)
			if ok and r then vis[#vis + 1] = f end
		end
		f = EnumerateFrames(f)
	end
	table.sort(vis, function(a, b)
		local sa = STRATA[a:GetFrameStrata()] or 0
		local sb = STRATA[b:GetFrameStrata()] or 0
		if sa ~= sb then return sa > sb end
		return (a:GetFrameLevel() or 0) > (b:GetFrameLevel() or 0)
	end)
	for i = 1, math.min(#vis, 15) do rec.shown[#rec.shown + 1] = Line(vis[i]) end
	if db then
		local log = type(db.mouseLog) == "table" and db.mouseLog or {}
		table.insert(log, 1, rec)
		while #log > 5 do table.remove(log) end
		db.mouseLog = log
	end
	print("   (anotado; pode avisar que eu leio)")
end

-- desenho pequeno ao lado da opção: 3 posturas e o botão de sair do voo
-- (na mesma linha quando ligado; embaixo quando desligado)
local function LeavePreview(card, y)
	local f = CreateFrame("Frame", nil, card)
	f:SetSize(90, 40)
	f:SetPoint("TOPRIGHT", card, "TOPRIGHT", NS.PREV_R, y)
	local icons = { "Interface\\Icons\\INV_Misc_QuestionMark", "Interface\\Icons\\INV_Misc_QuestionMark",
		"Interface\\Icons\\INV_Misc_QuestionMark" }
	if GetShapeshiftFormInfo then
		for i = 1, 3 do
			local ok, tex = pcall(GetShapeshiftFormInfo, i)
			if ok and tex and not (issecretvalue and issecretvalue(tex)) then icons[i] = tex end
		end
	end
	local prev
	for i = 1, 3 do
		local t = f:CreateTexture(nil, "ARTWORK")
		t:SetSize(14, 14)
		t:SetTexture(icons[i])
		if prev then t:SetPoint("LEFT", prev, "RIGHT", 3, 0) else t:SetPoint("TOPLEFT", 0, 0) end
		prev = t
	end
	local exit = f:CreateTexture(nil, "ARTWORK")
	exit:SetSize(16, 16)
	exit:SetTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up")
	f.Update = function()
		exit:ClearAllPoints()
		if db.leaveBeside then
			exit:SetPoint("LEFT", prev, "RIGHT", 6, 0)
		else
			exit:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -16)
		end
	end
	return f
end

-- "Barras e FPS" virou grupo: Geral + Barras da classe
NS.AddGroup({ key = "screen", order = 70, title = L.GROUP_SCREEN, sub = L.GROUP_SCREEN_SUB, icon = "Interface\\Icons\\INV_Misc_PocketWatch_01" })
NS.AddPage({
	key = "screen", order = 70.2, title = L.SCREEN_TAB, sub = L.SCREEN_SUB, group = "screen", short = L.SCREEN_SHORT,
	icon = "Interface\\Icons\\INV_Misc_PocketWatch_01", desc = L.SCREEN_DESC,
	build = function(body)
		-- tamanho (controle deslizante) logo abaixo das opções do cartão
		local function SizeSlider(card, key, y, apply)
			local s = UI.Slider(card, L.SIZE, 60, 250, 10,
				function() return math.floor((tonumber(db[key]) or 1) * 100 + 0.5) end,
				function(v)
					db[key] = v / 100
					apply()
				end,
				function(v) return v .. "%" end)
			s:SetPoint("TOPLEFT", 14, y)
			s:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
			return s
		end

		local perfCard = CardAt(body, L.PERF, 0, 140)
		local get, set = Bool("fps")
		UI.Check(perfCard, L.SHOW_FPS, get, set, L.SHOW_FPS_DESC):SetPoint("TOPLEFT", 14, -34)
		get, set = Bool("ping")
		UI.Check(perfCard, L.SHOW_PING, get, set, L.SHOW_PING_DESC):SetPoint("TOPLEFT", 14, -66)
		SizeSlider(perfCard, "perfScale", -98, function()
			-- muda o tamanho sem tirar o contador do lugar (o canto de cima à
			-- esquerda fica onde está)
			if perf and perf:GetLeft() then
				local old = perf:GetScale() or 1
				local l, t = perf:GetLeft() * old, perf:GetTop() * old
				local new = math.max(0.6, math.min(2.5, tonumber(db.perfScale) or 1))
				db.perf = { point = "TOPLEFT", rel = "BOTTOMLEFT", x = math.floor(l / new + 0.5), y = math.floor(t / new + 0.5) }
			end
			ApplyPerf()
		end)
		PerfPreview(perfCard)

		local cast = CardAt(body, L.SEC_CAST, -150, 172)
		-- qual barra de lançamento: a do jogo ou a da Engenhoca
		UI.Label(cast, L.CAST_KIND, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -42)
		UI.Chips(cast, 92, -34, 118, { { "game", L.CAST_GAME }, { "tio", L.CAST_TIO } },
			function() return db.castbar or "game" end,
			function(v)
				db.castbar = v
				NS.ApplyCastbar()
				NS.Refresh()
			end)
		get, set = Bool("lag")
		UI.Check(cast, L.SHOW_LAG, get, set, L.SHOW_LAG_DESC):SetPoint("TOPLEFT", 14, -66)
		get, set = Bool("swing")
		UI.Check(cast, L.SHOW_SWING, get, set, L.SHOW_SWING_DESC):SetPoint("TOPLEFT", 14, -98)
		SizeSlider(cast, "barScale", -130, function()
			NS.ApplyBarScale()
			NS.Refresh()
		end)
		-- moldura para arrastar a barra da Engenhoca (aba aberta + posição destravada)
		Track({ Update = function() if NS.CastPlaceholder then NS.CastPlaceholder(true) end end })
		CastPreview(cast)

		local pos = CardAt(body, L.BUTTON, -332, 112)
		-- onde fica o ícone da Engenhoca (também está no botão de addons do minimapa)
		UI.Label(pos, L.ICON_AT, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -42)
		UI.Chips(pos, 70, -34, 118, { { "map", L.ICON_MAP }, { "float", L.ICON_FLOAT }, { "both", L.ICON_BOTH } },
			function() return db.iconAt or "map" end,
			function(v)
				db.iconAt = v
				NS.ApplyIcons()
				NS.Refresh()
			end)
		-- (mover as peças: botão "Mover peças na tela" do menu da esquerda, um só lugar)
		-- sair do voo ao lado das posturas (só aparece se a classe tem a barra)
		get, set = Bool("leaveBeside")
		local lb = UI.Check(pos, L.LEAVE_BESIDE, get, set)
		lb:SetPoint("TOPLEFT", 14, -78)
		lb:SetWidth(300)
		lb:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L.LEAVE_BESIDE, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.LEAVE_BESIDE_DESC, 0.8, 0.8, 0.8, true)
			GameTooltip:Show()
		end)
		lb:HookScript("OnLeave", function() GameTooltip:Hide() end)
		local lbArt = LeavePreview(pos, -72)
		Track({ Update = function()
			local has = NS.HasStanceBar()
			lb:SetShown(has)
			lbArt:SetShown(has)
			lbArt.Update()
		end })
		ButtonPreview(pos)
	end,
});

(function()
------------------------------------------------------------------------
-- Modo de edição: mover as peças da Engenhoca na tela
-- Um botão (rodapé do menu lateral, /engenhoca mover) e cada peça ganha uma
-- moldura dourada com o nome. Arrastar = a peça anda junto, na hora;
-- clique direito = aquela peça volta ao padrão. Barrinha no topo: Linhas
-- (grade para alinhar; ligadas, a peça encaixa na grade ao soltar), Voltar
-- tudo ao padrão e Pronto (Esc também). Fora deste modo as peças não
-- arrastam (nada sai do lugar sem querer). Em combate não entra: quadros
-- seguros (grupo, barra de destaque) não podem se mover em luta.
-- Cada módulo registra as suas peças com NS.Movers.Register.
------------------------------------------------------------------------
local Movers = { list = {}, boxes = {} }
NS.Movers = Movers
local GRID = 32
Movers.GRID = GRID
local editing, reopenWin = false, false
local editBar, grid

-- peça: { key, name, order, active() -> mostra moldura?, frame() -> quadro
--   (opcional), size() -> w, h (opcional), get() -> x, y do centro em
--   relação ao centro da tela (opcional), set(x, y), reset(),
--   sizes() -> { { name, get() -> %, set(%) }, ... } (opcional: tamanho de cada parte) }
function Movers.Register(p)
	NS.LocTrack(p, { "name" })
	for i, q in ipairs(Movers.list) do
		if q.key == p.key then
			Movers.list[i] = p
			return
		end
	end
	Movers.list[#Movers.list + 1] = p
	table.sort(Movers.list, function(a, b) return (a.order or 99) < (b.order or 99) end)
end

function Movers.IsEditing() return editing end

-- Peças que o Modelo de interface (HUD) encaixa sozinho: Dock lê o encaixe atual; Release tira a peça
-- do encaixe só neste modelo (você a arrastou); Unrelease devolve ao lugar do modelo (true se devolveu)
function Movers.Dock(getter)
	local O = NS.Orbs
	if O and O[getter] then return O[getter]() end
	return nil
end
function Movers.Release(piece, getter)
	local O = NS.Orbs
	if O and O.SetDockFree and getter and Movers.Dock(getter) then
		O.SetDockFree(piece, true)
		return true
	end
	return false
end
function Movers.Unrelease(piece)
	local O = NS.Orbs
	if O and O.IsDockFree and O.IsDockFree(piece) then
		O.SetDockFree(piece, false)
		return true
	end
	return false
end

-- centro de um quadro em relação ao centro da tela (medidas da tela)
local function Center(f)
	if not (f and f.GetCenter) then return nil end
	local cx, cy = f:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if not (Num(cx) and Num(cy) and ux) then return nil end
	local k = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
	return cx * k - ux, cy * k - uy
end
Movers.Center = Center

local function PieceFrame(p)
	if not p.frame then return nil end
	local ok, f = pcall(p.frame)
	return ok and f or nil
end

local function PieceSize(p)
	if p.size then
		local ok, w, h = pcall(p.size)
		if ok and Num(w) and Num(h) and w > 4 and h > 4 then return w, h end
	end
	local f = PieceFrame(p)
	if f and f.GetWidth then
		local k = (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
		local w, h = f:GetWidth(), f:GetHeight()
		if Num(w) and Num(h) and w > 4 and h > 4 then return w * k, h * k end
	end
	return 140, 24
end

local function PiecePos(p)
	if p.get then
		local ok, x, y = pcall(p.get)
		if ok and Num(x) and Num(y) then return x, y end
	end
	local x, y = Center(PieceFrame(p))
	if x then return x, y end
	return 0, 0
end

local function Round(v) return math.floor(v + 0.5) end
local function Snap(v) return Round(v / GRID) * GRID end
Movers.Snap = Snap

local function PlaceBox(box)
	local p = box.piece
	local w, h = PieceSize(p)
	local x, y = PiecePos(p)
	box:SetSize(math.max(28, w), math.max(16, h))
	box:ClearAllPoints()
	box:SetPoint("CENTER", UIParent, "CENTER", x, y)
	if box.coords then
		box.coords:SetText(string.format("%d, %d", Round(x), Round(y)))
		box.coords:SetShown(Movers.selected == box and h >= 28)
	end
end

function Movers.PaintBox(box, active)
	if not box then return end
	local fill = active and { 0.14, 0.24, 0.38, 0.42 } or { 0.08, 0.10, 0.14, 0.30 }
	local edge = active and { 0.45, 0.85, 1.00, 1.00 } or { C.gold[1], C.gold[2], C.gold[3], 0.85 }
	if box.bg then box.bg:SetVertexColor(fill[1], fill[2], fill[3], fill[4]) end
	for _, t in ipairs(box.edges or {}) do t:SetVertexColor(edge[1], edge[2], edge[3], edge[4]) end
	if box.label then
		if active then box.label:SetTextColor(1, 1, 1) else box.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3]) end
	end
	if box.coords then box.coords:SetShown(active and (box:GetHeight() or 0) >= 28) end
end

-- tamanho da peça escolhida (quando ela tem): um painelzinho colado embaixo da
-- moldura, uma linha por parte ("Vida 100% [-] [+]"); a rodinha do mouse mexe na 1ª
local sizePanel
local SIZE_MIN, SIZE_MAX = 60, 180
local function PieceSizes(p)
	if not (p and p.sizes) then return nil end
	local ok, list = pcall(p.sizes)
	if ok and type(list) == "table" and #list > 0 then return list end
	return nil
end
local function StepSize(box, idx, delta)
	local list = PieceSizes(box and box.piece)
	local e = list and list[idx]
	if not e or (InCombatLockdown and InCombatLockdown()) then return end
	local ok, cur = pcall(e.get)
	cur = (ok and tonumber(cur)) or 100
	local v = math.max(SIZE_MIN, math.min(SIZE_MAX, Round((cur + delta) / 5) * 5))
	if v == cur then return end
	if Movers.moved then Movers.moved[box.piece.key] = true end
	pcall(e.set, v)
	PlaceBox(box)
	Movers.ShowSizes(box)
end
function Movers.ShowSizes(box)
	local list = box and PieceSizes(box.piece)
	if not list then
		if sizePanel then sizePanel:Hide() end
		return
	end
	if not sizePanel then
		sizePanel = CreateFrame("Frame", nil, UIParent)
		sizePanel:SetFrameStrata("FULLSCREEN_DIALOG")
		sizePanel:SetFrameLevel(70)
		sizePanel:EnableMouse(true)
		UI.Box(sizePanel, { 0.45, 0.85, 1.00, 0.9 }, { 0.05, 0.06, 0.08, 0.94 })
		sizePanel.rows = {}
	end
	local P = sizePanel
	for i = 1, math.max(#list, #P.rows) do
		local r = P.rows[i]
		if not r and list[i] then
			r = CreateFrame("Frame", nil, P)
			r:SetSize(176, 22)
			r:SetPoint("TOPLEFT", 8, -6 - (i - 1) * 24)
			r.name = Label(r, "", "GameFontHighlightSmall", C.text)
			r.name:SetPoint("LEFT", 0, 0)
			r.name:SetWidth(70)
			r.name:SetJustifyH("LEFT")
			r.val = Label(r, "", "GameFontHighlightSmall", C.gold)
			r.val:SetPoint("LEFT", 72, 0)
			r.val:SetWidth(40)
			r.minus = Button(r, 26, 20, "-", "flat")
			r.minus:SetPoint("LEFT", 114, 0)
			r.plus = Button(r, 26, 20, "+", "flat")
			r.plus:SetPoint("LEFT", r.minus, "RIGHT", 4, 0)
			r.minus:SetScript("OnClick", function() StepSize(P.box, r.idx, -10) end)
			r.plus:SetScript("OnClick", function() StepSize(P.box, r.idx, 10) end)
			P.rows[i] = r
		end
		if r then
			local e = list[i]
			r:SetShown(e ~= nil)
			if e then
				r.idx = i
				local ok, cur = pcall(e.get)
				r.name:SetText(e.name or "")
				r.val:SetText(((ok and tonumber(cur)) or 100) .. "%")
			end
		end
	end
	P.box = box
	P:SetSize(192, 12 + #list * 24)
	P:ClearAllPoints()
	-- embaixo da moldura; colada no pé da tela, vai para cima
	local bottom = box:GetBottom() or 0
	if bottom > P:GetHeight() + 12 then
		P:SetPoint("TOP", box, "BOTTOM", 0, -6)
	else
		P:SetPoint("BOTTOM", box, "TOP", 0, 6)
	end
	P:Show()
end

function Movers.SelectBox(box)
	if sizePanel and not (box and PieceSizes(box.piece)) then sizePanel:Hide() end
	if box and PieceSizes(box.piece) then Movers.ShowSizes(box) end
	local prev = Movers.selected
	if prev and prev ~= box then
		Movers.PaintBox(prev, false)
		prev:SetFrameLevel(10)
	end
	Movers.selected = box
	if box then
		box:SetFrameLevel(30)
		Movers.PaintBox(box, true)
		if editBar and editBar.selInfo then
			local x, y = PiecePos(box.piece)
			editBar.selInfo:SetText(string.format("%s (%d, %d) · %s", box.piece.name or "", Round(x), Round(y), L.MV_NUDGE_HINT))
		end
	elseif editBar and editBar.selInfo then
		editBar.selInfo:SetText(L.EDIT_HINT)
	end
end

local function Move(p, x, y)
	if InCombatLockdown and InCombatLockdown() then return end
	if Movers.moved then Movers.moved[p.key] = true end
	pcall(p.set, Round(x), Round(y))
end

-- Peças que não ficam uma em cima da outra (avoid = true: a fila da Rotação, a
-- barra de destaque). Quando uma anda ou cresce por cima da outra, a outra abre
-- espaço (sobe ou desce, para o lado mais perto) e volta ao lugar dela quando a
-- primeira sai de cima. Quem você mexeu fica sempre onde você pôs.
local AVOID_GAP = 6
local pushed, avoiding = {}, false -- [key] = { x, y (onde foi parar), hx, hy (o lugar dela) }
local function PieceActive(p)
	if not p.active then return true end
	local ok, v = pcall(p.active)
	return ok and v and true or false
end
local function FindPiece(key)
	for _, p in ipairs(Movers.list) do
		if p.key == key then return p end
	end
	return nil
end
function Movers.Avoid(key)
	if avoiding or (InCombatLockdown and InCombatLockdown()) then return end
	local me = FindPiece(key)
	if not (me and me.avoid and PieceActive(me)) then return end
	avoiding = true
	pushed[key] = nil
	local ax, ay = PiecePos(me)
	local aw, ah = PieceSize(me)
	local half = (UIParent:GetHeight() or 768) / 2
	for _, b in ipairs(Movers.list) do
		if b ~= me and b.avoid and PieceActive(b) then
			local bx, by = PiecePos(b)
			local bw, bh = PieceSize(b)
			local rec = pushed[b.key]
			local hx, hy = bx, by
			if rec and Round(bx) == rec.x and Round(by) == rec.y then hx, hy = rec.hx, rec.hy end
			local ty = hy
			local dy = (ah + bh) / 2 + AVOID_GAP
			if math.abs(ax - hx) < (aw + bw) / 2 + AVOID_GAP and math.abs(ay - hy) < dy then
				local up = hy >= ay
				ty = up and (ay + dy) or (ay - dy)
				if math.abs(ty) + bh / 2 > half then ty = up and (ay - dy) or (ay + dy) end
			end
			if Round(hx) ~= Round(bx) or Round(ty) ~= Round(by) then
				Move(b, hx, ty)
				local box = Movers.boxes[b.key]
				if box and box:IsShown() then PlaceBox(box) end
			end
			if Round(ty) == Round(hy) then
				pushed[b.key] = nil
			else
				pushed[b.key] = { x = Round(hx), y = Round(ty), hx = hx, hy = hy }
			end
		end
	end
	avoiding = false
end

-- põe uma peça num lugar (pelos controles das opções) e abre espaço nas outras
function Movers.SetPos(key, x, y)
	local p = FindPiece(key)
	if not p then return end
	Move(p, x, y)
	Movers.Avoid(key)
	local box = Movers.boxes[key]
	if box and box:IsShown() then PlaceBox(box) end
end

-- Horizontal e Vertical de uma peça, lado a lado, num cartão das opções:
-- a da esquerda vai de x até o meio (mid = deslocamento do meio a partir do CENTER do cartão)
function Movers.PosSliders(card, key, y, mid, right)
	local function Get(i)
		local p = FindPiece(key)
		if not p then return 0 end
		local px, py = PiecePos(p)
		return Round(i == 1 and px or py)
	end
	local function Set(i, v)
		local p = FindPiece(key)
		if not p then return end
		local px, py = PiecePos(p)
		if i == 1 then px = v else py = v end
		Movers.SetPos(key, px, py)
	end
	local function Fmt(v) return v .. " px" end
	local sx = UI.Slider(card, L.MV_X, -700, 700, 1, function() return Get(1) end, function(v) Set(1, v) end, Fmt)
	sx:SetPoint("TOPLEFT", 14, y)
	sx:SetPoint("RIGHT", card, "CENTER", mid - 12, 0)
	local sy = UI.Slider(card, L.MV_Y, -400, 400, 1, function() return Get(2) end, function(v) Set(2, v) end, Fmt)
	sy:SetPoint("TOPLEFT", card, "TOP", mid + 12, y)
	sy:SetPoint("RIGHT", card, "RIGHT", right, 0)
	return sx, sy
end

local function MoverBox(p)
	local box = Movers.boxes[p.key]
	if box then
		box.piece = p
		return box
	end
	box = CreateFrame("Button", nil, UIParent)
	box:SetFrameStrata("FULLSCREEN_DIALOG")
	box:SetFrameLevel(10)
	box:SetMovable(true)
	box:SetClampedToScreen(true)
	box:EnableMouse(true)
	box:RegisterForDrag("LeftButton")
	box:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	box.bg = Tex(box, "BACKGROUND", { 0.08, 0.10, 0.14, 0.30 })
	box.bg:SetAllPoints()
	box.edges = UI.Border(box, { C.gold[1], C.gold[2], C.gold[3], 0.85 }, 0, "OVERLAY")
	box.label = box:CreateFontString(nil, "OVERLAY")
	box.label:SetFont(PERF_FONT, 11, "OUTLINE")
	box.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
	box.label:SetPoint("CENTER", 0, 2)
	box.coords = box:CreateFontString(nil, "OVERLAY")
	box.coords:SetFont(PERF_FONT, 9, "OUTLINE")
	box.coords:SetTextColor(0.85, 0.92, 1)
	box.coords:SetPoint("BOTTOM", 0, 2)
	box.coords:Hide()
	box.piece = p
	box:SetScript("OnDragStart", function(self)
		if InCombatLockdown and InCombatLockdown() then return end
		Movers.SelectBox(self)
		self:StartMoving()
		-- a peça anda junto com a moldura
		self:SetScript("OnUpdate", function(s)
			local x, y = Center(s)
			if x then
				Move(s.piece, x, y)
				Movers.Avoid(s.piece.key)
				if s.coords then s.coords:SetText(string.format("%d, %d", Round(x), Round(y))) end
				if editBar and editBar.selInfo then
					editBar.selInfo:SetText(string.format("%s (%d, %d) · %s", s.piece.name or "", Round(x), Round(y), L.MV_NUDGE_HINT))
				end
			end
		end)
	end)
	box:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SetScript("OnUpdate", nil)
		local x, y = Center(self)
		if x then
			if db.editGrid then x, y = Snap(x), Snap(y) end
			Move(self.piece, x, y)
			Movers.Avoid(self.piece.key)
		end
		PlaceBox(self)
		Movers.SelectBox(self)
	end)
	box:SetScript("OnClick", function(self, mouse)
		if InCombatLockdown and InCombatLockdown() then return end
		if mouse == "LeftButton" then
			Movers.SelectBox(self)
			return
		end
		if mouse ~= "RightButton" then return end
		if Movers.moved then Movers.moved[self.piece.key] = true end
		pcall(self.piece.reset)
		Movers.Avoid(self.piece.key)
		PlaceBox(self)
		Movers.SelectBox(self)
	end)
	box:EnableMouseWheel(true)
	box:SetScript("OnMouseWheel", function(self, delta)
		if not PieceSizes(self.piece) then return end
		Movers.SelectBox(self)
		StepSize(self, 1, delta > 0 and 5 or -5)
	end)
	box:SetScript("OnEnter", function(self)
		if Movers.selected ~= self then
			self:SetFrameLevel(25)
			if self.bg then self.bg:SetVertexColor(0.14, 0.18, 0.26, 0.40) end
		end
		local x, y = PiecePos(self.piece)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine(string.format("%s (%d, %d)", self.piece.name or "", Round(x), Round(y)), C.gold[1], C.gold[2], C.gold[3])
		GameTooltip:AddLine(L.EDIT_BOX_TIP, 1, 1, 1, true)
		GameTooltip:AddLine(L.MV_NUDGE_HINT, 0.75, 0.85, 1, true)
		if PieceSizes(self.piece) then GameTooltip:AddLine(L.MV_SIZE_HINT, 0.75, 0.85, 1, true) end
		GameTooltip:Show()
	end)
	box:SetScript("OnLeave", function(self)
		if Movers.selected ~= self then
			self:SetFrameLevel(10)
			Movers.PaintBox(self, false)
		end
		GameTooltip:Hide()
	end)
	box:Hide()
	Movers.boxes[p.key] = box
	return box
end

-- grade: linhas finas a cada 32 px e a cruz do centro em dourado
local function BuildGrid()
	if grid then return grid end
	grid = CreateFrame("Frame", "EngenhocaEditGrid", UIParent)
	grid:SetAllPoints(UIParent)
	grid:SetFrameStrata("FULLSCREEN")
	grid:EnableMouse(false)
	local w, h = UIParent:GetWidth() or 1366, UIParent:GetHeight() or 768
	local function Line(vertical, off, center)
		local t = Tex(grid, "BACKGROUND", center and { C.gold[1], C.gold[2], C.gold[3], 0.6 } or { 1, 1, 1, 0.10 })
		if vertical then
			t:SetWidth(1)
			t:SetPoint("TOP", grid, "TOP", off, 0)
			t:SetPoint("BOTTOM", grid, "BOTTOM", off, 0)
		else
			t:SetHeight(1)
			t:SetPoint("LEFT", grid, "LEFT", 0, off)
			t:SetPoint("RIGHT", grid, "RIGHT", 0, off)
		end
	end
	for i = 0, math.ceil(w / 2 / GRID) do
		Line(true, i * GRID, i == 0)
		if i > 0 then Line(true, -i * GRID) end
	end
	for i = 0, math.ceil(h / 2 / GRID) do
		Line(false, i * GRID, i == 0)
		if i > 0 then Line(false, -i * GRID) end
	end
	grid:Hide()
	return grid
end

local function UpdateBar()
	if not editBar then return end
	editBar.gridBtn.text:SetText(db.editGrid and L.EDIT_GRID_ON or L.EDIT_GRID_OFF)
end

function Movers.ToggleGrid()
	db.editGrid = not db.editGrid
	BuildGrid():SetShown(editing and db.editGrid == true)
	UpdateBar()
end

function Movers.ResetAll()
	if InCombatLockdown and InCombatLockdown() then return end
	for _, p in ipairs(Movers.list) do
		local box = Movers.boxes[p.key]
		if box and box:IsShown() then
			if Movers.moved then Movers.moved[p.key] = true end
			pcall(p.reset)
			PlaceBox(box)
		end
	end
end

local function BuildBar()
	local hasEM = rawget(_G, "EditModeManagerFrame") ~= nil
	editBar = CreateFrame("Frame", "EngenhocaEditBar", UIParent)
	editBar:SetFrameStrata("FULLSCREEN_DIALOG")
	editBar:SetFrameLevel(60)
	editBar:SetSize(hasEM and 860 or 700, 62)
	editBar:SetPoint("TOP", UIParent, "TOP", 0, -36)
	editBar:EnableMouse(true)
	editBar:EnableKeyboard(true)
	if editBar.SetPropagateKeyboardInput then pcall(editBar.SetPropagateKeyboardInput, editBar, true) end
	editBar:SetScript("OnKeyDown", function(self, key)
		local sel = editing and Movers.selected
		if not sel or (InCombatLockdown and InCombatLockdown()) then
			if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, true) end
			return
		end
		local step = (IsShiftKeyDown and IsShiftKeyDown()) and 10 or 1
		local dx, dy = 0, 0
		if key == "LEFT" then dx = -step
		elseif key == "RIGHT" then dx = step
		elseif key == "UP" then dy = step
		elseif key == "DOWN" then dy = -step
		else
			if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, true) end
			return
		end
		if self.SetPropagateKeyboardInput then pcall(self.SetPropagateKeyboardInput, self, false) end
		local x, y = PiecePos(sel.piece)
		Move(sel.piece, x + dx, y + dy)
		Movers.Avoid(sel.piece.key)
		PlaceBox(sel)
		Movers.SelectBox(sel)
	end)
	UI.Box(editBar, C.gold, { 0.06, 0.05, 0.04, 0.95 })
	local title = Label(editBar, L.EDIT_TITLE, "GameFontNormal", C.gold)
	title:SetPoint("TOPLEFT", 14, -12)
	local hint = Label(editBar, L.EDIT_HINT, "GameFontHighlightSmall", C.muted)
	hint:SetPoint("TOPLEFT", 14, -32)
	hint:SetWidth(262)
	hint:SetJustifyH("LEFT")
	editBar.selInfo = hint
	local done = Button(editBar, 90, 26, L.EDIT_DONE, "primary")
	done:SetPoint("RIGHT", -14, 0)
	done:SetScript("OnClick", function() Movers.Stop() end)
	local reset = Button(editBar, 146, 26, L.EDIT_RESET_ALL)
	reset:SetPoint("RIGHT", done, "LEFT", -8, 0)
	reset:SetScript("OnClick", function() Movers.ResetAll() end)
	local gb = Button(editBar, 134, 26, L.EDIT_GRID_OFF)
	gb:SetPoint("RIGHT", reset, "LEFT", -8, 0)
	gb:SetScript("OnClick", function() Movers.ToggleGrid() end)
	editBar.gridBtn = gb
	if hasEM then
		local em = Button(editBar, 156, 26, L.MV_EDITMODE)
		em:SetPoint("RIGHT", gb, "LEFT", -8, 0)
		em:SetScript("OnClick", function()
			if InCombatLockdown and InCombatLockdown() then Print(L.EDIT_NOCOMBAT) return end
			local m = rawget(_G, "EditModeManagerFrame")
			if not m then return end
			reopenWin = false
			Movers.Stop()
			if ShowUIPanel then pcall(ShowUIPanel, m) else pcall(m.Show, m) end
		end)
	end
	editBar:Hide()
	-- Esc fecha cancelando as alterações feitas nesta sessão
	editBar:SetScript("OnHide", function() if editing then Movers.Cancel() end end)
	tinsert(UISpecialFrames, "EngenhocaEditBar")
end

function Movers.Cancel()
	if not editing then return end
	local restored = false
	if not (InCombatLockdown and InCombatLockdown()) and Movers.snap and Movers.moved then
		for _, p in ipairs(Movers.list) do
			local s = Movers.moved[p.key] and Movers.snap[p.key]
			if s then
				pcall(p.set, Round(s.x), Round(s.y))
				restored = true
			end
		end
		-- peças que saíram do encaixe do modelo nesta edição voltam para ele
		if restored and Movers.freeSnap and NS.Orbs and NS.Orbs.FreeRestore then
			pcall(NS.Orbs.FreeRestore, Movers.freeSnap)
			if NS.PlaceLoot then pcall(NS.PlaceLoot) end
		end
	end
	Movers.Stop()
	if restored then Print(L.EDIT_CANCELED) end
end

function Movers.Start()
	if InCombatLockdown and InCombatLockdown() then
		Print(L.EDIT_NOCOMBAT)
		return false
	end
	-- (já no modo, com a barra na tela: nada a fazer; sem a barra, monta de novo)
	if editing and editBar and editBar:IsShown() then return true end
	if not editing then reopenWin = false end -- (entrando de novo: guarda se a janela estava aberta)
	editing = true
	local win = _G.EngenhocaMenu
	if win and win:IsShown() then
		reopenWin = true
		win:Hide()
	end
	if not editBar then BuildBar() end
	-- a barra do alto (Linhas, Voltar tudo, Pronto) aparece primeiro: se alguma
	-- peça der erro ao desenhar, a barra continua lá para sair do modo
	UpdateBar()
	editBar:Show()
	Movers.snap, Movers.moved = {}, {}
	Movers.freeSnap = NS.Orbs and NS.Orbs.FreeSnapshot and NS.Orbs.FreeSnapshot() or nil
	pcall(function() BuildGrid():SetShown(db.editGrid == true) end)
	for _, p in ipairs(Movers.list) do
		-- cada peça separada: uma com problema não atrapalha as outras
		local okP = pcall(function()
			local ok, on = pcall(p.active)
			local box = Movers.boxes[p.key]
			if ok and on then
				local sx, sy = PiecePos(p)
				Movers.snap[p.key] = { x = sx, y = sy }
				box = MoverBox(p)
				box.label:SetText(p.name or "")
				PlaceBox(box)
				box:Show()
			elseif box then
				box:Hide()
			end
		end)
		if not okP and Movers.boxes[p.key] then Movers.boxes[p.key]:Hide() end
	end
	return true
end

function Movers.Stop()
	if not editing then return end
	editing = false
	Movers.snap, Movers.moved = nil, nil
	Movers.SelectBox(nil)
	if sizePanel then sizePanel:Hide() end
	for _, b in pairs(Movers.boxes) do b:Hide() end
	if grid then grid:Hide() end
	if editBar and editBar:IsShown() then editBar:Hide() end
	if reopenWin then
		reopenWin = false
		NS.ToggleMenu()
	end
	NS.Refresh()
end

-- entrou em combate no meio: sai do modo (as peças seguras travam em luta)
local editEv = CreateFrame("Frame")
pcall(editEv.RegisterEvent, editEv, "PLAYER_REGEN_DISABLED")
editEv:SetScript("OnEvent", function()
	if editing then
		Movers.Stop()
		Print(L.EDIT_NOCOMBAT)
	end
end)

NS.Slash = NS.Slash or {}
NS.Slash.mover = function() Movers.Start() end
NS.Slash.editar = NS.Slash.mover
NS.Slash.move = NS.Slash.mover

------------------------------------------------------------------------
-- Peças desta parte da Engenhoca
------------------------------------------------------------------------
Movers.Register({
	key = "perf", name = L.MV_PERF, order = 10,
	active = function() return perf ~= nil and (db.fps or db.ping) and true or false end,
	frame = function() return perf end,
	set = function(x, y)
		local s = perf:GetScale() or 1
		db.perf = { point = "CENTER", rel = "CENTER", x = x / s, y = y / s }
		PlacePerf()
	end,
	reset = function()
		local p = DEFAULTS.perf
		db.perf = { point = p.point, rel = p.rel, x = p.x, y = p.y }
		PlacePerf()
	end,
})

Movers.Register({
	key = "float", name = L.MV_FLOAT, order = 20,
	active = function() return float ~= nil and db.button.show == true end,
	frame = function() return float end,
	set = function(x, y)
		local b = db.button
		b.point, b.rel, b.x, b.y = "CENTER", "CENTER", x, y
		PlaceButton()
	end,
	reset = function()
		local b, d = db.button, DEFAULTS.button
		b.point, b.rel, b.x, b.y = d.point, d.rel, d.x, d.y
		PlaceButton()
	end,
})

Movers.Register({
	key = "cast", name = L.MV_CAST, order = 30,
	active = function() return IsTio() end,
	frame = function() return myHold end,
	size = function()
		if myHold then return nil end
		local k = math.max(0.6, math.min(2.5, tonumber(db.barScale) or 1))
		return CAST_W * k, CAST_H * k
	end,
	get = function()
		if myHold then return Center(myHold) end
		local p = db.castPos or CAST_POS
		return p.x, p.y
	end,
	set = function(x, y)
		Movers.Release("cast", "CastDockPos")
		db.castFree = true
		db.castPos = { x = x, y = y }
		PlaceCastHold()
		if swing then PlaceSwing() end
	end,
	reset = function()
		db.castFree = nil
		if Movers.Unrelease("cast") then
			PlaceCastHold()
			if swing then PlaceSwing() end
			return
		end
		db.castPos = { x = CAST_POS.x, y = CAST_POS.y }
		PlaceCastHold()
		if swing then PlaceSwing() end
	end,
})

-- A barrinha de ataque fica presa em cima da barra de lançamento (a do Tio
-- Lite ou a do jogo, se estiver na tela): aí ela anda junto com a barra.
-- Só quando ela usa o lugar reserva (sem barra de lançamento à vista) é que
-- vira peça própria para mover.
local function SwingGlued()
	if IsTio() then return true end
	return (CastBarUsable(CastBar())) and true or false
end
Movers.Register({
	key = "swing", name = L.MV_SWING, order = 40,
	active = function() return swing ~= nil and db.swing and not SwingGlued() end,
	frame = function() return swing end,
	size = function() return 220, math.max(8, swing and swing:GetHeight() or 8) end,
	set = function(x, y)
		db.swingPos = { x = x, y = y }
		PlaceSwing()
	end,
	reset = function()
		db.swingPos = nil
		PlaceSwing()
	end,
})

-- Botão de sair do voo / veículo: quase sempre escondido, mas dá para
-- escolher o lugar dele (a moldura aparece mesmo com ele escondido)
Movers.Register({
	key = "leave", name = L.MV_LEAVE, order = 92,
	active = function() return rawget(_G, "MainMenuBarVehicleLeaveButton") ~= nil end,
	size = function()
		local b = rawget(_G, "MainMenuBarVehicleLeaveButton")
		local w, h = b and b:GetWidth() or 32, b and b:GetHeight() or 32
		return math.max(28, Num(w) and w or 32), math.max(28, Num(h) and h or 32)
	end,
	get = function()
		local lp = db.leavePos
		if type(lp) == "table" and Num(lp.x) and Num(lp.y) then return lp.x, lp.y end
		local b = rawget(_G, "MainMenuBarVehicleLeaveButton")
		local x, y = Center(b)
		if x and b:IsShown() then return x, y end
		-- escondido: onde o jogo costuma pôr (acima da barra, à esquerda)
		return -260, -(UIParent:GetHeight() or 768) / 2 + 140
	end,
	set = function(x, y)
		db.leavePos = { x = x, y = y }
		if NS.PlaceLeave then NS.PlaceLeave() end
	end,
	reset = function()
		db.leavePos = nil
		local b = rawget(_G, "MainMenuBarVehicleLeaveButton")
		if b and b.tioMoved and b.tioGame and not (InCombatLockdown and InCombatLockdown() and b:IsProtected()) then
			b:ClearAllPoints()
			b:SetPoint(unpack(b.tioGame))
			b.tioMoved = nil
		end
		if NS.PlaceLeave then NS.PlaceLeave() end
	end,
})

-- Janela de rolagem de saque em grupo (Necessidade / Ganância / Passar):
-- cresce para cima a partir da base da moldura quando caem vários itens juntos.
do
	local LOOT_W, LOOT_H = 277, 84
	local lootBusy, lootHooked
	local function LootTarget()
		return rawget(_G, "GroupLootContainer") or rawget(_G, "GroupLootFrame1")
	end
	function NS.PlaceLoot()
		local f = LootTarget()
		if not f or lootBusy or not db then return end
		if InCombatLockdown and InCombatLockdown() and f.IsProtected and f:IsProtected() then return end
		if not lootHooked then
			lootHooked = true
			if hooksecurefunc then
				hooksecurefunc(f, "SetPoint", function(self)
					if lootBusy then return end
					if not self.tioMoved then
						local pt = { self:GetPoint(1) }
						if pt[1] then self.tioGame = pt end
					end
					if (db and db.lootPos) or (NS.Orbs and NS.Orbs.LootDockPos and NS.Orbs.LootDockPos()) then
						if C_Timer and C_Timer.After then C_Timer.After(0, NS.PlaceLoot) else NS.PlaceLoot() end
					end
				end)
				if rawget(_G, "GroupLootContainer_Update") then
					hooksecurefunc("GroupLootContainer_Update", function()
						if (db and db.lootPos) or (NS.Orbs and NS.Orbs.LootDockPos and NS.Orbs.LootDockPos()) then NS.PlaceLoot() end
					end)
				end
				local af = rawget(_G, "AlertFrame")
				if type(af) == "table" and af.UpdateAnchors then
					hooksecurefunc(af, "UpdateAnchors", function()
						if (db and db.lootPos) or (NS.Orbs and NS.Orbs.LootDockPos and NS.Orbs.LootDockPos()) then NS.PlaceLoot() end
					end)
				end
			end
			if f.HookScript then
				f:HookScript("OnShow", function()
					if (db and db.lootPos) or (NS.Orbs and NS.Orbs.LootDockPos and NS.Orbs.LootDockPos()) then NS.PlaceLoot() end
				end)
			end
		end
		local dlx, dly, dlpt
		if NS.Orbs and NS.Orbs.LootDockPos then dlx, dly, dlpt = NS.Orbs.LootDockPos() end
		local lp = db.lootPos
		if not (dlx and dly) and not (type(lp) == "table" and Num(lp.x) and Num(lp.y)) then
			if f.tioMoved and f.tioGame then
				lootBusy = true
				pcall(function() f:ClearAllPoints(); f:SetPoint(unpack(f.tioGame)) end)
				f.tioMoved = nil
				lootBusy = false
			end
			return
		end
		if not f.tioMoved and not f.tioGame then
			local pt = { f:GetPoint(1) }
			if pt[1] then f.tioGame = pt end
		end
		local s = (f.GetScale and f:GetScale()) or 1
		if not Num(s) or s <= 0 then s = 1 end
		lootBusy = true
		pcall(function()
			f:ClearAllPoints()
			if dlx and dly then
				if dlpt == "BOTTOMRIGHT" then
					f:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", dlx / s, dly / s)
				elseif dlpt == "BOTTOM" then
					f:SetPoint("BOTTOM", UIParent, "BOTTOM", dlx / s, dly / s)
				else
					f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOM", dlx / s, dly / s)
				end
			else
				f:SetPoint("BOTTOM", UIParent, "CENTER", lp.x / s, (lp.y - LOOT_H / 2) / s)
			end
		end)
		f.tioMoved = true
		lootBusy = false
	end
	Movers.Register({
		key = "loot", name = L.MV_LOOT, order = 93,
		active = function() return LootTarget() ~= nil end,
		size = function() return LOOT_W, LOOT_H end,
		get = function()
			local dlx, dly, dlpt = Movers.Dock("LootDockPos")
			if dlx and dly then
				local uw, uh = UIParent:GetWidth() or 1366, UIParent:GetHeight() or 768
				local cx = (dlpt == "BOTTOMRIGHT" and (uw / 2 + dlx - LOOT_W / 2)) or (dlpt == "BOTTOM" and dlx) or (dlx + LOOT_W / 2)
				return cx, -uh / 2 + dly + LOOT_H / 2
			end
			local lp = db.lootPos
			if type(lp) == "table" and Num(lp.x) and Num(lp.y) then return lp.x, lp.y end
			local f = LootTarget()
			local x, y = Center(f)
			if x and f:IsShown() then return x, y end
			return 0, -(UIParent:GetHeight() or 768) / 2 + 160
		end,
		set = function(x, y)
			Movers.Release("loot", "LootDockPos")
			db.lootPos = { x = x, y = y }
			NS.PlaceLoot()
		end,
		reset = function()
			if Movers.Unrelease("loot") then NS.PlaceLoot(); return end
			db.lootPos = nil
			local f = LootTarget()
			if f and f.tioMoved then
				lootBusy = true
				if f.tioGame and not (InCombatLockdown and InCombatLockdown() and f.IsProtected and f:IsProtected()) then
					pcall(function()
						f:ClearAllPoints()
						f:SetPoint(unpack(f.tioGame))
					end)
				end
				f.tioMoved = nil
				lootBusy = false
				local af = rawget(_G, "AlertFrame")
				if type(af) == "table" and af.UpdateAnchors then pcall(af.UpdateAnchors, af) end
			end
		end,
	})
end

-- A caixa de dica do jogo (a que aparece no canto ao passar o mouse num
-- monstro, pessoa ou item sem dono próprio): vira peça do "Mover peças".
-- Guarda o canto da moldura mais perto da borda (embaixo à esquerda = a dica
-- cresce para cima e para a direita). Sem posição = o lugar do jogo.
do
	local TIP_W, TIP_H = 220, 64
	local function TipAnchor(t)
		local dtx, dty, dtpt
		if NS.Orbs and NS.Orbs.TipDockPos then dtx, dty, dtpt = NS.Orbs.TipDockPos() end
		if dtx and dty then
			local s = (t.GetScale and t:GetScale()) or 1
			if not Num(s) or s <= 0 then s = 1 end
			t:ClearAllPoints()
			if dtpt == "BOTTOMRIGHT" then
				t:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", dtx / s, dty / s)
			else
				t:SetPoint("BOTTOMLEFT", UIParent, "BOTTOM", dtx / s, dty / s)
			end
			return
		end
		local pos = db and db.tipPos
		if not (pos and Num(pos.x) and Num(pos.y)) then return end
		local v = pos.y < 0 and "BOTTOM" or "TOP"
		local h = pos.x < 0 and "LEFT" or "RIGHT"
		local x = pos.x + (h == "LEFT" and -TIP_W / 2 or TIP_W / 2)
		local y = pos.y + (v == "BOTTOM" and -TIP_H / 2 or TIP_H / 2)
		local s = (t.GetScale and t:GetScale()) or 1
		if not Num(s) or s <= 0 then s = 1 end
		t:ClearAllPoints()
		t:SetPoint(v .. h, UIParent, "CENTER", x / s, y / s)
	end
	Movers.TipAnchor = TipAnchor
	if hooksecurefunc and rawget(_G, "GameTooltip_SetDefaultAnchor") then
		hooksecurefunc("GameTooltip_SetDefaultAnchor", function(t) pcall(TipAnchor, t) end)
	end
	Movers.Register({
		key = "tooltip", name = L.MV_TIP, order = 95,
		active = function() return true end,
		size = function() return TIP_W, TIP_H end,
		get = function()
			local dtx, dty, dtpt = Movers.Dock("TipDockPos")
			if dtx and dty then
				local uw, uh = UIParent:GetWidth() or 1366, UIParent:GetHeight() or 768
				local cx = (dtpt == "BOTTOMRIGHT") and (uw / 2 + dtx - TIP_W / 2) or (dtx + TIP_W / 2)
				return cx, -uh / 2 + dty + TIP_H / 2
			end
			local pos = db.tipPos
			if pos and Num(pos.x) and Num(pos.y) then return pos.x, pos.y end
			-- o lugar do jogo: canto de baixo à direita, acima das barras
			local w, h = UIParent:GetWidth() or 1366, UIParent:GetHeight() or 768
			return w / 2 - TIP_W / 2 - 13, -h / 2 + TIP_H / 2 + 80
		end,
		set = function(x, y)
			Movers.Release("tooltip", "TipDockPos")
			db.tipPos = { x = x, y = y }
		end,
		reset = function()
			if Movers.Unrelease("tooltip") then return end
			db.tipPos = nil
		end,
	})
end

-- Exemplo do cartão Posição: a tela em miniatura com a grade e as molduras
local function EditPreview(card)
	local p = UI.Preview(card)
	local scr = CreateFrame("Frame", nil, p)
	local sw = NS.PREV_W - 30
	local sh = math.floor(sw * 9 / 16)
	scr:SetSize(sw, sh)
	scr:SetPoint("TOP", 0, -20)
	UI.Box(scr, C.dim, { 0.10, 0.12, 0.10, 1 })
	for i = 1, 7 do
		local t = Tex(scr, "ARTWORK", i == 4 and { C.gold[1], C.gold[2], C.gold[3], 0.5 } or { 1, 1, 1, 0.08 })
		t:SetWidth(1)
		t:SetPoint("TOP", scr, "TOPLEFT", sw * i / 8, -1)
		t:SetPoint("BOTTOM", scr, "BOTTOMLEFT", sw * i / 8, 1)
	end
	for i = 1, 3 do
		local t = Tex(scr, "ARTWORK", i == 2 and { C.gold[1], C.gold[2], C.gold[3], 0.5 } or { 1, 1, 1, 0.08 })
		t:SetHeight(1)
		t:SetPoint("LEFT", scr, "TOPLEFT", 1, -sh * i / 4)
		t:SetPoint("RIGHT", scr, "TOPRIGHT", -1, -sh * i / 4)
	end
	local function Mini(w, h, x, y)
		local b = CreateFrame("Frame", nil, scr)
		b:SetSize(w, h)
		b:SetPoint("CENTER", scr, "TOPLEFT", x, -y)
		UI.Box(b, C.gold, { 0, 0, 0, 0.35 })
		return b
	end
	Mini(34, 8, 26, 10)
	Mini(56, 8, sw / 2, sh * 0.72)
	Mini(70, 10, sw / 2, sh * 0.86)
	local hand = scr:CreateTexture(nil, "OVERLAY")
	hand:SetTexture("Interface\\Cursor\\Point")
	hand:SetSize(16, 16)
	hand:SetPoint("TOPLEFT", scr, "TOPLEFT", sw / 2 + 10, -sh * 0.72)
	local info = Label(p, L.EDIT_PV, "GameFontHighlightSmall", C.muted)
	info:SetPoint("TOP", scr, "BOTTOM", 0, -6)
	info:SetWidth(NS.PREV_W - 12)
	return p
end
NS.EditPreview = EditPreview

end)()

------------------------------------------------------------------------
-- Início
------------------------------------------------------------------------
local function IsLoaded(name)
	if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) end
	if IsAddOnLoaded then return IsAddOnLoaded(name) end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, arg1)
	if event == "ADDON_LOADED" and arg1 == ADDON then
		local fresh = EngenhocaDB == nil
		EngenhocaDB = EngenhocaDB or {}
		db = EngenhocaDB
		CopyDefaults(DEFAULTS, db)
		NS.db = db
		-- instalou agora: começa igual ao jogo, e o guia abre no primeiro login
		if fresh and NS.Guide then NS.Guide.Fresh(db) end
	elseif event == "PLAYER_LOGIN" then
		ApplyOutline()
		ApplyCamera()
		-- outros addons também mexem na câmera ao entrar: aplica de novo
		if C_Timer and C_Timer.After then C_Timer.After(3, ApplyCamera) end
		BuildButton()
		NS.ApplyIcons()
		ApplyPerf()
		BuildLag()
		BuildSwing()
		NS.ApplyCastbar()
		NS.Refresh()
		if NS.OnLogin then NS.OnLogin() end
		if IsLoaded("TioUI") then Print(L.MSG_TIOUI) end
		self:UnregisterEvent("PLAYER_LOGIN")
	end
end)

------------------------------------------------------------------------
-- Barras da classe (posturas/formas/auras, totens, mascote): o jogo põe
-- em cima da barra principal (às vezes por cima do chat). Aqui cada uma
-- pode ganhar um lugar escolhido: Horizontal = do meio da tela; Altura =
-- do chão da tela. O jogo recoloca quando quer (Modo de Edição, barra que
-- aparece); a gente põe de volta logo depois. Em combate o jogo não deixa
-- mexer: muda quando a luta acabar. Com o Modo de Edição aberto, ele manda.
------------------------------------------------------------------------
do
local CB = {}
NS.ClassBars = CB
CB.LIST = {
	{ key = "stance", names = { "StanceBar", "StanceBarFrame", "ShapeshiftBarFrame" }, label = "CB_STANCE",
		color = { 0.95, 0.75, 0.25 } },
	{ key = "totem", names = { "MultiCastActionBarFrame" }, label = "CB_TOTEM", color = { 0.35, 0.85, 0.35 } },
	{ key = "pet", names = { "PetActionBar", "PetActionBarFrame" }, label = "CB_PET", color = { 0.4, 0.7, 1 } },
}
local function Conf(key)
	db.classBars = db.classBars or {}
	local c = db.classBars[key]
	if type(c) ~= "table" then
		c = { on = false, x = 0, y = 0 }
		db.classBars[key] = c
	end
	return c
end
CB.Conf = Conf

function CB.Frame(e)
	for _, n in ipairs(e.names) do
		local f = rawget(_G, n)
		if type(f) == "table" and f.SetPoint then return f end
	end
end

-- a sua classe usa esta barra?
function CB.Has(e)
	local f = CB.Frame(e)
	if not f then return false end
	if e.key == "stance" then return NS.HasStanceBar() end
	if e.key == "totem" then
		if HasMultiCastActionBar then
			local ok, v = pcall(HasMultiCastActionBar)
			if ok and v == true then return true end
		end
		return f:IsShown() == true
	end
	local _, class = UnitClass("player")
	if class == "HUNTER" or class == "WARLOCK" or class == "DEATHKNIGHT" then return true end
	return f:IsShown() == true
end

local function Ratio(f) return (f:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1) end
local function Locked() return InCombatLockdown and InCombatLockdown() or false end
local function EditOpen()
	local m = rawget(_G, "EditModeManagerFrame")
	if m and m.IsEditModeActive then
		local ok, v = pcall(m.IsEditModeActive, m)
		return ok and v == true
	end
	return false
end

-- onde a barra está agora (x do meio da tela, y do chão): começa daí, sem pulo
function CB.Current(e)
	local f = CB.Frame(e)
	local ux = UIParent:GetCenter()
	if not (f and ux) then return 0, 100 end
	local l, r, b = f:GetLeft(), f:GetRight(), f:GetBottom()
	if not (l and r and b) then return 0, 100 end
	local k = Ratio(f)
	return math.floor(((l + r) / 2 * k - ux) + 0.5), math.floor(b * k + 0.5)
end

-- posição que vale agora (a escolhida, ou onde o jogo pôs)
function CB.Pos(e)
	local c = Conf(e.key)
	if c.on then return tonumber(c.x) or 0, tonumber(c.y) or 0 end
	return CB.Current(e)
end

local busy, pending, hooked, editHooked = false, false, setmetatable({}, { __mode = "k" }), false
local resetLater = {}
local GAP = 4

-- barra de postura grudada na de totens ("left"/"right"): o quadro dos
-- totens a seguir, se der
local function FollowTarget(e)
	if e.key ~= "stance" then return nil end
	local c = Conf("stance")
	if c.follow ~= "left" and c.follow ~= "right" then return nil end
	local te = CB.LIST[2]
	if not CB.Has(te) then return nil end
	return CB.Frame(te)
end
CB.FollowTarget = FollowTarget

function CB.Place()
	if not db then return end
	if Locked() then
		pending = true
		return
	end
	if EditOpen() then return end
	pending = false
	local m = rawget(_G, "EditModeManagerFrame")
	if m and not editHooked and m.HookScript then
		editHooked = true
		-- saiu do Modo de Edição: o nosso lugar volta
		m:HookScript("OnHide", function() if C_Timer and C_Timer.After then C_Timer.After(0, CB.Place) end end)
	end
	for _, e in ipairs(CB.LIST) do
		local f, c = CB.Frame(e), Conf(e.key)
		if f and resetLater[e.key] then
			resetLater[e.key] = nil
			if f.ApplySystemAnchor then pcall(f.ApplySystemAnchor, f) end
		end
		local tf = f and FollowTarget(e)
		if f and (c.on or tf) then
			if not hooked[f] and hooksecurefunc then
				hooked[f] = true
				-- o jogo mexeu: põe de volta no próximo instante
				hooksecurefunc(f, "SetPoint", function()
					if busy or not (Conf(e.key).on or FollowTarget(e)) then return end
					if C_Timer and C_Timer.After then C_Timer.After(0, CB.Place) end
				end)
			end
			local k = Ratio(f)
			busy = true
			pcall(function()
				f:ClearAllPoints()
				if tf and c.follow == "left" then
					f:SetPoint("RIGHT", tf, "LEFT", -GAP, 0)
				elseif tf then
					f:SetPoint("LEFT", tf, "RIGHT", GAP, 0)
				else
					f:SetPoint("BOTTOM", UIParent, "BOTTOM", (tonumber(c.x) or 0) / k, (tonumber(c.y) or 0) / k)
				end
			end)
			busy = false
		end
	end
	if NS.PlaceLeave then NS.PlaceLeave() end
end

-- Grava a posição no Modo de Edição do jogo (no layout que está valendo).
-- Por quê: o jogo recoloca as barras de baixo sempre que alguma aparece ou
-- some (isso acontece ao entrar em combate) e, em combate, só o próprio jogo
-- pode mover barra de ação. Ele só deixa em paz a barra que, no Modo de
-- Edição dele, NÃO está no lugar padrão. Gravando lá, depois de um /reload
-- o próprio jogo põe a barra no lugar escolhido, também em combate.
CB.emWhy = {} -- por que não gravou (aparece no /engenhoca barras)
local function EditModeWrite(e)
	-- o motivo também fica nas opções salvas (para dar para ver sem o jogo aberto)
	local diag = ""
	local function No(why)
		CB.emWhy[e.key] = why
		Conf(e.key).emWhy = why .. diag .. " @" .. tostring(NS.VERSION)
		return "none"
	end
	if not (C_EditMode and C_EditMode.GetLayouts and C_EditMode.SaveLayouts) then return No("o jogo não tem C_EditMode") end
	local f = CB.Frame(e)
	if not (f and f.system) then return No("a barra não é peça do Modo de Edição (sem .system)") end
	local ok, info = pcall(C_EditMode.GetLayouts)
	if not (ok and type(info) == "table" and type(info.layouts) == "table" and type(info.activeLayout) == "number") then
		return No("GetLayouts não respondeu")
	end
	-- os layouts prontos do jogo vêm na frente (não dá para mudar)
	local PM = rawget(_G, "EditModePresetLayoutManager")
	local presets = {}
	if PM and PM.GetCopyOfPresetLayouts then
		local okP, pre = pcall(PM.GetCopyOfPresetLayouts, PM)
		if okP and type(pre) == "table" then presets = pre end
	end
	local nPre = #presets > 0 and #presets or 2
	local lay = info.layouts[info.activeLayout - nPre]
	diag = string.format(" [sistema %s/%s; layout ativo %s; seus layouts %d; prontos %d]", tostring(f.system),
		tostring(f.systemIndex), tostring(info.activeLayout), #info.layouts, #presets)
	if not (type(lay) == "table" and type(lay.systems) == "table") then
		CB.emWhy[e.key] = "layout pronto do jogo (nº " .. tostring(info.activeLayout) .. ")"
		Conf(e.key).emWhy = CB.emWhy[e.key] .. diag .. " @" .. tostring(NS.VERSION)
		return "preset"
	end
	do
		local list = {}
		for _, sys in ipairs(lay.systems) do
			if type(sys) == "table" then list[#list + 1] = tostring(sys.system) .. "/" .. tostring(sys.systemIndex) end
		end
		diag = diag .. " [no layout: " .. table.concat(list, " ") .. "]"
	end
	local function Find(list)
		for _, sys in ipairs(list or {}) do
			if type(sys) == "table" and sys.system == f.system and (f.systemIndex == nil or sys.systemIndex == f.systemIndex) then
				return sys
			end
		end
	end
	local hit = Find(lay.systems)
	if not hit then
		-- o seu layout foi criado sem esta barra: copia a do layout pronto do jogo
		for _, pl in ipairs(presets) do
			local src = type(pl) == "table" and Find(pl.systems)
			if src then
				local function Copy(t)
					if type(t) ~= "table" then return t end
					local c = {}
					for k, v in pairs(t) do c[k] = Copy(v) end
					return c
				end
				hit = Copy(src)
				lay.systems[#lay.systems + 1] = hit
				break
			end
		end
	end
	if not hit then return No("a barra (sistema " .. tostring(f.system) .. "/" .. tostring(f.systemIndex) .. ") não está no seu layout") end
	local c = Conf(e.key)
	local tf = FollowTarget(e)
	local tn = tf and tf.GetName and tf:GetName()
	if tn then
		if c.follow == "left" then
			hit.anchorInfo = { point = "RIGHT", relativeTo = tn, relativePoint = "LEFT", offsetX = -GAP, offsetY = 0 }
		else
			hit.anchorInfo = { point = "LEFT", relativeTo = tn, relativePoint = "RIGHT", offsetX = GAP, offsetY = 0 }
		end
		hit.anchorInfo2 = nil
		hit.isInDefaultPosition = false
	elseif c.on then
		hit.anchorInfo = { point = "BOTTOM", relativeTo = "UIParent", relativePoint = "BOTTOM",
			offsetX = tonumber(c.x) or 0, offsetY = tonumber(c.y) or 0 }
		hit.anchorInfo2 = nil
		hit.isInDefaultPosition = false
	else
		if hit.isInDefaultPosition then return "same" end
		if PM and PM.GetDefaultSystemAnchorInfo then
			local okA, a = pcall(PM.GetDefaultSystemAnchorInfo, PM, f.system, f.systemIndex)
			if okA and type(a) == "table" then
				local copy = {}
				for k, v in pairs(a) do copy[k] = v end
				hit.anchorInfo = copy
			end
		end
		hit.anchorInfo2 = nil
		hit.isInDefaultPosition = true
	end
	-- o jogo grava a lista inteira (prontos + os seus), como ele mesmo faz
	local full = {}
	for k, v in pairs(info) do full[k] = v end
	if #presets > 0 then
		local all = {}
		for _, l in ipairs(presets) do all[#all + 1] = l end
		for _, l in ipairs(info.layouts) do all[#all + 1] = l end
		full.layouts = all
	end
	local okS, err = pcall(C_EditMode.SaveLayouts, full)
	if not okS then return No("SaveLayouts falhou: " .. tostring(err)) end
	c.em = (c.on or tn) and { x = c.x, y = c.y, follow = tn and c.follow or nil } or nil
	CB.emWhy[e.key] = nil
	c.emWhy = nil
	return "saved"
end
CB.EditModeWrite = EditModeWrite

-- grava um pouco depois de parar de mexer (o controle deslizante chama muitas vezes)
local emWait, emTimer, emLater = {}, false, false
-- quiet: a regravação automática ao entrar no jogo (não avisa: o aviso é
-- para quando VOCÊ mexe na posição). presetSeen: layout pronto do jogo nesta
-- sessão = não tenta de novo a cada troca de zona.
local emQuiet, presetSeen = {}, {}
local function EditModeFlush()
	emTimer = false
	if Locked() then
		emLater = true
		return
	end
	emLater = false
	local saved, preset = false, false
	for k, e in pairs(emWait) do
		local r = EditModeWrite(e)
		if r == "preset" then presetSeen[k] = true end
		if not emQuiet[k] then
			if r == "saved" then saved = true elseif r == "preset" then preset = true end
		end
		emWait[k], emQuiet[k] = nil, nil
	end
	if saved then Print(L.CB_EM_SAVED) end
	if preset then Print(L.CB_EM_PRESET) end
end
function CB.EditModeLater(e, quiet)
	-- (pedido seu vale mais que o automático: se um dos dois não é quieto, avisa)
	if quiet then
		if emWait[e.key] == nil then emQuiet[e.key] = true end
	else
		emQuiet[e.key] = nil
		presetSeen[e.key] = nil
	end
	emWait[e.key] = e
	if emTimer then return end
	emTimer = true
	if C_Timer and C_Timer.After then C_Timer.After(1.5, EditModeFlush) else EditModeFlush() end
end
CB.EditModeFlush = EditModeFlush

-- muda um eixo (o outro começa de onde a barra está)
function CB.Set(e, axis, v)
	local c = Conf(e.key)
	if not c.on then
		c.x, c.y = CB.Current(e)
		c.on = true
	end
	c.follow = nil
	c[axis] = v
	if Locked() then Print(L.CB_COMBAT) end
	CB.Place()
	CB.EditModeLater(e)
end

-- barra de postura junto da de totens: "left" | "right" | nil (desliga)
function CB.Follow(side)
	local se, te = CB.LIST[1], CB.LIST[2]
	local c = Conf("stance")
	if side ~= "left" and side ~= "right" then
		CB.Reset(se)
		return
	end
	c.follow, c.on = side, false
	-- os totens saem do lugar padrão do jogo (o jogo empilha a barra padrão em
	-- cima da postura; presa uma na outra viraria um laço)
	local tc = Conf("totem")
	if not tc.on then
		tc.x, tc.y = CB.Current(te)
		tc.on = true
		CB.EditModeLater(te)
	end
	if Locked() then Print(L.CB_COMBAT) end
	CB.Place()
	CB.EditModeLater(se)
end

-- volta para o lugar do jogo (o do Modo de Edição)
function CB.Reset(e)
	Conf(e.key).on = false
	Conf(e.key).follow = nil
	resetLater[e.key] = true
	-- totens voltando ao lugar do jogo: a postura deixa de seguir (o jogo
	-- prende os totens em cima da postura; seguir viraria um laço)
	if e.key == "totem" and Conf("stance").follow then CB.Reset(CB.LIST[1]) end
	CB.EditModeLater(e)
	if Locked() then
		pending = true
		Print(L.CB_COMBAT)
		return
	end
	CB.Place()
	local m = rawget(_G, "EditModeManagerFrame")
	if m and m.UpdateBottomActionBarPositions then pcall(m.UpdateBottomActionBarPositions, m) end
end

do
	local ev = CreateFrame("Frame")
	for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "UPDATE_SHAPESHIFT_FORMS",
		"UPDATE_MULTI_CAST_ACTIONBAR", "UNIT_PET", "EDIT_MODE_LAYOUTS_UPDATED" }) do
		pcall(ev.RegisterEvent, ev, name)
	end
	-- posição escolhida e ainda não gravada no Modo de Edição: grava (a barra de
	-- totens só aparece uns instantes depois de entrar: confere de novo depois)
	local function CheckSaved()
		if not db or db.classBarsV2 then return end
		for _, e in ipairs(CB.LIST) do
			local c = Conf(e.key)
			local fol = FollowTarget(e) and c.follow or nil
			if (c.on or fol) and not presetSeen[e.key] and not (type(c.em) == "table"
				and c.em.x == c.x and c.em.y == c.y and c.em.follow == fol) then
				if CB.Has(e) then
					CB.EditModeLater(e, true)
				else
					c.emWhy = "barra ainda não apareceu" .. " @" .. tostring(NS.VERSION)
				end
			end
		end
	end
	CB.CheckSaved = CheckSaved
	ev:SetScript("OnEvent", function(_, event)
		-- 1.99.21: a Engenhoca não move mais estas barras; quem tinha posição
		-- escolhida volta ao lugar do jogo (uma vez, sem aviso no chat)
		if event == "PLAYER_ENTERING_WORLD" and db and not db.classBarsV2 then
			db.classBarsV2 = true
			for _, e in ipairs(CB.LIST) do
				local c = Conf(e.key)
				if c.on or c.follow then
					c.on, c.follow, c.em, c.emWhy = false, nil, nil, nil
					resetLater[e.key] = true
					pending = true
				end
			end
		end
		if event == "PLAYER_REGEN_ENABLED" and emLater then EditModeFlush() end
		if (event == "PLAYER_ENTERING_WORLD" or event == "UPDATE_MULTI_CAST_ACTIONBAR") and db then
			if C_Timer and C_Timer.After then C_Timer.After(3, CheckSaved) else CheckSaved() end
		end
		if event == "PLAYER_REGEN_ENABLED" and not pending then return end
		if C_Timer and C_Timer.After then C_Timer.After(0.3, CB.Place) else CB.Place() end
	end)
end

-- (1.99.21: postura, totens e mascote saíram do "Mover peças na tela": são
-- barras de ação protegidas; em combate só o jogo mexe nelas, pelo Modo de
-- Edição dele. Mover por aqui fazia a barra "ir e voltar" na luta.)
if false and NS.Movers then
	for i, e in ipairs(CB.LIST) do
		NS.Movers.Register({
			key = "cb_" .. e.key, name = L[e.label], order = 60 + i,
			active = function() return CB.Has(e) end,
			frame = function() return CB.Frame(e) end,
			set = function(x, y)
				local f = CB.Frame(e)
				if not f then return end
				local c = Conf(e.key)
				local h = (f:GetHeight() or 0) * Ratio(f)
				c.on = true
				c.follow = nil
				c.x = math.floor(x + 0.5)
				c.y = math.max(0, math.floor(y + (UIParent:GetHeight() or 768) / 2 - h / 2 + 0.5))
				CB.Place()
				CB.EditModeLater(e)
			end,
			reset = function() CB.Reset(e) end,
		})
	end
end

-- exemplo: a parte de baixo da tela (chat, barra principal) e as barras da
-- classe onde vão ficar
local function CBPreview(card)
	local p = UI.Preview(card)
	local scr = CreateFrame("Frame", nil, p)
	scr:SetPoint("TOPLEFT", 8, -22)
	scr:SetPoint("TOPRIGHT", -8, -22)
	scr:SetHeight(150)
	UI.Box(scr, C.line, { 0.06, 0.08, 0.06, 1 })
	local chat = Tex(scr, "ARTWORK", { 0.3, 0.3, 0.3, 0.35 })
	chat:SetPoint("BOTTOMLEFT", 3, 3)
	chat:SetSize(56, 40)
	local chatTxt = UI.Label(scr, L.CB_PV_CHAT, "GameFontHighlightSmall", C.dim)
	chatTxt:SetPoint("CENTER", chat, "CENTER")
	local main = {}
	for i = 1, 12 do
		local t = Tex(scr, "ARTWORK", { 0.45, 0.4, 0.3, 1 })
		t:SetSize(7, 7)
		main[i] = t
	end
	local bars = {}
	for i, e in ipairs(CB.LIST) do
		local b = { cells = {} }
		for j = 1, 6 do
			local t = Tex(scr, "OVERLAY", { e.color[1], e.color[2], e.color[3], 1 })
			t:SetSize(6, 6)
			b.cells[j] = t
		end
		bars[i] = b
	end
	local info = UI.Label(p, L.CB_PV_TIP, "GameFontHighlightSmall", C.muted)
	info:SetPoint("TOPLEFT", scr, "BOTTOMLEFT", 2, -8)
	info:SetPoint("RIGHT", p, "RIGHT", -8, 0)
	info:SetJustifyH("LEFT")
	p:SetScript("OnUpdate", function()
		local W, H = scr:GetWidth() or 184, scr:GetHeight() or 150
		local uw, uh = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 1080
		local s = math.min(W / uw, H / uh)
		for i, t in ipairs(main) do
			t:ClearAllPoints()
			t:SetPoint("BOTTOMLEFT", scr, "BOTTOM", (i - 7) * 8, 4)
		end
		for i, e in ipairs(CB.LIST) do
			local b = bars[i]
			local has = CB.Has(e)
			local x, y = CB.Pos(e)
			for j, t in ipairs(b.cells) do
				t:SetShown(has)
				t:ClearAllPoints()
				t:SetPoint("BOTTOMLEFT", scr, "BOTTOM", x * s + (j - 4) * 7, math.max(2, y * s))
			end
		end
	end)
end

NS.AddPage({
	key = "classbars", order = 70.4, title = L.CB_TAB, sub = L.CB_SUB, group = "screen", short = L.CB_SHORT,
	icon = "Interface\\Icons\\Spell_Nature_GuardianWard", desc = L.CB_DESC,
	build = function(body)
		-- postura, totens e mascote: quem move é o Modo de Edição do jogo
		local card = CardAt(body, L.CB_SEC, 0, 150)
		local txt = UI.Label(card, L.CB_EM_TEXT, "GameFontHighlight", C.text)
		txt:SetPoint("TOPLEFT", 14, -38)
		txt:SetPoint("RIGHT", card, "RIGHT", -14, 0)
		txt:SetJustifyH("LEFT")
		txt:SetSpacing(3)
		local open = UI.Button(card, 240, 26, L.CB_EM_OPEN, "primary")
		open:SetPoint("BOTTOMLEFT", 14, 14)
		open:SetScript("OnClick", function()
			if InCombatLockdown and InCombatLockdown() then Print(L.CB_COMBAT) return end
			local m = rawget(_G, "EditModeManagerFrame")
			if not m then return end
			local win = rawget(_G, "EngenhocaMenu")
			if win and win:IsShown() then win:Hide() end
			if ShowUIPanel then pcall(ShowUIPanel, m) else pcall(m.Show, m) end
		end)
		local hint = UI.Label(card, L.CB_EM_HINT, "GameFontHighlightSmall", C.muted)
		hint:SetPoint("LEFT", open, "RIGHT", 12, 0)
		hint:SetPoint("RIGHT", card, "RIGHT", -14, 0)
		hint:SetJustifyH("LEFT")

		-- o jogo põe sozinho nas barras cada feitiço que você aprende (também ao trocar de
		-- especialização, com os talentos da outra): opção do próprio jogo, guardada por ele
		local push = CardAt(body, L.CB_PUSH_SEC, -160, 78)
		local ck = UI.Check(push, L.CB_PUSH, function() return GetCV("AutoPushSpellToActionBar") == "0" end, function(v)
			SetCV("AutoPushSpellToActionBar", v and "0" or "1")
		end, L.CB_PUSH_DESC)
		ck:SetPoint("TOPLEFT", 14, -36)
		ck:SetPoint("RIGHT", push, "RIGHT", -14, 0)
	end,
})

-- /engenhoca barras: onde cada barra está e o que a Engenhoca guardou
NS.Slash = NS.Slash or {}
NS.Slash.barras = function()
	Print("Barras da classe:")
	for _, e in ipairs(CB.LIST) do
		local f = CB.Frame(e)
		local c = Conf(e.key)
		local x, y = CB.Current(e)
		print(string.format("   %s: quadro=%s  da classe=%s  visível=%s  agora x=%s y=%s  escolhido=%s (%s, %s)",
			e.key, f and (f.GetName and f:GetName() or "?") or "não existe", tostring(CB.Has(e)),
			tostring(f and f:IsVisible()), tostring(x), tostring(y), tostring(c.on), tostring(c.x), tostring(c.y)))
		if c.on or c.follow then
			-- gravado no Modo de Edição? (sem isso o jogo mexe nela em combate)
			if type(c.em) == "table" then
				print("      Modo de Edição: gravado (firme em combate)")
			else
				local r = EditModeWrite(e)
				print("      Modo de Edição: " .. (r == "saved" and "gravado agora — dê /reload" or ("NÃO gravado: " .. tostring(CB.emWhy[e.key] or r))))
			end
		end
	end
end
end

------------------------------------------------------------------------
-- Mover janelas do jogo (como o BlizzMove, no jeito simples): arrasta a
-- janela pelo fundo dela; botão direito no fundo = volta ao lugar normal.
-- Guarda o lugar "só nesta sessão" (até o /reload) ou "sempre". O jogo
-- recoloca as janelas quando abre/fecha outras; a gente põe de volta logo
-- depois. Janela protegida, em combate: espera a luta acabar.
------------------------------------------------------------------------
do
local WM = {}
NS.Windows = WM
local NAMES = {
	"CharacterFrame", "SpellBookFrame", "PlayerSpellsFrame", "PlayerTalentFrame", "TalentFrame", "ClassTalentFrame",
	"QuestLogFrame", "QuestFrame", "GossipFrame", "MerchantFrame", "BankFrame", "MailFrame", "OpenMailFrame",
	"FriendsFrame", "GuildFrame", "CommunitiesFrame", "AuctionFrame", "AuctionHouseFrame", "TradeSkillFrame",
	"ProfessionsFrame", "CraftFrame", "TaxiFrame", "TradeFrame", "ClassTrainerFrame", "PVPFrame", "PVEFrame",
	"LFGParentFrame", "DressUpFrame", "InspectFrame", "MacroFrame", "KeyBindingFrame", "ItemTextFrame",
	"TabardFrame", "GuildRegistrarFrame", "PetitionFrame", "TimeManagerFrame", "PetStableFrame", "StableFrame",
	"HelpFrame", "AchievementFrame", "CollectionsJournal", "EncounterJournal", "CalendarFrame", "ItemSocketingFrame",
	"BarberShopFrame", "LootFrame", "GroupLootHistoryFrame", "BattlefieldFrame", "WorldStateScoreFrame", "QuestLogDetailFrame",
	"SettingsPanel", "AddonList", "ChannelFrame", "RaidParentFrame", "GuildBankFrame", "ScrappingMachineFrame",
	"WorldMapFrame",
}
WM.NAMES = NAMES
local session = {} -- lugares guardados só nesta sessão
local ready = setmetatable({}, { __mode = "k" })
local busy = false

local function Conf()
	db.windows = type(db.windows) == "table" and db.windows or {}
	local w = db.windows
	if w.on == nil then w.on = true end
	w.keep = w.keep or "close"
	if not w.v2 then
		w.v2 = true
		if w.keep == "session" then w.keep = "close" end
	end
	w.pos = type(w.pos) == "table" and w.pos or {}
	return w
end
WM.Conf = Conf

local function Other()
	local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
	if not f then return false end
	local ok, v = pcall(f, "BlizzMove")
	return ok and v and true or false
end
WM.Other = Other

local function Store() return Conf().keep == "always" and Conf().pos or session end
-- a janela está num lugar que você escolheu (arrastou)?
function WM.Saved(f)
	local n = type(f) == "table" and f.GetName and f:GetName()
	return (n and Conf().on and not Other() and Store()[n] ~= nil) and true or false
end
local function Locked(f) return InCombatLockdown and InCombatLockdown() and f.IsProtected and f:IsProtected() end

-- põe a janela no lugar guardado (se houver)
local function Reapply(f)
	local name = f.GetName and f:GetName()
	local p = name and Store()[name]
	if not p or not Conf().on or Locked(f) then return end
	busy = true
	pcall(function()
		f:ClearAllPoints()
		f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	end)
	busy = false
end
WM.Reapply = Reapply

local function Save(f)
	local name = f:GetName()
	local point, _, rel, x, y = f:GetPoint(1)
	if not (name and point) then return end
	Store()[name] = { point, rel or point, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }
end

-- volta ao lugar normal: o que o jogo tinha posto antes do primeiro arraste
-- (da próxima vez que abrir, o próprio jogo põe no lugar dele)
function WM.Reset(f)
	local name = f:GetName()
	session[name] = nil
	Conf().pos[name] = nil
	local d = f.tioDefault
	if d and not Locked(f) then
		busy = true
		pcall(function()
			f:ClearAllPoints()
			f:SetPoint(d[1], d[2] or UIParent, d[3] or d[1], d[4] or 0, d[5] or 0)
		end)
		busy = false
	end
end

function WM.ResetAll()
	wipe(session)
	wipe(Conf().pos)
end

local function BeginMove(self)
	if not Conf().on or Other() or Locked(self) then return end
	-- onde o jogo tinha posto (para o "voltar ao lugar normal")
	if not Store()[self:GetName() or ""] then self.tioDefault = { self:GetPoint(1) } end
	self.tioMoving = true
	pcall(self.StartMoving, self)
end
local function EndMove(self)
	if not self.tioMoving then return end
	self.tioMoving = nil
	pcall(self.StopMovingOrSizing, self)
	pcall(self.SetUserPlaced, self, false) -- (o jogo não guarda por conta própria)
	Save(self)
end
local function RightReset(self)
	if Conf().on and not Other() and Store()[self:GetName() or ""] then WM.Reset(self) end
end

-- Mapa do mundo: o mapa ocupa o fundo todo (arrastar nele mexe a visão do
-- mapa), então ele ganha uma alça na faixa do título, entre o retrato e os
-- botões de maximizar/fechar. Com o mapa em tela cheia, a alça some.
local function MapHandle(f)
	local border = rawget(f, "BorderFrame") or f
	local h = CreateFrame("Frame", nil, border)
	h:SetPoint("TOPLEFT", f, "TOPLEFT", 64, 0)
	h:SetPoint("TOPRIGHT", f, "TOPRIGHT", -64, 0)
	h:SetHeight(22)
	h:SetFrameLevel((border:GetFrameLevel() or 1) + 20)
	h:EnableMouse(true)
	h:RegisterForDrag("LeftButton")
	h:SetScript("OnDragStart", function() BeginMove(f) end)
	h:SetScript("OnDragStop", function() EndMove(f) end)
	h:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then RightReset(f) end end)
	h:SetScript("OnEnter", function(self)
		if not Conf().on or Other() then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.WM_MAP_TT, 1, 0.82, 0.2, 1, true)
		GameTooltip:Show()
	end)
	h:SetScript("OnLeave", function() GameTooltip:Hide() end)
	local hacc = 0
	h:SetScript("OnUpdate", function(self, e)
		hacc = hacc + e
		if hacc < 0.2 then return end
		hacc = 0
		local max = f.IsMaximized and select(2, pcall(f.IsMaximized, f))
		local want = Conf().on and not Other() and max ~= true
		if self:IsMouseEnabled() ~= want then self:EnableMouse(want) end
	end)
	f.tioHandle = h
end

local function Setup(f)
	if ready[f] or type(f) ~= "table" or not f.SetMovable or (f.IsForbidden and f:IsForbidden()) then return end
	ready[f] = true
	pcall(f.SetMovable, f, true)
	pcall(f.SetClampedToScreen, f, true)
	if f == rawget(_G, "WorldMapFrame") then
		pcall(MapHandle, f)
	else
		if f.EnableMouse and f.IsMouseEnabled and not f:IsMouseEnabled() then pcall(f.EnableMouse, f, true) end
		pcall(f.RegisterForDrag, f, "LeftButton")
		f:HookScript("OnDragStart", BeginMove)
		f:HookScript("OnDragStop", EndMove)
		f:HookScript("OnMouseUp", function(self, button)
			if button == "RightButton" then RightReset(self) end
		end)
	end
	-- Põe no lugar NA HORA (antes de a tela ser desenhada): esperar o próximo
	-- quadro fazia a janela piscar no lugar do jogo e depois pular.
	f:HookScript("OnHide", function(self)
		if Conf().keep ~= "close" then return end
		local name = self:GetName()
		if not (name and session[name]) then return end
		session[name] = nil
		local d = self.tioDefault
		if d and not Locked(self) then
			busy = true
			pcall(function()
				self:ClearAllPoints()
				self:SetPoint(d[1], d[2] or UIParent, d[3] or d[1], d[4] or 0, d[5] or 0)
			end)
			busy = false
		end
	end)
	f:HookScript("OnShow", function(self)
		Reapply(self)
		-- (de novo no próximo quadro: o jogo às vezes arruma as janelas depois de mostrar)
		if C_Timer and C_Timer.After then C_Timer.After(0, function() Reapply(self) end) end
	end)
	-- o jogo mexeu (ao abrir outra janela): põe de volta na mesma hora
	if hooksecurefunc then
		hooksecurefunc(f, "SetPoint", function(self)
			if busy or self.tioMoving then return end
			local name = self:GetName()
			if name and Store()[name] then Reapply(self) end
		end)
	end
end

function WM.SetupAll()
	if not db or Other() then return end
	for _, n in ipairs(NAMES) do
		local f = rawget(_G, n)
		if type(f) == "table" then pcall(Setup, f) end
	end
end

do
	local ev = CreateFrame("Frame")
	pcall(ev.RegisterEvent, ev, "ADDON_LOADED")
	pcall(ev.RegisterEvent, ev, "PLAYER_LOGIN")
	pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED")
	ev:SetScript("OnEvent", function(_, event)
		if not db then return end
		-- janelas que o jogo carrega só quando você abre (talentos, profissões...)
		WM.SetupAll()
	end)
end

-- exemplo: uma janelinha que é arrastada de um lado para o outro e volta
local function WinPreview(card)
	local p = UI.Preview(card)
	local win = CreateFrame("Frame", nil, p)
	win:SetSize(74, 56)
	UI.Box(win, C.line, { 0.12, 0.10, 0.08, 1 })
	local bar = Tex(win, "ARTWORK", { C.gold[1] * 0.5, C.gold[2] * 0.5, C.gold[3] * 0.5, 1 })
	bar:SetPoint("TOPLEFT", 1, -1)
	bar:SetPoint("TOPRIGHT", -1, -1)
	bar:SetHeight(10)
	for i = 1, 3 do
		local l = Tex(win, "ARTWORK", { 0.4, 0.4, 0.4, 0.8 })
		l:SetSize(50 - i * 8, 4)
		l:SetPoint("TOPLEFT", 8, -16 - i * 9)
	end
	local hand = p:CreateTexture(nil, "OVERLAY", nil, 7)
	hand:SetTexture("Interface\\Cursor\\Point")
	hand:SetSize(18, 18)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 10)
	info:SetWidth(NS.PREV_W - 16)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = (t + e) % 5
		local on = Conf().on and not Other()
		-- 0-1 s parado; 1-3 s arrastando; 3-4 s parado no lugar novo; 4-5 volta (botão direito)
		local k = 0
		if t >= 1 and t < 3 then k = (t - 1) / 2 elseif t >= 3 and t < 4 then k = 1 end
		if not on then k = 0 end
		win:ClearAllPoints()
		win:SetPoint("TOPLEFT", p, "TOPLEFT", 16 + k * 86, -28 - k * 40)
		hand:ClearAllPoints()
		hand:SetPoint("TOPLEFT", win, "TOPLEFT", 30, -20)
		hand:SetShown(on and t >= 0.8 and t < 4.6)
		info:SetText(not on and (Other() and L.WM_PV_OTHER or L.OFF) or (t < 4 and L.WM_PV_DRAG or L.WM_PV_BACK))
	end)
end

NS.AddPage({
	key = "windows", order = 70.5, title = L.WM_TAB, sub = L.WM_SUB, group = "screen", short = L.WM_SHORT,
	icon = "Interface\\Icons\\INV_Misc_Book_09", desc = L.WM_DESC,
	build = function(body)
		local card = CardAt(body, L.WM_SEC, 0, 210)
		local chk = UI.Check(card, L.WM_ON, function() return Conf().on end, function(v)
			Conf().on = v and true or false
			WM.SetupAll()
			NS.Refresh()
		end, L.WM_ON_DESC)
		chk:SetPoint("TOPLEFT", 14, -34)
		chk:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		UI.Label(card, L.WM_KEEP, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, -88)
		local chips = UI.Chips(card, 90, -80, 112, { { "close", L.WM_KEEP_CLOSE }, { "session", L.WM_KEEP_SESSION },
			{ "always", L.WM_KEEP_ALWAYS } },
			function() return Conf().keep end,
			function(v)
				local w = Conf()
				if v == "always" then
					for k, p in pairs(session) do w.pos[k] = p end
				else
					for k, p in pairs(w.pos) do session[k] = p end
					wipe(w.pos)
				end
				w.keep = v
				NS.Refresh()
			end)
		for _, ch in ipairs(chips) do
			ch:HookScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(L.WM_KEEP, 1, 0.82, 0.2)
				GameTooltip:AddLine(L.WM_KEEP_TT, 0.8, 0.8, 0.8, true)
				GameTooltip:Show()
			end)
			ch:HookScript("OnLeave", function() GameTooltip:Hide() end)
		end
		local back = UI.Button(card, 170, 24, L.WM_RESET)
		back:SetPoint("TOPLEFT", 14, -124)
		back:SetScript("OnClick", function()
			WM.ResetAll()
			Print(L.WM_RESET_DONE)
		end)
		local note = UI.Label(card, "", "GameFontHighlightSmall", C.warn)
		note:SetPoint("TOPLEFT", 14, -160)
		note:SetPoint("RIGHT", card, "RIGHT", NS.PREV_R, 0)
		note:SetJustifyH("LEFT")
		Track({ Update = function()
			local other = Other()
			note:SetText(other and L.WM_OTHER or "")
		end })
		WinPreview(card)
	end,
})
end

SLASH_ENGENHOCA1 = "/engenhoca"
SLASH_ENGENHOCA2 = "/eng"
SlashCmdList["ENGENHOCA"] = function(msg)
	msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if msg ~= "" and NS.Slash and NS.Slash[msg] then
		NS.Slash[msg]()
		return
	end
	NS.ToggleMenu()
end

------------------------------------------------------------------------
-- Perfil: copiar as suas opções num texto (para outro computador, outra
-- conta ou um amigo), colar um texto desses e voltar tudo ao padrão.
-- Só as opções: o que a Engenhoca aprendeu (preços do leilão, histórico,
-- caderno de palavras do chat, receitas vistas...) fica onde está.
-- O texto: as opções diferentes do padrão -> CBOR -> Deflate -> Base64,
-- tudo pelo próprio jogo (C_EncodingUtil).
------------------------------------------------------------------------
do
local PF = {}
NS.Profile = PF
local PREFIX = "ENG1!"
-- dados, não opções: ficam no "voltar ao padrão" e não vão no texto
local KEEP = {
	"lang", "guide", "outlineGame", "macros", "imbues",
	"hist.runs", "hist.records", "chat.unknown", "chat.log",
	"ah.prices", "ah.lastScan", "ah.gear", "ah.hist",
	"prof.known", "prof.trainer", "cooldowns.seen",
}
local function Split(p)
	local a, b = p:match("^([^.]+)%.(.+)$")
	return a or p, b
end
local function IsKept(a, b)
	for _, p in ipairs(KEEP) do
		local x, y = Split(p)
		if x == a and (y == nil or y == b) then return true end
	end
	return false
end
local function Grab(d)
	local t = {}
	for _, p in ipairs(KEEP) do
		local a, b = Split(p)
		local v = d[a]
		if b then v = type(v) == "table" and v[b] or nil end
		if v ~= nil then t[p] = v end
	end
	return t
end
local function Put(d, t)
	for p, v in pairs(t) do
		local a, b = Split(p)
		if b then
			if type(d[a]) ~= "table" then d[a] = {} end
			d[a][b] = v
		else
			d[a] = v
		end
	end
end
-- só o que é diferente do padrão (o texto fica curto)
local function Diff(v, def)
	if type(v) == "table" then
		local out = {}
		for k, x in pairs(v) do
			local y = Diff(x, type(def) == "table" and def[k] or nil)
			if y ~= nil then out[k] = y end
		end
		return next(out) ~= nil and out or nil
	end
	if v ~= def then return v end
	return nil
end
local function Enc() return rawget(_G, "C_EncodingUtil") end

function PF.Export()
	local d, E = NS.db, Enc()
	if not (d and E and E.SerializeCBOR and E.CompressString and E.EncodeBase64) then return nil end
	local out = {}
	for k, def in pairs(NS.DEFAULTS) do
		local v = d[k]
		if v ~= nil and not IsKept(k) then
			if type(v) == "table" then
				local c = {}
				for kk, x in pairs(v) do
					if not IsKept(k, kk) then c[kk] = x end
				end
				v = c
			end
			local y = Diff(v, def)
			if y ~= nil then out[k] = y end
		end
	end
	local ok, s = pcall(function()
		return E.EncodeBase64(E.CompressString(E.SerializeCBOR({ eng = 1, v = NS.VERSION, o = out })))
	end)
	if ok and type(s) == "string" and s ~= "" then return PREFIX .. s end
	return nil
end

-- texto -> tabela (nil = não é um perfil da Engenhoca)
function PF.Decode(text)
	local E = Enc()
	text = tostring(text or ""):gsub("%s", "")
	if not E or text:sub(1, #PREFIX) ~= PREFIX then return nil end
	local ok, t = pcall(function()
		return E.DeserializeCBOR(E.DecompressString(E.DecodeBase64(text:sub(#PREFIX + 1))))
	end)
	if ok and type(t) == "table" and t.eng == 1 and type(t.o) == "table" then return t end
	return nil
end

-- troca as opções (fill = as do texto; nil = padrão) e recarrega a interface
local function Apply(fill)
	local d = NS.db
	if not d then return end
	local keep = Grab(d)
	for k in pairs(NS.DEFAULTS) do d[k] = nil end
	if fill then
		for k, v in pairs(fill) do
			if NS.DEFAULTS[k] ~= nil and not IsKept(k) then d[k] = v end
		end
	end
	Put(d, keep)
	ReloadUI()
end
function PF.Import(t) if t and t.o then Apply(t.o) end end
function PF.ResetAll() Apply(nil) end

NS.AddGroup({ key = "profile", order = 90, title = L.GROUP_PROFILE, sub = L.GROUP_PROFILE_SUB, icon = "Interface\\Icons\\INV_Scroll_03" })
NS.AddPage({
	key = "profile", order = 90.1, title = L.PF_TAB, sub = L.PF_SUB, group = "profile", short = L.PF_SHORT,
	icon = "Interface\\Icons\\INV_Scroll_03", desc = L.PF_DESC,
	build = function(body)
		local function Card(title, y, h)
			local c = UI.Card(body, title)
			c:SetPoint("TOPLEFT", 0, y)
			c:SetPoint("RIGHT", body, "RIGHT", 0, 0)
			c:SetHeight(h)
			return c
		end
		-- copiar / colar
		local io = Card(L.PF_SEC_IO, 0, 262)
		local hint = UI.Label(io, L.PF_IO_HINT, "GameFontHighlightSmall", C.muted)
		hint:SetPoint("TOPLEFT", 14, -34)
		hint:SetPoint("RIGHT", io, "RIGHT", -14, 0)
		hint:SetJustifyH("LEFT")
		local sf = CreateFrame("ScrollFrame", nil, io, "UIPanelScrollFrameTemplate")
		sf:SetPoint("TOPLEFT", 18, -74)
		sf:SetPoint("BOTTOMRIGHT", io, "BOTTOMRIGHT", -36, 52)
		local bg = CreateFrame("Frame", nil, io)
		bg:SetPoint("TOPLEFT", sf, "TOPLEFT", -4, 4)
		bg:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 4, -4)
		bg:SetFrameLevel(math.max(0, (sf:GetFrameLevel() or 1) - 1))
		UI.Box(bg, C.line, C.inset)
		local eb = CreateFrame("EditBox", nil, sf)
		eb:SetMultiLine(true)
		eb:SetAutoFocus(false)
		eb:SetFontObject("ChatFontSmall")
		eb:SetWidth(560)
		eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
		sf:SetScrollChild(eb)
		sf:SetScript("OnSizeChanged", function(self, w) if type(w) == "number" and w > 40 then eb:SetWidth(w) end end)
		-- clicar em qualquer lugar da caixa já escreve nela
		bg:EnableMouse(true)
		bg:SetScript("OnMouseDown", function() eb:SetFocus() end)
		local status = UI.Label(io, "", "GameFontHighlightSmall", C.muted)
		local copy = UI.Button(io, 170, 24, L.PF_COPY, "primary")
		copy:SetPoint("BOTTOMLEFT", 14, 14)
		copy:SetScript("OnClick", function()
			local s = PF.Export()
			if not s then
				status:SetText("|cffff7744" .. L.PF_NO_ENC .. "|r")
				return
			end
			eb:SetText(s)
			eb:SetFocus()
			eb:HighlightText()
			status:SetText(L.PF_COPY_OK)
		end)
		local paste = UI.Button(io, 190, 24, L.PF_IMPORT)
		paste:SetPoint("LEFT", copy, "RIGHT", 10, 0)
		paste:SetScript("OnClick", function()
			local t = PF.Decode(eb:GetText())
			if not t then
				status:SetText("|cffff7744" .. L.PF_BAD .. "|r")
				return
			end
			NS.Confirm(L.PF_IMPORT_Q:format(tostring(t.v or "?")), function() PF.Import(t) end)
		end)
		status:SetPoint("LEFT", paste, "RIGHT", 12, 0)
		status:SetPoint("RIGHT", io, "RIGHT", -14, 0)
		status:SetJustifyH("LEFT")

		-- voltar tudo ao padrão
		local rs = Card(L.PF_SEC_RESET, -272, 116)
		local rh = UI.Label(rs, L.PF_RESET_HINT, "GameFontHighlightSmall", C.muted)
		rh:SetPoint("TOPLEFT", 14, -34)
		rh:SetPoint("RIGHT", rs, "RIGHT", -14, 0)
		rh:SetJustifyH("LEFT")
		local rb = UI.Button(rs, 210, 24, L.PF_RESET)
		rb:SetPoint("BOTTOMLEFT", 14, 14)
		rb.text:SetTextColor(1, 0.55, 0.45)
		rb:SetScript("OnClick", function()
			NS.Confirm(L.PF_RESET_Q, function() PF.ResetAll() end)
		end)
	end,
})
end
