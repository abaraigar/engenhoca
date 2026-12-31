-- Engenhoca - outras línguas no chat (sem internet: tudo com os dados do
-- IdiomasDados.lua)
--   Adivinhar a língua de uma mensagem (inglês / espanhol / português)
--   Sentido palavra por palavra (passar o mouse na etiqueta [EN] / [ES])
--   Palavras que o dicionário ainda não tem: anota só a palavra e quantas
--   vezes apareceu (sem a conversa, sem quem disse) para o dicionário crescer
--   Frases prontas: escolhe uma e ela entra escrita na caixa do chat
local _, NS = ...
local L = NS.L
local C = NS.C
local UI = NS.UI

local LG = {}
NS.Lang = LG
local previews = {} -- caixa de digitar -> faixa da prévia (montada mais abaixo)
local LD = NS.LangData or {}

local function Plain(v) return v ~= nil and not (issecretvalue and issecretvalue(v)) end

------------------------------------------------------------------------
-- Dados: texto "palavra=sentido;..." vira tabela
------------------------------------------------------------------------
local function Parse(s)
	local t = {}
	for pair in (s or ""):gmatch("[^;\n]+") do
		local k, v = pair:match("^[ \t\r\n]*(.-)[ \t\r\n]*=[ \t\r\n]*(.-)[ \t\r\n]*$")
		if k and k ~= "" and v and v ~= "" then t[k] = v end
	end
	return t
end
local function Set(s)
	local t = {}
	for w in (s or ""):gmatch("[^ \t\r\n]+") do t[w] = true end
	return t
end
local DICT = { en = Parse(LD.EN), es = Parse(LD.ES) }
local MULTI = { en = Parse(LD.EN2), es = Parse(LD.ES2) }
local CONTRACT = Parse(LD.EN_CONTRACT)
for k, v in pairs(CONTRACT) do DICT.en[k] = DICT.en[k] or v end
for k, v in pairs(Parse(LD.EN_FIX)) do DICT.en[k] = v end
for k, v in pairs(Parse(LD.EN2_FIX)) do MULTI.en[k] = v end
-- ajustes do caderno do chat
for k, v in pairs(Parse(LD.EN_FIX2)) do DICT.en[k] = v end
for k, v in pairs(Parse(LD.EN2_FIX2)) do MULTI.en[k] = v end
for k, v in pairs(Parse(LD.ES_FIX)) do DICT.es[k] = v end
for k, v in pairs(Parse(LD.ES2_FIX)) do MULTI.es[k] = v end
-- (segunda revisão do caderno, 23/12/2026)
for k, v in pairs(Parse(LD.EN_FIX3)) do DICT.en[k] = v end
for k, v in pairs(Parse(LD.EN2_FIX3)) do MULTI.en[k] = v end
for k, v in pairs(Parse(LD.ES_FIX3)) do DICT.es[k] = v end
for k, v in pairs(Parse(LD.ES2_FIX3)) do MULTI.es[k] = v end
-- (terceira revisão do caderno, 26/12/2026)
for k, v in pairs(Parse(LD.EN_FIX4)) do DICT.en[k] = v end
for k, v in pairs(Parse(LD.EN2_FIX4)) do MULTI.en[k] = v end
for k, v in pairs(Parse(LD.ES_FIX4)) do DICT.es[k] = v end
for k, v in pairs(Parse(LD.ES2_FIX4)) do MULTI.es[k] = v end
local GLOSS_ES = Parse(LD.GLOSS_ES)
local GLOSS_EN = Parse(LD.EN_GLOSS)
for k, v in pairs(Parse(LD.EN_GLOSS2)) do GLOSS_EN[k] = v end
for k, v in pairs(Parse(LD.EN_GLOSS3)) do GLOSS_EN[k] = v end
local MARK = { en = Set(LD.MARK_EN), es = Set(LD.MARK_ES), pt = Set(LD.MARK_PT) }
LG.DICT, LG.MARK = DICT, MARK

-- minúsculas (inclusive as letras com acento mais comuns)
local UPPER = { ["Á"] = "á", ["É"] = "é", ["Í"] = "í", ["Ó"] = "ó", ["Ú"] = "ú", ["Ñ"] = "ñ", ["Ã"] = "ã", ["Õ"] = "õ",
	["Â"] = "â", ["Ê"] = "ê", ["Ô"] = "ô", ["Ç"] = "ç", ["À"] = "à", ["Ü"] = "ü" }
local function Lower(s)
	-- só A-Z quando não há acentos (caminho rápido em C)
	if not s:find("[\128-\255]") then return s:lower() end
	s = s:gsub("[A-Z]", string.lower)
	return (s:gsub("\195[\128-\191]", UPPER))
end

-- texto limpo: sem cores, links (fica o nome do item), ícones
local function Clean(msg)
	-- (o WoW Forever também colore por qualidade: "|cnIQ3:")
	return (msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", ""):gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", ""))
end

-- palavras (letras, acentos e apóstrofo), na ordem
local function Words(msg)
	local out = {}
	local text = Clean(msg):gsub("%[.-%]", " ") -- (nome de item entre colchetes não conta)
	-- ¡ ¿ « » do espanhol não são letras (senão "¡tengo" vira palavra desconhecida)
	text = text:gsub("\194[\161\191\171\187]", " ")
	-- emoticons (:D, :P, ;D, :O, :), :() não viram palavra de 1 letra
	text = text:gsub("[:;][DPpOo%(%)/\\]", " ")
	for raw in text:gmatch("[%w\128-\255'%%]+") do
		local w = Lower(raw):gsub("^'+", ""):gsub("'+$", "")
		if w ~= "" then out[#out + 1] = w end
	end
	return out
end
LG.Words = Words

------------------------------------------------------------------------
-- Qual língua? (nil = português, ou sem certeza)
------------------------------------------------------------------------
-- palavras que não dizem a língua (servem em todas)
local NEUTRAL = { ok = 1, okay = 1, gg = 1, lol = 1, xd = 1, k = 1, kk = 1, no = 1, a = 1, o = 1, e = 1, y = 1, de = 1,
	la = 1, si = 1, sim = 1 }
-- sozinhas (uma palavra só) também não: as siglas já têm a explicação de termo
local NEUTRAL1 = { np = 1, ty = 1, thx = 1, brb = 1, afk = 1, omw = 1, idk = 1, gtg = 1 }
function LG.Detect(msg)
	if type(msg) ~= "string" or not Plain(msg) then return nil end
	local words = Words(msg)
	if #words == 0 then return nil end
	-- uma palavra só: só se for claramente de outra língua ("gracias", "hola",
	-- "thanks") e não existir em português; siglas ("ty", "lol") ficam com a explicação de termo
	if #words == 1 then
		local w = words[1]
		if #w < 2 or NEUTRAL[w] or NEUTRAL1[w] or MARK.pt[w] or (LG.IsPTWord and LG.IsPTWord(w)) then return nil end
		local terms = NS.Chat and NS.Chat.TERMS
		if terms and terms[w:upper()] then return nil end
		local es = MARK.es[w] or (DICT.es[w] and not DICT.en[w])
		local en = MARK.en[w] or (DICT.en[w] and not DICT.es[w])
		if es and not en then return "es" end
		if en and not es then return "en" end
		-- dicionário grande (palavra comprida: as curtas se confundem)
		if #w >= 4 and LG.Big then
			local bes, ben = LG.Big("es_pt", w), LG.Big("en_pt", w)
			if bes and not ben then return "es" end
			if ben and not bes then return "en" end
		end
		return nil
	end
	local sc = { en = 0, es = 0, pt = 0 }
	for wi, w in ipairs(words) do
		-- "e" (o espanhol usa "y"; "e" só antes de i/hi) e letras que o espanhol não tem
		if w == "e" and not (words[wi + 1] or ""):find("^h?i") then sc.pt = sc.pt + 1 end
		if not MARK.pt[w] and (w:find("ã", 1, true) or w:find("õ", 1, true) or w:find("ç", 1, true) or w:find("ê", 1, true)
			or w:find("ô", 1, true) or w:find("â", 1, true) or w:find("à", 1, true)) then
			sc.pt = sc.pt + 1
		end
		-- palavra de mais de uma língua ("no", "a"): não conta para nenhuma
		local me, ms, mp = MARK.en[w], MARK.es[w], MARK.pt[w]
		local n = (me and 1 or 0) + (ms and 1 or 0) + (mp and 1 or 0)
		if n == 1 and not NEUTRAL[w] then
			if me then sc.en = sc.en + 1
			elseif ms then sc.es = sc.es + 1
			elseif mp then sc.pt = sc.pt + 1 end
		end
		if not MARK.pt[w] and LG.IsLaugh and LG.IsLaugh(w) then sc.pt = sc.pt + 1 end
		-- palavra comprida que só existe em português ("conversando", "colocou", "entregando")
		if not MARK.pt[w] and #w >= 5 and not DICT.en[w] and not DICT.es[w] and LG.IsPTWord and LG.IsPTWord(w)
			and not (LG.Big and (LG.Big("en_pt", w) or LG.Big("es_pt", w))) then
			sc.pt = sc.pt + 1
		end
		-- palavra do dicionário que NÃO é também português conta meio ponto
		if not MARK.pt[w] then
			if DICT.en[w] and not DICT.es[w] then sc.en = sc.en + 0.5 end
			if DICT.es[w] and not DICT.en[w] then sc.es = sc.es + 0.5 end
			-- dicionário grande: palavra que não é do português ("nueva", "puedes")
			if not DICT.en[w] and not DICT.es[w] and #w >= 4 and LG.Big and not (LG.IsPTWord and LG.IsPTWord(w)) then
				local bes, ben = LG.Big("es_pt", w), LG.Big("en_pt", w)
				if bes and not ben then sc.es = sc.es + 0.5 end
				if ben and not bes then sc.en = sc.en + 0.5 end
			end
		end
	end
	for n = 2, 4 do
		for i = 1, #words - n + 1 do
			local key = table.concat(words, " ", i, i + n - 1)
			if MULTI.en[key] then sc.en = sc.en + 2 end
			if MULTI.es[key] then sc.es = sc.es + 2 end
		end
	end
	local best, second = "en", "es"
	if sc.es > sc.en then best, second = "es", "en" end
	if sc.pt >= sc[best] then return nil end
	if sc[best] < 1.5 or sc[best] < sc[second] + 0.5 or sc[best] < sc.pt + 1 then return nil end
	return best
end

------------------------------------------------------------------------
-- Sentido palavra por palavra
------------------------------------------------------------------------
local function First(g) return (g:match("^([^/]+)") or g) end

-- Dicionário grande (IdiomasGrande.lua, gerado do Wiktionary): só é lido na
-- primeira vez que a tradução precisa dele; o feito à mão vem sempre antes.
-- Direções: pt_en, pt_es (o que você escreve), en_pt, es_pt (o que chega).
local BIG = {}
-- Montado aos pedaços (2.000 palavras por quadro, alguns segundos ao todo): antes eram
-- 77 mil de uma vez, na primeira mensagem do chat, e o jogo travava um instante.
-- Enquanto não fica pronto, vale só o dicionário feito à mão.
local bigJob = {}
local bigDriver = CreateFrame("Frame")
bigDriver:Hide()
bigDriver:SetScript("OnUpdate", function(self)
	local dir, job = next(bigJob)
	if not dir then self:Hide() return end
	local s, pos, t = job.s, job.pos, job.t
	for _ = 1, 2000 do
		local a, b, k, v = s:find("([^;=\n]+)=([^;\n]+)", pos)
		if not a then
			BIG[dir] = t
			bigJob[dir] = nil
			return
		end
		t[k] = v
		pos = b + 1
	end
	job.pos = pos
end)
function LG.PrepBig(dir)
	if BIG[dir] or bigJob[dir] then return end
	local src = NS.LangBig and NS.LangBig[dir]
	if NS.LangBig then NS.LangBig[dir] = nil end -- (o texto vira tabela)
	if type(src) ~= "string" then BIG[dir] = {} return end
	bigJob[dir] = { s = src, pos = 1, t = {} }
	bigDriver:Show()
end
local function Big(dir, key)
	if not key or key == "" then return nil end
	local t = BIG[dir]
	if not t then
		LG.PrepBig(dir)
		return nil
	end
	return t[key]
end
LG.Big = Big

-- a palavra no dicionário (com plural, -ing, -ed... do inglês)
-- plural em português ("ano" -> "anos", "jogador" -> "jogadores"); só a 1ª palavra de "grupo de monstros"
local PLURAL_IRREG = {
	["mão"] = "mãos", ["irmão"] = "irmãos", ["chão"] = "chãos", ["grão"] = "grãos",
	["cristão"] = "cristãos", ["órfão"] = "órfãos", ["cidadão"] = "cidadãos",
	["bênção"] = "bênçãos", ["órgão"] = "órgãos", ["sótão"] = "sótãos",
	["pão"] = "pães", ["cão"] = "cães", ["alemão"] = "alemães", ["capitão"] = "capitães",
	["capelão"] = "capelães", ["mal"] = "males",
}
local function PluralPT(g)
	local f = g:match("^([^/]+)") or g
	local head, tail = f:match("^([^ \t\r\n]+)(.*)$")
	if not head or (tail ~= "" and not tail:find("^ d[aoe]s? ")) then return g end
	local p = PLURAL_IRREG[head]
	if p then return p .. tail end
	if head:find("ão$") then p = head:sub(1, -4) .. "ões"
	elseif head:find("al$") then p = head:sub(1, -3) .. "ais"
	elseif head:find("el$") then p = head:sub(1, -3) .. "éis"
	elseif head:find("ol$") then p = head:sub(1, -3) .. "óis"
	elseif head:find("m$") then p = head:sub(1, -2) .. "ns"
	elseif head:find("[rz]$") then p = head .. "es"
	elseif head:find("s$") then p = head
	else p = head .. "s" end
	return p .. tail
end
LG.PluralPT = PluralPT

local BOTH = {}
-- anúncio de encantamento: número colado no atributo ("16spellpower", "9def", "8%speed")
local STAT_PT = { str = "força", strg = "força", strength = "força", agi = "agilidade", agil = "agilidade",
	agility = "agilidade", sta = "vigor", stam = "vigor", stamina = "vigor", int = "intelecto", intel = "intelecto",
	intellect = "intelecto", spi = "espírito", spirit = "espírito", def = "defesa", defense = "defesa",
	sp = "poder mágico", spellpower = "poder mágico", ap = "poder de ataque", hp = "vida", mp5 = "mana a cada 5 s",
	speed = "velocidade", crit = "crítico", hit = "acerto", armor = "armadura", dmg = "dano", healing = "cura",
	aguante = "vigor", agilidad = "agilidade", fuerza = "força", intelecto = "intelecto", espiritu = "espírito",
	defensa = "defesa", velocidad = "velocidade" }
local function Lookup(lang, w)
	local sn, sk = w:match("^(%d+%%?)(%a+)$")
	if sn and STAT_PT[sk] then return "+" .. sn .. " " .. STAT_PT[sk] end
	if lang == "en" and GLOSS_EN[w] then return GLOSS_EN[w] end
	if lang == "es" and GLOSS_ES[w] then return GLOSS_ES[w] end
	local hand = DICT[lang]
	local d = BOTH[lang]
	if not d then
		d = setmetatable({}, { __index = function(_, k) return hand[k] or Big(lang .. "_pt", k) end })
		BOTH[lang] = d
	end
	if hand[w] then return hand[w] end
	local bw = Big(lang .. "_pt", w)
	if bw then return bw end
	if w:find("(%a)%1") then
		local function Squeeze(x, keep)
			local out, last, run = {}, nil, 0
			for c in x:gmatch(".") do
				if c == last then run = run + 1 else last, run = c, 1 end
				if run <= keep then out[#out + 1] = c end
			end
			return table.concat(out)
		end
		local one, two = Squeeze(w, 1), Squeeze(w, 2)
		for _, t in ipairs({ two, one }) do
			if t ~= w and (hand[t] or Big(lang .. "_pt", t)) then return hand[t] or Big(lang .. "_pt", t) end
		end
	end
	if lang == "en" then
		local n = w:match("^lf(%d+)m$")
		if n then return "procurando +" .. n end
		local tries = {}
		if w:sub(-3) == "ies" then tries[#tries + 1] = w:sub(1, -4) .. "y" end
		if w:sub(-3) == "ied" then tries[#tries + 1] = w:sub(1, -4) .. "y" end
		if w:sub(-2) == "es" then tries[#tries + 1] = w:sub(1, -3) end
		if w:sub(-1) == "s" then tries[#tries + 1] = w:sub(1, -2) end
		if w:sub(-3) == "ing" then
			local base = w:sub(1, -4)
			for _, t in ipairs({ base, base .. "e", base:sub(1, -2) }) do
				local g = d[t]
				if g then
					local f = g:match("^([^/]+)") or g
					-- (verbo em português termina em -r: beber -> bebendo, puxar -> puxando)
					if f:find("^[^ \t\r\n]+r$") then return f:sub(1, -2) .. "ndo" end
					return g
				end
			end
		end
		if w:sub(-2) == "ed" then
			tries[#tries + 1] = w:sub(1, -3)
			tries[#tries + 1] = w:sub(1, -2)
		end
		if w:sub(-2) == "ly" then tries[#tries + 1] = w:sub(1, -3) end
		for n, t in ipairs(tries) do
			local g = d[t]
			if g then
				-- "years" = anos (plural de nome; verbo em -r fica: "sells" = vender)
				local f = g:match("^([^/]+)") or g
				if w:sub(-1) == "s" and not w:find("ss$") and t ~= w:sub(1, -3) .. "" and not f:find("^[^ \t\r\n]+[aei]r$")
					and not f:find("^[^ \t\r\n]+[aei]r ") and not (w:sub(-2) == "ly") then
					return PluralPT(g)
				end
				return g
			end
		end
	else
		if w:sub(-2) == "es" and d[w:sub(1, -3)] then return d[w:sub(1, -3)] end
		if w:sub(-1) == "s" and d[w:sub(1, -2)] then return d[w:sub(1, -2)] end
		-- diminutivo: "monedita" = moedinha, "poquito" = pouquinho
		local stem, g2, pl = w:match("^(..+)it([ao])(s?)$")
		if stem then
			local base = d[stem .. g2]
			if base then
				local f = First(base)
				local root = f:match("^([^ \t\r\n]+)[ao]$")
				if root then return root .. (g2 == "a" and "inha" or "inho") .. pl end
				return f
			end
		end
		-- b e v têm o mesmo som em espanhol: "bagabunda" = vagabunda, "boy" = voy
		local swap = (w:sub(1, 1) == "b" and ("v" .. w:sub(2))) or (w:sub(1, 1) == "v" and ("b" .. w:sub(2))) or nil
		if swap and d[swap] then return d[swap] end
		if w:sub(-5) == "iendo" and #w > 6 then return w:sub(1, -6) .. "endo" end -- bebiendo -> bebendo
		if w:sub(-4) == "ando" and #w > 5 then return w end -- tirando, matando
	end
	return nil
end
LG.Lookup = Lookup

-- Erro de digitação no inglês ("thge", "shoudl", "lvoe", "becaus", "cna"): a palavra que
-- nenhum dicionário conhece vira a palavra conhecida a uma letra de distância. Ordem:
-- duas letras trocadas, uma sobrando, uma faltando; só vale se houver UMA candidata
-- (primeiro no dicionário feito à mão; o grande só para palavra comprida)
local TYPO_ABC = "abcdefghijklmnopqrstuvwxyz"
local typoCache = {}
local function TypoEN(w)
	local c = typoCache[w]
	if c ~= nil then return c or nil end
	local n = #w
	local function Edits(kind)
		local out = {}
		if kind == 1 then
			for k = (n == 3 and 2 or 1), n - 1 do
				local s = w:sub(1, k - 1) .. w:sub(k + 1, k + 1) .. w:sub(k, k) .. w:sub(k + 2)
				if s ~= w then out[#out + 1] = s end
			end
		elseif kind == 2 and n >= 4 then
			for k = 1, n do out[#out + 1] = w:sub(1, k - 1) .. w:sub(k + 1) end
		elseif kind == 3 and n >= 5 then
			for k = 0, n do
				for a = 1, 26 do out[#out + 1] = w:sub(1, k) .. TYPO_ABC:sub(a, a) .. w:sub(k + 1) end
			end
		end
		return out
	end
	local found, many
	for _, useBig in ipairs({ false, true }) do
		if many or (useBig and n < 6) then break end
		for kind = 1, 3 do
			local one
			for _, s in ipairs(Edits(kind)) do
				local ok = (not useBig and (DICT.en[s] or GLOSS_EN[s])) or (useBig and Big("en_pt", s))
				if ok and s ~= one then
					if one then many = true break end
					one = s
				end
			end
			if many then break end
			if one then found = one break end
		end
		if found then break end
	end
	typoCache[w] = found or false
	return found
end
LG.TypoEN = TypoEN

-- Gramática mínima do português na frase montada (inglês):
--   verbo no começo vira ordem/presente ("pull more" = "puxa mais")
--   depois de "anyone/who/he..." o verbo vai para "ele" ("anyone need" = "alguém precisa")
--   "me" depois do verbo vai para antes ("heal me" = "me cura", "can you res me" = "pode me ressuscitar")
--   artigo antes de palavra feminina ("the quest" = "a missão", "my mana" = "minha mana")
local SER, ESTAR, ESTAR_NEXT
local AUX_THAT = { ["do"] = 1, does = 1, did = 1, are = 1, is = 1, was = 1, were = 1, have = 1, has = 1, can = 1, will = 1 }
local NOUN_R = { lugar = 1, mar = 1, bar = 1, altar = 1, par = 1, lar = 1, jantar = 1, colar = 1, militar = 1, familiar = 1,
	healer = 1, healers = 1, particular = 1, popular = 1, similar = 1, celular = 1, solar = 1, pilar = 1, radar = 1, escolar = 1, mulher = 1, colher = 1,
	prazer = 1, quer = 1, poder = nil, dever = nil, talher = 1, ar = 1, elixir = 1, emir = 1, nadir = 1, faquir = 1, zafir = 1 }
local function IsVerb(s)
	if type(s) ~= "string" or s:find("[ \t|]") or NOUN_R[s] then return false end
	return s == "ir" or s:find(".[aei]r$") ~= nil
end
local IRREG = { ter = "tem", ir = "vai", ser = "é", estar = "está", fazer = "faz", querer = "quer", poder = "pode", ver = "vê",
	dar = "dá", vir = "vem", trazer = "traz", dizer = "diz", sair = "sai", cair = "cai", ler = "lê", saber = "sabe" }
local function Third(v)
	if IRREG[v] then return IRREG[v] end
	if v:find("ir$") then return v:sub(1, -3) .. "e" end
	return v:sub(1, -2)
end
LG.Third = Third
local MODAL = { can = 1, could = 1, will = 1, would = 1, should = 1, ["do"] = 1, does = 1, did = 1, may = 1, might = 1,
	must = 1, let = 1, to = 1, shall = 1, gonna = 1, wanna = 1, gotta = 1, ["not"] = 1, dont = 1, ["don't"] = 1, cant = 1,
	["can't"] = 1, wont = 1, ["won't"] = 1, lets = 1, ["let's"] = 1, shouldnt = 1, ["shouldn't"] = 1, wouldnt = 1,
	["wouldn't"] = 1, couldnt = 1, ["couldn't"] = 1 }
-- modais e semi-modais conjugados pelo sujeito (1=ele/você, 2=eu, 3=nós, 4=eles)
local MODAL_CONJ = {
	gonna = { "vai", "vou", "vamos", "vão" },
	will = { "vai", "vou", "vamos", "vão" },
	wanna = { "quer", "quero", "queremos", "querem" },
	gotta = { "tem que", "tenho que", "temos que", "têm que" },
	can = { "pode", "posso", "podemos", "podem" },
	cant = { "não pode", "não posso", "não podemos", "não podem" },
	["can't"] = { "não pode", "não posso", "não podemos", "não podem" },
	wont = { "não vai", "não vou", "não vamos", "não vão" },
	["won't"] = { "não vai", "não vou", "não vamos", "não vão" },
	could = { "poderia", "poderia", "poderíamos", "poderiam" },
	couldnt = { "não poderia", "não poderia", "não poderíamos", "não poderiam" },
	["couldn't"] = { "não poderia", "não poderia", "não poderíamos", "não poderiam" },
	should = { "deveria", "deveria", "deveríamos", "deveriam" },
	shouldnt = { "não deveria", "não deveria", "não deveríamos", "não deveriam" },
	["shouldn't"] = { "não deveria", "não deveria", "não deveríamos", "não deveriam" },
	would = { "iria", "iria", "iríamos", "iriam" },
	wouldnt = { "não iria", "não iria", "não iríamos", "não iriam" },
	["wouldn't"] = { "não iria", "não iria", "não iríamos", "não iriam" },
	must = { "deve", "devo", "devemos", "devem" },
}
local PERS = { i = 2, we = 3, they = 4, he = 1, she = 1, it = 1, you = 1, u = 1, ya = 1, yall = 4, ["y'all"] = 4 }
-- 1 = ele/você, 2 = eu, 3 = nós, 4 = eles
local IRR_P = { ter = { "tem", "tenho", "temos", "têm" }, ir = { "vai", "vou", "vamos", "vão" }, ser = { "é", "sou", "somos", "são" },
	estar = { "está", "estou", "estamos", "estão" }, fazer = { "faz", "faço", "fazemos", "fazem" }, poder = { "pode", "posso", "podemos", "podem" },
	querer = { "quer", "quero", "queremos", "querem" }, dar = { "dá", "dou", "damos", "dão" }, vir = { "vem", "venho", "vimos", "vêm" },
	ver = { "vê", "vejo", "vemos", "veem" }, dizer = { "diz", "digo", "dizemos", "dizem" }, saber = { "sabe", "sei", "sabemos", "sabem" } }
local function ConjPT(f, idx)
	idx = idx or 1
	if IRR_P[f] then return IRR_P[f][idx] end
	local stem, v = f:match("^(.-)([aei])r$")
	if not stem then return f end
	if idx == 2 then return stem .. "o" end
	if idx == 3 then return stem .. v .. "mos" end
	if idx == 4 then return stem .. (v == "a" and "am" or "em") end
	return stem .. (v == "a" and "a" or "e")
end
LG.ConjPT = ConjPT
local function Pick(s, idx)
	local parts = {}
	for x in s:gmatch("[^|]+") do parts[#parts + 1] = x end
	return parts[idx or 1] or parts[1]
end
local ARTICLE_AG
local SUBJ3 = { anyone = 1, someone = 1, somebody = 1, anybody = 1, who = 1, he = 1, she = 1, everyone = 1, everybody = 1,
	nobody = 1, boss = 1, tank = 1, healer = 1 }
local ARTICLE = { the = 1, a = 1, an = 1, my = 1, your = 1, this = 1, that = 1, his = 1, her = 1, our = 1, ur = 1, two = 1,
	these = 1, those = 1 }
local FEM_OF = { o = "a", os = "as", um = "uma", meu = "minha", seu = "sua", este = "esta", esse = "essa", nosso = "nossa",
	dele = "dele", dela = "dela", ["do"] = "da", no = "na", pelo = "pela", ao = "à", num = "numa", dum = "duma",
	meus = "minhas", seus = "suas", teu = "tua", dois = "duas", esses = "essas", estes = "estas", aqueles = "aquelas",
	aquele = "aquela", uns = "umas", nossos = "nossas", algum = "alguma", alguns = "algumas", nenhum = "nenhuma",
	muito = "muita", muitos = "muitas", todo = "toda", todos = "todas", outro = "outra", outros = "outras" }
local AGREE = { last = 1, first = 1, ["next"] = 1, other = 1, another = 1, same = 1, whole = 1, all = 1, every = 1, many = 1,
	some = 1, any = 1, no = 1, much = 1 }
local PLURAL_OF = { o = "os", a = "as", meu = "meus", minha = "minhas", seu = "seus", sua = "suas", esse = "esses", essa = "essas",
	este = "estes", esta = "estas", nosso = "nossos", nossa = "nossas", um = "uns", uma = "umas", aquele = "aqueles", aquela = "aquelas" }
local ARTICLE_ES = { el = 1, un = 1, mi = 1, tu = 1, su = 1, este = 1, ese = 1, del = 1, al = 1, nuestro = 1, mis = 1, tus = 1, sus = 1 }
local MASC_A = { dia = 1, mapa = 1, problema = 1, sistema = 1, tema = 1, clima = 1, idioma = 1, programa = 1, planeta = 1,
	cara = 1, guia = 1, aggro = 1, druida = 1, profeta = 1, pirata = 1, poeta = 1 }
local FEM_W = {}
for w in ("chave missão mão ponte parte sorte morte noite gente fonte torre classe pele rede árvore nave cor dor flor vez voz paz " ..
	"luz raiz cruz nuvem haste ordem prisão opção região reunião legião sessão saída entrada " ..
	"quest dungeon raid bag spec build skill"):gmatch("[^ ]+") do
	FEM_W[w] = 1
	FEM_W[(w:gsub("ão$", "ões"):gsub("([rzl])$", "%1es"):gsub("([^s])$", "%1s"))] = 1
end
local function Feminine(w)
	if MASC_A[w] then return false end
	if FEM_W[w] then return true end
	return (w:find("a$") or w:find("as$") or w:find("ção$") or w:find("ções$") or w:find("dade$") or w:find("gem$")) and true or false
end
ARTICLE_AG = setmetatable({}, { __index = function(_, k) return ARTICLE[k] or AGREE[k] end })
-- "we are" depois do pronome: ser (somos) ou estar (estamos: lugar, estado, pronto...)
SER = { i = "sou", we = "somos", you = "é", they = "são", he = "é", she = "é", it = "é", u = "é", guys = "são" }
ESTAR = { i = "estou", we = "estamos", you = "está", they = "estão", he = "está", she = "está", it = "está", u = "está", guys = "estão" }
ESTAR_NEXT = { here = 1, there = 1, ready = 1, done = 1, ok = 1, okay = 1, fine = 1, good = 1, late = 1, back = 1, dead = 1,
	almost = 1, at = 1, ["in"] = 1, on = 1, busy = 1, afk = 1, oom = 1, full = 1, close = 1, near = 1, lost = 1, tired = 1,
	sick = 1, home = 1, alive = 1, inside = 1, outside = 1, sorry = 1, still = 1, already = 1, so = 1, very = 1, too = 1 }
-- adjetivos do inglês que vão para depois do nome em português
local EN_ADJ = {}
for w in ("new old good bad big small little great nice beautiful strong weak fast slow rare epic legendary blue red " ..
	"green black white golden full empty easy hard cheap expensive cool awesome huge tiny better worse dark bright " ..
	"orange purple yellow pink gray grey brown hidden future invisible nameless"):gmatch("[^ \t\r\n]+") do
	EN_ADJ[w] = 1
end
-- palavras que não são nome de coisa (depois de "this/that": "that is" = "isso é", não "esse é")
local NOT_NOUN = { no = 1, yes = 1, right = 1, is = 1, was = 1, are = 1, will = 1, can = 1, could = 1, should = 1, would = 1, one = 1, too = 1, also = 1,
	["and"] = 1, ["or"] = 1, ["for"] = 1, to = 1, ["in"] = 1, on = 1, at = 1, with = 1, please = 1, pls = 1, plz = 1, so = 1,
	["if"] = 1, but = 1, lol = 1, guy = 1, guys = 1, ok = 1, now = 1, again = 1, ["?"] = 1 }

-- quem faz a ação do verbo na posição i ("we just got" = nós; "we dont need" = nós;
-- "did we miss" = nós, no passado; "dont heal" no começo = ordem)
local SKIP_ADV = { just = 1, still = 1, already = 1, also = 1, never = 1, really = 1, all = 1, finally = 1, both = 1,
	actually = 1, even = 1, only = 1, probably = 1, prolly = 1, now = 1, ["then"] = 1 }
local NEG_PRES = { dont = 1, ["don't"] = 1, doesnt = 1, ["doesn't"] = 1, ["not"] = 1 }
local NEG_PAST = { didnt = 1, ["didn't"] = 1, havent = 1, ["haven't"] = 1, hasnt = 1, ["hasn't"] = 1 }
local function SubjectOf(words, i)
	local j, past, neg = i - 1, false, false
	while j >= 1 and SKIP_ADV[words[j]] do j = j - 1 end
	if j >= 1 and NEG_PAST[words[j]] then past, neg, j = true, true, j - 1
	elseif j >= 1 and NEG_PRES[words[j]] then neg, j = true, j - 1 end
	while j >= 1 and SKIP_ADV[words[j]] do j = j - 1 end
	local w = words[j]
	local idx = w and (PERS[w] or (SUBJ3[w] and 1 or nil))
	-- "the dogs can see" = "os cachorros podem ver"
	if not idx and w and #w > 3 and w:sub(-1) == "s" and not w:find("ss$") and ({ the = 1, my = 1, your = 1, these = 1,
		those = 1, all = 1, our = 1, their = 1 })[words[j - 1] or ""] then idx = 4 end
	if w == "guys" and (words[j - 1] == "u" or words[j - 1] == "you") then idx, j = 4, j - 1 end
	if idx then
		local a = words[j - 1]
		if a and ARTICLE[a] then a = words[j - 2] end
		if a == "did" then past = true
		elseif a and MODAL[a] and a ~= "do" and a ~= "does" then return nil end
		return idx, past
	end
	if neg and j < 1 then return nil, past, true end
	if past then return 2, true end -- "didnt see" sem quem = eu
	return nil
end
-- só "ok / agora / só..." antes: começo da frase (ordem: "kk now just kill" = "ok agora só mata")
local START_SKIP = { ok = 1, okay = 1, kk = 1, k = 1, now = 1, just = 1, so = 1, ["then"] = 1, pls = 1, please = 1, plz = 1,
	lol = 1, hey = 1, yo = 1, yes = 1, yeah = 1, yep = 1, ya = 1, alright = 1, also = 1, guys = 1, mage = 1, hunter = 1, druid = 1,
	tank = 1, healer = 1, priest = 1, pally = 1, rogue = 1, warrior = 1, shaman = 1, shammy = 1, warlock = 1, lock = 1, ["and"] = 1 }
local function AtStart(words, i)
	if i <= 1 then return true end
	for j = i - 1, 1, -1 do if not START_SKIP[words[j]] then return false end end
	return true
end
-- passado do português (1 = ele/você, 2 = eu, 3 = nós, 4 = eles)
local IRR_PAST = { ser = { "foi", "fui", "fomos", "foram" }, ir = { "foi", "fui", "fomos", "foram" },
	ter = { "teve", "tive", "tivemos", "tiveram" }, fazer = { "fez", "fiz", "fizemos", "fizeram" },
	poder = { "pôde", "pude", "pudemos", "puderam" }, ver = { "viu", "vi", "vimos", "viram" }, dar = { "deu", "dei", "demos", "deram" },
	estar = { "esteve", "estive", "estivemos", "estiveram" }, saber = { "soube", "soube", "soubemos", "souberam" },
	querer = { "quis", "quis", "quisemos", "quiseram" }, dizer = { "disse", "disse", "dissemos", "disseram" },
	trazer = { "trouxe", "trouxe", "trouxemos", "trouxeram" }, vir = { "veio", "vim", "viemos", "vieram" } }
local function PastPT(f, idx)
	idx = idx or 1
	if IRR_PAST[f] then return IRR_PAST[f][idx] end
	local stem, v = f:match("^(.-)([aei])r$")
	if not stem then return f end
	if v == "a" then
		if idx == 2 then
			if stem:find("c$") then return stem:sub(1, -2) .. "quei" end
			if stem:find("g$") then return stem .. "uei" end
			if stem:find("ç$") then return stem:sub(1, -3) .. "cei" end
			return stem .. "ei"
		end
		return stem .. ({ "ou", "ei", "amos", "aram" })[idx]
	elseif v == "e" then return stem .. ({ "eu", "i", "emos", "eram" })[idx] end
	return stem .. ({ "iu", "i", "imos", "iram" })[idx]
end
LG.PastPT = PastPT
local TO_DROP = { want = 1, wants = 1, wanted = 1, need = 1, needs = 1, needed = 1, try = 1, tries = 1, tried = 1, like = 1,
	likes = 1, liked = 1, love = 1, forgot = 1, forget = 1, gonna = 1, going = 1, ["start"] = 1, started = 1, decided = 1 }
-- nome em inglês que em português parece verbo ("power" = "poder", não "pode")
local EN_NOUN = { power = 1, powers = 1 }
local PREP = { ["in"] = 1, on = 1, ["for"] = 1, with = 1, to = 1, at = 1, of = 1, from = 1, into = 1, about = 1 }
-- "so" antes de adjetivo = "tão" ("so valuable" = "tão valioso")
local SO_ADJ = { valuable = 1, fat = 1, far = 1, long = 1, close = 1, lost = 1, slow = 1, fast = 1, good = 1, bad = 1, cool = 1,
	easy = 1, strong = 1, weak = 1, cheap = 1, expensive = 1, big = 1, small = 1, lucky = 1, tired = 1, op = 1, ez = 1, annoying = 1,
	funny = 1, stupid = 1, slowly = 1, quick = 1, quickly = 1, close = 1, high = 1, low = 1 }
-- depois de "estar/ser": "lost" = perdido (não "perdeu"), "dead" = morto...
local BE_PREV = { im = 1, ["i'm"] = 1, is = 1, are = 1, am = 1, r = 1, was = 1, were = 1, be = 1, its = 1, ["it's"] = 1,
	["we're"] = 1, ["you're"] = 1, youre = 1, ["they're"] = 1, ["he's"] = 1, ["she's"] = 1, get = 1, guys = 1, still = 1, pretty = 1 }
local ADJ_BE = { lost = "perdido", dead = "morto", stuck = "preso", busy = "ocupado", tired = "cansado", ready = "pronto",
	bugged = "bugado", full = "cheio", good = "bem", done = "pronto", back = "de volta", sure = "certo", late = "atrasado",
	open = "aberto", closed = "fechado" }
-- depois de "ur": função, classe ou jeito de ser = "você é" ("ur healer", "ur so lucky");
-- o resto é coisa sua ("ur egg" = "seu ovo")
local UR_BE = { healer = 1, tank = 1, dps = 1, mage = 1, priest = 1, warrior = 1, rogue = 1, hunter = 1, druid = 1, shaman = 1,
	paladin = 1, pally = 1, warlock = 1, lock = 1, so = 1, too = 1, very = 1, the = 1, a = 1, an = 1, ["not"] = 1, gonna = 1,
	welcome = 1, right = 1, wrong = 1, lucky = 1, crazy = 1, funny = 1, best = 1, insane = 1, op = 1, just = 1, always = 1,
	never = 1, still = 1, already = 1, really = 1, such = 1, like = 1, awesome = 1, amazing = 1, kidding = 1 }
local STATE_NEXT = { here = 1, there = 1, down = 1, up = 1, over = 1, offline = 1, online = 1, bugged = 1, stuck = 1,
	outside = 1, inside = 1, ready = 1, done = 1, dead = 1, back = 1, lost = 1, at = 1, ["in"] = 1, on = 1, busy = 1, afk = 1,
	oom = 1, full = 1, close = 1, near = 1, alive = 1, home = 1, almost = 1, ok = 1, okay = 1, fine = 1, late = 1, behind = 1 }
-- "X quest" = "missão de X" ("necklace quest" = "missão de colar")
local HEAD = { quest = 1, quests = 1, buff = 1, water = 1, enchant = 1, bank = 1, item = 1, items = 1, area = 1, side = 1, spirit = 1,
	money = 1, machine = 1, drops = 1, chain = 1, armor = 1, set = 1, potion = 1, potions = 1, mount = 1, run = 1 }
local NOT_HEAD_N = { the = 1, a = 1, an = 1, ["and"] = 1, ["or"] = 1, but = 1, so = 1, no = 1, ["not"] = 1, all = 1, any = 1,
	some = 1, more = 1, most = 1, every = 1, each = 1, last = 1, first = 1, next = 1, one = 1, other = 1, another = 1, same = 1,
	need = 1, needs = 1, get = 1, got = 1, have = 1, has = 1, share = 1, ["do"] = 1, take = 1, my = 1, your = 1, ur = 1, our = 1,
	their = 1, his = 1, her = 1, this = 1, that = 1, these = 1, those = 1, i = 1, you = 1, u = 1, we = 1, they = 1, he = 1,
	she = 1, it = 1, just = 1, now = 1, ["then"] = 1, here = 1, there = 1, very = 1, really = 1, too = 1, lf = 1, wtb = 1, wts = 1,
	lfg = 1, lfm = 1, free = 1, good = 1, new = 1, easy = 1, ["for"] = 1, ["in"] = 1, on = 1, at = 1, to = 1, of = 1, with = 1,
	from = 1, inv = 1, invite = 1, pls = 1, please = 1, can = 1, will = 1, use = 1, kill = 1, start = 1, finish = 1, ["end"] = 1,
	through = 1, by = 1, over = 1, under = 1, after = 1, before = 1, about = 1, into = 1, near = 1, behind = 1, around = 1,
	without = 1, across = 1, up = 1, down = 1, out = 1, off = 1, is = 1, are = 1, was = 1, were = 1, be = 1, am = 1, r = 1,
	yes = 1, ok = 1, right = 1, also = 1, still = 1, even = 1, every = 1 }
-- "em o" = "no", "de a" = "da"...
local CONTR = { { "em o", "no" }, { "em a", "na" }, { "em os", "nos" }, { "em as", "nas" }, { "de o", "do" }, { "de a", "da" },
	{ "de os", "dos" }, { "de as", "das" }, { "em um", "num" }, { "em uma", "numa" }, { "por o", "pelo" }, { "por a", "pela" },
	{ "por os", "pelos" }, { "por as", "pelas" }, { "em ele", "nele" }, { "em ela", "nela" }, { "de ele", "dele" },
	{ "de ela", "dela" }, { "em eles", "neles" }, { "de eles", "deles" }, { "em esse", "nesse" }, { "em essa", "nessa" },
	{ "em este", "neste" }, { "em esta", "nesta" }, { "em isso", "nisso" }, { "em isto", "nisto" }, { "de esse", "desse" },
	{ "de essa", "dessa" }, { "de este", "deste" }, { "de esta", "desta" }, { "de isso", "disso" }, { "de isto", "disto" },
	{ "em seu", "no seu" }, { "em sua", "na sua" }, { "em seus", "nos seus" }, { "em suas", "nas suas" },
	{ "em meu", "no meu" }, { "em minha", "na minha" }, { "em nosso", "no nosso" }, { "em nossa", "na nossa" },
	{ "a o", "ao" }, { "a os", "aos" }, { "a a", "à" }, { "a as", "às" },
	{ "de esses", "desses" }, { "de essas", "dessas" }, { "em esses", "nesses" }, { "em essas", "nessas" },
	{ "de estes", "destes" }, { "de estas", "destas" },
	{ "de um", "de um" }, { "de algo", "de algo" } }
-- acertos finais (valem também para o que sai da memória e dos moldes):
-- "sair a instância" = "sair da instância"; "dentro a" = "dentro da"; "vou ir" = "vou";
-- "pode ver você" = "pode te ver". Recebe e devolve com espaço nas pontas.
function LG.Tidy(s)
	for _, v in ipairs({ "sair", "saindo", "saí", "dentro", "fora", "perto", "longe" }) do
		s = s:gsub(" " .. v .. " (o) ", " " .. v .. " d%1 "):gsub(" " .. v .. " (a) ", " " .. v .. " d%1 ")
			:gsub(" " .. v .. " (os) ", " " .. v .. " d%1 "):gsub(" " .. v .. " (as) ", " " .. v .. " d%1 ")
	end
	-- "você sai a masmorra" = "sai da"; mas "quando sai o buff" fica
	s = s:gsub(" (%S+) (sai[ua]?) (os?) ", function(p, v, a) if p == "quando" or p == "que" then return nil end return " " .. p .. " " .. v .. " d" .. a .. " " end)
	s = s:gsub(" (%S+) (sai[ua]?) (as?) ", function(p, v, a) if p == "quando" or p == "que" then return nil end return " " .. p .. " " .. v .. " d" .. a .. " " end)
	s = s:gsub(" vou ir ", " vou "):gsub(" vai ir ", " vai "):gsub(" vamos ir ", " vamos "):gsub(" vão ir ", " vão ")
	s = s:gsub(" ver você ", " te ver "):gsub(" ver vocês ", " ver vocês ")
	return s
end
local function Polish(s)
	s = " " .. s .. " "
	for _ = 1, 2 do
		for _, c in ipairs(CONTR) do s = s:gsub(" " .. c[1] .. " ", " " .. c[2] .. " ") end
	end
	-- "nós precisamos" = "precisamos"; "eu estou" = "estou" (o verbo já diz quem é)
	s = s:gsub(" nós (não )", " %1"):gsub(" nós ([^ |]+mos) ", " %1 "):gsub(" não ([^ |]+mos) ", " não %1 ")
	for _, a in ipairs({ "ainda", "já", "só", "também", "nunca", "ainda não", "já não", "só não", "nunca mais" }) do
		s = s:gsub(" nós " .. a .. " ([^ |]+mos) ", " " .. a .. " %1 ")
	end
	s = s:gsub(" eu estou ", " estou "):gsub(" acho que não eu ", " acho que não ")
	s = s:gsub(" de de ", " de "):gsub(" em em ", " em "):gsub(" para para ", " para ")
	s = LG.Tidy(s)
	s = s:gsub(" fazer um pouco de dano ", " dar um pouco de dano "):gsub(" fazer dano ", " dar dano ")
	s = s:gsub(" fazendo dano ", " dando dano "):gsub(" fez dano ", " deu dano ")
	return (s:gsub("^ +", ""):gsub(" +$", ""))
end
LG.Polish = Polish

local DET_PRE = { the = 1, a = 1, an = 1, my = 1, your = 1, ur = 1, his = 1, her = 1, our = 1, their = 1,
	this = 1, that = 1, these = 1, those = 1, some = 1, any = 1, no = 1, one = 1, two = 1, every = 1, each = 1,
	good = 1, bad = 1, nice = 1, great = 1, big = 1, small = 1, last = 1, next = 1, first = 1, rare = 1, epic = 1 }
local VERB_PRE = { to = 1, can = 1, could = 1, will = 1, would = 1, should = 1, must = 1, may = 1, might = 1,
	["do"] = 1, does = 1, did = 1, dont = 1, ["don't"] = 1, didnt = 1, ["didn't"] = 1, cant = 1, ["can't"] = 1,
	wont = 1, ["won't"] = 1, i = 1, you = 1, u = 1, we = 1, they = 1, he = 1, she = 1, pls = 1, please = 1, plz = 1 }
local ADJ_MOD = { very = 1, so = 1, really = 1, too = 1, pretty = 1, super = 1, quite = 1, extremely = 1 }
-- Desambiguação leve por classe gramatical: { v = verbo, n = substantivo, adj = adjetivo }
local POS_SENSE = {
	watch = { v = "assistir", n = "relógio" },
	pull = { v = "puxar", n = "puxada" },
	drop = { v = "dropar", n = "drop" },
	roll = { v = "rolar", n = "rolagem" },
	run = { v = "correr", n = "run" },
	heal = { v = "curar", n = "cura" },
	light = { v = "acender", n = "luz", adj = "leve" },
	back = { n = "costas", v = "voltar" },
	left = { v = "saiu", n = "esquerda", adj = "esquerdo" },
	right = { n = "direita", adj = "certo" },
	mean = { v = "significar", adj = "malvado" },
	mine = { n = "mina" },
	kind = { n = "tipo", adj = "gentil" },
	well = { n = "poço" },
	fly = { v = "voar", n = "mosca" },
	use = { v = "usar", n = "uso" },
	check = { v = "checar", n = "checagem" },
	trade = { v = "trocar", n = "troca" },
	hit = { v = "bater", n = "golpe" },
	save = { v = "salvar", n = "salvamento" },
	miss = { v = "errar", n = "erro" },
	ring = { v = "tocar", n = "anel" },
	cast = { v = "lançar", n = "conjuração" },
	crit = { v = "critar", n = "crítico" },
	wipe = { v = "morrer", n = "wipe" },
	tank = { v = "tankar", n = "tank" },
	help = { v = "ajudar", n = "ajuda" },
	drink = { v = "beber", n = "bebida" },
}
local function ContextSense(words, i, g)
	local w = words[i]
	local entry = POS_SENSE[w]
	if not entry then return g end
	local prev, nx = words[i - 1], words[i + 1]
	if #words == 1 and entry.n and entry.v then return entry.n end
	-- "turn left" / "go right" / "on the left"
	if (w == "left" or w == "right") and (prev == "turn" or prev == "go" or prev == "the" or prev == "to" or prev == "on") then
		return entry.n or g
	end
	if w == "back" and (prev == "im" or prev == "i'm" or prev == "be" or prev == "come" or prev == "go" or prev == "get" or prev == "welcome") then
		return "de volta"
	end
	if w == "mine" and (prev == "the" or prev == "a" or prev == "in" or prev == "to" or prev == "gold" or prev == "iron" or prev == "copper") then
		return entry.n
	end
	if entry.adj and ((prev and ADJ_MOD[prev]) or (nx and not VERB_PRE[nx] and not DET_PRE[nx] and not EN_ADJ[nx] and (prev == "a" or prev == "the" or prev == "is" or prev == "was"))) then
		return entry.adj
	end
	if entry.n and prev and DET_PRE[prev] and not (nx and VERB_PRE[nx]) then
		return entry.n
	end
	if entry.v and (i == 1 or (prev and VERB_PRE[prev])) then
		return entry.v
	end
	return g
end

-- Desambiguação leve para espanhol -> português
local ES_SOLO_BE = { estoy = 1, esta = 1, ["está"] = 1, estas = 1, ["estás"] = 1, voy = 1, va = 1, vamos = 1, van = 1, vine = 1, vino = 1, quedo = 1, ["quedó"] = 1, solo = 1 }
local function ContextSenseES(words, i, g)
	local w = words[i]
	local prev, nx = words[i - 1], words[i + 1]
	if w == "solo" then
		if prev and ES_SOLO_BE[prev] and (not nx or not VERB_PRE[nx]) then return "sozinho" end
		return "só"
	elseif w == "listo" or w == "lista" then
		-- "listo" sozinho no chat é "pronto"; "es/muy listo" = esperto
		if prev == "muy" or prev == "es" or prev == "eres" or prev == "tan" or prev == "mas" then return w == "lista" and "esperta" or "esperto" end
		return w == "lista" and "pronta" or "pronto"
	elseif w == "como" then
		if prev == "yo" then return "como (verbo)" end
		return "como"
	elseif w == "para" then
		if prev == "no" or (not nx) then return "para" end
		return "para"
	elseif w == "luego" then
		return "depois"
	elseif w == "sobre" then
		return "sobre"
	end
	return g
end

-- passado irregular do inglês -> infinitivo em português (conjuga pela pessoa: "they came" = "eles vieram")
local PAST_INF = { came = "vir", went = "ir", ran = "correr", died = "morrer", saw = "ver", gave = "dar", took = "pegar",
	found = "achar", said = "dizer", made = "fazer", brought = "trazer", bought = "comprar", sold = "vender", forgot = "esquecer",
	fell = "cair", won = "ganhar", knew = "saber", thought = "achar", heard = "ouvir", felt = "sentir", sent = "mandar",
	ate = "comer", drank = "beber", left = "sair", got = "pegar", had = "ter", killed = "matar", pulled = "puxar" }
-- particípio depois de "have": "i've seen" = "já vi"
local PP_INF = { seen = "ver", been = "estar", done = "fazer", gone = "ir", got = "pegar", gotten = "pegar", had = "ter",
	made = "fazer", taken = "pegar", given = "dar", beaten = "vencer", beat = "vencer", killed = "matar", finished = "terminar",
	completed = "completar", heard = "ouvir", found = "achar", run = "fazer", ran = "fazer", played = "jogar", tried = "tentar",
	used = "usar", met = "conhecer", lost = "perder", won = "ganhar", died = "morrer", read = "ler", forgot = "esquecer" }
local HAVE_PP = { ive = 2, ["i've"] = 2, weve = 3, ["we've"] = 3, youve = 1, ["you've"] = 1, theyve = 4, ["they've"] = 4,
	have = 0, has = 1 }
-- "im"/"was" + not/advérbio: o advérbio vai antes ("i'm already" = "já estou", "i'm not" = "não estou")
local BE_SWAP = { im = 1, ["i'm"] = 1, was = 1, were = 1, its = 1, ["it's"] = 1, ["we're"] = 1, ["they're"] = 1,
	["you're"] = 1, youre = 1, ["he's"] = 1, ["she's"] = 1, theyre = 1, hes = 1, shes = 1 }
local BE_ADV = { ["not"] = 1, already = 1, still = 1, also = 1, never = 1, always = 1, really = 1, just = 1 }
-- "so/too/very" + isto = "muito" ("im so confused" = "estou muito confuso")
local MUCH_ADJ = { happy = 1, sad = 1, glad = 1, sorry = 1, hard = 1, nice = 1, weird = 1, dumb = 1, sick = 1, hot = 1, cold = 1,
	angry = 1, mad = 1, sure = 1, scary = 1, cute = 1, lame = 1, boring = 1, fun = 1, much = 1, many = 1, tanky = 1, squishy = 1,
	confused = 1, scared = 1, excited = 1, bored = 1, tired = 1, lost = 1, close = 1, lucky = 1 }
-- função/classe depois de "im": "sou" ("im healer" = "sou healer"); o resto, "estou"
local ROLE = { healer = 1, tank = 1, dps = 1, mage = 1, priest = 1, warrior = 1, rogue = 1, hunter = 1, druid = 1, shaman = 1,
	paladin = 1, pally = 1, warlock = 1, lock = 1, new = 1, leader = 1, lead = 1, main = 1, alt = 1, resto = 1, holy = 1,
	feral = 1, prot = 1, ret = 1, arms = 1, fury = 1, combat = 1, horde = 1, alliance = 1, from = 1, brazilian = 1, noob = 1 }

-- devolve: a frase montada, a lista { palavra, sentido }, e as desconhecidas
local function GlossWords(msg, lang)
	local words = Words(msg)
	-- "do not" / "does not" / "did not" = "dont" / "doesnt" / "didnt" (o "não" já sabe conjugar)
	if lang == "en" then
		local m, k = {}, 1
		while k <= #words do
			local w1, w2 = words[k], words[k + 1]
			if w2 == "not" and (w1 == "do" or w1 == "does" or w1 == "did") then
				m[#m + 1] = w1 .. "nt"
				k = k + 2
			else
				m[#m + 1] = w1
				k = k + 1
			end
		end
		words = m
		-- erro de digitação: "thge" = "the", "shoudl" = "should". Só palavra que ninguém conhece:
		-- fica de fora nome próprio (maiúscula no meio da frase), palavra do português ou do
		-- espanhol ("vendo", "por"), forma de verbo e parte de expressão conhecida ("at least")
		local caps = {}
		for pos, raw in Clean(msg):gmatch("()(%u%l+)") do
			if pos > 1 then caps[raw:lower()] = true end
		end
		local function InMulti(k)
			for n = 2, 4 do
				for a = k - n + 1, k do
					if a >= 1 and a + n - 1 <= #words and MULTI.en[table.concat(words, " ", a, a + n - 1)] then return true end
				end
			end
			return false
		end
		for k, w in ipairs(words) do
			if #w >= 3 and w:find("^%l+$") and not caps[w] and not MULTI.en[w] and not Lookup("en", w)
				and not DICT.es[w] and not Big("es_pt", w) and not (LG.IsPTWord and LG.IsPTWord(w))
				and not Big("en_pt", "~p:" .. w) and not Big("en_pt", "~v:" .. w) and not InMulti(k) then
				local fix = TypoEN(w)
				if fix then words[k] = fix end
			end
		end
		-- "ill go" = "i'll go" (antes de verbo); "id be" = "i'd be"
		for k, w in ipairs(words) do
			local nx = words[k + 1]
			if (w == "ill" or w == "id") and nx and (k == 1 or AtStart(words, k)) then
				local f = First(Lookup("en", nx) or "")
				if IsVerb(f) or nx == "be" then words[k] = (w == "ill") and "i'll" or "i'd" end
			end
		end
		-- "i'm not" / "was already": advérbio antes do verbo
		local k = 1
		while k < #words do
			if BE_SWAP[words[k]] and BE_ADV[words[k + 1]] then
				words[k], words[k + 1] = words[k + 1], words[k]
				k = k + 2
			else
				k = k + 1
			end
		end
	end
	local parts, list, unknown = {}, {}, {}
	local srcs, verbs = {}, {}
	local lastSi
	local i = 1
	while i <= #words do
		local w = words[i]
		local hit, used
		for n = 4, 2, -1 do
			if i + n - 1 <= #words then
				local key = table.concat(words, " ", i, i + n - 1)
				if MULTI[lang][key] and not (lang == "en" and key:find("^see you") and not AtStart(words, i)) then
					hit, used = MULTI[lang][key], n break
				end
			end
		end
		if hit then
			-- no começo da frase, expressão que começa com verbo vira ordem ("dont leave the group" = "não sai do grupo")
			local v1, rest = hit:match("^([^ ]+)(.*)$")
			if lang == "en" and v1 and IsVerb(v1) and w ~= "to" and (AtStart(words, i)
				or (NEG_PRES[words[i - 1] or ""] and AtStart(words, i - 1))) then
				hit = Third(v1) .. rest
			end
			parts[#parts + 1] = hit
			-- expressão que termina em verbo ("vou ressuscitar") conta como verbo
			verbs[#parts] = IsVerb(hit:match("([^ \t\r\n]+)$")) or nil
			list[#list + 1] = { table.concat(words, " ", i, i + used - 1), hit }
			i = i + used
		elseif lang == "en" and (w == "do" or w == "does" or w == "did") and words[i + 1]
			and (((PERS[words[i + 1]] or SUBJ3[words[i + 1]]) and words[i + 2])
				or (ARTICLE[words[i + 1]] and words[i + 3])) then
			-- pergunta: "how do we do it" = "como fazemos isso" (o "do" só marca a pergunta)
			i = i + 1
		elseif lang == "en" and w == "to" and (verbs[#parts] or TO_DROP[words[i - 1] or ""]) and words[i + 1]
			and IsVerb(First(Lookup("en", words[i + 1]) or "")) then
			-- "want to see" = "quer ver"; "forgot to get" = "esqueci de pegar"
			if words[i - 1] == "forgot" or words[i - 1] == "forget" then parts[#parts + 1] = "de" end
			i = i + 1
		elseif lang == "en" and (w == "have" or w == "has" or w == "had" or w == "gotta") and words[i + 1] == "to" and words[i + 2]
			and IsVerb(First(Lookup("en", words[i + 2]) or "")) then
			-- "I have to leave" = "tenho que sair"; "had to" = "tive que"
			local si = (SubjectOf(words, i)) or ((i == 1 or AtStart(words, i)) and 2) or 1
			parts[#parts + 1] = ((w == "had") and PastPT("ter", si) or ConjPT("ter", si)) .. " que"
			list[#list + 1] = { w .. " to", parts[#parts] }
			i = i + 2
		elseif lang == "en" and HAVE_PP[w] and words[i + 1] and (PP_INF[words[i + 1]]
			or (words[i + 1]:sub(-2) == "ed" and IsVerb(First(Lookup("en", words[i + 1]:sub(1, -3)) or Lookup("en", words[i + 1]:sub(1, -2)) or ""))))
			and not (w == "have" and not SubjectOf(words, i)) and not (w == "has" and i == 1) then
			-- "i've seen that drop" = "já vi esse drop"; "we have finished" = "já terminamos"
			local p = words[i + 1]
			local si = HAVE_PP[w] ~= 0 and HAVE_PP[w] or (SubjectOf(words, i)) or 1
			if w == "has" then si = 1 end
			local inf = PP_INF[p] or First(Lookup("en", p:sub(1, -3)) or Lookup("en", p:sub(1, -2)) or "")
			parts[#parts + 1] = "já " .. PastPT(inf, si)
			verbs[#parts] = true
			list[#list + 1] = { w .. " " .. p, parts[#parts] }
			i = i + 2
		elseif lang == "en" and tonumber(w) and words[i + 1] == "more" then
			parts[#parts + 1] = "mais " .. w
			i = i + 2
		elseif lang == "en" and w == "me" and verbs[#parts] then
			-- "heal me" = "me cura"; "can you res me" = "pode me ressuscitar"
			parts[#parts] = "me " .. parts[#parts]
			verbs[#parts] = nil
			i = i + 1
		else
			local g, pastVerb
			local nx = words[i + 1]
			-- passado do inglês na pessoa certa ("i bought" = "eu comprei", "we arrived" = "nós chegamos")
			local prevW = words[i - 1]
			local beBefore = prevW and (BE_PREV[prevW] or (ADJ_MOD[prevW] and BE_PREV[words[i - 2] or ""]))
			if lang == "en" and prevW and BE_PREV[prevW] and ADJ_BE[w] then
				g = ADJ_BE[w] -- "im lost" = "estou perdido"
				if prevW == "guys" and g:find("o$") then g = "estão " .. g .. "s" end
			elseif lang == "en" and beBefore and w:sub(-2) == "ed" and #w > 4 and not GLOSS_EN[w] then
				-- "i was not prepared" = "não estava preparado" (particípio vira adjetivo)
				local f = First(Lookup("en", w:sub(1, -3)) or Lookup("en", w:sub(1, -2)) or "")
				local stem, v = f:match("^([^ ]-)([aei])r$")
				if stem then g = stem .. (v == "a" and "ado" or "ido") end
			elseif lang == "en" and (w == "im" or w == "i'm") then
				-- "im healer" = "sou healer"; "im at the door" = "estou na porta"
				local n = i + 1
				while words[n] and (SKIP_ADV[words[n]] or ADJ_MOD[words[n]]) do n = n + 1 end
				local x = words[n]
				g = (x and (ROLE[x] or x == "a" or x == "an" or tonumber(x))) and "sou" or "estou"
			elseif lang == "en" and PAST_INF[w] and not (w == "left" and not SubjectOf(words, i)) then
				local si, past = SubjectOf(words, i)
				if not si and prevW == "and" and lastSi then si = lastSi end
				if si then lastSi = si end
				g, pastVerb = PastPT(PAST_INF[w], si or 1), true
			elseif lang == "en" and w:sub(-3) == "ing" and #w > 4 and prevW and (PERS[prevW] or (prevW == "guys" and PERS[words[i - 2] or ""]))
				and ESTAR[prevW] and not (words[i - 2] and (BE_PREV[words[i - 2]] or MODAL[words[i - 2]])) then
				-- "we coming back" = "estamos voltando"; "you going?" = "você está indo?"
				local gg = Lookup("en", w)
				if gg and First(gg):find("ndo$") then g = ESTAR[prevW] .. " " .. First(gg) end
			elseif lang == "en" and MODAL_CONJ[w] then
				local si = SubjectOf(words, i)
				if si then g = MODAL_CONJ[w][si] end
			elseif lang == "en" then
				local hand = DICT.en[w]
				local past = (not GLOSS_EN[w]) and ((hand and hand:find("|", 1, true) and hand)
					or (not MODAL[w] and not Big("en_pt", "~v:" .. w) and (not hand or (hand:find("/", 1, true) and SubjectOf(words, i))) and Big("en_pt", "~p:" .. w)))
				if past then g, pastVerb = Pick(past, (SubjectOf(words, i)) or PERS[prevW or ""]), true end
			end
			g = g or Lookup(lang, w)
			if lang == "en" and g and not pastVerb then g = ContextSense(words, i, g)
			elseif lang == "es" and g then g = ContextSenseES(words, i, g) end
			if g and g:find("|", 1, true) then g = Pick(g, (SubjectOf(words, i))) end
			if lang == "en" then
				-- "ur healer" = "você é curador"; "get ur water" = "pegue sua água" (antes de coisa = seu)
				if w == "ur" and not (prevW and PREP[prevW]) then
					local n1 = words[i + 1]
					local be = not n1 or UR_BE[n1] or EN_ADJ[n1] or ADJ_BE[n1] or n1:sub(-3) == "ing" or ESTAR_NEXT[n1]
					g = be and "você é" or "seu"
				elseif w == "ur" then
					g = "seu"
				end
				-- "3 bloods left" = "sobrando" (número antes: o que resta)
				if w == "left" and (tonumber(words[i - 1] or "") or tonumber(words[i - 2] or "")) then g = "sobrando" end
				-- "too slow" = "muito lento"
				if w == "too" and words[i + 1] and (EN_ADJ[words[i + 1]] or SO_ADJ[words[i + 1]] or ADJ_BE[words[i + 1]]) then g = "muito" end
				if (w == "guys" or w == "guy") and prevW and (ARTICLE[prevW] or prevW == "those" or prevW == "these") then
					g = (w == "guys") and "caras" or "cara"
				end
				if w == "so" and words[i + 1] and (EN_ADJ[words[i + 1]] or SO_ADJ[words[i + 1]]) then g = "tão" end
				if (w == "so" or w == "very" or w == "too" or w == "really") and words[i + 1]
					and (MUCH_ADJ[words[i + 1]] or (words[i + 1]:sub(-2) == "ed" and BE_PREV[prevW or ""])) then g = "muito" end
				-- "think we needed..." sem "eu" = "acho que"
				if w == "think" and (i == 1 or ({ but = 1, ["and"] = 1, so = 1, ["or"] = 1, shit = 1, damn = 1, also = 1 })[prevW]) then
					g = "acho que"
				end
				-- "its here" / "is down there" / "was offline" = está / estava
				local nx2 = words[i + 1]
				local stateNext = nx2 and (nx2:sub(-3) == "ing" or STATE_NEXT[nx2])
				if stateNext and (w == "its" or w == "it's" or (w == "is" and not (prevW and SER[prevW]))) then g = "está" end
				if stateNext and (w == "was" or w == "were") and not (nx2:sub(-3) == "ing") then
					g = (prevW == "we") and "estávamos" or (w == "were" and "estavam" or "estava")
				end
			end
			if lang == "en" then
				-- "is/are/am + -ing" = está/estão/estou + gerúndio ("the healer is drinking")
				if nx and nx:sub(-3) == "ing" and (w == "is" or w == "are" or w == "am" or w == "r") then
					g = (ESTAR[words[i - 1] or ""]) or (w == "am" and "estou") or ((w == "are" or w == "r") and "estão") or "está"
				end
				-- "i was expecting" = "eu estava esperando"
				if nx and nx:sub(-3) == "ing" and #nx > 4 and (w == "was" or w == "were") then
					local pv0 = words[i - 1] or ""
					g = (pv0 == "we") and "estávamos" or ((w == "were" and pv0 ~= "you" and pv0 ~= "u") and "estavam" or "estava")
				end
				-- "mobs that do" = "monstros que fazem" ("that" antes de verbo = "que")
				-- (só depois de um nome: "the mobs that", "the healer that"; não em "ngl that was")
				local p1, p2 = words[i - 1], words[i - 2]
				local afterNoun = p1 and ((p1:sub(-1) == "s" and #p1 > 3 and not p1:find("ss$")) or (p2 and ARTICLE[p2]))
				if w == "that" and afterNoun and nx and (AUX_THAT[nx] or PERS[nx] or IsVerb(First(Lookup("en", nx) or ""))) then
					g = "que"
				end
				-- "we are" = "nós somos/estamos" (antes saía "nós são")
				local pv = words[i - 1]
				if (w == "are" or w == "is" or w == "am" or w == "r") and pv and SER[pv] and not (nx and nx:sub(-3) == "ing") then
					local est = nx and ESTAR_NEXT[nx]
					g = (est and ESTAR or SER)[pv]
				end
				-- "the" antes de plural = "os"
				if w == "the" and nx and #nx > 3 and nx:sub(-1) == "s" and not nx:find("ss$") then g = "os" end
			elseif lang == "es" then
				-- "esta" sem acento: verbo (está) antes de artigo, lugar, estado ou -ndo
				if w == "esta" and nx and (nx:find("ndo$") or ({ el = 1, la = 1, los = 1, las = 1, un = 1, una = 1, en = 1,
					aqui = 1, alli = 1, ahi = 1, bien = 1, mal = 1, listo = 1, lista = 1, muerto = 1, aca = 1 })[nx]) then g = "está" end
				if w == "esta" and not nx then g = "está" end
			end
			-- pergunta que começa com "xq"/"porque"/"why" = "por que"
			if i == 1 and (w == "xq" or w == "porque" or w == "porq" or w == "pq") and msg:find("%?[ \t\r\n]*$") then g = "por que" end
			if g then
				local f = First(g)
				local verb = pastVerb or false
				if lang == "en" and IsVerb(f) and not EN_NOUN[w] then
					verb = true
					local prev = words[i - 1]
					-- (em "can you share" o verbo fica no infinitivo: "você pode compartilhar")
					local si, spast, imper = SubjectOf(words, i)
					local pres = si and not spast and not DICT.en[w] and Big("en_pt", "~v:" .. w)
					if si then lastSi = si end
					if si and spast then
						f = PastPT(f, si) -- "we didnt get" = "nós não pegamos"
					elseif pres then
						f = Pick(pres, si) -- "we arrive" = "nós chegamos"
					elseif si then
						f = ConjPT(f, si) -- "they alarm" = "eles alarmam"
					elseif imper or i == 1 or AtStart(words, i) or (prev and SUBJ3[prev] and not MODAL[words[i - 2] or ""]) or nx == "please" or nx == "pls" or nx == "plz"
						or (i == #words and verbs[#parts] and not MODAL[prev or ""]) then -- "ress, wait" = "espera"
						f = Third(f) -- ordem: "wait please" = "espera, por favor"
					end
				end
				parts[#parts + 1] = f
				srcs[#parts] = w
				verbs[#parts] = verb or nil
				list[#list + 1] = { w, g }
				-- regência em português: "need X" -> "precisa de X" (quando X não é verbo/to)
				if lang == "en" and (w == "need" or w == "needs" or w == "needed") and nx and nx ~= "to"
					and not MODAL[nx] and not IsVerb(First(Lookup("en", nx) or "")) then
					parts[#parts + 1] = "de"
					srcs[#parts] = "de"
				end
			elseif tonumber(w) or w:find("^%d+[%%smhk]?$") then
				parts[#parts + 1] = w
			else
				parts[#parts + 1] = "|cff9a9a9a" .. w .. "|r"
				if #w > 1 then unknown[#unknown + 1] = w end
			end
			i = i + 1
		end
	end
	-- inglês: chunking de sintagma nominal ([adv?] + adjetivo(s) + nome -> nome + adv? + adjetivo(s) concordando)
	if lang == "en" then
		local j = 1
		while j < #parts do
			local hasMod = ADJ_MOD[srcs[j] or ""] and EN_ADJ[srcs[j + 1] or ""]
			local k = hasMod and (j + 1) or j
			if EN_ADJ[srcs[k] or ""] then
				local endAdj = k
				while endAdj + 1 < #parts and EN_ADJ[srcs[endAdj + 1] or ""] do
					endAdj = endAdj + 1
				end
				local nounIdx = endAdj + 1
				local nounSrc, nounVal = srcs[nounIdx], parts[nounIdx]
				local canSwap = nounSrc and not verbs[nounIdx] and not ARTICLE[nounSrc]
					and not NOT_NOUN[nounSrc] and not EN_ADJ[nounSrc]
					and not nounVal:find("[ \t|]")
				for idx = k, endAdj do
					if parts[idx]:find("|", 1, true) then canSwap = false break end
				end
				if canSwap then
					local fem = Feminine(nounVal)
					local plur = nounVal:find("s$") ~= nil
					local function AgreeAdj(a)
						if fem and a:find("o$") then a = a:sub(1, -2) .. "a" end
						if plur and not a:find("s$") then a = a .. "s" end
						return a
					end
					local newParts, newSrcs = { nounVal }, { nounSrc }
					for idx = k, endAdj do
						local a = AgreeAdj(parts[idx])
						newParts[#newParts + 1] = (hasMod and idx == k) and (parts[j] .. " " .. a) or a
						newSrcs[#newSrcs + 1] = srcs[idx]
					end
					-- substitui o trecho [j .. nounIdx] pelos novos elementos
					local spanOld = nounIdx - j + 1
					local spanNew = #newParts
					if spanNew < spanOld then
						local shift = spanOld - spanNew
						local oldLen = #parts
						for r = 1, shift do
							table.remove(parts, j)
							table.remove(srcs, j)
						end
						for x = j, oldLen - shift do verbs[x] = verbs[x + shift] end
						for x = oldLen - shift + 1, oldLen do verbs[x] = nil end
					end
					for offset = 1, spanNew do
						parts[j + offset - 1] = newParts[offset]
						srcs[j + offset - 1] = newSrcs[offset]
						verbs[j + offset - 1] = nil
					end
					j = j + spanNew
				else
					j = endAdj + 1
				end
			else
				j = j + 1
			end
		end
	end
	-- "their shield" = "o escudo deles"
	if lang == "en" then
		for j = 1, #parts - 1 do
			if srcs[j] == "their" and srcs[j + 1] and not verbs[j + 1] and not parts[j + 1]:find("[ \t|]") then
				parts[j] = Feminine(parts[j + 1]) and "a" or "o"
				parts[j + 1] = parts[j + 1] .. " deles"
			end
		end
	end
	-- nome + nome: "necklace quest" = "missão de colar"
	if lang == "en" then
		local j = 1
		while j < #parts do
			local a, b = srcs[j], srcs[j + 1]
			if a and b and HEAD[b] and not NOT_HEAD_N[a] and not NOT_NOUN[a] and not verbs[j] and not EN_ADJ[a] and not tonumber(a)
				and not (a:find("ing$") and not ARTICLE[srcs[j - 1] or ""])
				and not parts[j]:find("[ \t|]") and not parts[j + 1]:find("|", 1, true) and not IsVerb(parts[j]) then
				parts[j], parts[j + 1] = parts[j + 1], "de " .. parts[j]
				srcs[j], srcs[j + 1] = b, a
				j = j + 2
			else
				j = j + 1
			end
		end
	end
	-- artigo concorda com a palavra seguinte ("the quest" = "a missão", "mi casa" = "minha casa")
	do
		local ART = lang == "en" and ARTICLE_AG or ARTICLE_ES
		for j = 1, #parts - 1 do
			local s = srcs[j]
			local nx = parts[j + 1]
			local nw = ART[s or ""] and not verbs[j + 1] and not nx:find("|", 1, true) and nx:match("^([^ \t\r\n]+)")
			if nw then
				local base = parts[j]
				if s == "this" or s == "that" then
					if not NOT_NOUN[srcs[j + 1] or "?"] and srcs[j + 1] and not ARTICLE[srcs[j + 1]] then
						base = (s == "this") and "este" or "esse"
					end
				end
				if s == "some" then
					local isPlur = (nw:find("[^s]s$") and srcs[j + 1] and srcs[j + 1]:find("s$") and srcs[j + 1] ~= "dps")
					base = isPlur and (Feminine(nw) and "algumas" or "alguns") or "um pouco de"
				end
				if Feminine(nw) and FEM_OF[base] then base = FEM_OF[base] end
				if lang == "en" and AGREE[s] and Feminine(nw) and base:find("o$") and base ~= "não" then base = base:sub(1, -2) .. "a" end
				if lang == "en" and nw:find("[^s]s$") and srcs[j + 1] and srcs[j + 1]:find("s$") and PLURAL_OF[base] then
					base = PLURAL_OF[base] -- "your bags" = "suas bolsas"
				end
				parts[j] = base
			end
		end
	end
	local sentence = table.concat(parts, " ")
	if lang == "en" then sentence = Polish(sentence)
	elseif lang == "es" then
		-- "a as minas" = "às minas", "de a entrada" = "da entrada"
		sentence = " " .. sentence .. " "
		for _, c in ipairs(CONTR) do sentence = sentence:gsub(" " .. c[1] .. " ", " " .. c[2] .. " ") end
		sentence = sentence:gsub("^ +", ""):gsub(" +$", "")
	end
	if msg:find("%?[ \t\r\n]*$") then sentence = sentence .. "?" end
	return sentence, list, unknown
end

LG.GlossWords = GlossWords

------------------------------------------------------------------------
-- Inglês -> português em camadas (da mais confiável para a menos):
--   1) memória de tradução: frases e trechos do chat traduzidos à mão (LD.TM_EN),
--      com número e item como espaço livre ("wtb water #" vale para 45 e 55)
--   2) moldes de frase: "can someone *" = "alguém pode *?" (LD.TPL_EN; o * é
--      traduzido de novo por estas mesmas camadas)
--   3) palavra por palavra (GlossWords), só no que sobrar
-- A frase é dividida em trechos (vírgula, ponto, "?", "!"), e "lol / ok / pls" nas
-- pontas saem antes de procurar, para casar mais vezes.
------------------------------------------------------------------------
-- letras repetidas 3+ vezes viram uma ("plsss" = "pls", "noooo" = "no")
local function Squeeze3(w)
	if not w:find("(%a)%1%1") then return w end
	local out, last, run = {}, nil, 0
	for c in w:gmatch(".") do
		if c == last then run = run + 1 else last, run = c, 1 end
		if run == 1 then out[#out + 1] = c elseif run == 2 then out[#out + 1] = c end
		if run == 3 then out[#out] = nil end
	end
	return table.concat(out)
end
-- palavra com número que não é número ("any1" = anyone, "gr8" = great)
local NUM_WORD = { any1 = "anyone", some1 = "someone", sum1 = "someone", every1 = "everyone", no1 = "noone", gr8 = "great",
	l8r = "later", m8 = "mate", ["2day"] = "today", ["2nite"] = "tonight" }
-- chave da memória: minúsculas, sem pontuação nem apóstrofo, número = #, item = [x]
local function TMKey(text)
	local nums, items, out = {}, {}, {}
	-- ({rt1}, {square}: ícone de marca no texto, sai)
	local t = Clean(text):gsub("{[^}]*}", " "):gsub("%[(.-)%]", function(x) items[#items + 1] = "[" .. x .. "]"; return " zzitem " end)
	t = t:gsub("\194[\161\191\171\187]", " "):gsub("[:;][DPpOo%(%)/\\3]", " "):gsub("<3", " ")
	for raw in t:gmatch("[%w\128-\255'%%]+") do
		local w = Squeeze3(Lower(raw):gsub("'", ""))
		w = NUM_WORD[w] or w
		if w == "zzitem" then w = "[x]"
		elseif w:find("%d") then w = w:gsub("%d+", function(d) nums[#nums + 1] = d; return "#" end) end
		if w ~= "" then out[#out + 1] = w end
	end
	return table.concat(out, " "), nums, items
end
LG.TMKey = TMKey
-- trechos da frase: corta em , . ; ! ? seguidos de espaço (ou no fim) e em " - " / " / "
-- (nome de item entre colchetes não é cortado)
local function Segments(msg)
	local items = {}
	local t = Clean(msg):gsub("%[.-%]", function(x) items[#items + 1] = x; return "\1" .. #items .. "\1" end)
	t = t:gsub("%s+[%-/|]+%s+", ", ")
	local segs = {}
	local pos = 1
	while pos <= #t do
		local a, b, sep = t:find("([,%.;!%?]+)%s", pos)
		if not a then
			local last, lsep = t:sub(pos):match("^(.-)([,%.;!%?]*)%s*$")
			segs[#segs + 1] = { text = last or t:sub(pos), sep = lsep or "" }
			break
		end
		segs[#segs + 1] = { text = t:sub(pos, a - 1), sep = sep }
		pos = b + 1
	end
	local out = {}
	for _, sg in ipairs(segs) do
		local x = sg.text:gsub("\1(%d+)\1", function(n) return items[tonumber(n)] end)
		if x:find("%S") then out[#out + 1] = { text = x, sep = sg.sep } end
	end
	return out
end
LG.Segments = Segments

local TM, TPL, FILL_A, FILL_B
local function LoadTM()
	if TM then return end
	TM = Parse(LD.TM_EN)
	FILL_A = Parse(LD.TM_FILL_START) -- "lol" no começo, "ok"...
	FILL_B = Parse(LD.TM_FILL_END)
	TPL = {}
	for k, v in pairs(Parse(LD.TPL_EN)) do
		local toks = {}
		for w in k:gmatch("%S+") do toks[#toks + 1] = w end
		TPL[#TPL + 1] = { toks = toks, out = v, n = #toks }
	end
	-- (mais palavras fixas primeiro: "can someone help me *" antes de "can someone *";
	-- e o que começa com palavra antes do que começa com *)
	for _, tp in ipairs(TPL) do
		local lit = 0
		for _, w in ipairs(tp.toks) do if w ~= "*" then lit = lit + 1 end end
		tp.lit, tp.star = lit, tp.toks[1] == "*"
	end
	table.sort(TPL, function(a, b)
		if a.lit ~= b.lit then return a.lit > b.lit end
		if a.star ~= b.star then return not a.star end
		return table.concat(a.toks, " ") < table.concat(b.toks, " ")
	end)
end
-- os tokens casam com o molde? devolve as partes que o * pegou
local function MatchTpl(toks, tp)
	local caps = {}
	local function Go(i, j)
		if j > tp.n then return i > #toks end
		local p = tp.toks[j]
		if p == "*" then
			for e = #toks, i, -1 do -- (pega o máximo possível)
				caps[#caps + 1] = table.concat(toks, " ", i, e)
				if Go(e + 1, j + 1) then return true end
				caps[#caps] = nil
			end
			return false
		end
		if toks[i] ~= p then return false end
		return Go(i + 1, j + 1)
	end
	if Go(1, 1) then return caps end
	return nil
end
-- devolve número e item no lugar de # e [x], na ordem
local function Fill(tr, nums, items)
	local ni, ii = 0, 0
	tr = tr:gsub("%[x%]", function() ii = ii + 1; return items[ii] or "" end)
	tr = tr:gsub("#", function() ni = ni + 1; return nums[ni] or "" end)
	return tr
end
-- palavras do molde que pedem coisa (substantivo) logo depois
local NOUN_SLOT = { de = 1, vendo = 1, compro = 1, procurando = 1, tem = 1, tenho = 1, quero = 1, ["ofereço"] = 1,
	vendendo = 1, comprando = 1, por = 1, com = 1 }
local SLOT_FUNC = {}
for w in ("the a an my your ur his her our their this that these those one two some any no all every each more other another " ..
	"for to in on at with from of by me you u him them us it i we they he she someone anyone somebody anybody everyone " ..
	"people ppl"):gmatch("%S+") do SLOT_FUNC[w] = true end
local SENSE_FILL = { so = true, well = true, but = true, ["then"] = true, also = true }
local TrKey -- (definida abaixo: tradução de uma chave já normalizada)
-- uma chave normalizada: memória, depois sem as palavras de enfeite nas pontas, depois molde
function TrKey(key, depth)
	LoadTM()
	if key == "" then return "" end
	local hit = TM[key]
	if hit then return hit end
	local toks = {}
	for w in key:gmatch("%S+") do toks[#toks + 1] = w end
	-- enfeites nas pontas ("lol", "ok", "pls", "guys")
	local a, b = 1, #toks
	local pre, post = {}, {}
	while a < b and FILL_A[toks[a]] do pre[#pre + 1] = FILL_A[toks[a]]; a = a + 1 end
	while b > a and FILL_B[toks[b]] do table.insert(post, 1, FILL_B[toks[b]]); b = b - 1 end
	if a > 1 or b < #toks then
		local core = table.concat(toks, " ", a, b)
		-- "so good" não é "então" + "tá bom": "so", "but", "then"... mudam o sentido de uma palavra solta
		if a == b and SENSE_FILL[toks[1]] and a > 1 then return nil end
		local mid = TM[core] or ((depth or 0) < 2 and TrKey(core, (depth or 0) + 1)) or nil
		if mid then
			local p = table.concat(pre, " ")
			local s2 = table.concat(post, " ")
			return (p ~= "" and (p .. " ") or "") .. mid .. (s2 ~= "" and (" " .. s2) or "")
		end
		return nil
	end
	if (depth or 0) >= 3 then return nil end
	for _, tp in ipairs(TPL) do
		local caps = MatchTpl(toks, tp)
		if caps then
			-- no molde, "~" = pedaço que começa com verbo no infinitivo ("alguém pode ~" =
			-- "alguém pode matar a Onyxia", não "pode mata")
			local marks, slotPrev = {}, {}
			for pw, m in tp.out:gmatch("(%S*)%s*([%*~])") do marks[#marks + 1] = m; slotPrev[#marks] = pw end
			local parts, ok = {}, true
			for ci, c in ipairs(caps) do
				local inf = marks[ci] == "~"
				-- (palavra solta da memória só vale sozinha: "drink" = "bebendo", "good" = "tá bom";
				-- dentro do molde, só nome próprio, número ou item: "Ventobravo", "+# agilidade")
				local one = not c:find(" ")
				local tm = TM[c]
				if tm and one and not (c:find("[#%[]") or tm:find("^%u")) then tm = nil end
				local tr = tm or (not inf and not one and TrKey(c, (depth or 0) + 1)) or nil
				-- palavra solta onde o molde pede coisa ("preciso de *", "vendo *"): o sentido de
				-- substantivo ("drink" = "bebida", não "beber")
				if not tr and one and not inf and POS_SENSE[c] and POS_SENSE[c].n and NOUN_SLOT[slotPrev[ci] or ""] then
					tr = POS_SENSE[c].n
				end
				if not tr then
					-- (o palavra por palavra não conhece "#" nem "[x]": troca por marcas e devolve;
					-- infinitivo: "to " na frente faz o verbo ficar sem conjugar, e o "para" sai)
					local src = c:gsub("#", "9191"):gsub("%[x%]", "zzitem")
					-- onde o molde pede coisa ("procurando *"), "the" na frente faz a 1ª palavra ser
					-- nome ("lf teleport darnassus" = "procurando teletransporte", não "teletransporta")
					local w1 = c:match("^%S+")
					local noun = not inf and not tm and NOUN_SLOT[slotPrev[ci] or ""] and not SLOT_FUNC[w1]
						and not w1:find("^[%d#%[]")
					-- (o molde tem quem faz a ação logo antes do pedaço: "you guys *" = "vocês *";
					-- o pedaço vai junto com ele, para o verbo concordar: "vocês foram", não "foi")
					local subj
					if not inf and not noun then
						local k, n = 0, nil
						for ti, t in ipairs(tp.toks) do
							if t == "*" or t == "~" then k = k + 1; if k == ci then n = ti break end end
						end
						local p1, p2 = n and tp.toks[n - 1], n and tp.toks[n - 2]
						if p1 == "guys" and (p2 == "you" or p2 == "u") then subj = p2 .. " guys"
						elseif p1 and PERS[p1] and p1 ~= "it" then subj = p1 end
					end
					local g
					if subj then
						local full = LG.GlossWords(subj .. " " .. src, "en")
						local head = LG.GlossWords(subj, "en")
						if full and head and head ~= "" and full:sub(1, #head + 1) == head .. " " then g = full:sub(#head + 2) end
					end
					g = g or LG.GlossWords(inf and ("to " .. src) or noun and ("the " .. src) or src, "en")
					if not g or g == "" then ok = false break end
					if inf then g = g:gsub("^para ", ""):gsub("^a ", "") end
					if noun then g = g:gsub("^[oa]s? ", "") end
					tr = g:gsub("|cff9a9a9azzitem|r", "[x]"):gsub("zzitem", "[x]"):gsub("9191", "#")
				end
				parts[ci] = tr
			end
			if ok then
				local ci = 0
				return (tp.out:gsub("[%*~]", function() ci = ci + 1; return parts[ci] or "" end))
			end
		end
	end
	return nil
end
LG.TrKey = TrKey

-- devolve: a frase montada, a lista { palavra, sentido }, e as desconhecidas
function LG.Gloss(msg, lang)
	if lang ~= "en" or not LD.TM_EN then return GlossWords(msg, lang) end
	local segs = Segments(msg)
	if #segs == 0 then return GlossWords(msg, lang) end
	local outs, list, unknown = {}, {}, {}
	local exact = true
	for _, sg in ipairs(segs) do
		local key, nums, items = TMKey(sg.text)
		local tr = key ~= "" and TrKey(key) or nil
		if tr then
			if not TM[key] then exact = false end
			tr = Fill(tr, nums, items)
			list[#list + 1] = { sg.text, tr }
		else
			exact = false
			-- (o palavra por palavra pula o que está entre colchetes: o item volta no lugar)
			local its = {}
			local src = sg.text:gsub("%[(.-)%]", function(x) its[#its + 1] = "[" .. x .. "]"; return " zzitem " end)
			local g, l2, u2 = GlossWords(src, lang)
			local ii = 0
			tr = g:gsub("%?$", ""):gsub("|cff9a9a9azzitem|r", "zzitem"):gsub("zzitem", function() ii = ii + 1; return its[ii] or "" end)
			for _, x in ipairs(l2 or {}) do if x[1] ~= "zzitem" then list[#list + 1] = x end end
			for _, x in ipairs(u2 or {}) do if x ~= "zzitem" then unknown[#unknown + 1] = x end end
		end
		local sep = sg.sep:sub(1, 1)
		if sep == ";" then sep = "," end
		if tr ~= "" then outs[#outs + 1] = tr .. ((sep == "!" or sep == "?" or sep == "," or sep == ".") and sep or "") end
	end
	local sentence = table.concat(outs, " "):gsub("[,%.]$", "")
	-- "em o" = "no", "de a" = "da" (os moldes juntam pedaços)
	sentence = " " .. sentence .. " "
	for _, c in ipairs(CONTR) do sentence = sentence:gsub(" " .. c[1] .. " ", " " .. c[2] .. " ") end
	sentence = LG.Tidy(sentence)
	sentence = sentence:gsub("^ +", ""):gsub(" +$", "")
	if msg:find("%?[ \t\r\n]*$") and not sentence:find("%?$") then sentence = sentence .. "?" end
	-- 4º valor: true = tudo veio da memória (tradução feita à mão)
	return sentence, list, unknown, exact
end

-- Detecção pela memória: frase que o placar de palavras não decide ("BUFF PLSSSS",
-- "wts port") mas que a memória conhece inteira, pedaço por pedaço, é inglês.
-- Não vale se tiver palavra do português ou do espanhol ("vendo portal ventobravo").
local DetectWords = LG.Detect
function LG.Detect(msg)
	local lang = DetectWords(msg)
	if lang or not LD.TM_EN or type(msg) ~= "string" or not Plain(msg) then return lang end
	local words = Words(msg)
	if #words < 2 then return nil end
	for _, w in ipairs(words) do
		if not (DICT.en[w] or MARK.en[w] or GLOSS_EN[w]) then
			if MARK.pt[w] or MARK.es[w] or DICT.es[w] or (LG.IsPTWord and LG.IsPTWord(w)) then return nil end
		end
	end
	LoadTM()
	local segs = Segments(msg)
	if #segs == 0 then return nil end
	for _, sg in ipairs(segs) do
		local key = TMKey(sg.text)
		local hit = TM[key]
		if not hit or hit == key then return nil end
	end
	return "en"
end

------------------------------------------------------------------------
-- Palavras que o dicionário ainda não tem (só a palavra e a contagem)
------------------------------------------------------------------------
local MAX_UNKNOWN = 1500
local unknownCount = {}
function LG.NoteUnknown(lang, words)
	if not (NS.db and NS.db.chat and NS.db.chat.learn) then return end
	local d = NS.db.chat
	d.unknown = type(d.unknown) == "table" and d.unknown or {}
	local t = d.unknown[lang] or {}
	d.unknown[lang] = t
	local n = unknownCount[lang]
	if n == nil then
		n = 0
		for _ in pairs(t) do n = n + 1 end
	end
	for _, w in ipairs(words) do
		if t[w] then t[w] = t[w] + 1
		elseif n < MAX_UNKNOWN and #w <= 20 then t[w] = 1; n = n + 1 end
	end
	unknownCount[lang] = n
end
function LG.UnknownCount()
	local u = NS.db and NS.db.chat and NS.db.chat.unknown
	local n = 0
	for _, t in pairs(type(u) == "table" and u or {}) do for _ in pairs(t) do n = n + 1 end end
	return n
end

------------------------------------------------------------------------
-- Caderno do chat: guarda as mensagens das pessoas (sem o nome de quem
-- escreveu) para estudar como se escreve no servidor e lapidar a tradução.
-- Só no seu computador (arquivo de dados da Engenhoca); as últimas 5000.
-- { d = quando, c = canal, l = língua achada ("en"/"es" ou "?"), m = texto,
--   g = sentido mostrado (outra língua), o = o que foi enviado (Usar) }
------------------------------------------------------------------------
local LOG_MAX = 5000
local logged, loggedN = {}, 0
local KIND = { CHAT_MSG_SAY = "dizer", CHAT_MSG_YELL = "gritar", CHAT_MSG_PARTY = "grupo", CHAT_MSG_PARTY_LEADER = "grupo",
	CHAT_MSG_RAID = "raide", CHAT_MSG_RAID_LEADER = "raide", CHAT_MSG_RAID_WARNING = "raide", CHAT_MSG_INSTANCE_CHAT = "instância",
	CHAT_MSG_INSTANCE_CHAT_LEADER = "instância", CHAT_MSG_GUILD = "guilda", CHAT_MSG_OFFICER = "oficiais",
	CHAT_MSG_WHISPER = "sussurro", CHAT_MSG_WHISPER_INFORM = "eu (sussurro)", CHAT_MSG_BN_WHISPER = "sussurro",
	CHAT_MSG_CHANNEL = "canal" }
local function Log()
	local d = NS.db and NS.db.chat
	if not d then return nil end
	if type(d.log) ~= "table" then d.log = {} end
	return d.log
end
local function Push(e)
	local log = Log()
	if not log then return end
	log[#log + 1] = e
	-- corta em lote (evita deslocar 5000 itens a cada linha de chat na cidade)
	if #log > LOG_MAX + 250 then
		local cut = #log - LOG_MAX
		local fresh = {}
		for i = cut + 1, #log do fresh[i - cut] = log[i] end
		NS.db.chat.log = fresh
	end
end
local detectByID, detectByIDN = {}, 0
local function DetectCached(msg, lineID, reader)
	local id = (Plain(lineID) and type(lineID) == "number") and lineID or nil
	local ckey = id and ((reader or "pt") .. ":" .. id) or nil
	if ckey and detectByID[ckey] ~= nil then
		return detectByID[ckey] or nil
	end
	local lang
	if reader == "pt" or not reader then lang = LG.Detect(msg) else lang = LG.DetectPT(msg) end
	if ckey then
		detectByIDN = detectByIDN + 1
		if detectByIDN > 256 then detectByID, detectByIDN = {}, 1 end
		detectByID[ckey] = lang or false
	end
	return lang
end
-- uma mensagem que chegou (o filtro roda uma vez por janela de chat: guarda uma vez)
function LG.Record(event, msg, lineID, isMe, channel)
	local d = NS.db and NS.db.chat
	if not (d and d.notebook) or type(msg) ~= "string" or not Plain(msg) then return end
	local id = (Plain(lineID) and type(lineID) == "number") and lineID or nil
	if id then
		if logged[id] then return end
		logged[id] = true
		loggedN = loggedN + 1
		if loggedN > 800 then logged, loggedN = { [id] = true }, 1 end
	end
	local text = Clean(msg)
	if not text:find("%S") then return end
	local kind = KIND[event] or event
	if event == "CHAT_MSG_CHANNEL" and type(channel) == "string" and Plain(channel) then
		kind = (channel:match("^%d+%.[ \t\r\n]*(.-)[ \t\r\n]+%-") or channel:match("^%d+%.[ \t\r\n]*(.+)$") or channel)
	end
	if isMe then kind = "eu (" .. kind .. ")" end
	local lang = DetectCached(text, id, "pt")
	local e = { d = time and time() or 0, c = kind, l = lang or "?", m = text }
	-- não traduz em massa mensagens de canal (Comércio/Geral): só quando é conversa direta ou passar o mouse
	if lang and event ~= "CHAT_MSG_CHANNEL" then
		local ok, sentence = pcall(LG.Gloss, text, lang)
		if ok and sentence then e.g = (sentence:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
	end
	Push(e)
end
-- você clicou em "Usar": guarda o que escreveu e o que foi enviado
function LG.RecordSent(original, sent, lang)
	local d = NS.db and NS.db.chat
	if not (d and d.notebook) then return end
	Push({ d = time and time() or 0, c = "eu (Usar)", l = lang or "?", m = Clean(original or ""), o = sent })
end
function LG.LogCount() local log = NS.db and NS.db.chat and NS.db.chat.log; return type(log) == "table" and #log or 0 end
function LG.LogClear() if NS.db and NS.db.chat then NS.db.chat.log = {} end; logged, loggedN = {}, 0 end

------------------------------------------------------------------------
-- Mensagens em outra língua: etiqueta [EN] / [ES] no fim (passar o mouse
-- mostra o sentido). As mensagens ficam só na memória (as últimas 200).
------------------------------------------------------------------------
local store, order = {}, {}
local seq = 0

-- quem lê: jogando em inglês ou espanhol, a ajuda vira "ajuda com
-- português" (a mensagem em português ganha [PT] e o sentido em inglês/espanhol)
function LG.Reader()
	local l = NS.LANG
	if l == "en" or l == "es" then return l end
	return "pt"
end

-- a mensagem é português? (para quem lê em inglês ou espanhol)
-- precisa de pelo menos uma palavra que é só do português ("você", "kkk")
function LG.DetectPT(msg)
	if type(msg) ~= "string" or not Plain(msg) then return nil end
	if LG.Detect(msg) then return nil end -- (é inglês ou espanhol)
	local words = Words(msg)
	if #words == 0 then return nil end
	local function Only(w)
		return MARK.pt[w] and not MARK.en[w] and not MARK.es[w] and not NEUTRAL[w] and not NEUTRAL1[w]
	end
	local function Laugh(w) return LG.IsLaugh and LG.IsLaugh(w) end
	if #words == 1 then
		local w = words[1]
		if Laugh(w) or (Only(w) and #w >= 3) then return "pt" end
		return nil
	end
	local pt, other, hard = 0, 0, false
	for _, w in ipairs(words) do
		if Only(w) or Laugh(w) then
			pt, hard = pt + 1, true
		elseif MARK.en[w] and not MARK.pt[w] or MARK.es[w] and not MARK.pt[w] then
			other = other + 1
		elseif not NEUTRAL[w] and #w >= 3 and LG.IsPTWord and LG.IsPTWord(w) then
			if DICT.en[w] or DICT.es[w] then other = other + 0.5 else pt = pt + 0.5 end
		end
	end
	if hard and pt >= 1.5 and pt >= other + 1 then return "pt" end
	return nil
end

-- o sentido da mensagem para quem lê: inglês/espanhol -> português (palavra
-- por palavra) ou português -> inglês/espanhol (o tradutor do que você escreve)
function LG.Meaning(msg, lang)
	if lang == "pt" then
		local res, pv = LG.Translate(Clean(msg), LG.Reader())
		return pv or res or msg
	end
	return (LG.Gloss(msg, lang))
end

function LG.Tag(msg, lineID)
	if not (NS.db and NS.db.chat and NS.db.chat.gloss) then return nil end
	local reader = LG.Reader()
	local id = (Plain(lineID) and type(lineID) == "number") and lineID or nil
	local lang = DetectCached(msg, id, reader)
	if not lang then return nil end
	if not id then seq = seq + 1; id = "s" .. seq end
	if not store[id] then
		store[id] = { m = msg, l = lang }
		order[#order + 1] = id
		if #order > 200 then store[table.remove(order, 1)] = nil end
	end
	return " |cff7fb2ff|Haddon:engenhoca:tr:" .. id .. "|h[" .. lang:upper() .. "]|h|r"
end

local NAMES = { en = "HW_LANG_EN", es = "HW_LANG_ES", pt = "HW_LANG_PT" }
-- a dica colada no mouse (um pouco acima e à direita), feita à mão: o
-- "seguir o mouse" do jogo abriu a dica longe, no alto da tela
function LG.TipAtCursor(owner)
	GameTooltip:SetOwner(owner, "ANCHOR_NONE")
	GameTooltip:ClearAllPoints()
	local ok, x, y = pcall(GetCursorPosition)
	local s = UIParent:GetEffectiveScale() or 1
	if ok and type(x) == "number" and type(y) == "number" and s > 0 then
		GameTooltip:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / s + 14, y / s + 14)
	else
		GameTooltip:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, 34)
	end
	if GameTooltip.SetClampedToScreen then GameTooltip:SetClampedToScreen(true) end
end
function LG.Tip(owner, link)
	local id = type(link) == "string" and link:match("^addon:engenhoca:tr:(.+)$")
	if not id then return false end
	local e = store[tonumber(id) or id]
	if not e then return false end
	-- simples: a frase traduzida e, embaixo, de que língua (palavra que o
	-- dicionário não conhece fica cinza na frase)
	local sentence, unknown, exact
	if e.l == "pt" then
		sentence = LG.Meaning(e.m, e.l)
	else
		sentence, _, unknown, exact = LG.Gloss(e.m, e.l)
		if unknown and not e.noted then
			e.noted = true
			pcall(LG.NoteUnknown, e.l, unknown)
		end
	end
	sentence = sentence:gsub("^%l", string.upper)
	LG.TipAtCursor(owner)
	GameTooltip:SetText(sentence, 1, 1, 1, 1, true)
	GameTooltip:AddLine(string.format(exact and L.LG_TIP_FROM2 or L.LG_TIP_FROM, L[NAMES[e.l]]), 0.5, 0.62, 0.8)
	GameTooltip:Show()
	return true
end
function LG.Store() return store end

------------------------------------------------------------------------
-- Língua do que você escreve: botão na caixa de digitar (Nada · EN · ES · PT)
-- As frases prontas (IdiomasDados) servem de tradução certa quando o texto
-- é uma delas.
------------------------------------------------------------------------

local function PLang() return (NS.db and NS.db.chat and NS.db.chat.phraseLang) or "en" end
LG.PLang = PLang
local LANG_LABEL = { off = "LG_OFF", en = "LG_EN", es = "LG_ES", pt = "LG_PT" }
local LANG_SHORT = { off = "—", en = "EN", es = "ES", pt = "PT" }
function LG.PhraseText(p, lang) return (lang or PLang()) == "es" and p[4] or p[3] end

-- abre a caixa do chat com o texto (no canal que estava: grupo, dizer...)
function LG.Send(text)
	local U = rawget(_G, "ChatFrameUtil")
	if U and U.OpenChat and pcall(U.OpenChat, text) then return true end
	local open = rawget(_G, "ChatFrame_OpenChat")
	if open and pcall(open, text) then return true end
	return false
end

-- o botão da língua dentro da caixa de digitar do chat (abre no "apertar":
-- a caixa some quando perde o foco, e o clique viria tarde)
local buttons = {}
function LG.PaintButtons()
	local on = NS.db and NS.db.chat and NS.db.chat.phrases
	for _, b in ipairs(buttons) do
		local l = PLang()
		b.text:SetText(LANG_SHORT[l] or l:upper())
		local c = l == "off" and C.muted or C.gold
		b.text:SetTextColor(c[1], c[2], c[3])
		b:SetShown(on and true or false)
	end
	for eb in pairs(previews) do pcall(LG.UpdatePreview, eb) end
end
function LG.HookEditBoxes()
	local list = {}
	if type(rawget(_G, "CHAT_FRAMES")) == "table" then
		for _, n in ipairs(CHAT_FRAMES) do list[#list + 1] = _G[n .. "EditBox"] end
	end
	if #list == 0 then list[1] = rawget(_G, "ChatFrame1EditBox") end
	for _, eb in ipairs(list) do
		if eb and not eb.bugPhrases then
			local b = CreateFrame("Button", nil, eb)
			b:SetSize(26, 18)
			b:SetPoint("RIGHT", eb, "RIGHT", -8, 0)
			b:SetFrameLevel((eb:GetFrameLevel() or 1) + 5)
			UI.Box(b, C.dim, { 0.08, 0.07, 0.05, 0.95 })
			b.text = UI.Label(b, "EN", "GameFontNormalSmall", C.gold)
			b.text:SetPoint("CENTER", 0, 0)
			b:SetScript("OnMouseDown", function(self) LG.TogglePicker(self) end)
			b:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_TOP")
				GameTooltip:SetText(L.LG_PICK, 1, 0.82, 0.2)
				GameTooltip:AddLine(L.LG_BTN_TT, 0.9, 0.9, 0.9, true)
				GameTooltip:Show()
			end)
			b:SetScript("OnLeave", function() GameTooltip:Hide() end)
			eb.bugPhrases = b
			buttons[#buttons + 1] = b
			LG.HookPreview(eb)
		end
	end
	LG.PaintButtons()
end

------------------------------------------------------------------------
-- Você digita em português: prévia em inglês/espanhol acima da caixa,
-- com "Usar" para trocar o texto. Ordem: frase pronta igual (tradução feita
-- à mão) > expressões > palavra por palavra (desconhecidas ficam em cinza).
------------------------------------------------------------------------
local PT2 = { en = Parse(LD.PT_EN2), es = Parse(LD.PT_ES2) }
local PT1 = { en = Parse(LD.PT_EN), es = Parse(LD.PT_ES) }
local PTACC = { en = Parse(LD.PT_EN_ACC), es = Parse(LD.PT_ES_ACC) }
-- revisão com as frases do caderno (vencem as de cima)
for k, v in pairs(Parse(LD.PT_EN_FIX)) do PT1.en[k] = v end
for k, v in pairs(Parse(LD.PT_EN2_FIX)) do PT2.en[k] = v end
for k, v in pairs(Parse(LD.PT_ES2_FIX)) do PT2.es[k] = v end
for k, v in pairs(Parse(LD.PT_EN_FIX2)) do PT1.en[k] = v end
for k, v in pairs(Parse(LD.PT_EN2_FIX2)) do PT2.en[k] = v end
-- começo de pergunta: "você quer?" = "do you want?"
local PT2Q = Parse(LD.PT_EN2Q)
for k, v in pairs(Parse(LD.PT_EN2Q2)) do PT2Q[k] = v end
-- inglês: depois de "you/we/they/I" o verbo perde o -s ("you wants" -> "you want");
-- no começo da frase (ordem: "compartilha as quests") também
local EN_BASE = {}
for w in ("wants needs knows likes thinks sees plays gets does makes takes pulls kills heals goes comes waits helps uses " ..
	"invites calls says puts leaves gives follows stays runs tanks buffs loots sells buys opens closes sends brings keeps " ..
	"looks attacks summons shares tries"):gmatch("%S+") do
	EN_BASE[w] = w == "does" and "do" or w == "goes" and "go" or w == "tries" and "try" or w:sub(1, -2)
end
local EN_IMPER = { does = "do", shares = "share", gets = "get", takes = "take", makes = "make", pulls = "pull", kills = "kill",
	heals = "heal", goes = "go", comes = "come", waits = "wait", helps = "help", uses = "use", invites = "invite", calls = "call",
	says = "say", puts = "put", leaves = "leave", gives = "give", follows = "follow", stays = "stay", runs = "run",
	buffs = "buff", loots = "loot", sends = "send", brings = "bring", keeps = "keep", looks = "look", attacks = "attack",
	summons = "summon", opens = "open", closes = "close" }
-- sujeito que não é "ele/ela" (para tirar o -s)
local SUBJ_NOT3 = { eu = "i", voce = "you", vc = "you", ce = "you", tu = "you", voces = "you", vcs = "you", nos = "we",
	eles = "they", elas = "they" }
-- objeto depois do verbo: "invocar ele" = "summon him", "convidar eu" = "invite me"
local OBJ_EN = { ele = "him", ela = "her", eu = "me" }
local OBJ_VERB = { mata = 1, puxa = 1, cura = 1, chama = 1, convida = 1, espera = 1, ajuda = 1, deixa = 1, segue = 1,
	invoca = 1, ressuscita = 1, revive = 1, leva = 1, traz = 1, pega = 1, salva = 1, mate = 1, puxe = 1, chame = 1,
	quero = 1, quer = 1, vi = 1, conheco = 1, matei = 1, convidei = 1, chamei = 1, puxei = 1, curei = 1, deixei = 1, peguei = 1 }
-- "vai direto" = "go straight"; nos outros casos "direto" = "o tempo todo"
local GO_PT = { vai = 1, vou = 1, vamos = 1, va = 1, segue = 1, siga = 1, ir = 1, corre = 1, corram = 1, foi = 1, fui = 1, vem = 1 }
local DEACC = { ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["é"] = "e", ["ê"] = "e", ["í"] = "i", ["ó"] = "o",
	["ô"] = "o", ["õ"] = "o", ["ú"] = "u", ["ü"] = "u", ["ç"] = "c", ["ñ"] = "n" }
local function Norm(s)
	if not s:find("[\128-\255]") then return s:lower() end
	s = Lower(s)
	return (s:gsub("\195[\128-\191]", DEACC))
end
-- pontuação só do teclado comum (o "%p" pode pegar bytes das letras com acento)
local PUNCT = "[%!%\"#%$%%&'%(%)%*%+,%-%./:;<=>%?@%[\\%]%^_`{|}~]"
LG.PUNCT = PUNCT
local function Bare(s) return (Norm(s):gsub(PUNCT, ""):gsub("[ \t\r\n]+", " "):gsub("^ ", ""):gsub(" $", "")) end
-- a palavra existe em português? (dicionários à mão e o grande; sem acento)
function LG.IsPTWord(w)
	local n = Norm(w or "")
	if n == "" then return false end
	if PT1.en[n] or PT1.es[n] or PTACC.en[w] or MARK.pt[w] then return true end
	return Big("pt_en", n) ~= nil or (LG.SlangVerb and LG.SlangVerb("en", n) ~= nil)
		or (LG.PluralVerb and LG.PluralVerb("en", n) ~= nil)
end

-- o texto é uma das frases prontas? (sem ligar para acento e pontuação)
local function PhraseFor(text, lang)
	local n = Bare(text)
	if n == "" then return nil end
	for _, p in ipairs(LD.PHRASES or {}) do
		if Bare(p[2]) == n then return lang == "es" and p[4] or p[3] end
	end
	return nil
end

-- risada em português, de qualquer tamanho: kkk, kkkkkkkk, kkkj, rsrs,
-- ksksks, huehue -> "lol" / "jaja"
local LAUGH = { en = "lol", es = "jaja" }
local ACC_UP = { ["á"] = "Á", ["é"] = "É", ["í"] = "Í", ["ó"] = "Ó", ["ú"] = "Ú", ["ñ"] = "Ñ" }
-- quem é o sujeito (para o verbo do dicionário grande)
local YOU_PT = { voce = 1, vc = 1, ce = 1, tu = 1 }
local SUBJ_PT = { eu = 1, nos = 1, voce = 1, vc = 1, ce = 1, tu = 1, voces = 1, vcs = 1, ele = 1, ela = 1, eles = 1, elas = 1 }
local PRON_OUT = { i = 1, we = 1, you = 1, they = 1, he = 1, she = 1 }
-- verbo inglês que pede "to" antes do próximo ("want to go")
local TO_BEFORE = { want = 1, wants = 1, wanted = 1, need = 1, needs = 1, needed = 1, like = 1, likes = 1, liked = 1, try = 1,
	tries = 1, tried = 1, going = 1, forgot = 1, started = 1, learned = 1, decided = 1, hope = 1, plan = 1, love = 1, hate = 1,
	hard = 1, easy = 1 }
-- "tem" no começo antes destas = "there's" ("tem um boss lá trás")
local THERE_PT = { um = 1, uma = 1, uns = 1, umas = 1, algum = 1, alguma = 1, alguns = 1, algumas = 1, muito = 1, muita = 1,
	muitos = 1, muitas = 1, mais = 1, boss = 1, mob = 1, mobs = 1, gente = 1, ninguem = 1, outro = 1, outra = 1, dois = 1, duas = 1 }
local IR_A = { vamos = 1, voy = 1, vas = 1, va = 1, van = 1, vais = 1, iba = 1, ibas = 1, ibamos = 1 }
-- adjetivos que em inglês vêm antes do nome
local PT_ADJ = {}
for w in ("novo nova novos novas velho velha velhos velhas bom boa bons boas ruim ruins grande grandes pequeno pequena pequenos " ..
	"pequenas bonito bonita bonitos bonitas lindo linda lindos lindas forte fortes fraco fraca fracos fracas rapido rapida lento " ..
	"lenta raro rara raros raras epico epica epicos epicas lendario lendaria azul azuis vermelho vermelha verde verdes preto preta " ..
	"branco branca dourado dourada cheio cheia vazio vazia melhor pior facil dificil barato barata otimo otima incrivel"):gmatch("[^ \t\r\n]+") do
	PT_ADJ[w] = 1
end
local NO_SWAP = {}
for w in ("o a os as um uma uns umas meu minha meus minhas seu sua seus suas teu tua nosso nossa esse essa este esta isso isto " ..
	"muito muita mais menos tao bem e ou mas que de do da dos das no na nos nas em com para pra por ser estar ta fica ficou sou " ..
	"somos sao foi era eh tem ter nao ja so mto mt eu voce vc ele ela nos eles elas gente quem qual mesmo"):gmatch("[^ \t\r\n]+") do
	NO_SWAP[w] = 1
end
function LG.IsLaugh(w)
	w = Norm(w or "")
	if #w < 2 then return false end
	if w:match("^k+j*$") and w:find("kk") then return true end -- kk, kkkkk, kkkj
	if w:match("^[ks]+$") and w:find("ks") and #w >= 4 then return true end -- ksks, ksksks
	if w:match("^r[rs]+$") and w:find("rs") then return true end -- rs, rsrs, rsrsrs
	if w:match("^h[hue]+$") and w:find("hue") then return true end -- huehue, huehuehue
	return false
end

-- Verbos que o dicionário grande não tem
-- 1) "eles/vocês" no passado e no imperfeito ("terminaram", "morreram",
--    "fizeram", "jogavam"): parte da forma "ele" (terminou) e põe no plural
local PAST_PL_IRR = { fizeram = "fez", vieram = "veio", tiveram = "teve", disseram = "disse", puseram = "pos",
	quiseram = "quis", puderam = "pode", trouxeram = "trouxe", deram = "deu", estiveram = "esteve", souberam = "soube",
	houveram = "houve", foram = "foi", viram = "viu" }
local ES_PL_IRR = { hizo = "hicieron", vino = "vinieron", tuvo = "tuvieron", dijo = "dijeron", puso = "pusieron",
	quiso = "quisieron", pudo = "pudieron", trajo = "trajeron", dio = "dieron", estuvo = "estuvieron", supo = "supieron",
	hubo = "hubo", fue = "fueron", vio = "vieron", ["fue a"] = "fueron a" }
local EN_PL = { was = "were", is = "are", has = "have", does = "do" }
local ES_SKIP = { se = 1, me = 1, te = 1, lo = 1, la = 1, le = 1, nos = 1, les = 1, los = 1, las = 1, no = 1 }
local O_ACC, IO_ACC = "\195\179", "i\195\179" -- "ó", "ió"
local function PluralES(w, past)
	if ES_PL_IRR[w] then return ES_PL_IRR[w] end
	if past then
		if w:sub(-#IO_ACC) == IO_ACC then return w:sub(1, -#IO_ACC - 1) .. "ieron" end
		if w:sub(-#O_ACC) == O_ACC then return w:sub(1, -#O_ACC - 1) .. "aron" end
		return nil
	end
	return w .. "n" -- terminaba -> terminaban, terminaría -> terminarían
end
-- direto (a forma "ele" é outra coisa: "partiu" = "bora")
local PL_DIRECT = { partiram = { en = "left", es = "se fueron" }, sairam = { en = "left", es = "salieron" } }
local function PluralVerb(lang, nk)
	if PL_DIRECT[nk] then return PL_DIRECT[nk][lang] end
	local sg, past = PAST_PL_IRR[nk], true
	if not sg then
		local stem = nk:match("^(..+)aram$")
		if stem then sg = stem .. "ou" end
		stem = not sg and nk:match("^(..+)eram$")
		if stem then sg = stem .. "eu" end
		stem = not sg and nk:match("^(..+)iram$")
		if stem then sg = stem .. "iu" end
		if not sg then
			past = false
			stem = nk:match("^(..+)avam$")
			if stem then sg = stem .. "ava" end
			stem = not sg and nk:match("^(..+r)iam$") -- terminariam
			if stem then sg = stem .. "ia" end
			stem = not sg and nk:match("^(..+)iam$") -- comiam
			if stem then sg = stem .. "ia" end
		end
	end
	if not sg then return nil end
	local g = Big("pt_" .. lang, sg)
	if not g then return nil end
	g = First(g)
	if lang == "en" then
		-- (o dicionário às vezes traz "I finished": tira o pronome)
		g = g:gsub("^[Ii] ", ""):gsub("^he ", ""):gsub("^she ", "")
		local w1, rest = g:match("^(%S+)(.*)$")
		if w1 and EN_PL[w1] then g = EN_PL[w1] .. rest end
		return g
	end
	-- espanhol: o verbo é a primeira palavra que não é pronome ("se fue")
	local words = {}
	for w in g:gmatch("%S+") do words[#words + 1] = w end
	for i, w in ipairs(words) do
		if not ES_SKIP[w] then
			local pl = PluralES(w, past)
			if not pl then return nil end
			words[i] = pl
			return table.concat(words, " ")
		end
	end
	return nil
end
LG.PluralVerb = PluralVerb

-- 2) verbos de jogador vindos do inglês: upar, dropar, farmar, tankar...
-- forma do português -> qual forma (inf, eu, ele, nós, eles, passado, -ndo, particípio, imperfeito)
local SLANG = {
	up = { en = { "level up", "levels up", "leveled up", "leveling up" }, es = { "sub", "ir", " de nivel" } },
	drop = { en = { "drop", "drops", "dropped", "dropping" }, es = { "drope", "ear" } },
	farm = { en = { "farm", "farms", "farmed", "farming" }, es = { "farme", "ear" } },
	tank = { en = { "tank", "tanks", "tanked", "tanking" }, es = { "tanque", "ear" } },
	tanc = "tank",
	pull = { en = { "pull", "pulls", "pulled", "pulling" }, es = { "pulle", "ear" } },
	buff = { en = { "buff", "buffs", "buffed", "buffing" }, es = { "bufe", "ear" } },
	nerf = { en = { "nerf", "nerfs", "nerfed", "nerfing" }, es = { "nerfe", "ear" } },
	loot = { en = { "loot", "loots", "looted", "looting" }, es = { "loote", "ear" } },
	kit = { en = { "kite", "kites", "kited", "kiting" }, es = { "kite", "ear" } },
}
-- fim do português -> { forma inglesa (1 base, 2 ele, 3 passado, 4 -ing), forma espanhola }
local SLANG_END = {
	ar = { 1, "inf" }, o = { 1, "yo" }, a = { 2, "el" }, amos = { 1, "nos" }, am = { 1, "ellos" }, ei = { 3, "pret1" },
	ou = { 3, "pret3" }, aram = { 3, "pret3pl" }, ando = { 4, "ger" }, ado = { 3, "part" }, ava = { 3, "imp" },
	avam = { 3, "impl" }, e = { 1, "subj" },
}
local ES_EAR = { tu = "as", inf = "ar", yo = "o", el = "a", nos = "amos", ellos = "an", pret1 = "\195\169", pret3 = "\195\179",
	pret3pl = "aron", ger = "ando", part = "ado", imp = "aba", impl = "aban", subj = "e" }
local ES_IR = { tu = "es", inf = "ir", yo = "o", el = "e", nos = "imos", ellos = "en", pret1 = "\195\173", pret3 = "i\195\179",
	pret3pl = "ieron", ger = "iendo", part = "ido", imp = "\195\173a", impl = "\195\173an", subj = "a" }
local function SlangVerb(lang, nk, prevNorm)
	for stem, d in pairs(SLANG) do
		if nk:sub(1, #stem) == stem then
			local ending = nk:sub(#stem + 1)
			-- "upp", "dropp" (letra dobrada: "droppou")
			if ending:sub(1, 1) == stem:sub(-1) then ending = ending:sub(2) end
			local slot = SLANG_END[ending]
			if type(d) == "string" then d = SLANG[d] end
			if slot then
				if lang == "en" then
					local i = slot[1]
					-- "você upa" = "you level up" (não "levels up")
					if i == 2 and prevNorm and (YOU_PT[prevNorm] or prevNorm == "eu" or prevNorm == "nos") then i = 1 end
					return d.en[i]
				end
				local es = d.es
				local tbl = es[2] == "ir" and ES_IR or ES_EAR
				local form = slot[2]
				-- "você upa" = "tú subes"
				if form == "el" and prevNorm and YOU_PT[prevNorm] then form = "tu" end
				return es[1] .. tbl[form] .. (es[3] or "")
			end
		end
	end
	return nil
end
LG.SlangVerb = SlangVerb

-- devolve: texto para mandar, texto da prévia (desconhecidas em cinza),
local PT_DET_N = { o = 1, a = 1, os = 1, as = 1, um = 1, uma = 1, meu = 1, minha = 1, seu = 1, sua = 1, teu = 1, tua = 1,
	este = 1, esta = 1, esse = 1, essa = 1, aquele = 1, aquela = 1, no = 1, na = 1, ["do"] = 1, da = 1, ao = 1, pro = 1, pra = 1, pelo = 1, pela = 1, cada = 1 }
local PT_WOW_GEAR = {
	bolsa = { en = "bag", es = "bolsa" },
	capa = { en = "cloak", es = "capa" },
	anel = { en = "ring", es = "anillo" },
	cajado = { en = "staff", es = "bastón" },
	varinha = { en = "wand", es = "varita" },
	adaga = { en = "dagger", es = "daga" },
	maca = { en = "mace", es = "maza" },
	escudo = { en = "shield", es = "escudo" },
	peito = { en = "chest", es = "pecho" },
	ombro = { en = "shoulder", es = "hombro" },
	luva = { en = "gloves", es = "guantes" },
	luvas = { en = "gloves", es = "guantes" },
	banco = { en = "bank", es = "banco" },
}
local PT_AUX_NO = { e = 1, eh = 1, esta = 1, ta = 1, estao = 1, tao = 1, estou = 1, to = 1, sou = 1, somos = 1, sao = 1,
	era = 1, estava = 1, foi = 1, foram = 1, vai = 1, vou = 1, vamos = 1, vao = 1, posso = 1, pode = 1, podemos = 1, podem = 1,
	consigo = 1, consegue = 1, conseguimos = 1, conseguem = 1, quer = 1, quero = 1 }
local function ContextSensePT(toks, i, nk, lang, g)
	if PT_WOW_GEAR[nk] then return PT_WOW_GEAR[nk][lang] end
	local pv = toks[i - 1]
	local pn = pv and not pv.link and Norm(pv.core) or nil
	local nx = toks[i + 1]
	local nn = nx and not nx.link and Norm(nx.core) or nil
	if nk == "conta" then
		if pn and PT_DET_N[pn] then return lang == "es" and "cuenta" or "account" end
		if pn and SUBJ_PT[pn] then return lang == "es" and "cuenta" or "counts" end
	elseif nk == "cara" then
		if pn == "muito" or pn == "tao" or pn == "ta" or pn == "esta" or pn == "e" then
			return lang == "es" and "cara" or "expensive"
		elseif pn == "na" or pn == "da" or pn == "minha" or pn == "sua" or pn == "tua" then
			return lang == "es" and "cara" or "face"
		elseif i == 1 or (pn and (pn == "esse" or pn == "aquele" or pn == "o" or pn == "meu")) then
			return lang == "es" and "tío" or "dude"
		end
	elseif nk == "caminho" then
		if pn and PT_DET_N[pn] then return lang == "es" and "camino" or "way" end
		if pn == "eu" then return lang == "es" and "camino" or "walk" end
	elseif nk == "passo" then
		if pn and PT_DET_N[pn] then return lang == "es" and "paso" or "step" end
		if pn == "eu" or pn == "nao" then return lang == "es" and "paso" or "pass" end
	end
	if lang == "en" and nk == "direto" and i > 1 and pn and not GO_PT[pn] and not PT_DET_N[pn] and pn ~= "em" then
		return "all the time"
	end
	-- "terminamos por aqui então?" = "... then?"
	if lang == "en" and nk == "entao" and i > 1 and (i == #toks or toks[i].trail:find("[%?!%.]")) then return "then" end
	-- "deixamos um boss pra trás, não?" = "..., right?"
	local tk = toks[i]
	if lang == "en" and nk == "nao" and i == #toks and i > 1 and tk.trail:find("?", 1, true) and pn
		and not ({ ou = 1, pq = 1, porque = 1, por = 1, que = 1, e = 1, mas = 1, se = 1, ainda = 1, tambem = 1 })[pn] then
		return "right"
	end
	-- "você não puxa" -> "you don't pull" (em inglês, antes de verbo comum)
	if lang == "en" and nk == "nao" and pn and SUBJ_PT[pn] and nn and not PT_AUX_NO[nn] then
		return (pn == "ele" or pn == "ela") and "doesn't" or "don't"
	end
	return g
end

-- quantas palavras conhecidas, se veio de frase pronta
-- nomes que nunca se traduzem no que você escreve: o seu, os do grupo, os da guilda e o
-- da Engenhoca ("Tio Ed" não vira "uncle Ed")
local namesAt, namesList = -100, {}
local function KnownNames()
	local now = GetTime and GetTime() or 0
	if now - namesAt < 30 then return namesList end
	namesAt = now
	local seen, list = {}, {}
	local function Add(n)
		if type(n) ~= "string" or not Plain(n) then return end
		n = n:gsub("%-.*$", "")
		if #n >= 3 and not seen[n:lower()] then seen[n:lower()] = true; list[#list + 1] = n end
	end
	Add("Engenhoca")
	if UnitName then pcall(function() Add((UnitName("player"))) end) end
	if GetNumGroupMembers and UnitName then
		pcall(function()
			local raid = IsInRaid and IsInRaid()
			for k = 1, GetNumGroupMembers() do Add((UnitName((raid and "raid" or "party") .. k))) end
		end)
	end
	if IsInGuild and GetNumGuildMembers and GetGuildRosterInfo then
		pcall(function()
			if not IsInGuild() then return end
			for k = 1, math.min(GetNumGuildMembers() or 0, 500) do Add((GetGuildRosterInfo(k))) end
		end)
	end
	-- (o mais comprido primeiro: "Tio Ed" antes de "Tio")
	table.sort(list, function(a, b) return #a > #b end)
	namesList = list
	return list
end
LG.KnownNames = KnownNames
local function NamePattern(n)
	return "%f[%w\128-\255]" .. n:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("%a", function(c)
		return "[" .. c:lower() .. c:upper() .. "]"
	end) .. "%f[^%w\128-\255]"
end

------------------------------------------------------------------------
-- Português -> inglês por gramática (o que você escreve, com o alvo EN)
--   1) trecho inteiro na memória (LD.PE_TM, traduzido à mão)
--   2) entende a frase: sujeito, verbo (tempo e pessoa), negação, pergunta,
--      nomes com artigo/adjetivo/"de", e monta a frase do jeito inglês
--   Palavra que ninguém conhece fica como foi escrita (cinza na prévia).
------------------------------------------------------------------------
-- (dentro de uma função: o arquivo já está perto do limite de 200 locais do Lua)
local function BuildPTEN()
local E = {}
LG.PTEN = E
local function Set(s) local t = {} for w in s:gmatch("%S+") do t[w] = true end return t end
local VOWEL_SOUND = "^[aeiouAEIOU]"

-- palavra escrita -> palavras por extenso ("vc" -> voce; "pro" -> para o; "é" -> eh)
function E.Expand(w)
	local low = Lower(w)
	local a = E.acc[low]
	if a then return a end
	local n = Norm(w)
	-- letra repetida de quem alonga: "boraaaa", "simmm", "naooo"
	if not E.slang[n] and n:find("(%a)%1%1") and not LG.IsLaugh(n) then
		local one = n:gsub("(%a)%1%1+", "%1")
		if E.slang[one] or E.Known(one) then n = one end
	end
	if E.slang[n] then return E.slang[n] end
	if E.fixing and #n >= 5 and not E.Known(n) and not E.VA(n) and not E.Noun(n) and not E.Adj(n) and not PT1.en[n] and not Big("pt_en", n) and not Big("en_pt", n) and not DICT.en[n]
		and not Big("pt_en", (n:gsub("s$", ""))) and not (w:find("^%u%l") and not w:find("%u", 2)) then
		local fix = E.Typo(n)
		if fix then return E.slang[fix] or fix end
	end
	return n
end
function E.Key(s)
	local t = {}
	for w in s:gmatch("[^ \t]+") do t[#t + 1] = E.Expand(w) end
	return table.concat(t, " ")
end
-- chave da memória: sem diferença entre "e"/"é", "da"/"dá", "nos"/"nós"
function E.Canon(s)
	s = " " .. s .. " "
	s = s:gsub(" eh ", " e "):gsub(" dah ", " de a "):gsub(" nohs ", " nos "):gsub(" eh ", " e "):gsub(" hah ", " a ")
	return (s:gsub("^ ", ""):gsub(" $", ""))
end
function E.Known(n)
	return E.N[n] or E.A[n] or E.V[n] or E.W[n] or E.M[n] and true or nil
end

local function Entry(v)
	local en, fl = v:match("^(.-)|(.*)$")
	local t = { en = en or v }
	if fl then
		for f in fl:gmatch("[^,]+") do
			if f:sub(1, 1) == ">" then t.prep = f:sub(2)
			elseif f:sub(1, 2) == "c:" then t.c = f:sub(3)
			else t[f] = true end
		end
	end
	return t
end
local function AddM(key, cat, v)
	local w = {}
	for x in key:gmatch("%S+") do w[#w + 1] = x end
	if #w == 0 then return end
	local l = E.M[w[1]]
	if not l then l = {}; E.M[w[1]] = l end
	l[#l + 1] = { w = w, c = cat, v = v }
	E.MW[key] = true
end

function E.Load()
	if E.ready then return end
	E.ready = true
	E.N, E.A, E.V, E.VX, E.M, E.W, E.TM, E.TMQ, E.F, E.EN, E.cache = {}, {}, {}, {}, {}, {}, {}, {}, {}, {}, {}
	E.slang, E.acc, E.MW = {}, {}, {}
	for k, v in pairs(Parse(LD.PE_SLANG)) do E.slang[Norm(k)] = v end
	for k, v in pairs(Parse(LD.PE_ACC)) do E.acc[k] = v end
	for k, v in pairs(Parse(LD.PE_N)) do
		local e = Entry(v)
		if k:find(" ") then AddM(E.Key(k), "n", e) else E.N[k] = e end
	end
	for k, v in pairs(Parse(LD.PE_PLACE)) do
		local e = { en = v, z = true, l = true, place = true }
		if k:find(" ") then AddM(E.Key(k), "n", e) else E.N[k] = e end
	end
	for k, v in pairs(Parse(LD.PE_A)) do E.A[k] = v end
	for k, v in pairs(Parse(LD.PE_ADV)) do AddM(E.Key(k), "adv", v) end
	for k, v in pairs(Parse(LD.PE_INT)) do AddM(E.Key(k), "int", v) end
	for k, v in pairs(Parse(LD.PE_VOC)) do AddM(E.Key(k), "voc", v) end
	for k, v in pairs(Parse(LD.PE_CONJ)) do AddM(E.Key(k), "conj", Entry(v)) end
	for k, v in pairs(Parse(LD.PE_PREP)) do AddM(E.Key(k), "prep", v) end
	for k, v in pairs(Parse(LD.PE_MID)) do AddM(E.Key(k), "mid", v) end
	for k, v in pairs(Parse(LD.PE_V)) do
		if not k:find(" ") then E.V[k] = Entry(v) end
	end
	local function AddVX(k, v)
		local l, rest = k:match("^(%S+) (.+)$")
		if not l then return end
		local w = {}
		for x in E.Key(rest):gmatch("%S+") do w[#w + 1] = x end
		E.VX[l] = E.VX[l] or {}
		table.insert(E.VX[l], { w = w, v = Entry(v) })
	end
	for k, v in pairs(Parse(LD.PE_V)) do AddVX(k, v) end
	for k, v in pairs(Parse(LD.PE_VX)) do if k:find(" ") then AddVX(k, v) else E.V[k] = Entry(v) end end
	local function Long(a, b) return #a.w > #b.w end
	for _, l in pairs(E.M) do table.sort(l, Long) end
	for _, l in pairs(E.VX) do table.sort(l, Long) end
	for k, v in pairs(Parse(LD.PE_TM)) do
		local q = k:sub(-1) == "?"
		local key = E.Canon(E.Key((q and k:sub(1, -2) or k)))
		if q then E.TMQ[key] = v else E.TM[key] = v end
	end
	-- formas irregulares: forma -> { verbo, tempo, pessoa }
	local PERS = { 1, 3, 4, 6 }
	for row in LD.PE_IRR:gmatch("[^;\n]+") do
		local l, t, f = row:match("^%s*(%S+) (%S+) (%S+)")
		if l then
			local i = 0
			for x in f:gmatch("[^,]+") do
				i = i + 1
				if x ~= "-" and x:sub(-1) ~= "~" then
					E.F[x] = E.F[x] or {}
					table.insert(E.F[x], { l = l, t = t, p = (t == "ger" or t == "pp" or t == "inf") and 0 or PERS[i], irr = true })
				end
			end
		end
	end
	for x, d in pairs({ tens = "ter", tais = "estar", vais = "ir", queres = "querer", es = "ser", vens = "vir", fazes = "fazer", podes = "poder", sabes = "saber" }) do
		E.F[x] = { { l = d, t = "pres", p = 2 } }
	end
	for w in LD.PE_KEEP:gmatch("%S+") do if not E.N[w] then E.N[w] = { en = w, m = true, keep = true } end end
	E.N.noen = { en = "no", z = true, m = true }
	E.F.ir = { { l = "ir", t = "inf", p = 0 } }
	E.F.parav = { { l = "parar", t = "pres", p = 3 } }
	for row in LD.PE_ENV:gmatch("[^;\n]+") do
		local b, p, pp = row:match("^%s*(%S+) (%S+) (%S+)")
		if b then E.EN[b] = { p, pp } end
	end
	for _, k in ipairs({ "PE_SLANG", "PE_ACC", "PE_N", "PE_PLACE", "PE_A", "PE_ADV", "PE_INT", "PE_VOC", "PE_CONJ", "PE_PREP", "PE_MID", "PE_V", "PE_VX", "PE_TM", "PE_IRR", "PE_ENV", "PE_KEEP" }) do LD[k] = nil end
end

------------------------------------------------------------------------
-- inglês: formas do verbo, plural, artigo
------------------------------------------------------------------------
-- (a primeira palavra conjuga; o resto acompanha: "turn in" -> "turned in")
function E.Form(en, f)
	local w, rest = en:match("^([%a%-]+)(.*)$")
	if not w then return en end
	if f == "base" then return en end
	if w == "really" then return "really" .. " " .. E.Form(rest:sub(2), f) end
	if w == "be" then return (f == "ing" and "being" or f == "pp" and "been" or f == "s" and "is" or f == "past" and "was" or "be") .. rest end
	if f == "s" then
		if w == "have" then w = "has"
		elseif w:find("[sxz]$") or w:find("[cs]h$") or w:find("[^aeiou]o$") then w = w .. "es"
		elseif w:find("[^aeiou]y$") then w = w:sub(1, -2) .. "ies"
		else w = w .. "s" end
		return w .. rest
	end
	local ir = E.EN[w]
	if f == "past" and ir then return ir[1] .. rest end
	if f == "pp" and ir then return ir[2] .. rest end
	local dbl = (w:find("^[^aeiou]*[aeiou][^aeiouwxyh]$") or w == "equip" or w == "reset" or w == "forget" or w == "relog" or w == "forbid" or w == "unequip")
		and w ~= "loot" and (w .. w:sub(-1)) or w
	if f == "ing" then
		if w:find("ie$") then return w:sub(1, -3) .. "ying" .. rest end
		if w:find("[^eoy]e$") then return w:sub(1, -2) .. "ing" .. rest end
		return dbl .. "ing" .. rest
	end
	if w:find("e$") then return w .. "d" .. rest end
	if w:find("[^aeiou]y$") then return w:sub(1, -2) .. "ied" .. rest end
	return dbl .. "ed" .. rest
end
local PL_EN = { man = "men", woman = "women", child = "children", foot = "feet", tooth = "teeth", person = "people", wolf = "wolves", elf = "elves",
	dwarf = "dwarves", staff = "staves", knife = "knives", life = "lives", mouse = "mice", fish = "fish", ["night elf"] = "night elves", DPS = "DPS",
	undead = "undead", sheep = "sheep", MS = "MS", OS = "OS", BR = "BRs", person = "people", thief = "thieves", wife = "wives", half = "halves", spy = "spies", stuff = "stuff", Horde = "Horde", Alliance = "Alliance" }
function E.Plural(s)
	local head, tail = s:match("^(.-)( of .+)$")
	head = head or s
	local pre, w = head:match("^(.*[ %-])(%S+)$")
	pre, w = pre or "", w or head
	if PL_EN[w] then w = PL_EN[w]
	elseif w:find("[sxz]$") or w:find("[cs]h$") then w = w .. "es"
	elseif w:find("[^aeiou]y$") then w = w:sub(1, -2) .. "ies"
	else w = w .. "s" end
	return pre .. w .. (tail or "")
end

------------------------------------------------------------------------
-- português: nome, adjetivo, verbo
------------------------------------------------------------------------
-- plural -> singulares possíveis
local function Singulars(n)
	local t = {}
	if n:sub(-1) ~= "s" then return t end
	if n:find("oes$") or n:find("aes$") then t[#t + 1] = n:sub(1, -4) .. "ao" end
	if n:find("ais$") then t[#t + 1] = n:sub(1, -3) .. "l" end
	if n:find("eis$") then t[#t + 1] = n:sub(1, -3) .. "l"; t[#t + 1] = n:sub(1, -4) .. "il" end
	if n:find("ois$") then t[#t + 1] = n:sub(1, -3) .. "l" end
	if n:find("is$") then t[#t + 1] = n:sub(1, -2) .. "l" end
	if n:find("ns$") then t[#t + 1] = n:sub(1, -3) .. "m" end
	t[#t + 1] = n:sub(1, -2)
	if n:find("es$") then t[#t + 1] = n:sub(1, -3) end
	return t
end
-- nome: { en, marcas }, plural?
function E.Noun(n)
	local e = E.N[n]
	if e then return e, false end
	for _, s in ipairs(Singulars(n)) do
		if E.N[s] then return E.N[s], true end
	end
	return nil
end
function E.Adj(n)
	local function Try(x)
		if E.A[x] then return E.A[x] end
		if x:find("a$") and E.A[x:sub(1, -2) .. "o"] then return E.A[x:sub(1, -2) .. "o"] end
		if x:find("a$") and E.A[x:sub(1, -2)] then return E.A[x:sub(1, -2)] end
		if x:find("ona$") and E.A[x:sub(1, -4) .. "ao"] then return E.A[x:sub(1, -4) .. "ao"] end
		return nil
	end
	local a = Try(n)
	if a then return a, false end
	for _, s in ipairs(Singulars(n)) do
		a = Try(s)
		if a then return a, true end
	end
	return nil
end
-- terminações regulares: fim -> { infinitivo, tempo, pessoa }
local ENDS = {}
do
	local function Add(cls, t, list)
		local P6 = { 1, 2, 3, 4, 6 }
		local i = 0
		for x in list:gmatch("[^,]+") do
			i = i + 1
			if x ~= "-" then
				ENDS[x] = ENDS[x] or {}
				table.insert(ENDS[x], { cls, t, P6[i] })
			end
		end
	end
	Add("ar", "pres", "o,as,a,amos,am"); Add("er", "pres", "o,es,e,emos,em"); Add("ir", "pres", "o,es,e,imos,em")
	Add("ar", "pret", "ei,aste,ou,amos,aram"); Add("er", "pret", "i,este,eu,emos,eram"); Add("ir", "pret", "i,iste,iu,imos,iram")
	Add("ar", "impf", "ava,avas,ava,avamos,avam"); Add("er", "impf", "ia,ias,ia,iamos,iam"); Add("ir", "impf", "ia,ias,ia,iamos,iam")
	Add("ar", "subj", "e,es,e,emos,em"); Add("er", "subj", "a,as,a,amos,am"); Add("ir", "subj", "a,as,a,amos,am")
	Add("ar", "isubj", "asse,asses,asse,assemos,assem"); Add("er", "isubj", "esse,esses,esse,essemos,essem"); Add("ir", "isubj", "isse,isses,isse,issemos,issem")
	for _, c in ipairs({ "ar", "er", "ir" }) do
		Add(c, "fut", (c .. "ei," .. c .. "as," .. c .. "a," .. c .. "emos," .. c .. "ao"))
		Add(c, "cond", (c .. "ia," .. c .. "ias," .. c .. "ia," .. c .. "iamos," .. c .. "iam"))
		Add(c, "fsub", ("-," .. c .. "es,-," .. c .. "mos," .. c .. "em"))
		ENDS[c] = ENDS[c] or {}
		table.insert(ENDS[c], 1, { c, "inf", 0 })
	end
	ENDS.ando = { { "ar", "ger", 0 } }; ENDS.endo = { { "er", "ger", 0 } }; ENDS.indo = { { "ir", "ger", 0 } }
	for _, x in ipairs({ "o", "a", "os", "as" }) do
		ENDS["ad" .. x] = { { "ar", "pp", 0 } }
		ENDS["id" .. x] = { { "er", "pp", 0 }, { "ir", "pp", 0 } }
	end
end
local NOTV = Set("nada cara caras nova novas sobre entre como para contra uma num caso tipo desde pelo pela certo certa perto livre tanto muito muita cada mesmo mesma parte partes " ..
	"todo toda todos todas menos mais nem ate ontem hoje amanha agora aqui ali ai la isso esse essa este esta aquele aquela qual quem que onde quando porque mas se de do da no na em o a os as " ..
	"rio dia dias tia tias meia sei seis tres dois duas dez vez vezes voce voces ele ela eles elas eu nos meu minha seu sua teu tua nosso nossa algum alguma nenhum outro outra pouco pouca bem mal " ..
	"boa boas bom tarde cedo longe lado mesa sala mina fila hora horas semana metade grupo mano gente depois antes ainda sempre nunca tambem talvez quase alguem ninguem tudo so ja sim nao " ..
	"obrigado cade ate uns umas senha linha vida vidas ouro prata barra bolsa capa bota botas pedra lista nome nomes preco casa casas mundo povo turma falta~ lindo linda vivo viva meio " ..
	"sao sua direto junto juntos valente gente pau galera pena anos ano fora dentro cima baixo frente")
local function LemmaV(l)
	local v = E.V[l]
	if v then return v end
	if E.weak == nil then E.weak = {} end
	if E.weak[l] ~= nil then return E.weak[l] or nil end
	local g = not E.N[l] and not E.A[l] and Big("pt_en", l:sub(1, -2) .. "ndo") and Big("pt_en", l) or nil
	if g then
		g = First(g):gsub("^to ", "")
		if g:find("[^%a %-']") or #g > 24 then g = nil end
	end
	E.weak[l] = g and { en = g, weak = true } or false
	return E.weak[l] or nil
end
-- análises possíveis da forma (a mais provável primeiro)
function E.VA(n)
	local c = E.cache[n]
	if c ~= nil then return c or nil end
	local out = {}
	if E.F[n] then for _, f in ipairs(E.F[n]) do out[#out + 1] = f end end
	if not NOTV[n] then
		for k = math.min(7, #n - 1), 1, -1 do
			local suf = ENDS[n:sub(-k)]
			if suf then
				local stem = n:sub(1, -k - 1)
				for _, s in ipairs(suf) do
					local cands = { stem .. s[1] }
					if s[1] == "ar" then
						if stem:find("qu$") then cands[2] = stem:sub(1, -3) .. "car"
						elseif stem:find("gu$") then cands[2] = stem:sub(1, -3) .. "gar"
						elseif stem:find("ei$") then cands[2] = stem:sub(1, -2) .. "ar" end
					elseif s[1] ~= "ar" and stem:find("j$") then cands[2] = stem:sub(1, -2) .. "g" .. s[1] end
					for _, l in ipairs(cands) do
						if #l > 3 or E.V[l] then
							local v = LemmaV(l)
							if v then out[#out + 1] = { l = l, t = s[2], p = s[3], weak = v.weak } end
						end
					end
				end
			end
		end
	end
	-- (o verbo que a gente escreveu à mão vence o do dicionário grande)
	local strong = {}
	for _, a in ipairs(out) do if not a.weak then strong[#strong + 1] = a end end
	if #strong > 0 then out = strong end
	if E.cacheN and E.cacheN > 3000 then E.cache, E.cacheN = {}, 0 end
	E.cacheN = (E.cacheN or 0) + 1
	E.cache[n] = #out > 0 and out or false
	return E.cache[n] or nil
end
local function Pick(a, ...)
	if not a then return nil end
	for i = 1, select("#", ...) do
		local t = select(i, ...)
		for _, x in ipairs(a) do if x.t == t then return x end end
	end
	return nil
end
E.Pick = Pick

------------------------------------------------------------------------
-- pedaços da frase
------------------------------------------------------------------------
local DET = { o = "the", a = "the", os = "the", as = "the", um = "a", uma = "a", uns = "some", umas = "some", esse = "this", essa = "this", este = "this", esses = "these",
	essas = "these", estes = "these", estas = "these", aquele = "that", aquela = "that", aqueles = "those", aquelas = "those", meu = "my", minha = "my", meus = "my", minhas = "my",
	seu = "your", sua = "your", seus = "your", suas = "your", teu = "your", tua = "your", teus = "your", tuas = "your", nosso = "our", nossa = "our", nossos = "our", nossas = "our",
	algum = "some", alguma = "some", alguns = "some", algumas = "some", nenhum = "no", nenhuma = "no", cada = "each", qualquer = "any", qual = "which", quais = "which",
	varios = "several", varias = "several", bastante = "plenty of", bastantes = "plenty of", ambos = "both", ambas = "both", certos = "certain", certas = "certain" }
local PLDET = Set("os as uns umas esses essas estes estas aqueles aquelas meus minhas seus suas teus tuas nossos nossas alguns algumas varios varias quais bastantes ambos ambas certos certas quantos quantas tantos tantas muitos muitas poucos poucas")
local MINE = { my = "mine", your = "yours", our = "ours" }
local NUMW = { dois = "two", duas = "two", tres = "three", quatro = "four", cinco = "five", seis = "six", sete = "seven", oito = "eight", nove = "nine", dez = "ten", onze = "eleven",
	doze = "twelve", quinze = "fifteen", vinte = "twenty", trinta = "thirty", quarenta = "forty", cinquenta = "fifty", sessenta = "sixty", cem = "a hundred", mil = "a thousand" }
-- { sujeito, objeto, pessoa }
local PRON = { eu = { "I", "me", 1 }, voce = { "you", "you", 2 }, voces = { "you guys", "you guys", 5 }, ele = { "he", "him", 3 }, ela = { "she", "her", 3 }, eles = { "they", "them", 6 }, elas = { "they", "them", 6 },
	nohs = { "we", "us", 4 }, mim = { "me", "me", 1 }, ti = { "you", "you", 2 }, alguem = { "someone", "someone", 3 }, ninguem = { "nobody", "nobody", 3 }, isso = { "that", "that", 3 }, isto = { "this", "this", 3 },
	aquilo = { "that", "that", 3 }, tudo = { "everything", "everything", 3 }, nada = { "nothing", "nothing", 3 }, comigo = { "with me", "with me", 1 }, contigo = { "with you", "with you", 2 }, conosco = { "with us", "with us", 4 } }
local CLIT = { me = "me", te = "you", nos = "us", lhe = "you", se = "" }
local MIDADV = { ja = "already", so = "just", sempre = "always", nunca = "never", ainda = "still", tambem = "also", quase = "almost", mal = "barely", apenas = "only", realmente = "really", provavelmente = "probably", nem = "NEM", ate = "even", jamais = "never", logo = "" }
local CONTR = { ["I am"] = "I'm", ["you are"] = "you're", ["he is"] = "he's", ["she is"] = "she's", ["it is"] = "it's", ["we are"] = "we're", ["they are"] = "they're", ["that is"] = "that's", ["there is"] = "there's",
	["I will"] = "I'll", ["you will"] = "you'll", ["he will"] = "he'll", ["she will"] = "she'll", ["it will"] = "it'll", ["we will"] = "we'll", ["they will"] = "they'll", ["there will"] = "there'll",
	["I would"] = "I'd", ["you would"] = "you'd", ["he would"] = "he'd", ["she would"] = "she'd", ["we would"] = "we'd", ["they would"] = "they'd" }
local NEGC = { can = "can't", will = "won't", is = "isn't", are = "aren't", was = "wasn't", were = "weren't", have = "haven't", has = "hasn't", had = "hadn't", would = "wouldn't", should = "shouldn't",
	could = "couldn't", ["do"] = "don't", does = "doesn't", did = "didn't", must = "must not", might = "might not" }
-- verbo que manda no próximo: { palavras no meio, como fica }
local LINK = { precisar = "de", ter = "de que", parar = "de", acabar = "de", comecar = "a", voltar = "a", deixar = "de", gostar = "de", ajudar = "a", esquecer = "de", lembrar = "de", aprender = "a", continuar = "a", pensar = "em", chegar = "a", dar = "para de",
	combinar = "de", ensinar = "a", haver = "de", desistir = "de", tentar = "a", faltar = "", cansar = "de", terminar = "de", ficar = "de", topar = "", evitar = "", mandar = "", ir = "a", vir = "a", conseguir = "", obrigar = "a", resolver = "", decidir = "", ser = "", merecer = "", adorar = "", odiar = "", amar = "", preferir = "", querer = "", poder = "", dever = "", saber = "", costumar = "", esperar = "", planejar = "", prometer = "", estar = "a para", seguir = "", viver = "", andar = "", aceitar = "", passar = "a", acostumar = "a", demorar = "para a" }
E.V0 = { costumar = { en = "usually", h = true } }
local MAKE_OBJ = Set("grupo time guild macro portal lista mapa agua pao comida mesa biscoito raid festa dinheiro barulho")

local function EndSeg(st, i) return i > st.e end
local function Tn(st, i) local t = st.T[i]; if t and i <= st.e and i >= st.s and not t.link then return t.n end return nil end

-- expressão da lista que começa aqui (a mais comprida), nas categorias pedidas
function E.Match(st, i, cats)
	local n = Tn(st, i)
	local l = n and E.M[n]
	if not l then return nil end
	for _, m in ipairs(l) do
		if cats[m.c] then
			local ok = i + #m.w - 1 <= st.e
			for k = 2, #m.w do
				if not ok then break end
				if Tn(st, i + k - 1) ~= m.w[k] then ok = false end
			end
			if ok then return m, #m.w end
		end
	end
	return nil
end
local C_ADV, C_N, C_CONJ, C_PREP, C_MID, C_INT, C_VOC = { adv = 1 }, { n = 1 }, { conj = 1 }, { prep = 1 }, { mid = 1 }, { int = 1 }, { voc = 1 }

local INTENS = { muito = "really", muita = "really", mais = "more", menos = "less", bem = "pretty", meio = "kinda", tao = "so", super = "super", bastante = "pretty", demais = "too", mega = "super", extremamente = "extremely", totalmente = "totally", ultra = "super", pouco = "not very" }
local ER = { strong = "stronger", weak = "weaker", easy = "easier", fast = "faster", quick = "quicker", slow = "slower", big = "bigger", small = "smaller", cheap = "cheaper", high = "higher", low = "lower", old = "older", new = "newer", long = "longer",
	short = "shorter", hard = "harder", safe = "safer", late = "later", calm = "calmer", cool = "cooler", rich = "richer", light = "lighter", heavy = "heavier", smart = "smarter", close = "closer", ugly = "uglier", hot = "hotter", cold = "colder", rare = "rarer" }

local function IsAdjTok(st, i)
	local n = Tn(st, i)
	if not n then return nil end
	local a = E.Adj(n)
	if a then return a end
	if E.Noun(n) then return nil end
	local p = Pick(E.VA(n), "pp")
	if p and not p.irr or p and n ~= "visto" then
		local v = LemmaV(p.l)
		if v and v.en ~= "" then return E.Form((v.en:gsub("_", " ")), "pp"), true end
	end
	-- plural do particípio ("mortos", "abertas")
	return nil
end
E.IsAdjTok = IsAdjTok
-- [muito/mais/bem] adjetivo
function E.AdjP(st, i)
	local n = Tn(st, i)
	if not n then return nil end
	local pre, j = nil, i
	if INTENS[n] and i < st.e then
		pre, j = INTENS[n], i + 1
		if n == "muito" and Tn(st, j) == "mais" then pre, j = "way more", j + 1 end
	end
	local a, pp = IsAdjTok(st, j)
	if not a then return nil end
	j = j + 1
	if Tn(st, j) == "demais" then pre = "too"; j = j + 1
	elseif (Tn(st, j) == "para" and (Tn(st, j + 1) == "caramba" or Tn(st, j + 1) == "cacete" or Tn(st, j + 1) == "caralho" or Tn(st, j + 1) == "porra")) then
		local bad = Tn(st, j + 1) == "caralho" or Tn(st, j + 1) == "porra"
		return (pre and pre .. " " or "") .. a .. (bad and " as fuck" or " as hell"), j + 2, pp
	end
	if pre then
		if pre:find("more$") then
			a = ER[a] and (pre == "way more" and "way " or "") .. ER[a] or pre .. " " .. a
			return a, j, pp, true
		end
		if a == "better" or a == "worse" then pre = pre == "really" and "way" or pre == "pretty" and "way" or pre end
		return pre .. " " .. a, j, pp
	end
	return a, j, pp, a == "better" or a == "worse" or a == "bigger" or a == "smaller"
end

-- nome com artigo, adjetivo e "de ..."; caso "obj" para depois do verbo/preposição
-- opt: { obj, bare = "a" (nome solto ganha "a") }
function E.NP(st, i, opt, depth)
	opt = opt or {}
	depth = depth or 0
	local T, j = st.T, i
	if i > st.e or i < st.s then return nil end
	local n = Tn(st, i)
	local np = { num = 1, per = 3 }
	if (n == "mais" or n == "menos") and Tn(st, i + 1) == "de" and i + 2 <= st.e and (T[i + 2].num or NUMW[Tn(st, i + 2) or ""]) then
		local x = E.NP(st, i + 2, opt, depth)
		if x then local pre = n == "mais" and "more than " or "less than "; x.s = pre .. x.s; x.o = x.o and pre .. x.o or nil; return x end
	end
	-- expressão pronta que vale como nome
	local mm, mk = E.Match(st, i, C_MID)
	if mm and not mm.v:find("^wh") and not mm.v:find("^how") and not mm.v:find("^of ") and not mm.v:find("^for ") then
		np.s, np.j = mm.v, i + mk
		if mm.v:find("^the o") or mm.v:find("stuff$") == nil and mm.v:find("s$") and mm.v ~= "the others" then np.num = 1 end
		if mm.v == "the others" then np.num, np.per = 2, 6 end
		if mm.v == "everyone" or mm.v == "anyone else" or mm.v == "anyone here" then np.kind, np.any = "pro", mm.v:find("^any") and true or nil end
		return np
	end
	if n and PRON[n] and not (n == "nada" and false) then
		local p = PRON[n]
		np.s, np.o, np.per, np.kind, np.j, np.key = p[1], p[2], p[3], "pro", i + 1, n
		if np.per >= 4 then np.num = 2 end
		if n == "alguem" and opt.any then np.s, np.o = "anyone", "anyone" end
		if n == "ninguem" and opt.neg then np.o = "anyone" end
		if n == "nada" and opt.neg then np.o = "anything" end
		if n == "tudo" and Tn(st, i + 1) == "isso" then np.s, np.o, np.j = "all of that", "all of that", i + 2 end
		if Tn(st, np.j) == "mesmo" and np.per < 3 then np.j = np.j + 1 end
		-- "eu e o metal"
		if depth == 0 and Tn(st, np.j) == "e" and not opt.nocoord then
			local two = E.NP(st, np.j + 1, { obj = true, nocoord = true, need = Tn(st, np.j + 1) ~= nil and DET[Tn(st, np.j + 1)] ~= nil }, 1)
			if two and two.kind ~= "num" and (n == "eu" or n == "voce" or n == "ele" or n == "ela") and (n == "eu" and two.kind ~= "pro" and (E.VerbHere(st, two.j, false, true) or { p = 4 }).p ~= 3 or not E.StartsClause(st, np.j + 1, two)) then
				local a = n == "eu" and "me" or np.s
				np.s = a .. " and " .. (two.o or two.s); np.o, np.num, np.j = np.s, 2, two.j
				np.per = n == "eu" and 4 or 6
				np.kind = "n"
			end
		end
		return np
	end
	if n == "a" and Tn(st, i + 1) == "gente" then
		np.s, np.o, np.per, np.num, np.kind, np.j, np.key = "we", "us", 4, 2, "pro", i + 2, "gente"
		return np
	end
	if (n == "um" or n == "uma") and (Tn(st, i + 1) == "melhor" or Tn(st, i + 1) == "pior") and (i + 1 == st.e or not E.NounAt(st, i + 2)) then
		np.s = Tn(st, i + 1) == "melhor" and "a better one" or "a worse one"; np.o = np.s; np.j = i + 2; return np
	end
	-- antes do nome
	local all, det, detw, quant, adjs, plural, num, other = nil, nil, nil, nil, {}, false, nil, nil
	local start = j
	if n == "todos" or n == "todas" then
		all, plural = "all", true
		j = j + 1
		if Tn(st, j) == "voces" or Tn(st, j) == "nohs" or Tn(st, j) == "eles" then
			np.s = "all of " .. PRON[Tn(st, j)][2]; np.o = np.s; np.per = 6; np.num = 2; np.j = j + 1
			return np
		end
	elseif n == "todo" or n == "toda" then
		all = "every"
		j = j + 1
	end
	n = Tn(st, j)
	if n and (n == "o" or n == "a" or n == "os" or n == "as") and DET[Tn(st, j + 1) or ""] and MINE[DET[Tn(st, j + 1)]] then
		j = j + 1; n = Tn(st, j); np.artposs = true
	end
	if n and DET[n] and not (n == "esta" and E.EstaVerb(st, j)) or n == "esta" and not E.EstaVerb(st, j) then
		det, detw = DET[n] or "this", n
		if PLDET[n] then plural = true end
		if all == "every" and det == "the" then all, det = "the whole", nil; np.whole = true
		elseif all == "every" and (det == "this" or det == "my") then all = "all"; end
		j = j + 1
	end
	while true do
		n = Tn(st, j)
		local t = T[j]
		if not n or j > st.e then break end
		if t.num and not num then
			num = t.w; j = j + 1
			if not (num == "1" or num:find("^[+]?1$")) then plural = true end
		elseif NUMW[n] and not num then num, plural, j = NUMW[n], true, j + 1
		elseif (n == "quantos" or n == "quantas") then quant, plural, j = "how many", true, j + 1; np.wh = true
		elseif n == "quanto" or n == "quanta" then quant, j = "how much", j + 1; np.wh = true
		elseif (n == "muito" or n == "muita") and E.NounAt(st, j + 1) then quant, j = "a lot of", j + 1
		elseif n == "muitos" or n == "muitas" then quant, plural, j = "a lot of", true, j + 1
		elseif (n == "pouco" or n == "pouca") and E.NounAt(st, j + 1) then quant, j = "little", j + 1
		elseif n == "poucos" or n == "poucas" then quant, plural, j = "a few", true, j + 1
		elseif (n == "tanto" or n == "tanta") and E.NounAt(st, j + 1) then quant, j = "so much", j + 1
		elseif n == "tantos" or n == "tantas" then quant, plural, j = "so many", true, j + 1
		elseif n == "mais" and not num and (T[j + 1] and j < st.e and (T[j + 1].num or NUMW[Tn(st, j + 1) or ""] or Tn(st, j + 1) == "um" or Tn(st, j + 1) == "uma")) then
			local x = Tn(st, j + 1)
			num = ((T[j + 1].num and T[j + 1].w) or NUMW[x] or "one") .. " more"
			if x ~= "1" and x ~= "um" and x ~= "uma" then plural = true end
			j = j + 2
			if Tn(st, j) == "pouco" or Tn(st, j) == "pouquinho" then np.s = "a bit more"; np.j = j + 1; return np end
		elseif n == "mais" and (E.NounAt(st, j + 1)) then quant, j = det == nil and not num and "more" or "more", j + 1
		elseif n == "menos" and E.NounAt(st, j + 1) then quant, j = "less", j + 1
		elseif n == "outro" or n == "outra" then other = "other"; j = j + 1
		elseif n == "outros" or n == "outras" then other, plural = "other", true; j = j + 1
		elseif n == "dps" then break
		else
			-- adjetivo antes do nome ("bom grupo", "primeira vez")
			local a = E.Adj(n)
			local nx = Tn(st, j + 1)
			if a and nx and (E.NounAt(st, j + 1) or (E.Adj(nx) and E.NounAt(st, j + 2))) and not (E.Noun(n) and not E.NounAt(st, j + 1)) then
				adjs[#adjs + 1] = a; j = j + 1
			else break end
		end
	end
	-- o nome
	n = Tn(st, j)
	local t = T[j]
	local e, pl, head, unk
	if t and j <= st.e then
		if t.link then
			head = t.w; np.link = true; j = j + 1
		else
			local m, k = E.Match(st, j, C_N)
			if m then e, pl, j = m.v, false, j + k
			elseif n and not t.punct and not t.num then
				e, pl = E.Noun(n)
				if e and E.VerbHere(st, j, det or #adjs > 0 or num or quant or opt.afterPrep) then e = nil end
				if e then
					j = j + 1
				elseif det or num or quant or other or all or opt.need then
					-- adjetivo usado como nome ("o melhor", "os velhos") ou palavra de outra lista
					local a = E.AdjP(st, j)
					if not a and not E.FuncWord(n) and not E.VerbHere(st, j, true) then
						head, unk = E.Other(t, n)
						if head then j = j + 1; np.unk = unk end
					elseif a and not opt.pred then
						local s, j2, _, comp = E.AdjP(st, j)
						np.adjhead = true
						if s == "better" or s == "worse" or s == "bigger" or s == "smaller" then
							s = ({ better = "best", worse = "worst", bigger = "biggest", smaller = "smallest" })[s]
							np.s = "the " .. s .. (plural and " ones" or " one")
						else
							np.s = (det and det .. " " or all and "all the " or num and num .. " " or "") .. s .. " one" .. (plural and "s" or "")
							if s == "last" or s == "first" or s == "next" or s == "only" or s == "same" then np.s = (det or "the") .. " " .. s .. " one" .. (plural and "s" or "") end
							if s == "same" then np.s = "the same" end
						end
						if det == "a" then np.s = np.s:gsub("^a ([aeiou])", "an %1") end
						np.num = plural and 2 or 1
						np.j = j2
						return np
					end
				end
			end
		end
	end
	if not e and not head then
		if j == start then return nil end
		-- só o determinante: "essa", "o meu", "o outro", "todos", "2"
		if other then
			np.s = (det == "the" and "the other one" or det == "a" and "another one" or det and MINE[det] and det .. " other one" or "another one")
			if plural then np.s = det == "the" and not num and "the others" or (det == "the" and "the other " .. (num or "") or "other ones") end
			if num and plural and det == "the" then np.s = "the other " .. num end
		elseif num then np.s = (det and det ~= "a" and det .. " " or "") .. num
			np.kind = "num"
			if det == "the" and not plural or (detw == "o" or detw == "a") then np.s = num end
			if det == "a" then np.s = num end
		elseif quant then np.s = (quant == "a lot of" and "a lot" or quant == "how many" and "how many" or quant)
			if quant == "more" then return nil end
		elseif all then
			if all == "all" and not det then np.s = "everyone"; plural = false; np.kind = "pro"
			elseif det == "the" and all == "all" then np.s = "all the ones"
			elseif det then np.s = "all of " .. (plural and "these" or "that")
			else return nil end
		elseif det == "the" then
			local nx = Tn(st, j)
			if nx == "que" or nx == "de" and not (Tn(st, j + 1) or ""):find("^el") then np.s = nx == "que" and detw == "o" and "what" or plural and "the ones" or "the one"
			elseif nx == "de" then np.s = "ONE"
			else return nil end
		elseif MINE[det] then np.s = MINE[det]
		elseif det == "this" then np.s = "this one"
		elseif det == "that" then np.s = "that one"
		elseif det == "a" then np.s = "one"
		elseif det == "some" then np.s = "some"
		elseif det == "no" then np.s = opt.neg and "any" or "none"
		elseif det == "which" then np.s = plural and "which ones" or "which one"; np.wh = true
		elseif det == "any" then np.s = "any of them"
		elseif det == "each" then np.s = "each one"
		else np.s = det end
		np.num = plural and 2 or 1
		if plural and np.per == 3 then np.per = 6 end
	else
		if e then
			head = e.en
			pl = pl or plural
			np.mass, np.place, np.person, np.time, np.e = e.m, e.l, e.p, e.t, e
			if e.P then pl = true; np.always = true
			elseif pl and not e.m and not e.z then head = E.Plural(head) end
			np.key = n
		else pl = plural end
		-- "amigo dps" = "DPS friend"
		if e and e.p and not e.P and not np.link then
			local e2 = Tn(st, j) and E.N[Tn(st, j)]
			if e2 and e2.p and not e2.P and (n == "amigo" or n == "amiga" or n == "cara" or n == "gringo") and e2.en ~= "dude" and e2.en ~= "bro" then head = e2.en .. " " .. head; j = j + 1 end
		end
		if e and e.en == "level" and st.T[j] and j <= st.e and st.T[j].num then head = head .. " " .. st.T[j].w; j = j + 1; if det == "the" then det = nil end; np.artless = true end
		-- adjetivos depois do nome
		local lead, jj = {}, j
		while true do
			if jj > st.e or np.link then break end
			local a, j2, pp, comp = E.AdjP(st, jj)
			local nn = Tn(st, jj)
			if not a or (T[jj - 1] and T[jj - 1].br) then break end
			-- "o tank morto" sim; "a dg inteira" sim; "a galera pronta?" fica depois (predicado)
			if opt.nopost and #lead == 0 then break end
			if E.VerbHere(st, jj, false) and not E.Adj(nn) then break end
			if (nn == "junto" or nn == "sozinho" or nn == "rapido" or nn == "direto" or nn == "igual" or nn == "certo" or nn == "junta" or nn == "juntos" or nn == "perto" or nn == "primeiro" and not (E.Noun(Tn(st, jj + 1) or "")) and opt.obj ~= false and st.C and st.C.v) then break end
			if (nn == "muito" or nn == "bem") and comp then break end
			if Tn(st, j2) == "de" and Pick(E.VA(Tn(st, j2 + 1) or ""), "inf") then break end
			if Tn(st, j2) == "e" and E.Adj(Tn(st, j2 + 1) or "") then break end
			lead[#lead + 1] = a
			jj = j2
		end
		j = jj
		for k = #lead, 1, -1 do adjs[#adjs + 1] = lead[k] end
		local body = (#adjs > 0 and table.concat(adjs, " ") .. " " or "") .. head
		if other then body = "other " .. body end
		if quant then body = quant .. " " .. body end
		if num then body = num .. " " .. body; if det == "some" then det = "about" end end
		np.num = pl and 2 or 1
		if e and e.m then np.num = 1 end
		if np.num == 2 then np.per = 6 end
		np.det = det
		np.body = body
		local pos = DET[Tn(st, j) or ""]
		if pos and MINE[pos] and (det == nil or det == "a") and not E.NounAt(st, j + 1) then
			j = j + 1
			if e and e.p and (det == "a" or st.C and st.C.copula) then body = "a " .. body .. " of " .. (pos == "my" and "mine" or pos == "our" and "ours" or "yours"); det = nil; np.artless = true
			else det = pos end
		end
		-- "o melhor tank" = "the best tank"
		if det and det ~= "a" then
			body = body:gsub("^better ", "best "):gsub("^worse ", "worst "):gsub("^bigger ", "biggest "):gsub("^smaller ", "smallest ")
		end
		if det == "some" and np.num == 1 and not (e and e.m) then det = "some"; np.anyq = true end
		if all == "the whole" then np.s = "the whole " .. body
		elseif all == "every" then np.s = "every " .. body
		elseif all == "all" then np.s = "all " .. (det == "the" and "the " or det and det .. " " or "") .. body
		elseif det then
			if e and e.z and (det == "the" or det == "a") then np.s = body
			elseif det == "a" and st.C and st.C.copula and e and e.m then np.s = body
			elseif det == "a" and (e and (e.m or e.P)) then np.s = "some " .. body
			elseif det == "a" and other then np.s = "another " .. body:gsub("^other ", "")
			elseif det == "the" and e and e.t and body:find("^next ") then np.s = body
			else np.s = det .. " " .. body end
		elseif other and np.num == 1 then np.s = "another " .. body:gsub("^other ", "")
		elseif opt.bare and not np.artless and np.num == 1 and not num and not quant and not np.link and e and not e.m and not e.z and not np.unk then
			np.s = "a " .. body
		else np.s = body end
	end
	if np.num == 2 and det == "this" and np.s then np.s = np.s:gsub("^this ", "these ") end
	np.j = j
	np.num = np.num or 1
	-- "... de ..."
	if Tn(st, j) == "de" and depth < 3 and not np.wh and not (np.kind == "pro") then
		E.Genitive(st, np, j, opt, depth, det, num)
	end
	-- coordenação: "tank e healer"
	if depth == 0 and not opt.nocoord and (Tn(st, np.j) == "e" or Tn(st, np.j) == "ou") and not (np.wh) then
		local w = Tn(st, np.j)
		local two = E.NP(st, np.j + 1, { obj = true, bare = opt.bare, nocoord = false }, 1)
		if two and (opt.afterPrep and np.place and two.place and np.e and np.e.z or not E.StartsClause(st, np.j + 1, two)) then
			local a = np.s
			np.s = a .. (w == "e" and " and " or " or ") .. (two.o or two.s)
			np.j = two.j
			if w == "e" then np.num, np.per = 2, (two.key == "eu" and 4 or 6) end
			np.both = true
		end
	end
	np.s = np.s:gsub("%f[%a]a ([aeiouAEIO])", "an %1"):gsub("%f[%a]an (one)", "a %1"):gsub("%f[%a]an (us[aeiou])", "a %1"):gsub("%f[%a]an (uni[^n])", "a %1")
	return np
end
-- "missão de item" / "corpo dele" / "caminho da masmorra"
local REL_OF = Set("end start beginning middle back front top bottom rest most half part side name lead kind bunch pair stack pack dozen amount list number bit king owner price point way order color picture video line level")
function E.Genitive(st, np, j, opt, depth, det, num)
	local nx = Tn(st, j + 1)
	if nx and Pick(E.VA(nx), "inf") and not E.Noun(nx) then return end
	if nx == "que" or nx == "onde" or nx == "novo" then return end
	-- advérbio de tempo/lugar ("missão de hoje", "de manhã", "de graça")
	local m, k = E.Match(st, j, C_ADV)
	if m then return end
	m = E.Match(st, j, C_PREP)
	if m then return end
	local mine = ({ ele = "his", ela = "her", eles = "their", elas = "their", voces = "your", voce = "your", nohs = "our" })[nx or ""]
	if nx == "a" and Tn(st, j + 2) == "gente" then mine = "our" end
	local numlike = np.kind == "num" or np.s == "one" or np.s == "which one" or np.s == "some" or np.s == "none" or np.s == "each one" or np.s == "nobody"
	if mine and not numlike then
		np.j = j + (nx == "a" and 3 or 2)
		if np.s == "ONE" then np.s = mine == "her" and "hers" or mine == "his" and "his" or mine .. "s"
		elseif num and not det or det and det ~= "the" then
			np.s = np.s .. " of " .. (mine == "his" and "his" or mine == "her" and "hers" or mine .. "s")
		else np.s = np.s:gsub("^the ", ""); np.s = mine .. " " .. np.s end
		return
	end
	-- "um de vocês" / "algum de nós"
	if np.kind == "num" or np.s == "one" or np.s == "which one" or np.s == "some" or np.s == "none" or np.s == "any" or np.s == "a lot" or np.s == "a few" or numlike then
		local two = E.NP(st, j + 1, { obj = true, nocoord = true }, depth + 1)
		if two then
			np.j = two.j
			if np.kind == "num" and two.mass then np.s = np.s .. " " .. two.s:gsub("^the ", "")
			else np.s = np.s .. " of " .. (two.key == "voces" and "you" or two.o or two.s) end
			np.kind = "n"
		end
		return
	end
	local two = E.NP(st, j + 1, { obj = true, nocoord = true }, depth + 1)
	if not two then return end
	if np.s == "the one" or np.s == "the ones" then
		np.s = np.s .. (two.place and " in " or " from ") .. two.s; np.j = two.j; return
	end
	if not np.body or np.always and np.key == "gente" then return end
	local w1 = np.body:match("(%S+)$") or np.body
	local rel = REL_OF[w1:lower()] or REL_OF[(w1:lower():gsub("s$", ""))]
	local bare = not two.det and two.kind ~= "pro" and not two.s:find("^%d") and not two.both
	local pre = np.s:sub(1, #np.s - #np.body)
	if np.time and two.time then return end
	if (np.mass or np.time) and np.key ~= "dano" and np.key ~= "cura" and np.key ~= "agua" and np.key ~= "armadura" and not (two.e) then
		np.s = np.s .. " of " .. two.s; np.j = two.j; return
	end
	if two.link then np.s = np.s .. (np.person and " of " or " from ") .. two.s
	elseif w1 == "way" then np.s = np.s .. " to " .. two.s
	elseif rel then np.s = np.s .. " of " .. two.s
	elseif two.e and two.e.place then
		if np.person or np.place or np.e and (np.e.k or np.e.m) then np.s = np.s .. (np.person and " from " or np.key == "portal" and " to " or " in ") .. two.s
		else np.s = pre .. two.s .. " " .. np.body end
	elseif bare and two.e and not (np.e and np.e.q) then
		-- "dano de fogo" = "fire damage"; "2 de ouro" já saiu
		local mod = two.body or two.s
		if two.num == 2 and not two.always then mod = mod:gsub("ies$", "y"):gsub("([sxzh])es$", "%1"):gsub("([^s])s$", "%1") end
		local adj, h = np.body:match("^(.* )(%S+)$")
		np.body = np.body == np.body and (np.adjN and "" or "") .. (function()
			-- número/quantidade e adjetivos ficam na frente: "2 quest items"
			local lead, hd = np.body:match("^(.-)([^ ]+)$")
			if np.e and np.e.en:find(" ") then lead, hd = np.body:sub(1, #np.body - #np.e.en), np.body:sub(-#np.e.en) end
			return lead .. mod .. " " .. hd
		end)()
		np.s = pre .. np.body
	elseif two.det == "the" and two.person and two.num == 1 then
		np.s = two.s .. "'s " .. np.body
	elseif two.det == "the" and two.e and np.e and not np.e.q and not two.s:find(" of ") and (two.place or np.e.k or two.key == "boss" or two.key == "missao" or two.key == "guild" or two.key == "grupo" or two.key == "jogo") then
		local mod = (two.body or two.s):gsub("^the ", "")
		if two.num == 2 then mod = two.e.en end
		local lead, hd = np.body:match("^(.-)([^ ]+)$")
		np.s = (pre ~= "" and pre or "the ") .. lead .. mod .. " " .. hd
		np.s = np.s:gsub("^the (%d)", "%1")
	elseif (two.det == "my" or two.det == "your" or two.det == "our") and two.person then np.s = two.s .. "'s " .. np.body
	else np.s = np.s .. " of " .. two.s end
	np.j = two.j
end
E.FW = Set("e ou mas de em a o os as para por com sem que se nao porque quando enquanto como ja so ainda eh esta estao estou sou ser ter aqui ali la ai agora depois me te lhe ate sobre entre muito mais menos tambem quem onde cade")
function E.FuncWord(n) return E.FW[n] end
-- palavra fora das listas novas: dicionário antigo, dicionário grande, inglês, correção de digitação
function E.Other(t, n)
	if t.link or t.num or t.punct then return t.w, false end
	if n == "s2" then return "<3", false end
	if #n == 1 then return t.w, false end
	local g = PT1.en[n]
	if g and n ~= "nao" then return First(g), false end
	-- nome próprio escrito com maiúscula no meio da frase
	if t.w:find("^%u%l") and t.pos and t.pos > 1 and not t.allcaps then
		local b = Big("pt_en", n)
		if not b then return t.w, true end
	end
	g = Big("pt_en", n)
	if g then return First(g), false end
	for _, s in ipairs(Singulars(n)) do
		g = PT1.en[s] or Big("pt_en", s)
		if g then return E.Plural(First(g)), false end
	end
	-- diminutivo/aumentativo: "espadinha", "mapinha", "grupão"
	local base = n:match("^(.+)zinh[oa]s?$") or n:match("^(.+)inh[oa]s?$") or n:match("^(.+)zao$")
	if base then
		for _, e in ipairs({ "", "o", "a", "e" }) do
			local x = E.N[base .. e]
			if x then return "little " .. x.en, false end
			if E.Adj(base .. e) then return E.Adj(base .. e), false end
		end
	end
	if n:find("mente$") then
		local b = n:sub(1, -6)
		local a = E.Adj(b)
		if a and not a:find(" ") then return (a:find("y$") and a:sub(1, -2) .. "i" or a:find("le$") and a:sub(1, -3) .. "l" or a) .. "ly", false end
	end
	local fix = E.Typo(n)
	if fix then
		local e, p = E.Noun(fix)
		if e then return p and not e.m and E.Plural(e.en) or e.en, false end
		local a = E.Adj(fix)
		if a then return a, false end
	end
	if Big("en_pt", n) or DICT.en[n] then return t.w, false end -- (já é inglês)
	return t.w, true
end
-- digitação: uma letra trocada, faltando ou sobrando, com um só candidato nas listas
function E.Typo(n)
	if #n < 5 then return nil end
	if E.typo[n] ~= nil then return E.typo[n] or nil end
	local hit, cnt = nil, 0
	local function Try(x)
		if x ~= n and x ~= hit and (E.N[x] or E.A[x] or E.V[x] or E.slang[x] and not E.slang[x]:find(" ") or E.VA(x) and not E.VA(x)[1].weak) then
			hit = E.slang[x] and not (E.N[x] or E.A[x] or E.V[x]) and E.slang[x] or x
			cnt = cnt + 1
		end
	end
	for k = 1, #n - 1 do
		local a, b = n:sub(k, k), n:sub(k + 1, k + 1)
		if a ~= b then Try(n:sub(1, k - 1) .. b .. a .. n:sub(k + 2)) end
	end
	for k = 1, #n do Try(n:sub(1, k - 1) .. n:sub(k + 1)) end
	if cnt == 0 then
		for k = 2, #n + 1 do
			for c = 97, 122 do
				local ch = string.char(c)
				Try(n:sub(1, k - 1) .. ch .. n:sub(k))
				if k <= #n then Try(n:sub(1, k - 1) .. ch .. n:sub(k + 1)) end
			end
		end
	end
	E.typo[n] = cnt == 1 and hit or false
	return cnt == 1 and hit or nil
end
E.typo = {}
function E.NounAt(st, i)
	local n = Tn(st, i)
	if not n then return st.T[i] and i <= st.e and st.T[i].link end
	if E.Match(st, i, C_N) then return true end
	if E.Noun(n) then return not (E.Adj(n) and E.Noun(Tn(st, i + 1) or "")) end
	return false
end
-- depois de "e", o que vem é outra oração? ("... e o healer morreu")
function E.StartsClause(st, i, np)
	local k = np.j
	while MIDADV[Tn(st, k) or ""] or CLIT[Tn(st, k) or ""] or Tn(st, k) == "nao" do k = k + 1 end
	local a = E.VerbHere(st, k, false, true)
	return a and a.p ~= 0 or false
end
function E.EstaVerb(st, i)
	local nx = Tn(st, i + 1)
	if not nx then return i == st.e and i > st.s or i == st.e and st.T[i].raw ~= nil or not nx end
	if st.T[i].low ~= "esta" and st.T[i].low ~= "ESTA" then return true end
	if E.Noun(nx) and not E.Adj(nx) then
		local pv = Tn(st, i - 1)
		return pv and (PRON[pv] or pv == "ja" or pv == "nao") and true or false
	end
	return true
end

-- a palavra aqui é verbo? (resolve "cura", "ajuda", "jogo"... pelo contexto)
local BEFORE_V = Set("eu voce voces ele ela eles elas nohs gente alguem ninguem nao me te lhe se quem que ja so sempre nunca ainda tambem quando enquanto onde nem quase isso")
function E.VerbHere(st, i, afterDet, subjBefore)
	local n = Tn(st, i)
	if not n or st.T[i].num or st.T[i].punct then return nil end
	if n == "esta" then if E.EstaVerb(st, i) then return E.F.esta[1] end return nil end
	local pv, nx = Tn(st, i - 1), Tn(st, i + 1)
	if n == "para" then
		if st.T[i].low == "para" and (i == st.s or pv == "nao") and (nx == "de" or not nx) then return E.F.parav[1] end
		return nil
	end
	if n == "entre" and i == st.s and (nx == "em" or nx == "aqui") then return { l = "entrar", t = "subj", p = 3 } end
	if n == "como" and pv == "eu" then return { l = "comer", t = "pres", p = 1 } end
	if n == "nada" or n == "por" or n == "sobre" then return nil end
	local a = E.VA(n)
	if not a then return nil end
	if afterDet then
		-- depois de artigo só o verbo que não existe como nome... e mesmo assim não
		return nil
	end
	local isN = E.Noun(n) or (E.Adj(n) and not (a[1].t == "ger"))
	local r = Pick(a, "pres", "pret", "impf", "cond", "fut", "ger", "inf", "fsub", "subj", "isubj", "pp")
	if st.C and st.C.sub and not st.C.mainlike and r.t == "impf" and Pick(a, "subj") then r = Pick(a, "subj") end
	if isN or r.weak and (PT1.en[n] and not a[1].irr) then
		if pv and BEFORE_V[pv] then return r end
		if subjBefore then return r end
		if i == st.cs then
			if not nx then return r.p ~= 1 and not E.Adj(n) and r or nil end
			if E.Adj(nx) and not DET[nx] then return nil end
			if nx == "de" or nx == "e" or nx == "eh" or nx == "esta" then return nil end
			if DET[nx] or PRON[nx] or nx == "ai" or nx == "aqui" or nx == "la" or CLIT[nx] or nx == "em" or st.T[i + 1].num or E.Noun(nx) then return r end
			return nil
		end
		if st.C and st.C.subj and not st.C.v then return r end
		return nil
	end
	return r
end

------------------------------------------------------------------------
-- o grupo do verbo: "não estou conseguindo entrar" = "can't get in"
------------------------------------------------------------------------
local function Beg(per) return per == 1 and "am" or per == 3 and "is" or "are" end
-- parte sem sujeito a partir do verbo k: base / ing / pp
function E.NonFin(ch, k, f)
	local v = ch[k]
	local d, nx = v.d, ch[k + 1]
	local adv = v.adv and v.adv ~= "" and v.adv .. " " or ""
	if nx then
		if v.l == "poder" or v.l == "conseguir" then return adv .. E.Form("be able to ", f) .. E.NonFin(ch, k + 1, "base") end
		if v.l == "ir" and nx.t == "inf" then return adv .. E.Form("go ", f) .. E.NonFin(ch, k + 1, "base") end
		if (v.l == "ir" or v.l == "ficar" or v.l == "continuar" or v.l == "seguir" or v.l == "viver" or v.l == "andar") and nx.t == "ger" then return adv .. E.Form("keep ", f) .. E.NonFin(ch, k + 1, "ing") end
		if v.l == "estar" and nx.t == "ger" then
			if nx.d.s then return E.NonFin(ch, k + 1, f) end
			return adv .. E.Form("be ", f) .. E.NonFin(ch, k + 1, "ing")
		end
		if v.l == "ter" and nx.t == "inf" then return adv .. E.Form("have to ", f) .. E.NonFin(ch, k + 1, "base") end
		if (v.l == "ter" or v.l == "haver") and nx.t == "pp" then return adv .. E.Form("have ", f) .. E.NonFin(ch, k + 1, "pp") end
		if v.l == "ser" and nx.t == "pp" then return adv .. E.Form("be ", f) .. E.NonFin(ch, k + 1, "pp") end
		return adv .. E.Form((d.en:gsub("_", " ")), f) .. E.Comp(ch, k)
	end
	return adv .. E.Form(d.en, f)
end
-- o complemento de um verbo com outro depois
function E.Comp(ch, k)
	local v, nx = ch[k], ch[k + 1]
	if not nx then return "" end
	local l = v.l
	if nx.t == "ger" then return " " .. E.NonFin(ch, k + 1, "ing") end
	if l == "parar" or l == "comecar" or l == "terminar" or l == "evitar" or l == "adorar" or l == "odiar" or l == "amar" or l == "topar" or l == "cansar" then
		return (l == "cansar" and " of " or " ") .. E.NonFin(ch, k + 1, "ing")
	end
	if l == "pensar" then return " about " .. E.NonFin(ch, k + 1, "ing") end
	if l == "saber" then return " how to " .. E.NonFin(ch, k + 1, "base") end
	if l == "ajudar" then return " " .. (v.cl and v.cl .. " " or "") .. E.NonFin(ch, k + 1, "base") end
	if l == "deixar" then return " " .. E.NonFin(ch, k + 1, "base") end
	return " to " .. E.NonFin(ch, k + 1, "base")
end
-- { aux, resto, neg? } ou { main, tempo, comp }
function E.Fin(ch, k, t, per, q)
	local v = ch[k]
	local nx, l = ch[k + 1], v.l
	local past = t == "pret" or t == "impf" or t == "isubj"
	local base = v.d.en
	if (l == "ser" or l == "estar") and not v.x then
		if nx and nx.t == "ger" and l == "estar" then
			-- "tô querendo" = I want; "tá conseguindo" = can
			if nx.d.s and nx.l ~= "ter" then return E.Fin(ch, k + 1, past and "impf" or t, per, q) end
			if nx.l == "conseguir" and ch[k + 2] then return { aux = past and "could" or "can", rest = E.NonFin(ch, k + 2, "base") } end
			if t == "fut" then return { aux = "will", rest = "be " .. E.NonFin(ch, k + 1, "ing") } end
			if t == "cond" then return { aux = "would", rest = "be " .. E.NonFin(ch, k + 1, "ing") } end
			return { aux = past and ((per == 1 or per == 3) and "was" or "were") or Beg(per), rest = E.NonFin(ch, k + 1, "ing") }
		end
		local rest = nx and E.NonFin(ch, k + 1, nx.t == "pp" and "pp" or nx.t == "inf" and "base" or "ing") or ""
		if nx and nx.t == "inf" then rest = v.link == "para" and "up for " .. E.NonFin(ch, k + 1, "ing") or "to " .. rest end
		if t == "fut" or t == "cond" then return { aux = t == "fut" and "will" or "would", rest = "be " .. rest, be = true } end
		return { aux = past and ((per == 1 or per == 3) and "was" or "were") or Beg(per), rest = rest, be = true }
	end
	if l == "poder" then
		if not nx and not v.alone then nx = nil end
		local r = nx and E.NonFin(ch, k + 1, "base") or ""
		return { aux = (past or t == "cond") and "could" or "can", rest = r }
	end
	if l == "conseguir" and nx then
		if t == "pret" then
			return { aux = "could", rest = E.NonFin(ch, k + 1, "base"), manage = true }
		end
		return { aux = (past or t == "cond") and "could" or t == "fut" and "will" or "can", rest = (t == "fut" and "be able to " or "") .. E.NonFin(ch, k + 1, "base") }
	end
	if l == "dever" and nx then
		if nx.l == "ter" and ch[k + 2] and ch[k + 2].t == "pp" then return { aux = (t == "cond" or past) and "should" or "must", rest = E.NonFin(ch, k + 1, "base") } end
		if t == "pres" and (nx.l == "ser" or nx.l == "estar") then return { aux = "must", rest = E.NonFin(ch, k + 1, "base") } end
		return { aux = "should", rest = E.NonFin(ch, k + 1, "base") }
	end
	if l == "ir" and nx and nx.l == "dar" and ch[k + 2] then return { aux = t == "impf" and "would" or "will", rest = "be able to " .. E.NonFin(ch, k + 2, "base") } end
	if l == "ir" and nx and nx.t == "inf" then
		local r = E.NonFin(ch, k + 1, "base")
		if t == "impf" then return { aux = (per == 1 or per == 3) and "was" or "were", rest = "going to " .. r } end
		if t == "pret" then return { main = "go", t = t, comp = " " .. r } end
		if t == "fsub" or t == "subj" then return { aux = Beg(per), rest = "going to " .. r } end
		local nl = nx.l
		if nx.d.s or nl == "poder" or nl == "conseguir" or nl == "ficar" or nx.d.n or per == 3 and not q and not v.who then return { aux = "will", rest = r } end
		return { aux = Beg(per), rest = "going to " .. r }
	end
	if l == "ir" and v.x and t == "pres" then
		if q then return { aux = Beg(per), rest = "going to " .. base } end
		return { aux = "will", rest = base }
	end
	if l == "ir" and nx and nx.t == "ger" then return { main = "keep", t = t, comp = " " .. E.NonFin(ch, k + 1, "ing") } end
	if l == "ir" and not nx and t == "pres" and v.d.en == "go" then return { aux = Beg(per), rest = "going" } end
	if l == "vir" and not nx and t == "pres" and (q or v.p == 1) then return { aux = Beg(per), rest = "coming" } end
	if (l == "ter" or l == "haver") and nx and nx.t == "pp" then
		return { aux = past and "had" or (per == 3 and "has" or "have"), rest = E.NonFin(ch, k + 1, "pp") }
	end
	if l == "ter" and nx then return { main = "have", t = t, comp = " to " .. E.NonFin(ch, k + 1, "base") } end
	if l == "acabar" and nx and nx.t == "inf" then return { main = "just " .. E.NonFin(ch, k + 1, "base"), t = "pret", just = true, nl = ch[k + 1] } end
	if l == "voltar" and nx and nx.t == "inf" then local r = E.Fin(ch, k + 1, t, per, q); r.again = true; return r end
	if (l == "ficar" or l == "continuar" or l == "seguir" or l == "viver" or l == "andar") and nx and nx.t == "ger" then
		return { main = "keep", t = t, comp = " " .. E.NonFin(ch, k + 1, "ing") }
	end
	if l == "deixar" and nx and v.link == "de" then return { main = "stop", t = t, comp = " " .. E.NonFin(ch, k + 1, "ing") } end
	if l == "deixar" and nx then return { main = base:find("^let") and base or "let", t = t, comp = E.Comp(ch, k) } end
	if l == "costumar" and nx then local r = E.Fin(ch, k + 1, t, per, q); r.adv = "usually"; return r end
	if l == "dar" and nx and (v.link == "para" or v.link == "de") then return { aux = past and "could" or t == "cond" and "could" or "can", rest = E.NonFin(ch, k + 1, "base") } end
	if l == "querer" and t == "impf" and (nx or true) and per == 1 then
		return { aux = "would", rest = "like" .. E.Comp(ch, k) }
	end
	if l == "gostar" and t == "cond" then return { aux = "would", rest = "like" .. E.Comp(ch, k) } end
	if t == "fut" or t == "cond" then return { aux = t == "fut" and "will" or "would", rest = base .. E.Comp(ch, k) } end
	if base:find("^be ") then return { aux = past and ((per == 1 or per == 3) and "was" or "were") or Beg(per), rest = base:sub(4) .. E.Comp(ch, k), be = true } end
	if base:find("^not ") then return { aux = past and ((per == 1 or per == 3) and "was" or "were") or Beg(per), rest = base:gsub("^not be ", "not ") } end
	return { main = base, t = t, comp = E.Comp(ch, k), d = v.d }
end

-- lê o grupo do verbo a partir de i (com "não", "já", "me/te" antes). nil = não é verbo
function E.ReadVG(st, i, C)
	local vg = { ch = {} }
	local j = i
	while true do
		local n = Tn(st, j)
		if not n then return nil end
		if n == "nao" then
			if vg.neg and j > i then break end
			vg.neg = true; j = j + 1
		elseif n == "ainda" and Tn(st, j + 1) == "nao" then vg.yet = true; j = j + 1
		elseif MIDADV[n] and j < st.e then
			if n == "nem" then vg.neg = true; vg.even = true
			elseif n == "nunca" or n == "jamais" then vg.never = true
			elseif n == "ja" then vg.ja = true
			else vg.adv = (vg.adv and vg.adv .. " " or "") .. MIDADV[n]; if n == "so" then vg.so = true end end
			j = j + 1
		elseif CLIT[n] and j < st.e and not (n == "se" and j == st.cs) and not (n == "nos" and E.Noun(Tn(st, j + 1) or "") and not E.VerbHere(st, j + 1, false, true)) then
			if n == "se" then vg.refl = true else vg.cl = CLIT[n]; if n == "me" then vg.me = true end end
			j = j + 1
		else break end
	end
	local a = E.VerbHere(st, j, false, j > i or (C.subj ~= nil))
	if not a then return nil end
	local n = Tn(st, j)
	if a.t == "inf" and C.sub and not C.wh and not C.rel and not C.toinf and (j == i or C.subj) or a.t == "inf" and C.wh and C.whsubj then a = { l = a.l, t = "fsub", p = C.subj and C.subj.per or 3 } end
	if a.p == 1 and (a.t == "impf" or a.t == "cond" or a.t == "fsub" or a.t == "isubj" or a.t == "subj") then
		local v = LemmaV(a.l) or {}
		local v2 = E.VA(Tn(st, j + 1) or "")
		v2 = v2 and LemmaV(v2[1].l) or {}
		local three = C.subj and C.subj.per ~= 1 or C.q or a.t == "fsub" or a.t == "subj" or v.u or v2.u or v2.n and not v2.s and a.l == "ir"
			or a.l == "ser" or a.l == "haver" or a.l == "dar" or a.l == "faltar" or a.l == "ter" and Tn(st, j + 1) ~= "que" and not C.outer
		if C.sub and C.outer and C.outer ~= 1 and not C.subj then three = true end
		if a.l == "ter" and Pick(E.VA(Tn(st, j + 1) or ""), "pp") then three = C.subj and C.subj.per ~= 1 end
		if vg.cl == "me" and not C.subj then three = true end
		a = { l = a.l, t = a.t, p = three and 3 or 1, irr = a.irr }
		-- "fosse comprar?" (= foste) = "did you go buy...?"
		if a.t == "isubj" and C.q and not C.sub and a.l == "ser" then a.t = "pret"; a.l = "ir" end
	end
	-- presente ou passado? ("terminamos", "matamos") e "vamos"
	if a.p == 4 and a.t == "pres" and (not a.irr or a.l == "perder" or a.l == "pedir" or a.l == "dormir" or a.l == "seguir" or a.l == "conseguir" or a.l == "sair") then
		local v = LemmaV(a.l)
		if Pick(E.VA(n), "pret") and not (v and v.s) and not C.sub then a = Pick(E.VA(n), "pret") end
	end
	if a.l == "ser" and (a.t == "pret" or a.t == "isubj" or a.t == "fsub") then
		-- "foi para", "fui no", "foram embora" = ir
		local k = j + 1
		local x, y = Tn(st, k), Tn(st, k + 1)
		if x == "para" and not Pick(E.VA(y or ""), "inf") or x == "embora" or x == "em" and a.t == "pret" and (E.Noun(y == "o" and Tn(st, k + 2) or y == "a" and Tn(st, k + 2) or "") or {}).l and n == "fui" or x == "la" or x == "ate" or x == "dormir"
			or x == "junto" or Pick(E.VA(x or ""), "inf") and x ~= "por" then
			a = { l = "ir", t = a.t, p = a.p }
		end
	end
	if a.l == "ter" and a.t == "fsub" and (Tn(st, j + 1) == "sem" or Tn(st, j + 1) == "com" or Tn(st, j + 1) == "em") then a = { l = "estar", t = a.t, p = a.p } end
	if a.p == 0 and vg.neg == nil and vg.cl == nil and not vg.adv then vg.nonfin = a.t end
	local function Push(a2, adv)
		local d = LemmaV(a2.l) or E.V0[a2.l] or { en = a2.l }
		local v = { l = a2.l, t = a2.t, p = a2.p, d = d, adv = adv }
		vg.ch[#vg.ch + 1] = v
		return v
	end
	local last = Push(a)
	j = j + 1
	do
		local nx, l = Tn(st, j), last.l
		if (l == "ferrar" or l == "foder" or l == "fuder" or l == "lascar") and (vg.refl or vg.cl == "me" and (a.p == 1 or C.outer == 1 or C.subj and C.subj.per == 1)) then last.d = { en = (l == "ferrar" or l == "lascar") and "get screwed" or "get fucked", n = true }; vg.cl = nil; vg.me = nil
		elseif (l == "avisar" or l == "falar" or l == "dizer") and nx == "para" and not vg.cl and (Pick(E.VA(Tn(st, j + 1) or ""), "inf") or Tn(st, j + 1) == "nao") then last.d = { en = "tell you", n = true }
		end
		if l == "achar" then
			if st.v1done and a.p == 1 and a.t == "pres" and (nx == "para" or nx == "em") then last.d = { en = "think", h = true, k = true, n = true } end
			local a2 = nx and nx ~= "o" and nx ~= "a" and E.VerbHere(st, j, false, true)
			local np = nx and not a2 and E.NP(st, j, { obj = true })
			if nx == "que" or a2 and a2.p ~= 0 or np and E.StartsClause(st, j, np) or np and (np.key == "isso") or not nx and a.t == "pres" and a.p == 1 then last.d = { en = "think", h = true, k = true, n = true } end
		elseif l == "chamar" and C.subj and ({ mulher = 1, esposa = 1, mae = 1, pai = 1, filho = 1, filha = 1, chefe = 1, patrao = 1, marido = 1, namorada = 1, namorado = 1 })[(C.subj.key or "")] then last.d = { en = "call", o = true }
		elseif l == "equipar" and vg.refl then last.d = { en = "gear up" }
		elseif l == "arrumar" and not vg.cl then last.d = { en = "fix", o = true }
		elseif l == "tirar" and (nx == "ele" or nx == "ela" or nx == "eles") then last.d = { en = "kick", o = true }
		elseif l == "descobrir" and nx and nx ~= "que" and nx ~= "se" and nx ~= "como" and nx ~= "onde" and nx ~= "quem" and nx ~= "o" then last.d = { en = "find", o = true }
		elseif l == "pedir" and nx == "para" then last.d = { en = "ask" }
		end
	end
	-- "ajuda-me" / "dá-me"
	while true do
		-- expressão com o verbo ("dar certo", "fazer parte de")
		local vx = E.VX[last.l]
		local hit
		if vx then
			local jj = j
			if Tn(st, jj) == "muito" or Tn(st, jj) == "so" then jj = jj end
			for _, x in ipairs(vx) do
				local ok = jj + #x.w - 1 <= st.e
				for k = 1, #x.w do
					if not ok then break end
					if Tn(st, jj + k - 1) ~= x.w[k] then ok = false end
				end
				-- (a preposição no fim só conta se não for o começo de outro verbo)
				if ok then hit = x; j = jj + #x.w break end
			end
		end
		if hit then last.d = hit.v; last.x = true break end
		local k, adv = j, nil
		while MIDADV[Tn(st, k) or ""] and (Tn(st, k) ~= "nem" or vg.neg and (last.l == "dever" or last.l == "poder")) and k < st.e do
			local m = Tn(st, k)
			if m == "nem" then vg.even = true else adv = (adv and adv .. " " or "") .. (m == "so" and "just" or m == "ja" and "already" or MIDADV[m]) end; k = k + 1
		end
		local link
		local allowed = LINK[last.l]
		if not allowed then break end
		local c = Tn(st, k)
		if c and allowed ~= "" and (" " .. allowed .. " "):find(" " .. c .. " ", 1, true) then link = c; k = k + 1 end
		local cl, refl
		local c2 = Tn(st, k)
		if CLIT[c2 or ""] and k < st.e and Pick(E.VA(Tn(st, k + 1) or ""), "inf", "ger") then
			if c2 == "se" then refl = true else cl = CLIT[c2]; if c2 == "me" then vg.me2 = true end end
			k = k + 1
		elseif last.l == "deixar" and (c2 == "eu" or c2 == "ele" or c2 == "ela" or c2 == "nohs") and Pick(E.VA(Tn(st, k + 1) or ""), "inf") then
			last.d = { en = "let " .. PRON[c2][2], c = "base", n = true }
			vg.let = true
			k = k + 1
		end
		local a2 = Tn(st, k) and not st.T[k].num and E.VA(Tn(st, k)) or nil
		if last.l == "deixar" and not link and not cl and not vg.cl and a2 and Pick(a2, "inf") and not vg.let and last.d.en == "leave" then last.d = { en = "let me", c = "base", n = true } end
		if last.l == "deixar" and vg.cl and vg.cl ~= "" and a2 and Pick(a2, "inf") and last.d.en == "leave" then last.d = { en = "let " .. vg.cl, c = "base", n = true }; vg.cl = nil; vg.let = true end
		local pk
		if a2 or last.l == "ser" and (Tn(st, k) or ""):find("^mort[oa]s?$") then
			a2 = a2 or {}
			if last.l == "estar" or last.l == "ficar" or last.l == "continuar" or last.l == "seguir" or last.l == "viver" or last.l == "andar" or last.l == "vir" then
				pk = Pick(a2, "ger")
				if not pk and last.l == "estar" and (link == "a" or link == "para") then pk = Pick(a2, "inf") end
			elseif (last.l == "ter" or last.l == "haver") and not link then pk = Pick(a2, "pp") ; if pk and E.Noun(Tn(st, k)) then pk = nil end
			elseif last.l == "ser" then pk = Pick(a2, "pp"); if (Tn(st, k) == "morto" or Tn(st, k) == "morta" or Tn(st, k) == "mortos") and a.t ~= "pres" then pk = { l = "matar", t = "pp", p = 0 } elseif pk and E.Adj(Tn(st, k)) then pk = nil end
			elseif (last.l == "terminar" or last.l == "acabar") and not link and Pick(a2, "ger") then pk = Pick(a2, "ger"); last.d = { en = "end up", c = "ing", n = true }
			elseif last.l == "ir" then pk = Pick(a2, "inf", "ger")
			elseif last.l == "poder" then pk = Pick(a2, "inf", "ger")
			elseif last.l == "ter" and not link then pk = nil
			elseif last.l == "dar" and link ~= "para" and link ~= "de" then pk = nil
			else pk = Pick(a2, "inf") end
			if pk and E.Noun(Tn(st, k)) and pk.t ~= "inf" then pk = nil end
			if pk and pk.t == "inf" and E.Noun(Tn(st, k)) and not E.V[pk.l] then pk = nil end
		end
		if last.l == "ter" and link == "de" and not pk then link = nil end
		if last.l == "ir" and not pk and adv then break end
		if not pk and last.l == "gostar" and (Tn(st, j) == "muito" or Tn(st, j) == "bastante") and Tn(st, j + 1) == "de" and #vg.ch == 1 then
			last.d = { en = "really like", s = true, n = true, o = true }; j = j + 2; break
		end
		if not pk then
			-- "precisa de", "gosta de", "lembra de": a preposição some
			if link == "de" and (last.l == "precisar" or last.l == "gostar" or last.l == "lembrar" or last.l == "esquecer") and not last.x then j = j + 1 end
			break
		end
		last.link = link
		if last.l == "ajudar" and (cl or vg.cl) then last.cl = cl or vg.cl; vg.cl = nil; cl = nil end
		if cl then vg.cl = cl end
		if last.l == "poder" and pk.t == "ger" then pk = { l = pk.l, t = "inf", p = 0 } end
		last = Push(pk, adv)
		if pk.l == "chamar" and C.subj and (C.subj.s:find("wife") or C.subj.s:find("mom") or C.subj.s:find("dad") or C.subj.s:find("son$") or C.subj.s:find("daughter") or C.subj.s:find("girlfriend") or C.subj.s:find("husband") or C.subj.s:find("boyfriend") or C.subj.s:find("boss")) then last.d = { en = "call", o = true } end
		if pk.l == "equipar" and (refl or c2 == "se") then last.d = { en = "gear up" } end
		j = k + 1
	end
	-- "me ajuda" x "eu me perdi" (reflexivo)
	if #vg.ch == 1 and last.l == "dar" and not last.x and Tn(st, j) == "para" then last.d = { en = "work", n = true } end
	if last.l == "conseguir" and j > st.e and not C.rel and not C.wh and not vg.cl then last = Push({ l = "fazer", t = "inf", p = 0 }) end
	if last.l == "ficar" and #vg.ch > 1 and vg.ch[#vg.ch - 1].l == "querer" and j > st.e then last.d = { en = "keep", o = true, n = true } end
	if (last.d.en == "do well" or last.d.en == "do badly") and j <= st.e then last.d = { en = "go", m = true }; last.x = nil; j = j - 1 end
	-- "é só esperar"
	if last.l == "ser" and #vg.ch == 1 and Tn(st, j) == "so" and Pick(E.VA(Tn(st, j + 1) or ""), "inf") and not C.subj then
		local vg2 = E.ReadVG(st, j + 1, {})
		if vg2 then vg.just = vg2; vg.last = vg2.last; vg.j = vg2.j; vg.me2 = true; vg.cl = vg2.cl; return vg end
	end
	if last.l == "ficar" and last.x and last.d.en == "keep" and (Tn(st, j) == "pouca" or Tn(st, j) == "pouco" or (E.N[Tn(st, j) or ""] or {}).key1) then last.d = { en = "get to", n = true } end
	if last.l == "cair" and not last.x and C.subj and ({ servidor = 1, server = 1, internet = 1, net = 1, jogo = 1, discord = 1 })[C.subj.key or ""] then last.d = { en = "go down", n = true }
	elseif last.l == "cair" and not last.x and (C.subj and C.subj.e and not C.subj.person or not C.subj and (E.NounAt(st, j) or DET[Tn(st, j) or ""] or Tn(st, j) == "nada")) then last.d = { en = "drop", n = true, u = true }
	elseif last.l == "cair" and not last.x and j > st.e and C.subj and (C.subj.person or C.subj.kind == "pro" and C.subj.key ~= "isso") then last.d = { en = "disconnect", n = true } end
	vg.last = last
	vg.pass = #vg.ch > 1 and last.t == "pp" and vg.ch[#vg.ch - 1].l == "ser"
	vg.j = j
	return vg
end

-- escreve o grupo do verbo e devolve o texto; mexe no sujeito quando é pergunta
function E.WriteVG(st, C, vg)
	local ch, v1, last = vg.ch, vg.ch[1], vg.last
	local t, p = v1.t, v1.p
	local q = C.q and not C.sub
	local subj, per = C.subj and C.subj.s, C.subj and C.subj.per
	local d = v1.d
	local out
	if vg.just then return E.Obj(st, C, vg, (q and "do we just " or "you just have to ") .. E.NonFin(vg.just.ch, 1, "base")) end
	-- sem conjugação: "pra tentar", "tomando banho"
	if t == "inf" or t == "ger" or t == "pp" and not subj then
		local f = t == "inf" and (C.ing and "ing" or "base") or t == "ger" and "ing" or "pp"
		out = E.NonFin(ch, 1, f)
		if vg.neg then out = "not " .. out end
		if vg.adv then out = vg.adv .. " " .. out end
		if vg.ja then out = "already " .. out end
		return E.Obj(st, C, vg, out)
	end
	-- ordem: "puxa o boss", "não puxa", "espera"
	local imper = false
	if not subj and not C.sub and not q and not C.inherit and (t == "pres" and p == 3 or t == "subj" and (p == 3 or p == 6) or t == "pres" and p == 6 and false) and not vg.adv2 then
		local nl = v1.l
		if not d.n and not (v1.x and v1.d.n) and not vg.ja then imper = true end
		if nl == "ir" and ch[2] and ch[2].t == "inf" then imper = false end
		if (nl == "esquecer" or nl == "demorar" or nl == "preocupar" or nl == "morrer") and vg.neg or nl == "lembrar" and not q then imper = true end
		if nl == "deixar" and vg.let then imper = true end
		if nl == "ficar" and (v1.x and not v1.d.t or not v1.x) then imper = true end
		if nl == "ir" and not ch[2] and vg.ja then imper = false end
	end
	if imper then
		if v1.l == "ir" and ch[2] and ch[2].t == "ger" then out = "keep " .. E.NonFin(ch, 2, "ing")
		elseif v1.l == "deixar" and vg.let then out = E.NonFin(ch, 1, "base")
		else out = E.NonFin(ch, 1, "base") end
		if vg.adv and vg.adv ~= "also" then out = vg.adv .. " " .. out end
		if vg.neg then out = "don't " .. out elseif vg.never then out = "never " .. out end
		if vg.yet then C.tail = "yet" end
		C.imper = true
		return E.Obj(st, C, vg, out)
	end
	-- vamos = let's
	if v1.l == "ir" and p == 4 and t == "pres" and not subj and not C.sub then
		if not q and not vg.neg and not vg.ja and not (ch[2] and (ch[2].d.s or ch[2].l == "poder" or ch[2].l == "conseguir" or ch[2].l == "morrer" or ch[2].l == "dar" or ch[2].d.n)) then
			if ch[2] then
				local neg = vg.adv and vg.adv .. " " or ""
				out = "let's " .. neg .. E.NonFin(ch, 2, "base")
			else out = "let's go" end
			C.imper = true
			return E.Obj(st, C, vg, out)
		elseif q and ch[2] and not C.wh then
			out = "should we " .. E.NonFin(ch, 2, "base")
			return E.Obj(st, C, vg, out)
		end
	end
	-- horas: "são 11 da noite" = "it's 11 PM"
	if v1.l == "ser" and not ch[2] and not subj and st.T[vg.j] and vg.j <= st.e and (st.T[vg.j].num or NUMW[Tn(st, vg.j) or ""]) and (p == 6 or Tn(st, vg.j + 1) == "hora" or Tn(st, vg.j + 1) == "horas") then
		local w = st.T[vg.j].num and st.T[vg.j].w or NUMW[Tn(st, vg.j)]
		local j = vg.j + 1
		if Tn(st, j) == "horas" or Tn(st, j) == "hora" then j = j + 1 end
		local pm = ""
		if Tn(st, j) == "de" and Tn(st, j + 1) == "a" then
			local x = Tn(st, j + 2)
			if x == "noite" or x == "tarde" then pm = " PM"; j = j + 3 elseif x == "manha" or x == "madrugada" then pm = " AM"; j = j + 3 end
		end
		vg.j = j; C.noit = true
		return "it's " .. (vg.ja and "already " or "") .. (w:gsub("[hH]$", ":00")) .. pm
	end
	-- existe: "tem um boss", "tem mago?", "não tem ninguém"
	if (v1.l == "ter" or v1.l == "haver") and not ch[2] and not v1.x and p == 3 and not subj and not C.wh and not C.rel or C.exist then
		return E.Exist(st, C, vg)
	end
	if v1.l == "ter" and not ch[2] and not v1.x and p == 3 and t == "pres" and not subj and C.whk == "onde" and not vg.neg then
		if C.sub then return E.Exist(st, C, vg) end
		local np = E.NP(st, vg.j, { obj = true })
		if np then vg.j = np.j; C.noit = true; return "can I find " .. (np.o or np.s) end
	end
	-- falta: "falta tank", "só falta 1"
	if v1.l == "faltar" and (p == 3 or p == 6) and not subj then
		local np = E.NP(st, vg.j, { obj = true, bare = true })
		local nxInf = Pick(E.VA(Tn(st, vg.j) or ""), "inf")
		if nxInf then np = nil end
		if nxInf then
			local vg2 = E.ReadVG(st, vg.j, { subj = nil })
			if vg2 then vg.j = vg2.j; vg.last = vg2.last; return E.Obj(st, C, vg, (q and "do we still have to " or vg.adv and vg.adv:find("still") and "we still need to " or "we just need to ") .. E.NonFin(vg2.ch, 1, "base")) end
		end
		if np then
			vg.j = np.j
			C.noit = true
			if np.time then return np.s .. (t == "pres" and " left" or " to go") end
			if not q and np.num == 2 and np.s:find("^%d") then return (vg.so and "just " or "") .. np.s .. " to go" end
			if np.kind == "num" then return (q and "still missing " or vg.so and "just " or "still ") .. np.s .. (q and "" or " more to go") end
			if np.wh then return np.s .. " are left" end
			local s = q and "do we still need " or vg.adv and vg.adv:find("still") and "we still need " or vg.so and "we just need " or t == "pret" and "we were missing " or "we need "
			return s .. (np.o or np.s)
		end
	end
	if v1.l == "acabar" and not ch[2] and not v1.x and not subj then
		local np = E.NP(st, vg.j, { obj = true })
		if np and np.mass then
			vg.j = np.j; C.noit = true
			return (q and "are we out of " or t == "pret" and "I'm out of " or "I ran out of ") .. np.s:gsub("^the ", ""):gsub("^my ", "")
		end
	end
	if not subj and C.wh and C.whk == "quando" and ({ abrir = 1, fechar = 1, comecar = 1, voltar = 1, reiniciar = 1, atualizar = 1, resetar = 1, terminar = 1, sair = 1 })[v1.l] and #ch == 1 then v1.d = setmetatable({ u = true, o = false }, { __index = v1.d }) end
	-- "chegou o healer", "quando vier as almas": o sujeito vem depois
	if not subj and (last.d.u or v1.d.u) and (p == 3 or p == 6) and not vg.cl then
		local np = E.NP(st, vg.j, {})
		if np and np.key == "nada" then vg.neg = nil end
		if np and np.key == "ninguem" then vg.neg = nil end
		if np and np.key == "nada" then local a1, j1 = E.AdjP(st, np.j); if a1 then np.s = "nothing " .. a1; np.j = j1 end end
		if np and not np.adjhead and not E.VerbHere(st, np.j, false, true) then
			subj, per = np.s, np.per
			vg.j = np.j
			C.vs = true
			C.noit = true
			if not C.wh then C.subj = np end
		end
	end
	-- "onde fica X", "qual é o preço", "como está o pvp": sujeito depois do ser/estar
	if not subj and C.wh and (v1.l == "ser" or v1.l == "estar" or v1.l == "ficar" or v1.l == "custar" or v1.l == "funcionar" or C.whk == "onde" and (v1.l == "ir" or v1.l == "vir" or v1.l == "sair" or v1.l == "parar" or v1.l == "nascer" or v1.l == "aparecer") and p ~= 1 and p ~= 4) and not ch[2] and C.whk ~= "quem2" then
		local np = E.NP(st, vg.j, {})
		if np and np.j then
			vg.j = np.j
			subj, per = np.s, np.per
			C.noit = true
			if v1.l == "ficar" then v1.l = "ser"; v1.d = { en = "be", s = true, n = true } end
		end
	end
	if C.subj and v1.l == "ser" and not ch[2] and (C.subj.s == "this one" or C.subj.s == "that one") then
		local nx = Tn(st, vg.j)
		if nx and DET[nx] and not C.sub and C.subjidx then C.subjtxt = C.subj.s:gsub(" one", "") end
	end
	local null = false
	if not subj and not (C.wh and C.whsubj) and not (C.rel and C.relsubj) then
		null = true
		if C.inherit and (p == C.inherit.p or C.inherit.per == ({ [1] = 1, [2] = 2, [3] = 3, [4] = 4, [6] = 6 })[p]) and not q then
			subj, per = "", C.inherit.per
		elseif p == 1 then subj, per = "I", 1
		elseif p == 2 then subj, per = "you", 2
		elseif p == 4 then subj, per = "we", 4
		elseif p == 6 then
			if q then subj, per = "you guys", 5 else subj, per = "they", 6 end
		else
			local ld = last.x and last.d or v1.d
			local you = q and not (last.d.u or v1.l == "custar" or v1.l == "valer" or v1.l == "funcionar" or v1.l == "dropar" or v1.l == "demorar" or v1.l == "parecer" or v1.l == "adiantar" or v1.l == "doer" or v1.l == "servir" or v1.l == "acabar" or v1.l == "bugar")
			local nxn = Tn(st, vg.j)
			if v1.l == "ser" and not ch[2] then
				-- "é mago?" = "are you a mage?"; "é boa?" = "is it good?"
				local e = nxn and E.Noun(nxn)
				you = q and e and e.p and true or false
			elseif v1.l == "estar" and not ch[2] and not v1.x then
				local a = nxn and E.IsAdjTok(st, vg.j) or E.IsAdjTok(st, vg.j + 1)
				you = q and not (a and not ({ ready = 1, lost = 1, tired = 1, dead = 1, alive = 1, busy = 1, free = 1, alone = 1, online = 1, stuck = 1, sick = 1, crazy = 1, drunk = 1 })[a])
			end
			if C.wh and (C.whk == "como" or C.whk == "onde") and not q and C.sub and v1.l ~= "ser" and v1.l ~= "estar" and v1.l ~= "ficar" then you = true end
			if C.sub and not q and not last.d.u and not (C.wh and v1.l == "ficar") and v1.l ~= "ser" and v1.l ~= "estar" and v1.l ~= "dar" and (t == "fsub" or t == "pres" or t == "isubj" or t == "subj") then you = true end
			if d.who then you = true end
			if last.l == "demorar" or last.l == "durar" or last.l == "chover" or last.l == "acontecer" or v1.l == "abrir" or v1.l == "comecar" or v1.l == "voltar" and C.whk == "quando" and false then you = false end
			if (t == "fsub" or t == "pres") and v1.l == "dar" and C.sub then you = true end
			local dar = v1.l == "dar" and ch[2] and v1 or ch[2] and ch[2].l == "dar" and ch[3] and ch[2]
			if dar and not C.sub then subj, per = "we", 4
			elseif ch[1].l == "poder" and ch[2] and ch[2].l == "ser" then subj, per = "it", 3
			elseif C.whk == "onde" and v1.l == "vender" then subj, per = "they", 6
			elseif you then subj, per = "you", 2
			elseif d.y and t == "pres" and (v1.l ~= "querer" or true) and not (v1.l == "querer") then subj, per = "you", 2
			elseif (d.w or ld.w) then subj, per = "we", 4
			elseif (d.t or ld.t) or v1.l == "querer" or v1.l == "saber" or (last.d.p) then subj, per = "they", 6
			elseif v1.l == "ter" and ch[2] and ch[2].t == "inf" then subj, per = "you", 2
			elseif v1.l == "estar" and ch[2] and not ch[2].d.u and ch[2].d.o == nil and not ch[2].d.n then subj, per = "they", 6
			else subj, per = "it", 3 end
			if vg.me and not q and (v1.l == "dar" or v1.l == "passar") then subj, per = "they", 6 end
		end
	end
	if null and v1.l == "querer" and p == 3 and t == "pres" and not q and not C.sub and not vg.neg and #st.out == 0 and not C.wh and not C.rel and not vg.cl and not C.inherit then
		return E.Obj(st, C, vg, E.NonFin(ch, 1, "base"))
	end
	per = per or 3
	-- "quero que você venha" = "I want you to come"
	if C.toinf then
		local s = C.subj and (C.subj.o or C.subj.s) or ({ I = "me", we = "us", they = "them", you = "you", ["you guys"] = "you guys" })[subj] or subj
		C.dropsubj = true
		return E.Obj(st, C, vg, s .. (vg.neg and " not" or "") .. " to " .. E.NonFin(ch, 1, "base"))
	end
	-- "alguém me ajuda" = "can someone help me"
	local any = C.subj and (C.subj.key == "alguem" or C.subj.anyq)
	local ask = C.ask or q
	if any and not C.sub then
		if (t == "pres") and not d.s and v1.l ~= "poder" and v1.l ~= "conseguir" and v1.l ~= "estar" and not (v1.l == "ir") and not d.h then
			C.subjtxt = "can " .. subj
			return E.Obj(st, C, vg, E.NonFin(ch, 1, "base"))
		end
		q = true
		C.ask = true
		subj = subj:gsub("^someone", "anyone"):gsub("^some ", "any ")
		if v1.l == "poder" or v1.l == "conseguir" then subj = subj:gsub("^anyone", "someone") end
	end
	-- "vende essa espada pra mim?"
	if q and null and t == "pres" and p == 3 and not C.wh and not ch[2] and v1.d.o and not v1.d.s and not v1.d.d and not vg.cl and E.HasForMe(st, vg.j) then
		return E.Obj(st, C, vg, "can you " .. E.NonFin(ch, 1, "base"))
	end
	-- "me passa a chave?" = "can you give me the key?"
	if q and null and vg.cl and t == "pres" and p == 3 and not C.wh and not d.s then
		return E.Obj(st, C, vg, "can you " .. E.NonFin(ch, 1, "base"))
	end
	-- eu/nós + presente de ação = combinar o que vai fazer ("eu puxo" = I'll pull)
	local f
	if t == "pres" and per == 1 and null and (v1.l == "vender" or v1.l == "comprar") and #ch == 1 and not vg.neg and not vg.cl and #st.out == 0 and not C.sub then
		return E.Obj(st, C, vg, v1.l == "vender" and "selling" or "buying")
	end
	if t == "pres" and (v1.l == "procurar" or v1.l == "buscar") and (per == 1 or per == 4) and not vg.neg and not ch[2] then
		f = { aux = Beg(per), rest = "looking" }
	elseif t == "pres" and (per == 1 or per == 4) and not d.s and not d.h and v1.l ~= "ir" and v1.l ~= "poder" and (not C.sub or C.mainlike) and not C.wh and not C.rel and not vg.neg and not vg.never and not (vg.adv and vg.adv:find("a")) and not C.habit and v1.l ~= "conseguir"
		and v1.l ~= "vir" and not (v1.l == "ficar" and ch[2]) then
		f = { aux = q and "should" or "will", rest = E.NonFin(ch, 1, "base") }
		if vg.ja then vg.ja = false; C.tail = not q and "in a sec" or nil end
	else
		-- "quem precisa" etc.
		v1.who = any
		f = E.Fin(ch, 1, t, per, q)
	end
	if C.wh and (C.whk == "como" or C.whk == "onde") and C.sub and null and p == 3 and t == "pres" and not (v1.l == "ser" or v1.l == "estar" or v1.l == "poder") then
		return E.Obj(st, C, vg, "to " .. E.NonFin(ch, 1, "base"))
	end
	if t == "pret" and Tn(st, vg.j) == "agora" and vg.j == st.e and not vg.neg and not q and not vg.adv then vg.adv = "just"; vg.j = vg.j + 1 end
	-- já / ainda não / nunca
	local adv = vg.adv
	if f.adv then adv = (adv and adv .. " " or "") .. f.adv end
	if vg.never then adv = (adv and adv .. " " or "") .. "never" end
	if q and vg.never and t == "pret" then adv = "ever"; f = { aux = per == 3 and "hasn't" or "haven't", rest = E.NonFin(ch, 1, "pp") } end
	if vg.never and t == "pret" and not q and f.main then f = { aux = per == 3 and "has" or "have", rest = E.NonFin(ch, 1, "pp") } end
	if vg.ja and t == "pret" and q and not f.aux then
		f = { aux = per == 3 and "has" or "have", rest = E.NonFin(ch, 1, "pp") }
		adv = nil
		if not (Tn(st, vg.j) == nil) then C.tail0 = nil end
		if E.HasBefore(st, vg.j) then adv = adv elseif v1.l ~= "fazer" then adv = "already" end
	elseif vg.ja then
		if vg.neg then C.tail = "anymore" else adv = "already" .. (adv and " " .. adv or "") end
	end
	if vg.yet then
		C.tail = "yet"
		if t == "pret" and f.main then f = { aux = per == 3 and "has" or "have", rest = E.NonFin(ch, 1, "pp") } end
	end
	if vg.even then adv = "even" .. (adv and " " .. adv or "") end
	if adv and adv:find("also") then adv = adv:gsub("also ?", ""):gsub(" $", ""); C.tail = C.tail or "too"; if adv == "" then adv = nil end end
	if vg.neg and adv and adv:find("still") then adv = adv end
	if vg.so and adv and (last.l == "ter" or v1.l == "ter" or t == "pres" and per == 3 and not d.s and v1.l ~= "ir" or v1.l == "poder" or v1.l == "conseguir") then adv = adv:gsub("just", "only") end
	if f.again then C.tail = C.tail or "again" end
	if C.inherit and subj == "" and f.aux == "will" and not vg.neg then f = { main = f.rest, t = "inf", comp = "" }; per = 6 end
	-- monta
	local whsubj = C.wh and C.whsubj or C.rel and C.relsubj
	local invert = q and not whsubj
	local a = adv and adv .. " " or ""
	if f.aux then
		local x = f.aux
		if f.manage and not vg.neg and not q then x = nil; out = a .. (per == 9 and "" or "managed to ") .. f.rest
		else
			if vg.neg then
				if x == "am" then x = invert and "aren't" or "am not" else x = NEGC[x] or x .. " not" end
			end
			if invert then
				C.aux = x
				out = a .. f.rest
			else out = x .. " " .. a .. f.rest end
			if x and f.aux == "will" and vg.neg and false then out = out end
		end
	elseif f.just then
		out = "just " .. E.Form(f.main:gsub("^just ", ""), "past")
		C.aux = q and "did" or nil
		if q then out = "just " .. f.main:gsub("^just ", "") end
	else
		local tt = f.t
		local past = tt == "pret" or tt == "impf" or tt == "isubj"
		if vg.neg or invert then
			local x = past and "did" or per == 3 and "does" or "do"
			if vg.neg then x = NEGC[x] end
			if invert then C.aux = x; out = a .. f.main .. f.comp
			else out = x .. " " .. a .. f.main .. f.comp end
		else
			out = a .. E.Form(f.main, past and "past" or per == 3 and "s" or "base") .. f.comp
		end
	end
	if null and subj and subj ~= "" or C.vs or (not C.subj and subj and subj ~= "") then
		if C.aux then out = C.aux .. " " .. subj .. " " .. out; C.aux = nil else out = subj .. " " .. out end
		C.implied = true
	end
	C.lastper, C.lastp = per, p
	C.lastsubj = subj
	return E.Obj(st, C, vg, out)
end
function E.HasForMe(st, j)
	for k = j, st.e - 1 do local n, x = Tn(st, k), Tn(st, k + 1); if n == "para" and (x == "mim" or x == "nohs" or x == "a" and Tn(st, k + 2) == "gente" or x == "eu") then return true end end
	return false
end
-- vem "antes" / "alguma vez" mais adiante? ("já fez essa dungeon antes?")
function E.HasBefore(st, j)
	for k = j, st.e do local n = Tn(st, k); if n == "antes" or n == "alguma" then return true end end
	return false
end
-- verbo separável e objeto: "turn_in" + it -> "turn it in"; "it" quando o português deixa subentendido
local OBJ_START = Set("o a os as um uma uns umas esse essa este esses essas isso isto aquilo aquele aquela tudo nada algum alguma alguem ninguem meu minha meus minhas seu sua seus suas nosso nossa mais outro outra todos todas todo toda qualquer cada muito muita muitos muitas pouco varios varias que quantos quantas quanto ele ela eles elas eu voce voces")
function E.Obj(st, C, vg, s)
	local d, l = vg.last.d, vg.last.l
	local cl = vg.cl
	if cl == "me" and C.lastper == 1 and not vg.me2 then cl = nil end -- (eu me perdi)
	if vg.last.t ~= "inf" and vg.ch[1].p == 1 and vg.me and not vg.me2 then cl = nil end
	if cl and cl ~= "" and l == "guiar" then s = s:gsub("lead the way", "guide"):gsub("leading the way", "guiding") end
	local j = vg.j
	local n = Tn(st, j)
	local link = j <= st.e and st.T[j] and (st.T[j].link or st.T[j].num)
	local np = false
	if j <= st.e and (link or n and (OBJ_START[n] or NUMW[n])) then np = true
	elseif n and j <= st.e then
		if not E.Match(st, j, C_ADV) and not E.Match(st, j, C_PREP) and not E.Match(st, j, C_CONJ) and not E.Match(st, j, C_INT) and not E.Match(st, j, C_VOC) and not E.FuncWord(n) then np = true end
		if E.Match(st, j, C_VOC) and j < st.e then np = true end
		if E.Match(st, j, C_MID) then np = true end
	end
	if n == "a" and Pick(E.VA(Tn(st, j + 1) or ""), "inf") then np = false end
	-- "isso"/"eu"/"ele" como objeto do verbo separável
	local sep = s:find("_", 1, true)
	-- de/para/em/com: o verbo não ficou sem objeto se for "fazer de/para"? ("fez pra mim" = did it for me)
	local obj
	if cl and cl ~= "" then
		if d.d then obj = np and cl or "it to " .. cl
			if l == "arrumar" or l == "arranjar" or l == "comprar" then obj = np and cl or "it for " .. cl end
			if l == "emprestar" or l == "mostrar" then obj = np and cl or "it to " .. cl end
		elseif d["2"] then obj = l == "explicar" and (np and "" or "it to " .. cl) or cl
			if l == "explicar" and np then C.after = "to " .. cl end
		elseif d.h2 or d.prep then obj = (d.prep or "for") .. " " .. cl
			if l == "pagar" then obj = cl end
			if l == "procurar" then obj = "for " .. cl end
		elseif (l == "comprar" or l == "fazer" or l == "trazer" or l == "pegar" or l == "vender" or l == "trocar") then obj = np and cl or "it for " .. cl
		elseif l == "dizer" or l == "falar" then s = s:gsub("say", "tell"):gsub("said", "told"):gsub("talk$", "tell"):gsub("talked$", "told"):gsub("saying", "telling"); obj = cl
		else obj = cl end
	elseif d.o and not vg.pass and not np and not C.rel and not C.noit and not (C.wh and C.whobj) and not vg.refl and not ((l == "puxar" or l == "jogar" or l == "rolar") ) then
		-- depois vem outro complemento? ("precisa ir" já foi tratado)
		if not ((n == "para" or n == "de") and Tn(st, j + 1) == "onde" or n == "que" or n == "se" or n == "como" or n == "onde" or n == "quem" or n == "quando" or n == "por" and l == "trocar") then
						if vg.last.t == "ger" and (l == "convidar" or l == "invitar") then obj = nil elseif not (l == "ter" and j <= st.e) then obj = (l == "chamar" or l == "convidar" or l == "invitar" or l == "invocar" or l == "sumonar" or l == "summonar" or l == "curar" or l == "ressar" or l == "ressuscitar" or l == "reviver" or l == "buffar") and ((C.lastper == 1 or C.lastper == 4) and "you" or "me") or "it"
				if l == "reviver" and s:find("let") then obj = nil end end
		end
	end
	if sep then
		if obj then s = s:gsub("_", " " .. obj .. " ", 1); obj = nil
		elseif np and (n == "ele" or n == "ela" or n == "isso" or n == "eles") then
			s = s:gsub("_", " " .. PRON[n][2] .. " ", 1); vg.j = j + 1
		else s = s:gsub("_", " ") end
	end
	if s:find("pass lead") then if cl and cl ~= "" then s = s:gsub("pass lead", "pass " .. cl .. " lead"); obj = nil end end
	if obj and obj ~= "" then s = s .. " " .. obj end
	-- preposição do inglês antes do objeto: "wait for the tank"
	if not cl and d.prep and (np or n == "por") and not (vg.last.x) then
		if n == "por" then vg.j = j + 1 end
		local a2 = n == "por" and Tn(st, j + 1) or n
		if not (a2 and E.Match(st, vg.j, C_ADV)) then s = s .. " " .. d.prep end
	elseif not cl and d.h2 and l == "procurar" and np then s = s .. " for"
	elseif l == "procurar" and not cl then s = s end
	C.np = np
	C.lastV = vg.last
	return s
end
-- "tem ...": there is / do you have
function E.Exist(st, C, vg)
	local t, q = vg.ch[1].t, C.q and not C.sub
	local j = vg.j
	local past = t == "pret" or t == "impf"
	local n = Tn(st, j)
	if n == "como" and Tn(st, j + 1) then
		-- "tem como me puxar?" = "can you summon me?"
		local vg2 = E.ReadVG(st, j + 1, { subj = nil })
		if vg2 and vg2.ch[1].t == "inf" then
			vg.j, vg.last, vg.cl, vg.me2 = vg2.j, vg2.last, vg2.cl, true
			C.ask = true
			if vg.neg and not q then return E.Obj(st, C, vg, "there's no way to " .. E.NonFin(vg2.ch, 1, "base")) end
			return E.Obj(st, C, vg, (past and "could you " or "can you ") .. E.NonFin(vg2.ch, 1, "base"))
		end
	end
	local np = E.NP(st, j, { obj = true, bare = true, any = q, neg = vg.neg, nopost = q })
	if not np then
		C.noit = true
		if q then return "do you have it" end
		return vg.neg and (past and "there wasn't any" or "there isn't any") or (past and "there was" or "there is")
	end
	vg.j = np.j
	C.noit = true
	C.lastV = vg.last
	local s = np.o or np.s
	local pl = np.num == 2 and not np.mass and not (np.s:find("^a "))
	-- lugar depois ("no grupo", "aqui") ou gente/monstro = existe
	local k = np.j
	local place = false
	local m = E.Match(st, k, C_ADV)
	if Tn(st, k) == "em" or m or Tn(st, k) == "que" or Tn(st, k) == "querendo" or Pick(E.VA(Tn(st, k) or ""), "ger") then place = true end
	local be = past and (pl and "were" or "was") or (pl and "are" or "is")
	if t == "fut" then return "there will be " .. s end
	if np.key == "lugar" and s == "a place" then s = "room" end
	if q and vg.neg and np.kind ~= "pro" then return be .. " there no " .. s:gsub("^an? ", ""):gsub("^some ", "") end
	if q then
		s = s:gsub("^some ", "any ")
		if np.person or place or np.kind == "pro" or np.key == "vaga" or np.key == "mob" or np.key == "lugar" then return be .. " there " .. s end
		return (past and "did you have " or "do you have ") .. s
	end
	if vg.neg then
		if np.kind == "pro" and np.o then return "there " .. NEGC[be] .. " " .. np.o end
		s = s:gsub("^an? ", ""):gsub("^any ", ""):gsub("^some ", "")
		if s:find("^the ") or s:find("^%d") then return "there " .. NEGC[be] .. " " .. s end
		return "there " .. be .. " no " .. s
	end
	local a = vg.adv and vg.adv .. " " or ""
	if vg.ja then a = "already " .. a end
	return "there " .. be .. " " .. a .. s
end

------------------------------------------------------------------------
-- a frase, da esquerda para a direita
------------------------------------------------------------------------
local WH = { quem = "who", qual = "which", quais = "which", onde = "where", quando = "when", como = "how", quanto = "how much", cade = "where" }
local ASK1 = Set("quem onde cade qual quais quantos quantas quanto")
local TAG = Set("certo ne neh nao ok hein")

function E.PrepNP(st, C, p, i)
	-- devolve texto, próximo índice
	local n = Tn(st, i)
	local wh = n == "quem" and "whom" or n == "onde" and "where" or n == "qual" and "which" or n == "quanto" and "how much" or nil
	local V = C.lastV
	local motion = V and V.d.m
	local a = n and E.VA(n)
	local inf = a and Pick(a, "inf")
	if p == "para" and n then
		local k, who = i + 1, PRON[n] and PRON[n][2]
		if n == "gente" then who = "us" elseif n == "a" and Tn(st, i + 1) == "gente" then who = "us"; k = i + 2 end
		if who and n ~= "nada" and n ~= "tudo" and n ~= "isso" and (Pick(E.VA(Tn(st, k) or ""), "inf") or Tn(st, k) == "nao" and Pick(E.VA(Tn(st, k + 1) or ""), "inf")) then
			local vg = E.ReadVG(st, k, { subj = nil })
			if vg then
				local s = E.Obj(st, { sub = true, rel = C.lastnp ~= nil or C.adjp }, vg, E.NonFin(vg.ch, 1, "base"))
				C.lastV = vg.last
				return "for " .. who .. (vg.neg and " not to " or " to ") .. s, vg.j
			end
		end
	end
	if n == "nao" and Pick(E.VA(Tn(st, i + 1) or ""), "inf") then
		local vg = E.ReadVG(st, i, { subj = nil })
		if vg then
			local C2 = { q = false, sub = true, lastper = 0 }
			local f = (p == "de" or p == "para" or p == "a") and "base" or "ing"
			local s = E.Obj(st, C2, vg, E.NonFin(vg.ch, 1, f))
			C.lastV = vg.last
			return (f == "base" and "to not " or ({ sem = "without not ", por = "for not " })[p] or p .. " not ") .. s, vg.j
		end
	end
	if inf and not (E.Noun(n) and Tn(st, i - 1) ~= p) or (CLIT[n or ""] and Pick(E.VA(Tn(st, i + 1) or ""), "inf")) or (MIDADV[n or ""] and Pick(E.VA(Tn(st, i + 1) or ""), "inf")) then
		local save = st.cs
		local vg = E.ReadVG(st, i, { subj = nil })
		if vg then
			local C2 = { q = false, sub = true, lastper = 0, rel = C.lastnp ~= nil or C.rel or C.adjp }
			vg.me2 = true
			local form = (p == "para" or p == "de" or p == "a" or p == "em") and "base" or "ing"
			local s = E.Obj(st, C2, vg, E.NonFin(vg.ch, 1, form))
			C.lastV = vg.last; C.np = C2.np
			local adv = vg.adv and vg.adv ~= "also" and vg.adv .. " " or ""
			local lead = ({ para = "to ", de = "to ", a = "to ", em = "to ", sem = "without ", por = "for ", com = "with ", antes = "before " })[p] or (p .. " ")
			st.cs = save
			return lead .. adv .. s, vg.j
		end
	end
	if n == "o" and p == "a" and Pick(E.VA(Tn(st, i + 1) or ""), "inf") and not E.Noun(Tn(st, i + 1)) then
		local vg = E.ReadVG(st, i + 1, { subj = nil })
		if vg then return "when " .. E.Obj(st, { sub = true }, vg, E.NonFin(vg.ch, 1, "ing")), vg.j end
	end
	if p == "a" and (n == "a" or n == "as") and st.T[i + 1] and i < st.e and st.T[i + 1].num or p == "a" and st.T[i] and st.T[i].num and not motion then
		local k = st.T[i].num and i or i + 1
		local w = st.T[k].w
		if w:find("h") or n == "as" then return "at " .. w:gsub("h$", ":00"):gsub("(%d)h(%d)", "%1:%2"), k + ((Tn(st, k + 1) == "horas" or Tn(st, k + 1) == "hora") and 2 or 1) end
	end
	if p == "para" and n == "gente" and C.v and (i == st.e or not E.HasVerb(st, i + 1) and Tn(st, i + 1) ~= "que") then return (V and V.d.d and "to" or "for") .. " us", i + 1 end
	-- "de" + advérbio de lugar: "de lá", "de onde"
	if wh then
		local pp = ({ de = "from", para = "to", com = "with", em = "in", por = "by" })[p] or p
		if wh == "where" then return (p == "de" and "from where" or "where"), i + 1 end
		return pp .. " " .. (wh == "which" and "which" or wh), i + 1
	end
	local np = E.NP(st, i, { obj = true, bare = p == "com" or p == "sem" or p == "para" and n and (E.N[n] or {}).l and not (E.N[n] or {}).z, afterPrep = true, neg = p == "sem", need = true })
	if not np then return nil end
	local o = np.o or np.s
	local e = np.e or {}
	if np.key == "comigo" then return o, np.j end
	local lead
	if p == "para" then
		if np.kind == "pro" then lead = V and (V.d.d or V.l == "falar" or V.l == "dizer" or V.l == "entregar") and V.l ~= "arrumar" and V.l ~= "comprar" and "to" or "for"
			if V and (V.l == "falar" or V.l == "dizer") then lead = "to" end
		elseif np.time or e.t then lead = "for"
		elseif np.key == "masmorra" or np.key == "raid" or np.key == "dg" or np.key == "dungeon" then lead = "for"
		elseif not V and not C.moving and not np.place0 and not (np.e and np.key == "casa") then lead = "for"
		elseif np.place and not (V and (V.d.o and not V.d.m and V.l ~= "levar" and V.l ~= "mandar" and V.l ~= "convidar" and V.l ~= "chamar")) or motion then lead = "to"
		elseif np.place and np.e and np.e.place then lead = "to"
		elseif V and V.d.d then lead = "to"
		else lead = "for" end
		if np.key == "casa" then return "home", np.j end
		if np.j == i + 1 and e.l and not e.z and not np.det and not ({ masmorra = 1, raid = 1, dg = 1, dungeon = 1, bg = 1, arena = 1, instancia = 1 })[np.key or ""] and np.num == 1 then o = "the " .. e.en end
		if np.person and np.num == 1 and not np.det and np.e and np.e.p and np.kind ~= "pro" and np.j == i + 1 and lead == "for" and (V or C.adjp) then o = E.Plural(np.e.en) end
	elseif p == "em" then
		if e.t then lead = (e.en == "day" or np.s:find("day")) and "on" or np.s:find("^this") and "" or np.s:find("^next") and "" or "in"
			if e.en == "minute" or e.en == "hour" or e.en == "second" then lead = "in" end
			if e.en == "time" or e.en == "moment" then lead = "at" end
		elseif e.z and (e.en:find("day$")) then lead = "on"
		elseif V and V.l == "adicionar" then lead = "to"
		elseif motion and np.place and V.l ~= "entrar" and V.l ~= "andar" then lead = "to"
		elseif e.o then lead = "on" elseif e.a then lead = "at"
		elseif np.person and not (e.P) then lead = "on"
		elseif np.kind == "pro" and np.key ~= "isso" and np.key ~= "tudo" then lead = "on"
		else lead = "in" end
	elseif p == "de" then
		if motion then lead = V.l == "sair" and np.place and "" or "from"
			if V.l == "voltar" or V.l == "vir" or V.l == "fugir" or V.l == "cair" then lead = "from" end
			if lead == "" and V.l == "sair" then lead = "" end
		elseif np.e and np.e.place or np.key == "brasil" then lead = "from"
		elseif C.adjp then lead = "of"
		elseif np.time then lead = "of"
		elseif V and (V.d.o or V.l == "dropar") and V.l ~= "ter" then lead = "from"
		else lead = "of" end
		if V and V.l == "jogar" then lead = "as" end
		if V and (V.l == "pular" or V.l == "descer") then lead = "off" end
	elseif p == "a" then lead = "to"
		if np.time then lead = "in" end
	elseif p == "por" then
		lead = np.kind == "pro" and "for" or np.place and "through" or e.t and "for" or np.kind == "num" and "for" or "for"
		if C.pass then lead = "by" end
	elseif p == "ate" then lead = (np.place or motion) and "to" or "until"
	else lead = p end
	return (lead ~= "" and lead .. " " or "") .. o, np.j, np
end
local PREP1 = { para = "para", em = "em", de = "de", a = "a", por = "por", com = "with", sem = "without", ate = "ate" }

function E.Segment(st, s, e, q)
	st.s, st.e, st.cs = s, e, s
	local T, out = st.T, {}
	local function Emit(x) if x and x ~= "" then out[#out + 1] = x end end
	local C
	local function New(sub, inherit) local was = C; C = { q = q and not sub, sub = sub, inherit = inherit, start = #out + 1, outer = sub and was and was.lastper or nil }; st.C = C end
	New(false)
	if q and e - s >= 2 and s >= 1 then
		local a, b = Tn(st, e - 1), Tn(st, e)
		local n = (a == "que" and (b == "horas" or b == "hora" or b == "nivel" or b == "level" or b == "classe" or b == "dia") or a == "o" and b == "que" or a == "qual" and E.Noun(b)) and 2 or (b == "onde" and not PREP1[a] or b == "quando" or b == "quanto" and a ~= "por") and 1 or 0
		if n > 0 and n == 2 and Tn(st, e - 2) and PREP1[Tn(st, e - 2)] then n = b == "horas" and Tn(st, e - 2) == "a" and 2 or 0 end
		if n > 0 and e - s >= n then
			local w = {}
			for k = s, e do w[#w + 1] = Tn(st, k) or "?" end
			local key = E.Canon(table.concat(w, " "))
			local free = not E.TM[key] and not E.TMQ[key]
			for k = s, e - n do if WH[Tn(st, k) or ""] or Tn(st, k) == "que" or Tn(st, k) == "sabe" or Tn(st, k) == "sabem" or Tn(st, k) == "e" or Tn(st, k) == "ou" then free = false end end
			if free then
				local mv = {}
				for k = e - n + 1, e do mv[#mv + 1] = T[k] end
				for k = e, s + n, -1 do T[k] = T[k - n] end
				for k = 1, n do T[s + k - 1] = mv[k] end
				if Tn(st, e) == "a" and n == 2 then T[e].n = "a" ; st.e = e - 1 end
			end
		end
	end
	-- certo?/né? no fim: a frase é afirmação e ganha ", right?"
	local tag
	if q and e > s and TAG[Tn(st, e) or ""] then
		local pv = Tn(st, e - 1)
		if not (pv == "eh" or pv == "esta" or pv == "deu" or pv == "ou" or pv == "tudo" or pv == "dar" or pv == "vai" or pv == "que") then
			tag = Tn(st, e) == "ok" and "ok" or "right"
			if Tn(st, e) == "hein" then tag = nil; st.e = e - 1 else st.e = e - 1; C.q = false; q = false end
		end
	end
	if e - s >= 2 and Tn(st, st.e) == "nao" and Tn(st, st.e - 1) ~= "ou" then
		for k = s, st.e - 2 do if Tn(st, k) == "nao" and E.HasVerb(st, k) then st.e = st.e - 1 break end end
	end
	-- fim da frase: "por favor", "pessoal", "kkk"
	local tails = {}
	local function CutTail()
		while st.e > st.s do
			local cut
			for len = 4, 1, -1 do
				local k = st.e - len + 1
				if k > st.s then
					local m, ml = E.Match(st, k, C_VOC)
					if not (m and ml == len) then m, ml = E.Match(st, k, C_INT); if m and not ({ ["por favor"] = 1, ["foda"] = 1, ["porra"] = 1, ["caralho"] = 1, ["lol"] = 1, ["haha"] = 1, ["xd"] = 1, ["obrigado"] = 1, ["valeu"] = 1, ["gg"] = 1, ["pow"] = 1, ["poxa"] = 1, ["caramba"] = 1, ["ne"] = 1, ["putz"] = 1 })[table.concat(m.w, " ")] then m = nil end end
					if m and ml == len then
						local pv = Tn(st, k - 1)
						-- "um amigo", "o cara", "pra caralho", "essa galera" não são chamamento
						if not (pv and (DET[pv] or PREP1[pv] or E.Adj(pv) and false or pv == "eh" or pv == "e" or pv == "que" or pv == "mais" or pv == "muita" or pv == "muito" or pv == "uns" or pv == "sou" or pv == "outro" or T[k - 1].num or NUMW[pv]))
							and not (m.c == "voc" and E.Match(st, k - 1, C_N)) then
							table.insert(tails, 1, m.v); st.e = k - 1; cut = true break
						end
					end
				end
			end
			if not cut and st.T[st.e].laugh then table.insert(tails, 1, "lol"); st.e = st.e - 1; cut = true end
			if not cut then break end
		end
	end
	CutTail()
	e = st.e
	local function Finish()
		if C.tail then Emit(C.tail); C.tail = nil end
		if C.after then Emit(C.after); C.after = nil end
	end
	-- trecho inteiro na memória
	local BRB = { brb = "I'll be right back", ["on my way"] = "I'm on my way", coming = "I'm coming" }
	local function Memory(i)
		local w, nums = {}, {}
		for k = i, st.e do
			local n = Tn(st, k)
			if not n then return nil end
			w[#w + 1] = n
			if T[k].num then nums[#nums + 1] = T[k].w end
		end
		local key = E.Canon(table.concat(w, " "))
		local r = q and E.TMQ[key] or E.TM[key]
		if not r and #nums > 0 then
			for k = i, st.e do if T[k].num then w[k - i + 1] = "#" end end
			key = E.Canon(table.concat(w, " "))
			r = q and E.TMQ[key] or E.TM[key]
			if r then local z = 0; r = r:gsub("#", function() z = z + 1; return nums[z] or "" end) end
		end
		if r then st.qmark = E.TMQ[key] ~= nil and q or nil; r = r:gsub("%?$", "") end
		return r
	end
	local i = s
	local guard = 0
	while i <= st.e do
		guard = guard + 1
		if guard > 200 then break end
		local t, n = T[i], Tn(st, i)
		local done = false
		local atStart = #out + 1 == C.start or C.lead
		if atStart and not C.subj and not C.v then
			st.cs = i
			if not C.wh and not C.rel then
				local r = Memory(i)
				if r and i > s and #out > 0 and BRB[r] and not C.lead then r = BRB[r] end
				if r and not (C.sub and #out > 0 and r:find("^%a+ it$")) then Emit(r); i = st.e + 1; done = true; C.v = true break end
			end
		end
		if t.punct or t.link and not n and false then Emit(t.w); i = i + 1; done = true
		elseif t.laugh then Emit("lol"); i = i + 1; done = true; if not C.v and not C.subj then C.lead = true; C.start = #out + 1 end end
		-- saudação / reação / chamamento no começo
		if not done and not (n == "bora" and i < st.e and (Pick(E.VA(Tn(st, i + 1) or ""), "inf") or Tn(st, i + 1) == "para" or E.NounAt(st, i + 1) and Tn(st, i + 1) ~= "a" and not E.Match(st, i + 1, C_VOC))) and atStart and not C.sub and not C.subj and not C.v then
			local m, k = E.Match(st, i, C_INT)
			local v, vk = E.Match(st, i, C_VOC)
			if v and i > s and #out > 0 and vk >= (k or 0) and i + vk <= st.e and not E.VerbHere(st, i + vk, false, true) and not PREP1[Tn(st, i + vk)] and not E.Adj(Tn(st, i + vk) or "") and Tn(st, i + vk) ~= "que" then
				Emit(v.v); i = i + vk; done = true; C.lead = true
			elseif m and (i + k > st.e or k >= 2 or not (E.Noun(n) or E.Adj(n) or n ~= "desculpe" and n ~= "desculpa" and E.VerbHere(st, i, false) or MIDADV[n] or n == "nao" or n == "bem" or n == "tipo" or n == "certo" or n == "entao" or n == "isso" or n == "olha" and Tn(st, i + 1) == "para")) then
				local nxv = Tn(st, i + k)
				if not (k == 1 and (n == "isso" or n == "nao") and i + k <= st.e) then
					Emit(m.v .. ((i + k <= st.e and not E.Match(st, i + k, C_VOC) and not (PREP1[Tn(st, i + k)] and Tn(st, i + k) ~= "a")) and "," or "")); C.greet = true; i = i + k; done = true; C.lead = true
				end
			end
		end
		-- "bora fazer bg" = "let's do some BGs"; "bora pvp?" = "want to PvP?"
		if not done and n == "bora" and atStart and i < st.e then
			local inf = Pick(E.VA(Tn(st, i + 1) or ""), "inf")
			local vg = inf and E.ReadVG(st, i + 1, { subj = nil })
			if vg then
				Emit(E.Obj(st, C, vg, "let's " .. E.NonFin(vg.ch, 1, "base"))); i = vg.j; done = true
				C.v = true; C.lastV = vg.last; C.lead = nil; C.imper = true
			elseif E.NounAt(st, i + 1) then
				local np = E.NP(st, i + 1, { obj = true, bare = true })
				if np then Emit((q and "want to do " or "let's do ") .. np.s); i = np.j; done = true; C.v = true; C.lead = nil end
			elseif Tn(st, i + 1) == "para" then Emit("let's go"); i = i + 1; done = true; C.v = true; C.lead = nil; C.lastV = { l = "ir", d = { m = true } }
			end
		end
		-- ligação: "mas", "porque", "acho que"
		if not done then
			local m, k = E.Match(st, i, C_CONJ)
			if m and (n == "como") and (C.v and C.lastV and not C.lastV.d.k and not E.HasVerb(st, i + 1) or not C.v and not E.HasVerb(st, i + 1)) then
				-- "como mago" = "as a mage"
				local np = E.NP(st, i + 1, { obj = true, bare = true })
				if np then Emit("as " .. (np.o or np.s)); i = np.j; done = true end
				m = nil
			end
			do local _, ka = E.Match(st, i, C_ADV); if m and ka and ka > k then m = nil end end
			if m and n == "se" and k == 2 and Tn(st, i + 1) == "nao" and i + 2 <= st.e and E.VerbHere(st, i + 2, false, true) then m, k = { w = { "se" }, v = { en = "if", s = true } }, 1 end
			if m and n == "como" and k == 1 then m = nil end
			if m and n == "so" and Tn(st, i + 1) == "se" then local a = E.VA(Tn(st, i + 2) or ""); if a and not Pick(a, "fsub") and a[1].p ~= 0 then m = nil end end
			if m and k == 1 and n == "se" and not atStart and i > st.cs and not (C.lastV and C.lastV.d.k) and E.VerbHere(st, i + 1, false, true) and C.subj and not C.v then m = nil end
			if m and (n == "ai" and k == 1) and not (atStart and i < st.e and E.HasVerb(st, i + 1)) then m = nil end
			if m and n == "entao" and i == st.e then Finish(); Emit("then"); i = i + 1; done = true; m = nil end
			if m and n == "quando" and (q and atStart and not C.lead or C.lastV and C.lastV.d.k and C.lastV.l ~= "ver") then m = nil end
			if m and n == "desde" and false then m = nil end
			if m then
				local per, p, subj = C.lastper, C.lastp, C.lastsubj
				local coord = (n == "e" or n == "ou" or n == "mas") and k == 1
				local wasInf = C.inf
				local hadV = C.v
				Finish()
				Emit(m.v.en)
				local inh = coord and n ~= "mas" and per and not C.implied2 and { per = per, p = p } or nil
				-- "querem ir e matar": o infinitivo continua
				local sub = m.v.s and true or false
				if n == "porque" and q and atStart and not C.v and #out == 1 then
					out[#out] = "why"; C = { q = true, wh = true, whk = "porque", start = #out + 1 }; st.C = C
				else
					local wasImp = C.imper
					New(sub, inh)
					if sub and (table.concat(m.w, " "):find("acho") or n == "certeza" or n == "parece") then C.mainlike = true end
					if coord and not sub and wasImp then C.wasImp = true end
					if per and not coord then C.inherit = nil end
				end
				i = i + k; done = true
				st.cs = i
				C.start = #out + 1
			end
		end
		-- expressão do meio
		if not done then
			local m, k = E.Match(st, i, C_MID)
			if m and (m.v:find("^wh") or m.v:find("^how") or m.v:find("^of ") or m.v:find("^for ")) then
				Emit(m.v); i = i + k; done = true
				if m.v ~= "what do you think" and m.v ~= "what do you guys think" and m.v ~= "how about" then C.wh, C.whk, C.whobj = true, m.v == "how" and "como" or m.v, true; if m.v == "which one is" then C.v = true end end
				C.whidx = #out
			end
		end
		-- pergunta: quem / qual / onde / quanto / o que
		if not done and not C.v or not done and C.lastV and C.lastV.d.k and (WH[n or ""] or n == "o" and Tn(st, i + 1) == "que" or n == "quantos" or n == "quantas" or n == "se" or n == "que") then
			local emb = C.v and C.lastV and C.lastV.d.k
			if n == "como" and (Tn(st, i + 1) == "faco" or Tn(st, i + 1) == "faz" or Tn(st, i + 1) == "fazemos" or Tn(st, i + 1) == "eu" and Tn(st, i + 2) == "faco") then
				local k = i + (Tn(st, i + 1) == "eu" and 3 or 2)
				local who = Tn(st, k - 1) == "faco" and "I" or Tn(st, k - 1) == "fazemos" and "we" or "you"
				if Tn(st, k) == "para" and Pick(E.VA(Tn(st, k + 1) or ""), "inf") then
					local vg = E.ReadVG(st, k + 1, { subj = nil })
					if vg then
						if emb then Finish(); New(true) end
						Emit((emb and "how to " or "how do " .. who .. " ") .. E.Obj(st, { sub = true }, vg, E.NonFin(vg.ch, 1, "base")))
						i = vg.j; done = true; C.v = true; C.lastV = vg.last; C.wh = true; if #st.out == 0 and not emb then st.addq = true end
					end
				end
			end
			if done then
			elseif n == "o" and Tn(st, i + 1) == "que" and not C.subj or emb and n == "o" and Tn(st, i + 1) == "que" then
				if emb then Finish(); New(true) end
				Emit("what"); i = i + 2; done = true
				if Tn(st, i) == "eh" and Tn(st, i + 1) == "que" then i = i + 2 end
				C.wh, C.whk, C.whobj = true, "oque", true
				-- "o que aconteceu" (o próprio "o que" é o sujeito)
				local a = E.VerbHere(st, i, false, true)
				if a and a.p == 3 and (LemmaV(a.l) or {}).u then C.whsubj = true end
			elseif n == "se" and emb then Emit("if"); New(true); i = i + 1; done = true
			elseif n == "que" and atStart and q and not emb and (E.NounAt(st, i + 1) or E.VerbHere(st, i + 1, false, true)) then
				Emit("what"); i = i + 1; done = true; C.wh, C.whk, C.whobj = true, "que", true
				if E.NounAt(st, i) then local np = E.NP(st, i, { nopost = true }); if np then Emit(np.s); i = np.j end end
			elseif (n == "quantos" or n == "quantas" or n == "quanto" and E.NounAt(st, i + 1) or (n == "qual" or n == "quais") and Tn(st, i + 1) ~= "eh" and Tn(st, i + 1) ~= "de" and (DET[Tn(st, i + 1) or ""] or E.NounAt(st, i + 1))) then
				if emb then Finish(); New(true) end
				if (n == "qual" or n == "quais") and DET[Tn(st, i + 1) or ""] then
					-- "qual o barco que vai..." = which boat goes...
					local np = E.NP(st, i + 1, {})
					if np and Tn(st, np.j) == "que" then Emit("which " .. (np.body or np.s:gsub("^the ", ""))); C.wh, C.whsubj, C.whk = true, true, "qual"; C.subj = nil; i = np.j + 1; C.whper = np.per
					elseif np then Emit("what's " .. np.s); i = np.j; C.v = true; C.wh = true end
				else
					local np = E.NP(st, i, { nopost = true })
					if np then Emit(np.s); i = np.j; C.wh, C.whk, C.whobj = true, n, true
						local a = E.VerbHere(st, i, false, true)
						if a and a.p == 3 and (n == "qual" or n == "quais") and np.num == 1 then
							local vv = E.ReadVG(st, i, { subj = np })
							if vv and (vv.j > st.e and not vv.last.d.o or vv.j <= st.e and E.NP(st, vv.j, { obj = true }) and not PRON[Tn(st, vv.j)]) then C.whsubj = true; C.whper = 3 end
						end
						if a and (a.p == 6 or a.p == 3) and ((LemmaV(a.l) or {}).u or a.l == "faltar") then C.whsubj = true; C.whper = 6 end
					end
				end
				done = C.wh
			elseif n and WH[n] and (n ~= "como" or not C.subj) then
				if emb then Finish(); New(true) end
				local w = WH[n]
				if n == "cade" then
					local np = E.NP(st, i + 1, {})
					if np then Emit("where " .. (np.per == 3 and "is " or np.per == 1 and "am " or "are ") .. np.s); i = np.j else Emit("where is it"); i = i + 1 end
					C.v = true; C.ask = true
				else
					C.wh, C.whk = true, n
					local qa = n == "quem" and Tn(st, i + 1) or nil
					if n == "quem" and i + 1 == st.e and (qa == "sao" or qa == "eh" or qa == "era" or qa == "foi") then
						local sb, be = qa == "sao" and "they" or "it", ({ sao = "are", eh = "is", era = "was", foi = "was" })[qa]
						w = (emb or C.sub) and "who " .. sb .. " " .. be or "who " .. be .. " " .. sb
						C.v = true; i = i + 1
					elseif n == "quem" then
						local a, k = nil, i + 1
						while CLIT[Tn(st, k) or ""] or MIDADV[Tn(st, k) or ""] or Tn(st, k) == "nao" do k = k + 1 end
						a = E.VerbHere(st, k, false, true)
						if a then C.whsubj = true
							if not q and a.t ~= "pret" and a.t ~= "impf" and not C.sub then w = "whoever" end
							if a.t == "fsub" or a.t == "subj" then w = "whoever" end
							if a.t == "fsub" and Tn(st, i - 1) == "de" then w = "whoever" end
							if a.l == "ser" and a.t ~= "fsub" and a.t ~= "subj" then C.whsubj = nil; C.whk = "quem"; if E.NP(st, k + 1, {}) then C.whsubj = nil else C.whsubj = true end end
						end
					elseif n == "qual" or n == "quais" then w = "which one"; if Tn(st, i + 1) == "eh" then w = "what" end; C.whobj = true
					elseif n == "quanto" then C.whobj = true end
					if #out + 1 == C.start and #out == 0 and not q and ASK1[n] and w ~= "whoever" then C.q = true; q = true; st.addq = true end
					Emit(w); i = i + 1
				end
				done = true
			end
		end
		-- "que": relativo, "que" depois de verbo, comparação
		if not done and n == "que" then
			if C.comp then Emit("than"); C.comp = nil; New(true); C.start = #out + 1; i = i + 1; done = true
				local np = E.NP(st, i, { obj = true })
				if np and np.j > st.e then Emit(np.o or np.s); i = np.j end
			elseif C.v or C.subj or C.wh then
				local V = C.lastV
				local nxv
				do local k = i + 1; while CLIT[Tn(st, k) or ""] or MIDADV[Tn(st, k) or ""] or Tn(st, k) == "nao" do k = k + 1 end; nxv = E.VerbHere(st, k, false, true) end
				if not C.v and C.subj and C.subj.kind == "pro" and nxv and C.subjidx and C.subj.per <= 6 and C.subj.key ~= "isso" and C.subj.key ~= "tudo" and C.subj.key ~= "alguem" and C.subj.key ~= "ninguem" then
					local sj = C.subj.s
					out[C.subjidx] = sj .. " " .. Beg(C.subj.per) .. (C.subj.num == 2 and " the ones who" or " the one who")
					local per = C.subj.num == 2 and 6 or 3
					New(true); C.rel, C.relsubj, C.relper = true, true, per
					C.start = #out + 1; i = i + 1; done = true
				elseif V and not C.np2 and (V.l == "querer" or V.l == "preferir" or V.l == "pedir") and not C.lastnp then
					New(true); C.toinf = true; i = i + 1; done = true; C.start = #out + 1
				elseif C.imper and V and not V.d.k and not V.d.h and (not C.lastnp or C.lastnp.kind == "pro") and nxv then
					Finish(); if #out > 0 then out[#out] = out[#out] .. "," end
					New(false); C.mainlike = true; C.start = #out + 1; i = i + 1; done = true; st.cs = i
				elseif C.lastnp then
					local np = C.lastnp
					Finish()
					if nxv and nxv.p ~= 1 and nxv.p ~= 4 and not (np.key == "o") then
						-- "o boss que dropa" (o nome é o sujeito)
						local own = nxv.p == 3 and np.per == 3 or nxv.p == 6 and np.per == 6 or np.per == 6 and np.person
						local kk = i + 1
						while CLIT[Tn(st, kk) or ""] or MIDADV[Tn(st, kk) or ""] or Tn(st, kk) == "nao" do kk = kk + 1 end
						local vv = E.ReadVG(st, i + 1, { subj = np })
						local objrel = vv and vv.last.d.o and #vv.ch > 1 and vv.ch[1].p == 3 and (vv.j > st.e or E.Match(st, vv.j, C_ADV) or PREP1[Tn(st, vv.j) or ""]) and (vv.ch[1].l == "precisar" or vv.ch[1].l == "ter" or vv.ch[1].l == "poder" or vv.ch[1].l == "dar" or vv.ch[1].l == "dever")
						if objrel then
							New(true); C.rel, C.relobj = true, true; C.subj = { s = "you", o = "you", per = 2, num = 1, kind = "pro" }; Emit("you"); C.subjidx = #out
						else
						Emit((np.person or np.kind == "pro") and "who" or "that")
						local per = np.per
						New(true); C.rel, C.relsubj, C.relper = true, true, (nxv.p == 6 or per == 6) and 6 or 3
						end
					elseif nxv then
						New(true); C.rel = true
					else
						Emit(np.s == "what" and "" or ""); New(true); C.rel = true
					end
					C.start = #out + 1
					i = i + 1; done = true
				else
					New(true); i = i + 1; done = true; C.start = #out + 1 -- "acho que" = I think
				end
			elseif (i == s or C.greet and atStart) and not q and not E.VerbHere(st, i + 1, false, true) and (E.NounAt(st, i + 1) or IsAdjTok(st, i + 1)) then
				-- "que espada linda!" = "what a beautiful sword"; "que difícil" = "how hard"
				local np = E.NounAt(st, i + 1) and E.NP(st, i + 1, { bare = true })
				if np then Emit("what " .. np.s); i = np.j else local a, j2 = E.AdjP(st, i + 1); Emit("how " .. a); i = j2 end
				done = true; C.v = true
			elseif i == s and (E.HasVerb(st, i + 1)) then
				Emit(#st.out > 0 and "because" or ""); New(true); i = i + 1; done = true
			else i = i + 1; done = true end
		end
		-- "não" sozinho
		if not done and n == "nao" then
			local vg = E.ReadVG(st, i, C)
			if not vg then
				if atStart and i < st.e and E.Match(st, i + 1, C_ADV) then Emit("not") elseif i == st.e and C.v then Emit("right") elseif i == st.e then Emit(#out > 0 and "not" or "no") else Emit("not") end
				i = i + 1; done = true
			end
		end
		-- "daqui (a) 5 minutos" = "in 5 minutes"
		if not done and n == "de" and Tn(st, i + 1) == "aqui" then
			local k = i + 2
			if Tn(st, k) == "a" then k = k + 1 end
			local np = (T[k] and k <= st.e) and E.NP(st, k, { nocoord = true })
			if np and np.time then Emit("in " .. np.s); i = np.j; done = true end
		end
		if not done and n == "nem" and C.v and C.neg and i < st.e and #out > 0 then
			local a = E.VerbHere(st, i + 1, false, true)
			local vg = a and a.p == 3 and E.ReadVG(st, i + 1, { subj = nil })
			if vg then Emit("or " .. E.Obj(st, { sub = true, rel = true }, vg, E.NonFin(vg.ch, 1, "base"))); i = vg.j; done = true end
		end
		if not done and n == "nem" and C.v and C.neg and E.NounAt(st, i + 1) then Emit("even"); i = i + 1; done = true end
		-- advérbio
		if not done then
			local m, k = E.Match(st, i, C_ADV)
			if m and k == 1 and (MIDADV[n] or n == "logo") and not C.v and E.ReadVG(st, i, C) then m = nil end
			if m and k == 1 and (INTENS[n] or n == "pouco" or n == "tanto") and (E.NounAt(st, i + 1) or IsAdjTok(st, i + 1)) then m = nil end
			if m and k == 1 and n == "bastante" and not C.v then m = nil end
			if C.v and (n == "muito" or n == "tao" or n == "bem" or n == "mais") and i < st.e then
				local x = ({ bem = n ~= "bem" and "well" or nil, mal = "badly", rapido = "fast", devagar = "slowly", tarde = "late", cedo = "early", perto = "close", longe = "far" })[Tn(st, i + 1) or ""]
				if x then
					local pre = ({ muito = C.neg and "very" or "really", tao = "so", bem = "really", mais = "more" })[n]
					if n == "mais" then x = ({ well = "better", badly = "worse", fast = "faster", late = "later", early = "earlier", close = "closer", far = "farther", slowly = "slower" })[x]; pre = nil end
					Emit((pre and pre .. " " or "") .. x); i = i + 2; done = true; m = nil
				end
			end
			if m and k == 1 and (n == "corrido" or n == "rapido" or n == "sozinho" or n == "juntos" or n == "direto" or n == "sozinha") and C.lastV and (C.lastV.l == "ser") then m = nil end
			if m and E.Match(st, i, C_PREP) then
				local m2, k2 = E.Match(st, i, C_PREP)
				if k2 > k and i + k2 <= st.e then m = nil end
			end
			if m and n == "ai" and k == 1 and C.lastnp and (C.lastnp.det == "this" or C.lastnp.det == "that") and i < st.e then m = nil; i = i + 1; done = true end
			if m and n == "ai" and k == 1 and atStart then m = nil; if i < st.e then i = i + 1; done = true end end
			if m and n == "para" and k == 2 and Pick(E.VA(Tn(st, i + 1) or ""), "inf") then m = nil end
			if m and not done then
				local v = m.v
				if (n == "ja" and k == 1) then v = "already" end
				if n == "so" and k == 1 then v = "just" end
				if n == "tambem" and not C.v and not C.subj then v = "also" end
				if n == "logo" and k == 1 and C.v then v = "already" end
				if n == "direto" and k == 1 and not (C.lastV and C.lastV.d.m) then v = "all the time" end
				if C.tail and (C.tail == "yet" or C.tail == "right away" or C.tail == "anymore") and false then Finish() end
				if C.v and C.lastV and C.lastV.l == "ficar" and C.lastV.d.en == "stay" and false then v = v end
				Emit(v); i = i + k; done = true
				if not C.v and not C.subj then C.lead = true end
				C.lastnp = nil
			elseif not done and n == "so" and not E.ReadVG(st, i, C) then
				Emit(C.v and "only" or "just"); i = i + 1; done = true
				C.lead = true
			elseif not done and (n == "ainda" or n == "ja" or n == "tambem" or n == "nunca" or n == "sempre") and not E.ReadVG(st, i, C) then
				Emit(({ ainda = "still", ja = "already", tambem = C.v and "too" or "also", nunca = "never", sempre = "always" })[n]); i = i + 1; done = true
			end
		end
		if not done and n == "mais" and C.neg and C.v and Pick(E.VA(Tn(st, i + 1) or ""), "inf") then C.tail = "anymore"; i = i + 1; done = true end
		-- "mais" / "muito" soltos
		if not done and C.v and (n == "mais" or n == "muito" or n == "tanto" or n == "bem" or n == "demais") and not E.NP(st, i, {}) and not E.AdjP(st, i) then
			Emit(({ mais = "more", muito = "a lot", tanto = "that much", bem = "well", demais = "too much" })[n]); i = i + 1; done = true
			if n == "mais" and Tn(st, i) == "que" then C.comp = true elseif n == "mais" and C.neg then out[#out] = "anymore" end
			if n == "mais" and Tn(st, i) == "de" and Tn(st, i + 1) == "o" and Tn(st, i + 2) == "que" then i = i + 2; C.comp = true end
		end
		if not done and (n == "de") and Tn(st, i + 1) == "o" and Tn(st, i + 2) == "que" then
			Emit("than"); i = i + 3; done = true
			local np = E.NP(st, i, { obj = true })
			if np and np.j > st.e then Emit(np.o or np.s); i = np.j else New(true) end
		end
		-- verbo
		if not done and not (C.v and not C.allow) then
			local vg = E.ReadVG(st, i, C)
			if vg then
				if #vg.ch == 1 and vg.ch[1].t == "pp" and (E.Adj(n) or C.subj) and not vg.neg then vg = nil end
			end
			-- "matar ele é fácil": infinitivo que é o sujeito
			if vg and vg.ch[1].t == "inf" and atStart and not C.sub and E.HasFinite(st, vg.j) then C.ing = true end
			if vg and C.subj and not C.wh and not C.rel and not q and C.subj.per == 3 or vg and C.subj and C.subj.per == 6 and not C.wh and not C.rel and not q then
				-- "5 minutos to ai": o verbo é de "eu", o que veio antes não é o sujeito
				local v1 = vg.ch[1]
				if v1.p == 1 and v1.t == "pres" and C.subj.kind ~= "pro" then out[#out] = out[#out] .. ","; C.subj, C.subjidx = nil, nil; vg = E.ReadVG(st, i, C) or vg end
			end
			if vg then
				local why = C.wh and C.whk
				if C.whsubj or C.relsubj then C.whper2 = C.whper or C.relper or 3 end
				if C.whsubj or C.relsubj then
					-- quem/que é o sujeito: o verbo concorda com ele
					local v1 = vg.ch[1]
					local save = C.subj
					C.subj = { s = "", per = C.whper2, num = 1 }
					local s1 = E.WriteVG(st, C, vg)
					C.subj = save
					Emit((s1:gsub("^ +", "")))
				else
					local s1 = E.WriteVG(st, C, vg)
					if C.toinf and C.subjidx then out[C.subjidx] = "" end
					if C.subjtxt and C.subjidx then out[C.subjidx] = C.subjtxt; C.subjtxt2 = true end
					if C.ask and C.subj and C.subjidx and not C.subjtxt and C.aux then
						local x = C.subj.s:gsub("^someone", (vg.ch[1].l == "poder" or vg.ch[1].l == "conseguir") and "someone" or "anyone"):gsub("^some ", "any ")
						out[C.subjidx] = C.aux .. " " .. x; C.aux = nil
					elseif C.aux and C.subjidx then
						out[C.subjidx] = C.aux .. " " .. out[C.subjidx]; C.aux = nil
					elseif C.aux then
						s1 = C.aux .. " " .. s1; C.aux = nil
					end
					Emit(s1)
				end
				C.neg = vg.neg
				C.nullcop = not C.subj and (vg.last.l == "estar" or vg.last.l == "ser") and not q
				C.v = true
				C.inf = vg.ch[1].t == "inf"
				C.pass = #vg.ch > 1 and vg.last.t == "pp" and vg.ch[#vg.ch - 1].l == "ser"
				C.lastV = C.lastV or vg.last
				C.lastV = vg.last
				C.lastnp = C.vs and C.subj or nil
				C.copula = (vg.last.l == "ser" or vg.last.l == "estar" or vg.last.l == "ficar" or vg.last.l == "parecer") and not vg.last.x
				if C.ask then st.addq = true end
				C.lead = nil
				if vg.j <= i then vg.j = i + 1 end
				i = vg.j
				done = true
				-- já com o verbo: complementos que são outro verbo ("saiu andando", "vi ele morrer")
				C.allow = nil
			end
		elseif not done and C.v and n and (CLIT[n] or n == "nao" or n == "ja") and i > st.cs and E.ReadVG(st, i, { subj = nil }) and E.ReadVG(st, i, { subj = nil }).ch[1].p ~= 0 then
			Finish()
			local wasSub = C.sub and not C.rel and not C.mainlike
			if wasSub and #out > 0 then out[#out] = out[#out] .. "," end
			New(false); C.start = #out + 1; st.cs = i; done = true
			if wasSub or C.start then C.q = q end
		elseif not done and C.v and n then
			local a = E.VA(n)
			if CLIT[n] and i < st.e and n ~= "o" and n ~= "a" and Pick(E.VA(Tn(st, i + 1) or ""), "ger") then a = E.VA(Tn(st, i + 1)) end
			local g = a and not E.Noun(n) and Pick(a, "ger", "inf")
			if g and (not E.Adj(n)) then
				-- "é melhor esperar" = to wait; "ouvi ele falando"
				local vg = E.ReadVG(st, i, { subj = nil })
				if vg then
					vg.me2 = true
					local C2 = { sub = true, rel = C.adjp }
					local sx = E.NonFin(vg.ch, 1, g.t == "ger" and "ing" or "base")
					sx = E.Obj(st, C2, vg, sx)
					if g.t == "inf" and not C.causal then sx = "to " .. sx end
					C.causal = nil
					Emit(sx); i = vg.j; done = true
					C.lastV = vg.last; C.adjp = nil; C.lastnp = nil; C.copula = nil
				end
			elseif a and not E.Noun(n) and not IsAdjTok(st, i) and not DET[n] and not PREP1[n] and E.VerbHere(st, i, false, true) and (E.VerbHere(st, i, false, true).p ~= 0) then
				-- outra oração sem ligação: "cliquei nele tinha uma quest"
				Finish()
				if C.sub and #out > 0 and not C.rel and not C.mainlike then out[#out] = out[#out] .. "," end
				New(false); C.start = #out + 1; st.cs = i
				done = true
				C.q = q
			end
		end
		-- "as 20h"
		if not done and (n == "as" or n == "a") and T[i + 1] and i < st.e and T[i + 1].num and (T[i + 1].w:find("h") or T[i + 1].w:find(":") or Tn(st, i + 2) == "horas") then
			local w = T[i + 1].w:gsub("[hH]$", ":00"):gsub("(%d)[hH](%d)", "%1:%2")
			Emit("at " .. w); i = i + 2; done = true
			if Tn(st, i) == "horas" then i = i + 1 end
		end
		-- "acho" solto no meio/fim
		if not done and n == "acho" and C.v then Emit("I think"); i = i + 1; done = true end
		-- "de quem precisar" = "for whoever needs it"
		if not done and (n == "de" or n == "para" or n == "com") and Tn(st, i + 1) == "quem" then
			local a = E.VerbHere(st, i + 2, false, true)
			if a and a.l ~= "ser" then
				local ever = a.t == "inf" or a.t == "fsub" or a.t == "subj"
				Emit((n == "com" and "with " or n == "para" and "for " or ever and "for " or "of ") .. (ever and "whoever" or "who"))
				Finish(); New(true); C.wh, C.whk, C.whsubj = true, "quem", true; C.start = #out + 1; i = i + 2; done = true
			end
		end
		if not done and (n == "de" or n == "para") and Tn(st, i + 1) == "onde" and Tn(st, i + 2) and Tn(st, i + 2) ~= "eh" and (C.v or atStart) then
			local a = E.VerbHere(st, i + 2, false, true) or PRON[Tn(st, i + 2)] or E.NounAt(st, i + 2) or DET[Tn(st, i + 2)]
			if a then
				if C.v then Finish(); New(true) end
				C.wh, C.whk = true, "onde"; if n == "de" then C.tail = "from" end
				if not C.sub and not q then C.q = true; q = true; st.addq = true end
				Emit("where"); C.start = #out + 1; i = i + 2; done = true
			end
		end
		-- preposição
		if not done then
			local m, k = E.Match(st, i, C_PREP)
			local p, pk
			if m and not PREP1[n] or m and k > 1 then p, pk = m.v, k elseif n and PREP1[n] then p, pk = PREP1[n], 1 end
			if p == "a" and pk == 1 and C.v and C.lastV and C.lastV.d.m and Tn(st, i + 1) and (E.N[Tn(st, i + 1)] or {}).l and (E.N[Tn(st, i + 1)] or {}).z then
			elseif p == "a" and pk == 1 and (E.NounAt(st, i + 1) or not Tn(st, i + 1) or E.Adj(Tn(st, i + 1) or "") or Tn(st, i + 1) == "gente" or T[i + 1] and T[i + 1].link) then p = nil end
			if p == "a" and pk == 1 and not (C.v and C.lastV and C.lastV.d.m and (E.N[Tn(st, i + 1) or ""] or {}).z) and not (DET[Tn(st, i + 1) or ""] or PRON[Tn(st, i + 1) or ""] or Pick(E.VA(Tn(st, i + 1) or ""), "inf") or T[i + 1] and T[i + 1].num) then p = nil end
			if p and i + pk > st.e then
				-- preposição no fim: advérbio
				local x = ({ para = "for", with = "with it", without = "without it", de = "of", em = "in", por = "for", a = "to" })[p] or p
				Emit(x); i = i + pk; done = true
			elseif p == "de" and C.copula and Tn(st, i + 1) and E.N[Tn(st, i + 1)] and E.N[Tn(st, i + 1)].m then i = i + 1; done = true
			elseif p then
				-- advérbio logo depois: "para aqui", "de lá", "até agora"
				local a, ak = E.Match(st, i + pk, C_ADV)
				if a and not DET[Tn(st, i + pk)] and not INTENS[Tn(st, i + pk)] then
					Emit((({ para = "to", em = "", de = "from", por = "around", ate = "until", a = "" })[p] or p) .. " " .. a.v); i = i + pk + ak; done = true
					out[#out] = out[#out]:gsub("^ ", "")
				else
					local s1, j2, np = E.PrepNP(st, C, p, i + pk)
					if s1 then
						if C.tail and (C.tail == "yet") then Finish() end
						Emit(s1); i = j2; done = true
						C.lastnp = np
						if not C.v and np and E.ReadVG(st, j2, C) == nil then C.lead = true end
						if not C.v then C.lead = true; C.start = C.start end
						C.adjp = nil
						if np == nil and not C.v then C.v = true end
						st.cs = i
					elseif Tn(st, i + pk) == "que" then Emit(({ de = "", em = "in", para = "so" })[p] or p); i = i + pk; done = true
					else Emit(({ para = "for", em = "in", de = "of", por = "for", a = "to", ate = "until" })[p] or p); i = i + pk; done = true end
				end
			end
		end
		-- adjetivo depois do verbo ou sozinho
		if not done and n then
			local a, j2, pp, comp = E.AdjP(st, i)
			local nounNext = a and E.NounAt(st, j2)
			if n == "primeiro" and C.v and not C.copula then a, j2 = "first", i + 1 end
			if a and (C.copula and not nounNext or not nounNext and not (E.Noun(n) and not C.copula)) and not DET[n] or a and not nounNext and C.copula then
				-- dois adjetivos: "ativo e bom"
				if n == "certo" and C.v and not C.copula then a = "right" end
				if n == "igual" and not C.copula then a = "like" end
				Emit(a); i = j2; done = true
				C.adjp = true; C.pred = true
				if comp then C.comp = true; if Tn(st, i) == "de" and Tn(st, i + 1) == "o" and Tn(st, i + 2) == "que" then i = i + 2 end end
				if not C.v then C.lastnp = nil end
				-- "bom demais"
			end
		end
		-- nome
		if not done then
			local after = C.v or C.rel and C.subj
			local subjnext = not after and n and not E.Noun(n) and not E.FuncWord(n) and i < st.e and (E.ReadVG(st, i + 1, { subj = {} }) ~= nil)
			local np = E.NP(st, i, { obj = after, need = subjnext, bare = C.v and not C.imper and not (C.lastnp and Tn(st, i - 1) and not PREP1[Tn(st, i - 1)] and C.lastV and C.lastV.l ~= "ser"), neg = C.neg, any = q and not C.wh and not C.v, nopost = not C.v and q or C.lastV and C.lastV.l == "deixar" })
			if np and C.v and C.lastV and C.lastV.l == "deixar" and #out > 0 then
				local a = E.VA(Tn(st, np.j) or "")
				if a and Pick(a, "inf") and not E.Noun(Tn(st, np.j)) then out[#out] = out[#out]:gsub("leave$", "let"):gsub("leaves$", "lets"):gsub("left$", "let"); C.causal = true end
			end
			if np and C.v and not np.wh then
				local k = np.j
				while MIDADV[Tn(st, k) or ""] or CLIT[Tn(st, k) or ""] or Tn(st, k) == "nao" do k = k + 1 end
				local a = Tn(st, k) ~= "a" and E.VerbHere(st, k, false, true)
				if a and a.p ~= 0 and (np.kind == "pro" or np.det == "the" or np.det == "this") and not C.np1 then
					Finish(); if C.sub and not C.rel and not C.mainlike and #out > 0 and not out[#out]:find(",$") then out[#out] = out[#out] .. "," end
					New(false); C.start = #out + 1; st.cs = i; after = false; C.lead = nil
				end
			end
			if np then
				local s1 = after and (np.o or np.s) or np.s
				if C.copula and np.kind == "pro" and np.o then s1 = np.o end
				if not C.v and q and not C.sub then s1 = s1:gsub("^some (%w)", "any %1") end
				if not C.v then
					-- sujeito (se vem verbo) ou só um nome
					local k = np.j
					while MIDADV[Tn(st, k) or ""] or CLIT[Tn(st, k) or ""] or Tn(st, k) == "nao" do k = k + 1 end
					if np.person and not np.det and np.num == 1 and np.e and not np.e.z and np.kind ~= "pro" and not np.both and k <= st.e then local a0 = E.VerbHere(st, k, false, true); if a0 and a0.p ~= 0 then np.s = "the " .. np.s; np.o = np.s; s1 = np.s end end
					C.subj = np
					st.C = C
					local a = E.VerbHere(st, k, false, true)
					if a and (a.t == "inf" and false) then a = nil end
					if not a and np.kind == "pro" and np.o and not E.HasFinite(st, np.j) and (np.key == "eu") then s1 = np.o end
					if a and a.t == "ger" then C.subj = np end
					if np.wh then C.wh, C.whobj, C.subj = true, true, nil end
					C.subjidx = np.wh and nil or #out + 1
				else
					if C.neg then s1 = s1:gsub("^some ", "any "):gsub("^someone$", "anyone") end
					if q and not C.wh then s1 = s1:gsub("^some (%w)", "any %1") end
					if C.lastV and C.lastV.l == "fazer" and np.e and not C.wh and (np.e.k or MAKE_OBJ[np.key or ""]) and #out > 0 then
						for k = #out, C.start, -1 do
							local x, c = out[k]:gsub("%f[%a]do$", "make"):gsub("%f[%a]do for (%a+)$", "make for %1"):gsub("%f[%a]do (%a+)$", "make %1"):gsub("%f[%a]doing$", "making"):gsub("%f[%a]did$", "made"):gsub("%f[%a]does$", "makes"):gsub("%f[%a]done$", "made")
							if c > 0 then out[k] = x break end
						end
					end
				end
				if C.v and np.person and not np.det and np.num == 1 and np.j > st.e and i > s and C.lastV and not C.lastV.d.o and not C.copula and np.e and not np.e.z
					and not ({ ter = 1, haver = 1, ser = 1, estar = 1, faltar = 1, procurar = 1, esperar = 1, jogar = 1, virar = 1 })[C.lastV.l] and not C.lastnp and Tn(st, i - 1) and not PREP1[Tn(st, i - 1)] then
					s1 = np.s:gsub("^an? ", ""); if #out > 0 then out[#out] = out[#out] .. "," end
				end
				if C.v and np.person and not np.det and np.num == 1 and np.j > st.e and (Tn(st, i - 1) == "ai" or Tn(st, i - 1) == "aqui") and #out > 0 and np.e and np.e.p then s1 = np.e.en; out[#out] = out[#out] .. "," end
				if C.v and C.nullcop and C.pred and (np.det == "this" or np.det == "the" or np.det == "my" or np.det == "that") and np.j > st.e and #out > 0 and Tn(st, i - 1) and not PREP1[Tn(st, i - 1)] then out[#out] = out[#out] .. "," end
				if C.copula then C.pred = true end
				-- "vi ele morrendo": o objeto é o sujeito do próximo
				Emit(s1)
				C.lastnp = np
				if np.key and ({ portal = 1, barco = 1, navio = 1, caminho = 1, zepelim = 1, trem = 1, summon = 1, voo = 1, carona = 1 })[np.key] then C.moving = true end
				C.copula = nil
				C.lead = nil
				i = np.j
				done = true
			end
		end
		-- sobrou
		if not done then
			local w, unk = E.Other(t, n or t.w)
			-- verbo com erro de digitação
			if n and unk then
				local fix = E.Typo(n)
				if fix and E.V[fix] then w, unk = E.V[fix].en:gsub("_", " "), false end
			end
			if E.FuncWord(n) and not unk then w = ({ e = "and", ou = "or", de = "of", o = "the", a = "the", os = "the", as = "the", se = "if", me = "me", te = "you", mais = "more", menos = "less", muito = "a lot", como = "how", eh = "is" })[n] or w end
			Emit(unk and "\2" .. w .. "\3" or w)
			i = i + 1
		end
		if C.lead and C.subj then C.lead = nil end
	end
	-- "vai lá, puxa" etc.
	Finish()
	local res = table.concat(out, " ")
	if C.ask then st.addq = true end
	for _, x in ipairs(tails) do res = res .. ((x == "lol" or x == "haha" or C.greet and not C.v and not res:find(",")) and " " or ", ") .. x end
	if tag then res = res .. ", " .. tag; st.addq = true end
	st.e = e
	return res
end
-- há verbo conjugado daqui até o fim do trecho?
function E.HasFinite(st, i)
	for k = i, st.e do
		local n = Tn(st, k)
		if n and not DET[n] and not PREP1[n] and not E.FW[n] or n == "eh" or n == "esta" or n == "estao" then
			local a = E.VerbHere(st, k, false, DET[Tn(st, k - 1) or ""] == nil and PREP1[Tn(st, k - 1) or ""] == nil)
			if a and a.p ~= 0 then return true end
		end
	end
	return false
end
function E.HasVerb(st, i)
	for k = i, st.e do
		if not DET[Tn(st, k - 1) or ""] and E.VerbHere(st, k, false, true) and not E.Noun(Tn(st, k)) then return true end
		if E.Match(st, k, C_CONJ) and k > i then return false end
	end
	return false
end

------------------------------------------------------------------------
-- texto -> pedaços; pedaços -> texto
------------------------------------------------------------------------
local EMOT = { "^[:;=xX8]%-?'?[%)%(DPpOo3|/%*%]%[]+", "^<3", "^[oO]%.[oO]", "^%-_+%-", "^%^_*%^", "^[tT]_[tT]", "^%*%-%*" }
function E.Tokens(text, links)
	local T, pos, sp = {}, 1, false
	local len = #text
	local function Add(t) t.sp = sp; sp = false; T[#T + 1] = t end
	while pos <= len do
		local ws = text:match("^[ \t\r\n]+", pos)
		if ws then sp = true; pos = pos + #ws
		else
			local k = text:match("^\1(%d+)\1", pos)
			if k then
				Add({ w = links[tonumber(k)], link = true }); pos = pos + #k + 2
			else
				local hit
				if sp or pos == 1 then
					for _, p in ipairs(EMOT) do
						local x = text:match(p, pos)
						if x and #x >= 2 and not text:find("^[%w\128-\255]", pos + #x) then hit = x break end
					end
				end
				if hit then Add({ w = hit, punct = true, emo = true }); pos = pos + #hit
				else
					local num = text:match("^%d+%-%d+%f[^%w\128-\255]", pos) or text:match("^[%+%-]?%d[%d%.,:/]*%d[%a%%]?[%a]?%f[^%w\128-\255]", pos) or text:match("^[%+%-]?%d[%a%%]?[%a]?%f[^%w\128-\255]", pos) or text:match("^%d+[hH]%d+", pos)
					if num then
						Add({ w = num, n = num:lower(), num = true, low = num }); pos = pos + #num
					else
						local w = text:match("^[%w\128-\255][%w\128-\255']*", pos)
						if w and w:find("^\226\128[\148\147\166\152\153\156\157]") then w = w:sub(1, 3); Add({ w = w, punct = true }); pos = pos + #w; w = nil
						elseif w then
							local q = w:find("\226\128", 1, true)
							if q and q > 1 then w = w:sub(1, q - 1) end
							w = w:gsub("'+$", "")
							if w == "" then w = text:sub(pos, pos) end
							-- palavra com hífen que não é português ("hard-core") fica inteira
							local hy = text:match("^[%w]+%-[%w%-]*%w", pos)
							if hy and #hy > #w and not E.KeepSplit(hy) then Add({ w = hy, low = hy:lower(), word = true, whole = true }); pos = pos + #hy
							else Add({ w = w, low = Lower(w), word = true }); pos = pos + #w end
						else
							local p = text:match("^[^%w%s\1\128-\255]+", pos) or text:sub(pos, pos)
							Add({ w = p, punct = true }); pos = pos + #p
						end
					end
				end
			end
		end
	end
	return T
end
function E.KeepSplit(hy)
	for w in hy:gmatch("[^%-]+") do
		local n = E.slang[Norm(w)] or Norm(w)
		if not (CLIT[n] or n == "lo" or n == "la" or n:find(" ") or E.Known(n) or E.VA(n)) then return false end
	end
	return true
end
function E.Run(text)
	E.Load()
	-- links, nomes e textos entre colchetes ficam como estão
	local links = {}
	local function Keep(l) links[#links + 1] = l; return "\1" .. #links .. "\1" end
	local t = text:gsub("|c%x%x%x%x%x%x%x%x|H.-|h.-|h|r", Keep):gsub("|cn[^:]*:|H.-|h.-|h|r", Keep):gsub("|H.-|h.-|h", Keep)
	t = t:gsub("%b[]", Keep):gsub("%b{}", Keep):gsub("<[^<>]+>", Keep)
	t = t:gsub("[%w]+%.[%w%./]*%a%a", function(u) if u:find("%.%a%a") and (u:find("^www") or u:find("%.com") or u:find("%.gg") or u:find("/")) then return Keep(u) end end)
	for _, n in ipairs(KnownNames()) do
		-- (nome que também é palavra comum só vale com maiúscula: "metal" x "Metal")
		t = t:gsub(NamePattern(n), function(x)
			if x:find("^%l") and E.Known(Norm(x)) then return nil end
			return Keep(x)
		end)
	end
	E.fixing = true
	local raw = E.Tokens(t, links)
	-- tudo em maiúsculas?
	local up, lowc = 0, 0
	for _, x in ipairs(raw) do if x.word and #x.w > 1 then if x.w:find("%l") then lowc = lowc + 1 else up = up + 1 end end end
	local caps = up > lowc and up >= 2
	-- "Costa do Crepúsculo", "Arroio dos Prados": nome de lugar ou de item fica inteiro
	if not caps then
		local k = 2
		local LOC = { atacando = 1, em = 1, no = 1, na = 1, pro = 1, pra = 1, para = 1, ate = 1 }
		while k <= #raw - 2 do
			local a, b, c, pv = raw[k], raw[k + 1], raw[k + 2], raw[k - 1]
			if a.word and c.word and pv.word and (a.w:find("^%u%l") or a.w:find("^\195[\128-\158]")) and (c.w:find("^%u%l") or c.w:find("^\195[\128-\158]")) and pv.w:find("^%l") and (b.low == "de" or b.low == "do" or b.low == "da" or b.low == "dos" or b.low == "das")
				and not E.MW[E.Key(a.low .. " " .. b.low .. " " .. c.low)] and (LOC[Norm(pv.low)] or not E.Known(Norm(a.low)) or not E.Known(Norm(c.low))) then
				raw[k] = { w = a.w .. " " .. b.w .. " " .. c.w, link = true, sp = a.sp }
				table.remove(raw, k + 2); table.remove(raw, k + 1)
			end
			k = k + 1
		end
	end
	-- por extenso
	local T = {}
	local total, laugh = 0, 0
	for _, x in ipairs(raw) do
		if x.word then
			total = total + 1
			if LG.IsLaugh(x.w) then
				x.laugh = true; x.n = "kkk"; T[#T + 1] = x
			else
				local ex = x.whole and x.low or E.Expand(x.w)
				if x.w == "OS" and #T > 0 and T[#T].punct then ex = "offspec" end
				-- "dá-me", "ajuda-lo" ficam em pedaços pela pontuação; aqui só palavras
				local first = true
				local REP = { sim = 1, nao = 1, em = 1, o = 1, ja = 1, muito = 1, bem = 1, bora = 1, vai = 1, calma = 1, isso = 1, so = 1, go = 1, corre = 1, puxa = 1, vamos = 1, oi = 1, uma = 1, um = 1, para = 1, ai = 1 }
				for w in ex:gmatch("%S+") do
					if first and #T > 0 and T[#T].n == w and not REP[w] and T[#T].word and #w > 1 then break end
					T[#T + 1] = { w = x.w, low = x.low, n = w, word = true, sp = first and x.sp or not first, allcaps = caps, part = not first, raw = true }
					first = false
				end
			end
		else T[#T + 1] = x end
	end
	for k, x in ipairs(T) do x.pos = k end
	E.Resolve(T)
	-- trechos: até a pontuação
	local st = { T = T, out = {}, s = 1, e = 0 }
	local pieces = {}
	local i = 1
	while i <= #T do
		if T[i].punct then
			local nextw = T[i + 1]
			pieces[#pieces + 1] = { s = T[i].w, sp = T[i].sp, punct = true, emo = T[i].emo }
			i = i + 1
		else
			local e = i
			while e < #T and not T[e + 1].punct do e = e + 1 end
			-- a frase termina em "?"
			local q, k = false, e + 1
			while k <= #T do
				if T[k].punct and not T[k].emo then
					local p = T[k].w
					if p:find("?", 1, true) then q = k == e + 1 or E.ShortTail(T, e + 2, k - 1) break end
					if p:find("[%.!;:%-]") then break end
				end
				k = k + 1
			end
			st.out, st.addq, st.qmark = pieces, nil, nil
			local s = E.Segment(st, i, e, q)
			pieces[#pieces + 1] = { s = s, sp = T[i].sp }
			local nx = T[e + 1]
			if st.addq and not q and not (nx and nx.w:find("[%?!%.:,;]")) then pieces[#pieces].s = s .. "?" end
			i = e + 1
		end
	end
	return E.Join(pieces, T), total
end
-- "..., certo?" / "..., pessoal?" / "..., né?": a pergunta é a parte de antes
function E.ShortTail(T, a, b)
	local n = 0
	if T[a] and (T[a].n == "pode" or T[a].n == "ok" or T[a].n == "certo" or T[a].n == "ne" or T[a].n == "beleza" or T[a].n == "e" or T[a].n == "esta" or T[a].n == "o") then return false end
	for k = a, b do if not T[k].punct then n = n + 1 end end
	return n <= 2 and n > 0
end
function E.Join(pieces, T)
	local r = ""
	for k, p in ipairs(pieces) do
		if p.s ~= "" then
			local sp = p.sp and k > 1
			r = r .. ((sp and r ~= "" and not r:find(" $")) and " " or "") .. p.s
		end
	end
	r = r:gsub("  +", " "):gsub(" ([,%.!%?;])", "%1"):gsub("^ ", ""):gsub(" $", ""):gsub(",+", ","):gsub(",([%?!])", "%1"):gsub(",(%.)", "%1")
	r = r:gsub("(t[ao][ko][eik]n?g?) long that much", "%1 this long"):gsub("(t[ao][ko][eik]n?g?) long a lot", "%1 a long time"):gsub("(t[ao][ko][eik]n?g?) long too much", "%1 too long"):gsub("(t[ao][ko][eik]n?g?s?) long more", "%1 longer")
	-- contrações: "I am" -> "I'm"
	r = r:gsub("(%a+) (%a+)", function(a, b) return nil end)
	for full, short in pairs(CONTR) do
		r = r:gsub("%f[%a]" .. full .. "( [%a\2])", short .. "%1")
	end
	r = r:gsub("%f[%a](%a+) (ha[vs]e?) (%a+)", function(a, h, b)
		local v = ({ I = "ve", you = "ve", we = "ve", they = "ve", he = "s", she = "s", it = "s" })[a]
		if v and (h == "have") == (v == "ve") and (b == "already" or b == "been" or b == "never" or b == "gotten" or b == "done" or b == "seen" or b == "gone" or b == "had" or b == "found" or b == "taken" or b == "made" or b == "won" or b == "lost" or b:find("[^e]ed$")) then
			return a .. "'" .. v .. " " .. b
		end
		return nil
	end)
	r = r:gsub("%f[%a]([Ii]t)'s to be", "%1 has to be")
	r = r:gsub("%f[%a](%a+)'s (an? %a+)", function(a, b) return nil end)
	r = r:gsub("%f[%a]i%f[%A]", "I"):gsub("%f[%a]i'm", "I'm")
	r = r:gsub("%f[%a]a ([aeiouAEI]%a+)", function(w)
		if w:find("^one") or w:find("^once") or w:find("^us[aei]") or w:find("^uni[^n]") or w:find("^eu") then return nil end
		return "an " .. w
	end)
	return r
end
-- palavras que mudam com o contexto: "e/é", "da/dá", "nos", "tão/estão", "no" inglês
function E.Resolve(T)
	local function N(i) local t = T[i]; return t and not t.punct and not t.link and t.n or nil end
	for i = 1, #T do
		local n = N(i)
		local pv, nx = N(i - 1), N(i + 1)
		if (n == "merda" or n == "bosta" or n == "porcaria" or n == "droga" or n == "lixo" or n == "porra") and nx == "de" and T[i + 2] and N(i + 2) and not DET[N(i + 2)] and E.Noun(N(i + 2)) and not (pv and E.VA(pv) and E.VA(pv)[1].p ~= 0) then
			T[i].n = n == "droga" and "droguento" or n == "porra" and "porrento" or n == "merda" and "merdento" or "bostento"; T[i + 1].drop = true
		end
		if n == "esta" and nx then
			local k = i - 1
			while N(k) == "nem" or N(k) == "so" or N(k) == "ja" or N(k) == "ate" do k = k - 1 end
			local x = N(k)
			if x == "devia" or x == "deve" or x == "deveria" or x == "devem" or x == "pode" or x == "poderia" or x == "podia" or x == "vai" or x == "vou" or x == "vao" then T[i].n = "estar" end
		end
		if n == "e" then
			if (pv == "isso" or pv == "ele" or pv == "ela" or pv == "voce" or pv == "qual" or pv == "onde" or pv == "quem" or pv == "quanto" or pv == "isto" or pv == "nao" or pv == "esse" or pv == "essa" or pv == "tudo")
				and nx and not PRON[nx] and not ((nx == "o" or nx == "a") and pv ~= "qual" and pv ~= "quem" and pv ~= "onde") then T[i].n = "eh"
			elseif (nx == "muito" or nx == "bem" or nx == "so" or nx == "que" or nx and E.Adj(nx) or nx == "um" or nx == "uma") and pv and not PREP1[pv] then
				-- "o healer e muito bom": sem outro verbo no trecho, é "é"
				local has = false
				local k = i
				while k > 1 and N(k - 1) do k = k - 1; if E.VA(N(k)) and not E.Noun(N(k)) and not E.Adj(N(k)) then has = true end end
				k = i
				while N(k + 1) do k = k + 1; local a = E.VA(N(k)); if a and a[1].p ~= 0 and not E.Noun(N(k)) and not E.Adj(N(k)) then has = true end end
				if not has and nx ~= "so" and nx ~= "que" and not (E.Adj(pv)) and E.Noun(pv) then T[i].n = "eh" end
			elseif not pv and (nx == "melhor" or nx == "verdade" or nx == "so" or nx == "facil" or nx == "dificil" or nx == "possivel" or nx == "isso" or nx == "capaz") then T[i].n = "eh" end
		elseif n == "de" and T[i + 1] and T[i + 1].part and N(i + 1) == "a" and T[i].low == "da" then
			local x = N(i + 2)
			if (not pv or pv == "nao" or pv == "todo" or pv == "mundo" or pv == "gente" or pv == "me" or pv == "te" or pv == "ja" or pv == "so" or pv == "se" or pv == "que" or pv == "ele" or pv == "ela" or pv == "voce")
				and not (pv == "que" and x and E.Noun(x)) then
				T[i].n = "dah"; T[i + 1].drop = true
			end
		elseif n == "nos" then
			local x = nx
			if x and E.Noun(x) and not (E.VA(x) and Pick(E.VA(x), "pres") and pv == nil) then T[i].n = "em"; T[i].nos = true
			elseif not pv and x and E.VA(x) then local a = Pick(E.VA(x), "pres", "pret", "impf"); if a and a.p == 4 then T[i].n = "nohs" end
			elseif pv and PREP1[pv] and not (x and E.VA(x) and Pick(E.VA(x), "inf")) then T[i].n = "nohs" end
		elseif n == "tao" then
			local a = nx and E.VA(nx)
			if a and Pick(a, "ger") or nx == "aqui" or nx == "ali" or nx == "la" or nx == "em" or not nx and pv == "eles" then T[i].n = "estao" end
		elseif n == "em" and T[i + 1] and T[i + 1].part and N(i + 1) == "o" and T[i].low == "no" and (not N(i + 2) or N(i + 2) == "em" and T[i + 2].low == "no") and (not pv or T[i - 1].low == "no" or T[i - 1].low == "oh") then
			T[i].n = "noen"; T[i + 1].drop = true
		elseif n == "em" and not nx and i > 1 and pv and T[i].low == "em" then T[i].drop = true -- ("em" = "hein")
		elseif n == "num" then
			T[i].n = nx and E.VA(nx) and not E.Noun(nx) and "nao" or "em"
			if T[i].n == "em" then T[i].num1 = true end
		elseif n == "mais" and not pv and nx and (PRON[nx] or E.VA(nx) and not E.Noun(nx) and not E.Adj(nx)) then T[i].n = "mas"
		end
	end
	for i = 2, #T do
		local x, a = T[i], T[i - 1]
		if x.word and (x.w:find("^%u%l") or not Big("pt_en", x.n) and not PT1.en[x.n] and not Big("en_pt", x.n) and not E.Typo(x.n) and not x.n:find("s$") and not x.n:find("inh[oa]$")) and not x.allcaps and a.word and (a.n == "o" or a.n == "a") and i > 2 and #x.n > 3 and not E.Known(x.n) and not E.Noun(x.n) and not E.VA(x.n) and not E.Adj(x.n) then a.drop = true end
	end
	local k = 1
	while k <= #T do
		if T[k].drop then table.remove(T, k)
		elseif T[k].nos then T[k].nos = nil; table.insert(T, k + 1, { w = "os", low = "os", n = "os", word = true, sp = true, part = true }); k = k + 1
		elseif T[k].num1 then T[k].num1 = nil; table.insert(T, k + 1, { w = "um", low = "um", n = "um", word = true, sp = true, part = true }); k = k + 1
		else k = k + 1 end
	end
	for i, x in ipairs(T) do x.pos = i end
end

-- acabamento: jeitos de falar que só dá para ver com a frase pronta
local POL = {
	{ "(H?h?)ow much does (.-) cost to ([^%?]+)%?", "%1ow much does %2 to %3 cost?" },
	{ "(ow much do you want) in ", "%1 for " }, { "(I'll give you %d+ gold for) h[ei][rm]%f[%A]", "%1 it" }, { "(I'll give you %d+[gs] for) h[ei][rm]%f[%A]", "%1 it" },
	{ "Do you do a portal", "Can you make a portal" }, { "do you do a portal", "can you make a portal" }, { "Do you guys do a portal", "Can you guys make a portal" }, { "do you guys do a portal", "can you guys make a portal" }, { "Do you do portal%f[%A]", "Can you make a portal" }, { "do you do portal%f[%A]", "can you make a portal" },
	{ "amage is bigger", "amage is higher" }, { "evel is bigger", "evel is higher" },
	{ "(%a+)'s already getting here", "%1's almost here" }, { "(%a+)'re already getting here", "%1're almost here" }, { "'m already getting here", "'m almost there" },
	{ "([Ii]f you need [^,]+), invite me%f[%A]", "%1, let me know" }, { "([Ii]f you guys need [^,]+), invite me%f[%A]", "%1, let me know" }, { "([Ii]f you need it), invite me%f[%A]", "if you need anything, let me know" },
	{ "([Ii]f [^,]+ dies, I'll rez) you%f[%A]", "%1 them" },
	{ "(e's [^,%.]+), you can trust me", "%1, you can trust him" }, { "(She's [^,%.]+), you can trust him", "%1, you can trust her" }, { "(she's [^,%.]+), you can trust him", "%1, you can trust her" },
	{ "(an I trust) me%f[%A]", "%1 you" }, { "(on't trust) me%f[%A]", "%1 them" },
	{ "Do you do it for (%d)", "Can you do it for %1" }, { "do you do it for (%d)", "can you do it for %1" },
	{ "('ll be) right back, brb", "%1 right back" }, { "([Hh])ere it's (%d+ [AP]M)", "it's %2 here" },
	{ "eave it to tomorrow", "eave it for tomorrow" }, { "( wonder if [^%?]+)%?", "%1" },
	{ "inally I got to (%d)", "inally hit %1" }, { "(%d+ levels? to go) for (%d)", "%1 until %2" }, { "at level (%d)", "level %1" },
	{ "do you do this one%f[%A]([^%?])", "to do this one%1" }, { "(know how) do you do", "%1 to do" },
	{ "the (%d) other%f[%A]", "the other %1" }, { "([Ll])iked to play", "%1iked playing" }, { "eally liked to (%a+)", "eally liked to %1" },
	{ "or people to start", "or us to start" }, { "a tank for people to", "a tank for us to" },
	{ "'ll have (%a+) and I'll be right back", "'m going to have %1, brb" }, { "and I'll be right back", "and I'll be right back" },
	{ "(who [%a]+)'re lol", "%1 are lol" }, { "%f[%a]an Alliance$", "the Alliance" }, { "%f[%a]an Alliance([%.,%?!%)])", "the Alliance%1" }, { "levels (%d+)%f[%D]", "level %1s" }, { "level (%d+)s([%-/])", "levels %1%2" },
	{ "How (crappy) a ", "What a %1 " }, { "How (shitty) a ", "What a %1 " }, { "Do a (table)", "Make a %1" }, { "do a (table)", "make a %1" }, { "%f[%a]to entrance%f[%A]", "to the entrance" }, { "xplain it to me (%a+)", "xplain to me %1" },
	{ "Pass to me I (%a+)", "Pass it to me, I'll %1 it" }, { "where to sell th", "where they sell th" },
	{ "(%a+) of the damn%f[%A]", "fucking %1" }, { "I screwed up for ", "I don't give a shit about " }, { "%f[%a]to not (%a+)", "not to %1" }, { "to go for me to ", "to go until I " }, { "hich level", "hat level" },
	{ "akes long to", "akes a while to" }, { "I'll come back in (%d)", "I'll be back in %1" }, { "I'll come back in a", "I'll be back in a" }, { "you saved it$", "you saved me" }, { "you saved it([!%.,])", "you saved me%1" },
	{ "%f[%a]a same%f[%A]", "the same" }, { "ook long to", "ook a while to" }, { "([Dd]o you guys need .-) still%?", function(x) return (x:gsub("need", "still need", 1)) .. "?" end },
	{ "([Mm])ore one%f[%A]", "%1ore" }, { "o you want to me ", "o you want me to " },
}
function E.Polish(r)
	for _, p in ipairs(POL) do r = r:gsub(p[1], p[2]) end
	return r
end

-- a frase já está em inglês? (nenhuma palavra só do português)
function E.IsEnglish(text, det)
	E.Load()
	local en, pt = 0, 0
	for w in text:gsub("|c%x+|H.-|h.-|h|r", " "):gsub("|cn[^:]*:|H.-|h.-|h|r", " "):gsub("%b[]", " "):gsub("%b<>", " "):gmatch("[%a\128-\255]+") do
		local n = Norm(w)
		if not LG.IsLaugh(w) and #n > 1 then
			local e = Big("en_pt", n) or DICT.en[n] or (E.N[n] or {}).keep
			local x = E.slang[n]
			local p = w:find("[\128-\255]") or (E.N[n] and not E.N[n].keep and E.N[n].en ~= n) or E.A[n] or E.V[n] or E.M[n] or E.W[n] or PRON[n] and n ~= "me" and n ~= "a" or E.VA(n) and not E.VA(n)[1].weak or x and x ~= n
			if p and (not e or PRON[n] and n ~= "me" and n ~= "a" and #n > 2) then pt = pt + 1 elseif e and not p then en = en + 1 end
		end
	end
	return pt == 0 and (en >= 2 or det == "en" and en >= 1)
end
LG.IsEnglish = E.IsEnglish

-- texto pronto e texto da prévia (desconhecidas em cinza)
function LG.PtToEn(text)
	local r, total = E.Run(text)
	if type(r) ~= "string" or r == "" then return nil end
	local unknown = {}
	for w in r:gmatch("\2(.-)\3") do unknown[#unknown + 1] = Norm(w) end
	local function Up(x)
		x = x:gsub("^([\2]?)(%l)", function(a, b) return a .. b:upper() end)
		return (x:gsub("([%.%?!][ ]+)([\2]?)(%l)", function(a, b, c) return a .. b .. c:upper() end))
	end
	r = Up(E.Polish(Up(r)))
	-- risada e "brb" ficam minúsculas depois de ponto
	r = r:gsub("([%.%?!] )Lol%f[%A]", "%1lol"):gsub("^Lol$", "lol"):gsub("^Lol ", "lol ")
	local view = r:gsub("\2(.-)\3", "|cff8a8a8a%1|r")
	local res = r:gsub("[\2\3]", "")
	return res, view, math.max(total - #unknown, 0), unknown
end
end
BuildPTEN()
function LG.Translate(text, lang)
	if type(text) ~= "string" or not Plain(text) then return nil end
	local trimmed = text:gsub("^[ \t\r\n]+", ""):gsub("[ \t\r\n]+$", "")
	if trimmed == "" or trimmed:sub(1, 1) == "/" then return nil end
	local ph = PhraseFor(trimmed, lang)
	if ph then LG.lastUnknown = {}; return ph, ph, 99, true end
	if lang == "en" then
		local ok, r, v, k, unk = pcall(LG.PtToEn, trimmed)
		if ok and r then LG.lastUnknown = unk; return r, v, k, false end
		LG.lastError = not ok and r or nil
	end
	-- links (itens, missões) ficam como estão
	local links = {}
	local t = trimmed:gsub("|c%x%x%x%x%x%x%x%x|H.-|h.-|h|r", function(l) links[#links + 1] = l; return " \1" .. #links .. "\1 " end)
	t = t:gsub("|H.-|h.-|h", function(l) links[#links + 1] = l; return " \1" .. #links .. "\1 " end)
	for _, n in ipairs(KnownNames()) do
		t = t:gsub(NamePattern(n), function() links[#links + 1] = n; return " \1" .. #links .. "\1" end)
	end
	local toks = {}
	for tok in t:gmatch("[^ \t\r\n]+") do
		local n, tr = tok:match("^\1(%d+)\1(" .. PUNCT .. "*)$")
		if n then
			toks[#toks + 1] = { link = links[tonumber(n)] .. (tr or "") }
		else
			local lead, core, trail = tok:match("^(" .. PUNCT .. "*)(.-)(" .. PUNCT .. "*)$")
			toks[#toks + 1] = { lead = lead or "", core = core or tok, trail = trail or "" }
		end
	end
	local out, prev, known, unknown = {}, {}, 0, {}
	-- começo de trecho (frase ou depois de vírgula) e se o trecho é pergunta (termina em "?")
	local cStart, qOf = {}, {}
	do
		local startNext = true
		for j = 1, #toks do
			cStart[j] = startNext
			local tr = toks[j].trail or ""
			startNext = tr:find("[,%.!%?;:]") ~= nil
		end
		local cur = false
		for j = #toks, 1, -1 do
			local tr = toks[j].trail or ""
			if tr:find("[%.!%?]") then cur = tr:find("?", 1, true) ~= nil end
			qOf[j] = cur
		end
	end
	local i = 1
	-- "Bicho, ..." / "Mano, ...": chamamento (não é o monstro)
	local voc = LD.VOCATIVE and LD.VOCATIVE[lang]
	local first = toks[1]
	if voc and first and not first.link and first.trail:find(",", 1, true) and voc[Norm(first.core)] then
		local w = first.lead .. voc[Norm(first.core)] .. first.trail
		out[1], prev[1] = w, w
		known, i = 1, 2
	end
	while i <= #toks do
		local tk = toks[i]
		local done = false
		if tk.link then
			out[#out + 1], prev[#prev + 1] = tk.link, tk.link
			i, done = i + 1, true
		else
			-- expressão de n palavras começando em j (pontuação no meio corta)
			local function Match(j, n)
				if j + n - 1 > #toks then return nil end
				local parts = {}
				for k = j, j + n - 1 do
					local x = toks[k]
					if x.link or (k < j + n - 1 and x.trail ~= "") or (k > j and x.lead ~= "") then return nil end
					parts[#parts + 1] = Norm(x.core)
				end
				local key = table.concat(parts, " ")
				if lang == "en" and cStart[j] and qOf[j] and PT2Q[key] then return PT2Q[key] end
				return PT2[lang][key]
			end
			local function Longest(j)
				for n = 5, 2, -1 do if Match(j, n) then return n end end
				return 0
			end
			for n = 5, 2, -1 do
				if not done and i + n - 1 <= #toks then
					local hit = Match(i, n)
					-- não rouba a palavra de uma expressão maior que começa dentro desta
					-- ("por aí | não vale a pena")
					if hit then
						for k = i + 1, i + n - 1 do
							local m = Longest(k)
							if m > n and k + m - 1 > i + n - 1 then hit = nil break end
						end
					end
					if hit then
						-- "precisam trocar a spec" = "need to change spec" (expressão que começa com infinitivo)
						local k0 = Norm(tk.core)
						if lang == "en" and (k0:find("..[aei]r$") or k0 == "ir" or k0 == "ser" or k0 == "ver" or k0 == "dar" or k0 == "ter")
							and #out > 0 and TO_BEFORE[(out[#out]:match("(%a+)%W*$") or ""):lower()] and not hit:find("^to ") then
							hit = "to " .. hit
						end
						local w = tk.lead .. hit .. toks[i + n - 1].trail
						out[#out + 1], prev[#prev + 1] = w, w
						known = known + n
						i, done = i + n, true
					end
				end
			end
		end
		if not done then
			local low = Lower(tk.core)
			local nk = Norm(tk.core)
			local g = PTACC[lang][low] or PT1[lang][nk] or PT2[lang][nk] or (LG.IsLaugh(tk.core) and LAUGH[lang]) or nil
			g = ContextSensePT(toks, i, nk, lang, g)
			-- pergunta começando assim: "consegue fazer?" = "can you make?"
			if lang == "en" and cStart[i] and qOf[i] and PT2Q[nk] then g = PT2Q[nk] end
			-- pedido no começo: "pode puxar" = "you can pull"; "vai lá" = "go there" (não "will")
			if lang == "en" and cStart[i] and not qOf[i] then
				local nx1 = toks[i + 1]
				local nk1 = nx1 and not nx1.link and Norm(nx1.core) or ""
				if nk == "pode" then g = "you can"
				elseif nk == "podem" then g = "you guys can"
				elseif nk == "vai" and not nk1:find("[aei]r$") then g = "go" end
			end
			if lang == "en" and cStart[i] then
				local nx1 = toks[i + 1]
				local nk1 = nx1 and not nx1.link and Norm(nx1.core) or ""
				-- "tá, segue então" = "ok, ..." (o "tá" sozinho é concordar)
				if (nk == "ta" or nk == "taa") and (i == #toks or tk.trail:find("[,%.!]")) then g = "ok" end
				-- "tem um boss lá trás" = "there's a boss"; "tem mana?" continua "do you have"
				if nk == "tem" and THERE_PT[nk1] then g = qOf[i] and "is there" or "there's" end
				-- "brincadeira" sozinha = "just kidding"
				if nk == "brincadeira" and #toks == 1 then g = "just kidding" end
			end
			-- "invocar ele" = "summon him"; "convidar eu" = "invite me"
			if lang == "en" and OBJ_EN[nk] and i > 1 then
				local p1 = toks[i - 1]
				if p1 and not p1.link and p1.trail == "" then
					local k1 = Norm(p1.core)
					if k1:find("..[aei]r$") or OBJ_VERB[k1] then g = OBJ_EN[nk] end
				end
			end
			-- "para entrar" = "to join" (para + verbo no infinitivo)
			local nxt = toks[i + 1]
			if lang == "en" and (nk == "para" or nk == "pra") and tk.trail == "" and nxt and not nxt.link and Norm(nxt.core):find("..[aei]r$") then
				g = "to"
			end
			-- depois de "você/tu": o verbo na pessoa de "tú" (tú tomaste, não "tú tomó")
			if lang == "es" and tk.core ~= "" then
				local pv0 = toks[i - 1]
				local pn0 = pv0 and not pv0.link and Norm(pv0.core) or nil
				if pn0 and YOU_PT[pn0] then
					local tu = PT1.es["~" .. nk]
					if not tu and not ({ agua = 1, amanha = 1, sua = 1, e = 1, da = 1, para = 1, porra = 1 })[nk] then
						tu = Big("pt_es", "~" .. nk)
					end
					if tu then g = tu end
				end
			end
			-- dicionário grande: o que o feito à mão não tem
			if not g and tk.core ~= "" then
				local pv = toks[i - 1]
				local pn = pv and not pv.link and Norm(pv.core) or nil
				-- "você tem" = you have / tú tienes (o verbo é de "você", não de "ele")
				if pn and YOU_PT[pn] then g = Big("pt_" .. lang, "~" .. nk) end
				-- gíria de jogo antes do dicionário ("upa" não é a interjeição)
				g = g or SlangVerb(lang, nk, pn)
				g = g or Big("pt_" .. lang, nk)
				g = g or PluralVerb(lang, nk)
			end
			-- pronome repetido: "nós somos" não vira "we we are"; "2 druidas precisam" não vira
			-- "druids they need" (o sujeito já está antes)
			if g and tk.core ~= "" then
				local pv = toks[i - 1]
				local pn = pv and not pv.link and Norm(pv.core) or nil
				local plural = pn and pv.trail == "" and #out > 0 and out[#out]:find("%as$") and not PT_DET_N[pn]
				if pn and (SUBJ_PT[pn] or (pn == "gente" and i > 2) or (plural and g:find("^they "))) then
					local first, rest = (g:match("^([^/]+)") or g):match("^([^ \t\r\n]+) (.+)$")
					if first and PRON_OUT[first:lower()] then g = rest end
				end
			end
			-- "ficar" + verbo em -ndo = continuar (keep rolling / seguir tirando)
			local nx = toks[i + 1]
			if (nk == "ficar" or nk == "fica" or nk == "ficou" or nk == "ficam" or nk == "fico") and tk.trail == ""
				and nx and not nx.link and Norm(nx.core):find("ndo$") then
				g = lang == "es" and "seguir" or "keep"
			end
			-- "mesmo" no fim da frase/pergunta = "really?" (no meio = "same")
			if nk == "mesmo" and (i == #toks or tk.trail:find("[%?!%.]")) then g = lang == "es" and "de verdad" or "really" end
			-- "sério?" (sozinho, perguntando) = "seriously?" / "¿en serio?"; "ele é sério" = serious / serio
			if nk == "serio" and (i == #toks or tk.trail:find("[%?!]")) then
				local pvk = toks[i - 1] and not toks[i - 1].link and Norm(toks[i - 1].core) or ""
				if not ({ muito = 1, mto = 1, mt = 1, tao = 1, bem = 1, meio = 1, super = 1 })[pvk] then
					g = lang == "es" and "en serio" or "seriously"
				end
			end
			-- pergunta que começa com "pq"/"porque" = "por quê" (why / por qué)
			if i == 1 and (nk == "pq" or nk == "porque") and trimmed:find("%?[ \t\r\n]*$") then g = lang == "es" and "¿por qué" or "why" end
			if g and tk.core ~= "" then
				local gw = g:match("^([^/]+)") or g
				local pt = toks[i - 1]
				local pnk = pt and not pt.link and Norm(pt.core) or nil
				if lang == "en" and not gw:find(" ", 1, true) then
					-- "você quer" = "you want" (não "you wants"); "a gente tem" = "we have"
					local subj = pt and pt.trail == "" and pnk and SUBJ_NOT3[pnk]
					if pnk == "gente" and i > 2 and toks[i - 2] and not toks[i - 2].link and Norm(toks[i - 2].core) == "a" then subj = "we" end
					if subj then
						if gw == "is" then gw = subj == "i" and "am" or "are"
						elseif gw == "was" then gw = subj == "i" and "was" or "were"
						elseif gw == "has" then gw = "have"
						elseif EN_BASE[gw] then gw = EN_BASE[gw] end
					end
					-- pedido no começo da frase: "compartilha as quests" = "share the quests"
					if cStart[i] and not qOf[i] and EN_IMPER[gw] then gw = EN_IMPER[gw] end
				end
				-- "quer fazer" = "wants to do" (verbo + infinitivo)
				if lang == "en" and (nk:find("..[aei]r$") or nk == "ir" or nk == "ser" or nk == "ver" or nk == "dar" or nk == "ter")
					and #out > 0 and TO_BEFORE[(out[#out]:match("(%a+)%W*$") or ""):lower()] then
					gw = "to " .. gw
				end
				-- "vamos jogar" = "vamos a jugar" (ir + infinitivo leva "a" no espanhol)
				if lang == "es" and nk:find("..[aei]r$") and #out > 0 and IR_A[(out[#out]:match("([%a]+)%W*$") or ""):lower()] then
					gw = "a " .. gw
				end
				local swap = lang == "en" and PT_ADJ[nk] and pt and pt.trail == "" and tk.lead == "" and pnk
					and not NO_SWAP[pnk] and not tonumber(pt.core) and #out > 0 and not out[#out]:find("[ \t|]")
					and PT1.en[pnk] ~= nil
				if swap then
					local pw, pp = out[#out], prev[#prev]
					out[#out], prev[#prev] = gw, gw
					out[#out + 1], prev[#prev + 1] = pw .. tk.trail, pp .. tk.trail
				else
					local w = tk.lead .. gw .. tk.trail
					out[#out + 1], prev[#prev + 1] = w, w
				end
				known = known + 1
			else
				local w = tk.lead .. tk.core .. tk.trail
				out[#out + 1] = w
				prev[#prev + 1] = tk.core ~= "" and ("|cff8a8a8a" .. w .. "|r") or w
				if #tk.core > 1 and not tonumber(tk.core) then unknown[#unknown + 1] = Norm(tk.core) end
			end
			i = i + 1
		end
	end
	local res, pv = table.concat(out, " "), table.concat(prev, " ")
	-- pergunta em espanhol abre com "¿" ("vamos jugar o no?" = "¿vamos jugar o no?")
	if lang == "es" then
		local function Open(x)
			return (x:gsub("([^%.!%?]+%?)", function(q)
				if q:find("¿", 1, true) then return q end
				-- "Hola amigo, ¿vamos?": abre depois da última vírgula (chamamento fica fora)
				local before, after = q:match("^(.*,[ \t\r\n]+)(.-)$")
				if before and after ~= "" then return before .. "¿" .. after end
				local lead, body = q:match("^([ \t\r\n]*)(.*)$")
				return lead .. "¿" .. body
			end))
		end
		res, pv = Open(res), Open(pv)
	end
	-- pergunta em espanhol começa com "¿": fecha com "?"
	if lang == "es" and res:find("¿", 1, true) and not res:find("%?") then
		local function Close(x)
			local y, n = x:gsub("(¿[^!%.]-)([!%.])", "%1?%2", 1)
			if n == 0 then y = y .. "?" end
			return y
		end
		res, pv = Close(res), Close(pv)
	end
	-- primeira letra maiúscula
	-- primeira letra maiúscula (também depois do "¿" / "¡" do espanhol)
	local function Cap(x)
		local pre = ""
		for _, mark in ipairs({ "¿", "¡" }) do
			if x:sub(1, #mark) == mark then pre, x = mark, x:sub(#mark + 1) break end
		end
		-- (letra com acento também: "él" = "Él")
		for low, up in pairs(ACC_UP) do
			if x:sub(1, #low) == low then return pre .. up .. x:sub(#low + 1) end
		end
		return pre .. (x:gsub("^([a-z])", function(c) return string.char(c:byte() - 32) end))
	end
	res, pv = Cap(res), Cap(pv)
	-- maiúscula também depois de "?" e "!" (a frase seguinte)
	local function After(x)
		-- (depois do "¿" também: "? ¿vas" = "? ¿Vas")
		x = x:gsub("([%?!][ \t\r\n]+\194\191)([a-z])", function(p, c) return p .. c:upper() end)
		return (x:gsub("([%?!][ \t\r\n]+)([a-z]+)", function(p, w)
			if w == "lol" or w == "jaja" or w == "haha" then return p .. w end -- (risada fica minúscula)
			return p .. string.char(w:byte(1) - 32) .. w:sub(2)
		end))
	end
	res, pv = After(res), After(pv)
	-- "a item" = "an item"
	if lang == "en" then
		local function An(x)
			return (x:gsub("(%f[%a][Aa]) (%a+)", function(a, w2)
				local lw = w2:lower()
				if lw:find("^one") or lw:find("^once") then return nil end
				if lw:find("^[aeio]") or (lw:find("^u") and not lw:find("^u[ns][aeiou]") and not lw:find("^uni") and not lw:find("^ur")) then
					return a .. "n " .. w2
				end
				return nil
			end))
		end
		res, pv = An(res), An(pv)
	end
	LG.lastUnknown = unknown
	return res, pv, known, false
end

LG.PV_COLORS = {
	white = { text = { 1, 1, 1 }, edge = C.dim },
	gold = { text = { 1, 0.85, 0.25 }, edge = C.gold },
	green = { text = { 0.45, 1, 0.55 }, edge = { 0.3, 0.85, 0.4, 1 } },
	cyan = { text = { 0.45, 0.88, 1 }, edge = { 0.3, 0.72, 0.95, 1 } },
}
local function ApplyPreviewStyle(pv)
	local d = NS.db and NS.db.chat or {}
	local fs = math.max(10, math.min(22, tonumber(d.pvFont) or 12))
	local pad = math.max(4, math.min(20, tonumber(d.pvPad) or 6))
	local col = LG.PV_COLORS[d.pvColor] or LG.PV_COLORS.white
	local font = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
	pcall(pv.text.SetFont, pv.text, font, fs, "")
	pcall(pv.lang.SetFont, pv.lang, font, fs, "")
	pv.text:SetTextColor(col.text[1], col.text[2], col.text[3])
	if pv.edge then UI.Paint(pv.edge, col.edge) end
	pv.lang:ClearAllPoints()
	pv.lang:SetPoint("TOPLEFT", 8, -pad)
	local bh = math.max(18, fs + 6)
	local bw = math.max(54, math.floor(fs * 3.8 + 10))
	pv.use:SetSize(bw, bh)
	pv.use:ClearAllPoints()
	pv.use:SetPoint("TOPRIGHT", -4, -math.max(3, pad - 2))
	pcall(pv.use.text.SetFont, pv.use.text, font, math.min(16, fs), "")
	return fs, pad
end
function LG.StylePreviews()
	for eb, pv in pairs(previews) do
		ApplyPreviewStyle(pv)
		if pv:IsShown() then LG.UpdatePreview(eb) end
	end
end

local function PreviewFor(eb)
	if previews[eb] then return previews[eb] end
	local pv = CreateFrame("Frame", nil, UIParent)
	pv:SetHeight(24)
	pv:SetPoint("BOTTOMLEFT", eb, "TOPLEFT", 4, 2)
	pv:SetPoint("BOTTOMRIGHT", eb, "TOPRIGHT", -4, 2)
	pv:SetFrameStrata("DIALOG")
	UI.Box(pv, C.dim, { 0.04, 0.035, 0.03, 0.95 })
	pv.lang = UI.Label(pv, "", "GameFontNormalSmall", C.gold)
	pv.lang:SetPoint("TOPLEFT", 8, -6)
	pv.use = UI.Button(pv, 54, 18, L.LG_USE, "primary")
	pv.use.text:SetFontObject("GameFontHighlightSmall")
	pv.use:SetPoint("TOPRIGHT", -4, -3)
	-- no "apertar": a caixa do chat perde o foco no clique
	pv.use:SetScript("OnMouseDown", function()
		local out = pv.out
		pv:Hide()
		-- (caderno do chat: o que você escreveu e o que foi enviado)
		local okT, typed = pcall(eb.GetText, eb)
		if out then pcall(LG.RecordSent, okT and typed or "", out, PLang()) end
		-- as palavras que ficaram sem tradução (só a palavra) para o dicionário crescer
		if pv.unknown and #pv.unknown > 0 then pcall(LG.NoteUnknown, "pt", pv.unknown) end
		if out then LG.Send(out) end
	end)
	pv.use:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(L.LG_USE, 1, 0.82, 0.2)
		GameTooltip:AddLine(L.LG_USE_TT, 0.9, 0.9, 0.9, true)
		GameTooltip:Show()
	end)
	pv.use:SetScript("OnLeave", function() GameTooltip:Hide() end)
	-- frase longa: quebra em até 3 linhas (a faixa cresce para cima)
	pv.text = UI.Label(pv, "", "GameFontHighlightSmall", C.white)
	pv.text:SetPoint("TOPLEFT", pv.lang, "TOPRIGHT", 6, 0)
	pv.text:SetPoint("RIGHT", pv.use, "LEFT", -6, 0)
	pv.text:SetWordWrap(true)
	if pv.text.SetMaxLines then pv.text:SetMaxLines(3) end
	ApplyPreviewStyle(pv)
	pv:Hide()
	previews[eb] = pv
	return pv
end

-- você escreveu em inglês/espanhol: como fica em português (palavra por palavra)
function LG.ToPortuguese(text)
	if type(text) ~= "string" or not Plain(text) or text:sub(1, 1) == "/" then return nil end
	local from = LG.Detect(text)
	if not from then return nil end
	local sentence, list = LG.Gloss(text, from)
	local plain = sentence:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	local function Cap(x) return (x:gsub("^([a-z])", function(c) return string.char(c:byte() - 32) end)) end
	return Cap(plain), Cap(sentence), #list
end

-- o que a prévia mostra (nada quando o texto já está na outra língua ou não muda)
function LG.Preview(text, lang)
	local res, view, known, fromPhrase
	if lang == "pt" then res, view, known = LG.ToPortuguese(text)
	elseif lang == "en" then
		if text:sub(1, 1) == "/" or LG.IsEnglish(text, LG.Detect(text)) then return nil end
		res, view, known, fromPhrase = LG.Translate(text, lang)
		known = 1
	elseif LG.Detect(text) ~= lang then res, view, known, fromPhrase = LG.Translate(text, lang) end
	if not res or (known or 0) == 0 or Bare(res) == Bare(text) then return nil end
	return res, view, known, fromPhrase
end

function LG.UpdatePreview(eb)
	local pv = PreviewFor(eb)
	local d = NS.db and NS.db.chat
	local lang = PLang()
	if not (d and lang ~= "off" and eb:IsShown()) then pv:Hide() return end
	local ok, text = pcall(eb.GetText, eb)
	local res, view, _, fromPhrase
	if ok and type(text) == "string" then res, view, _, fromPhrase = LG.Preview(text, lang) end
	if not res then pv:Hide() return end
	local fs, pad = ApplyPreviewStyle(pv)
	pv.out = res
	pv.unknown = LG.lastUnknown
	pv.lang:SetText(lang:upper() .. (fromPhrase and " |TInterface\\TargetingFrame\\UI-RaidTargetingIcon_1:12:12|t" or "") .. "  ›")
	pv.text:SetText(view)
	local h = pv.text:GetStringHeight()
	if not (type(h) == "number" and h > 0) then h = fs end
	pv:SetHeight(math.max(fs + pad * 2 + 4, math.min(h, fs * 3 + 12) + pad * 2))
	pv:Show()
end

local hookedPv = setmetatable({}, { __mode = "k" })
function LG.HookPreview(eb)
	if not eb or hookedPv[eb] or not eb.HookScript then return end
	hookedPv[eb] = true
	eb:HookScript("OnTextChanged", function(self) pcall(LG.UpdatePreview, self) end)
	local function Later()
		if C_Timer and C_Timer.After then
			C_Timer.After(0.25, function() local pv = previews[eb]; if pv and not eb:HasFocus() then pv:Hide() end end)
		end
	end
	eb:HookScript("OnEditFocusLost", Later)
	eb:HookScript("OnHide", Later)
end

-- a escolha da língua (do botão da caixa): Nada · English · Español · Português
local picker
function LG.SetLang(l)
	if not (NS.db and NS.db.chat) then return end
	NS.db.chat.phraseLang = l
	LG.PaintButtons()
	if NS.Refresh then NS.Refresh() end
end
local function BuildPicker()
	if picker then return picker end
	picker = CreateFrame("Frame", "EngenhocaLangPicker", UIParent)
	picker:SetSize(150, 4 * 24 + 30)
	picker:SetFrameStrata("DIALOG")
	picker:SetClampedToScreen(true)
	picker:EnableMouse(true)
	UI.Box(picker, C.line, { 0.05, 0.045, 0.04, 0.97 })
	UI.Shadow(picker)
	if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "EngenhocaLangPicker") end
	local t = UI.Label(picker, L.LG_PICK, "GameFontNormalSmall", C.gold)
	t:SetPoint("TOPLEFT", 10, -8)
	picker.rows = {}
	for i, l in ipairs({ "off", "en", "es", "pt" }) do
		local r = CreateFrame("Button", nil, picker)
		r:SetSize(138, 22)
		r:SetPoint("TOPLEFT", 6, -24 - (i - 1) * 24)
		r.sel = r:CreateTexture(nil, "BACKGROUND")
		r.sel:SetAllPoints()
		r.sel:SetColorTexture(C.gold[1], C.gold[2], C.gold[3], 0.14)
		local hl = r:CreateTexture(nil, "HIGHLIGHT")
		hl:SetAllPoints()
		hl:SetColorTexture(1, 1, 1, 0.06)
		r.text = UI.Label(r, L[LANG_LABEL[l]], "GameFontHighlight", C.text)
		r.text:SetPoint("LEFT", 8, 0)
		r.key = l
		r:SetScript("OnClick", function() picker:Hide(); LG.SetLang(l) end)
		picker.rows[i] = r
	end
	picker:Hide()
	return picker
end
function LG.TogglePicker(anchor)
	BuildPicker()
	if picker:IsShown() then picker:Hide() return end
	picker:ClearAllPoints()
	if anchor then picker:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 6) else picker:SetPoint("CENTER") end
	for _, r in ipairs(picker.rows) do
		local on = r.key == PLang()
		r.sel:SetShown(on)
		local c = on and C.gold or C.text
		r.text:SetTextColor(c[1], c[2], c[3])
	end
	picker:Show()
end
