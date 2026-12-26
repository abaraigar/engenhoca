-- Engenhoca - Habilidades
-- Nas habilidades que você escolher (das suas barras de ação):
--   * o número da recarga em cima do botão (o contador do próprio jogo);
--   * um brilho dourado quando ela está pronta (sempre ou só em combate).
-- E, na aba "Brilho por buff": regras "buff (com N cargas) -> habilidade",
-- que acendem a habilidade em azul enquanto o buff estiver ativo.
-- Em combate o Forever esconde os tempos de recarga do addon ("valores
-- secretos"). Por isso a Engenhoca não faz conta nenhuma: entrega o tempo
-- direto ao contador do jogo (SetCooldownFromDurationObject) e liga o brilho
-- com SetAlphaFromBoolean(tempo:IsZero()), que o jogo resolve sozinho.
-- As cargas de um buff, se vierem secretas, passam por uma "curva" do jogo
-- (C_CurveUtil) que vira a transparência do brilho sem o addon ver o número.
-- Os botões do jogo não são mexidos: o número e o brilho são quadros nossos,
-- só colocados por cima deles.
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local CD = {}
NS.Cooldowns = CD

NS.DEFAULTS.cooldowns = {
	enabled = true,
	numbers = true,      -- número da recarga
	glow = true,         -- brilho quando pronta
	glowWhen = "combat", -- "combat" = só em combate | "always"
	strength = "strong", -- força do brilho: "soft" | "strong" | "max"
	look = "game",       -- "game" = brilho de proc do jogo | "run" = luz contornando | "pulse" = pulsando
	chars = {},          -- [personagem] = { [spellID] = true }
	buffGlow = true,     -- regras de buff ligadas
	rules = {},          -- [personagem] = { { aura, auraName, auraIcon, stacks, spell, spellName }, ... }
	seen = {},           -- [personagem] = buffs que você teve (para escolher)
	bar = {              -- barra de destaque (opcional)
		enabled = false,
		click = false,     -- false = só visual (o clique passa direto) | "buffs" = só os lembretes | true = usa tudo
		when = "always",   -- "always" | "combat" | "buffs" (skills só em combate, buffs sempre)
		size = 44,
		gap = 4,           -- espaço entre os botões
		cdLook = "normal", -- em recarga: "normal" | "dim" (apagado) | "hide" (some)
		rangeLook = "normal", -- longe do alvo (sem alcance): "normal" | "dim" | "hide"
		procs = "always",  -- procs e DoTs: "always" | "lit" (só aparecem quando acendem)
		remindAt = "right", -- buffs para lembrar: "right" | "left" | "below" | "above"
		remindSplit = false, -- true = separa os lembretes em fileiras por grupo (Buffs / Combate / Totens)
		remindSmall = false, -- true = ícones de lembrete um pouco menores (75%) que as skills principais
		x = 0, y = -190,   -- centro da barra em relação ao centro da tela
	},
}

local GLOW_TEX = "Interface\\Buttons\\UI-ActionButton-Border"
local INNER_TEX = "Interface\\Buttons\\ButtonHilight-Square"
-- texturas do brilho de "proc" do próprio jogo (as mesmas que o jogo usa nos botões)
local ALERT_TEX = "Interface\\SpellActivationOverlay\\IconAlert"
local ANTS_TEX = "Interface\\SpellActivationOverlay\\IconAlertAnts"
local GOLD = { 1, 0.85, 0.30 }
local BLUE = { 0.35, 0.78, 1 }
local ORANGE = { 1, 0.5, 0.15 } -- "falta o seu DoT no alvo"
CD.GOLD, CD.BLUE, CD.ORANGE = GOLD, BLUE, ORANGE
local MAX_RULES = 5
local BARS = {
	"ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
	"MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button",
}
-- Sugestões por classe, conferidas para o WoW Forever (wiki do Forever,
-- Wowhead Forever e hotfixes, dez/2026): buff (e cargas) -> habilidades que
-- ele de fato melhora. specs = especializações (números padrão do jogo);
-- talent = talento de 1 patente (se você não tem, a sugestão só aparece
-- depois que o buff aparecer). Procs que só economizam mana ficaram de fora.
local PRESETS = {
	SHAMAN = {
		-- Arma da Voragem: só o Raio; com 5 cargas fica instantâneo e de graça
		{ aura = 408505, stacks = 5, specs = { 263 }, spells = { 403 } },
		-- Golpe da Tempestade ativo (seu, no alvo ou em você): +20% no próximo
		-- Choque Terrestre, Raio ou Cadeia de Raios (Choque Flamejante/Gélido não)
		{ kind = "present", aura = 17364, specs = { 263 }, spells = { 8042, 403, 421 } },
	},
	MAGE = {
		{ aura = 400589, specs = { 62 }, spells = { 5143 } },              -- Barragem de Mísseis -> Mísseis Arcanos
		{ aura = 400625, stacks = 3, specs = { 63 }, spells = { 11366 } }, -- Aquecendo (3) -> Ignimpacto (-75%)
		{ aura = 400670, specs = { 64 }, spells = { 400640 } },            -- Dedos Gélidos -> Lança de Gelo
	},
	DRUID = {
		{ aura = 408255, specs = { 102 }, spells = { 2912 } }, -- Eclipse -> Fogo Estelar mais rápido
		{ aura = 16870, spells = { 5221, 6807, 2912, 5176, 5185, 8936 } }, -- Presságio de Clareza (base no Forever)
	},
	PALADIN = {
		{ aura = 437063, specs = { 65 }, spells = { 635 } }, -- Infusão de Luz -> Luz Sagrada mais rápida
		{ aura = 53672, specs = { 65 }, spells = { 635 } },
	},
	PRIEST = {
		{ aura = 1284536, specs = { 257 }, spells = { 15237 } }, -- Propósito Sagrado -> Nova Sagrada de graça
	},
	ROGUE = {
		{ aura = 1329326, spells = { 8676 } },             -- Golpe Fantasmagórico -> Emboscada sem furtividade
		{ aura = 462707, spells = { 8676 } },              -- Degolador -> Emboscada
		{ aura = 14143, spells = { 1752, 53, 8676 } },     -- Ataques Implacáveis -> próximo golpe com crítico
	},
	HUNTER = {
		{ aura = 1310726, specs = { 255 }, spells = { 1495 } },      -- Expor Presa -> Mordida do Mangusto liberada
		{ aura = 415407, specs = { 254 }, spells = { 19434, 3044 } }, -- Matança Rápida -> Tiro Mirado / Arcano
	},
	WARLOCK = {
		{ aura = 17941, specs = { 265 }, spells = { 686 } }, -- Cair da Noite -> Seta Sombria instantânea
		{ aura = 440873, spells = { 6353 } },                -- Dizimação -> Fogo d'Alma
	},
	WARRIOR = {
		{ aura = 1289681, specs = { 71 }, spells = { 7384 } }, -- Bloodthrill -> Sobrepujar liberado
	},
}
-- especializações conhecidas por classe (se o jogo der outro número, mostra todas)
local SPECS = {
	SHAMAN = { 262, 263, 264 }, MAGE = { 62, 63, 64 }, DRUID = { 102, 103, 104, 105 },
	PALADIN = { 65, 66, 70 }, PRIEST = { 256, 257, 258 }, ROGUE = { 259, 260, 261 },
	WARLOCK = { 265, 266, 267 }, WARRIOR = { 71, 72, 73 }, HUNTER = { 253, 254, 255 },
}

-- DoTs/efeitos no alvo: brilha (laranja) quando o alvo inimigo está SEM o seu.
-- Confere pelo nome, então vale qualquer patente.
local DOTS = {
	SHAMAN = { 8050 },                                              -- Choque Flamejante
	PRIEST = { 589, 2944, 34914 },                                  -- Palavra Sombria: Dor, Praga Devoradora, Toque Vampírico
	WARLOCK = { 172, 348, 980, 603, 18265, 30108, 1490, 704, 17862 }, -- Corrupção, Imolar, Perdições, Sifão, Aflição, Maldições
	DRUID = { 8921, 5570, 1822, 1079, 33876, 33878, 770, 99 },      -- Fogo Lunar, Enxame, Rasgar, Estripar, Mutilar, Fogo Feérico, Rugido Desmoralizador
	HUNTER = { 1978, 1130 },                                        -- Picada de Serpente, Marca do Caçador
	WARRIOR = { 772, 7386, 1160, 6343 },                            -- Dilacerar, Fender Armadura, Brado Desmoralizador, Trovoada
	ROGUE = { 1943, 703, 8647 },                                    -- Ruptura, Garrote, Expor Armadura
	PALADIN = { 20271 },                                            -- Julgamento
	MAGE = { 44457 },                                               -- Bomba Viva (se existir no seu jogo)
}

local function D() return NS.db.cooldowns end

local function IsSecret(v) return issecretvalue and issecretvalue(v) or false end

local function CharKey()
	if not CD._charKey then
		local n, r = UnitName("player"), GetRealmName and GetRealmName()
		if n and n ~= "" and n ~= "Unknown" and r and r ~= "" then
			CD._charKey = n .. "-" .. r
		else
			return (n or "?") .. "-" .. (r or "?")
		end
	end
	return CD._charKey
end

-- Por especialização (árvore de talentos): as habilidades escolhidas, as
-- regras de Procs e DoTs e os lembretes. Cada árvore tem as suas (a de cura
-- não herda o Choque Flamejante do Aperfeiçoamento). Os buffs já vistos
-- ("seen") continuam do personagem.
local SPEC_FIELDS = { chars = true, rules = true, remind = true, barOrder = true }

local function Copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = Copy(v) end
	return out
end

-- de qual árvore eram as configurações de antes (guardadas só por personagem):
-- a que mais combina com as sugestões da classe; sem pista, a atual
local function OldOwner(d, key, spec)
	d.specOwner = type(d.specOwner) == "table" and d.specOwner or {}
	if d.specOwner[key] then return d.specOwner[key] end
	local _, class = UnitClass("player")
	local votes = {}
	local old = type(d.rules) == "table" and d.rules[key]
	for _, r in ipairs(type(old) == "table" and old or {}) do
		for _, p in ipairs(PRESETS[class or ""] or {}) do
			if p.aura == r.aura and (p.kind == r.kind) then
				for _, s in ipairs(p.specs or {}) do votes[s] = (votes[s] or 0) + 1 end
			end
		end
	end
	local best, n = spec, 0
	for s, v in pairs(votes) do
		if v > n then best, n = s, v end
	end
	d.specOwner[key] = best
	return best
end

-- tabela deste personagem (e desta árvore, nos campos acima) dentro de D()[field]
local function PerChar(field)
	local d = D()
	if type(d[field]) ~= "table" then d[field] = {} end
	local key = CharKey()
	local spec, _, pkey
	if SPEC_FIELDS[field] and CD.CurrentSpec then spec, _, pkey = CD.CurrentSpec() end
	local tag = pkey or (spec and tostring(spec)) or nil
	if tag then
		local skey = key .. "#" .. tag
		if type(d[field][skey]) ~= "table" then
			-- primeira vez nesta árvore: se havia configuração antiga, ela vai
			-- só para a árvore dona (a antiga fica guardada como estava)
			local old = d[field][key]
			if type(old) == "table" and next(old) ~= nil and OldOwner(d, key, spec or tag) == (spec or tag) then
				d[field][skey] = Copy(old)
			else
				d[field][skey] = {}
			end
		end
		return d[field][skey]
	end
	if type(d[field][key]) ~= "table" then d[field][key] = {} end
	return d[field][key]
end

-- configurações (Barra, Desenhos, Interromper) separadas por árvore de talentos ativa;
-- na primeira vez de cada árvore, herda os valores atuais do bloco raiz (nada zera ao atualizar)
function CD.SpecTable(root, keys)
	if type(root) ~= "table" then return root end
	local spec, _, pkey
	if CD.CurrentSpec then spec, _, pkey = CD.CurrentSpec() end
	local tag = pkey or (spec and tostring(spec)) or nil
	if not tag then return root end
	local cache = CD._specTabCache
	local skey = CharKey() .. "#" .. tag
	if cache and cache.skey == skey and cache[root] then return cache[root] end
	if type(root.specs) ~= "table" then root.specs = {} end
	local t = root.specs[skey]
	if type(t) ~= "table" then
		t = {}
		for _, k in ipairs(keys) do
			if root[k] ~= nil then t[k] = Copy(root[k]) end
		end
		root.specs[skey] = t
	else
		for _, k in ipairs(keys) do
			if t[k] == nil and root[k] ~= nil then t[k] = Copy(root[k]) end
		end
	end
	if not cache or cache.skey ~= skey then cache = { skey = skey }; CD._specTabCache = cache end
	cache[root] = t
	return t
end

local BAR_KEYS = { "enabled", "click", "when", "size", "gap", "cdLook", "rangeLook", "procs",
	"remindAt", "remindSplit", "remindSmall", "x", "y" }
local function BarCfg() return CD.SpecTable(D().bar, BAR_KEYS) end
CD.BarCfg = BarCfg

-- habilidades escolhidas deste personagem
local function Chosen() return PerChar("chars") end
CD.Chosen = Chosen
-- regras deste personagem: { aura, auraName, auraIcon, stacks, spells = { id, ... } }
local function Rules()
	local rules = PerChar("rules")
	for _, r in ipairs(rules) do
		if type(r.spells) ~= "table" then -- (regra da 1.8.0: uma habilidade só)
			r.spells = { r.spell }
			r.spell, r.spellName = nil, nil
		end
	end
	return rules
end
CD.Rules = Rules
local function Seen() return PerChar("seen") end
CD.Seen = Seen
-- buffs para lembrar na barra de destaque: { [habilidade] = número do buff (ou true) }
local function Reminders() return PerChar("remind") end
local function BarOrder() return PerChar("barOrder") end
CD.Reminders = Reminders

------------------------------------------------------------------------
-- O que tem nas barras
------------------------------------------------------------------------
local function SpellOfSlot(slot)
	if not (slot and GetActionInfo) then return nil end
	local ok, kind, id = pcall(GetActionInfo, slot)
	if not ok or IsSecret(kind) or IsSecret(id) then return nil end
	if kind == "spell" and type(id) == "number" then return id end
	if kind == "macro" and GetMacroSpell then
		local ok2, sid = pcall(GetMacroSpell, id)
		if ok2 and type(sid) == "number" and not IsSecret(sid) then return sid end
	end
end

local function ButtonSlot(btn)
	local a = btn.action
	if type(a) ~= "number" and btn.GetAttribute then a = tonumber(btn:GetAttribute("action")) end
	if type(a) == "number" and not IsSecret(a) then return a end
end

-- todos os botões das barras do jogo que existem
local buttons
local function Buttons()
	if buttons then return buttons end
	local list = {}
	for _, prefix in ipairs(BARS) do
		for i = 1, 12 do
			local b = _G[prefix .. i]
			if b then list[#list + 1] = b end
		end
	end
	if #list > 0 then buttons = list end -- (só guarda depois que as barras existem)
	return list
end

local names = {}
local function SpellName(id)
	if not id then return nil end
	local n = names[id]
	if n then return n end
	if C_Spell and C_Spell.GetSpellName then
		local ok, v = pcall(C_Spell.GetSpellName, id)
		n = ok and v or nil
	elseif GetSpellInfo then
		n = (GetSpellInfo(id))
	end
	if type(n) == "string" and not IsSecret(n) then names[id] = n end
	return n
end
CD.SpellName = SpellName

local function SpellIcon(id)
	if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
	return GetSpellTexture and GetSpellTexture(id) or nil
end
CD.SpellIcon = SpellIcon

-- habilidades nas suas barras (sem repetir): primeiro as dos botões que
-- estão na tela, na ordem deles; depois as das outras páginas da barra
-- principal (posturas do guerreiro, formas do druida, furtividade...), que
-- só aparecem nos botões quando você está naquela postura
local function KnowsSpell(id)
	if type(id) ~= "number" or IsSecret(id) then return false end
	local tried = false
	for _, fn in ipairs({ rawget(_G, "IsPlayerSpell"), rawget(_G, "IsSpellKnown"), C_SpellBook and C_SpellBook.IsSpellKnown }) do
		if fn then
			tried = true
			local ok, v = pcall(fn, id)
			if ok and not IsSecret(v) and v == true then return true end
		end
	end
	return not tried
end

local ACTION_SLOTS = 180
function CD.BarSpells()
	-- (patentes do mesmo feitiço contam como uma só: fica a primeira achada,
	-- a dos botões que estão na tela)
	local list, seen, seenName = {}, {}, {}
	local function Add(id)
		if not id or seen[id] then return end
		local n = SpellName(id)
		if n and seenName[n] then return end
		seen[id] = true
		if n then seenName[n] = true end
		list[#list + 1] = id
	end
	for _, b in ipairs(Buttons()) do Add(SpellOfSlot(ButtonSlot(b))) end
	for slot = 1, ACTION_SLOTS do Add(SpellOfSlot(slot)) end
	-- habilidades ligadas na aba Cliques (ex.: Contracorrente / curas de talento sem botão na barra)
	local guid = UnitGUID and UnitGUID("player")
	local ch = guid and not IsSecret(guid) and NS.db and NS.db.chars and NS.db.chars[guid]
	if type(ch) == "table" then
		for _, side in ipairs({ "help", "harm" }) do
			local tbl = ch[side]
			if type(tbl) == "table" then
				for _, b in pairs(tbl) do
					if type(b) == "table" and b.kind == "spell" and type(b.id) == "number" and KnowsSpell(b.id) then
						Add(b.id)
					end
				end
			end
		end
	end
	return list
end

-- escolhida? (pelo número ou pelo nome: outra patente do mesmo feitiço vale)
local function IsChosen(chosen, id)
	if not id then return false end
	if chosen[id] then return true end
	local n = SpellName(id)
	if not n then return false end
	for cid, on in pairs(chosen) do
		if on and SpellName(cid) == n then return true end
	end
	return false
end
CD.IsChosen = IsChosen

local function RuleSpellOff(r, id)
	if not (r and type(r.off) == "table" and id) then return false end
	if r.off[id] then return true end
	local n = SpellName(id)
	if not n then return false end
	for oid, v in pairs(r.off) do
		if v and SpellName(oid) == n then return true end
	end
	return false
end

-- regra que acende esta habilidade (pelo número ou pelo nome: outra
-- patente do mesmo feitiço também vale)
local function RuleFor(id)
	local rules = Rules()
	if #rules == 0 then return nil end
	local name = SpellName(id)
	for _, r in ipairs(rules) do
		for _, s in ipairs(r.spells) do
			if (s == id or (name and SpellName(s) == name)) and not RuleSpellOff(r, s) then return r end
		end
	end
end

------------------------------------------------------------------------
-- Brilho: três forças e três estilos
--   "game"  = a moldura de "proc" do jogo, com as "formiguinhas" andando
--   "pulse" = o brilho cresce e encolhe
--   "run"   = traços de luz correndo em volta do botão
------------------------------------------------------------------------
local LEVELS = {
	soft   = { ring = 1.6, lo = 0.35, hi = 0.85, speed = 3, segs = 4, th = 2, lap = 3, ants = 0.75 },
	strong = { ring = 1.85, ring2 = 1.45, lo = 0.45, hi = 1, speed = 4, segs = 6, th = 2, lap = 2.4, halo = true,
		ants = 1, outer = 0.35 },
	max    = { ring = 2.1, ring2 = 1.55, inner = true, lo = 0.55, hi = 1, speed = 6, segs = 8, th = 3, lap = 1.8, halo = true,
		ants = 1, outer = 0.6, antsK = 1.1 },
}
local MAX_SEGS = 8
local function Level()
	local d = NS.db and D()
	return LEVELS[d and d.strength] or LEVELS.strong
end
local function Look()
	local d = NS.db and D()
	local v = d and d.look
	return (v == "run" or v == "pulse") and v or "game"
end

local function GlowTex(parent, color, sub, tex, a)
	local t = parent:CreateTexture(nil, "OVERLAY", nil, sub)
	t:SetTexture(tex)
	t:SetBlendMode("ADD")
	t:SetVertexColor(color[1], color[2], color[3], a or 1)
	t:SetPoint("CENTER")
	return t
end

-- anel de fora, anel de dentro e (no "muito forte") o ícone inteiro aceso
function CD.MakeGlow(parent, color)
	local g = {
		parent = parent, color = color,
		ring = GlowTex(parent, color, 1, GLOW_TEX),
		ring2 = GlowTex(parent, color, 2, GLOW_TEX),
		inner = GlowTex(parent, color, 3, INNER_TEX),
		outer = GlowTex(parent, color, 4, ALERT_TEX),
		ants = GlowTex(parent, color, 7, ANTS_TEX),
	}
	-- brilho suave quadrado (parte da textura IconAlert)
	g.outer:SetTexCoord(0.0078125, 0.5078125, 0.27734375, 0.52734375)
	g.color = nil
	CD.ColorGlow(g, color)
	return g
end

local function Core(c) return { c[1] * 0.45 + 0.55, c[2] * 0.45 + 0.55, c[3] * 0.45 + 0.55 } end

-- pinta o brilho de outra cor (o dourado usa as cores originais do jogo)
function CD.ColorGlow(g, color)
	if g.color == color then return end
	g.color = color
	for _, k in ipairs({ "ring", "ring2", "inner" }) do
		g[k]:SetVertexColor(color[1], color[2], color[3])
	end
	local gold = color == GOLD
	g.outer:SetDesaturated(not gold)
	g.ants:SetDesaturated(not gold)
	if gold then
		g.outer:SetVertexColor(1, 1, 1)
		g.ants:SetVertexColor(1, 1, 1)
	else
		g.outer:SetVertexColor(color[1], color[2], color[3])
		g.ants:SetVertexColor(math.min(1, color[1] * 1.3), math.min(1, color[2] * 1.3), math.min(1, color[3] * 1.3))
	end
	if g.segs then
		local core = Core(color)
		for _, seg in ipairs(g.segs) do
			seg[1]:SetVertexColor(core[1], core[2], core[3])
			seg[2]:SetVertexColor(core[1], core[2], core[3])
			seg[3]:SetVertexColor(color[1], color[2], color[3], 0.35)
			seg[4]:SetVertexColor(color[1], color[2], color[3], 0.35)
		end
	end
end

-- as "formiguinhas": folha 256x256 com 22 quadros de 48x48 (5 por linha),
-- um quadro a cada 0,01 s, sem parar
local ANT_FRAMES, ANT_COLS, ANT_CELL = 22, 5, 48 / 256
local function Ants(tex, t)
	local k = math.floor(t / 0.01) % ANT_FRAMES
	local left = (k % ANT_COLS) * ANT_CELL
	local top = math.floor(k / ANT_COLS) * ANT_CELL
	tex:SetTexCoord(left, left + ANT_CELL, top, top + ANT_CELL)
end

-- traços de luz (criados só quando o estilo "contornando" é usado).
-- Cada traço tem duas partes (A e B) para dobrar a quina sem pular.
local function Segs(g)
	if g.segs then return g.segs end
	local c = g.color
	local core = Core(c) -- miolo quase branco
	local list = {}
	for i = 1, MAX_SEGS do
		list[i] = {
			GlowTex(g.parent, core, 6, NS.FLAT), GlowTex(g.parent, core, 6, NS.FLAT),
			GlowTex(g.parent, c, 5, NS.FLAT, 0.35), GlowTex(g.parent, c, 5, NS.FLAT, 0.35),
		}
	end
	g.segs = list
	return list
end

local function HideSegs(g)
	if not g.segs then return end
	for _, seg in ipairs(g.segs) do
		for k = 1, 4 do seg[k]:Hide() end
	end
end

-- um pedaço de traço no lado "side" (0 cima, 1 direita, 2 baixo, 3 esquerda),
-- de "a" até "b" pixels a partir da quina onde o lado começa
local function Place(t, side, a, b, half, th)
	if b - a < 0.5 then
		t:Hide()
		return
	end
	local m = (a + b) / 2
	t:ClearAllPoints()
	if side == 0 then
		t:SetPoint("CENTER", -half + m, half)
		t:SetSize(b - a, th)
	elseif side == 1 then
		t:SetPoint("CENTER", half, half - m)
		t:SetSize(th, b - a)
	elseif side == 2 then
		t:SetPoint("CENTER", half - m, -half)
		t:SetSize(b - a, th)
	else
		t:SetPoint("CENTER", -half, -half + m)
		t:SetSize(th, b - a)
	end
	t:Show()
end

local function RunSegs(g, t, lv)
	local segs = Segs(g)
	local S = (g.w or 36) + 4 -- 2 px para fora da borda do botão
	local half, P = S / 2, 4 * S
	local len = S * 0.3
	for i = 1, MAX_SEGS do
		local seg = segs[i]
		if i > lv.segs then
			for k = 1, 4 do seg[k]:Hide() end
		else
			local d = (t / lv.lap * P + (i - 1) * P / lv.segs) % P
			local side = math.floor(d / S) % 4
			local a = d - side * S
			local b = a + len
			local b1 = math.min(b, S)
			Place(seg[1], side, a, b1, half, lv.th)
			if lv.halo then Place(seg[3], side, a, b1, half, lv.th + 4) else seg[3]:Hide() end
			if b > S then
				Place(seg[2], (side + 1) % 4, 0, b - S, half, lv.th)
				if lv.halo then Place(seg[4], (side + 1) % 4, 0, b - S, half, lv.th + 4) else seg[4]:Hide() end
			else
				seg[2]:Hide()
				seg[4]:Hide()
			end
		end
	end
end

function CD.SizeGlow(g, w)
	local lv, look = Level(), Look()
	if g._sw == w and g._slook == look and g._slv == lv then return end
	g._sw, g._slook, g._slv = w, look, lv
	g.w = w
	local game, run = look == "game", look == "run"
	g.ring:SetSize(w * lv.ring, w * lv.ring)
	g.ring:SetShown(look == "pulse" or (run and lv.halo == true))
	g.ring2:SetShown(look == "pulse" and lv.ring2 ~= nil)
	if lv.ring2 then g.ring2:SetSize(w * lv.ring2, w * lv.ring2) end
	g.inner:SetShown(lv.inner == true)
	g.inner:SetSize(w, w)
	-- jogo: moldura 1,4x o botão; formiguinhas em 85% dela
	g.ants:SetShown(game)
	local a = w * 1.4 * 0.85 * (lv.antsK or 1)
	g.ants:SetSize(a, a)
	g.outer:SetShown(game and lv.outer ~= nil)
	g.outer:SetSize(w * 1.4, w * 1.4)
	if not run then HideSegs(g) end
end

-- anima um brilho (chamado a cada quadro)
function CD.PulseGlow(g, t)
	local lv = Level()
	local w = g.w or 36
	local s = 0.5 + 0.5 * math.sin(t * lv.speed)
	local look = Look()
	if look == "game" then
		Ants(g.ants, t)
		g.ants:SetAlpha(lv.ants)
		if lv.outer then g.outer:SetAlpha(lv.outer + 0.15 * s) end
		g.inner:SetAlpha(0.2 + 0.2 * s)
	elseif look == "run" then
		-- luz correndo + um halo fraco parado em volta
		g.ring:SetSize(w * 1.5, w * 1.5)
		g.ring:SetAlpha(0.25 + 0.15 * s)
		g.inner:SetAlpha(0.25 + 0.25 * s)
		RunSegs(g, t, lv)
	else
		-- pulsando: cresce, encolhe e acende/apaga
		local a = lv.lo + (lv.hi - lv.lo) * s
		local k = 1 + 0.18 * s
		g.ring:SetSize(w * lv.ring * k, w * lv.ring * k)
		g.ring:SetAlpha(a)
		if lv.ring2 then g.ring2:SetSize(w * lv.ring2 * k, w * lv.ring2 * k) end
		g.ring2:SetAlpha(a)
		g.inner:SetAlpha(a * 0.6)
	end
end

------------------------------------------------------------------------
-- Número e brilho por cima dos botões
------------------------------------------------------------------------
local font
local function CountFont()
	if font then return font end
	font = CreateFont("EngenhocaCooldownFont")
	font:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 16, "OUTLINE")
	font:SetTextColor(1, 0.95, 0.6)
	return font
end

local overlays = {} -- botão -> nosso quadro

local function Overlay(btn)
	local o = overlays[btn]
	if o then return o end
	o = CreateFrame("Frame", nil, btn.tioBar and (btn.vis or btn) or UIParent)
	o.btn = btn
	o:SetAllPoints(btn)
	o:Hide()
	o.cdWrap = CreateFrame("Frame", nil, o)
	o.cdWrap:SetAllPoints()
	o.cd = CreateFrame("Cooldown", nil, o.cdWrap, "CooldownFrameTemplate")
	o.cd:SetAllPoints()
	-- nos botões do jogo só o número (o escurecido girando já é deles);
	-- na nossa barra, o escurecido também
	o.bar = btn.tioBar == true
	pcall(o.cd.SetDrawSwipe, o.cd, o.bar)
	pcall(o.cd.SetDrawEdge, o.cd, false)
	pcall(o.cd.SetDrawBling, o.cd, false)
	pcall(o.cd.SetHideCountdownNumbers, o.cd, false)
	pcall(o.cd.SetCountdownFont, o.cd, "EngenhocaCooldownFont")
	-- brilho dourado de "pronta"
	o.glow = CreateFrame("Frame", nil, o)
	o.glow:SetAllPoints()
	-- (aceso só quando dá para usar: mana/energia/fúria, postura, depois de matar...)
	o.usable = CreateFrame("Frame", nil, o.glow)
	o.usable:SetAllPoints()
	-- (de interromper: aceso só com o alvo lançando algo que dá para cortar)
	o.gate = CreateFrame("Frame", nil, o.usable)
	o.gate:SetAllPoints()
	o.ready = CreateFrame("Frame", nil, o.gate) -- (aceso só quando pronta)
	o.ready:SetAllPoints()
	o.g = CD.MakeGlow(o.ready, GOLD)
	o.ring = o.g.ring
	-- brilho do proc/DoT (só aparece se tiver recurso para usar e estiver fora de recarga)
	o.auraUse = CreateFrame("Frame", nil, o)
	o.auraUse:SetAllPoints()
	o.auraGate = CreateFrame("Frame", nil, o.auraUse)
	o.auraGate:SetAllPoints()
	o.aura = CreateFrame("Frame", nil, o.auraGate)
	o.aura:SetAllPoints()
	o.aura:SetAlpha(0)
	o.ag = CD.MakeGlow(o.aura, BLUE)
	overlays[btn] = o
	return o
end

local inCombat = false
local testUntil, auraTestUntil = 0, 0
local function GlowOn()
	local d = D()
	return d.glow and (d.glowWhen == "always" or inCombat)
end

-- dá para usar agora? (mana, energia ou fúria; postura certa; Ímpeto da
-- Vitória só depois de matar...). true / false / secreto / nil (não sabe)
local function SpellUsable(id)
	if C_Spell and C_Spell.IsSpellUsable then
		local ok, u = pcall(C_Spell.IsSpellUsable, id)
		if ok then return u end
		return nil
	end
	local fn = rawget(_G, "IsUsableSpell")
	if fn then
		local name = SpellName(id)
		local ok, u = pcall(fn, name or id)
		if ok and not IsSecret(u) then return u == true or u == 1 end
		if ok then return u end
	end
end
CD.SpellUsable = SpellUsable

local function ApplyBoolAlpha(frame, val)
	if not frame then return end
	if val == nil then
		frame:SetAlpha(1)
	elseif IsSecret(val) then
		if not pcall(frame.SetAlphaFromBoolean, frame, val, 1, 0) then frame:SetAlpha(1) end
	else
		frame:SetAlpha(val and 1 or 0)
	end
end

-- o brilho de "pronta", procs/DoTs e lembretes só acendem se houver recurso para usar
-- (mana, fúria, energia, postura... o jogo resolve sozinho se vier secreto)
local function UsablePaint(o)
	if not o.usable then return end
	local u = SpellUsable(o.spell)
	local testing = GetTime() < auraTestUntil
	ApplyBoolAlpha(o.usable, u)
	ApplyBoolAlpha(o.auraUse, testing and true or u)
	ApplyBoolAlpha(o.remUse, testing and true or u)
	ApplyBoolAlpha(o.remInUse, testing and true or u)
	if o.bar and o.btn and o.btn.artUse then
		if o.onlyLit and not o.native then
			ApplyBoolAlpha(o.btn.artUse, testing and true or u)
		elseif o.remMode and not testing then
			-- lembrete na luta (buff que o jogo esconde): sem recurso, o ícone fica apagado
			local a = o.btn.artUse
			if u == nil then a:SetAlpha(1)
			elseif IsSecret(u) then
				if not pcall(a.SetAlphaFromBoolean, a, u, 1, 0.35) then a:SetAlpha(1) end
			else a:SetAlpha(u and 1 or 0.35) end
		else
			o.btn.artUse:SetAlpha(1)
		end
	end
end
CD.UsablePaint = UsablePaint

-- habilidade só de interromper (Murro, Chute...): acende só quando o alvo
-- (ou o foco) está lançando algo que dá para cortar. Secreto: o jogo decide.
local function GatePaint(o)
	if not o.gate then return end
	local Cut = NS.Cut
	if not (Cut and Cut.IsPureInterrupt and Cut.CastOf and Cut.IsPureInterrupt(o.spell)) then
		o.gate:SetAlpha(1)
		return
	end
	local name, ni = Cut.CastOf("target")
	if name == nil then name, ni = Cut.CastOf("focus") end
	if name == nil then
		o.gate:SetAlpha(0)
	elseif IsSecret(ni) then
		if not pcall(o.gate.SetAlphaFromBoolean, o.gate, ni, 0, 1) then o.gate:SetAlpha(1) end
	else
		o.gate:SetAlpha(ni and 0 or 1)
	end
end
CD.GatePaint = GatePaint
do
	local gev = CreateFrame("Frame")
	for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_START",
		"UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",
		"UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
		if not pcall(gev.RegisterUnitEvent, gev, e, "target", "focus") then pcall(gev.RegisterEvent, gev, e) end
	end
	pcall(gev.RegisterEvent, gev, "PLAYER_TARGET_CHANGED")
	pcall(gev.RegisterEvent, gev, "PLAYER_FOCUS_CHANGED")
	gev:SetScript("OnEvent", function(_, event, unit)
		if not NS.db then return end
		if unit and unit ~= "target" and unit ~= "focus" then return end
		for _, o in pairs(overlays) do
			if o:IsShown() then GatePaint(o) end
		end
	end)
end

-- recarga de uma habilidade num dos nossos quadros
local function Paint(o)
	local id = o.spell
	if not id then return end
	if not (o.picked or o.bar or o.rule) then
		o.cd:Clear()
		return
	end
	UsablePaint(o)
	GatePaint(o)
	local okC, info = pcall(C_Spell.GetSpellCooldown, id)
	-- só a recarga global (1,5 s de toda magia): deixa como está
	if okC and type(info) == "table" and not IsSecret(info.isOnGCD) and info.isOnGCD then return end
	local okD, dur = pcall(C_Spell.GetSpellCooldownDuration, id)
	if not (okD and dur) then return end
	local look = o.bar and BarCfg().cdLook or "normal"
	local hideCd = o.bar and (look == "hide" or o.onlyLit)
	if o.bar then
		-- barra: no modo "Some" ou botão de proc/DoT ("só quando acender"),
		-- não desenha número nem escurecido (em recarga ele some até ficar pronto)
		if hideCd then
			pcall(o.cd.SetHideCountdownNumbers, o.cd, true)
			pcall(o.cd.SetDrawSwipe, o.cd, false)
			o.cd:Clear()
		else
			pcall(o.cd.SetHideCountdownNumbers, o.cd, not D().numbers)
			pcall(o.cd.SetDrawSwipe, o.cd, true)
			pcall(o.cd.SetCooldownFromDurationObject, o.cd, dur)
		end
	elseif o.picked and D().numbers then
		pcall(o.cd.SetCooldownFromDurationObject, o.cd, dur)
	else
		o.cd:Clear()
	end
	local okZ, zero = pcall(dur.IsZero, dur)
	if okZ then
		pcall(o.ready.SetAlphaFromBoolean, o.ready, zero, 1, 0)
		if o.remInCd then pcall(o.remInCd.SetAlphaFromBoolean, o.remInCd, zero, 1, 0) end
		if o.auraGate then
			if GetTime() < auraTestUntil then
				o.auraGate:SetAlpha(1)
			else
				pcall(o.auraGate.SetAlphaFromBoolean, o.auraGate, zero, 1, 0)
			end
		end
	end
	if o.bar and okZ and o.btn.art then
		if o.onlyLit and not o.native then
			if GetTime() < auraTestUntil then
				o.btn.art:SetAlpha(1)
			else
				pcall(o.btn.art.SetAlphaFromBoolean, o.btn.art, zero, 1, 0)
			end
			if o.cdWrap then o.cdWrap:SetAlpha(0) end
		elseif not (o.native and o.onlyLit) then
			local low = look == "hide" and 0 or look == "dim" and 0.3 or 1
			-- (lembrete na luta, buff que o jogo esconde: em recarga fica apagado)
			if o.remMode and low > 0.35 then low = 0.35 end
			pcall(o.btn.art.SetAlphaFromBoolean, o.btn.art, zero, 1, low)
			pcall(o.cdWrap.SetAlphaFromBoolean, o.cdWrap, zero, 1, low)
		end
	elseif o.cdWrap and not (o.native and o.onlyLit) then
		o.cdWrap:SetAlpha(1)
	end
end

-- barra: longe do alvo (sem alcance para a habilidade) fica apagada ou some.
-- O jogo diz o alcance; se vier secreto, ele mesmo decide o alfa.
local function RangePaint(o)
	local vis = o.btn and o.btn.vis
	if not vis then return end
	local look = BarCfg().rangeLook or "normal"
	if look == "normal" or not o.spell or o.btn.tioRemind then
		vis:SetAlpha(1)
		return
	end
	local low = look == "hide" and 0 or 0.3
	local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(o.spell)
	-- a habilidade usa alcance (precisa de alvo)?
	local has
	if C_Spell and C_Spell.SpellHasRange then
		local ok, v = pcall(C_Spell.SpellHasRange, o.spell)
		if ok and not IsSecret(v) then has = v end
	elseif SpellHasRange then
		local ok, v = pcall(SpellHasRange, name)
		if ok and not IsSecret(v) then has = (v == 1 or v == true) end
	end
	-- de ajuda (cura...): sem alvo que sirva, o jogo usa em você; não some
	local helpful
	if C_Spell and C_Spell.IsSpellHelpful then
		local ok, v = pcall(C_Spell.IsSpellHelpful, o.spell)
		if ok and not IsSecret(v) then helpful = v end
	elseif IsHelpfulSpell then
		local ok, v = pcall(IsHelpfulSpell, name)
		if ok and not IsSecret(v) then helpful = (v == 1 or v == true) end
	end
	-- sem alvo: habilidade que precisa de alvo também fica "longe"
	if not (UnitExists and UnitExists("target")) then
		vis:SetAlpha((has and not helpful) and low or 1)
		return
	end
	local ok, r
	if C_Spell and C_Spell.IsSpellInRange then
		ok, r = pcall(C_Spell.IsSpellInRange, o.spell, "target")
	elseif IsSpellInRange then
		local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(o.spell)
		ok, r = pcall(IsSpellInRange, name, "target")
		if ok and not IsSecret(r) and r ~= nil then r = (r == 1 or r == true) end
	end
	if not ok then vis:SetAlpha(1) return end
	if IsSecret(r) then
		if not pcall(vis.SetAlphaFromBoolean, vis, r, 1, low) then vis:SetAlpha(1) end
	elseif r == nil then
		-- o jogo não dá alcance: habilidade sem alvo (em volta...) aparece;
		-- de alvo, mas que não serve nesse (ex.: Martelo em você mesmo), fica "longe"
		vis:SetAlpha((has and not helpful) and low or 1)
	else
		vis:SetAlpha(r and 1 or low)
	end
end
CD.RangePaint = RangePaint
-- trocou de alvo: confere o alcance na hora (sem esperar o relógio)
do
	local rev = CreateFrame("Frame")
	pcall(rev.RegisterEvent, rev, "PLAYER_TARGET_CHANGED")
	rev:SetScript("OnEvent", function()
		if not NS.db then return end
		for _, o in pairs(overlays) do
			if o:IsShown() and o.btn and o.btn.tioBar then RangePaint(o) end
		end
	end)
end

------------------------------------------------------------------------
-- Buffs: está ativo? com quantas cargas?
------------------------------------------------------------------------
local curves = {}
-- curva "degrau": menos de N cargas = 0 (apagado), N ou mais = 1 (aceso)
local function StepCurve(need)
	if curves[need] ~= nil then return curves[need] or nil end
	local c
	local ok = C_CurveUtil and C_CurveUtil.CreateCurve and pcall(function()
		c = C_CurveUtil.CreateCurve()
		c:AddPoint(0, 0)
		c:AddPoint(need - 1, 0)
		c:AddPoint(need, 1)
		c:AddPoint(1000, 1)
	end)
	curves[need] = ok and c or false
	return curves[need] or nil
end

local function FindAura(r)
	if not C_UnitAuras then return nil end
	if C_UnitAuras.GetPlayerAuraBySpellID then
		local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, r.aura)
		if ok and a ~= nil then return a end
	end
	if r.auraName and C_UnitAuras.GetAuraDataBySpellName then
		local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", r.auraName, "HELPFUL")
		if ok and a ~= nil then return a end
	end
end

local lastRead = {} -- para o /engenhoca buffs

-- o alvo tem o SEU efeito com este nome? (o de outro jogador não conta)
-- este efeito é seu? true / false / nil (o jogo escondeu)
local function Mine(a)
	local ok, v = pcall(function()
		local fromMe, src = a.isFromPlayerOrPlayerPet, a.sourceUnit
		if not IsSecret(fromMe) and fromMe == true then return true end
		if not IsSecret(src) and (src == "player" or src == "pet" or src == "vehicle") then return true end
		if IsSecret(fromMe) and IsSecret(src) then return nil end
		return false
	end)
	if ok then return v end
end

-- Acompanhamento de DoTs ("falta no alvo") em combate:
-- no Forever, em combate os nomes dos debuffs do alvo ficam secretos, então
-- C_UnitAuras não consegue confirmar se o seu DoT está lá. Mantemos um relógio
-- próprio a partir dos seus lançamentos (UNIT_SPELLCAST_SUCCEEDED), usando a
-- duração real já observada no alvo, a descrição do feitiço ou um valor padrão.
local TargetDotLeft, SyncObservedAura
do
	local DOT_FALLBACK = {
		[8050] = 12,  -- Choque Flamejante
		[589] = 18, [2944] = 24, [34914] = 15,
		[172] = 18, [348] = 15, [980] = 24, [603] = 60, [18265] = 30, [30108] = 18,
		[1490] = 300, [704] = 120, [17862] = 300,
		[8921] = 12, [5570] = 12, [1822] = 9, [1079] = 12, [33876] = 12, [33878] = 12, [770] = 40, [99] = 30,
		[1978] = 15, [1130] = 120,
		[772] = 15, [7386] = 30, [1160] = 30, [6343] = 30,
		[1943] = 12, [703] = 18, [8647] = 30,
		[20271] = 20, [44457] = 12,
	}
	local observedDur = {} -- [nome] = segundos (lido direto de C_UnitAuras quando não está secreto)
	local parsedDur = {}   -- [spellID] = segundos ou false (lido da descrição do feitiço)
	local fallbackByName
	local dotByGuid = {}   -- [guid] = { [nome] = exp }
	local curDots = {}     -- [nome] = exp (do alvo atual, mesmo quando o GUID é secreto)
	local sentTarget = {}  -- [castGUID] = nome do alvo de UNIT_SPELLCAST_SENT

	local function PlainStr(v)
		if type(v) == "string" and not IsSecret(v) and v ~= "" then return v end
	end
	local function TargetGuid()
		if not UnitGUID then return nil end
		local ok, g = pcall(UnitGUID, "target")
		return ok and PlainStr(g) or nil
	end
	local function TargetName()
		if not UnitName then return nil end
		local ok, n = pcall(UnitName, "target")
		return ok and PlainStr(n) or nil
	end
	local function ParseDescDuration(id)
		if not id then return nil end
		if parsedDur[id] ~= nil then return parsedDur[id] or nil end
		if not (C_Spell and C_Spell.GetSpellDescription) then return nil end
		local ok, raw = pcall(C_Spell.GetSpellDescription, id)
		if not (ok and type(raw) == "string" and raw ~= "" and not IsSecret(raw)) then
			if C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, id) end
			return nil
		end
		local txt = raw:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("(%d),(%d)", "%1.%2"):lower()
		local minPats = {
			"ao longo de%s+(%d+%.?%d*)%s*min",
			"durante%s+(%d+%.?%d*)%s*min",
			"por%s+(%d+%.?%d*)%s*min",
			"over%s+(%d+%.?%d*)%s*min",
			"for%s+(%d+%.?%d*)%s*min",
			"lasts%s+(%d+%.?%d*)%s*min",
		}
		for _, pat in ipairs(minPats) do
			local m = tonumber(txt:match(pat))
			if m and m > 0 and m <= 15 then
				parsedDur[id] = m * 60
				return parsedDur[id]
			end
		end
		local secPats = {
			"ao longo de%s+(%d+%.?%d*)%s*s",
			"durante%s+(%d+%.?%d*)%s*s",
			"por%s+(%d+%.?%d*)%s*s",
			"over%s+(%d+%.?%d*)%s*sec",
			"for%s+(%d+%.?%d*)%s*sec",
			"lasts%s+(%d+%.?%d*)%s*sec",
			"em%s+(%d+%.?%d*)%s*s",
			"en%s+(%d+%.?%d*)%s*s",
		}
		for _, pat in ipairs(secPats) do
			local s = tonumber(txt:match(pat))
			if s and s >= 3 and s <= 600 then
				parsedDur[id] = s
				return s
			end
		end
		parsedDur[id] = false
		return nil
	end
	local function FallbackDur(name, baseID)
		if baseID and DOT_FALLBACK[baseID] then return DOT_FALLBACK[baseID] end
		if not fallbackByName then
			fallbackByName = {}
			for sid, sec in pairs(DOT_FALLBACK) do
				local n = SpellName(sid)
				if n then fallbackByName[n] = sec end
			end
		end
		return (name and fallbackByName[name]) or 12
	end
	local function DotDuration(name, castID, baseID)
		if name and observedDur[name] then return observedDur[name] end
		return ParseDescDuration(castID) or ParseDescDuration(baseID) or FallbackDur(name, baseID)
	end
	local function MatchingMissingRule(name)
		if not (NS.db and name) then return nil end
		for _, r in ipairs(Rules()) do
			if r.kind == "missing" then
				local rn = r.auraName or SpellName(r.aura)
				if rn == name then return r end
			end
		end
	end
	SyncObservedAura = function(name, a)
		if not (name and a) then return end
		local ok, dur, exp = pcall(function() return a.duration, a.expirationTime end)
		if not ok then return end
		if type(dur) == "number" and not IsSecret(dur) and dur >= 3 and dur <= 600 then
			observedDur[name] = dur
		end
		if type(exp) == "number" and not IsSecret(exp) and exp > GetTime() then
			curDots[name] = exp
			local g = TargetGuid()
			if g then
				dotByGuid[g] = dotByGuid[g] or {}
				dotByGuid[g][name] = exp
			end
		end
	end
	TargetDotLeft = function(name)
		if not name then return nil end
		local now = GetTime()
		local g = TargetGuid()
		if g and dotByGuid[g] then
			local exp = dotByGuid[g][name]
			if exp and exp > now then return exp - now end
		end
		local exp = curDots[name]
		if exp and exp > now then return exp - now end
		return nil
	end
	local function RepaintMissing()
		for _, o in pairs(overlays) do
			if o:IsShown() and o.rule and o.rule.kind == "missing" then
				local a = CD.AuraAlpha(o.rule)
				if not pcall(o.aura.SetAlpha, o.aura, a) then o.aura:SetAlpha(1) end
				local onlyLit = o.bar and o.rule and not o.picked and BarCfg().procs == "lit"
				if onlyLit and not pcall(o.btn.SetAlpha, o.btn, a) then o.btn:SetAlpha(1) end
			end
		end
	end
	local dev = CreateFrame("Frame")
	pcall(dev.RegisterUnitEvent or dev.RegisterEvent, dev, "UNIT_SPELLCAST_SENT", "player")
	pcall(dev.RegisterUnitEvent or dev.RegisterEvent, dev, "UNIT_SPELLCAST_SUCCEEDED", "player")
	pcall(dev.RegisterEvent, dev, "PLAYER_TARGET_CHANGED")
	pcall(dev.RegisterEvent, dev, "PLAYER_REGEN_ENABLED")
	dev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
		if not NS.db then return end
		if event == "PLAYER_TARGET_CHANGED" then
			wipe(curDots)
			local g = TargetGuid()
			if g and dotByGuid[g] then
				local now = GetTime()
				for n, exp in pairs(dotByGuid[g]) do
					if exp > now then curDots[n] = exp end
				end
			end
			return
		end
		if event == "PLAYER_REGEN_ENABLED" then
			local now = GetTime()
			for g, t in pairs(dotByGuid) do
				local any = false
				for n, exp in pairs(t) do
					if exp <= now then t[n] = nil else any = true end
				end
				if not any then dotByGuid[g] = nil end
			end
			wipe(sentTarget)
			return
		end
		if a1 ~= "player" then return end
		if event == "UNIT_SPELLCAST_SENT" then
			local tname, cguid = PlainStr(a2), PlainStr(a3)
			if cguid and tname then sentTarget[cguid] = tname end
			return
		end
		-- UNIT_SPELLCAST_SUCCEEDED(unit, castGUID, spellID)
		local cguid = PlainStr(a2)
		local sent = cguid and sentTarget[cguid] or nil
		if cguid then sentTarget[cguid] = nil end
		local spellID = a3
		if IsSecret(spellID) or type(spellID) ~= "number" then return end
		local name = SpellName(spellID)
		local rule = MatchingMissingRule(name)
		if not rule then return end
		if not (UnitExists and UnitExists("target")) then return end
		if UnitCanAttack and not UnitCanAttack("player", "target") then return end
		if UnitIsDeadOrGhost and UnitIsDeadOrGhost("target") then return end
		local curName = TargetName()
		if sent and curName and sent ~= curName then return end
		local exp = GetTime() + DotDuration(name, spellID, rule.aura)
		curDots[name] = exp
		local g = TargetGuid()
		if g then
			dotByGuid[g] = dotByGuid[g] or {}
			dotByGuid[g][name] = exp
		end
		RepaintMissing()
	end)
end

-- o alvo tem o SEU efeito? true / false / nil (não deu para ler).
-- Confere pelo nome (qualquer patente) ou pelo número do feitiço.
local function TargetHasMine(name, id)
	local U = C_UnitAuras
	if U.GetAuraDataBySpellName then
		local ok, a = pcall(U.GetAuraDataBySpellName, "target", name, "HARMFUL|PLAYER")
		if ok and a ~= nil then
			SyncObservedAura(name, a)
			return true, "achou pelo nome"
		end
	end
	local unknown = false
	if U.GetAuraDataByIndex then
		for i = 1, 40 do
			local ok, a = pcall(U.GetAuraDataByIndex, "target", i, "HARMFUL")
			if not ok then
				unknown = true
				break
			end
			if a == nil then break end
			local okN, n, sid = pcall(function() return a.name, a.spellId end)
			if not okN or IsSecret(n) then
				unknown = true
			elseif n == name or (id and sid == id) then
				local m = Mine(a)
				if m == true then
					SyncObservedAura(name, a)
					return true, "achou na lista do alvo"
				end
				if m == nil then unknown = true end
			end
		end
	end
	if unknown then return nil, "o jogo escondeu os efeitos do alvo" end
	return false, "não está no alvo"
end
CD.TargetHasMine = TargetHasMine

-- regra "falta no alvo": 1 = alvo inimigo, vivo e sem o seu efeito
local function MissingAlpha(r)
	if not (UnitExists and UnitExists("target")) then return 0, "sem alvo" end
	if UnitCanAttack and not UnitCanAttack("player", "target") then return 0, "alvo não é inimigo" end
	if UnitIsDeadOrGhost and UnitIsDeadOrGhost("target") then return 0, "alvo morto" end
	if not C_UnitAuras then return 0, "sem leitura de efeitos" end
	local name = r.auraName or SpellName(r.aura)
	if not name then return 0, "nome desconhecido" end
	local has, how = TargetHasMine(name, r.aura)
	if has == true then return 0, "alvo já tem (" .. how .. ")" end
	if has == false then return 1, "falta no alvo" end
	-- em combate o jogo esconde os debuffs do alvo: usa o relógio dos seus lançamentos
	local left = TargetDotLeft(name)
	if left then return 0, ("alvo já tem (lançado, ~%.0fs)"):format(left) end
	return 1, "falta no alvo (combate)"
end

-- regra "efeito seu ativo": 1 = o seu efeito está no alvo ou em você
local function PresentAlpha(r)
	if not C_UnitAuras then return 0, "sem leitura de efeitos" end
	local name = r.auraName or SpellName(r.aura)
	if not name then return 0, "nome desconhecido" end
	if C_UnitAuras.GetAuraDataBySpellName then
		local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
		if ok and a ~= nil then return 1, "ativo em você" end
	end
	if UnitExists and UnitExists("target") and TargetHasMine(name, r.aura) == true then return 1, "ativo no alvo" end
	return 0, "não está ativo"
end

-- transparência do brilho desta regra (0 ou 1; pode vir secreta)
function CD.AuraAlpha(r)
	local ok, a, how = pcall(function()
		if r.kind == "missing" then return MissingAlpha(r) end
		if r.kind == "present" then return PresentAlpha(r) end
		local aura = FindAura(r)
		if aura == nil then return 0, "sem o buff" end
		local need = r.stacks or 1
		if need <= 1 then return 1, "ativo" end
		local n = aura.applications
		if not IsSecret(n) then
			return (tonumber(n) or 0) >= need and 1 or 0, "cargas " .. tostring(n)
		end
		local curve = StepCurve(need)
		if curve then
			local okE, v = pcall(curve.Evaluate, curve, n)
			if okE then return v, "cargas secretas (curva)" end
		end
		return 1, "cargas secretas (sem curva: acende com o buff ativo)"
	end)
	if not ok then
		lastRead[r] = "erro: " .. tostring(a)
		return 0
	end
	lastRead[r] = how
	return a
end

-- Sinal de proc do próprio jogo (o mesmo que acende os botões de proc):
-- não passa pela leitura dos buffs, que o jogo pode esconder em combate.
local nativeProc = {} -- [spellID] = true enquanto o jogo diz que tem proc
local procLog = {}    -- últimos avisos (para o /engenhoca buffs)
local function NativeProc(id)
	if not id then return false end
	if nativeProc[id] then return true end
	local name = SpellName(id)
	if name then
		for sid in pairs(nativeProc) do
			if SpellName(sid) == name then return true end
		end
	end
	local f = (C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed) or IsSpellOverlayed
	if f then
		local ok, v = pcall(function() return f(id) == true end)
		if ok and v then return true end
	end
	return false
end
CD.NativeProc = NativeProc

------------------------------------------------------------------------
-- Leitura feita pelo próprio jogo (quadro "AuraContainer" da Blizzard)
--
-- Por que precisa: no Forever, em combate, buffs como a Arma da Voragem
-- ficam "secretos": o addon não acha o buff nem as cargas (a busca volta
-- vazia). O jogo tem um quadro dele que acompanha um buff e mostra uma
-- "barra de cargas" só quando as cargas chegam no mínimo pedido. Quem
-- decide é o jogo, então funciona em combate. É o mesmo recurso que o
-- jogo libera para addons desde a 12.1.
--
-- Regra do jogo: enquanto os buffs estão secretos o addon não pode mexer
-- nesse quadro. Então ele é montado fora de combate (brilho, tamanho e
-- animação já prontos) e, em combate, só mostramos/escondemos o nosso
-- quadro de fora (o "suporte").
------------------------------------------------------------------------
local Native = {}
CD.Native = Native
local SLOT = "tio"
local PROC_ATLAS = "UI-HUD-ActionBar-Proc-Loop-Flipbook" -- brilho de proc dos botões do Forever
local nativeState, nativeWhy = nil, "ainda não usado"
local nativePending = false

-- o jogo está escondendo os buffs agora? (aí não deixa mexer no quadro dele)
function Native.Locked()
	if C_Secrets and C_Secrets.ShouldAurasBeSecret then
		local ok, v = pcall(C_Secrets.ShouldAurasBeSecret)
		if ok and not IsSecret(v) and v == true then return true end
	end
	return (InCombatLockdown and InCombatLockdown()) and true or false
end

function Native.State() return nativeState, nativeWhy end
function Native.Pending() nativePending = true end

-- pede ao jogo para mostrar a barra a partir de "need" cargas
-- (buff sem cargas conta 0: aí vale "0 ou mais", ou seja, ativo)
local function SetNeed(s, need)
	need = math.max(1, math.min(20, tonumber(need) or 1))
	local ok = pcall(s.f.SetApplicationBar, s.f, s.bar,
		{ minApplications = need > 1 and need or 0, maxApplications = need })
	if ok then s.stacks = need end
	return ok
end

-- quem o quadro olha: "player" = buff em você; "target" = o SEU debuff no
-- alvo inimigo (o jogo deixa filtrar pelo número só em inimigo)
local function Filter(unit) return unit == "target" and "HARMFUL|PLAYER" or "HELPFUL" end

-- quadro do jogo que acompanha o buff "aura" (em você) com "need" cargas.
-- holder = quadro nosso que segura tudo (é ele que some/aparece em combate)
-- (filt/cand: outro filtro, ex.: debuffs seus por tipo; aura vira só o nome do quadro)
function Native.New(holder, aura, need, unit, filt, cand)
	unit = unit or "player"
	if nativeState == false or not aura or Native.Locked() then return nil end
	if nativeState == nil then
		local load = (C_AddOns and C_AddOns.LoadAddOn) or LoadAddOn
		if load then pcall(load, "Blizzard_AuraContainer") end
	end
	local ok, c = pcall(CreateFrame, "AuraContainer", nil, holder, "CustomAuraContainerTemplate")
	if not (ok and c) then
		nativeState, nativeWhy = false, "o jogo não criou o quadro: " .. tostring(c)
		return nil
	end
	local s = { c = c, holder = holder }
	local okB, err = pcall(function()
		c:SetAllPoints(holder)
		if c.SetEditModePreviewEnabled then c:SetEditModePreviewEnabled(false) end
		c:SetUnit(unit)
		s.f = c:AddAuraSlot(SLOT, filt or Filter(unit), { candidateFilters = cand or { includeSpellIDs = { [aura] = true } } })
		s.f:SetAllPoints(c)
		s.bar = CreateFrame("StatusBar", nil, s.f)
		s.bar:SetAllPoints(s.f)
		-- sem dica do buff ao passar o mouse (e o clique passa para o jogo)
		if c.EnableMouse then pcall(c.EnableMouse, c, false) end
		if s.f.EnableMouse then pcall(s.f.EnableMouse, s.f, false) end
	end)
	if not okB or not (s.f and s.bar) or not SetNeed(s, need) then
		nativeState, nativeWhy = false, "erro ao montar: " .. tostring(err or "sem barra de cargas")
		pcall(c.Hide, c)
		return nil
	end
	s.aura, s.unit = aura, unit
	if unit == "target" then Native.targets[s] = true end
	nativeState, nativeWhy = true, "ok"
	return s
end

-- quadros que olham o alvo: o jogo não troca sozinho quando o alvo muda
Native.targets = setmetatable({}, { __mode = "k" })
function Native.Retarget()
	for s in pairs(Native.targets) do pcall(s.c.UpdateAllAuras, s.c) end
end

-- troca o buff, as cargas e/ou quem olha (só fora de combate)
-- como Native.New, mas se o jogo recusar o filtro não desliga o quadro dos outros recursos
function Native.NewSafe(...)
	local st0, why0 = nativeState, nativeWhy
	local s = Native.New(...)
	if not s and nativeState == false and st0 ~= false then nativeState, nativeWhy = st0, why0 end
	return s
end
-- troca o filtro do quadro (ex.: a lista de buffs de um totem); só fora de combate
function Native.SetCand(s, cand)
	if not s or Native.Locked() then return false end
	if not pcall(s.c.SetAuraSlotCandidateFilters, s.c, SLOT, cand) then return false end
	pcall(s.c.UpdateAllAuras, s.c)
	return true
end
function Native.Set(s, aura, need, unit)
	if Native.Locked() then return false end
	unit = unit or "player"
	if s.unit ~= unit then
		if not pcall(s.c.SetUnit, s.c, unit) then return false end
		if not pcall(s.c.SetAuraSlotFilterString, s.c, SLOT, Filter(unit)) then return false end
		s.unit = unit
		Native.targets[s] = unit == "target" or nil
	end
	need = math.max(1, math.min(20, tonumber(need) or 1))
	if s.aura ~= aura then
		if not pcall(s.c.SetAuraSlotCandidateFilters, s.c, SLOT, { includeSpellIDs = { [aura] = true } }) then return false end
		s.aura = aura
	end
	if s.stacks ~= need and not SetNeed(s, need) then return false end
	pcall(s.c.UpdateAllAuras, s.c)
	return true
end

function Native.Matches(s, aura, need, unit)
	return s ~= nil and s.aura == aura and s.unit == (unit or "player") and s.stacks == math.max(1, math.min(20, tonumber(need) or 1))
end

-- animação que o jogo toca sozinho (o addon não pode animar em combate)
local function Loop(s, anim)
	pcall(anim.Play, anim)
	if s.f.AddAuraShownAnimation then pcall(s.f.AddAuraShownAnimation, s.f, anim) end
end
Native.Loop = Loop

-- brilho de proc do jogo dentro da barra de cargas (aparece com ela)
function Native.Glow(s, color)
	local bar, g = s.bar, {}
	g.icon = bar:CreateTexture(nil, "ARTWORK") -- cópia do ícone (barra: "só quando acende")
	g.icon:SetPoint("TOPLEFT", 1, -1)
	g.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	g.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	g.icon:Hide()
	g.outer = bar:CreateTexture(nil, "OVERLAY", nil, 4)
	g.outer:SetTexture(ALERT_TEX)
	g.outer:SetTexCoord(0.0078125, 0.5078125, 0.27734375, 0.52734375)
	g.outer:SetBlendMode("ADD")
	g.outer:SetPoint("CENTER")
	g.loop = bar:CreateTexture(nil, "OVERLAY", nil, 6)
	g.loop:SetPoint("CENTER")
	local atlas = pcall(g.loop.SetAtlas, g.loop, PROC_ATLAS) and g.loop:GetAtlas() ~= nil
	g.loop:SetBlendMode("ADD")
	local anim = bar:CreateAnimationGroup()
	anim:SetLooping("REPEAT")
	local fb = anim:CreateAnimation("FlipBook")
	fb:SetTarget(g.loop)
	if atlas then
		fb:SetDuration(1)
		fb:SetFlipBookRows(6)
		fb:SetFlipBookColumns(5)
		fb:SetFlipBookFrames(30)
		fb:SetFlipBookFrameWidth(0)
		fb:SetFlipBookFrameHeight(0)
	else -- (sem o desenho novo: as "formiguinhas" antigas)
		g.loop:SetTexture(ANTS_TEX)
		fb:SetDuration(0.66)
		fb:SetFlipBookRows(5)
		fb:SetFlipBookColumns(5)
		fb:SetFlipBookFrames(22)
		fb:SetFlipBookFrameWidth(48)
		fb:SetFlipBookFrameHeight(48)
	end
	local pulse = bar:CreateAnimationGroup()
	pulse:SetLooping("BOUNCE")
	local al = pulse:CreateAnimation("Alpha")
	al:SetTarget(g.outer)
	al:SetFromAlpha(0.35)
	al:SetToAlpha(0.75)
	al:SetDuration(0.6)
	Loop(s, anim)
	Loop(s, pulse)
	g.atlas = atlas
	Native.ColorGlow(g, color)
	return g
end

function Native.ColorGlow(g, color)
	g.outer:SetDesaturated(color ~= GOLD)
	g.loop:SetDesaturated(color ~= GOLD)
	if color == GOLD then
		g.outer:SetVertexColor(1, 1, 1)
		g.loop:SetVertexColor(1, 1, 1)
	else
		g.outer:SetVertexColor(color[1], color[2], color[3])
		g.loop:SetVertexColor(math.min(1, color[1] * 1.3), math.min(1, color[2] * 1.3), math.min(1, color[3] * 1.3))
	end
end

function Native.SizeGlow(g, w)
	-- como o jogo: o brilho é 1,4x o botão
	g.outer:SetSize(w * 1.4, w * 1.4)
	g.loop:SetSize(w * 1.4, w * 1.4)
end

-- liga a leitura do jogo neste quadro (botão de habilidade).
-- Para buff em você e "seu, ativo" no alvo (ex.: Ataque da Tempestade);
-- "falta no alvo" segue MissingAlpha (com acompanhamento de lançamentos em combate).
local function UseNative(o, rule, w, onlyLit)
	if not (rule and (rule.kind == nil or rule.kind == "present")) or nativeState == false then
		if o.hold then o.hold:Hide() end
		if o.native and o.bar and o.btn and o.btn.art then o.btn.art:SetAlpha(1) end
		o.native = false
		return
	end
	local unit = rule.kind == "present" and "target" or "player"
	local need = rule.stacks or 1
	if Native.Locked() then
		-- em combate não dá para montar nem mudar: vale o que já estava certo
		local ok = Native.Matches(o.nat, rule.aura, need, unit)
		if not ok then nativePending = true end
		if o.hold then o.hold:SetShown(ok) end
		o.native = ok
		return
	end
	local key = unit .. ":" .. rule.aura .. ":" .. need .. ":" .. w .. ":" .. tostring(onlyLit) .. ":" .. tostring(o.spell)
	if o.native and o.natKey == key then return end
	if not o.hold then
		o.hold = CreateFrame("Frame", nil, o.auraGate or o)
		o.hold:SetAllPoints()
		o.hold:SetFrameLevel(o:GetFrameLevel() + 5)
	end
	if not o.nat then
		o.nat = Native.New(o.hold, rule.aura, need, unit)
		if o.nat then o.nat.g = Native.Glow(o.nat, BLUE) end
	elseif not Native.Set(o.nat, rule.aura, need, unit) then
		o.native = false
		o.hold:Hide()
		return
	end
	if not o.nat then
		o.native = false
		o.hold:Hide()
		return
	end
	Native.SizeGlow(o.nat.g, w)
	o.nat.g.icon:SetTexture(o.spell and SpellIcon(o.spell) or nil)
	o.nat.g.icon:SetShown(onlyLit == true)
	o.hold:Show()
	o.native, o.natKey = true, key
end

------------------------------------------------------------------------
-- Lembrete de buff (barra de destaque): o botão aparece, com brilho
-- laranja, quando você está SEM o buff; some quando você tem.
------------------------------------------------------------------------
-- Encantamentos de arma do xamã: não são buff (ficam na arma). O jogo só
-- diz se a arma da mão principal tem algum encantamento.
local IMBUES = { 8017, 8024, 8033, 8232 } -- Arma de Rocha, de Labaredas, de Gelo, Fúria-do-vento
NS.DEFAULTS.imbues = {} -- magia que encanta a arma -> número do encantamento (aprendido ao lançar)
local function Learned() return NS.db and type(NS.db.imbues) == "table" and NS.db.imbues or {} end
-- pelo nome: é uma magia de encantar arma? (não olha o aprendido)
function CD.ImbueName(id)
	local n = SpellName(id)
	if not n then return false end
	for _, x in ipairs(IMBUES) do
		if x == id or SpellName(x) == n then return true end
	end
	local _, cls = UnitClass("player")
	return cls == "SHAMAN" and (n:find("^Arma ") or n:find(" Weapon$") or n:find("^Weapon ")) and true or false
end
local function IsImbue(id)
	if Learned()[id] then return true end
	local n = SpellName(id)
	for _, x in ipairs(IMBUES) do
		if x == id or (n and SpellName(x) == n) then return true end
	end
	-- (o Forever pode ter outros nomes/números: "Arma ..." / "... Weapon" do xamã)
	local _, cls = UnitClass("player")
	if cls == "SHAMAN" and n and (n:find("^Arma ") or n:find(" Weapon$") or n:find("^Weapon ")) then return true end
	return false
end
CD.IsImbue = IsImbue

-- encantamentos das armas agora: { mh = número, mhOn, oh = número, ohOn, mhLeft }
local function Enchants()
	if not GetWeaponEnchantInfo then return nil end
	local ok, hasMH, mhExp, _, mhID, hasOH, ohExp, _, ohID = pcall(GetWeaponEnchantInfo)
	if not ok or IsSecret(hasMH) or IsSecret(hasOH) then return nil end
	return { mhOn = hasMH == true or hasMH == 1, mh = not IsSecret(mhID) and mhID or nil,
		ohOn = hasOH == true or hasOH == 1, oh = not IsSecret(ohID) and ohID or nil,
		mhLeft = not IsSecret(mhExp) and mhExp or nil, ohLeft = not IsSecret(ohExp) and ohExp or nil }
end
CD.Enchants = Enchants

-- aprende: você lançou uma magia e logo depois a arma ganhou encantamento
-- (novo, ou com o tempo renovado) = essa magia encanta a arma (e qual)
do
	local before
	local lev = CreateFrame("Frame")
	pcall(lev.RegisterUnitEvent, lev, "UNIT_SPELLCAST_SENT", "player")
	pcall(lev.RegisterUnitEvent, lev, "UNIT_SPELLCAST_SUCCEEDED", "player")
	lev:SetScript("OnEvent", function(_, event, unit, a2, a3, a4)
		if not NS.db or unit ~= "player" then return end
		if event == "UNIT_SPELLCAST_SENT" then
			before = Enchants()
			return
		end
		local spellID = a3
		if IsSecret(spellID) or type(spellID) ~= "number" then return end
		local was = before
		local function Check()
			local now = Enchants()
			if not now then return end
			local function Fresh(on, id, left, pOn, pID, pLeft)
				if not on then return false end
				if not pOn then return true end
				if id and pID and id ~= pID then return true end
				return left and pLeft and left > pLeft + 10000 -- (tempo renovado)
			end
			local hit
			if Fresh(now.mhOn, now.mh, now.mhLeft, was and was.mhOn, was and was.mh, was and was.mhLeft) then hit = now.mh or true
			elseif Fresh(now.ohOn, now.oh, now.ohLeft, was and was.ohOn, was and was.oh, was and was.ohLeft) then hit = now.oh or true end
			-- (só magia de encantar arma: antes qualquer magia lançada na hora em que o
			-- encantamento renovava era anotada, e o ícone da arma saía errado)
			if hit and CD.ImbueName(spellID) then
				NS.db.imbues = type(NS.db.imbues) == "table" and NS.db.imbues or {}
				NS.db.imbues[spellID] = hit
			end
		end
		if C_Timer and C_Timer.After then C_Timer.After(0.5, Check) else Check() end
	end)
	-- limpa o que foi anotado errado antes (magias que não encantam arma)
	local clean = CreateFrame("Frame")
	clean:RegisterEvent("PLAYER_LOGIN")
	clean:SetScript("OnEvent", function()
		local function Run()
			local t = NS.db and NS.db.imbues
			if type(t) ~= "table" then return end
			for sp in pairs(t) do
				if type(sp) ~= "number" or (SpellName(sp) and not CD.ImbueName(sp)) then t[sp] = nil end
			end
		end
		if C_Timer and C_Timer.After then C_Timer.After(3, function() pcall(Run) end) else pcall(Run) end
	end)
end

-- Patentes do mesmo feitiço (números clássicos, da 1 à mais alta). No WoW
-- Forever em português algumas patentes têm outro nome: a 1 é "Inteligência
-- Arcana" e da 2 em diante "Intelecto Arcano". Pelo nome não dá para juntar.
local RANKS = {
	-- mago: Intelecto Arcano, Armadura de Gelo, de Gelo (Ice), Arcana (Mage), Amortecer e Ampliar Magia,
	-- Barreira de Gelo, Escudo de Mana, Proteção contra Fogo e contra Gelo
	{ 1459, 1460, 1461, 10156, 10157 }, { 168, 7300, 7301 }, { 7302, 7320, 10219, 10220 },
	{ 6117, 22782, 22783 }, { 604, 8450, 8451, 10173, 10174 }, { 1008, 8455, 10169, 10170 },
	{ 11426, 13031, 13032, 13033 }, { 1463, 8494, 8495, 10191, 10192, 10193 },
	{ 543, 8457, 8458, 10223, 10225 }, { 6143, 8461, 8462, 10177, 28609 },
	-- sacerdote: Palavra de Poder: Fortitude e Escudo, Fogo Interior, Proteção contra Sombra, Espírito Divino, as Preces
	{ 1243, 1244, 1245, 2791, 10937, 10938 }, { 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 },
	{ 588, 7128, 602, 1006, 10951, 10952 }, { 976, 10957, 10958 }, { 14752, 14818, 14819, 27841 },
	{ 21562, 21564 },
	-- druida: Marca do Selvagem, Espinhos, Dádiva do Selvagem
	{ 1126, 5232, 6756, 5234, 8907, 9884, 9885 }, { 467, 782, 1075, 8914, 9756, 9910 }, { 21849, 21850 },
	-- paladino: Bênçãos (Poder, Sabedoria, Luz, Santuário) e Selos (Retidão, Cruzado, Luz, Sabedoria, Comando)
	{ 19740, 19834, 19835, 19836, 19837, 19838, 25291 }, { 19742, 19850, 19852, 19853, 19854, 25290 },
	{ 19977, 19978, 19979 }, { 20911, 20912, 20913, 20914 }, { 25782, 25916 }, { 25894, 25918 },
	{ 20154, 20287, 20288, 20289, 20290, 20291, 20292, 20293 }, { 21082, 20162, 20305, 20306, 20307, 20308 },
	{ 20165, 20347, 20348, 20349 }, { 20166, 20356, 20357 }, { 20375, 20915, 20918, 20919, 20920 },
	-- bruxo: Pele e Armadura Demoníaca, Proteção Sombria
	{ 687, 696 }, { 706, 1086, 11733, 11734, 11735 }, { 6229, 11739, 11740, 28610 },
	-- guerreiro: Brado de Batalha
	{ 6673, 5242, 6192, 11549, 11550, 11551, 25289 },
	-- xamã: Escudo de Raios e as armas (Rocha, Língua de Fogo, Marca Gélida, Fúria dos Ventos)
	{ 324, 325, 905, 945, 8134, 10431, 10432 }, { 8017, 8018, 8019, 10399, 16314, 16315, 16316 },
	{ 8024, 8027, 8030, 16339, 16341, 16342 }, { 8033, 8038, 10456, 16355, 16356 }, { 8232, 8235, 10486, 16362 },
	-- caçador: Aspecto do Falcão, do Selvagem, Aura de Tiro Certeiro
	{ 13165, 14318, 14319, 14320, 14321, 14322, 25296 }, { 20043, 20190 }, { 19506, 20905, 20906 },
}
local RANK_OF = {}
for _, ch in ipairs(RANKS) do
	for _, rid in ipairs(ch) do RANK_OF[rid] = ch end
end
-- os nomes do buff em todas as patentes (o desta primeiro)
local buffNames = {}
local function BuffNames(id)
	local c = buffNames[id]
	if c then return c end
	local n = SpellName(id)
	local out, seen = {}, {}
	if n then out[1], seen[n] = n, true end
	local whole = n ~= nil
	for _, rid in ipairs(RANK_OF[id] or {}) do
		local rn = SpellName(rid)
		if rn and not seen[rn] then seen[rn] = true; out[#out + 1] = rn end
	end
	if whole then buffNames[id] = out end
	return out
end
CD.BuffNames = BuffNames
-- o mesmo feitiço? (o mesmo número, a mesma lista de patentes ou o mesmo nome)
local function SameSpell(a, b)
	if a == b then return true end
	if RANK_OF[a] and RANK_OF[a] == RANK_OF[b] then return true end
	local na = SpellName(a)
	return na ~= nil and na == SpellName(b)
end

-- buffs que não somam entre si: a versão de grupo e o pergaminho ocupam o mesmo
-- lugar (o jogo não deixa pôr um mais fraco por cima de um mais forte).
-- Número = quanto cada um dá (valores clássicos; os do WoW Forever batem no que foi visto)
local SAME_SLOT = {
	-- Intelecto: Intelecto Arcano, Brilho Arcano, Pergaminho de Intelecto
	{ [1459] = 2, [1460] = 7, [1461] = 15, [10156] = 22, [10157] = 31, [23028] = 31,
		[8096] = 4, [8097] = 8, [8098] = 12, [12176] = 16 },
	-- Vigor: Palavra de Poder: Fortitude, Prece de Fortitude, Pergaminho de Vigor
	{ [1243] = 3, [1244] = 8, [1245] = 20, [2791] = 32, [10937] = 43, [10938] = 54, [21562] = 43, [21564] = 54,
		[8099] = 4, [8100] = 8, [8101] = 12, [12178] = 16 },
	-- Espírito: Espírito Divino, Prece de Espírito, Pergaminho de Espírito
	{ [14752] = 17, [14818] = 23, [14819] = 33, [27841] = 40, [27681] = 40,
		[8112] = 3, [8113] = 7, [8114] = 11, [12177] = 15 },
	-- Marca e Dádiva do Selvagem (pela armadura)
	{ [1126] = 25, [5232] = 65, [6756] = 105, [5234] = 150, [8907] = 240, [9884] = 285, [9885] = 385,
		[21849] = 285, [21850] = 385 },
	-- Bênção de Poder e a Bênção Maior
	{ [19740] = 20, [19834] = 35, [19835] = 55, [19836] = 85, [19837] = 115, [19838] = 155, [25291] = 185,
		[25782] = 155, [25916] = 185 },
	-- Bênção de Sabedoria e a Bênção Maior
	{ [19742] = 10, [19850] = 15, [19852] = 20, [19853] = 25, [19854] = 30, [25290] = 33,
		[25894] = 30, [25918] = 33 },
}
local SLOT_OF = {}
for _, g in ipairs(SAME_SLOT) do
	for sid in pairs(g) do SLOT_OF[sid] = g end
end
-- a unidade já tem outro buff do mesmo lugar (pergaminho, versão de grupo) que não é
-- mais fraco que o seu? Aí não precisa lembrar. Mais fraco, o seu ainda substitui.
-- Sem saber quanto um dos dois dá, conta como coberto (o jogo recusaria igual).
local function CoveredByOther(id, unit)
	local g = SLOT_OF[id]
	local get = C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName
	if not (g and get) then return false end
	local mine, tried = {}, {}
	for _, bn in ipairs(BuffNames(id)) do mine[bn] = true end
	local my = g[id]
	for sid in pairs(g) do
		local n = SpellName(sid)
		if n and not mine[n] and not tried[n] then
			tried[n] = true
			local ok, a = pcall(get, unit, n, "HELPFUL")
			if ok and a ~= nil then
				-- quanto dá: pelo número do buff (patente do pergaminho), senão pelo valor do efeito
				local okV, asid, p1 = pcall(function()
					return a.spellId, type(a.points) == "table" and a.points[1] or nil
				end)
				local v
				if okV and type(asid) == "number" and not IsSecret(asid) then v = g[asid] end
				if not v and okV and type(p1) == "number" and not IsSecret(p1) and p1 > 0 then v = p1 end
				if not (my and v and v < my) then return true end
			end
		end
	end
	return false
end

-- o buff que esta habilidade põe em você (o que foi guardado ao escolher,
-- ou um buff com o mesmo nome que você já teve)
local function RemindInfo(id)
	local v = Reminders()[id]
	-- 1º o buff com o mesmo nome que você já teve (o número da patente que você usa
	-- de verdade); senão o guardado ao escolher (pode ser o da patente 1)
	local aura
	local want = {}
	for _, bn in ipairs(BuffNames(id)) do want[bn] = true end
	for _, s in ipairs(Seen()) do
		if s.name and want[s.name] then aura = s.id break end
	end
	if not aura and type(v) == "number" then aura = v end
	return aura, (aura == nil and IsImbue(id))
end

-- buffs conhecidos por classe (por ID base; confere pelo nome, então vale qualquer patente e idioma).
-- Assim os buffs da classe já aparecem em "Lembrar buffs" assim que estiverem na barra,
-- sem precisar apertar fora de combate antes.
local KNOWN_BUFFS = {
	WARRIOR = { 6673, 469, 1719, 12292, 18499, 2687, 12328, 20230, 871, 2565, 12975, 23920 },
	-- Escudo de Água: 408510 é o do WoW Forever (talento de Restauração); 24398/52127 são de outras versões
	SHAMAN = { 324, 408510, 24398, 52127, 974, 16166, 16188, 30823, 2825, 32182 },
	MAGE = { 1459, 23028, 168, 7302, 6117, 30482, 1463, 11426, 12042, 12043, 12472, 11129, 604, 1008 },
	PRIEST = { 1243, 21562, 588, 14752, 27681, 976, 27683, 17, 15286, 10060, 15473, 6346, 14751 },
	DRUID = { 1126, 21849, 467, 16864, 22812, 5217, 5229, 17116, 22842, 29166, 50334, 52610 },
	PALADIN = { 19740, 25782, 19742, 25894, 20217, 25898, 1038, 25895, 20911, 25899, 19977, 25890,
		25780, 20154, 20375, 21082, 20165, 20166, 20164, 31801, 31892, 20925, 20216, 31842, 31884, 53563, 53601 },
	WARLOCK = { 687, 706, 28176, 19028, 18788, 18288, 6229, 132, 5697 },
	HUNTER = { 13165, 13163, 13161, 5118, 13159, 20043, 34074, 19506, 3045, 19574, 19263 },
	ROGUE = { 5171, 5277, 13750, 13877, 2983, 14177, 31224, 14185, 36554 },
}
-- talentos/buffs exclusivos do WoW Forever (sem ID clássico): casados pelo nome da habilidade na barra
local KNOWN_BUFF_NAMES = {
	WARRIOR = { ["golpes imprudentes"] = true, ["reckless swings"] = true, ["reckless strikes"] = true },
	PALADIN = {
		["selo da fúria"] = true, ["selo de fúria"] = true, ["seal of fury"] = true,
		["baluarte do templário"] = true, ["templar's bulwark"] = true,
		["juramento de luz"] = true, ["juramento da luz"] = true, ["oath of light"] = true,
		["vigília da luz"] = true, ["vigília de luz"] = true, ["light's vigil"] = true,
	},
	WARLOCK = { ["pacto demoníaco"] = true, ["demonic pact"] = true },
}
-- totens de xamã: no jogo a maioria aplica buff com nome diferente do feitiço (ou fica só no espaço de totem),
-- então conferimos pelo GetTotemInfo(1..4) — funciona também em combate
local SHAMAN_TOTEMS = {
	8075, 8071, 5675, 5394, 8835, 8512, 8227, 3738, 30706,
	8177, 8143, 8184, 8181, 10595, 15107, 25908, 3599, 8190, 16190,
}
local function TotemNames()
	local _, class = UnitClass("player")
	if class ~= "SHAMAN" then return nil end
	if CD._totemNames then return CD._totemNames end
	if CD._totemPart and GetTime() < (CD._totemTry or 0) then return CD._totemPart end
	local by, nCount = {}, 0
	for _, sid in ipairs(SHAMAN_TOTEMS) do
		local n = SpellName(sid)
		if n then by[n] = sid; nCount = nCount + 1 end
	end
	-- (guarda mesmo se algum totem não existir neste jogo; antes refazia a cada pergunta.
	-- Faltando nomes, tenta de novo depois de 30 s)
	CD._totemPart, CD._totemTry = by, GetTime() + 30
	-- (completa, ou igual à tentativa anterior: os que faltam não existem neste jogo,
	-- como os totens do TBC no WoW Forever; antes refazia a cada 30 s para sempre)
	if nCount == #SHAMAN_TOTEMS or (nCount > 0 and nCount == CD._totemLast) then CD._totemNames = by end
	CD._totemLast = nCount
	return by
end
CD.TotemNames = TotemNames
local function IsTotemSpell(id)
	local by = TotemNames()
	local n = by and SpellName(id)
	return n ~= nil and by[n] ~= nil
end
local function HasTotem(id)
	if not GetTotemInfo then return nil end
	local name = SpellName(id)
	if not name then return false end
	for slot = 1, 4 do
		local ok, have, tname, _, dur = pcall(GetTotemInfo, slot)
		if ok and have and not IsSecret(tname) and type(tname) == "string" then
			if tname == name or tname:find(name, 1, true) == 1 then
				if IsSecret(dur) or type(dur) ~= "number" or dur > 0 then return true end
			end
		end
	end
	return false
end
local function KnownBuffNames()
	local _, class = UnitClass("player")
	local by = {}
	for _, sid in ipairs(KNOWN_BUFFS[class or ""] or {}) do
		local n = SpellName(sid)
		if n then by[n] = sid end
	end
	return by
end
-- buff seu de menos de 2 min (em segundos) conta como de luta
local SHORT_BUFF = 120
local function SeenByName(n)
	for _, s in ipairs(Seen()) do
		if s.name == n then return s end
	end
end

-- habilidades das suas barras que dá para lembrar: põem um buff em você
-- (buff conhecido da classe, totem de xamã, ou o nome bate com um buff que você já teve) ou encantam a arma (xamã)
local COMBAT_BUFF_IDS = {
	1719, 12292, 18499, 2687, 12328, 20230, 871, 2565, 12975, 23920,
	16166, 16188, 30823, 2825, 32182,
	12042, 12043, 12472, 11129, 1463, 11426,
	10060, 14751, 22812, 5217, 5229, 17116, 22842, 29166, 50334, 52610,
	20925, 20216, 31842, 31884, 18288, 6229,
	3045, 19574, 19263, 5171, 5277, 13750, 13877, 2983, 14177, 31224, 14185, 36554,
}
-- raciais que põem buff em você (Fúria Sangrenta, Berserk, Forma de Pedra, Percepção,
-- Fusão Sombria, Vontade dos Renegados, Dádiva dos Naaru, Encontrar Tesouro): ficam sempre no fim da fileira
CD.RACIALS = { 20572, 33697, 33702, 20554, 26296, 26297, 20594, 20600, 20580, 58984, 7744, 28880, 2481 }
-- rastreamento do minimapa (Encontrar Tesouro, Achar Ervas...): true/false ligado; nil = não é rastreamento
function CD.TrackingOn(id)
	local n = SpellName(id)
	if not n then return nil end
	-- (lembra por 30 s que uma magia NÃO é rastreamento: os lembretes perguntam isto a
	-- cada 0,25 s em combate)
	CD._notTrack = CD._notTrack or {}
	local nt = CD._notTrack[id]
	if nt and GetTime() < nt then return nil end
	local M = C_Minimap
	if M and M.GetNumTrackingTypes and M.GetTrackingInfo then
		local ok, num = pcall(M.GetNumTrackingTypes)
		if not ok or IsSecret(num) or type(num) ~= "number" then return nil end
		for i = 1, num do
			local ok2, a, _, c, _, _, f = pcall(M.GetTrackingInfo, i)
			if ok2 then
				local name, active, sid = a, c, f
				if type(a) == "table" then name, active, sid = a.name, a.active, a.spellID end
				if not (IsSecret(name) or IsSecret(sid) or IsSecret(active)) and (sid == id or name == n) then
					return active == true
				end
			end
		end
		CD._notTrack[id] = GetTime() + 30
		return nil
	end
	-- cliente antigo: um rastreamento só, conferido pelo ícone
	local tex = rawget(_G, "GetTrackingTexture")
	if tex and id == 2481 then
		local ok, t = pcall(tex)
		return ok and t ~= nil and not IsSecret(t) and t == SpellIcon(id)
	end
	return nil
end
function CD.IsRacial(id)
	local n = SpellName(id)
	if not n then return false end
	for _, sid in ipairs(CD.RACIALS) do
		if SpellName(sid) == n then return true end
	end
	return false
end
function CD.RemindGroupOf(id)
	local n = SpellName(id)
	if not n then return "buff" end
	local totemBy = TotemNames()
	if totemBy and totemBy[n] then return "totem" end
	if CD.IsRacial(id) then return "racial" end
	local low = n:lower()
	if low == "golpes imprudentes" or low == "reckless swings" or low == "reckless strikes"
		or low:find("bulwark", 1, true) or low:find("baluarte", 1, true) then
		return "combat"
	end
	for _, sid in ipairs(COMBAT_BUFF_IDS) do
		if SpellName(sid) == n then return "combat" end
	end
	-- fora das listas (ex.: versão do WoW Forever com outro número): buff seu curto
	-- (menos de 2 min) é de luta. Os da lista da classe (selos, Palavra de Poder:
	-- Escudo...) ficam onde sempre ficaram.
	if not KnownBuffNames()[n] then
		local s = SeenByName(n)
		if s and type(s.d) == "number" and s.d > 0 and s.d < SHORT_BUFF then return "combat" end
	end
	return "buff"
end

-- formas, posturas, auras do paladino, furtividade: ficam na barra de posturas, não são lembrete
local function FormNames()
	local by = {}
	local num = rawget(_G, "GetNumShapeshiftForms")
	local info = rawget(_G, "GetShapeshiftFormInfo")
	if not (num and info) then return by end
	local ok, count = pcall(num)
	if not ok or IsSecret(count) or type(count) ~= "number" then return by end
	for i = 1, count do
		local ok2, _, _, _, sid = pcall(info, i)
		local n = ok2 and type(sid) == "number" and not IsSecret(sid) and SpellName(sid)
		if n then by[n] = true end
	end
	return by
end
local function IsPassive(id)
	for _, fn in pairs({ a = C_Spell and C_Spell.IsSpellPassive or nil, b = rawget(_G, "IsPassiveSpell") }) do
		local ok, v = pcall(fn, id)
		if ok and not IsSecret(v) and v == true then return true end
	end
	return false
end
local function IsMountSpell(id)
	local MJ = C_MountJournal
	if not (MJ and MJ.GetMountFromSpell) then return false end
	local ok, v = pcall(MJ.GetMountFromSpell, id)
	return ok and v ~= nil and not IsSecret(v)
end
-- subiu de patente: a marca guardada na patente antiga passa para a nova
-- (e as marcas de outras patentes do mesmo feitiço saem: viravam lembrete repetido)
local function MoveMarkToRank(rem, id, n)
	local old
	for k in pairs(rem) do
		if k ~= id and SameSpell(k, id) then old = old or {}; old[#old + 1] = k end
	end
	for _, k in ipairs(old or {}) do
		if rem[id] == nil then rem[id] = rem[k] end
		rem[k] = nil
	end
end
function CD.RemindCandidates()
	local seenBy = {}
	for _, s in ipairs(Seen()) do
		if s.name then seenBy[s.name] = s.id end
	end
	local _, class = UnitClass("player")
	local knownBy = KnownBuffNames()
	local knownNames = KNOWN_BUFF_NAMES[class or ""]
	local totemBy = TotemNames()
	local rem = Reminders()
	local out, outSeen = {}, {}
	for _, id in ipairs(CD.BarSpells()) do
		local n = SpellName(id)
		local low = n and n:lower()
		local byName = low and knownNames and knownNames[low] or false
		local isTotem = totemBy and n and totemBy[n] ~= nil
		if n and (seenBy[n] or knownBy[n] or byName or isTotem or IsImbue(id) or rem[id] or CD.IsRacial(id)) then
			-- na barra pode estar uma patente velha (Inteligência Arcana 1 = +2):
			-- o lembrete lança a mais alta que você conhece
			-- (a marca feita em outra patente passa para esta)
			local best = CD.BestRank(n, id) or id
			MoveMarkToRank(rem, best, n)
			if not outSeen[best] then
				outSeen[best] = true
				out[#out + 1] = {
					id = best,
					aura = seenBy[n] or (type(rem[best]) == "number" and rem[best]) or knownBy[n] or (byName and best) or nil,
					group = CD.RemindGroupOf(best),
				}
			end
		end
	end
	-- buffs da classe que você conhece, mesmo fora das barras (ex.: Escudo de
	-- Raios/Água do xamã): é justamente o que se esquece de renovar. Os de luta
	-- (Fúria do Xamã, Heroísmo...) só aparecem se estiverem na barra.
	local have = {}
	-- (todas as patentes: "Inteligência Arcana" na barra já cobre "Intelecto Arcano")
	local function Have(id)
		for _, bn in ipairs(BuffNames(id)) do have[bn] = true end
	end
	for _, o in ipairs(out) do Have(o.id) end
	-- e a sua racial (se põe buff), mesmo fora das barras
	local extra = {}
	for _, sid in ipairs(KNOWN_BUFFS[class or ""] or {}) do extra[#extra + 1] = sid end
	for _, sid in ipairs(CD.RACIALS) do extra[#extra + 1] = sid end
	for _, sid in ipairs(extra) do
		local n = SpellName(sid)
		local g = n and not have[n] and CD.RemindGroupOf(sid)
		if g == "buff" or g == "racial" then
			local id = CD.BestRank(n, sid)
			if id and not have[SpellName(id) or n] then
				have[n] = true
				Have(id)
				MoveMarkToRank(rem, id, n)
				out[#out + 1] = { id = id, aura = seenBy[n] or (type(rem[id]) == "number" and rem[id]) or knownBy[n] or (g == "racial" and sid) or nil, group = g }
			end
		end
	end
	-- buffs seus que você já teve, de um feitiço que você conhece, mesmo sem estar nas
	-- listas por número: no WoW Forever vários vêm com outro número (Escudo de Água é
	-- o talento 408510), e assim vale para qualquer classe. Ficam de fora os de luta
	-- (curtos), os lançados por outros, formas/posturas, montarias, rastreamentos e passivos.
	local forms
	for _, s in ipairs(Seen()) do
		local n = s.name
		local short = type(s.d) == "number" and s.d > 0 and s.d < SHORT_BUFF
		if type(n) == "string" and not have[n] and s.mine ~= false and not short then
			forms = forms or FormNames()
			local id = not forms[n] and CD.BestRank(n, nil)
			if id and not IsPassive(id) and not IsMountSpell(id) and not IsTotemSpell(id)
				and not CD.IsRacial(id) and CD.TrackingOn(id) == nil and CD.RemindGroupOf(id) == "buff"
				and not have[SpellName(id) or n] then
				have[n] = true
				Have(id)
				MoveMarkToRank(rem, id, n)
				out[#out + 1] = { id = id, aura = s.id, group = "buff" }
			end
		end
	end
	return out
end
-- a patente mais alta que você conhece (o botão lança pelo número: o número
-- base seria a patente 1); nil = não conhece
local function BestByName(name)
	local get = C_Spell and C_Spell.GetSpellInfo
	if get and name then
		local ok, info = pcall(get, name)
		local id = ok and type(info) == "table" and info.spellID
		if type(id) == "number" and not IsSecret(id) and KnowsSpell(id) then return id end
	end
	local old = rawget(_G, "GetSpellInfo")
	if old and name then
		local ok, _, _, _, _, _, _, id = pcall(old, name)
		if ok and type(id) == "number" and not IsSecret(id) and KnowsSpell(id) then return id end
	end
end
function CD.BestRank(name, base)
	local byName = BestByName(name)
	-- (patentes com outro nome: a lista de números decide)
	local ch = RANK_OF[base or 0] or RANK_OF[byName or 0]
	if ch and (IsPlayerSpell or IsSpellKnown or (C_SpellBook and C_SpellBook.IsSpellKnown)) then
		for i = #ch, 1, -1 do
			if KnowsSpell(ch[i]) then return ch[i] end
		end
	end
	if byName then return byName end
	if KnowsSpell(base) and (IsPlayerSpell or IsSpellKnown or (C_SpellBook and C_SpellBook.IsSpellKnown)) then return base end
end

local function SecretAura(aura)
	if not (aura and C_Secrets and C_Secrets.GetSpellAuraSecrecy) then return false end
	local ok, v = pcall(C_Secrets.GetSpellAuraSecrecy, aura)
	return ok and type(v) == "number" and not IsSecret(v) and v > 0
end

-- a magia pode ir em outra pessoa? (tem alcance; as "só em você" não têm)
local function ForOthers(id)
	local f = (C_Spell and C_Spell.SpellHasRange) or SpellHasRange
	if not f then return false end
	local ok, v = pcall(f, id)
	return ok and not IsSecret(v) and v == true
end

-- de quem o lembrete cuida: igual ao jogo ao lançar a magia. Com um alvo
-- amigo (vivo) selecionado, o alvo; sem alvo (ou alvo inimigo), você.
function CD.RemindUnit(id)
	if not ForOthers(id) then return "player" end
	if UnitExists and UnitExists("target") and UnitCanAssist and UnitCanAssist("player", "target")
		and not (UnitIsDeadOrGhost and UnitIsDeadOrGhost("target")) and not (UnitIsUnit and UnitIsUnit("target", "player")) then
		return "target"
	end
	return "player"
end

-- rastreia validade dos buffs vistos fora de combate (ou lançados em luta)
-- para que buffs secretos em combate (ex.: Escudo de Água) não acendam à toa
local function RecordRemindAura(name, a)
	if not (name and type(a) == "table") then return end
	CD._remExp = CD._remExp or {}
	CD._remDur = CD._remDur or {}
	local okE, exp, dur = pcall(function() return a.expirationTime, a.duration end)
	if okE and type(exp) == "number" and not IsSecret(exp) then
		CD._remExp[name] = (exp == 0) and math.huge or exp
	else
		CD._remExp[name] = CD._remExp[name] or (GetTime() + 300)
	end
	if okE and type(dur) == "number" and not IsSecret(dur) and dur > 0 then
		CD._remDur[name] = dur
	end
end

do
	local rcast = CreateFrame("Frame")
	pcall(rcast.RegisterUnitEvent or rcast.RegisterEvent, rcast, "UNIT_SPELLCAST_SUCCEEDED", "player")
	rcast:SetScript("OnEvent", function(_, _, unit, _, spellID)
		if IsSecret(unit) or unit ~= "player" or not NS.db or IsSecret(spellID) or type(spellID) ~= "number" then return end
		local name = SpellName(spellID)
		if not name then return end
		CD._remExp = CD._remExp or {}
		local dur = (CD._remDur and CD._remDur[name]) or 300
		CD._remExp[name] = GetTime() + dur
		if CD.RepaintReminders then CD.RepaintReminders() end
	end)
	-- em combate o WoW Forever esconde buffs como o Escudo de Raios e não avisa quando
	-- eles saem (as cargas acabam). Quem sabe é o quadro de buffs do próprio jogo (ver
	-- RemindPaint); a Engenhoca pergunta a ele de novo a cada 0,25 s durante a luta
	local rtick = CreateFrame("Frame")
	rtick:Hide()
	local racc = 0
	rtick:SetScript("OnUpdate", function(_, e)
		racc = racc + (e or 0)
		if racc < 0.25 then return end
		racc = 0
		if CD.RepaintReminders then pcall(CD.RepaintReminders) end
		if CD.CleansePaint then pcall(CD.CleansePaint) end
	end)
	local rcomb = CreateFrame("Frame")
	rcomb:RegisterEvent("PLAYER_REGEN_DISABLED")
	rcomb:RegisterEvent("PLAYER_REGEN_ENABLED")
	rcomb:SetScript("OnEvent", function(_, event)
		rtick:SetShown(event == "PLAYER_REGEN_DISABLED")
		if event == "PLAYER_REGEN_ENABLED" and CD.RepaintReminders then pcall(CD.RepaintReminders) end
	end)
end

-- você (ou o alvo amigo) está com o buff desta habilidade?
-- true / false / nil (o jogo escondeu). Também devolve de quem olhou.
-- 3º valor: true = certeza (totem, rastreamento, encantamento de arma ou o buff à vista);
-- sem ele, é palpite (o jogo escondeu o buff e a Engenhoca estimou)
function CD.HasBuff(id)
	if IsTotemSpell(id) then
		return HasTotem(id), "player", true
	end
	local tr = CD.TrackingOn(id)
	if tr ~= nil then return tr, "player", true end
	local aura, imbue = RemindInfo(id)
	if imbue then
		local e = Enchants()
		if not e then return nil end
		-- sabe qual encantamento esta magia põe: confere se é ESSE (Rocha no
		-- lugar do Vento também lembra); senão, qualquer um na arma principal
		local want = Learned()[id]
		if type(want) == "number" then
			return (e.mhOn and e.mh == want) or (e.ohOn and e.oh == want) or false, "player", true
		end
		return e.mhOn, "player", true
	end
	local unit = CD.RemindUnit(id)
	local name = SpellName(id)
	if name and C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName then
		-- (qualquer patente: a 1 e as outras podem ter nomes diferentes)
		local ok, a = true, nil
		for _, bn in ipairs(BuffNames(id)) do
			local ok1, a1 = pcall(C_UnitAuras.GetAuraDataBySpellName, unit, bn, "HELPFUL")
			if not ok1 then ok = false elseif a1 ~= nil then ok, a = true, a1 break end
		end
		if ok and a ~= nil then
			if unit == "player" then
				RecordRemindAura(name, a)
				-- guarda o número do buff que você tem de verdade (a patente certa): é ele que
				-- o quadro do jogo acompanha na luta (antes dependia só da lista dos últimos buffs)
				local rem = Reminders()
				local okS, sid = pcall(function() return a.spellId end)
				if rem[id] and okS and type(sid) == "number" and not IsSecret(sid) and rem[id] ~= sid then rem[id] = sid end
			end
			return true, unit, true
		end
		-- (um pergaminho ou a versão de grupo, igual ou mais forte, já ocupa o lugar)
		if ok and CoveredByOther(id, unit) then return true, unit, true end
		if not ok then
			if unit == "player" and CD._remExp and CD._remExp[name] and CD._remExp[name] > GetTime() then
				return true, unit
			end
			return nil, unit
		end
	end
	-- não achou: pode ser que o jogo esteja escondendo este buff em combate
	if Native.Locked() and (SecretAura(aura) or SecretAura(id)) then
		if unit == "player" then
			local exp = CD._remExp and CD._remExp[name]
			if exp and exp > GetTime() then return true, unit end
			return false, unit
		end
		return nil, unit
	end
	if unit == "player" and name and CD._remExp then CD._remExp[name] = nil end
	return false, unit
end

-- quando o jogo esconde o buff (combate), o quadro dele escurece o botão
-- enquanto você tem o buff (montado fora de combate, como os outros)
-- dark = escurece o botão enquanto você tem o buff (botão fixo); sem dark, o quadro do
-- jogo fica invisível e só serve para a Engenhoca saber se você tem (botão "só lembrete")
-- O quadro de buffs do próprio jogo, em cima do botão: o jogo mostra uma cobertura
-- (o ícone apagado, em cinza) só enquanto você tem o buff. Em combate o WoW Forever
-- esconde o buff do addon e trata esse quadro como "proibido" (nem perguntar se ele
-- aparece pode): então quem mostra é o jogo, e a Engenhoca não mexe nele na luta.
local function RemindNative(o, aura)
	if not aura or nativeState == false then
		if o.remHold then o.remHold:Hide() end
		return
	end
	local ok = o.remNat ~= nil and o.remNat.aura == aura
	if Native.Locked() then
		if not ok then nativePending = true end
		if o.remHold then o.remHold:SetShown(ok) end
		return
	end
	if not o.remHold then
		o.remHold = CreateFrame("Frame", nil, o)
		o.remHold:SetAllPoints()
		o.remHold:SetFrameLevel(o:GetFrameLevel() + 6)
	end
	if not o.remNat then
		o.remNat = Native.New(o.remHold, aura, 1)
		if o.remNat then
			o.remCover = o.remNat.bar:CreateTexture(nil, "OVERLAY")
			o.remCover:SetAllPoints(o.remNat.bar)
		end
	elseif not ok and not Native.Set(o.remNat, aura, 1) then
		o.remHold:Hide()
		return
	end
	-- (fora de combate: arruma a cobertura com o ícone desta habilidade)
	local c = o.remCover
	if c and c.tioSpell ~= o.spell then
		c.tioSpell = o.spell
		pcall(c.SetTexture, c, SpellIcon(o.spell) or 134400)
		pcall(c.SetTexCoord, c, 0.08, 0.92, 0.08, 0.92)
		pcall(c.SetDesaturated, c, true)
		pcall(c.SetVertexColor, c, 0.38, 0.38, 0.38)
	end
	o.remHold:SetShown(o.remNat ~= nil)
end

-- o mesmo brilho laranja dos lembretes, só que um pouco menor, por dentro do botão:
-- fica embaixo da cobertura do jogo (some quando você tem o buff, aparece quando falta)
function CD.InnerEdge(o)
	if o.remIn then return o.remIn end
	-- (sem recurso ou em recarga, o brilho some: dois "portões" que o jogo abre e fecha)
	o.remInUse = CreateFrame("Frame", nil, o)
	o.remInUse:SetAllPoints()
	o.remInCd = CreateFrame("Frame", nil, o.remInUse)
	o.remInCd:SetAllPoints()
	local f = CreateFrame("Frame", nil, o.remInCd)
	f:SetAllPoints()
	f:SetFrameLevel(o:GetFrameLevel() + 5)
	pcall(f.SetClipsChildren, f, true)
	o.rg2 = CD.MakeGlow(f, ORANGE)
	f:Hide()
	o.remIn = f
	return f
end

local function RemindPaint(o)
	if not (o.bar and o.btn.tioRemind and o.spell) then
		if o.rem then o.rem:Hide() end
		if o.remHold then o.remHold:Hide() end
		return
	end
	local aura = RemindInfo(o.spell)
	local has, unit, sure
	if GetTime() < auraTestUntil then has, unit, sure = false, "player", true else has, unit, sure = CD.HasBuff(o.spell) end
	if not o.rem then
		o.remUse = CreateFrame("Frame", nil, o)
		o.remUse:SetAllPoints()
		o.rem = CreateFrame("Frame", nil, o.remUse)
		o.rem:SetAllPoints()
		o.rg = CD.MakeGlow(o.rem, ORANGE)
		UsablePaint(o)
	end
	CD.SizeGlow(o.rg, o.btn:GetWidth() or 36)
	CD.InnerEdge(o)
	CD.SizeGlow(o.rg2, (o.btn:GetWidth() or 36) * 0.8)
	-- só lembrete (não escolhida nem de regra): some quando você tem o buff
	local only = not o.picked and not o.rule
	-- o quadro de buffs do próprio jogo acompanha este buff (montado fora de combate)
	local native = (unit == "player" and not IsTotemSpell(o.spell) and CD.TrackingOn(o.spell) == nil) and aura or nil
	RemindNative(o, native)
	-- em combate, buff escondido (o Escudo de Raios perde as cargas e o jogo não conta
	-- nada ao addon): o botão fica na tela e o jogo desenha por cima: apagado com o buff,
	-- aceso com a borda laranja sem ele. Sem o quadro do jogo: aparece, sem brilho
	local byGame = not sure and Native.Locked()
	local was = o.remMode
	o.remMode = byGame and (o.remNat and o.remHold and o.remHold:IsShown() and "game" or "unknown") or nil
	-- (entrou/saiu desse modo: o apagado por recurso e recarga muda junto)
	if (was == nil) ~= (o.remMode == nil) then
		UsablePaint(o)
		pcall(Paint, o)
	end
	local inner = CD.InnerEdge(o)
	if byGame then
		o.rem:Hide()
		inner:SetShown(o.remMode == "game")
		o.btn:SetAlpha(1)
	else
		inner:Hide()
		o.rem:SetShown(has == false)
		if only then o.btn:SetAlpha(has == true and 0 or 1) end
	end
	-- clicável: o lembrete fica sempre clicável, mesmo escondido. Qualquer buff pode
	-- acabar no meio da luta (o da arma, o escudo...) e aí o botão aparece; o jogo não
	-- deixa ligar o clique durante a luta, então ele já precisa estar ligado antes.
	-- (Clicar no espaço dele com o buff ativo só lança de novo.) Só fora de combate.
	local d = BarCfg()
	if (d.click == true or d.click == "buffs") and not (InCombatLockdown and InCombatLockdown()) then
		local want = true
		if o.btn.tioMouse ~= want then
			o.btn.tioMouse = want
			pcall(o.btn.EnableMouse, o.btn, want)
		end
	end
	o.remHas, o.remUnit = has, unit
	-- na luta (buff escondido): confere de novo recurso e recarga a cada repintura (0,25 s).
	-- O jogo nem sempre avisa quando a recarga global acaba: sem isto o brilho e o ícone
	-- ficavam apagados até a próxima magia, mesmo com o escudo pronto para usar
	if o.remMode then
		UsablePaint(o)
		pcall(Paint, o)
	end
end

function CD.RepaintReminders()
	for _, o in pairs(overlays) do
		if o:IsShown() and o.btn and o.btn.tioRemind then RemindPaint(o) end
	end
end

local function AuraPaint0(o)
	-- barra: botão de proc/DoT (não escolhido em Habilidades) só aparece aceso
	local onlyLit = o.bar and o.rule and not o.picked and BarCfg().procs == "lit"
	if not onlyLit and o.bar then o.btn:SetAlpha(1) end
	if not o.rule then return end
	if o.native then
		-- quem acende é o quadro do jogo; aqui só o teste e o aviso de proc do jogo
		local a = (GetTime() < auraTestUntil or NativeProc(o.spell)) and 1 or 0
		lastRead[o.rule] = "pelo quadro do jogo (funciona em combate)"
		o.aura:SetAlpha(a)
		if onlyLit then
			-- (o botão inteiro não pode sumir: o brilho do jogo está dentro dele;
			-- some só o desenho do botão e a cópia do ícone aparece com o brilho)
			o.btn:SetAlpha(1)
			if o.btn.art then o.btn.art:SetAlpha(a) end
			if o.cdWrap then o.cdWrap:SetAlpha(a) end
		end
		return
	end
	local a = 1
	if GetTime() >= auraTestUntil then a = CD.AuraAlpha(o.rule) end
	-- a leitura do buff não achou (ou veio escondida), mas o jogo avisa o proc
	if o.rule.kind == nil and NativeProc(o.spell) and (IsSecret(a) or a ~= 1) then a = 1 end
	if not pcall(o.aura.SetAlpha, o.aura, a) then o.aura:SetAlpha(1) end
	if onlyLit and not pcall(o.btn.SetAlpha, o.btn, a) then o.btn:SetAlpha(1) end
end

local function AuraPaint(o)
	AuraPaint0(o)
	RemindPaint(o)
end

-- guarda os buffs que você tem agora (para escolher na aba)
-- (d = duração em segundos, 0 = sem fim; mine = lançado por você: os dois servem para
-- oferecer em "Lembrar buffs" os buffs seus que não estão nas listas por número)
local function AddSeen(list, id, name, icon, d, mine)
	for _, s in ipairs(list) do
		if s.id == id then
			if (d ~= nil and s.d ~= d) or (mine ~= nil and s.mine ~= mine) then
				if d ~= nil then s.d = d end
				if mine ~= nil then s.mine = mine end
				return true
			end
			return false
		end
	end
	table.insert(list, 1, { id = id, name = name, icon = icon, d = d, mine = mine })
	-- (cheia: sai o mais antigo que não é de um lembrete seu; o Escudo de Raios saía da
	-- lista depois de muitos buffs diferentes e o lembrete perdia o quadro do jogo)
	if #list > 18 then
		local keep = {}
		for rid in pairs(Reminders()) do
			local rn = SpellName(rid)
			if rn then keep[rn] = true end
		end
		while #list > 18 do
			local drop = #list
			for i = #list, 1, -1 do
				if not keep[list[i].name] then drop = i break end
			end
			table.remove(list, drop)
		end
	end
	return true
end
CD.AddSeen = AddSeen

function CD.RecordSeen()
	if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return false end
	local list, changed = Seen(), false
	for i = 1, 40 do
		local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
		if not ok or a == nil then break end
		local okR, id, name, icon, d, mine = pcall(function()
			if IsSecret(a.spellId) or IsSecret(a.name) then return nil end
			local dur, src = a.duration, a.sourceUnit
			if IsSecret(dur) or type(dur) ~= "number" then dur = nil end
			local m
			if not IsSecret(src) then
				if src == "player" then m = true elseif type(src) == "string" then m = false end
			end
			return a.spellId, a.name, a.icon, dur, m
		end)
		if okR and type(id) == "number" and type(name) == "string" then
			names[id] = name
			if AddSeen(list, id, name, icon, d, mine) then changed = true end
		end
	end
	return changed
end

------------------------------------------------------------------------
-- Liga/desliga e reposiciona os quadros conforme o que está nas barras
------------------------------------------------------------------------
local barButtons = {} -- botões da barra de destaque (lá embaixo)

local function MapOne(b, d, chosen, now)
		local id = b.tioBar and b.tioSpell or (not b.tioBar and SpellOfSlot(ButtonSlot(b))) or nil
		local picked = d.enabled and id and IsChosen(chosen, id) or false
		local rule = d.buffGlow and id and RuleFor(id) or nil
		-- (botão da Barra: vale mesmo com ela escondida, como em "Só em combate". O quadro
		-- do jogo que acende a regra só pode ser montado fora de combate; com a Barra
		-- escondida fora da luta ele nunca era montado e a regra não acendia nela)
		local want = (picked or rule or (b.tioBar and id)) and (b.tioBar and b:IsShown() or b:IsVisible())
		local o = overlays[b]
		if want then
			o = o or Overlay(b)
			local w = b:GetWidth() or 36
			local changed = o.spell ~= id or o.picked ~= picked or o.rule ~= rule
			local onlyLit = o.bar and rule ~= nil and not picked and BarCfg().procs == "lit"
			if changed or o._lastW ~= w or o._lastOnlyLit ~= onlyLit then
				o:SetFrameStrata(b:GetFrameStrata())
				o:SetFrameLevel(b:GetFrameLevel() + 10)
				CD.SizeGlow(o.g, w)
				CD.SizeGlow(o.ag, w)
				o.picked, o.rule, o.spell, o.onlyLit = picked, rule, id, onlyLit
				o._lastW, o._lastOnlyLit = w, onlyLit
				if rule then CD.ColorGlow(o.ag, rule.kind == "missing" and ORANGE or BLUE) end
				UseNative(o, rule, w, o.onlyLit)
				Paint(o)
				AuraPaint(o)
			else
				CD.SizeGlow(o.g, w)
				CD.SizeGlow(o.ag, w)
			end
			o.glow:SetShown(picked and (GlowOn() or now < testUntil))
			o.aura:SetShown(rule ~= nil)
			o:Show()
		elseif o then
			o.spell, o.picked, o.rule, o._lastW = nil, nil, nil, nil
			o:Hide()
		end
end

local function Map()
	local d = NS.db and D()
	if not d then return end
	local chosen = Chosen()
	local now = GetTime()
	for _, b in ipairs(Buttons()) do MapOne(b, d, chosen, now) end
	for _, b in ipairs(barButtons) do MapOne(b, d, chosen, now) end
end
CD.Map = Map

function CD.Refresh()
	for _, o in pairs(overlays) do o.spell = nil; o._lastW = nil end
	if CD.LayoutBar then CD.LayoutBar() else Map() end
	if CD.ArtLayout then CD.ArtLayout() end
	if NS.Cut and NS.Cut.Update then pcall(NS.Cut.Update, false) end
end

-- pulso do brilho (~30 fps) e conferência periódica das barras
local driver = CreateFrame("Frame")
local acc, pacc, macc, t = 0, 0, 0, 0
driver:SetScript("OnUpdate", function(_, e)
	t = t + e
	pacc = pacc + e
	if pacc >= 0.033 then
		pacc = 0
		for _, o in pairs(overlays) do
			-- (só o que aparece na tela: a Barra escondida também tem os seus quadros)
			if o:IsVisible() then
				if o.glow:IsShown() then CD.PulseGlow(o.g, t) end
				if o.aura:IsShown() and not o.native then CD.PulseGlow(o.ag, t) end
				if o.rg and o.rem and o.rem:IsShown() then CD.PulseGlow(o.rg, t) end
				if o.rg2 and o.remIn and o.remIn:IsShown() then CD.PulseGlow(o.rg2, t) end
			end
		end
	end
	acc = acc + e
	if acc < 0.5 or not NS.db then return end
	macc = macc + acc
	acc = 0
	-- a árvore de talentos apareceu (o jogo só diz uns instantes depois de
	-- entrar) ou mudou: refaz a barra e os desenhos com as escolhas dela
	local spec, _, pkey
	if CD.CurrentSpec then spec, _, pkey = CD.CurrentSpec() end
	local skey = pkey or spec
	if skey ~= CD.lastSpec then
		local first = CD.lastSpec == nil and not CD.specSeen
		CD.lastSpec, CD.specSeen = skey, true
		if not first or skey ~= nil then
			CD.Refresh()
			if NS.Refresh then NS.Refresh() end
		end
	end
	if macc >= 2.0 then
		macc = 0
		Map()
	end
	-- a recarga acaba sem aviso do jogo: confere de novo (acende o brilho)
	local now = GetTime()
	for _, o in pairs(overlays) do
		if o:IsShown() then
			if now >= testUntil then Paint(o) end
			AuraPaint(o)
			if o.btn and o.btn.tioBar then RangePaint(o) end
		end
	end
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "SPELL_UPDATE_COOLDOWN", "SPELL_UPDATE_CHARGES", "SPELL_UPDATE_USABLE", "ACTIONBAR_UPDATE_COOLDOWN",
	"PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ACTIONBAR_SLOT_CHANGED", "PLAYER_ENTERING_WORLD",
	"ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM", "SPELLS_CHANGED" }) do
	pcall(ev.RegisterEvent, ev, e)
end
if not pcall(ev.RegisterUnitEvent, ev, "UNIT_AURA", "player", "target") then pcall(ev.RegisterEvent, ev, "UNIT_AURA") end
pcall(ev.RegisterEvent, ev, "PLAYER_TARGET_CHANGED")
pcall(ev.RegisterEvent, ev, "PLAYER_TOTEM_UPDATE")
pcall(ev.RegisterEvent, ev, "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
pcall(ev.RegisterEvent, ev, "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE")
pcall(ev.RegisterEvent, ev, "ADDON_RESTRICTION_STATE_CHANGED")
-- junta rajadas de avisos do jogo numa vez só: as barras disparam um aviso por espaço
-- (dezenas seguidas ao entrar, trocar de página ou de forma) e as recargas vários por
-- recarga global. "paint" = no próximo quadro; "map"/"refresh" = 0,1 s depois
CD._later = {}
function CD.Later(kind)
	local L = CD._later
	if L[kind] then return end
	L[kind] = true
	local function Run()
		if not L[kind] then return end
		L[kind] = nil
		if kind == "refresh" then
			L.map = nil
			CD.Refresh()
		elseif kind == "map" then
			if not L.refresh then Map() end
		elseif kind == "paint" then
			for _, o in pairs(overlays) do
				if o:IsShown() then Paint(o) end
			end
			if CD.CleansePaint then CD.CleansePaint() end
		end
	end
	if C_Timer and C_Timer.After then C_Timer.After(kind == "paint" and 0 or 0.1, Run) else Run() end
end

ev:SetScript("OnEvent", function(_, event, unit)
	if not NS.db then return end
	-- o jogo voltou a deixar mexer no quadro dele: aplica o que ficou para depois
	if (event == "PLAYER_REGEN_ENABLED" or event == "ADDON_RESTRICTION_STATE_CHANGED") and nativePending
		and not Native.Locked() then
		nativePending = false
		if C_Timer and C_Timer.After then C_Timer.After(0, Map) else Map() end
		if CD.ArtLayout then CD.ArtLayout() end
	end
	if event == "ADDON_RESTRICTION_STATE_CHANGED" then return end
	if event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
		local id = unit
		if type(id) == "number" and not IsSecret(id) then
			local show = event:find("SHOW") ~= nil
			nativeProc[id] = show or nil
			table.insert(procLog, 1, (show and "acendeu " or "apagou ") .. tostring(SpellName(id) or "?") .. " #" .. id)
			while #procLog > 6 do table.remove(procLog) end
		end
		for _, o in pairs(overlays) do
			if o:IsShown() then AuraPaint(o) end
		end
		return
	end
	if event == "PLAYER_TARGET_CHANGED" or (event == "UNIT_AURA" and unit == "target") then
		if event == "PLAYER_TARGET_CHANGED" then Native.Retarget() end
		for _, o in pairs(overlays) do
			if o:IsShown() and ((o.rule and o.rule.kind) or o.btn.tioRemind) then AuraPaint(o) end
		end
		return
	end
	if event == "PLAYER_TOTEM_UPDATE" then
		for _, o in pairs(overlays) do
			if o:IsShown() and o.btn and o.btn.tioRemind then AuraPaint(o) end
		end
		return
	end
	if event == "UNIT_AURA" then
		if unit ~= "player" then return end
		for _, o in pairs(overlays) do
			if o:IsShown() then AuraPaint(o) end
		end
		if not inCombat and CD.RecordSeen() and CD.pageShown and CD.pageShown() then NS.Refresh() end
		return
	end
	if event == "SPELL_UPDATE_USABLE" then
		for _, o in pairs(overlays) do
			if o:IsShown() then UsablePaint(o) end
		end
		if CD.CleansePaint then CD.CleansePaint() end
		return
	end
	if event == "ACTIONBAR_PAGE_CHANGED" or event == "UPDATE_BONUS_ACTIONBAR" or event == "UPDATE_SHAPESHIFT_FORM" then
		CD.Later("map")
		return
	end
	if event == "ACTIONBAR_SLOT_CHANGED" or event == "PLAYER_ENTERING_WORLD" or event == "SPELLS_CHANGED" then
		inCombat = InCombatLockdown and InCombatLockdown() or false
		CD.Later("refresh")
		return
	end
	local combatFlip = false
	if event == "PLAYER_REGEN_DISABLED" then
		inCombat, combatFlip = true, true
	elseif event == "PLAYER_REGEN_ENABLED" then
		inCombat, combatFlip = false, true
		if CD.RecordSeen() and CD.pageShown and CD.pageShown() then NS.Refresh() end
	end
	if combatFlip then
		for _, o in pairs(overlays) do
			if o:IsShown() then Paint(o) end
		end
		Map()
	else
		CD.Later("paint")
	end
end)

-- botão de teste: 5 s de recarga de mentira e o brilho aceso nos escolhidos
function CD.Test()
	testUntil = GetTime() + 5.5
	Map()
	for _, o in pairs(overlays) do
		if o:IsShown() and o.picked then
			if D().numbers then o.cd:SetCooldown(GetTime(), 5) end
			o.ready:SetAlpha(1)
			o.usable:SetAlpha(1)
			o.gate:SetAlpha(1)
			o.glow:Show()
			NS.Ping(o)
		end
	end
	if C_Timer and C_Timer.After then
		C_Timer.After(5.6, function()
			CD.Refresh()
			for _, o in pairs(overlays) do if o:IsShown() then Paint(o) end end
		end)
	end
end

-- botão de teste das regras: brilho azul por 5 s
function CD.AuraTest()
	auraTestUntil = GetTime() + 5
	Map()
	local n = 0
	for _, o in pairs(overlays) do
		if o:IsShown() and o.rule then
			n = n + 1
			if o.auraUse then o.auraUse:SetAlpha(1) end
			if o.auraGate then o.auraGate:SetAlpha(1) end
			if o.bar and o.onlyLit and not o.native and o.btn.artUse then o.btn.artUse:SetAlpha(1) end
			if o.bar and o.onlyLit and not o.native and o.btn.art then o.btn.art:SetAlpha(1) end
			o.aura:SetAlpha(1)
			NS.Ping(o)
		end
	end
	if n == 0 then NS.Print(L.BG_TEST_NONE) end
	if C_Timer and C_Timer.After then
		C_Timer.After(5.1, function()
			for _, o in pairs(overlays) do if o:IsShown() then AuraPaint(o) end end
		end)
	end
	return n
end

------------------------------------------------------------------------
-- Desenhos dos exemplos
------------------------------------------------------------------------
local function SmallIcon(p, size, edge)
	local f = CreateFrame("Button", nil, p)
	f:SetSize(size, size)
	UI.Box(f, edge or C.line, { 0, 0, 0, 1 })
	f.icon = f:CreateTexture(nil, "ARTWORK")
	f.icon:SetPoint("TOPLEFT", 2, -2)
	f.icon:SetPoint("BOTTOMRIGHT", -2, 2)
	f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	return f
end

local function NumFont(fs, size)
	fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "OUTLINE")
	fs:SetTextColor(1, 0.95, 0.6)
end

-- botão de mentira com o mesmo brilho dos de verdade
local function FakeButton(p, x, icon, color)
	local b = CreateFrame("Frame", nil, p)
	b:SetSize(40, 40)
	b:SetPoint("TOP", p, "TOP", x, -34)
	UI.Box(b, { 0, 0, 0, 1 }, { 0, 0, 0, 1 })
	b.icon = b:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", 1, -1)
	b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	b.icon:SetTexture(icon)
	-- escurecido de recarga (como o do jogo) e o nosso número
	b.shade = UI.Tex(b, "OVERLAY", { 0, 0, 0, 0.6 })
	b.shade:SetPoint("BOTTOMLEFT", 1, 1)
	b.shade:SetPoint("BOTTOMRIGHT", -1, 1)
	b.num = b:CreateFontString(nil, "OVERLAY")
	NumFont(b.num, 16)
	b.num:SetPoint("CENTER")
	b.gl = CreateFrame("Frame", nil, b)
	b.gl:SetAllPoints()
	b.g = CD.MakeGlow(b.gl, color or GOLD)
	b.label = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	b.label:SetPoint("TOP", b, "BOTTOM", 0, -16)
	return b
end

-- Exemplo da aba Habilidades: o primeiro conta a recarga e, quando chega a
-- zero, acende; o segundo está pronto (aceso).
local function Preview(card)
	local p = UI.Preview(card)
	local list = CD.BarSpells()
	local a = FakeButton(p, -36, SpellIcon(list[1] or 0) or "Interface\\Icons\\INV_Misc_QuestionMark")
	local b = FakeButton(p, 36, SpellIcon(list[2] or 0) or "Interface\\Icons\\INV_Misc_QuestionMark")
	local note = UI.Label(p, "", "GameFontHighlightSmall", C.warn)
	note:SetPoint("BOTTOM", 0, 36)
	local CYCLE, READY = 6, 2.5
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		t = (t + e) % (CYCLE + READY)
		local d = D()
		local now = GetTime()
		CD.SizeGlow(a.g, 40)
		CD.SizeGlow(b.g, 40)
		CD.PulseGlow(a.g, now)
		CD.PulseGlow(b.g, now)
		-- botão A: contando
		if t < CYCLE then
			local left = CYCLE - t
			a.shade:SetHeight(38 * left / CYCLE)
			a.shade:Show()
			a.num:SetText(d.numbers and tostring(math.ceil(left)) or "")
			a.gl:Hide()
			a.label:SetText(L.PV_CD_WAIT)
		else
			a.shade:Hide()
			a.num:SetText("")
			a.gl:SetShown(d.glow)
			a.label:SetText(L.PV_CD_READY)
		end
		-- botão B: pronto
		b.shade:Hide()
		b.num:SetText("")
		b.gl:SetShown(d.glow)
		b.label:SetText(L.PV_CD_READY)
		note:SetText(d.glow and d.glowWhen == "combat" and L.PV_CD_COMBAT or "")
	end)
	UI.PreviewButton(p, L.PV_CD_TEST, CD.Test)
end
NS.Previews = NS.Previews or {}
NS.Previews.cd = Preview -- (o guia mostra o mesmo exemplo)

local EX_BUFF = "Interface\\Icons\\INV_Misc_QuestionMark"
local EX_SKILL = "Interface\\Icons\\INV_Misc_QuestionMark"
-- exemplo da SUA classe: o buff e a habilidade da 1ª sugestão dela
function CD.ClassExample()
	local _, class = UnitClass("player")
	for _, r in ipairs(PRESETS[class or ""] or {}) do
		if r.kind == nil and r.aura then
			local okB, b = pcall(SpellIcon, r.aura)
			local okS, s = pcall(SpellIcon, r.spells and r.spells[1] or 0)
			return (okB and b) or EX_BUFF, (okS and s) or EX_SKILL
		end
	end
	return EX_BUFF, EX_SKILL
end

-- Exemplo da aba Brilho por buff: as cargas sobem e, ao chegar no mínimo,
-- a habilidade acende em azul.
local function BuffPreview(card)
	local p = UI.Preview(card)
	local buff = SmallIcon(p, 30)
	buff:SetPoint("TOP", p, "TOP", -52, -39)
	buff.n = buff:CreateFontString(nil, "OVERLAY")
	NumFont(buff.n, 14)
	buff.n:SetPoint("BOTTOMRIGHT", -1, 2)
	local cap = UI.Label(p, L.PV_BG_BUFF, "GameFontHighlightSmall", C.muted)
	cap:SetPoint("TOP", buff, "BOTTOM", 0, -21)
	local arrow = UI.Label(p, "»", "GameFontNormalLarge", C.gold)
	arrow:SetPoint("TOP", p, "TOP", -10, -44)
	local btn = FakeButton(p, 36, EX_SKILL, BLUE)
	btn.shade:Hide()
	local info = UI.Label(p, "", "GameFontHighlight", C.text)
	info:SetPoint("TOP", 0, -118)
	local t = 0
	p:SetScript("OnUpdate", function(_, e)
		local r = Rules()[1]
		local need = math.max(1, (r and r.stacks) or 5)
		local period = need + 2.5
		t = (t + e) % period
		local stacks = math.min(need, math.floor(t) + 1)
		local exB, exS = CD.ClassExample()
		buff.icon:SetTexture((r and r.auraIcon) or exB)
		btn.icon:SetTexture((r and r.spells[1] and SpellIcon(r.spells[1])) or exS)
		buff.n:SetText(need > 1 and tostring(stacks) or "")
		local lit = stacks >= need and D().buffGlow
		CD.SizeGlow(btn.g, 40)
		CD.PulseGlow(btn.g, GetTime())
		btn.gl:SetShown(lit)
		btn.label:SetText(lit and L.PV_BG_GLOW or "")
		info:SetText(need > 1 and L.PV_BG_STACKS:format(stacks, need) or L.BG_ACTIVE)
	end)
	UI.PreviewButton(p, L.PV_CD_TEST, CD.AuraTest)
end

------------------------------------------------------------------------
-- Aba Habilidades
------------------------------------------------------------------------
local ICON, GAP = 34, 6

local function Opt(key)
	return function() return D()[key] end,
		function(v)
			D()[key] = v and true or false
			CD.Refresh()
			NS.Refresh()
		end
end

local function Changed()
	CD.Refresh()
	NS.Refresh()
end

-- grupo "Combate" no menu lateral: Recargas | Procs e DoTs | Barra | Desenhos
NS.AddGroup({ key = "combat", order = 20, title = L.GROUP_COMBAT, sub = L.GROUP_COMBAT_SUB,
	icon = "Interface\\Icons\\Spell_Nature_TimeStop" })

NS.AddPage({
	key = "cooldowns", order = 20.1, title = L.CD_TAB, sub = L.CD_SUB, group = "combat", short = L.CD_SHORT,
	icon = "Interface\\Icons\\Spell_Nature_TimeStop", desc = L.CD_DESC,
	build = function(body, f)
		NS.HeaderSwitch(f, function() return D().enabled end, function(v)
			D().enabled = v and true or false
			Changed()
		end)

		-- como mostrar
		local how = NS.CardAt(body, L.SEC_CD_HOW, 0, 222)
		local get, set = Opt("numbers")
		UI.Check(how, L.CD_NUMBERS, get, set, L.CD_NUMBERS_DESC):SetPoint("TOPLEFT", 14, -40)
		get, set = Opt("glow")
		local glowChk = UI.Check(how, L.CD_GLOW, get, set, L.CD_GLOW_DESC)
		glowChk:SetPoint("TOPLEFT", 14, -80)
		-- o detalhe vai na dica (o texto embaixo fica curto)
		glowChk:HookScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			GameTooltip:SetText(L.CD_GLOW, 1, 0.82, 0.2)
			GameTooltip:AddLine(L.CD_GLOW_TT, 0.8, 0.8, 0.8, true)
			GameTooltip:Show()
		end)
		glowChk:HookScript("OnLeave", function() GameTooltip:Hide() end)
		-- três linhas de escolha: rótulo à esquerda, botões à direita
		local function ChipRow(y, label, w, options, key)
			UI.Label(how, label, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 42, y - 8)
			UI.Chips(how, 104, y, w, options,
				function() return D()[key] end,
				function(v)
					D()[key] = v
					Changed()
				end)
		end
		ChipRow(-122, L.CD_WHEN, 120, { { "combat", L.CD_GLOW_COMBAT }, { "always", L.CD_GLOW_ALWAYS } }, "glowWhen")
		ChipRow(-154, L.CD_STYLE, 110, { { "game", L.CD_GAME }, { "run", L.CD_RUN }, { "pulse", L.CD_PULSE } }, "look")
		ChipRow(-186, L.CD_STRENGTH, 92, { { "soft", L.CD_SOFT }, { "strong", L.CD_STRONG }, { "max", L.CD_MAX } }, "strength")
		Preview(how)

		-- quais habilidades
		local pick = NS.CardAt(body, L.SEC_CD_PICK, -232, 232)
		local hint = UI.Label(pick, L.CD_PICK_HINT, "GameFontHighlightSmall", C.muted)
		hint:SetPoint("TOPLEFT", 14, -34)
		hint:SetPoint("RIGHT", pick, "RIGHT", -14, 0)
		local grid = CreateFrame("Frame", nil, pick)
		grid:SetPoint("TOPLEFT", 14, -56)
		grid:SetPoint("BOTTOMRIGHT", -14, 44)
		local empty = UI.Label(grid, L.CD_EMPTY, "GameFontHighlightSmall", C.muted)
		empty:SetPoint("TOPLEFT", 0, -4)
		local cells = {}
		local function Cell(i)
			local c = cells[i]
			if c then return c end
			c = CreateFrame("Button", nil, grid)
			c:SetSize(ICON, ICON)
			UI.Box(c, C.line, { 0, 0, 0, 1 })
			c.icon = c:CreateTexture(nil, "ARTWORK")
			c.icon:SetPoint("TOPLEFT", 2, -2)
			c.icon:SetPoint("BOTTOMRIGHT", -2, 2)
			c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
			c.check = UI.Tex(c, "OVERLAY", C.gold)
			c.check:SetSize(10, 10)
			c.check:SetPoint("BOTTOMRIGHT", -2, 2)
			c:SetScript("OnClick", function(self)
				local ch = Chosen()
				if IsChosen(ch, self.spell) then
					-- desmarca todas as patentes dele
					local n = SpellName(self.spell)
					for cid in pairs(ch) do
						if cid == self.spell or (n and SpellName(cid) == n) then ch[cid] = nil end
					end
				else
					ch[self.spell] = true
				end
				Changed()
			end)
			c:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.spell) then
					GameTooltip:AddLine(SpellName(self.spell) or "?")
				end
				GameTooltip:Show()
			end)
			c:SetScript("OnLeave", function() GameTooltip:Hide() end)
			cells[i] = c
			return c
		end

		local all = UI.Button(pick, 130, 24, L.CD_ALL)
		all:SetPoint("BOTTOMLEFT", 14, 12)
		all:SetScript("OnClick", function()
			local ch = Chosen()
			for _, id in ipairs(CD.BarSpells()) do ch[id] = true end
			Changed()
		end)
		local none = UI.Button(pick, 130, 24, L.CD_NONE)
		none:SetPoint("LEFT", all, "RIGHT", 8, 0)
		none:SetScript("OnClick", function()
			wipe(Chosen())
			Changed()
		end)
		local count = UI.Label(pick, "", "GameFontHighlightSmall", C.gold)
		count:SetPoint("LEFT", none, "RIGHT", 12, 0)

		UI.track[#UI.track + 1] = {
			Update = function()
				local list = CD.BarSpells()
				local ch = Chosen()
				local perRow = math.max(1, math.floor(((grid:GetWidth() or 600) + GAP) / (ICON + GAP)))
				local n = 0
				for i, id in ipairs(list) do
					local c = Cell(i)
					c.spell = id
					c.icon:SetTexture(SpellIcon(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
					local on = IsChosen(ch, id)
					c.icon:SetDesaturated(not on)
					c.icon:SetAlpha(on and 1 or 0.55)
					UI.Paint(c.edge, on and C.gold or C.line)
					c.check:SetShown(on)
					c:ClearAllPoints()
					c:SetPoint("TOPLEFT", ((i - 1) % perRow) * (ICON + GAP), -math.floor((i - 1) / perRow) * (ICON + GAP))
					c:Show()
					if on then n = n + 1 end
				end
				for i = #list + 1, #cells do cells[i]:Hide() end
				local rows = math.max(1, math.ceil(#list / perRow))
				pick:SetHeight(math.max(190, 56 + rows * (ICON + GAP) + 48))
				empty:SetShown(#list == 0)
				local _, sname
				if CD.CurrentSpec then _, sname = CD.CurrentSpec() end
				count:SetText(L.CD_COUNT:format(n) .. (sname and ("  ·  " .. sname) or ""))
			end,
		}
	end,
})

------------------------------------------------------------------------
-- Aba Brilho por buff
------------------------------------------------------------------------
local function SpellList(v)
	if type(v) == "table" then return v end
	return { v }
end

-- nomes das habilidades: "Raio, Cadeia de Raios" (ou "Raio, Cadeia e mais 3")
local function SpellNames(list, max)
	local out = {}
	for i, id in ipairs(list) do
		if max and i > max then
			return L.BG_MORE:format(table.concat(out, ", "), #list - max)
		end
		out[#out + 1] = SpellName(id) or "?"
	end
	return table.concat(out, ", ")
end
CD.SpellNames = SpellNames

-- cria a regra (troca a que já existia para o mesmo buff)
function CD.AddRule(aura, stacks, spells, auraName, auraIcon, kind)
	spells = SpellList(spells)
	if not aura or #spells == 0 then return false end
	local rules = Rules()
	for i = #rules, 1, -1 do
		if rules[i].aura == aura then table.remove(rules, i) end
	end
	if #rules >= MAX_RULES then return false end
	local copy = {}
	for _, id in ipairs(spells) do copy[#copy + 1] = id end
	rules[#rules + 1] = {
		aura = aura, auraName = auraName or SpellName(aura), auraIcon = auraIcon or SpellIcon(aura),
		stacks = math.max(1, math.min(20, tonumber(stacks) or 1)), spells = copy,
		kind = (kind == "missing" or kind == "present") and kind or nil,
	}
	return true
end

-- especialização atual (número padrão, nome da árvore e chave do perfil).
-- Suporta Retail (GetSpecialization), WoW Forever (C_SpecializationInfo + C_Traits)
-- e Classic (GetTalentTabInfo), incluindo Dual Spec (mesma árvore ou ainda sem pontos).
do
	local TREE_SPECS = {
		SHAMAN = { 262, 263, 264 }, MAGE = { 62, 63, 64 }, DRUID = { 102, 103, 105 },
		PALADIN = { 65, 66, 70 }, PRIEST = { 256, 257, 258 }, ROGUE = { 259, 260, 261 },
		WARLOCK = { 265, 266, 267 }, WARRIOR = { 71, 72, 73 }, HUNTER = { 253, 254, 255 },
	}
	local function PlainVal(v, kind)
		if v == nil or IsSecret(v) then return nil end
		if kind and type(v) ~= kind then return nil end
		return v
	end
	local function Call(fn, ...)
		if not fn then return nil end
		local ok, r = pcall(fn, ...)
		if ok then return r end
	end
	local function TreeOfGroup(group)
		local T = C_Traits
		if type(T) == "table" then
			local S = C_SpecializationInfo
			local cfg
			if S and S.GetCombatConfigIDForSpecGroup then
				cfg = PlainVal(Call(S.GetCombatConfigIDForSpecGroup, group), "number")
			end
			if not cfg and group == 1 and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
				cfg = PlainVal(Call(C_ClassTalents.GetActiveConfigID), "number")
			end
			local config = cfg and Call(T.GetConfigInfo, cfg)
			local treeID = type(config) == "table" and type(config.treeIDs) == "table" and PlainVal(config.treeIDs[1], "number")
			local displays = treeID and Call(T.GetGroupDisplayInfoByTreeID, treeID)
			if type(displays) == "table" then
				local groups, list = {}, {}
				for _, d in ipairs(displays) do
					local gid = type(d) == "table" and PlainVal(d.groupID, "number")
					if gid then
						local g = { name = PlainVal(d.displayName, "string"), order = PlainVal(d.orderIndex, "number") or #list, pts = 0 }
						groups[gid] = g
						list[#list + 1] = g
					end
				end
				local nodes = Call(T.GetTreeNodes, treeID)
				for _, nodeID in ipairs(type(nodes) == "table" and nodes or {}) do
					local info = Call(T.GetNodeInfo, cfg, nodeID)
					if type(info) == "table" and type(info.groupIDs) == "table" then
						local rank = PlainVal(info.ranksPurchased, "number") or 0
						if rank <= 0 then rank = PlainVal(info.activeRank, "number") or 0 end
						if rank > 0 then
							for _, gid in ipairs(info.groupIDs) do
								local g = groups[gid]
								if g then g.pts = g.pts + rank; break end
							end
						end
					end
				end
				table.sort(list, function(a, b) return a.order < b.order end)
				local best, idx
				for i, g in ipairs(list) do
					if g.pts > 0 and (not best or g.pts > best.pts) then best, idx = g, i end
				end
				if best then return idx, best.name, true end
				return nil, nil, #list > 0
			end
		end
		if GetNumTalentTabs and GetTalentTabInfo then
			local okT, n = pcall(GetNumTalentTabs)
			local cnt = okT and PlainVal(n, "number") or 0
			local bestPts, idx, bname = 0, nil, nil
			for i = 1, cnt do
				local okG, a, b, c, d, e = pcall(GetTalentTabInfo, i, false, false, group)
				if okG then
					local name = PlainVal(a, "string") or PlainVal(b, "string")
					local pts = PlainVal(c, "number") or PlainVal(e, "number") or 0
					if pts > bestPts then bestPts, idx, bname = pts, i, name end
				end
			end
			if idx then return idx, bname, true end
			return nil, nil, cnt > 0
		end
		return nil, nil, false
	end
	local function ActiveGroup()
		local S = C_SpecializationInfo
		if S and S.GetActiveSpecGroup then
			local ok, g = pcall(S.GetActiveSpecGroup)
			local n = ok and PlainVal(g, "number")
			if n and n >= 1 then return n end
		end
		if GetActiveTalentGroup then
			local ok, g = pcall(GetActiveTalentGroup)
			local n = ok and PlainVal(g, "number")
			if n and n >= 1 then return n end
		end
		return 1
	end
	local function NumGroups()
		local S = C_SpecializationInfo
		if S and S.GetNumSpecGroups then
			local ok, n = pcall(S.GetNumSpecGroups)
			local v = ok and PlainVal(n, "number")
			if v and v >= 1 then return v end
		end
		if GetNumTalentGroups then
			local ok, n = pcall(GetNumTalentGroups)
			local v = ok and PlainVal(n, "number")
			if v and v >= 1 then return v end
		end
		return 1
	end
	function CD.ResetSpec()
		CD._specCache = nil
		CD._specTabCache = nil
		if NS.Upgrades and NS.Upgrades.ResetTree then pcall(NS.Upgrades.ResetTree) end
	end
	function CD.CurrentSpec()
		local g = ActiveGroup()
		local c = CD._specCache
		if c and c[4] == g and (not c.miss or GetTime() < c.t) then
			return c[1], c[2], c[3]
		end
		if GetSpecialization and GetSpecializationInfo then
			local ok, idx = pcall(GetSpecialization)
			if ok and type(idx) == "number" then
				local ok2, id, name = pcall(GetSpecializationInfo, idx)
				if ok2 and type(id) == "number" then
					CD._specCache = { id, name, tostring(id), g }
					return id, name, tostring(id)
				end
			end
		end
		local idx, tname, ready = TreeOfGroup(g)
		if idx then
			local _, class = UnitClass("player")
			local id = (TREE_SPECS[class or ""] and TREE_SPECS[class or ""][idx]) or idx
			local pkey = tostring(id)
			-- Dual Spec com as duas árvores na mesma especialização: mantém perfis separados
			if g > 1 then
				local idx1 = TreeOfGroup(1)
				if idx1 == idx then pkey = pkey .. ":" .. g end
			end
			CD._specCache = { id, tname, pkey, g }
			return id, tname, pkey
		end
		-- sem especialização (nenhum ponto de talento): guarda a resposta por 2 s (antes
		-- relia a árvore de talentos inteira a cada chamada, dezenas de vezes por segundo)
		local key = (ready and (g > 1 or NumGroups() > 1)) and ("g" .. g) or nil
		CD._specCache = { nil, nil, key, g, miss = true, t = GetTime() + 2 }
		return nil, nil, key
	end
end
local function CurrentSpec() return CD.CurrentSpec() end
do
	local sev = CreateFrame("Frame")
	local SPEC_EVENTS = {
		PLAYER_SPECIALIZATION_CHANGED = true, ACTIVE_TALENT_GROUP_CHANGED = true,
		ACTIVE_PLAYER_SPECIALIZATION_CHANGED = true, PLAYER_TALENT_UPDATE = true,
		TRAIT_CONFIG_UPDATED = true, TRAIT_TREE_CHANGED = true,
	}
	for e in pairs(SPEC_EVENTS) do pcall(sev.RegisterEvent, sev, e) end
	sev:SetScript("OnEvent", function(_, event, unit)
		if not NS.db or not SPEC_EVENTS[event] then return end
		if event == "PLAYER_SPECIALIZATION_CHANGED" and unit and unit ~= "player" then return end
		CD.ResetSpec()
		local function Again()
			CD.ResetSpec()
			CD.Refresh()
			if NS.Refresh then NS.Refresh() end
		end
		if C_Timer and C_Timer.After then C_Timer.After(0.35, Again) else Again() end
	end)
end

local function Has(list, v)
	for _, x in ipairs(list or {}) do
		if x == v then return true end
	end
	return false
end

-- você tem este talento/feitiço? (true, false ou nil = o jogo não diz)
local function Knows(id)
	local fns = {}
	if C_SpellBook and C_SpellBook.IsSpellKnown then fns[#fns + 1] = C_SpellBook.IsSpellKnown end
	if IsSpellKnown then fns[#fns + 1] = IsSpellKnown end
	if #fns == 0 then return nil end
	for _, fn in ipairs(fns) do
		local ok, v = pcall(fn, id)
		if ok and v == true then return true end
	end
	return false
end

-- já teve este buff alguma vez (então tem o talento)
local function WasSeen(id)
	for _, s in ipairs(Seen()) do
		if s.id == id then return true end
	end
	return false
end

-- texto do feitiço no jogo (pede para carregar se ainda não veio)
local function Desc(id)
	if not (id and C_Spell and C_Spell.GetSpellDescription) then return nil end
	local ok, d = pcall(C_Spell.GetSpellDescription, id)
	if ok and type(d) == "string" and d ~= "" and not IsSecret(d) then return d:lower() end
	if C_Spell.RequestLoadSpellData then pcall(C_Spell.RequestLoadSpellData, id) end
end

-- das habilidades da sugestão, só as que o texto do buff/talento cita.
-- Se o texto não cita nenhuma (texto genérico ou não carregou), fica a lista.
local function Mentioned(p, spells)
	local text = (Desc(p.aura) or "") .. " " .. (p.talent and Desc(p.talent) or "")
	if text:match("^%s*$") then return spells, false end
	local out = {}
	for _, id in ipairs(spells) do
		local n = SpellName(id)
		if n and text:find(n:lower(), 1, true) then out[#out + 1] = id end
	end
	if #out == 0 then return spells, false end
	return out, true
end

-- Sugestões para a sua classe e especialização. Aparece só quando:
--   * o buff existe no seu jogo;
--   * você tem o talento (ou o buff já apareceu para você);
--   * alguma habilidade que ele melhora está nas suas barras (na sua patente);
--   * você ainda não tem regra para esse buff.
-- why = como foi conferido (para o /engenhoca sugestoes)
function CD.Suggestions(all)
	local _, class = UnitClass("player")
	local spec = CurrentSpec()
	local known = spec and Has(SPECS[class or ""], spec)
	local onBar = {}
	for _, id in ipairs(CD.BarSpells()) do
		local n = SpellName(id)
		if n and not onBar[n] then onBar[n] = id end
	end
	local have = {}
	for _, r in ipairs(Rules()) do have[r.aura] = true end
	local out = {}
	local all_ = {}
	for _, p in ipairs(PRESETS[class or ""] or {}) do all_[#all_ + 1] = p end
	for _, id in ipairs(DOTS[class or ""] or {}) do all_[#all_ + 1] = { kind = "missing", aura = id, spells = { id } } end
	for _, p in ipairs(all_) do
		local e = { aura = p.aura, stacks = p.stacks or 1, auraName = SpellName(p.aura), spells = {}, kind = p.kind }
		local fits = not known or not p.specs or Has(p.specs, spec)
		local talent = true
		if p.talent then
			local k = Knows(p.talent)
			talent = k ~= false or WasSeen(p.aura)
		end
		local used = {}
		for _, sid in ipairs(p.spells) do
			local n = SpellName(sid)
			local barId = n and onBar[n]
			if barId and not used[barId] then
				used[barId] = true
				e.spells[#e.spells + 1] = barId
			end
		end
		local checked = false
		if p.kind ~= "missing" then e.spells, checked = Mentioned(p, e.spells) end
		e.ok = fits and talent and e.auraName ~= nil and not have[p.aura] and #e.spells > 0
		e.why = ("spec %s, talento %s, texto %s, na barra %d"):format(fits and "ok" or "outra",
			talent and "ok" or "não", checked and "confere" or "genérico", #e.spells)
		if all then
			out[#out + 1] = e
		elseif e.ok then
			have[p.aura] = true
			out[#out + 1] = e
		end
	end
	return out
end

local ROW_H = 34
local MINI, MGAP = 28, 4

-- uma linha: ícone do buff, nome e cargas, » , habilidades e um botão
local function MakeRow(card, i, nSkills, nameW, right)
	local r = CreateFrame("Frame", nil, card)
	r:SetHeight(ROW_H - 4)
	r:SetPoint("TOPLEFT", card, "TOPLEFT", 14, -34 - (i - 1) * ROW_H)
	r:SetPoint("TOPRIGHT", card, "TOPRIGHT", right, -34 - (i - 1) * ROW_H)
	r.buff = SmallIcon(r, MINI)
	r.buff:SetPoint("LEFT", 0, 0)
	r.n = r.buff:CreateFontString(nil, "OVERLAY")
	NumFont(r.n, 12)
	r.n:SetPoint("BOTTOMRIGHT", -1, 2)
	r.bname = UI.Label(r, "", "GameFontHighlightSmall")
	r.bname:SetPoint("TOPLEFT", MINI + 6, -2)
	r.bname:SetWidth(nameW)
	r.bname:SetWordWrap(false)
	r.bsub = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.bsub:SetPoint("BOTTOMLEFT", MINI + 6, 2)
	r.bsub:SetWidth(nameW)
	r.bsub:SetWordWrap(false)
	r.arrow = UI.Label(r, "»", "GameFontNormalLarge", C.gold)
	r.arrow:SetPoint("LEFT", MINI + nameW + 12, 0)
	r.skills = {}
	for k = 1, nSkills do
		local c = SmallIcon(r, MINI, BLUE)
		c:SetPoint("LEFT", MINI + nameW + 30 + (k - 1) * (MINI + MGAP), 0)
		c:SetScript("OnClick", function(self)
			local rule = self.rule
			if not (rule and self.id and #rule.spells > 1) then return end
			rule.off = type(rule.off) == "table" and rule.off or {}
			if RuleSpellOff(rule, self.id) then
				local n = SpellName(self.id)
				for oid in pairs(rule.off) do
					if oid == self.id or (n and SpellName(oid) == n) then rule.off[oid] = nil end
				end
			else
				local active = 0
				for _, sid in ipairs(rule.spells) do
					if not RuleSpellOff(rule, sid) then active = active + 1 end
				end
				if active <= 1 then return end
				rule.off[self.id] = true
			end
			Changed()
		end)
		c:SetScript("OnEnter", function(self)
			GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
			if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.id) then
				GameTooltip:AddLine(SpellName(self.id) or "?")
			end
			if self.rule and #self.rule.spells > 1 then
				local off = RuleSpellOff(self.rule, self.id)
				GameTooltip:AddLine(" ")
				if off then
					GameTooltip:AddLine(L.BG_SKILL_OFF, 1, 0.65, 0.25)
				else
					GameTooltip:AddLine(L.BG_SKILL_ON, 0.45, 0.85, 0.45)
				end
			end
			GameTooltip:Show()
		end)
		c:SetScript("OnLeave", function() GameTooltip:Hide() end)
		r.skills[k] = c
	end
	r.more = UI.Label(r, "", "GameFontHighlightSmall", C.muted)
	r.more:SetPoint("LEFT", r.skills[nSkills], "RIGHT", 4, 0)
	r.buff:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.id) then
			GameTooltip:AddLine(SpellName(self.id) or "?")
		end
		GameTooltip:Show()
	end)
	r.buff:SetScript("OnLeave", function() GameTooltip:Hide() end)
	return r
end

local function FillRow(row, r, isSug)
	row.buff.id = r.aura
	row.buff.icon:SetTexture(r.auraIcon or SpellIcon(r.aura) or EX_BUFF)
	row.n:SetText((r.stacks or 1) > 1 and tostring(r.stacks) or "")
	row.bname:SetText(r.auraName or SpellName(r.aura) or ("#" .. tostring(r.aura)))
	local miss = r.kind == "missing"
	row.bsub:SetText(miss and L.BG_MISSING or (r.kind == "present" and L.BG_PRESENT)
		or ((r.stacks or 1) > 1 and L.BG_STACKS:format(r.stacks) or L.BG_ACTIVE))
	for k, c in ipairs(row.skills) do
		local id = r.spells[k]
		c.id = id
		c.rule = (not isSug) and r or nil
		if id then
			local off = (not isSug) and RuleSpellOff(r, id) or false
			c.icon:SetTexture(SpellIcon(id) or EX_SKILL)
			c.icon:SetDesaturated(off)
			c.icon:SetAlpha(off and 0.35 or 1)
			UI.Paint(c.edge, (isSug or off) and C.line or (miss and ORANGE or BLUE))
			c:Show()
		else
			c:Hide()
		end
	end
	row.more:SetText(#r.spells > #row.skills and ("+" .. (#r.spells - #row.skills)) or "")
	row:Show()
end

NS.AddPage({
	key = "buffglow", order = 20.2, title = L.BG_TAB, sub = L.BG_SUB, group = "combat",
	icon = "Interface\\Icons\\Spell_Nature_Lightning", desc = L.BG_DESC,
	build = function(body, f)
		NS.HeaderSwitch(f, function() return D().buffGlow end, function(v)
			D().buffGlow = v and true or false
			Changed()
		end)
		CD.pageShown = function() return f:IsVisible() end

		-- suas regras
		local list = NS.CardAt(body, L.SEC_BG_RULES, 0, 214)
		local toggleHint = UI.Label(list, L.BG_TOGGLE_HINT, "GameFontHighlightSmall", C.muted)
		toggleHint:SetPoint("LEFT", list.title, "RIGHT", 8, 0)
		toggleHint:SetPoint("RIGHT", list, "RIGHT", NS.PREV_R, 0)
		toggleHint:SetJustifyH("LEFT")
		toggleHint:SetWordWrap(false)
		local empty = UI.Label(list, L.BG_EMPTY, "GameFontHighlightSmall", C.muted)
		empty:SetPoint("TOPLEFT", 14, -40)
		empty:SetPoint("RIGHT", list, "RIGHT", NS.PREV_R, 0)
		local rows = {}
		local function Row(i)
			if rows[i] then return rows[i] end
			local r = MakeRow(list, i, 5, 120, NS.PREV_R)
			r.del = UI.Button(r, 60, 22, L.BG_REMOVE)
			r.del:SetPoint("RIGHT", 0, 0)
			r.del:SetScript("OnClick", function(self)
				table.remove(Rules(), self.index)
				Changed()
			end)
			rows[i] = r
			return r
		end
		BuffPreview(list)

		-- sugestões para você
		local sug = NS.CardAt(body, L.SEC_BG_SUG, -224, 240)
		local forWho = UI.Label(sug, "", "GameFontHighlightSmall", C.muted)
		forWho:SetPoint("LEFT", sug.title, "RIGHT", 8, 0)
		local none = UI.Label(sug, L.BG_SUG_NONE, "GameFontHighlightSmall", C.muted)
		none:SetPoint("TOPLEFT", 14, -40)
		none:SetPoint("RIGHT", sug, "RIGHT", -14, 0)
		local hint = UI.Label(sug, L.BG_SUG_HINT, "GameFontHighlightSmall", C.muted)
		hint:SetPoint("BOTTOMLEFT", 14, 12)
		hint:SetPoint("RIGHT", sug, "RIGHT", -14, 0)
		local srows = {}
		local function SRow(i)
			if srows[i] then return srows[i] end
			local r = MakeRow(sug, i, 8, 170, -14)
			r.use = UI.Button(r, 80, 22, L.BG_USE, "primary")
			r.use:SetPoint("RIGHT", 0, 0)
			r.use:SetScript("OnClick", function(self)
				local s = self.sug
				if s and not CD.AddRule(s.aura, s.stacks, s.spells, s.auraName, nil, s.kind) then NS.Print(L.BG_FULL) end
				Changed()
			end)
			srows[i] = r
			return r
		end

		UI.track[#UI.track + 1] = {
			Update = function()
				if f:IsVisible() and not inCombat then CD.RecordSeen() end
				local rules = Rules()
				for i, r in ipairs(rules) do
					local row = Row(i)
					FillRow(row, r, false)
					row.del.index = i
				end
				for i = #rules + 1, #rows do rows[i]:Hide() end
				empty:SetShown(#rules == 0)

				local sugs = CD.Suggestions()
				local n = 0
				for _, s in ipairs(sugs) do
					if n >= 5 then break end
					n = n + 1
					local row = SRow(n)
					FillRow(row, s, true)
					row.use.sug = s
				end
				for i = n + 1, #srows do srows[i]:Hide() end
				none:SetShown(n == 0)
				local cname = UnitClass("player") or ""
				local _, sname = CurrentSpec()
				forWho:SetText(L.BG_FOR:format(sname and (cname .. " " .. sname) or cname))
			end,
		}
	end,
})

-- o texto de um feitiço chegou: atualiza a aba (as sugestões dependem dele)
local load = CreateFrame("Frame")
pcall(load.RegisterEvent, load, "SPELL_DATA_LOAD_RESULT")
load:SetScript("OnEvent", function()
	if CD.pageShown and CD.pageShown() then NS.Refresh() end
end)

-- /engenhoca sugestoes: por que cada sugestão aparece (ou não)
local function SugReport()
	NS.Print(L.DIAG_SUG)
	local spec, sname = CurrentSpec()
	print(("   especialização: %s (%s)"):format(tostring(sname), tostring(spec)))
	local list = CD.Suggestions(true)
	if #list == 0 then print("   (nenhuma para a sua classe)") end
	for _, e in ipairs(list) do
		print(("   %s %s (%d): %s  -> %s"):format(e.ok and "|cff55ff55SIM|r" or "|cffff5555não|r",
			tostring(e.auraName or e.aura), e.stacks, e.why, #e.spells > 0 and SpellNames(e.spells) or "-"))
	end
end
NS.Slash = NS.Slash or {}
NS.Slash.sugestoes = SugReport
NS.Slash["sugestões"] = SugReport

------------------------------------------------------------------------
-- Barra de destaque: uma barra só com as habilidades que importam (as
-- escolhidas em Habilidades e as das regras de Procs e DoTs), com o mesmo
-- número e os mesmos brilhos. Só visual (o clique passa direto) ou
-- clicável (botões seguros do jogo). Regra do jogo: botões clicáveis não
-- podem ser mudados em combate, então mudanças feitas em luta esperam ela
-- acabar.
------------------------------------------------------------------------
local hbar, mover
local unlocked = false
local pendingBar = false
local BAR_MAX, REM_MAX, BAR_GAP = 12, 10, 4

local function B() return BarCfg() end
local function Locked() return InCombatLockdown and InCombatLockdown() end

-- ordena uma lista de feitiços respeitando a ordem personalizada (padrão = ordem das barras do jogo)
local function SortByCustom(list, ord)
	if not (ord and next(ord)) then return end
	local def = {}
	for i, id in ipairs(list) do def[id] = i end
	table.sort(list, function(a, b)
		local oa, ob = tonumber(ord[a]), tonumber(ord[b])
		if oa and ob and oa ~= ob then return oa < ob end
		if oa and not ob then return true end
		if ob and not oa then return false end
		return (def[a] or 0) < (def[b] or 0)
	end)
end

-- habilidades da barra, na ordem escolhida (ou das suas barras de ação)
-- devolve: lista completa, nMain (principais), remRows (quantos em cada fileira de lembrete)
function CD.BarList()
	local d = D()
	local chosen = Chosen()
	local ord = BarOrder()
	local main = {}
	for _, id in ipairs(CD.BarSpells()) do
		if (d.enabled and IsChosen(chosen, id)) or (d.buffGlow and RuleFor(id)) then
			main[#main + 1] = id
			if #main >= BAR_MAX then break end
		end
	end
	SortByCustom(main, ord)
	local out = {}
	local have = {}
	for _, id in ipairs(main) do
		have[id] = true
		out[#out + 1] = id
	end
	local nMain = #out
	-- buffs para lembrar: limite próprio (até REM_MAX), sem disputar espaço com a fileira principal
	local rem = Reminders()
	local remList = {}
	-- na ordem das suas barras; os marcados que não estão na barra vão para a direita
	-- (a lista já troca a patente da barra pela mais alta que você conhece)
	if next(rem) then
		for _, e in ipairs(CD.RemindCandidates()) do
			if #remList >= REM_MAX then break end
			if rem[e.id] and not have[e.id] then
				have[e.id] = true
				remList[#remList + 1] = e.id
			end
		end
	end
	local remRows = {}
	if #remList > 0 then
		if B().remindSplit then
			local buckets = { buff = {}, combat = {}, totem = {}, racial = {} }
			for _, id in ipairs(remList) do
				local g = CD.RemindGroupOf(id)
				local bk = buckets[g] or buckets.buff
				bk[#bk + 1] = id
			end
			for _, gk in ipairs({ "buff", "combat", "totem", "racial" }) do
				local bk = buckets[gk]
				if #bk > 0 then
					SortByCustom(bk, ord)
					remRows[#remRows + 1] = #bk
					for _, id in ipairs(bk) do out[#out + 1] = id end
				end
			end
		else
			SortByCustom(remList, ord)
			-- a racial fica sempre no fim
			local rac = {}
			for i = #remList, 1, -1 do
				if CD.IsRacial(remList[i]) then table.insert(rac, 1, table.remove(remList, i)) end
			end
			for _, id in ipairs(rac) do remList[#remList + 1] = id end
			remRows[1] = #remList
			for _, id in ipairs(remList) do out[#out + 1] = id end
		end
	end
	return out, nMain, remRows
end

-- move uma habilidade dentro da sua seção (principais ou fileira de lembretes)
function CD.MoveBarItem(fromIdx, toIdx)
	local list, nMain, remRows = CD.BarList()
	if not (list[fromIdx] and list[toIdx]) or fromIdx == toIdx then return false end
	-- descobre o intervalo [lo, hi] da seção de cada índice
	local function Span(idx)
		if idx <= nMain then return 1, nMain end
		local cur = nMain
		for _, n in ipairs(remRows) do
			if idx <= cur + n then return cur + 1, cur + n end
			cur = cur + n
		end
		return nMain + 1, #list
	end
	local lo1, hi1 = Span(fromIdx)
	local lo2, hi2 = Span(toIdx)
	if lo1 ~= lo2 or hi1 ~= hi2 then return false end
	local sec = {}
	for i = lo1, hi1 do sec[#sec + 1] = list[i] end
	local item = table.remove(sec, fromIdx - lo1 + 1)
	table.insert(sec, toIdx - lo1 + 1, item)
	local ord = BarOrder()
	for i, id in ipairs(sec) do ord[id] = i end
	if Locked() then NS.Print(L.HB_NOCOMBAT) end
	CD.LayoutBar()
	NS.Refresh()
	return true
end

-- onde fica cada botão: principais numa fileira (tamanho S) e uma ou mais
-- fileiras de lembretes (tamanho R), ao lado ou embaixo/em cima, centralizadas.
-- Devolve { {x, y, sz}, ... } (do canto de cima à esquerda, y para baixo), largura e altura.
function CD.BarGeometry(nM, remRows, S, G, at, R)
	R = R or S
	local rows = {}
	if type(remRows) == "number" then
		if remRows > 0 then rows[1] = remRows end
	elseif type(remRows) == "table" then
		for _, n in ipairs(remRows) do
			if type(n) == "number" and n > 0 then rows[#rows + 1] = n end
		end
	end
	local function RowW(n, sz) return n > 0 and (n * sz + (n - 1) * G) or 0 end
	local wM = RowW(nM, S)
	local maxWR = 0
	for _, n in ipairs(rows) do
		local w = RowW(n, R)
		if w > maxWR then maxWR = w end
	end
	local hasR = #rows > 0
	local both = nM > 0 and hasR
	local vgap = math.max(G, 4)
	local pos, W, H = {}, 0, S
	if at == "below" or at == "above" then
		local hR = hasR and (#rows * R + (#rows - 1) * vgap) or 0
		W = math.max(wM, maxWR)
		H = (nM > 0 and S or 0) + hR + (both and vgap or 0)
		local yM = (at == "above" and both) and (hR + vgap) or 0
		local yR0 = (at == "below" and both) and (S + vgap) or 0
		for i = 1, nM do
			pos[i] = { (W - wM) / 2 + (i - 1) * (S + G), yM, S }
		end
		local idx = nM
		for r, n in ipairs(rows) do
			local wr = RowW(n, R)
			local yr = yR0 + (r - 1) * (R + vgap)
			for j = 1, n do
				idx = idx + 1
				pos[idx] = { (W - wr) / 2 + (j - 1) * (R + G), yr, R }
			end
		end
	else
		local sep = both and (math.max(G, 4) + math.max(4, math.floor(S / 4))) or 0
		local hR = hasR and (#rows * R + (#rows - 1) * vgap) or 0
		W = wM + sep + maxWR
		H = math.max(nM > 0 and S or 0, hR)
		local xM = at == "left" and (maxWR + sep) or 0
		local xR = at == "left" and 0 or (wM + sep)
		local yM = (H - S) / 2
		for i = 1, nM do
			pos[i] = { xM + (i - 1) * (S + G), yM, S }
		end
		local yR0 = (H - hR) / 2
		local idx = nM
		for r, n in ipairs(rows) do
			local wr = RowW(n, R)
			local xr = xR + (at == "left" and (maxWR - wr) or 0)
			local yr = yR0 + (r - 1) * (R + vgap)
			for j = 1, n do
				idx = idx + 1
				pos[idx] = { xr + (j - 1) * (R + G), yr, R }
			end
		end
	end
	return pos, math.max(W, S), math.max(H, S)
end

local function SavePos()
	local cx, cy = hbar:GetCenter()
	local ux, uy = UIParent:GetCenter()
	if cx and ux then
		local k = (hbar:GetEffectiveScale() or 1) / (UIParent:GetEffectiveScale() or 1)
		B().x = math.floor(cx * k - ux + 0.5)
		B().y = math.floor(cy * k - uy + 0.5)
	end
end

local function BarFrame()
	if hbar then return hbar end
	hbar = CreateFrame("Frame", "EngenhocaHighlightBar", UIParent, "SecureHandlerStateTemplate")
	hbar:SetSize(BAR_GAP, BAR_GAP)
	hbar:SetMovable(true)
	hbar:SetClampedToScreen(true)
	hbar:SetFrameStrata("MEDIUM")
	-- moldura para arrastar (só aparece destravada)
	mover = CreateFrame("Frame", nil, hbar)
	mover:SetPoint("TOPLEFT", -6, 22)
	mover:SetPoint("BOTTOMRIGHT", 6, -6)
	mover:SetFrameLevel(hbar:GetFrameLevel() + 40)
	UI.Box(mover, C.gold, { 0, 0, 0, 0.35 })
	local tip = UI.Label(mover, L.HB_MOVE_HINT, "GameFontHighlightSmall", C.gold)
	tip:SetPoint("TOP", 0, -4)
	mover:EnableMouse(true)
	mover:RegisterForDrag("LeftButton")
	mover:SetScript("OnDragStart", function()
		if not Locked() then hbar:StartMoving() end
	end)
	mover:SetScript("OnDragStop", function()
		hbar:StopMovingOrSizing()
		SavePos()
		CD.LayoutBar()
	end)
	mover:SetScript("OnMouseUp", function(_, button)
		if button == "RightButton" then CD.UnlockBar(false) end
	end)
	mover:Hide()
	return hbar
end

local function BarButton(i)
	local b = barButtons[i]
	if b then return b end
	b = CreateFrame("Button", "EngenhocaHighlightBarButton" .. i, hbar, "SecureActionButtonTemplate")
	if not pcall(b.RegisterForClicks, b, "AnyUp", "AnyDown") then pcall(b.RegisterForClicks, b, "AnyUp") end
	b:SetAttribute("type", "spell")
	b.tioBar = true
	-- camada do alcance: tudo que se vê do botão fica dentro dela
	b.vis = CreateFrame("Frame", nil, b)
	b.vis:SetAllPoints()
	b.artUse = CreateFrame("Frame", nil, b.vis)
	b.artUse:SetAllPoints()
	b.art = CreateFrame("Frame", nil, b.artUse)
	b.art:SetAllPoints()
	UI.Box(b.art, { 0, 0, 0, 1 }, { 0, 0, 0, 1 })
	b.icon = b.art:CreateTexture(nil, "ARTWORK")
	b.icon:SetPoint("TOPLEFT", 1, -1)
	b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
	b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	local hl = b:CreateTexture(nil, "HIGHLIGHT")
	hl:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
	hl:SetBlendMode("ADD")
	hl:SetAllPoints(b.icon)
	b:SetScript("OnEnter", function(self)
		if not self.tioSpell then return end
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.tioSpell) then
			GameTooltip:AddLine(SpellName(self.tioSpell) or "?")
		end
		local o = overlays[self]
		if self.tioRemind and o and o.remUnit == "target" and o.remHas == false then
			GameTooltip:AddLine(L.HB_REMIND_TARGET:format(UnitName("target") or "?"), 1, 0.6, 0.2)
		end
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	barButtons[i] = b
	return b
end

local function Visibility(state)
	if RegisterStateDriver then
		RegisterStateDriver(hbar, "visibility", state)
	elseif state == "hide" then
		hbar:Hide()
	else
		hbar:Show()
	end
end

local function ButtonVisibility(b, state)
	if not b then return end
	if state and RegisterStateDriver then
		RegisterStateDriver(b, "visibility", state)
	else
		if UnregisterStateDriver then UnregisterStateDriver(b, "visibility") end
		if state == "hide" then b:Hide() elseif state == "show" then b:Show() end
	end
end

-- monta a barra (fora de combate); em combate, deixa para depois
function CD.LayoutBar()
	if not NS.db then return end
	if Locked() then
		pendingBar = true
		Map()
		return
	end
	pendingBar = false
	local d = B()
	if not d.enabled then
		CD.colOK = false
		if NS.PlaceColumn then pcall(NS.PlaceColumn) end
		if hbar then
			Visibility("hide")
			mover:Hide()
			unlocked = false
		end
		for _, b in ipairs(barButtons) do
			b.tioSpell, b.tioRemind = nil, nil
			ButtonVisibility(b, nil)
			b:Hide()
		end
		if CD.CleanseLayout then pcall(CD.CleanseLayout) end
		Map()
		return
	end
	BarFrame()
	local list, nMain, remRows = CD.BarList()
	local S = math.max(24, math.min(96, tonumber(d.size) or 44))
	local R = d.remindSmall and math.max(22, math.floor(S * 0.75 + 0.5)) or S
	local GAP = math.max(0, math.min(20, tonumber(d.gap) or BAR_GAP))
	local pos, W, H = CD.BarGeometry(nMain, remRows, S, GAP, d.remindAt, R)
	local splitCombat = (not unlocked) and d.when == "buffs"
	for i, id in ipairs(list) do
		local b = BarButton(i)
		local sz = pos[i][3] or S
		b:SetSize(sz, sz)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", hbar, "TOPLEFT", pos[i][1], -pos[i][2])
		b:SetAttribute("spell", id)
		b.tioSpell = id
		b.tioRemind = Reminders()[id] and true or nil
		b.icon:SetTexture(SpellIcon(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
		local click = d.click == true or (d.click == "buffs" and b.tioRemind == true)
		b:EnableMouse(click)
		b.tioMouse = click
		if splitCombat and not b.tioRemind then
			ButtonVisibility(b, "[combat] show; hide")
		else
			ButtonVisibility(b, nil)
			b:Show()
		end
	end
	for i = #list + 1, #barButtons do
		barButtons[i].tioSpell, barButtons[i].tioRemind = nil, nil
		ButtonVisibility(barButtons[i], nil)
		barButtons[i]:Hide()
	end
	-- destravada e vazia: mostra o espaço de 4 botões para poder posicionar
	if #list == 0 then W, H = unlocked and (4 * S + 3 * GAP) or S, S end
	hbar:SetSize(W, H)
	hbar:ClearAllPoints()
	local hx, hy, hcol
	if (not unlocked) and NS.Orbs and NS.Orbs.HighlightDockPos then
		hx, hy, hcol = NS.Orbs.HighlightDockPos()
	end
	if hx and hy then
		hbar:SetPoint("BOTTOM", UIParent, "BOTTOM", hx, hy)
	else
		hbar:SetPoint("CENTER", UIParent, "CENTER", d.x or 0, d.y or -190)
	end
	-- coluna do meio: com a Barra no centro da tela, a barra de lançamento, o
	-- auto-ataque e a Rotação ficam empilhados logo acima dela (NS.PlaceColumn)
	-- (encaixada no meio pelo Modelo, com o Grupo ligado, também é a base da coluna)
	CD.colOK = (not (hx and hy) or hcol == true) and (not unlocked) and #list > 0
	-- a altura mudou e o Modelo encaixa a barra no meio: ele refaz a pilha (lançamento em cima)
	local newH = #list > 0 and H or 0
	if hcol and CD.barH ~= newH and NS.Orbs and NS.Orbs.OnPartyChanged then
		CD.barH = newH
		pcall(NS.Orbs.OnPartyChanged)
	end
	CD.barH = newH
	if NS.PlaceColumn then pcall(NS.PlaceColumn) end
	if unlocked then
		Visibility("show")
	elseif #list == 0 then
		Visibility("hide")
	elseif d.when == "combat" then
		Visibility("[combat] show; hide")
	else
		Visibility("show")
	end
	mover:SetShown(unlocked)
	Map()
	if CD.CleanseLayout then pcall(CD.CleanseLayout) end
end

-- a Barra de destaque, quando está no centro da tela e com botões: a base
-- da coluna do meio (lançamento, auto-ataque e Rotação acima dela)
-- altura da Barra de destaque (0 = desligada ou vazia): o Modelo reserva o espaço no meio
function CD.BarHeight()
	if not (NS.db and B().enabled) then return 0 end
	return CD.barH or 0
end

function CD.ColumnBase()
	if CD.colOK and hbar then return hbar end
	return nil
end

function CD.UnlockBar(v)
	if Locked() then
		NS.Print(L.HB_NOCOMBAT)
		return
	end
	if v and not B().enabled then
		NS.Print(L.HB_OFF)
		return
	end
	unlocked = v and true or false
	CD.LayoutBar()
	NS.Refresh()
end
function CD.BarUnlocked() return unlocked end

------------------------------------------------------------------------
-- Tirar debuffs: ao lado da Barra, um botão da habilidade que você escolheu (Forma de
-- Pedra, Curar Veneno...) que só aparece quando você está com um debuff que ela tira.
-- Quem mostra é o quadro de debuffs do próprio jogo (vale em combate): o ícone e o
-- brilho na cor do tipo (veneno verde, doença marrom, maldição roxa, magia azul).
-- Clicável como a Barra; em recarga ou sem recurso fica apagado.
-- (Sangramento não é um "tipo" de debuff no jogo: não dá para acompanhar assim.)
------------------------------------------------------------------------
CD.CLEANSE = {
	{ 20594, { "Poison", "Disease" } },            -- Forma de Pedra (anão)
	{ 526, { "Poison" } }, { 8946, { "Poison" } }, -- Curar Veneno (xamã / druida)
	{ 2893, { "Poison" } },                        -- Suprimir Veneno
	{ 2870, { "Disease" } }, { 528, { "Disease" } }, -- Curar Doença (xamã / sacerdote)
	{ 552, { "Disease" } },                        -- Suprimir Doença
	{ 475, { "Curse" } }, { 2782, { "Curse" } },   -- Remover Maldição (mago / druida)
	{ 1152, { "Poison", "Disease" } },             -- Purificar (paladino)
	{ 4987, { "Poison", "Disease", "Magic" } },    -- Purificação (paladino)
	{ 527, { "Magic" } },                          -- Dissipar Magia (sacerdote)
	{ 8166, { "Poison" } }, { 8170, { "Disease" } }, -- totens de purificação
}
CD.DISPEL_COLOR = {
	Poison = { 0.15, 0.85, 0.15 }, Disease = { 0.75, 0.5, 0.1 }, Curse = { 0.7, 0.2, 1 }, Magic = { 0.25, 0.6, 1 },
}
function CD.CleanseSet() return PerChar("cleanse") end
-- as que você conhece: { { id = patente mais alta, base, types } }
function CD.CleanseCandidates()
	local out, seen = {}, {}
	for _, e in ipairs(CD.CLEANSE) do
		local n = SpellName(e[1])
		if n and not seen[n] then
			local id = CD.BestRank(n, e[1])
			if id then
				seen[n] = true
				out[#out + 1] = { id = id, base = e[1], types = e[2] }
			end
		end
	end
	return out
end
CD.cleanseBtns = {}
local function CleanseBtn(i)
	local b = CD.cleanseBtns[i]
	if b then return b end
	b = CreateFrame("Button", nil, hbar, "SecureActionButtonTemplate")
	b:RegisterForClicks("AnyUp", "AnyDown")
	b:SetAttribute("type", "spell")
	-- (portões: sem recurso / em recarga = apagado; o jogo decide mesmo em combate)
	b.use = CreateFrame("Frame", nil, b)
	b.use:SetAllPoints()
	b.cd = CreateFrame("Frame", nil, b.use)
	b.cd:SetAllPoints()
	b.nat = {}
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		if not (self.spell and pcall(GameTooltip.SetSpellByID, GameTooltip, self.spell)) then
			GameTooltip:AddLine(SpellName(self.spell) or "?")
		end
		GameTooltip:AddLine(L.HB_CLEANSE_TIP, 0.7, 0.7, 0.7, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	CD.cleanseBtns[i] = b
	return b
end
function CD.CleanseLayout()
	if not NS.db or Locked() or not hbar then return end
	local d = B()
	local on = CD.CleanseSet()
	local list = {}
	if d.enabled then
		for _, e in ipairs(CD.CleanseCandidates()) do
			if on[e.base] then list[#list + 1] = e end
		end
	end
	local S = math.max(24, math.min(96, tonumber(d.size) or 44))
	local GAP = math.max(0, math.min(20, tonumber(d.gap) or BAR_GAP))
	local click = d.click == true or d.click == "buffs"
	for i, e in ipairs(list) do
		local b = CleanseBtn(i)
		b.spell = e.id
		b:SetAttribute("spell", e.id)
		b:SetSize(S, S)
		b:ClearAllPoints()
		b:SetPoint("TOPLEFT", hbar, "TOPRIGHT", GAP + 6 + (i - 1) * (S + GAP), 0)
		b:EnableMouse(click)
		-- um quadro do jogo por tipo (cada um com a sua cor)
		for _, t in ipairs(e.types) do
			local n = b.nat[t]
			if not n then
				local holder = CreateFrame("Frame", nil, b.cd)
				holder:SetAllPoints()
				-- (se o jogo não aceitar este filtro, não desliga o quadro dos outros recursos)
				local st0, why0 = nativeState, nativeWhy
				local s = Native.New(holder, "dispel:" .. t, 1, "player", "HARMFUL",
					{ includeDispelTypes = { [t] = true } })
				if not s and nativeState == false and st0 ~= false then
					nativeState, nativeWhy = st0, why0
					CD.cleanseWhy = "o jogo não aceitou o filtro por tipo de debuff"
				end
				if s then
					local g = Native.Glow(s, CD.DISPEL_COLOR[t] or ORANGE)
					n = { s = s, g = g, holder = holder }
					b.nat[t] = n
				end
			end
			if n then
				n.holder:Show()
				pcall(n.g.icon.SetTexture, n.g.icon, SpellIcon(e.id) or 134400)
				n.g.icon:Show()
				if Native.SizeGlow then pcall(Native.SizeGlow, n.g, S) end
			end
		end
		-- (tipos que esta habilidade não tira: escondidos)
		for t, n in pairs(b.nat) do
			local want = false
			for _, x in ipairs(e.types) do if x == t then want = true end end
			if not want then n.holder:Hide() end
		end
		b:Show()
	end
	for i = #list + 1, #CD.cleanseBtns do CD.cleanseBtns[i]:Hide() end
	CD.CleansePaint()
end
local function GateAlpha(f, v)
	if IsSecret(v) then
		if not pcall(f.SetAlphaFromBoolean, f, v, 1, 0.35) then f:SetAlpha(1) end
	elseif v == nil then f:SetAlpha(1)
	else f:SetAlpha(v and 1 or 0.35) end
end
function CD.CleansePaint()
	for _, b in ipairs(CD.cleanseBtns) do
		if b:IsShown() and b.spell then
			GateAlpha(b.use, SpellUsable(b.spell))
			local okC, info = pcall(C_Spell.GetSpellCooldown, b.spell)
			local gcd = okC and type(info) == "table" and not IsSecret(info.isOnGCD) and info.isOnGCD
			if not gcd then
				local okD, dur = pcall(C_Spell.GetSpellCooldownDuration, b.spell)
				local okZ, zero = false, nil
				if okD and dur then okZ, zero = pcall(dur.IsZero, dur) end
				-- (zero pode vir secreto: não testar com "or", só repassar)
				if okZ then GateAlpha(b.cd, zero) else GateAlpha(b.cd, nil) end
			end
		end
	end
end

-- peça do modo de edição: a barra inteira (vazia: o espaço de 4 botões)
if NS.Movers then
	NS.Movers.Register({
		key = "hbar", name = L.MV_HBAR, order = 50, avoid = true,
		active = function() return B().enabled == true end,
		frame = function() return BarFrame() end,
		size = function()
			local d = B()
			local S = math.max(24, math.min(96, tonumber(d.size) or 44))
			local G = math.max(0, math.min(20, tonumber(d.gap) or BAR_GAP))
			if #CD.BarList() == 0 then return 4 * S + 3 * G, S end
			return nil
		end,
		get = function()
			local M = NS.Movers
			local hx, hy
			if M and M.Dock then hx, hy = M.Dock("HighlightDockPos") end
			if hx and hy then
				local f = BarFrame()
				local cx, cy
				if f and M.Center then cx, cy = M.Center(f) end
				if cx and cy then return cx, cy end
				local uh = UIParent:GetHeight() or 768
				local S = math.max(24, math.min(96, tonumber(B().size) or 44))
				return hx, -uh / 2 + hy + S / 2
			end
			local d = B()
			return d.x or 0, d.y or -190
		end,
		set = function(x, y)
			if NS.Movers and NS.Movers.Release then NS.Movers.Release("hbar", "HighlightDockPos") end
			B().x, B().y = x, y
			CD.LayoutBar()
		end,
		reset = function()
			if NS.Movers and NS.Movers.Unrelease and NS.Movers.Unrelease("hbar") then
				CD.LayoutBar()
				return
			end
			B().x, B().y = 0, -190
			CD.LayoutBar()
		end,
	})
end

-- terminou o combate: aplica o que mudou durante a luta
local barEv = CreateFrame("Frame")
pcall(barEv.RegisterEvent, barEv, "PLAYER_REGEN_ENABLED")
barEv:SetScript("OnEvent", function()
	if pendingBar then CD.LayoutBar() end
end)

-- botão de teste: liga os brilhos de teste e pisca a barra
function CD.TestBar()
	if not B().enabled then
		NS.Print(L.HB_OFF)
		return
	end
	if not Locked() and B().when == "buffs" then
		for _, b in ipairs(barButtons) do
			if b.tioSpell then ButtonVisibility(b, nil); b:Show() end
		end
		if C_Timer and C_Timer.After then
			C_Timer.After(4.2, function() if not Locked() then CD.LayoutBar() end end)
		end
	end
	CD.Test()
	CD.AuraTest()
	if hbar and hbar:IsShown() then NS.Ping(hbar) end
end

------------------------------------------------------------------------
-- Ícones do exemplo da barra, do SEU personagem: 1 e 2 = habilidades da
-- barra (ou das suas barras de ação); 3 = a de uma regra de proc; 4 = o
-- efeito de uma regra "falta no alvo"; 5 = um buff para lembrar. Sem regra
-- ainda: as sugestões da sua classe. Sem nada: ícone neutro.
------------------------------------------------------------------------
function CD.PreviewIcons()
	local Q = "Interface\\Icons\\INV_Misc_QuestionMark"
	local used = {}
	local function Icon(id)
		if not id or used[id] then return nil end
		local ok, tex = pcall(SpellIcon, id)
		if ok and tex and not IsSecret(tex) then
			used[id] = true
			return tex
		end
	end
	local _, class = UnitClass("player")
	local presets = PRESETS[class or ""] or {}
	local function FromRules(kind)
		for _, r in ipairs(Rules()) do
			if r.kind == kind then
				if kind == "missing" then
					local tex = r.auraIcon or Icon(r.aura)
					if tex then return tex end
				else
					for _, s in ipairs(r.spells or {}) do
						local tex = Icon(s)
						if tex then return tex end
					end
				end
			end
		end
		for _, r in ipairs(presets) do
			if r.kind == kind then
				local tex = kind == "missing" and Icon(r.aura) or Icon(r.spells and r.spells[1])
				if tex then return tex end
			end
		end
	end
	local out = {}
	out[3] = FromRules(nil)
	out[4] = FromRules("missing")
	-- lembrete: um buff escolhido para lembrar (ou um que dá para lembrar)
	for id in pairs(Reminders()) do
		out[5] = Icon(id)
		if out[5] then break end
	end
	if not out[5] and CD.RemindCandidates then
		local ok, list = pcall(CD.RemindCandidates)
		if ok and type(list) == "table" then
			for _, x in ipairs(list) do
				out[5] = Icon(type(x) == "table" and (x.id or x.spell) or x)
				if out[5] then break end
			end
		end
	end
	-- 1 e 2: o que está na barra; se não, as suas barras de ação
	local okL, main = pcall(CD.BarList)
	local pool = {}
	for _, id in ipairs(okL and main or {}) do pool[#pool + 1] = id end
	for _, id in ipairs(CD.BarSpells()) do pool[#pool + 1] = id end
	for _, k in ipairs({ 1, 2 }) do
		for _, id in ipairs(pool) do
			out[k] = Icon(id)
			if out[k] then break end
		end
	end
	for i = 1, 5 do out[i] = out[i] or Q end
	return out
end

------------------------------------------------------------------------
-- Exemplo: uma barrinha de 4 botões: pronta (dourado), contando, proc
-- (azul) e DoT faltando (laranja). Mostra se o clique usa ou só passa.
------------------------------------------------------------------------
local function BarPreview(card)
	local p = UI.Preview(card)
	local cells = {}
	local icons = CD.PreviewIcons()
	local colors = { GOLD, nil, BLUE, ORANGE, ORANGE }
	local N = #icons
	for i = 1, N do
		local c = CreateFrame("Frame", nil, p)
		UI.Box(c, { 0, 0, 0, 1 }, { 0, 0, 0, 1 })
		c.icon = c:CreateTexture(nil, "ARTWORK")
		c.icon:SetPoint("TOPLEFT", 1, -1)
		c.icon:SetPoint("BOTTOMRIGHT", -1, 1)
		c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		c.icon:SetTexture(icons[i])
		c.shade = UI.Tex(c, "OVERLAY", { 0, 0, 0, 0.6 })
		c.shade:SetPoint("BOTTOMLEFT", 1, 1)
		c.shade:SetPoint("BOTTOMRIGHT", -1, 1)
		c.num = c:CreateFontString(nil, "OVERLAY")
		NumFont(c.num, 14)
		c.num:SetPoint("CENTER")
		c.gl = CreateFrame("Frame", nil, c)
		c.gl:SetAllPoints()
		if colors[i] then c.g = CD.MakeGlow(c.gl, colors[i]) end
		cells[i] = c
	end
	local info = UI.Label(p, "", "GameFontHighlightSmall", C.muted)
	info:SetPoint("TOP", 0, -108)
	local hand = p:CreateTexture(nil, "OVERLAY", nil, 7)
	hand:SetTexture("Interface\\Cursor\\Point")
	hand:SetSize(20, 20)
	local t, again = 0, 0
	p:SetScript("OnUpdate", function(_, e)
		t = (t + e) % 6
		-- os ícones seguem as suas barras e regras (confere de vez em quando)
		again = again - e
		if again <= 0 then
			again = 2
			local now = CD.PreviewIcons()
			for i, c in ipairs(cells) do c.icon:SetTexture(now[i]) end
		end
		local d = B()
		-- tamanho e espaço proporcionais aos de verdade (cabendo no quadro)
		local S = math.floor((d.size or 44) * 0.55)
		local R = d.remindSmall and math.max(11, math.floor(S * 0.75 + 0.5)) or S
		local G = math.floor((d.gap or 4) * 0.55)
		-- 4 botões e o lembrete (5º) no lado escolhido
		local _, W0 = CD.BarGeometry(N - 1, 1, S, G, d.remindAt, R)
		local k = math.min(1, 176 / W0)
		S, R, G = math.max(14, math.floor(S * k)), math.max(11, math.floor(R * k)), math.floor(G * k)
		local pos, W, H = CD.BarGeometry(N - 1, 1, S, G, d.remindAt, R)
		local now = GetTime()
		for i, c in ipairs(cells) do
			local sz = pos[i][3] or S
			c:SetSize(sz, sz)
			c:ClearAllPoints()
			c:SetPoint("TOPLEFT", p, "TOP", -W / 2 + pos[i][1], -66 + H / 2 - pos[i][2])
			if c.g then
				CD.SizeGlow(c.g, sz)
				CD.PulseGlow(c.g, now)
			end
		end
		-- 2º botão contando a recarga (apagado ou sumido, se escolhido)
		local left = 6 - t
		local b2 = cells[2]
		b2.shade:SetHeight((S - 2) * left / 6)
		b2.num:SetText(D().numbers and tostring(math.ceil(left)) or "")
		b2:SetAlpha(d.cdLook == "hide" and 0 or d.cdLook == "dim" and 0.3 or 1)
		-- proc e DoT: só aparecem quando acendem (metade do tempo, no desenho)
		local lit = t % 3 < 1.6
		cells[3]:SetAlpha((d.procs == "lit" and not lit) and 0 or 1)
		cells[4]:SetAlpha((d.procs == "lit" and lit) and 0 or 1)
		-- buff para lembrar: só aparece (brilhando) quando você está sem
		cells[5]:SetAlpha(t % 6 < 3 and 1 or 0)
		cells[1].gl:SetShown(D().glow)
		-- 1º botão: o alvo "se afasta" em parte do tempo (longe do alcance)
		local far = t % 6 >= 3.6 and t % 6 < 5.4
		cells[1]:SetAlpha(far and (d.rangeLook == "hide" and 0 or d.rangeLook == "dim" and 0.3 or 1) or 1)
		-- a mãozinha clica no 1º botão (usa tudo) ou no buff (só os buffs)
		local target = d.click == "buffs" and cells[5] or cells[1]
		local show = d.click == true or (d.click == "buffs" and t % 6 < 3)
		hand:ClearAllPoints()
		hand:SetPoint("TOPLEFT", target, "CENTER", 2, -2)
		hand:SetShown(show and (t % 2 < 1.2))
		cells[1].icon:SetAlpha((d.click == true and t % 2 < 0.25) and 0.5 or 1)
		info:SetText(d.click == true and L.PV_HB_CLICK or (d.click == "buffs" and L.PV_HB_BUFFS) or L.PV_HB_VIEW)
	end)
	UI.PreviewButton(p, L.PV_HB_TEST, CD.TestBar)
end

------------------------------------------------------------------------
-- Aba Barra de destaque
------------------------------------------------------------------------
NS.AddPage({
	key = "hbar", order = 20.3, title = L.HB_TAB, sub = L.HB_SUB, group = "combat", short = L.HB_SHORT,
	icon = "Interface\\Icons\\INV_Misc_Spyglass_03", desc = L.HB_DESC,
	build = function(body, f)
		NS.HeaderSwitch(f, function() return B().enabled end, function(v)
			if Locked() then NS.Print(L.HB_NOCOMBAT) end
			B().enabled = v and true or false
			if not v then unlocked = false end
			CD.LayoutBar()
			NS.Refresh()
		end)

		local function Changed2()
			if Locked() then NS.Print(L.HB_NOCOMBAT) end
			CD.Refresh()
			NS.Refresh()
		end

		-- como funciona: escolhas com o rótulo à esquerda
		local how = NS.CardAt(body, L.SEC_HB, 0, 214)
		local function ChipRow(y, label, w, options, key)
			UI.Label(how, label, "GameFontHighlightSmall", C.muted):SetPoint("TOPLEFT", 14, y - 8)
			UI.Chips(how, 100, y, w, options,
				function() return B()[key] end,
				function(v)
					B()[key] = v
					Changed2()
				end)
		end
		ChipRow(-36, L.HB_CLICK, 108, { { false, L.HB_VISUAL }, { "buffs", L.HB_BUFFS }, { true, L.HB_USE } }, "click")
		ChipRow(-68, L.HB_WHEN, 108, { { "always", L.HB_ALWAYS }, { "combat", L.HB_COMBAT }, { "buffs", L.HB_COMBAT_BUFFS } }, "when")
		ChipRow(-100, L.HB_CD, 100, { { "normal", L.HB_CD_NORMAL }, { "dim", L.HB_CD_DIM }, { "hide", L.HB_CD_HIDE } }, "cdLook")
		ChipRow(-132, L.HB_PROCS, 150, { { "always", L.HB_PROCS_ALWAYS }, { "lit", L.HB_PROCS_LIT } }, "procs")
		ChipRow(-164, L.HB_RANGE, 100, { { "normal", L.HB_CD_NORMAL }, { "dim", L.HB_CD_DIM }, { "hide", L.HB_CD_HIDE } }, "rangeLook")
		BarPreview(how)

		-- tamanho, espaço e o que aparece
		local what = NS.CardAt(body, L.SEC_HB_WHAT, -224, 292)
		local size = UI.Slider(what, L.HB_SIZE, 24, 96, 2,
			function() return B().size end,
			function(v)
				B().size = v
				CD.LayoutBar()
				if NS.Movers and NS.Movers.Avoid then NS.Movers.Avoid("hbar") end
			end,
			function(v) return v .. " px" end)
		size:SetPoint("TOPLEFT", 14, -36)
		size:SetPoint("RIGHT", what, "CENTER", -12, 0)
		local gap = UI.Slider(what, L.HB_GAP, 0, 20, 1,
			function() return B().gap end,
			function(v)
				B().gap = v
				CD.LayoutBar()
				if NS.Movers and NS.Movers.Avoid then NS.Movers.Avoid("hbar") end
			end,
			function(v) return v .. " px" end)
		gap:SetPoint("TOPLEFT", what, "TOP", 12, -36)
		gap:SetPoint("RIGHT", what, "RIGHT", -14, 0)
		if NS.Movers and NS.Movers.PosSliders then NS.Movers.PosSliders(what, "hbar", -88, 0, -14) end
		local hint = UI.Label(what, L.HB_WHAT_HINT, "GameFontHighlightSmall", C.muted)
		hint:SetPoint("TOPLEFT", 14, -140)
		hint:SetPoint("RIGHT", what, "RIGHT", -110, 0)
		local resetOrd = CreateFrame("Button", nil, what)
		resetOrd:SetSize(96, 16)
		resetOrd:SetPoint("TOPRIGHT", what, "TOPRIGHT", -14, -140)
		resetOrd.t = UI.Label(resetOrd, L.HB_ORDER_RESET, "GameFontHighlightSmall", C.gold)
		resetOrd.t:SetPoint("RIGHT", 0, 0)
		resetOrd:SetScript("OnClick", function()
			wipe(BarOrder())
			if Locked() then NS.Print(L.HB_NOCOMBAT) end
			CD.LayoutBar()
			NS.Refresh()
		end)
		resetOrd:Hide()
		local previewBox = CreateFrame("Frame", nil, what)
		previewBox:SetPoint("TOPLEFT", 14, -170)
		previewBox:SetPoint("RIGHT", what, "RIGHT", -14, 0)
		previewBox:SetHeight(56)
		UI.Box(previewBox, C.line, { 0.04, 0.038, 0.035, 0.9 })
		local empty = UI.Label(previewBox, L.HB_EMPTY, "GameFontHighlightSmall", C.muted)
		empty:SetPoint("CENTER", 0, 0)
		-- bloco dos controles e candidatos de "Lembrar buffs" (ancorado dinamicamente abaixo da prévia)
		local remWrap = CreateFrame("Frame", nil, what)
		remWrap:SetPoint("TOPLEFT", previewBox, "BOTTOMLEFT", -14, -12)
		remWrap:SetPoint("RIGHT", what, "RIGHT", 0, 0)
		remWrap:SetHeight(160)
		-- lembrar buffs: clique no buff para ele entrar na barra
		local remLabel = UI.Label(remWrap, L.HB_REMIND, "GameFontHighlightSmall", C.text)
		remLabel:SetPoint("TOPLEFT", 14, -6)
		-- de que lado da barra ficam (x=330..636)
		UI.Chips(remWrap, 330, 0, 72, {
			{ "right", L.HB_AT_RIGHT }, { "left", L.HB_AT_LEFT }, { "below", L.HB_AT_BELOW }, { "above", L.HB_AT_ABOVE },
		}, function() return B().remindAt end, function(v)
			B().remindAt = v
			if Locked() then NS.Print(L.HB_NOCOMBAT) end
			CD.LayoutBar()
			NS.Refresh()
		end)
		-- organização (Juntos / Por grupo) à esquerda e tamanho (Mesmo tamanho / Menores) alinhado à direita (x=330..636)
		UI.Chips(remWrap, 14, -32, 96, {
			{ false, L.HB_REM_TOGETHER }, { true, L.HB_REM_BYGROUP },
		}, function() return B().remindSplit == true end, function(v)
			B().remindSplit = v and true or false
			if Locked() then NS.Print(L.HB_NOCOMBAT) end
			CD.LayoutBar()
			NS.Refresh()
		end)
		UI.Chips(remWrap, 330, -32, 150, {
			{ false, L.HB_REM_SZ_SAME }, { true, L.HB_REM_SZ_SMALL },
		}, function() return B().remindSmall == true end, function(v)
			B().remindSmall = v and true or false
			if Locked() then NS.Print(L.HB_NOCOMBAT) end
			CD.LayoutBar()
			NS.Refresh()
		end)
		local remEmpty = UI.Label(remWrap, L.HB_REMIND_EMPTY, "GameFontHighlightSmall", C.muted)
		remEmpty:SetPoint("TOPLEFT", 14, -68)
		remEmpty:SetPoint("RIGHT", remWrap, "RIGHT", -14, 0)
		local remCells = {}
		local function RemCell(i)
			local c = remCells[i]
			if c then return c end
			c = SmallIcon(remWrap, 28)
			c.check = UI.Tex(c, "OVERLAY", ORANGE)
			c.check:SetSize(8, 8)
			c.check:SetPoint("BOTTOMRIGHT", -2, 2)
			c:SetScript("OnClick", function(self)
				local rem = Reminders()
				if rem[self.id] then rem[self.id] = nil else rem[self.id] = self.aura or true end
				if Locked() then NS.Print(L.HB_NOCOMBAT) end
				CD.LayoutBar()
				NS.Refresh()
			end)
			c:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.id) then
					GameTooltip:AddLine(SpellName(self.id) or "?")
				end
				GameTooltip:AddLine(L.HB_REMIND_TIP, 1, 0.6, 0.2, true)
				GameTooltip:AddLine(L.HB_REMIND_COMBAT, 0.7, 0.7, 0.7, true)
				GameTooltip:Show()
			end)
			c:SetScript("OnLeave", function() GameTooltip:Hide() end)
			remCells[i] = c
			return c
		end
		local remHeads = {}
		local REM_GROUPS = {
			{ key = "buff", label = L.HB_REM_BUFFS },
			{ key = "combat", label = L.HB_REM_COMBAT },
			{ key = "totem", label = L.HB_REM_TOTEMS },
			{ key = "racial", label = L.HB_REM_RACIAL },
		}
		local note = UI.Label(what, L.HB_COMBAT_NOTE, "GameFontHighlightSmall", C.muted)
		note:SetPoint("BOTTOMLEFT", 14, 12)
		note:SetPoint("RIGHT", what, "RIGHT", -14, 0)
		local cells = {}
		local dragIdx, suppressClickUntil = nil, 0
		-- ícone flutuante que acompanha o mouse durante o arraste (no WoW, OnDragStop
		-- só dispara com StartMoving; acompanhando IsMouseButtonDown funciona sempre)
		local dragGhost = CreateFrame("Frame", nil, UIParent)
		dragGhost:SetSize(36, 36)
		dragGhost:SetFrameStrata("TOOLTIP")
		dragGhost:EnableMouse(false)
		UI.Box(dragGhost, C.gold, { 0, 0, 0, 0.85 })
		dragGhost.icon = dragGhost:CreateTexture(nil, "ARTWORK")
		dragGhost.icon:SetPoint("TOPLEFT", 2, -2)
		dragGhost.icon:SetPoint("BOTTOMRIGHT", -2, 2)
		dragGhost.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
		dragGhost:SetAlpha(0.9)
		dragGhost:Hide()
		local function FinishDrag()
			dragGhost:SetScript("OnUpdate", nil)
			dragGhost:Hide()
			local from = dragIdx
			dragIdx = nil
			for _, other in ipairs(cells) do
				if other:IsShown() then other:SetAlpha(1) end
			end
			if not from then return end
			suppressClickUntil = GetTime() + 0.15
			-- primeiro: solto exatamente em cima de outro ícone
			for _, other in ipairs(cells) do
				if other:IsShown() and other:IsMouseOver() and other.idx ~= from then
					CD.MoveBarItem(from, other.idx)
					return
				end
			end
			-- fallback: solto perto (no vão entre dois ícones da mesma fileira)
			local cx, cy = GetCursorPosition()
			local sc = previewBox:GetEffectiveScale() or 1
			cx, cy = cx / sc, cy / sc
			local best, bestD = nil, 60
			for _, other in ipairs(cells) do
				if other:IsShown() then
					local ox, oy = other:GetCenter()
					if ox and oy and math.abs(cy - oy) <= 28 then
						local d = math.abs(cx - ox)
						if d < bestD then best, bestD = other.idx, d end
					end
				end
			end
			if best and best ~= from then CD.MoveBarItem(from, best) end
		end
		local function StartDrag(self)
			if not self.idx then return end
			dragIdx = self.idx
			self:SetAlpha(0.35)
			dragGhost:SetSize(self:GetWidth() or 36, self:GetHeight() or 36)
			dragGhost.icon:SetTexture(SpellIcon(self.id) or EX_SKILL)
			dragGhost:Show()
			dragGhost:SetScript("OnUpdate", function(g)
				if not (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) or not previewBox:IsVisible() then
					FinishDrag()
					return
				end
				local cx, cy = GetCursorPosition()
				local sc = UIParent:GetEffectiveScale() or 1
				g:ClearAllPoints()
				g:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx / sc, cy / sc)
			end)
		end
		UI.track[#UI.track + 1] = {
			Update = function()
				-- 1) prévia ao vivo da barra (reflete Embaixo/Em cima/Direita/Esquerda, Por grupo, Menores e ordem!)
				local d = B()
				local list, nMain, remRows = CD.BarList()
				local chosen = Chosen()
				resetOrd:SetShown(next(BarOrder()) ~= nil)
				local S0, G0 = 36, 4
				local R0 = d.remindSmall and 26 or 36
				local trayW = math.max(480, (previewBox:GetWidth() or 600) - 20)
				local pos, W, H = CD.BarGeometry(nMain, remRows, S0, G0, d.remindAt, R0)
				if #list > 0 and W > trayW then
					local k = trayW / W
					S0, R0, G0 = math.max(18, math.floor(S0 * k)), math.max(14, math.floor(R0 * k)), math.max(2, math.floor(G0 * k))
					pos, W, H = CD.BarGeometry(nMain, remRows, S0, G0, d.remindAt, R0)
				end
				local trayH = #list > 0 and math.max(56, H + 20) or 46
				previewBox:SetHeight(trayH)
				-- os de "Tirar debuffs" ficam à direita da barra (onde aparecem no jogo)
				local clOn = {}
				if #list > 0 then
					local cset = CD.CleanseSet()
					for _, e in ipairs(CD.CleanseCandidates()) do
						if cset[e.base] then clOn[#clOn + 1] = e end
					end
				end
				local extra = #clOn > 0 and (G0 + 6 + #clOn * S0 + (#clOn - 1) * G0) or 0
				local x0 = ((previewBox:GetWidth() or 600) - W - extra) / 2
				local y0 = (trayH - H) / 2
				for i, id in ipairs(list) do
					local c = cells[i]
					if not c then
						c = SmallIcon(previewBox, 36)
						c:RegisterForClicks("LeftButtonUp", "RightButtonUp")
						c:RegisterForDrag("LeftButton")
						c:SetScript("OnClick", function(self, btn)
							if GetTime() < suppressClickUntil then return end
							local delta = btn == "RightButton" and 1 or -1
							CD.MoveBarItem(self.idx, self.idx + delta)
						end)
						c:SetScript("OnDragStart", StartDrag)
						c:SetScript("OnDragStop", FinishDrag)
						c:SetScript("OnEnter", function(self)
							GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
							if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.id) then
								GameTooltip:AddLine(SpellName(self.id) or "?")
							end
							GameTooltip:AddLine(L.HB_ORDER_TIP, 0.75, 0.85, 1, true)
							GameTooltip:Show()
						end)
						c:SetScript("OnLeave", function() GameTooltip:Hide() end)
						cells[i] = c
					end
					local sz = pos[i][3] or S0
					c:SetSize(sz, sz)
					c.id, c.idx = id, i
					c:SetAlpha(1)
					c.icon:SetTexture(SpellIcon(id) or EX_SKILL)
					local r = RuleFor(id)
					UI.Paint(c.edge, (D().enabled and IsChosen(chosen, id)) and C.gold
						or ((r and r.kind == "missing") or (not r and Reminders()[id])) and ORANGE or BLUE)
					c:ClearAllPoints()
					c:SetPoint("TOPLEFT", previewBox, "TOPLEFT", x0 + pos[i][1], -y0 - pos[i][2])
					c:Show()
				end
				for i = #list + 1, #cells do cells[i]:Hide() end
				previewBox.cleCells = previewBox.cleCells or {}
				for j, e in ipairs(clOn) do
					local c = previewBox.cleCells[j]
					if not c then
						c = SmallIcon(previewBox, 36)
						c:SetScript("OnEnter", function(self)
							GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
							if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.id) then
								GameTooltip:AddLine(SpellName(self.id) or "?")
							end
							GameTooltip:AddLine(L.HB_CLEANSE_PV, 0.75, 0.85, 1, true)
							GameTooltip:Show()
						end)
						c:SetScript("OnLeave", function() GameTooltip:Hide() end)
						previewBox.cleCells[j] = c
					end
					c.id = e.id
					c:SetSize(S0, S0)
					c.icon:SetTexture(SpellIcon(e.id) or EX_SKILL)
					UI.Paint(c.edge, CD.DISPEL_COLOR[e.types[1]] or ORANGE)
					c:ClearAllPoints()
					c:SetPoint("TOPLEFT", previewBox, "TOPLEFT", x0 + W + G0 + 6 + (j - 1) * (S0 + G0), -y0)
					c:Show()
				end
				for j = #clOn + 1, #previewBox.cleCells do previewBox.cleCells[j]:Hide() end
				empty:SetShown(#list == 0)

				-- 2) seletores de "Lembrar buffs" agrupados abaixo da prévia
				local cands = CD.RemindCandidates()
				local rem = Reminders()
				local cols = 16
				local buckets = { buff = {}, combat = {}, totem = {}, racial = {} }
				for _, e in ipairs(cands) do
					local b = buckets[e.group or "buff"] or buckets.buff
					b[#b + 1] = e
				end
				local active = {}
				for _, g in ipairs(REM_GROUPS) do
					if #buckets[g.key] > 0 then active[#active + 1] = g end
				end
				local multi = #active > 1
				local idx, y = 0, -68
				for h = 1, #remHeads do remHeads[h]:Hide() end
				for gi, g in ipairs(active) do
					if multi then
						local hd = remHeads[gi]
						if not hd then
							hd = UI.Label(remWrap, "", "GameFontHighlightSmall", C.muted)
							remHeads[gi] = hd
						end
						hd:SetText(g.label)
						hd:ClearAllPoints()
						hd:SetPoint("TOPLEFT", 14, y)
						hd:Show()
						y = y - 16
					end
					local items = buckets[g.key]
					for i, e in ipairs(items) do
						idx = idx + 1
						local c = RemCell(idx)
						c.id, c.aura = e.id, e.aura
						c.icon:SetTexture(SpellIcon(e.id) or EX_SKILL)
						local on = rem[e.id] and true or false
						c.icon:SetDesaturated(not on)
						c.icon:SetAlpha(on and 1 or 0.55)
						UI.Paint(c.edge, on and ORANGE or C.line)
						c.check:SetShown(on)
						local row = math.floor((i - 1) / cols)
						local col = (i - 1) % cols
						c:ClearAllPoints()
						c:SetPoint("TOPLEFT", 14 + col * 34, y - row * 34)
						c:Show()
					end
					local rows = math.ceil(#items / cols)
					y = y - rows * 34 - 4
				end
				for i = idx + 1, #remCells do remCells[i]:Hide() end
				-- tirar debuffs: as habilidades que você conhece (clique para ligar)
				local clist = CD.CleanseCandidates()
				local con = CD.CleanseSet()
				if not remWrap.cleHead then
					remWrap.cleHead = UI.Label(remWrap, L.HB_CLEANSE, "GameFontHighlightSmall", C.muted)
					remWrap.cleCells = {}
				end
				remWrap.cleHead:SetShown(#clist > 0)
				if #clist > 0 then
					y = y - 4
					remWrap.cleHead:ClearAllPoints()
					remWrap.cleHead:SetPoint("TOPLEFT", 14, y)
					y = y - 16
				end
				for i, e in ipairs(clist) do
					local c = remWrap.cleCells[i]
					if not c then
						c = SmallIcon(remWrap, 28)
						c.check = UI.Tex(c, "OVERLAY", ORANGE)
						c.check:SetSize(8, 8)
						c.check:SetPoint("BOTTOMRIGHT", -2, 2)
						c:SetScript("OnClick", function(self)
							local set = CD.CleanseSet()
							set[self.base] = (not set[self.base]) and true or nil
							if Locked() then NS.Print(L.HB_NOCOMBAT) end
							CD.LayoutBar()
							NS.Refresh()
						end)
						c:SetScript("OnEnter", function(self)
							GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
							if not pcall(GameTooltip.SetSpellByID, GameTooltip, self.id) then
								GameTooltip:AddLine(SpellName(self.id) or "?")
							end
							local names = {}
							for _, t in ipairs(self.types or {}) do names[#names + 1] = L["HB_DISPEL_" .. t] or t end
							GameTooltip:AddLine(L.HB_CLEANSE_OPT:format(table.concat(names, ", ")), 1, 0.6, 0.2, true)
							GameTooltip:Show()
						end)
						c:SetScript("OnLeave", function() GameTooltip:Hide() end)
						remWrap.cleCells[i] = c
					end
					c.id, c.base, c.types = e.id, e.base, e.types
					c.icon:SetTexture(SpellIcon(e.id) or EX_SKILL)
					local on = con[e.base] and true or false
					c.icon:SetDesaturated(not on)
					c.icon:SetAlpha(on and 1 or 0.55)
					UI.Paint(c.edge, on and ORANGE or C.line)
					c.check:SetShown(on)
					c:ClearAllPoints()
					c:SetPoint("TOPLEFT", 14 + (i - 1) * 34, y)
					c:Show()
				end
				for i = #clist + 1, #remWrap.cleCells do remWrap.cleCells[i]:Hide() end
				if #clist > 0 then y = y - 34 - 4 end
				remEmpty:SetShown(#cands == 0)
				local remH = math.max(96, -y + 6)
				remWrap:SetHeight(remH)
				what:SetHeight(170 + trayH + 12 + remH + 26)
			end,
		}
	end,
})

local prevLogin = NS.OnLogin
NS.OnLogin = function()
	if prevLogin then prevLogin() end
	CountFont()
	inCombat = InCombatLockdown and InCombatLockdown() or false
	CD.RecordSeen()
	CD.Refresh()
end

-- /engenhoca recargas: o que a Engenhoca vê nas barras
local function Report()
	NS.Print(L.DIAG_CD)
	local ch = Chosen()
	local shown = 0
	for _, o in pairs(overlays) do if o:IsShown() then shown = shown + 1 end end
	print(("   botões das barras: %d   |   habilidades nas barras: %d   |   escolhidas: %d   |   com número/brilho agora: %d"):format(
		#Buttons(), #CD.BarSpells(), (function() local n = 0 for _ in pairs(ch) do n = n + 1 end return n end)(), shown))
	print("   C_Spell.GetSpellCooldownDuration: " .. tostring(C_Spell and C_Spell.GetSpellCooldownDuration ~= nil))
end

-- /engenhoca buffs: como a Engenhoca está lendo cada regra agora
-- /engenhoca lembretes: o que a Engenhoca e o jogo dizem de cada lembrete de buff
function CD.ReminderReport()
	for id in pairs(Reminders()) do
		local has = CD.HasBuff(id)
		local n = SpellName(id)
		local exp = n and CD._remExp and CD._remExp[n]
		print(("   lembrete %s: %s | estimativa: %s"):format(tostring(n or id),
			has == nil and "o jogo escondeu" or (has and "você tem" or "FALTA"),
			exp and (exp == math.huge and "sem fim" or string.format("acaba em %ds", math.floor(exp - GetTime()))) or "não sei"))
		-- como o lembrete está sendo mostrado agora
		for _, o in pairs(overlays) do
			if o.spell == id and o.btn and o.btn.tioRemind then
				local how = o.remMode == "game" and "pelo jogo (apagado = você tem, aceso com o brilho laranja = falta)"
					or o.remMode == "unknown" and "sem o quadro do jogo (aparece sem brilho; dê /reload fora de combate)"
					or "pela Engenhoca"
				print(("      mostrado: %s | quadro do jogo: %s (buff %s)"):format(how,
					o.remNat and "montado" or "não montado", tostring(o.remNat and o.remNat.aura or RemindInfo(id) or "nenhum")))
				break
			end
		end
	end
end

local function BuffReport()
	NS.Print(L.DIAG_BG)
	local rules = Rules()
	if #rules == 0 then print("   " .. L.BG_EMPTY) end
	for i, r in ipairs(rules) do
		local a = CD.AuraAlpha(r)
		local secret = "?"
		if C_Secrets and C_Secrets.ShouldSpellAuraBeSecret then
			local ok, v = pcall(C_Secrets.ShouldSpellAuraBeSecret, r.aura)
			secret = ok and tostring(v) or "erro"
		end
		print(("   %d. %s (%s, %d) -> %s: %s, brilho=%s, buff secreto em combate=%s"):format(i,
			tostring(r.auraName), tostring(r.aura), r.stacks or 1, CD.SpellNames(r.spells),
			tostring(lastRead[r]), IsSecret(a) and "secreto" or tostring(a), secret))
	end
	for i, r in ipairs(rules) do
		if not r.kind or r.kind == "present" then
			local o = {}
			for _, sid in ipairs(r.spells) do o[#o + 1] = tostring(SpellName(sid)) .. "=" .. (NativeProc(sid) and "SIM" or "não") end
			print(("   %d. proc avisado pelo jogo agora: %s"):format(i, table.concat(o, ", ")))
		end
	end
	for i, r in ipairs(rules) do
		if not r.kind or r.kind == "present" then
			local lv = "?"
			if C_Secrets and C_Secrets.GetSpellAuraSecrecy then
				local ok, v = pcall(C_Secrets.GetSpellAuraSecrecy, r.aura)
				local names = {}
				if Enum and Enum.SecrecyLevel then
					for k, n in pairs(Enum.SecrecyLevel) do names[n] = k end
				end
				lv = ok and tostring(names[v] or v) or "erro"
			end
			local using, on = 0, 0
			for _, o in pairs(overlays) do
				if o.rule == r and o:IsShown() then
					on = on + 1
					if o.native then using = using + 1 end
				end
			end
			print(("   %d. segredo do buff: %s | botões com leitura do jogo: %d de %d"):format(i, lv, using, on))
		end
	end
	local st, why = Native.State()
	print(("   quadro do jogo (AuraContainer): %s (%s)%s"):format(st == nil and "ainda não usado" or (st and "SIM" or "NÃO"),
		tostring(why), nativePending and " | mudança esperando o combate acabar" or ""))
	CD.ReminderReport()
	if CD.ArtCount then
		local art = CD.ArtCfg and CD.ArtCfg() or NS.db.cooldowns.art
		print(("   desenhos na tela: %s | pedaços ligados ao jogo: %d"):format(art and art.enabled and "ligado" or "desligado",
			CD.ArtCount()))
	end
	if C_Secrets and C_Secrets.ShouldAurasBeSecret then
		local ok, v = pcall(C_Secrets.ShouldAurasBeSecret)
		print("   buffs escondidos agora: " .. (ok and (IsSecret(v) and "(secreto)" or tostring(v)) or "erro"))
	end
	print("   avisos de proc do jogo (últimos): " .. (#procLog > 0 and table.concat(procLog, " | ") or "nenhum ainda"))
	print("   em combate: " .. tostring(InCombatLockdown and InCombatLockdown() or false))
	print("   C_CurveUtil.CreateCurve: " .. tostring(C_CurveUtil and C_CurveUtil.CreateCurve ~= nil))
	local spec, sname = CD.CurrentSpec()
	print(("   especialização: %s (%s)   |   sugestões agora: %d"):format(tostring(sname), tostring(spec), #CD.Suggestions()))
end
NS.Slash = NS.Slash or {}
NS.Slash.recargas = Report
NS.Slash.cooldowns = Report
NS.Slash.buffs = BuffReport
NS.Slash.lembretes = function()
	NS.Print("lembretes de buff (em combate: " .. tostring(InCombatLockdown and InCombatLockdown() or false)
		.. ", buffs escondidos: " .. tostring(Native.Locked()) .. "):")
	CD.ReminderReport()
end

-- /engenhoca alvo: os efeitos que a Engenhoca enxerga no seu alvo
local function TargetReport()
	NS.Print(L.DIAG_TARGET)
	if not (UnitExists and UnitExists("target")) then
		print("   (sem alvo)")
		return
	end
	local U = C_UnitAuras
	if not (U and U.GetAuraDataByIndex) then
		print("   C_UnitAuras.GetAuraDataByIndex não existe")
		return
	end
	local n = 0
	for i = 1, 40 do
		local ok, a = pcall(U.GetAuraDataByIndex, "target", i, "HARMFUL")
		if not ok then
			print("   erro ao ler: " .. tostring(a))
			break
		end
		if a == nil then break end
		n = n + 1
		local okF, line = pcall(function()
			local function V(v) return IsSecret(v) and "(secreto)" or tostring(v) end
			return ("   %d. %s  #%s  de: %s  meu: %s"):format(i, V(a.name), V(a.spellId), V(a.sourceUnit),
				V(a.isFromPlayerOrPlayerPet))
		end)
		print(okF and line or ("   %d. (não deu para ler)"):format(i))
	end
	if n == 0 then print("   (nenhum efeito negativo no alvo)") end
	for _, r in ipairs(Rules()) do
		if r.kind then
			local name = r.auraName or SpellName(r.aura)
			local has, how = TargetHasMine(name or "?", r.aura)
			local okP, direct = pcall(U.GetAuraDataBySpellName or function() end, "target", name, "HARMFUL|PLAYER")
			print(("   regra %s: %s (%s) | busca direta 'só os meus': %s"):format(tostring(name), tostring(has), how,
				okP and (direct ~= nil and "achou" or "vazio") or "erro"))
		end
	end
	print("   em combate: " .. tostring(InCombatLockdown and InCombatLockdown() or false))
end
NS.Slash.alvo = TargetReport
NS.Slash.target = TargetReport
