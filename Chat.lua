-- Engenhoca - Chat (veio do TioUI, no jeito da Engenhoca)
-- Chat discreto, em três estados:
--   parado:        o chat do jogo some (fica um ícone pequeno com o número de
--                  mensagens novas, ou nada)
--   mensagem nova: as linhas que importam aparecem sozinhas, sem fundo, e
--                  somem depois de alguns segundos (sussurro e grupo ficam
--                  mais; Comércio/Geral nunca aparecem sozinhos)
--   aberto:        Enter (ou o mouse parado em cima) mostra o chat inteiro;
--                  fecha sozinho uns segundos depois de parar de digitar e
--                  tirar o mouse
-- O chat continua sendo o do jogo (abas, histórico, links): a Engenhoca só
-- controla a transparência dele. Nada aqui é protegido, então funciona em
-- combate. Desligando, tudo volta como era.
-- Mais: nomes de canal curtos, filtro de amigo entrando/saindo e a aba
-- "Rolagens" (só o resultado de cada rolagem, com quem ganhou em destaque).
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local CH = {}
NS.Chat = CH
NS.DEFAULTS.chat = {
	on = true,            -- chat discreto
	idle = "icon",        -- parado: "icon" (ícone com o número) ou "none" (nada)
	hoverOpen = true,     -- mouse parado em cima do chat abre
	closeDelay = 2,       -- segundos até fechar depois de sair
	backdrop = true,      -- fundo da Engenhoca com o chat aberto
	hideButtons = false,  -- esconde os botões do jogo em volta do chat (desligado: aparecem com o chat aberto)
	shortChannels = true, -- "[2. Comércio - Cidade]" -> "[C]"
	peekGroup = true,     -- grupo, raide e masmorra aparecem sozinhos
	peekGuild = true,
	peekSay = true,       -- dizer e gritar
	peekSkill = true,     -- subida de profissão e habilidade (CHAT_MSG_SKILL)
	combat = "important", -- em combate: "important" (sussurro e grupo), "all" ou "none"
	friendAlerts = "flap", -- amigo entrou/saiu: "all", "flap" (só o 1º de quem fica entrando e saindo) ou "none"
	rollTab = true,       -- aba "Rolagens" no chat
	rollMade = false,     -- a aba já foi criada uma vez (fechou: a Engenhoca não cria de novo sozinha)
	rollPeek = true,      -- quem ganhou aparece mesmo com o chat fechado
	gloss = true,         -- [EN]/[ES] no fim das mensagens em outra língua (mouse: o sentido)
	learn = true,         -- anota as palavras que o dicionário não tem (só a palavra e a contagem)
	notebook = true,      -- caderno do chat: guarda as mensagens (sem o nome de quem escreveu) para lapidar a tradução
	phrases = true,       -- botão de frases prontas na caixa de digitar
	phraseLang = "en",    -- traduzir o que você escreve para: "off" | "en" | "es" | "pt"
	pvFont = 12,          -- tamanho da fonte da faixa de prévia (10..22)
	pvPad = 6,            -- espaço interno vertical da faixa de prévia (4..20)
	pvColor = "white",    -- cor do texto/borda da faixa de prévia: "white" | "gold" | "green" | "cyan"
	themePos = {},        -- posição salva do chat por modelo de HUD ([th] = { x, y })
}

local function D() return NS.db.chat end

local function Plain(v, kind)
	if issecretvalue and issecretvalue(v) then return nil end
	if kind and type(v) ~= kind then return nil end
	return v
end

local function InCombat()
	if InCombatLockdown and InCombatLockdown() then return true end
	if UnitAffectingCombat then
		local ok, v = pcall(UnitAffectingCombat, "player")
		if ok and Plain(v, "boolean") then return true end
	end
	return false
end

-- o TioUI tem o mesmo chat: com ele ligado, a Engenhoca não mexe (senão os dois brigam)
function CH.TioUILoaded()
	local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
	if not f then return false end
	local ok, v = pcall(f, "TioUI")
	return ok and v and true or false
end

local function ClassHex(class)
	local cc = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if not cc then return nil end
	return string.format("|cff%02x%02x%02x", math.floor(cc.r * 255 + 0.5), math.floor(cc.g * 255 + 0.5),
		math.floor(cc.b * 255 + 0.5))
end

------------------------------------------------------------------------
-- Partes do chat do jogo
------------------------------------------------------------------------
local chatFramesCache, chatFramesSig
local function ChatFrames()
	local list = rawget(_G, "CHAT_FRAMES")
	if type(list) == "table" then
		local n = #list
		if chatFramesCache and chatFramesSig == n and chatFramesCache[n] == _G[list[n]] then
			return chatFramesCache
		end
		local out = {}
		for i = 1, n do
			local f = _G[list[i]]
			if f then out[#out + 1] = f end
		end
		if #out > 0 then
			chatFramesCache, chatFramesSig = out, n
			return out
		end
	end
	if chatFramesCache then return chatFramesCache end
	local out = {}
	for i = 1, (NUM_CHAT_WINDOWS or 10) do
		local f = _G["ChatFrame" .. i]
		if f then out[#out + 1] = f end
	end
	chatFramesCache = out
	return out
end

local function Part(f, suffix)
	local n = f.GetName and f:GetName()
	return n and _G[n .. suffix] or nil
end

local function EditBoxOf(f)
	return Part(f, "EditBox") or rawget(f, "editBox")
end

-- botões soltos em volta do chat (nem todos existem no Forever)
local EXTRA = { "ChatFrameMenuButton", "ChatFrameChannelButton", "ChatFrameToggleVoiceDeafenButton",
	"ChatFrameToggleVoiceMuteButton", "QuickJoinToastButton", "TextToSpeechButtonFrame", "TextToSpeechButton" }

------------------------------------------------------------------------
-- Transparência: quando o jogo mexe (o chat some e aparece sozinho com o
-- mouse), a Engenhoca põe de volta o que quer
------------------------------------------------------------------------
local active = false
local want = setmetatable({}, { __mode = "k" }) -- objeto -> alpha que a Engenhoca quer (nil = do jogo)
local hooked = setmetatable({}, { __mode = "k" })
local guard = false

local function Hook(obj)
	if hooked[obj] or not obj.SetAlpha then return end
	hooked[obj] = true
	hooksecurefunc(obj, "SetAlpha", function(self)
		if guard or not active then return end
		local a = want[self]
		if a == nil then return end
		local cur = Plain(self:GetAlpha(), "number")
		if cur and math.abs(cur - a) > 0.01 then
			guard = true
			self:SetAlpha(a)
			guard = false
		end
	end)
end

local function Force(obj, a)
	if not obj then return end
	Hook(obj)
	want[obj] = a
	if a ~= nil then
		guard = true
		obj:SetAlpha(a)
		guard = false
	end
end

-- esconder de vez os botões do jogo (voltam a aparecer: esconde de novo)
local hiddenByUs = setmetatable({}, { __mode = "k" })
local function KeepHidden(obj)
	if not obj or not obj.Hide then return end
	if not rawget(obj, "bugChatHook") and obj.HookScript then
		rawset(obj, "bugChatHook", true)
		obj:HookScript("OnShow", function(self)
			if active and D().hideButtons and hiddenByUs[self] then self:Hide() end
		end)
	end
	if obj:IsShown() then
		hiddenByUs[obj] = true
		obj:Hide()
	else
		hiddenByUs[obj] = hiddenByUs[obj] or false
	end
end

local function ShowHidden()
	for obj, was in pairs(hiddenByUs) do
		if was then pcall(obj.Show, obj) end
	end
	wipe(hiddenByUs)
end

------------------------------------------------------------------------
-- Visual: fundo da Engenhoca, ícone parado e linhas que aparecem sozinhas
------------------------------------------------------------------------
local backdrop, icon, peek
local unread, unreadWhisper = 0, 0

local function Anchor() return rawget(_G, "ChatFrame1") or DEFAULT_CHAT_FRAME end

local function A(c, a) return { c[1], c[2], c[3], a } end

local function CreateBackdrop()
	if backdrop then return end
	local cf = Anchor()
	if not cf then return end
	backdrop = CreateFrame("Frame", "EngenhocaChatBackdrop", UIParent)
	backdrop:SetFrameStrata("BACKGROUND")
	backdrop:SetPoint("TOPLEFT", cf, "TOPLEFT", -6, 34)
	backdrop:SetPoint("BOTTOMRIGHT", cf, "BOTTOMRIGHT", 6, -34)
	-- corpo: o degradê das janelas da Engenhoca, um pouco transparente
	local bg = backdrop:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	UI.Gradient(bg, "VERTICAL", A(C.bgBot, 0.86), A(C.bgTop, 0.80))
	-- faixa das abas, mais escura, com filete dourado embaixo
	local band = backdrop:CreateTexture(nil, "BACKGROUND", nil, 1)
	band:SetPoint("TOPLEFT", backdrop, "TOPLEFT", 1, -1)
	band:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 5, 0)
	UI.Gradient(band, "VERTICAL", A(C.inset, 0.90), A(C.inset, 0.55))
	local tabLine = UI.Tex(backdrop, "BORDER", C.dim)
	tabLine:SetHeight(1)
	tabLine:SetPoint("TOPLEFT", cf, "TOPLEFT", -5, 0)
	tabLine:SetPoint("TOPRIGHT", cf, "TOPRIGHT", 5, 0)
	-- faixa da caixa de digitar
	local foot = UI.Tex(backdrop, "BACKGROUND", A(C.inset, 0.70), 1)
	foot:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -5, -2)
	foot:SetPoint("BOTTOMRIGHT", backdrop, "BOTTOMRIGHT", -1, 1)
	local footLine = UI.Tex(backdrop, "BORDER", C.dim)
	footLine:SetHeight(1)
	footLine:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -5, -2)
	footLine:SetPoint("TOPRIGHT", cf, "BOTTOMRIGHT", 5, -2)
	-- moldura: contorno preto e filete dourado, como a janela da Engenhoca
	UI.Border(backdrop, { 0, 0, 0, 1 }, 1, "BORDER")
	UI.Border(backdrop, C.dim, 0, "BORDER", 1)
	-- copiar mensagens (para colar num tradutor fora do jogo)
	local cp = CreateFrame("Button", nil, backdrop)
	cp:SetSize(18, 18)
	cp:SetPoint("TOPRIGHT", -6, -6)
	cp.tex = cp:CreateTexture(nil, "ARTWORK")
	cp.tex:SetAllPoints()
	cp.tex:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
	cp.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	cp.tex:SetDesaturated(true)
	cp:SetScript("OnClick", function() CH.OpenCopy() end)
	cp:SetScript("OnEnter", function(self)
		self.tex:SetDesaturated(false)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.CHAT_COPY_BTN, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.CHAT_COPY_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	cp:SetScript("OnLeave", function(self) self.tex:SetDesaturated(true); GameTooltip:Hide() end)
	backdrop.copy = cp
	backdrop:Hide()
end

------------------------------------------------------------------------
-- Arte do jogo trocada pela da Engenhoca com o chat aberto: o fundo do
-- jogo, as abas e a moldura da caixa de digitar ficam invisíveis (só
-- transparência, nada é apagado) e a Engenhoca desenha as dela por cima.
------------------------------------------------------------------------
local CHAT_TEX = rawget(_G, "CHAT_FRAME_TEXTURES") or { "Background", "TopLeftTexture", "BottomLeftTexture",
	"TopRightTexture", "BottomRightTexture", "LeftTexture", "RightTexture", "BottomTexture", "TopTexture",
	"ButtonFrameBackground" }
local muted = setmetatable({}, { __mode = "k" })
local tabSkins = setmetatable({}, { __mode = "k" })
local boxSkins = setmetatable({}, { __mode = "k" })
local padBoxes = setmetatable({}, { __mode = "k" })

local function Mute(obj)
	if not obj or not obj.SetAlpha then return end
	muted[obj] = true
	Force(obj, 0)
end

local function Unmute(obj)
	muted[obj] = nil
	want[obj] = nil
	pcall(obj.SetAlpha, obj, 1)
end

local function MuteTextures(frame, keep)
	if not (frame and frame.GetRegions) then return end
	for _, r in ipairs({ frame:GetRegions() }) do
		if r.GetObjectType and r:GetObjectType() == "Texture" and not r._engKeep and not (keep and keep[r]) then Mute(r) end
	end
end

local function TabText(tab)
	return rawget(tab, "Text") or Part(tab, "Text")
end

local function SelectedChat()
	local dock = rawget(_G, "GENERAL_CHAT_DOCK")
	local get = rawget(_G, "FCFDock_GetSelectedWindow")
	if dock and get then
		local ok, f = pcall(get, dock)
		if ok and f then return f end
	end
	return rawget(_G, "SELECTED_CHAT_FRAME")
end

local function SkinTab(tab)
	if tabSkins[tab] then return tabSkins[tab] end
	local text = TabText(tab)
	if not text then return nil end
	local sk = {}
	sk.bg = tab:CreateTexture(nil, "BACKGROUND", nil, 7)
	sk.bg:SetPoint("TOPLEFT", text, "TOPLEFT", -8, 5)
	sk.bg:SetPoint("BOTTOMRIGHT", text, "BOTTOMRIGHT", 8, -5)
	UI.Gradient(sk.bg, "VERTICAL", A(C.panelBot, 0.95), A(C.btnTop, 0.95))
	sk.line = UI.Tex(tab, "ARTWORK", C.gold, 7)
	sk.line:SetPoint("BOTTOMLEFT", sk.bg, "BOTTOMLEFT", 0, 0)
	sk.line:SetPoint("BOTTOMRIGHT", sk.bg, "BOTTOMRIGHT", 0, 0)
	sk.line:SetHeight(2)
	sk.hover = UI.Tex(tab, "BACKGROUND", A(C.panelTop, 0.70), 6)
	sk.hover:SetAllPoints(sk.bg)
	sk.hover:Hide()
	tab:HookScript("OnEnter", function() if active then sk.hover:Show() end end)
	tab:HookScript("OnLeave", function() sk.hover:Hide() end)
	sk.keep = { [sk.bg] = true, [sk.line] = true, [sk.hover] = true }
	tabSkins[tab] = sk
	return sk
end

-- No modo Controle o jogo prende o painel [A] Enviar / [X] Canais / [Y] Config / [B] Voltar EMBAIXO da
-- caixa de digitar (sem espaço ele sobe por cima dela). A caixa fica no lugar dela; quem abre o espaço
-- é a posição do chat nos modelos de controle (Orbes: OB.ChatDefaultPos). PadBoxUp/PadBoxBack ficam
-- só para devolver o lugar de quem usou a 1.0.9 (caixa em cima das abas).
local function PadBoxUp(eb, cf)
	if not (eb and cf and eb.GetNumPoints) then return end
	local pb = padBoxes[eb]
	if pb.pts then return end
	pb.pts = {}
	for i = 1, eb:GetNumPoints() or 0 do
		local pt, rel, rp, x, y = eb:GetPoint(i)
		if pt then pb.pts[#pb.pts + 1] = { pt, rel, rp, x, y } end
	end
	local tab = Part(cf, "Tab")
	local up = ((tab and tab.GetHeight and tab:GetHeight()) or 24) + 6
	pcall(function()
		eb:ClearAllPoints()
		eb:SetPoint("BOTTOMLEFT", cf, "TOPLEFT", -2, up)
		eb:SetPoint("BOTTOMRIGHT", cf, "TOPRIGHT", 2, up)
	end)
end
local function PadBoxBack(eb)
	local pb = padBoxes[eb]
	if not (pb and pb.pts) then return end
	local pts = pb.pts
	pb.pts = nil
	pcall(function()
		eb:ClearAllPoints()
		for _, q in ipairs(pts) do eb:SetPoint(q[1], q[2], q[3], q[4], q[5]) end
	end)
end

local function EnsurePadEditBox(eb, cf)
	if not eb then return nil end
	local pb = padBoxes[eb]
	if pb then
		if cf and not pb.cf then pb.cf = cf end
		return pb
	end
	local bg = UI.Tex(eb, "BACKGROUND", { 0.06, 0.05, 0.05, 1.0 }, -6)
	bg._engKeep = true
	bg:SetPoint("TOPLEFT", eb, "TOPLEFT", 2, -2)
	bg:SetPoint("BOTTOMRIGHT", eb, "BOTTOMRIGHT", -2, 2)
	bg:Hide()
	pb = { bg = bg, cf = cf }
	function pb.apply(self, focused)
		local padOn = active and NS.IsPadUI and NS.IsPadUI()
		if padOn and focused then
			Force(self, 1)
			bg:Show()

			if not pb.origStrata and self.GetFrameStrata then pb.origStrata = self:GetFrameStrata() end
			if self.SetFrameStrata then pcall(self.SetFrameStrata, self, "TOOLTIP") end
		else
			bg:Hide()
			PadBoxBack(self)
			if pb.origStrata and self.SetFrameStrata then
				pcall(self.SetFrameStrata, self, pb.origStrata)
				pb.origStrata = nil
			end
			if padOn then Force(self, 0) end
		end
	end
	eb:HookScript("OnEditFocusGained", function(self) pb.apply(self, true) end)
	eb:HookScript("OnEditFocusLost", function(self) pb.apply(self, false) end)
	padBoxes[eb] = pb
	return pb
end

local function SkinBox(eb)
	if boxSkins[eb] then return boxSkins[eb] end
	local sk = {}
	sk.bg = UI.Tex(eb, "BACKGROUND", A(C.inset, 1.0), -7)
	sk.bg:SetPoint("TOPLEFT", eb, "TOPLEFT", 2, -2)
	sk.bg:SetPoint("BOTTOMRIGHT", eb, "BOTTOMRIGHT", -2, 2)
	-- borda de 1 px em volta do fundo (dourada acesa quando está digitando)
	local function Edge() return UI.Tex(eb, "BORDER", C.dim, 7) end
	local t, b, l, r = Edge(), Edge(), Edge(), Edge()
	t:SetPoint("TOPLEFT", sk.bg, "TOPLEFT"); t:SetPoint("TOPRIGHT", sk.bg, "TOPRIGHT"); t:SetHeight(1)
	b:SetPoint("BOTTOMLEFT", sk.bg, "BOTTOMLEFT"); b:SetPoint("BOTTOMRIGHT", sk.bg, "BOTTOMRIGHT"); b:SetHeight(1)
	l:SetPoint("TOPLEFT", t, "BOTTOMLEFT"); l:SetPoint("BOTTOMLEFT", b, "TOPLEFT"); l:SetWidth(1)
	r:SetPoint("TOPRIGHT", t, "BOTTOMRIGHT"); r:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT"); r:SetWidth(1)
	sk.border = { t, b, l, r }
	local function Color(c) for _, e in ipairs(sk.border) do UI.Paint(e, c) end end
	eb:HookScript("OnEditFocusGained", function() Color(C.gold) end)
	eb:HookScript("OnEditFocusLost", function() Color(C.dim) end)
	sk.keep = { [sk.bg] = true, [t] = true, [b] = true, [l] = true, [r] = true }
	boxSkins[eb] = sk
	return sk
end

local function SetOursShown(on)
	for _, sk in pairs(tabSkins) do
		sk.bg:SetShown(on); sk.line:SetShown(on)
		if not on then sk.hover:Hide() end
	end
	for _, sk in pairs(boxSkins) do
		sk.bg:SetShown(on)
		for _, e in ipairs(sk.border) do e:SetShown(on) end
	end
end

-- aba escolhida ganha fundo e filete dourado; as outras só o texto
local function PaintTabs()
	local sel = SelectedChat()
	for _, f in ipairs(ChatFrames()) do
		local tab = Part(f, "Tab")
		local sk = tab and tabSkins[tab]
		if sk then
			local on = D().backdrop and f == sel
			sk.bg:SetShown(on)
			sk.line:SetShown(on)
		end
	end
end

local function Restyle()
	if not D().backdrop then return end
	for _, f in ipairs(ChatFrames()) do
		for _, n in ipairs(CHAT_TEX) do Mute(Part(f, n)) end
		local tab = Part(f, "Tab")
		if tab then
			local sk = SkinTab(tab)
			MuteTextures(tab, sk and sk.keep)
		end
		local eb = EditBoxOf(f)
		if eb then
			local sk = SkinBox(eb)
			MuteTextures(eb, sk.keep)
		end
	end
	SetOursShown(true)
	PaintTabs()
end

local function Unstyle()
	for obj in pairs(muted) do Unmute(obj) end
	SetOursShown(false)
end

-- bolinha com o número de mensagens novas
local function Badge(parent)
	local b = CreateFrame("Frame", nil, parent)
	b:SetSize(16, 16)
	b:SetFrameLevel(parent:GetFrameLevel() + 5)
	local t = b:CreateTexture(nil, "ARTWORK")
	t:SetAllPoints()
	t:SetColorTexture(0.80, 0.16, 0.12, 1)
	if b.CreateMaskTexture and t.AddMaskTexture then
		local mask = b:CreateMaskTexture()
		mask:SetAllPoints()
		mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
		t:AddMaskTexture(mask)
	end
	b.tex = t
	b.fs = b:CreateFontString(nil, "OVERLAY")
	b.fs:SetFont("Fonts\\ARIALN.TTF", 11, "OUTLINE")
	b.fs:SetPoint("CENTER", 0, 0)
	b:Hide()
	return b
end

local function OpenChat()
	-- o jeito do próprio jogo de abrir a digitação (nomes mudaram entre versões)
	local U = rawget(_G, "ChatFrameUtil")
	if U and U.OpenChat then
		if pcall(U.OpenChat, "") then return end
	end
	local open = rawget(_G, "ChatFrame_OpenChat")
	if open and pcall(open, "") then return end
	if U and U.ChooseBoxForSend and U.ActivateChat then
		pcall(function() U.ActivateChat(U.ChooseBoxForSend()) end)
	end
end

local function PaintIcon()
	if not icon then return end
	local n = unread
	icon.badge.fs:SetText(n > 9 and "9+" or tostring(n))
	icon.badge:SetShown(n > 0)
	-- sussurro novo: bolinha roxa (cor do sussurro), senão vermelha
	if unreadWhisper > 0 then
		icon.badge.tex:SetColorTexture(0.72, 0.38, 0.95, 1)
	else
		icon.badge.tex:SetColorTexture(0.80, 0.16, 0.12, 1)
	end
end

local function CreateIcon()
	if icon then return end
	local cf = Anchor()
	if not cf then return end
	icon = CreateFrame("Button", "EngenhocaChatIcon", UIParent)
	icon:SetSize(26, 22)
	icon:SetPoint("TOPLEFT", cf, "BOTTOMLEFT", -2, -6)
	icon:SetFrameStrata("MEDIUM")
	icon:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	local bg = icon:CreateTexture(nil, "BACKGROUND")
	bg:SetAllPoints()
	UI.Gradient(bg, "VERTICAL", C.bgBot, C.bgTop)
	UI.Border(icon, { 0, 0, 0, 1 }, 1, "BORDER")
	UI.Border(icon, C.dim, 0, "BORDER", 1)
	icon.tex = icon:CreateTexture(nil, "ARTWORK")
	icon.tex:SetSize(16, 16)
	icon.tex:SetPoint("CENTER")
	icon.tex:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
	icon.badge = Badge(icon)
	icon.badge:SetPoint("CENTER", icon, "TOPRIGHT", -1, -1)
	icon:SetAlpha(0.75)
	icon:SetScript("OnClick", function(_, button)
		if button == "RightButton" then
			NS.ToggleMenu("chat")
		elseif IsShiftKeyDown and IsShiftKeyDown() then
			CH.OpenCopy()
		else
			OpenChat()
		end
	end)
	icon:SetScript("OnEnter", function(self)
		self:SetAlpha(1)
		GameTooltip:SetOwner(self, "ANCHOR_TOPRIGHT")
		GameTooltip:SetText(L.CHAT_ICON_TT, 1, 1, 1, 1, true)
		GameTooltip:Show()
	end)
	icon:SetScript("OnLeave", function(self)
		self:SetAlpha(0.75)
		GameTooltip:Hide()
	end)
	PaintIcon()
end

-- linhas que aparecem sozinhas (de baixo para cima, somem com o tempo)
local MAX_LINES = 6
local lines = {}

local function LayoutPeek()
	if not peek then return end
	local y = 0
	for i = #lines, 1, -1 do
		local fs = lines[i].fs
		fs:ClearAllPoints()
		fs:SetPoint("BOTTOMLEFT", peek, "BOTTOMLEFT", 0, y)
		local h = Plain(fs:GetStringHeight(), "number") or 14
		y = y + h + 2
	end
end

local function CreatePeek()
	if peek then return end
	local cf = Anchor()
	if not cf then return end
	peek = CreateFrame("Frame", "EngenhocaChatPeek", UIParent)
	peek:SetFrameStrata("LOW")
	peek:EnableMouse(false) -- o mouse vai para o chat (parado em cima = abre)
	peek:SetPoint("BOTTOMLEFT", cf, "BOTTOMLEFT", 0, 0)
	peek:SetPoint("TOPRIGHT", cf, "TOPRIGHT", 0, 0)
	peek.pool = {}
	local pacc = 0
	peek:SetScript("OnUpdate", function(_, e)
		if #lines == 0 then return end
		pacc = pacc + e
		if pacc < 0.05 then return end
		pacc = 0
		local now, changed = GetTime(), false
		for i = #lines, 1, -1 do
			local ln = lines[i]
			local left = ln.ends - now
			if left <= 0 then
				ln.fs:Hide()
				peek.pool[#peek.pool + 1] = ln.fs
				table.remove(lines, i)
				changed = true
			else
				ln.fs:SetAlpha(math.min(1, left / 1.2)) -- some devagar no último 1,2 s
			end
		end
		if changed then LayoutPeek() end
	end)
end

local function PeekLine(text, r, g, b, secs)
	if not peek then return end
	local fs = table.remove(peek.pool)
	if not fs then
		fs = peek:CreateFontString(nil, "OVERLAY")
		fs:SetJustifyH("LEFT")
		fs:SetWordWrap(true)
		fs:SetShadowOffset(1, -1)
		fs:SetShadowColor(0, 0, 0, 1)
	end
	local cf = Anchor()
	local font, size, flags = cf:GetFont()
	pcall(fs.SetFont, fs, font or "Fonts\\ARIALN.TTF", size or 14, flags or "")
	fs:SetWidth(Plain(cf:GetWidth(), "number") or 400)
	fs:SetTextColor(r or 1, g or 1, b or 1)
	if not pcall(fs.SetText, fs, text) then
		peek.pool[#peek.pool + 1] = fs
		return
	end
	fs:SetAlpha(1)
	fs:Show()
	lines[#lines + 1] = { fs = fs, ends = GetTime() + (secs or 8) }
	while #lines > MAX_LINES do
		local old = table.remove(lines, 1)
		old.fs:Hide()
		peek.pool[#peek.pool + 1] = old.fs
	end
	LayoutPeek()
end

function CH.PeekTexts()
	local out = {}
	for _, ln in ipairs(lines) do out[#out + 1] = ln.fs:GetText() end
	return out
end

local function ClearPeek()
	for _, ln in ipairs(lines) do
		ln.fs:Hide()
		if peek then peek.pool[#peek.pool + 1] = ln.fs end
	end
	wipe(lines)
end

------------------------------------------------------------------------
-- Abrir e fechar
------------------------------------------------------------------------
local open = nil -- nil = ainda não aplicado
local fadingWas = setmetatable({}, { __mode = "k" })

local function ApplyState(isOpen)
	open = isOpen
	local d = D()
	for _, f in ipairs(ChatFrames()) do
		-- com a Engenhoca cuidando de mostrar e esconder, o histórico fica todo
		-- (senão o chat aberto aparecia vazio: as linhas do jogo já tinham sumido)
		if fadingWas[f] == nil and f.GetFading then fadingWas[f] = f:GetFading() and true or false end
		if f.SetFading then f:SetFading(false) end
		local closedOnly = (not isOpen) and 0 or nil -- fechado: 0; aberto: o jogo decide
		Force(f, isOpen and 1 or 0)
		local tab = Part(f, "Tab")
		Force(tab, closedOnly)
		if isOpen and tab then tab:SetAlpha(1) end
		local eb = EditBoxOf(f)
		local padOn = NS.IsPadUI and NS.IsPadUI()
		local ebFocused = eb and eb.HasFocus and eb:HasFocus()
		local pb = eb and EnsurePadEditBox(eb, f) or nil
		if padOn and not ebFocused then
			-- No modo Controle, o jogo mostra [X] Canais / [Y] Config / [B] Voltar embaixo do chat:
			-- mantém a EditBox invisível até realmente começar a digitar (zero sobreposição!)
			if pb then pb.apply(eb, false) else Force(eb, 0) end
		else
			Force(eb, closedOnly)
			if isOpen and eb then eb:SetAlpha(1) end
			if pb then pb.apply(eb, ebFocused and true or false) end
		end
		-- botões do lado: aberto = à vista (o jogo os tinha deixado invisíveis
		-- com o chat fechado e não os trazia de volta); fechado ou "esconder" = 0
		local showBtns = isOpen and not d.hideButtons
		Force(Part(f, "ButtonFrame"), showBtns and 1 or 0)
		local hide = showBtns and nil or 0
		for _, k in ipairs({ "ScrollBar", "ScrollToBottomButton" }) do
			local obj = rawget(f, k)
			if obj then
				Force(obj, hide)
				if showBtns then pcall(obj.SetAlpha, obj, 1) end
			end
		end
		if not isOpen and f.ScrollToBottom then pcall(f.ScrollToBottom, f) end
	end
	for _, n in ipairs(EXTRA) do
		local obj = rawget(_G, n)
		if obj then
			if d.hideButtons then
				KeepHidden(obj)
			else
				Force(obj, isOpen and 1 or 0)
			end
		end
	end
	if isOpen then pcall(Restyle) end
	if active then CH.HookShortChannels() end
	if backdrop then backdrop:SetShown(isOpen and d.backdrop) end
	if icon then icon:SetShown(not isOpen and d.idle == "icon") end
	if peek then peek:SetShown(not isOpen) end
	if isOpen then
		unread, unreadWhisper = 0, 0
		PaintIcon()
		ClearPeek()
	end
end

local function Typing()
	for _, f in ipairs(ChatFrames()) do
		local eb = EditBoxOf(f)
		if eb and eb.HasFocus and eb:HasFocus() then return true end
	end
	local eb = rawget(_G, "ACTIVE_CHAT_EDIT_BOX")
	return eb and eb.HasFocus and eb:HasFocus() or false
end

local function CheckAnyMenu()
	local Menu = rawget(_G, "Menu")
	local mgr = Menu and Menu.GetManager and Menu.GetManager()
	return mgr and mgr:IsAnyMenuOpen() or false
end

local function MenuOpen()
	local d = rawget(_G, "DropDownList1")
	if d and d:IsShown() then return true end
	if rawget(_G, "Menu") then
		local ok, any = pcall(CheckAnyMenu)
		if ok and any then return true end
	end
	return false
end

local function Hovering()
	for _, f in ipairs(ChatFrames()) do
		if f:IsShown() and f:IsMouseOver(28, -34, -6, 6) then return true end
		local tab = Part(f, "Tab")
		if tab and tab:IsShown() and tab:IsMouseOver() then return true end
	end
	return icon and icon:IsShown() and icon:IsMouseOver() or false
end

local lastWant, hoverSince, frameCount = 0, nil, 0
local driver = CreateFrame("Frame")
driver:Hide()
local acc = 0
function CH.Tick()
	local now = GetTime()
	local d = D()
	local typing = Typing()
	local hover = false
	if d.hoverOpen and Hovering() then
		hoverSince = hoverSince or now
		-- passar o mouse de raspão não abre: precisa parar em cima
		hover = (now - hoverSince) >= 0.3 or open
	else
		hoverSince = nil
	end
	local wantOpen = typing or hover or (open and MenuOpen())
	if wantOpen then lastWant = now end
	local shouldOpen = wantOpen or (open and (now - lastWant) < (d.closeDelay or 2))
	-- janela nova do jogo (sussurro em aba própria): aplica nela também
	local n = #ChatFrames()
	if shouldOpen ~= open or n ~= frameCount then
		frameCount = n
		ApplyState(shouldOpen and true or false)
	elseif open and d.backdrop then
		pcall(PaintTabs)
	end
end
driver:SetScript("OnUpdate", function(_, el)
	acc = acc + el
	if acc < 0.1 then return end
	acc = 0
	CH.Tick()
end)
function CH.IsOpen() return open end

------------------------------------------------------------------------
-- Mensagens que aparecem sozinhas
------------------------------------------------------------------------
-- evento -> tipo, segundos na tela, importante (aparece em combate, conta no número), tipo do chat
local EVENTS = {
	CHAT_MSG_WHISPER = { "whisper", 20, true, "WHISPER" },
	CHAT_MSG_BN_WHISPER = { "whisper", 20, true, "BN_WHISPER" },
	CHAT_MSG_PARTY = { "group", 15, true, "PARTY" },
	CHAT_MSG_PARTY_LEADER = { "group", 15, true, "PARTY_LEADER" },
	CHAT_MSG_RAID = { "group", 15, true, "RAID" },
	CHAT_MSG_RAID_LEADER = { "group", 15, true, "RAID_LEADER" },
	CHAT_MSG_RAID_WARNING = { "group", 15, true, "RAID_WARNING" },
	CHAT_MSG_INSTANCE_CHAT = { "group", 15, true, "INSTANCE_CHAT" },
	CHAT_MSG_INSTANCE_CHAT_LEADER = { "group", 15, true, "INSTANCE_CHAT_LEADER" },
	CHAT_MSG_GUILD = { "guild", 10, false, "GUILD" },
	CHAT_MSG_OFFICER = { "guild", 10, false, "OFFICER" },
	CHAT_MSG_SAY = { "say", 8, false, "SAY" },
	CHAT_MSG_YELL = { "say", 8, false, "YELL" },
	CHAT_MSG_SKILL = { "skill", 8, false, "SKILL" },
}

local function GuidHex(guid)
	guid = Plain(guid, "string")
	if not (guid and GetPlayerInfoByGUID) then return nil end
	local ok, _, cls = pcall(GetPlayerInfoByGUID, guid)
	return ok and ClassHex(Plain(cls, "string")) or nil
end

local function IsMe(sender)
	local s = Plain(sender, "string")
	if not s then return false end
	local me = UnitName("player")
	local full = NS.FullName and NS.FullName("player")
	return s == me or (full and s == full) or (Ambiguate and (Ambiguate(s, "short") == me or Ambiguate(s, "short") == full)) or false
end

local function Format(info, msg, sender, guid)
	if info[1] == "skill" then return Plain(msg, "string") end
	local name = sender
	local plain = Plain(sender, "string")
	if plain then
		name = Ambiguate and Ambiguate(plain, "short") or plain
		local hex = GuidHex(guid)
		if hex then name = hex .. name .. "|r" end
	end
	local fmt = rawget(_G, "CHAT_" .. info[4] .. "_GET")
	local ok, head = pcall(string.format, type(fmt) == "string" and fmt or "%s: ", name)
	if not ok then
		ok, head = pcall(function() return name .. ": " end)
		if not ok then return nil end
	end
	local ok2, text = pcall(function() return head .. msg end)
	return ok2 and text or nil
end

local function Allowed(info)
	local d = D()
	local kind = info[1]
	if kind == "group" and not d.peekGroup then return false end
	if kind == "guild" and not d.peekGuild then return false end
	if kind == "say" and not d.peekSay then return false end
	if kind == "skill" and d.peekSkill == false then return false end
	if InCombat() then
		if d.combat == "none" then return false end
		if d.combat ~= "all" and not info[3] then return false end
	end
	return true
end

-- subiu perícia em combate (armas, defesa: sobem batendo): guarda e mostra quando a
-- luta acabar, a última de cada uma ("Machados 120" e "Machados 121" -> só a 121)
CH.skillQ = {}
function CH.QueueSkill(text)
	local key = text:gsub("%d+", "#")
	for i, e in ipairs(CH.skillQ) do
		if e.key == key then table.remove(CH.skillQ, i) break end
	end
	CH.skillQ[#CH.skillQ + 1] = { key = key, text = text }
end
function CH.FlushSkills()
	local q = CH.skillQ
	CH.skillQ = {}
	if open or #q == 0 then return end
	local ct = ChatTypeInfo and ChatTypeInfo.SKILL
	for _, e in ipairs(q) do PeekLine(e.text, ct and ct.r, ct and ct.g, ct and ct.b, 8) end
end

function CH.OnMessage(event, msg, sender, guid)
	local info = EVENTS[event]
	if not info or (info[1] ~= "skill" and IsMe(sender)) then return end
	if open then return end -- aberto: o próprio chat já mostra
	if info[1] == "skill" and D().peekSkill ~= false and D().combat ~= "all" and InCombat() then
		local text = Format(info, msg, sender, guid)
		if text then CH.QueueSkill(text) end
		return
	end
	if info[3] then
		unread = unread + 1
		if info[1] == "whisper" then unreadWhisper = unreadWhisper + 1 end
		PaintIcon()
	end
	if not Allowed(info) then return end
	local text = Format(info, msg, sender, guid)
	if not text then return end
	local ct = ChatTypeInfo and ChatTypeInfo[info[4]]
	PeekLine(text, ct and ct.r, ct and ct.g, ct and ct.b, info[2])
end

------------------------------------------------------------------------
-- Nomes de canal curtos: "[2. Comércio - Cidade]" -> "[C]"
------------------------------------------------------------------------
local SHORT = {
	geral = "G", general = "G",
	["comércio"] = "C", comercio = "C", trade = "C",
	["defesa local"] = "DL", defesalocal = "DL", localdefense = "DL", ["local defense"] = "DL",
	["negociação local"] = "NL", ["negociacao local"] = "NL", ["negociar (local)"] = "NL",
	["serviços"] = "S", servicos = "S", services = "S",
	procurandogrupo = "PG", ["procurando grupo"] = "PG", lookingforgroup = "PG", ["looking for group"] = "PG",
	mundo = "M", world = "M",
	recrutamento = "R", ["recrutamento de guilda"] = "R", guildrecruitment = "R", ["guild recruitment"] = "R",
}

-- minúsculas só nas letras sem acento (o "é" de Comércio fica como está)
local function Lower(s)
	return (s:gsub("[A-Z]", function(c) return string.char(c:byte() + 32) end))
end

local shortNameCache = {}
function CH.ShortName(s)
	local cached = shortNameCache[s]
	if cached ~= nil then return cached or nil end
	local base = s:match("^%d+%.%s*(.-)%s+%-%s+.+$") or s:match("^%d+%.%s*(.+)$")
	if not base or base == "" then shortNameCache[s] = false; return nil end
	local low = Lower(base)
	local res = SHORT[low] or SHORT[(low:gsub("%s", ""))] or base
	shortNameCache[s] = res
	return res
end

-- encurta o nome do canal só na hora de desenhar a linha (AddMessage), nunca no
-- evento CHAT_MSG_CHANNEL: o ChatFrame do jogo confere strlen(arg4) > strlen(canal)
-- e descartava a mensagem inteira se arg4 viesse encurtado para "G"/"C".
function CH.ShortenLine(text)
	if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return text end
	if not text:find("|Hchannel:", 1, true) then return text end
	local out = text:gsub("(|Hchannel:[^|]+|h)%[(.-)%](|h)", function(open, name, close)
		local short = CH.ShortName(name)
		return short and (open .. "[" .. short .. "]" .. close) or (open .. "[" .. name .. "]" .. close)
	end)
	if out == text then
		out = text:gsub("%[(|Hchannel:[^|]+|h)(.-)(|h)%]", function(open, name, close)
			local short = CH.ShortName(name)
			return short and ("[" .. open .. short .. close .. "]") or ("[" .. open .. name .. close .. "]")
		end)
	end
	return out
end

local shortHooked = setmetatable({}, { __mode = "k" })
function CH.HookShortChannels()
	local logFrame = rawget(_G, "ChatFrame2")
	for _, f in ipairs(ChatFrames()) do
		if f ~= logFrame and not shortHooked[f] and type(f.AddMessage) == "function" then
			shortHooked[f] = true
			-- Gancho depois da linha entrar, nunca trocar f.AddMessage: a função trocada
			-- contamina quem a chama, e o aviso de entrada nos campos de batalha
			-- (BattlegroundChatFilters) passava a dar um erro por quadro.
			hooksecurefunc(f, "AddMessage", function(self, text)
				if (issecretvalue and issecretvalue(text)) or type(text) ~= "string" then return end
				if not (active and D().shortChannels) then return end
				pcall(function()
					local short = CH.ShortenLine(text)
					if short == text then return end
					local e = self.historyBuffer:GetEntryAtIndex(1)
					local m = e and e.message
					if (issecretvalue and issecretvalue(m)) or m ~= text then return end
					e.message = short
				end)
			end)
		end
	end
end

local function FilterFns()
	local U = rawget(_G, "ChatFrameUtil")
	return (U and U.AddMessageEventFilter) or rawget(_G, "ChatFrame_AddMessageEventFilter"),
		(U and U.RemoveMessageEventFilter) or rawget(_G, "ChatFrame_RemoveMessageEventFilter")
end

------------------------------------------------------------------------
-- Amigo entrou / saiu (só Battle.net; ver SetFriendFilter). "flap": mostra o
-- primeiro; quem volta a entrar ou sair em menos de 15 minutos fica quieto.
-- Vale com ou sem o chat discreto (é função, não aparência).
------------------------------------------------------------------------
local FLAP_WINDOW = 15 * 60
local friendSeen = {}    -- amigo -> última vez que entrou/saiu
local friendDecided = {} -- linha do chat -> esconder? (o filtro roda uma vez por janela de chat)
local friendDecidedN = 0

-- um texto do jogo ("%s tirou %d (%d-%d)", "%2$s ...") vira um leitor que
-- devolve os pedaços na ordem dos números do texto
local function Compile(fmt)
	if type(fmt) ~= "string" or fmt == "" then return nil end
	local pat, order, n, i = "^", {}, 0, 1
	while i <= #fmt do
		local a, b, num, kind = fmt:find("^%%(%d)%$([sd])", i)
		if not a then a, b, kind = fmt:find("^%%([sd])", i) end
		if a then
			n = n + 1
			order[n] = tonumber(num) or n
			pat = pat .. (kind == "d" and "(%-?%d+)" or "(.-)")
			i = b + 1
		elseif fmt:sub(i, i + 1) == "%%" then
			pat = pat .. "%%"
			i = i + 2
		else
			pat = pat .. fmt:sub(i, i):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
			i = i + 1
		end
	end
	pat = pat .. "$"
	return function(msg)
		local caps = { msg:match(pat) }
		if #caps == 0 then return nil end
		local out = {}
		for k, v in ipairs(caps) do out[order[k] or k] = v end
		return out
	end
end
CH.Compile = Compile

local function FriendFilter(self, event, ...)
	local mode = NS.db and NS.db.chat and NS.db.chat.friendAlerts or "all"
	if mode == "all" then return false end
	local msg = Plain((select(1, ...)), "string")
	if not msg then return false end
	local key
	if msg ~= "FRIEND_ONLINE" and msg ~= "FRIEND_OFFLINE" then return false end
	key = Plain((select(13, ...)), "number") or Plain((select(2, ...)), "string")
	key = key and ("bn:" .. tostring(key))
	if not key then return false end
	local line = Plain((select(11, ...)), "number")
	if line and friendDecided[line] ~= nil then return friendDecided[line] end
	local hide = true
	if mode == "flap" then
		local now = GetTime()
		local last = friendSeen[key]
		hide = last ~= nil and (now - last) < FLAP_WINDOW
		friendSeen[key] = now
	end
	if line then
		if friendDecidedN > 200 then wipe(friendDecided); friendDecidedN = 0 end
		friendDecided[line] = hide
		friendDecidedN = friendDecidedN + 1
	end
	return hide
end
CH.FriendFilter = FriendFilter

local friendFilterOn = false
local function SetFriendFilter(on)
	if on == friendFilterOn then return end
	local add, remove = FilterFns()
	local fn = on and add or remove
	if not fn then return end
	-- NUNCA filtrar CHAT_MSG_SYSTEM: a lista de filtros desse evento nasceria contaminada, e o
	-- filtro do próprio jogo nos campos de batalha (BattlegroundChatFilters) a usa: dava um
	-- erro por quadro, 30 s depois de entrar. Tirar o filtro depois não limpa a lista.
	if pcall(fn, "CHAT_MSG_BN_INLINE_TOAST_ALERT", FriendFilter) then friendFilterOn = on end
end

------------------------------------------------------------------------
-- Aba "Rolagens": uma janela do chat do jogo só com o resultado de cada
-- rolagem de saque (quem levou em destaque, e o que cada um tirou) e os
-- /roll do grupo. A aba é do jogo: arrasta, muda a fonte, fecha.
------------------------------------------------------------------------
local STAR = "|TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:14:14:0:0|t"
local KIND_ICON = {
	need = "|TInterface\\Buttons\\UI-GroupLoot-Dice-Up:14:14:0:0|t",
	greed = "|TInterface\\Buttons\\UI-GroupLoot-Coin-Up:14:14:0:0|t",
	de = "|TInterface\\Buttons\\UI-GroupLoot-DE-Up:14:14:0:0|t",
	pass = "|TInterface\\Buttons\\UI-GroupLoot-Pass-Up:14:14:0:0|t",
}
local function KindName(k)
	return (k == "need" and L.CHAT_R_NEED) or (k == "greed" and L.CHAT_R_GREED) or (k == "tm" and L.CHAT_R_TM)
		or (k == "de" and L.CHAT_R_DE) or (k == "pass" and L.CHAT_R_PASS) or nil
end

local function Short(name) return type(name) == "string" and (name:match("^([^%-]+)") or name) or nil end
local function UnitClassOf(name)
	if not name then return nil end
	for _, u in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
		if UnitExists(u) and Short(UnitName(u)) == name then
			local _, cls = UnitClass(u)
			return cls
		end
	end
	if IsInRaid and IsInRaid() then
		for i = 1, 40 do
			local u = "raid" .. i
			if UnitExists(u) and Short(UnitName(u)) == name then
				local _, cls = UnitClass(u)
				return cls
			end
		end
	end
	return nil
end
local function Colored(name, class)
	local hex = ClassHex(class or UnitClassOf(name))
	return hex and (hex .. name .. "|r") or name
end

function CH.RollFrame()
	local info = rawget(_G, "GetChatWindowInfo")
	if not info then return nil end
	for i = 1, (NUM_CHAT_WINDOWS or 10) do
		local ok, name, _, _, _, _, _, shown, _, docked = pcall(info, i)
		if ok and (name == L.CHAT_ROLLS_TAB or NS.LocIs("CHAT_ROLLS_TAB", name)) and (shown or docked) then
			return _G["ChatFrame" .. i]
		end
	end
	return nil
end

local function CallOn(f, method, global)
	if f[method] then return pcall(f[method], f) end
	local g = rawget(_G, global)
	if g then return pcall(g, f) end
	return false
end

function CH.MakeRollTab()
	local f = CH.RollFrame()
	if f then return f end
	local openNew = rawget(_G, "FCF_OpenNewWindow")
	if not openNew then return nil end
	local ok, made = pcall(openNew, L.CHAT_ROLLS_TAB, true)
	f = (ok and type(made) == "table" and made) or CH.RollFrame()
	if not f then return nil end
	-- só o que a Engenhoca escreve: nada de canais nem mensagens do jogo
	CallOn(f, "RemoveAllMessageGroups", "ChatFrame_RemoveAllMessageGroups")
	CallOn(f, "RemoveAllChannels", "ChatFrame_RemoveAllChannels")
	D().rollMade = true
	return f
end

function CH.CloseRollTab()
	local f = CH.RollFrame()
	local close = rawget(_G, "FCF_Close")
	if f and close then pcall(close, f) end
end

local function RollOut(text, r, g, b)
	local f = CH.RollFrame()
	if f then pcall(f.AddMessage, f, text, r or 1, g or 1, b or 1) end
end

-- uma rolagem de saque terminou: rolls = { {who, class, roll, kind, win}... }
local posted = {} -- item -> quando foi escrito (não escreve o mesmo duas vezes)
-- ordem de quem vence: necessidade > transmog > ganância/desencantar
local KIND_PRIO = { need = 3, tm = 2, greed = 1, de = 1 }

-- o item, e embaixo um nome por linha, do menor para o maior; quem levou
-- por último, em destaque (quem passou fica numa linha só, em cima)
function CH.PostRoll(link, rolls, winner, winClass)
	if not link then return end
	local now = GetTime()
	if posted[link] and now - posted[link] < 20 then return end
	posted[link] = now
	local me = Short((NS.FullName and NS.FullName("player")) or UnitName("player"))
	local wr
	for _, r in ipairs(rolls or {}) do if r.win or (winner and r.who == winner) then wr = r end end
	winner = winner or (wr and wr.who)
	RollOut(KIND_ICON.need .. " " .. link)
	local passed, rolled = {}, {}
	for _, r in ipairs(rolls or {}) do
		if r ~= wr and r.who ~= winner then
			if r.roll then rolled[#rolled + 1] = r else passed[#passed + 1] = Colored(r.who, r.class) end
		end
	end
	if #passed > 0 then
		RollOut("      |cff808080" .. string.format(L.CHAT_R_PASSED_LIST, table.concat(passed, "|cff808080, |r")) .. "|r")
	end
	table.sort(rolled, function(a, b)
		local pa, pb = KIND_PRIO[a.kind or ""] or 0, KIND_PRIO[b.kind or ""] or 0
		if pa ~= pb then return pa < pb end
		return (a.roll or 0) < (b.roll or 0)
	end)
	for _, r in ipairs(rolled) do
		local k = KindName(r.kind)
		RollOut("      " .. (KIND_ICON[r.kind or ""] or "") .. " " .. Colored(r.who, r.class) .. "  |cffffffff" .. r.roll .. "|r"
			.. (k and ("  |cff808080" .. k .. "|r") or ""), 0.8, 0.8, 0.8)
	end
	local line
	if winner then
		local who = winner == me and ("|cffffd100" .. L.CHAT_R_YOU .. "|r") or Colored(winner, winClass or (wr and wr.class))
		local k = wr and KindName(wr.kind)
		line = "   " .. STAR .. " " .. who .. ((wr and wr.roll) and ("  |cffffffff" .. wr.roll .. "|r") or "")
			.. (k and ("  |cffa0a0a0" .. k .. "|r") or "") .. "  |cffffd100" .. L.CHAT_R_TOOK .. "|r"
	else
		line = "   |cff808080" .. L.CHAT_R_ALLPASS .. "|r"
	end
	RollOut(line)
	-- chat fechado: quem ganhou aparece um pouco, como as mensagens do grupo
	if active and not open and D().rollPeek and winner then
		local who = winner == me and L.CHAT_R_YOU or Colored(winner, winClass or (wr and wr.class))
		PeekLine(STAR .. " " .. string.format(L.CHAT_R_WON, who, link), 1, 1, 1, 15)
	end
end

-- histórico de saque do jogo (o jeito completo: todos que rolaram)
local ROLL_KIND = { [0] = "need", [1] = "need", [2] = "tm", [3] = "greed", [4] = "pass", [5] = "pass" }
function CH.OnRollDrop(encounterID, listID)
	local LH = rawget(_G, "C_LootHistory")
	if not (LH and LH.GetSortedInfoForDrop) then return end
	local ok, info = pcall(LH.GetSortedInfoForDrop, encounterID, listID)
	if not ok or type(info) ~= "table" then return end
	local link = Plain(info.itemHyperlink, "string")
	if not link then return end
	local rolls, winner, winClass = {}, nil, nil
	for _, r in ipairs(type(info.rollInfos) == "table" and info.rollInfos or {}) do
		local name = Short(Plain(r.playerName, "string"))
		if name then
			local e = { who = name, class = Plain(r.playerClass, "string"), roll = Plain(r.roll, "number"),
				kind = ROLL_KIND[Plain(r.state, "number") or -1], win = r.isWinner == true or nil }
			rolls[#rolls + 1] = e
			if e.win then winner, winClass = name, e.class end
		end
	end
	if type(info.winner) == "table" and not winner then
		winner = Short(Plain(info.winner.playerName, "string"))
		winClass = Plain(info.winner.playerClass, "string")
	end
	-- ainda rolando (o jogo avisa a cada um que rola): espera o fim
	local done = winner ~= nil or Plain(info.allPassed, "boolean") == true
	if not done then return end
	CH.PostRoll(link, rolls, winner, winClass)
end

-- pelo texto do chat (se o histórico de saque não vier): "Ana ganhou: [item]"
local lootReaders
local pending = {} -- item -> rolagens vistas no texto
local function LootReaders()
	if lootReaders then return lootReaders end
	lootReaders = {}
	local function Add(g, kind, f) local r = Compile(rawget(_G, g)); if r then lootReaders[#lootReaders + 1] = { r = r, kind = kind, f = f } end end
	-- (no texto do jogo: rolagem, item, nome)
	Add("LOOT_ROLL_ROLLED_NEED", "need", "rih")
	Add("LOOT_ROLL_ROLLED_NEED_ROLE_BONUS", "need", "rih")
	Add("LOOT_ROLL_ROLLED_GREED", "greed", "rih")
	Add("LOOT_ROLL_ROLLED_DE", "de", "rih")
	Add("LOOT_ROLL_ROLLED_TRANSMOG", "tm", "rih")
	Add("LOOT_ROLL_PASSED", "pass", "hi")
	Add("LOOT_ROLL_PASSED_AUTO", "pass", "hi")
	Add("LOOT_ROLL_PASSED_AUTO_FEMALE", "pass", "hi")
	Add("LOOT_ROLL_YOU_WON", "won", "i")
	Add("LOOT_ROLL_WON", "won", "hi")
	Add("LOOT_ROLL_ALL_PASSED", "allpass", "i")
	return lootReaders
end

-- nome sem link nem colchetes ("|Hplayer:Ana-X|h[Ana]|h" -> "Ana")
local function CleanName(v)
	v = v:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("[%[%]]", "")
	return Short(v)
end

function CH.OnLootText(msg)
	msg = Plain(msg, "string")
	if not msg then return end
	for _, lr in ipairs(LootReaders()) do
		local got = lr.r(msg)
		if got then
			-- cada pedaço pelo que ele é (neste cliente a frase começa com um
			-- número do histórico de saque: "|HlootHistory:123|h[Saque]|h: ...")
			local who, item, nums, texts = nil, nil, {}, {}
			local keys = {}
			for k in pairs(got) do keys[#keys + 1] = k end
			table.sort(keys)
			for _, k in ipairs(keys) do
				local v = got[k]
				if type(v) == "string" and v:find("|Hitem:", 1, true) then item = v
				elseif tonumber(v) then nums[#nums + 1] = tonumber(v)
				elseif type(v) == "string" and v ~= "" then texts[#texts + 1] = v end
			end
			-- sem link de item (texto simples): o que tem colchetes é o item
			if not item then
				for i, t in ipairs(texts) do
					if t:find("^%[") or t:find("^|c") then item = t; table.remove(texts, i) break end
				end
			end
			who = texts[1] and CleanName(texts[1]) or nil
			if not item then return end
			if lr.kind == "won" or lr.kind == "allpass" then
				local w = lr.kind == "won" and (who or Short((NS.FullName and NS.FullName("player")) or UnitName("player"))) or nil
				local list = pending[item] or {}
				pending[item] = nil
				for _, r in ipairs(list) do if r.who == w then r.win = true end end
				-- o histórico do jogo costuma chegar junto: dá a vez a ele
				C_Timer.After(1.5, function() CH.PostRoll(item, list, w) end)
			elseif who then
				local list = pending[item] or {}
				pending[item] = list
				local roll = lr.kind ~= "pass" and nums[#nums] or nil
				list[#list + 1] = { who = who, roll = roll, kind = lr.kind }
			end
			return
		end
	end
end

-- /roll do grupo: "Ana tirou 87 (1-100)"
local rollReader
function CH.OnSystem(msg)
	msg = Plain(msg, "string")
	if not msg then return end
	rollReader = rollReader or Compile(rawget(_G, "RANDOM_ROLL_RESULT")) or false
	if not rollReader then return end
	local got = rollReader(msg)
	if not got then return end
	local who, roll, lo, hi = Short(got[1]), got[2], got[3], got[4]
	if not who then return end
	if not (IsInGroup and IsInGroup()) and who ~= Short((NS.FullName and NS.FullName("player")) or UnitName("player")) then return end
	RollOut(KIND_ICON.need .. " " .. string.format(L.CHAT_R_ROLL, Colored(who), roll, lo, hi), 0.85, 0.85, 0.85)
end

------------------------------------------------------------------------
-- Termos do jogo: siglas e gírias do chat (LFM, WTS, OOM, BoE, MC...)
-- ficam num azul claro; passar o mouse mostra o que querem dizer.
-- (Tradução de verdade não dá: addon não tem internet e este cliente não
-- tem serviço de tradução. Para frases inteiras: "Copiar mensagens".)
------------------------------------------------------------------------
NS.DEFAULTS.chat.terms = true
-- sigla -> explicação: o texto fica no Locale (CHAT_TM_<sigla>); as repetidas usam o de outra
local TERM_KEY = { GRATS = "GZ", GRATZ = "GZ", PLZ = "PLS", NUB = "NOOB", SUMMON = "SUM", RES = "REZ", ULD = "ULDA" }
for k in ("LFM LFG LF LF1M LF2M LF3M WTS WTB WTT PST W INC OOM AFK BRB OMW GG GZ GRATS GRATZ TY THX TYVM NP GL HF WB CYA"
	.. " NVM IDK IMO PLS PLZ SRY OFC PPL RDY LOL LMAO NOOB NUB DPS HEALER HEAL TANK CC AOE DOT HOT CD PROC BUFF DEBUFF"
	.. " NERF AGGRO PULL WIPE ADDS MOB MOBS NINJA MS OS BOE BOP HC ILVL MATS ENCH PORT SUM SUMMON HS REZ RES CR MC BWL"
	.. " ZG AQ AQ20 AQ40 NAXX ONY UBRS LBRS BRD STRAT SCHOLO DM RFC WC SFK BFD SM RFK RFD ULDA ULD ZF MARA ST GY VC HFQ"
	.. " XP REP GS AH BG PVP PVE MT OT OOR LOS KOS"
	):gmatch("%S+") do TERM_KEY[k] = TERM_KEY[k] or k end
local TERMS = setmetatable({}, { __index = function(_, k)
	local s = TERM_KEY[k]
	return s and L["CHAT_TM_" .. s] or nil
end })
CH.TERMS = TERMS

local TERM_COLOR = "|cff9fd3ff"
local MAX_TERMS = 4
-- marca os termos numa mensagem (pula o que já é link: itens, nomes...)
function CH.MarkTerms(msg)
	if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) or msg == "" then return nil end
	local out, n, pos, changed = {}, 0, 1, false
	local seen = {}
	local function Plain(seg)
		return (seg:gsub("%f[%w]([%w][%w']*)%f[^%w']", function(word)
			if n >= MAX_TERMS then return nil end
			local key = word:upper()
			if not TERMS[key] or seen[key] then return nil end
			-- palavras comuns só em maiúsculas (ex.: "w", "st", "dm" no meio de frase não)
			if #word <= 2 and word ~= key then return nil end
			seen[key], n, changed = true, n + 1, true
			return TERM_COLOR .. "|Haddon:engenhoca:term:" .. key .. "|h" .. word .. "|h|r"
		end))
	end
	while pos <= #msg do
		local a, b = msg:find("|H.-|h.-|h", pos)
		if not a then
			out[#out + 1] = Plain(msg:sub(pos))
			break
		end
		if a > pos then out[#out + 1] = Plain(msg:sub(pos, a - 1)) end
		out[#out + 1] = msg:sub(a, b)
		pos = b + 1
	end
	return changed and table.concat(out) or nil
end

local filterCache, filterCacheN = {}, 0
local function TermsFilter(self, event, msg, ...)
	local d = NS.db and NS.db.chat
	if not d or CH.TioUILoaded() then return false end
	if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return false end
	local lineID = select(10, ...)
	local cid = (type(lineID) == "number" and not (issecretvalue and issecretvalue(lineID))) and lineID or nil
	if cid and filterCache[cid] ~= nil then
		local cached = filterCache[cid]
		if cached == false then return false end
		return false, cached, ...
	end
	-- caderno do chat (sem o nome de quem escreveu)
	if d.notebook and NS.Lang then
		local me = event == "CHAT_MSG_WHISPER_INFORM" or IsMe((select(1, ...)))
		pcall(NS.Lang.Record, event, msg, lineID, me, (select(3, ...)))
	end
	-- outra língua: a frase toda vira um link invisível (mesma cor; passar o
	-- mouse em qualquer palavra mostra a tradução) e a etiqueta [EN]/[ES] no
	-- fim. Não nas suas mensagens.
	local out = msg
	if d.gloss and NS.Lang and event ~= "CHAT_MSG_WHISPER_INFORM" and not IsMe((select(1, ...))) then
		local ok, tag = pcall(NS.Lang.Tag, msg, lineID)
		local id = ok and type(tag) == "string" and tag:match("addon:engenhoca:tr:([^|]+)|h")
		if id then
			local okW, wrapped = pcall(CH.WrapTranslate, msg, id)
			out = (okW and wrapped or msg) .. tag
		end
	end
	if out == msg and d.terms then
		local ok, marked = pcall(CH.MarkTerms, msg)
		if ok and marked then out = marked end
	end
	if cid then
		filterCacheN = filterCacheN + 1
		if filterCacheN > 128 then filterCache, filterCacheN = {}, 1 end
		filterCache[cid] = (out ~= msg) and out or false
	end
	if out ~= msg then return false, out, ... end
	return false
end
CH.TermsFilter = TermsFilter

-- os pedaços de texto (fora de links de item, nome...) viram o link da
-- tradução, sem cor própria: o texto continua com a cor do canal
function CH.WrapTranslate(msg, id)
	local open = "|Haddon:engenhoca:tr:" .. id .. "|h"
	local out, pos = {}, 1
	local function Wrap(seg)
		if seg:find("%S") then return open .. seg .. "|h" end
		return seg
	end
	while pos <= #msg do
		local a, b = msg:find("|H.-|h.-|h", pos)
		if not a then
			out[#out + 1] = Wrap(msg:sub(pos))
			break
		end
		-- a cor do link de item começa antes do |H: fica fora do pedaço
		local cs = a
		local pre = msg:sub(pos, a - 1)
		local c = pre:match("()|c%x%x%x%x%x%x%x%x$")
		if c then cs = pos + c - 1 end
		local e = b
		if msg:sub(b + 1, b + 2) == "|r" then e = b + 2 end
		if cs > pos then out[#out + 1] = Wrap(msg:sub(pos, cs - 1)) end
		out[#out + 1] = msg:sub(cs, e)
		pos = e + 1
	end
	return table.concat(out)
end

local TERM_EVENTS = { "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
	"CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
	"CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER",
	"CHAT_MSG_CHANNEL" }
local termsOn = false
local function SetTermsFilter(on)
	if on == termsOn then return end
	local add, remove = FilterFns()
	local fn = on and add or remove
	if not fn then return end
	for _, e in ipairs(TERM_EVENTS) do pcall(fn, e, TermsFilter) end
	termsOn = on
end
CH.SetTermsFilter = SetTermsFilter

-- a dica do termo (passar o mouse no chat; clicar mostra também)
local function TermFromLink(link)
	return type(link) == "string" and link:match("^addon:engenhoca:term:(.+)$") or nil
end
function CH.TermTip(owner, link)
	local key = TermFromLink(link)
	if not key or not TERMS[key] then return false end
	if NS.Lang and NS.Lang.TipAtCursor then NS.Lang.TipAtCursor(owner) else GameTooltip:SetOwner(owner, "ANCHOR_CURSOR") end
	GameTooltip:SetText(key, 0.62, 0.83, 1)
	GameTooltip:AddLine(TERMS[key], 1, 1, 1, true)
	GameTooltip:AddLine(L.CHAT_TERM_HINT, 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
	return true
end
local hookedTip = setmetatable({}, { __mode = "k" })
function CH.HookTermTips()
	for _, f in ipairs(ChatFrames()) do
		if not hookedTip[f] and f.HookScript then
			hookedTip[f] = true
			f:HookScript("OnHyperlinkEnter", function(self, link)
				local ok, shown = pcall(CH.TermTip, self, link)
				if not (ok and shown) and NS.Lang then pcall(NS.Lang.Tip, self, link) end
			end)
			f:HookScript("OnHyperlinkLeave", function(self, link)
				if TermFromLink(link) or (type(link) == "string" and link:find("^addon:engenhoca:tr:")) then GameTooltip:Hide() end
			end)
		end
	end
	-- clique num termo: o jogo manda links "addon:" para quem pediu (sem erro)
	local ER = rawget(_G, "EventRegistry")
	if ER and ER.RegisterCallback and not CH.refHooked then
		CH.refHooked = true
		pcall(ER.RegisterCallback, ER, "SetItemRef", function(_, link)
			local key = TermFromLink(link)
			if key and TERMS[key] then NS.Print(TERM_COLOR .. key .. "|r: " .. TERMS[key]) end
			-- clique no [EN]/[ES]: escreve o sentido no chat
			local id = type(link) == "string" and link:match("^addon:engenhoca:tr:(.+)$")
			local e = id and NS.Lang and NS.Lang.Store()[tonumber(id) or id]
			if e then
				local ok, sentence = pcall(NS.Lang.Meaning, e.m, e.l)
				if ok and sentence then NS.Print("|cff7fb2ff[" .. e.l:upper() .. "]|r " .. sentence) end
			end
		end, CH)
	end
end

------------------------------------------------------------------------
-- Lugar do chat (único dono de ChatFrame1: "Mover peças na tela", arraste
-- manual e modelos de HUD). Guarda separado por modelo de HUD em
-- NS.db.chat.themePos[th] (e NS.db.chat.pos no "Padrão do jogo").
-- Anti-loop: só move se estiver fora de 1,5 px do alvo e coalesce timers.
------------------------------------------------------------------------
local chatBusy, chatHooked, chatDragging, chatQueued, placedByTheme = false, false, false, false, false
local origChatClamp = nil

local function ChatThemeKey()
	if NS.Orbs and NS.Orbs.ActiveTheme then
		local th = NS.Orbs.ActiveTheme()
		if th and th ~= "off" then return th end
	end
	return "off"
end

local function TargetChatPos(th)
	local d = D()
	if th ~= "off" then
		local tp = type(d.themePos) == "table" and d.themePos[th] or nil
		if type(tp) == "table" and tonumber(tp.x) and tonumber(tp.y) then
			return tonumber(tp.x), tonumber(tp.y), true
		end
		if NS.Orbs and NS.Orbs.ChatDefaultPos then
			local dx, dy = NS.Orbs.ChatDefaultPos()
			if dx and dy then return dx, dy, false end
		end
		return nil, nil, false
	end
	local p = d.pos
	if type(p) == "table" and tonumber(p.x) and tonumber(p.y) then
		return tonumber(p.x), tonumber(p.y), true
	end
	return nil, nil, false
end

local function SaveChatPos(th, x, y)
	local d = D()
	if th ~= "off" then
		if type(d.themePos) ~= "table" then d.themePos = {} end
		d.themePos[th] = { x = x, y = y }
	else
		d.pos = { x = x, y = y }
	end
end

local function QueuePlaceChat()
	if chatBusy or chatDragging or chatQueued or not (NS.db and NS.db.chat) then return end
	local tx, ty = TargetChatPos(ChatThemeKey())
	if not (tx and ty) then return end
	if C_Timer and C_Timer.After then
		chatQueued = true
		C_Timer.After(0, function()
			chatQueued = false
			CH.PlaceChat()
		end)
	else
		CH.PlaceChat()
	end
end

function CH.PlaceChat()
	local cf = rawget(_G, "ChatFrame1")
	if not cf or chatBusy or chatDragging or not (NS.db and NS.db.chat) then return end
	if not chatHooked and hooksecurefunc then
		chatHooked = true
		if cf.StartMoving then
			hooksecurefunc(cf, "StartMoving", function() chatDragging = true end)
		end
		if cf.StopMovingOrSizing then
			hooksecurefunc(cf, "StopMovingOrSizing", function(self)
				-- o jogo também chama isto ao redimensionar e ao arrumar o chat:
				-- só grava quando você arrastou de verdade
				local dragged = chatDragging
				chatDragging = false
				if not dragged or chatBusy or not (NS.db and NS.db.chat) then return end
				local l, b = self.GetLeft and self:GetLeft(), self.GetBottom and self:GetBottom()
				if l and b then
					local k = (self:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
					SaveChatPos(ChatThemeKey(), math.floor(l * k + 0.5), math.floor(b * k + 0.5))
				end
			end)
		end
		hooksecurefunc(cf, "SetPoint", QueuePlaceChat)
		for _, fn in ipairs({ "FCF_RestorePositionAndDimensions", "FCF_UpdateDockPosition", "FCF_DockUpdate" }) do
			if rawget(_G, fn) then hooksecurefunc(fn, QueuePlaceChat) end
		end
	end
	-- 1.0.17: posições gravadas sem você arrastar (o jogo arrumando o chat) tiravam
	-- o chat do canto de baixo nos Modelos; limpa uma vez
	if not D().themePosFix then
		D().themePosFix = true
		D().themePos = nil
	end
	local th = ChatThemeKey()
	local tx, ty = TargetChatPos(th)
	if not (tx and ty) then
		if origChatClamp and cf.SetClampRectInsets then
			pcall(cf.SetClampRectInsets, cf, origChatClamp[1], origChatClamp[2], origChatClamp[3], origChatClamp[4])
			origChatClamp = nil
		end
		if placedByTheme then
			placedByTheme = false
			chatBusy = true
			if cf.ApplySystemAnchor then pcall(cf.ApplySystemAnchor, cf)
			elseif rawget(_G, "FCF_RestorePositionAndDimensions") then pcall(FCF_RestorePositionAndDimensions, cf) end
			chatBusy = false
		end
		return
	end
	if ty < 80 then
		if not origChatClamp and cf.GetClampRectInsets then
			local ok, l, r, t, b = pcall(cf.GetClampRectInsets, cf)
			if ok and l then origChatClamp = { l, r, t, b } end
		end
		if cf.SetClampRectInsets then pcall(cf.SetClampRectInsets, cf, -6, 6, 30, -36) end
	end
	local k = (cf:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
	if k <= 0 then k = 1 end
	local curL, curB = cf.GetLeft and cf:GetLeft(), cf.GetBottom and cf:GetBottom()
	if curL and curB and math.abs(curL * k - tx) < 1.5 and math.abs(curB * k - ty) < 1.5 then
		placedByTheme = (th ~= "off")
		return
	end
	chatBusy = true
	pcall(function()
		if cf.SetUserPlaced then cf:SetUserPlaced(true) end
		cf:ClearAllPoints()
		cf:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", tx / k, ty / k)
	end)
	chatBusy = false
	placedByTheme = (th ~= "off")
end

function CH.ResetThemePos(th)
	if not (NS.db and NS.db.chat) then return end
	th = th or ChatThemeKey()
	local d = D()
	if th ~= "off" then
		if type(d.themePos) == "table" then d.themePos[th] = nil end
		CH.PlaceChat()
	else
		d.pos = nil
		local cf = rawget(_G, "ChatFrame1")
		if not cf then return end
		if origChatClamp and cf.SetClampRectInsets then
			pcall(cf.SetClampRectInsets, cf, origChatClamp[1], origChatClamp[2], origChatClamp[3], origChatClamp[4])
			origChatClamp = nil
		end
		chatBusy = true
		if cf.ApplySystemAnchor then pcall(cf.ApplySystemAnchor, cf)
		elseif rawget(_G, "FCF_RestorePositionAndDimensions") then pcall(FCF_RestorePositionAndDimensions, cf) end
		chatBusy = false
	end
end
do
	local ev2 = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "UPDATE_CHAT_WINDOWS", "EDIT_MODE_LAYOUTS_UPDATED" }) do
		pcall(ev2.RegisterEvent, ev2, e)
	end
	ev2:SetScript("OnEvent", function()
		if C_Timer and C_Timer.After then C_Timer.After(0.5, CH.PlaceChat) else CH.PlaceChat() end
	end)
end
if NS.Movers then
	NS.Movers.Register({
		key = "chat", name = L.MV_CHAT, order = 91,
		active = function() return rawget(_G, "ChatFrame1") ~= nil end,
		frame = function() return rawget(_G, "ChatFrame1") end,
		set = function(x, y)
			local cf = rawget(_G, "ChatFrame1")
			if not cf then return end
			local k = (cf:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
			local w, h = (cf:GetWidth() or 0) * k, (cf:GetHeight() or 0) * k
			local uw, uh = UIParent:GetWidth() or 1366, UIParent:GetHeight() or 768
			SaveChatPos(ChatThemeKey(), math.floor(x + uw / 2 - w / 2 + 0.5), math.floor(y + uh / 2 - h / 2 + 0.5))
			CH.PlaceChat()
		end,
		reset = function()
			CH.ResetThemePos(ChatThemeKey())
		end,
	})
end

------------------------------------------------------------------------
-- Copiar mensagens: as últimas linhas da aba escolhida, num texto que dá
-- para selecionar e copiar (Ctrl+C) e colar num tradutor fora do jogo
------------------------------------------------------------------------
local copyWin
function CH.CopyText(frame, max)
	frame = frame or SelectedChat() or Anchor()
	local lines = {}
	if not (frame and frame.GetNumMessages and frame.GetMessageInfo) then return "" end
	local okN, n = pcall(frame.GetNumMessages, frame)
	n = okN and type(n) == "number" and n or 0
	for i = math.max(1, n - (max or 60) + 1), n do
		local ok, text = pcall(frame.GetMessageInfo, frame, i)
		if ok and type(text) == "string" and not (issecretvalue and issecretvalue(text)) then
			-- tira cores, ícones e links (fica só o texto)
			text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", "")
			lines[#lines + 1] = text
		end
	end
	return table.concat(lines, "\n")
end

function CH.OpenCopy()
	if not copyWin then
		copyWin = CreateFrame("Frame", "EngenhocaChatCopy", UIParent)
		copyWin:SetSize(560, 360)
		copyWin:SetPoint("CENTER")
		copyWin:SetFrameStrata("DIALOG")
		copyWin:SetMovable(true)
		copyWin:EnableMouse(true)
		copyWin:RegisterForDrag("LeftButton")
		copyWin:SetScript("OnDragStart", copyWin.StartMoving)
		copyWin:SetScript("OnDragStop", copyWin.StopMovingOrSizing)
		copyWin:SetClampedToScreen(true)
		UI.Box(copyWin, C.line, { 0.05, 0.045, 0.04, 0.97 })
		UI.Shadow(copyWin)
		if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EngenhocaChatCopy") end
		local t = UI.Label(copyWin, L.CHAT_COPY_TITLE, "GameFontNormalLarge", C.gold)
		t:SetPoint("TOPLEFT", 14, -12)
		local h = UI.Label(copyWin, L.CHAT_COPY_HINT, "GameFontHighlightSmall", C.muted)
		h:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -3)
		h:SetPoint("RIGHT", copyWin, "RIGHT", -40, 0)
		local close = UI.CloseButton(copyWin, 22)
		close:SetPoint("TOPRIGHT", -8, -8)
		close:SetScript("OnClick", function() copyWin:Hide() end)
		local sf = CreateFrame("ScrollFrame", nil, copyWin, "UIPanelScrollFrameTemplate")
		sf:SetPoint("TOPLEFT", 14, -56)
		sf:SetPoint("BOTTOMRIGHT", -32, 14)
		local bg = CreateFrame("Frame", nil, copyWin)
		bg:SetPoint("TOPLEFT", sf, "TOPLEFT", -4, 4)
		bg:SetPoint("BOTTOMRIGHT", sf, "BOTTOMRIGHT", 4, -4)
		bg:SetFrameLevel(math.max(0, (sf:GetFrameLevel() or 1) - 1))
		UI.Box(bg, C.line, C.inset)
		local eb = CreateFrame("EditBox", nil, sf)
		eb:SetMultiLine(true)
		eb:SetAutoFocus(false)
		eb:SetFontObject("ChatFontNormal")
		eb:SetWidth(500)
		eb:SetScript("OnEscapePressed", function() copyWin:Hide() end)
		sf:SetScrollChild(eb)
		copyWin.eb, copyWin.sf = eb, sf
	end
	local text = CH.CopyText()
	copyWin.eb:SetText(text ~= "" and text or L.CHAT_COPY_EMPTY)
	copyWin:Show()
	copyWin.eb:SetFocus()
	copyWin.eb:HighlightText()
	if C_Timer and C_Timer.After then
		C_Timer.After(0, function() pcall(copyWin.sf.SetVerticalScroll, copyWin.sf, copyWin.sf:GetVerticalScrollRange() or 0) end)
	end
end
NS.Slash = NS.Slash or {}
NS.Slash["copiar"] = function() CH.OpenCopy() end

------------------------------------------------------------------------
-- Ligar / desligar
------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:SetScript("OnEvent", function(_, event, msg, sender, a3, a4, a5, a6, a7, a8, a9, a10, a11, guid)
	if not active then return end
	if event == "PLAYER_ENTERING_WORLD" then
		open = nil -- reaplica (telas de carregamento mexem no chat)
		return
	end
	if event == "PLAYER_REGEN_ENABLED" then
		pcall(CH.FlushSkills)
		return
	end
	pcall(CH.OnMessage, event, msg, sender, guid)
end)

local function Enable()
	if active then return end
	active = true
	CreateBackdrop()
	CreateIcon()
	CreatePeek()
	for e in pairs(EVENTS) do pcall(ev.RegisterEvent, ev, e) end
	ev:RegisterEvent("PLAYER_ENTERING_WORLD")
	pcall(ev.RegisterEvent, ev, "PLAYER_REGEN_ENABLED")
	CH.HookShortChannels()
	open, frameCount = nil, 0
	driver:Show()
end

local function Disable()
	if not active then return end
	active = false
	driver:Hide()
	ev:UnregisterAllEvents()
	Unstyle()
	for eb, pb in pairs(padBoxes) do
		pb.bg:Hide()
		PadBoxBack(eb)
		if pb.origStrata and eb.SetFrameStrata then
			pcall(eb.SetFrameStrata, eb, pb.origStrata)
			pb.origStrata = nil
		end
	end
	-- tudo de volta como o jogo deixa
	for obj in pairs(want) do want[obj] = nil end
	for _, f in ipairs(ChatFrames()) do
		f:SetAlpha(1)
		if f.SetFading and fadingWas[f] ~= nil then f:SetFading(fadingWas[f]) end
		for _, s in ipairs({ "Tab", "EditBox", "ButtonFrame" }) do
			local p = Part(f, s)
			if p then p:SetAlpha(1) end
		end
		if rawget(f, "ScrollBar") then f.ScrollBar:SetAlpha(1) end
		if rawget(f, "ScrollToBottomButton") then f.ScrollToBottomButton:SetAlpha(1) end
	end
	for _, n in ipairs(EXTRA) do
		local obj = rawget(_G, n)
		if obj then obj:SetAlpha(1) end
	end
	ShowHidden()
	if backdrop then backdrop:Hide() end
	if icon then icon:Hide() end
	if peek then peek:Hide() end
	ClearPeek()
	open = nil
end

function CH.IsActive() return active end

-- aplica as opções (chamado ao entrar e a cada mudança na página)
function CH.Apply()
	if not NS.db then return end
	local d = D()
	-- 1.93.1: os botões do jogo (menu, canais...) voltam a aparecer com o chat aberto
	if not d.buttonsV1 then d.buttonsV1 = true; d.hideButtons = false end
	local blocked = CH.TioUILoaded()
	SetFriendFilter(not blocked and d.friendAlerts ~= "all")
	local lang = (d.terms or d.gloss or d.notebook) and true or false
	SetTermsFilter(not blocked and lang)
	if lang and not blocked then pcall(CH.HookTermTips) end
	if NS.Lang then pcall(NS.Lang.HookEditBoxes) end
	if d.on and not blocked then
		Enable()
		if not d.hideButtons then ShowHidden() end
		if not d.backdrop then Unstyle() end
		ApplyState(open and true or false)
	else
		Disable()
	end
end

do
	local f = CreateFrame("Frame")
	for _, e in ipairs({ "PLAYER_LOGIN", "LOOT_HISTORY_UPDATE_DROP", "CHAT_MSG_LOOT", "CHAT_MSG_SYSTEM" }) do
		pcall(f.RegisterEvent, f, e)
	end
	f:SetScript("OnEvent", function(_, event, a, b)
		if not NS.db then return end
		if event == "PLAYER_LOGIN" then
			pcall(CH.Apply)
			-- a aba Rolagens nasce uma vez; se a pessoa fechar, fica fechada
			-- (as janelas do chat só ficam prontas um pouco depois de entrar)
			C_Timer.After(3, function()
				local d = D()
				if d.rollTab and not d.rollMade and not InCombat() then pcall(CH.MakeRollTab) end
			end)
		elseif event == "LOOT_HISTORY_UPDATE_DROP" then
			pcall(CH.OnRollDrop, a, b)
		elseif event == "CHAT_MSG_LOOT" then
			pcall(CH.OnLootText, a)
		elseif event == "CHAT_MSG_SYSTEM" then
			pcall(CH.OnSystem, a)
		end
	end)
end

NS.Slash = NS.Slash or {}
NS.Slash["chat"] = function() NS.ToggleMenu("chat") end

------------------------------------------------------------------------
-- Página "Chat"
------------------------------------------------------------------------
local PARTY = { 0.67, 0.67, 1 }
local TermsPreview

-- 1: os três estados (parado, mensagem nova, aberto), em ciclo
local function DiscreetPreview(card)
	local p = UI.Preview(card)
	local area = CreateFrame("Frame", nil, p)
	area:SetPoint("TOPLEFT", 10, -24)
	area:SetPoint("BOTTOMRIGHT", -10, 30)
	-- aberto: fundo, faixa das abas e caixa de digitar
	local openBox = CreateFrame("Frame", nil, area)
	openBox:SetAllPoints()
	UI.Box(openBox, C.dim, A(C.bgBot, 0.95))
	local band = UI.Tex(openBox, "ARTWORK", C.inset)
	band:SetPoint("TOPLEFT", 1, -1)
	band:SetPoint("TOPRIGHT", -1, -1)
	band:SetHeight(16)
	local tab1 = UI.Label(openBox, L.CHAT_PV_TAB1, "GameFontNormalSmall", C.gold)
	tab1:SetPoint("TOPLEFT", 8, -3)
	local tabLine = UI.Tex(openBox, "OVERLAY", C.gold)
	tabLine:SetHeight(2)
	tabLine:SetPoint("TOPLEFT", tab1, "BOTTOMLEFT", -3, -1)
	tabLine:SetPoint("TOPRIGHT", tab1, "BOTTOMRIGHT", 3, -1)
	local tab2 = UI.Label(openBox, L.CHAT_ROLLS_TAB, "GameFontHighlightSmall", C.muted)
	tab2:SetPoint("LEFT", tab1, "RIGHT", 14, 0)
	local edit = CreateFrame("Frame", nil, openBox)
	edit:SetPoint("BOTTOMLEFT", 4, 4)
	edit:SetPoint("BOTTOMRIGHT", -4, 4)
	edit:SetHeight(16)
	UI.Box(edit, C.gold, C.inset)
	local cursor = UI.Label(edit, "|", "GameFontHighlightSmall", C.white)
	cursor:SetPoint("LEFT", 5, 0)
	local olines = {}
	local SAMPLE = {
		{ L.CHAT_PV_GENERAL, { 1, 0.75, 0.75 } },
		{ L.CHAT_PV_GUILD, { 0.25, 1, 0.25 } },
		{ L.CHAT_PV_PARTY, PARTY },
	}
	for i, s in ipairs(SAMPLE) do
		local fs = UI.Label(openBox, s[1], "GameFontHighlightSmall", s[2])
		fs:SetPoint("TOPLEFT", 6, -22 - (i - 1) * 14)
		fs:SetPoint("RIGHT", openBox, "RIGHT", -6, 0)
		fs:SetWordWrap(false)
		olines[i] = fs
	end
	-- parado: o ícone com o número
	local ic = CreateFrame("Frame", nil, area)
	ic:SetSize(26, 22)
	ic:SetPoint("BOTTOMLEFT", 0, 0)
	UI.Box(ic, C.dim, C.bgTop)
	local ict = ic:CreateTexture(nil, "ARTWORK")
	ict:SetSize(16, 16)
	ict:SetPoint("CENTER")
	ict:SetTexture("Interface\\ChatFrame\\UI-ChatIcon-Chat-Up")
	local badge = Badge(ic)
	badge:SetPoint("CENTER", ic, "TOPRIGHT", -1, -1)
	badge.fs:SetText("1")
	-- mensagem nova: a linha sozinha, sem fundo
	local pk = UI.Label(area, L.CHAT_PV_PARTY, "GameFontHighlightSmall", PARTY)
	pk:SetPoint("BOTTOMLEFT", 2, 30)
	pk:SetPoint("RIGHT", area, "RIGHT", 0, 0)
	pk:SetShadowOffset(1, -1)
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("BOTTOM", 0, 10)
	info:SetWidth(NS.PREV_W - 16)
	info:SetJustifyH("CENTER")
	local off = UI.PreviewOff(p)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = (t + e) % 9
		local d = D()
		off:SetShown(not d.on)
		local phase = t < 3 and 1 or (t < 6 and 2 or 3)
		openBox:SetShown(phase == 3)
		ic:SetShown(phase ~= 3 and d.idle == "icon")
		badge:SetShown(phase == 2)
		pk:SetShown(phase == 2)
		if phase == 2 then pk:SetAlpha(t < 5 and 1 or (6 - t)) end
		cursor:SetShown(phase == 3 and (t * 2) % 2 < 1)
		info:SetText(phase == 1 and (d.idle == "icon" and L.CHAT_PV_IDLE or L.CHAT_PV_IDLE_NONE)
			or (phase == 2 and L.CHAT_PV_PEEK or L.CHAT_PV_OPEN))
	end)
end
NS.Previews = NS.Previews or {}
NS.Previews.chat = DiscreetPreview -- (o guia mostra o mesmo exemplo)

-- 2: o chat aberto com o fundo, os botões e os nomes dos canais escolhidos
local function LookPreview(card)
	local p = UI.Preview(card)
	local box = CreateFrame("Frame", nil, p)
	box:SetPoint("TOPLEFT", 30, -26)
	box:SetPoint("BOTTOMRIGHT", -8, 12)
	local plainBg = UI.Tex(box, "BACKGROUND", { 0, 0, 0, 0.35 })
	plainBg:SetAllPoints()
	local ours = CreateFrame("Frame", nil, box)
	ours:SetAllPoints()
	UI.Box(ours, C.dim, A(C.bgBot, 0.95))
	local band = UI.Tex(ours, "ARTWORK", C.inset)
	band:SetPoint("TOPLEFT", 1, -1)
	band:SetPoint("TOPRIGHT", -1, -1)
	band:SetHeight(14)
	-- os botões do jogo, do lado
	local btns = {}
	for i = 1, 3 do
		local b = CreateFrame("Frame", nil, p)
		b:SetSize(16, 16)
		b:SetPoint("TOPLEFT", 8, -28 - (i - 1) * 20)
		UI.Box(b, { 0.45, 0.40, 0.30, 1 }, { 0.20, 0.17, 0.12, 1 })
		btns[i] = b
	end
	local l1 = UI.Label(box, "", "GameFontHighlightSmall", { 1, 0.75, 0.75 })
	l1:SetPoint("TOPLEFT", 5, -20)
	l1:SetPoint("RIGHT", box, "RIGHT", -4, 0)
	local l2 = UI.Label(box, "", "GameFontHighlightSmall", { 1, 0.75, 0.75 })
	l2:SetPoint("TOPLEFT", l1, "BOTTOMLEFT", 0, -4)
	l2:SetPoint("RIGHT", box, "RIGHT", -4, 0)
	local l3 = UI.Label(box, L.CHAT_PV_PARTY, "GameFontHighlightSmall", PARTY)
	l3:SetPoint("TOPLEFT", l2, "BOTTOMLEFT", 0, -4)
	l3:SetPoint("RIGHT", box, "RIGHT", -4, 0)
	p:SetScript("OnUpdate", function()
		local d = D()
		ours:SetShown(d.backdrop)
		plainBg:SetShown(not d.backdrop)
		for _, b in ipairs(btns) do b:SetShown(not d.hideButtons) end
		l1:SetText(d.shortChannels and L.CHAT_PV_TRADE_S or L.CHAT_PV_TRADE)
		l2:SetText(d.shortChannels and L.CHAT_PV_LFG_S or L.CHAT_PV_LFG)
	end)
end

-- 4: a aba Rolagens
local function RollPreview(card)
	local p = UI.Preview(card)
	local box = CreateFrame("Frame", nil, p)
	box:SetPoint("TOPLEFT", 8, -24)
	box:SetPoint("BOTTOMRIGHT", -8, 34)
	UI.Box(box, C.dim, A(C.bgBot, 0.95))
	local tab = UI.Label(box, L.CHAT_ROLLS_TAB, "GameFontNormalSmall", C.gold)
	tab:SetPoint("TOPLEFT", 6, -3)
	local ln = UI.Tex(box, "OVERLAY", C.gold)
	ln:SetHeight(2)
	ln:SetPoint("TOPLEFT", tab, "BOTTOMLEFT", -3, -1)
	ln:SetPoint("TOPRIGHT", tab, "BOTTOMRIGHT", 3, -1)
	local mage, war = ClassHex("MAGE") or "", ClassHex("WARRIOR") or ""
	local item = "|cff0070dd[" .. L.CHAT_PV_ITEM .. "]|r"
	local PV = {
		KIND_ICON.need .. " " .. item,
		"      " .. KIND_ICON.greed .. " " .. L.CHAT_PV_AUNT .. "  |cffffffff12|r",
		"      " .. KIND_ICON.need .. " " .. war .. L.CHAT_PV_DAD .. "|r  |cffffffff45|r",
		"   " .. STAR .. " " .. mage .. L.CHAT_PV_DAUGHTER .. "|r  |cffffffff87|r  |cffffd100" .. L.CHAT_R_TOOK .. "|r",
	}
	local lines = {}
	for i, txt in ipairs(PV) do
		local fs = UI.Label(box, txt, "GameFontHighlightSmall", i == 1 and C.white or { 0.8, 0.8, 0.8 })
		fs:SetPoint("TOPLEFT", 4, -20 - (i - 1) * 14)
		fs:SetPoint("RIGHT", box, "RIGHT", -4, 0)
		fs:SetWordWrap(false)
		lines[i] = fs
	end
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = (t + e) % 6
		local on = CH.RollFrame() ~= nil or not D().rollMade
		for i, fs in ipairs(lines) do
			fs:SetShown(t > (i - 1) * 0.6)
			fs:SetAlpha(on and 1 or 0.35)
		end
	end)
	UI.PreviewButton(p, L.CHAT_R_TEST, function()
		if not CH.RollFrame() then CH.MakeRollTab() end
		local me = Short((NS.FullName and NS.FullName("player")) or UnitName("player")) or "?"
		local _, cls = UnitClass("player")
		CH.PostRoll(item, {
			{ who = me, class = cls, roll = 87, kind = "need", win = true },
			{ who = L.CHAT_PV_DAD, class = "WARRIOR", roll = 45, kind = "need" },
			{ who = L.CHAT_PV_AUNT, class = "PRIEST", roll = 12, kind = "greed" },
			{ who = L.CHAT_PV_JOE, class = "ROGUE", kind = "pass" },
		})
		posted[item] = nil -- (o teste pode repetir)
		NS.Refresh()
	end)
end

-- 5: uma frase do chat com os termos marcados e a dica aberta
TermsPreview = function(card)
	local p = UI.Preview(card)
	local line = UI.Label(p, "", "GameFontHighlightSmall", { 0.67, 0.67, 1 })
	line:SetPoint("TOPLEFT", 8, -26)
	line:SetPoint("RIGHT", p, "RIGHT", -8, 0)
	local tip = CreateFrame("Frame", nil, p)
	tip:SetPoint("TOPLEFT", 14, -50)
	tip:SetPoint("RIGHT", p, "RIGHT", -10, 0)
	tip:SetHeight(48)
	UI.Box(tip, { 0.5, 0.5, 0.5, 1 }, { 0.02, 0.02, 0.05, 0.95 })
	local tt = UI.Label(tip, "LFM", "GameFontNormalSmall", { 0.62, 0.83, 1 })
	tt:SetPoint("TOPLEFT", 6, -5)
	local td = UI.Label(tip, TERMS.LFM, "GameFontHighlightSmall", C.white)
	td:SetPoint("TOPLEFT", tt, "BOTTOMLEFT", 0, -2)
	td:SetPoint("RIGHT", tip, "RIGHT", -6, 0)
	local off = UI.PreviewOff(p)
	-- exemplo vivo da faixa de prévia da tradução (fonte, espaço e cor)
	local pvBox = CreateFrame("Frame", nil, p)
	pvBox:SetPoint("BOTTOMLEFT", 8, 12)
	pvBox:SetPoint("BOTTOMRIGHT", -8, 12)
	pvBox:SetHeight(24)
	UI.Box(pvBox, C.dim, { 0.04, 0.035, 0.03, 0.95 })
	local pvLbl = UI.Label(pvBox, "EN ›", "GameFontNormalSmall", C.gold)
	pvLbl:SetPoint("LEFT", 6, 0)
	local pvTxt = UI.Label(pvBox, "Almost", "GameFontHighlightSmall", C.white)
	pvTxt:SetPoint("LEFT", pvLbl, "RIGHT", 5, 0)
	pvTxt:SetPoint("RIGHT", -6, 0)
	pvTxt:SetWordWrap(false)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = (t + e) % 4
		local on = D().terms
		off:SetShown(not on)
		line:SetText(L.CHAT_PV_TERMS:gsub("LFM", TERM_COLOR .. "LFM|r"):gsub("BRD", TERM_COLOR .. "BRD|r"))
		tip:SetShown(on and t > 1)
		local fs = math.max(10, math.min(22, tonumber(D().pvFont) or 12))
		local pad = math.max(4, math.min(20, tonumber(D().pvPad) or 6))
		local cols = NS.Lang and NS.Lang.PV_COLORS
		local col = cols and (cols[D().pvColor] or cols.white)
		local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
		pcall(pvTxt.SetFont, pvTxt, font, fs, "")
		pcall(pvLbl.SetFont, pvLbl, font, fs, "")
		if col then
			pvTxt:SetTextColor(col.text[1], col.text[2], col.text[3])
			if pvBox.edge then UI.Paint(pvBox.edge, col.edge) end
		end
		pvBox:SetHeight(math.min(68, fs + pad * 2 + 4))
		pvBox:SetShown((D().phraseLang or "en") ~= "off")
	end)
end

NS.AddPage({
	key = "chat", order = 70.1, title = L.CHAT_TAB, sub = L.CHAT_SUB, group = "screen", short = L.CHAT_SHORT,
	icon = "Interface\\Icons\\INV_Letter_15", desc = L.CHAT_DESC,
	build = function(body)
		local function Changed() CH.Apply() NS.Refresh() end
		local function Flag(key) return function() return D()[key] end, function(v) D()[key] = v and true or false; Changed() end end

		-- 1) chat discreto
		local c1 = NS.CardAt(body, L.CHAT_SEC_MAIN, 0, 222)
		local g, s = Flag("on")
		local on = UI.Check(c1, L.CHAT_ON, g, s, L.CHAT_ON_DESC)
		on:SetPoint("TOPLEFT", 14, -36)
		on:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		local il = UI.TipLabel(c1, L.CHAT_IDLE, L.CHAT_IDLE_TT)
		il:SetPoint("TOPLEFT", 14, -92)
		UI.Chips(c1, 110, -84, 110, { { "icon", L.CHAT_IDLE_ICON }, { "none", L.CHAT_IDLE_NONE } },
			function() return D().idle end, function(v) D().idle = v; Changed() end)
		g, s = Flag("hoverOpen")
		local hv = UI.Check(c1, L.CHAT_HOVER, g, s)
		hv:SetPoint("TOPLEFT", 14, -124)
		hv:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		local sl = UI.Slider(c1, L.CHAT_DELAY, 1, 8, 1, function() return D().closeDelay end,
			function(v) D().closeDelay = v end, function(v) return v .. " s" end)
		sl:SetPoint("TOPLEFT", 14, -156)
		sl:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		local block = UI.Label(c1, L.CHAT_TIOUI, "GameFontHighlightSmall", C.warn)
		block:SetPoint("BOTTOMLEFT", 14, 10)
		block:SetPoint("RIGHT", c1, "RIGHT", NS.PREV_R, 0)
		UI.track[#UI.track + 1] = { Update = function() block:SetShown(CH.TioUILoaded()) end }
		DiscreetPreview(c1)

		-- 2) aparência: visual (como o do medidor) + botões + canais
		local c2 = NS.CardAt(body, L.CHAT_SEC_LOOK, -232, 176)
		local vl = UI.TipLabel(c2, L.CHAT_LOOK, L.CHAT_LOOK_TT)
		vl:SetPoint("TOPLEFT", 14, -44)
		UI.Chips(c2, 110, -36, 110, { { "tio", L.MT_L_TIO }, { "blizz", L.MT_L_BLIZZ } },
			function() return D().backdrop and "tio" or "blizz" end,
			function(v) D().backdrop = v == "tio"; Changed() end)
		local y = -72
		for _, o in ipairs({
			{ "hideButtons", L.CHAT_BUTTONS, L.CHAT_BUTTONS_DESC },
			{ "shortChannels", L.CHAT_SHORT_CH, L.CHAT_SHORT_CH_DESC },
		}) do
			g, s = Flag(o[1])
			local ck = UI.Check(c2, o[2], g, s, o[3])
			ck:SetPoint("TOPLEFT", 14, y)
			ck:SetPoint("RIGHT", c2, "RIGHT", NS.PREV_R, 0)
			y = y - 44
		end
		LookPreview(c2)

		-- 3) o que aparece sozinho com o chat fechado
		local c3 = NS.CardAt(body, L.CHAT_SEC_PEEK, -418, 246)
		local note = UI.Label(c3, L.CHAT_PEEK_NOTE, "GameFontHighlightSmall", C.muted)
		note:SetPoint("TOPLEFT", 14, -34)
		note:SetPoint("RIGHT", c3, "RIGHT", -14, 0)
		y = -56
		for _, o in ipairs({
			{ "peekGroup", L.CHAT_PEEK_GROUP },
			{ "peekGuild", L.CHAT_PEEK_GUILD },
			{ "peekSay", L.CHAT_PEEK_SAY },
			{ "peekSkill", L.CHAT_PEEK_SKILL },
		}) do
			local key = o[1]
			local ck = UI.Check(c3, o[2],
				function() return key == "peekSkill" and D().peekSkill ~= false or D()[key] end,
				function(v) D()[key] = v and true or false; Changed() end)
			ck:SetPoint("TOPLEFT", 14, y)
			ck:SetPoint("RIGHT", c3, "RIGHT", -14, 0)
			y = y - 24
		end
		local cl = UI.TipLabel(c3, L.CHAT_COMBAT, L.CHAT_COMBAT_TT)
		cl:SetPoint("TOPLEFT", 14, y - 14)
		UI.Chips(c3, 150, y - 6, 120, { { "important", L.CHAT_C_IMPORTANT }, { "all", L.CHAT_C_ALL }, { "none", L.CHAT_C_NONE } },
			function() return D().combat end, function(v) D().combat = v; Changed() end)
		local fl = UI.TipLabel(c3, L.CHAT_FRIENDS, L.CHAT_FRIENDS_TT)
		fl:SetPoint("TOPLEFT", 14, y - 50)
		UI.Chips(c3, 150, y - 42, 120, { { "all", L.CHAT_F_ALL }, { "flap", L.CHAT_F_FLAP }, { "none", L.CHAT_F_NONE } },
			function() return D().friendAlerts end, function(v) D().friendAlerts = v; wipe(friendSeen); Changed() end)

		-- 4) rolagens
		local c4 = NS.CardAt(body, L.CHAT_SEC_ROLLS, -674, 176)
		local tabCk = UI.Check(c4, L.CHAT_ROLLTAB, function() return CH.RollFrame() ~= nil end, function(v)
			D().rollTab = v and true or false
			if v then CH.MakeRollTab() else CH.CloseRollTab() end
			NS.Refresh()
		end, L.CHAT_ROLLTAB_DESC)
		tabCk:SetPoint("TOPLEFT", 14, -36)
		tabCk:SetPoint("RIGHT", c4, "RIGHT", NS.PREV_R, 0)
		g, s = Flag("rollPeek")
		local rp = UI.Check(c4, L.CHAT_ROLLPEEK, g, s, L.CHAT_ROLLPEEK_DESC)
		rp:SetPoint("TOPLEFT", 14, -84)
		rp:SetPoint("RIGHT", c4, "RIGHT", NS.PREV_R, 0)
		RollPreview(c4)

		-- 5) outras línguas: termos, sentido das mensagens, frases prontas, copiar
		local c5 = NS.CardAt(body, L.CHAT_SEC_TERMS, -860, 464)
		y = -36
		for _, o in ipairs({
			{ "terms", L.CHAT_TERMS, L.CHAT_TERMS_DESC },
			{ "gloss", L.CHAT_GLOSS, L.CHAT_GLOSS_DESC },
			{ "learn", L.CHAT_LEARN, L.CHAT_LEARN_DESC },
			{ "phrases", L.CHAT_PHRASES, L.CHAT_PHRASES_DESC },
			{ "notebook", L.CHAT_NOTEBOOK, L.CHAT_NOTEBOOK_DESC },
		}) do
			g, s = Flag(o[1])
			local ck = UI.Check(c5, o[2], g, s, o[3])
			ck:SetPoint("TOPLEFT", 14, y)
			ck:SetPoint("RIGHT", c5, "RIGHT", NS.PREV_R, 0)
			if o[1] == "notebook" then
				-- linha própria embaixo da opção: quantas guardadas + Apagar
				local nb = UI.Label(c5, "", "GameFontHighlightSmall", C.gold)
				-- logo abaixo do texto da opção (não encavala se o texto quebrar em mais linhas)
				nb:SetPoint("TOPLEFT", ck.desc or ck, "BOTTOMLEFT", 0, -6)
				local clr = UI.Button(c5, 70, 18, L.CHAT_NB_CLEAR)
				clr.text:SetFontObject("GameFontHighlightSmall")
				clr:SetPoint("LEFT", nb, "RIGHT", 10, 0)
				clr:SetScript("OnClick", function(self)
					-- duas vezes (a primeira só avisa)
					if self.armed then
						self.armed = nil
						if NS.Lang then NS.Lang.LogClear() end
						self.text:SetText(L.CHAT_NB_CLEAR)
						NS.Refresh()
					else
						self.armed = true
						self.text:SetText(L.CHAT_NB_SURE)
						if C_Timer and C_Timer.After then
							C_Timer.After(3, function() self.armed = nil; self.text:SetText(L.CHAT_NB_CLEAR) end)
						end
					end
				end)
				UI.track[#UI.track + 1] = { Update = function()
					local n = NS.Lang and NS.Lang.LogCount() or 0
					nb:SetText(string.format(L.CHAT_NB_N, n))
					clr:SetShown(n > 0)
				end }
				y = y - 24
			end
			if o[1] == "learn" then
				local cnt = UI.Label(c5, "", "GameFontHighlightSmall", C.gold)
				cnt:SetPoint("TOPRIGHT", c5, "TOPRIGHT", NS.PREV_R, y - 2)
				cnt:SetJustifyH("RIGHT")
				UI.track[#UI.track + 1] = { Update = function()
					cnt:SetText(NS.Lang and string.format(L.CHAT_LEARN_N, NS.Lang.UnknownCount()) or "")
				end }
			end
			y = y - 44
		end
		local pl = UI.TipLabel(c5, L.CHAT_PHRASE_LANG, L.CHAT_PHRASE_LANG_TT)
		pl:SetPoint("TOPLEFT", 14, y - 8)
		UI.Chips(c5, 130, y, 72, { { "off", L.LG_OFF }, { "en", L.LG_EN }, { "es", L.LG_ES }, { "pt", L.LG_PT } },
			function() return D().phraseLang or "en" end,
			function(v) if NS.Lang then NS.Lang.SetLang(v) else D().phraseLang = v end; NS.Refresh() end)
		local styleRow = CreateFrame("Frame", nil, c5)
		styleRow:SetPoint("TOPLEFT", 14, y - 36)
		styleRow:SetPoint("RIGHT", c5, "RIGHT", NS.PREV_R, 0)
		styleRow:SetHeight(44)
		local pvf = UI.Slider(styleRow, L.CHAT_PV_FONT, 10, 22, 1,
			function() return tonumber(D().pvFont) or 12 end,
			function(v) D().pvFont = v; if NS.Lang and NS.Lang.StylePreviews then NS.Lang.StylePreviews() end end,
			function(v) return v .. " px" end)
		pvf:SetPoint("TOPLEFT", 0, 0)
		pvf:SetPoint("RIGHT", styleRow, "CENTER", -8, 0)
		local pvp = UI.Slider(styleRow, L.CHAT_PV_PAD, 4, 20, 2,
			function() return tonumber(D().pvPad) or 6 end,
			function(v) D().pvPad = v; if NS.Lang and NS.Lang.StylePreviews then NS.Lang.StylePreviews() end end,
			function(v) return v .. " px" end)
		pvp:SetPoint("TOPLEFT", styleRow, "TOP", 8, 0)
		pvp:SetPoint("RIGHT", styleRow, "RIGHT", 0, 0)
		local pcl = UI.Label(c5, L.CHAT_PV_COLOR, "GameFontHighlightSmall", C.text)
		pcl:SetPoint("TOPLEFT", 14, y - 92)
		UI.Chips(c5, 114, y - 84, 74, {
			{ "white", L.CHAT_PV_C_WHITE }, { "gold", L.CHAT_PV_C_GOLD },
			{ "green", L.CHAT_PV_C_GREEN }, { "cyan", L.CHAT_PV_C_CYAN },
		}, function() return D().pvColor or "white" end, function(v)
			D().pvColor = v
			if NS.Lang and NS.Lang.StylePreviews then NS.Lang.StylePreviews() end
			NS.Refresh()
		end)
		local cb = UI.Button(c5, 190, 26, L.CHAT_COPY_BTN, "primary")
		cb:SetPoint("TOPLEFT", 14, y - 122)
		cb:SetScript("OnClick", function() CH.OpenCopy() end)
		local cn = UI.Label(c5, L.CHAT_COPY_NOTE, "GameFontHighlightSmall", C.muted)
		cn:SetPoint("LEFT", cb, "RIGHT", 12, 0)
		cn:SetPoint("RIGHT", c5, "RIGHT", NS.PREV_R, 0)
		TermsPreview(c5)
	end,
})
