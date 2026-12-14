# Gera o dicionário grande da Engenhoca a partir do Wiktionary (kaikki.org)
# e das listas de frequência (FrequencyWords). Uso:
#   python -I build_bigdict.py <pasta com pt.jsonl es.jsonl *_freq.txt> <saída .lua>
# Direções: pt_en, pt_es (o que você escreve) e en_pt, es_pt (o que os outros escrevem).
import sys, json, re, unicodedata, collections

SRC, OUT = sys.argv[1], sys.argv[2]
MAX_RANK = 40000          # só palavras entre as 40 mil mais usadas
MAX_LEN = 28              # sentido mais comprido que isso não entra

def freq(path):
    r = {}
    for i, line in enumerate(open(path, encoding="utf-8")):
        w = line.split(" ")[0].strip().lower()
        if w and w not in r:
            r[w] = i + 1
    return r

FREQ = {k: freq(f"{SRC}/{k}_freq.txt") for k in ("pt", "es", "en")}

def deacc(s):
    s = unicodedata.normalize("NFD", s)
    return "".join(c for c in s if unicodedata.category(c) != "Mn")

# ---------------------------------------------------------------- inglês
IRR = {}  # base -> (passado, particípio)
for line in """be was been;have had had;do did done;go went gone;get got gotten;make made made;take took taken;see saw seen;
come came come;know knew known;give gave given;find found found;think thought thought;tell told told;become became become;
leave left left;feel felt felt;put put put;bring brought brought;begin began begun;keep kept kept;hold held held;
stand stood stood;hear heard heard;let let let;mean meant meant;set set set;meet met met;run ran run;pay paid paid;
sit sat sat;speak spoke spoken;lie lay lain;lead led led;read read read;grow grew grown;lose lost lost;fall fell fallen;
send sent sent;build built built;understand understood understood;draw drew drawn;break broke broken;spend spent spent;
cut cut cut;rise rose risen;drive drove driven;buy bought bought;wear wore worn;choose chose chosen;seek sought sought;
throw threw thrown;catch caught caught;deal dealt dealt;win won won;forget forgot forgotten;sell sold sold;fight fought fought;
teach taught taught;eat ate eaten;drink drank drunk;sleep slept slept;sing sang sung;ride rode ridden;write wrote written;
fly flew flown;hide hid hidden;shoot shot shot;hit hit hit;hurt hurt hurt;bite bit bitten;steal stole stolen;freeze froze frozen;
wake woke woken;beat beat beaten;bleed bled bled;bend bent bent;bet bet bet;blow blew blown;feed fed fed;forgive forgave forgiven;
hang hung hung;light lit lit;quit quit quit;shake shook shaken;shine shone shone;shut shut shut;sink sank sunk;slide slid slid;
spin spun spun;split split split;spread spread spread;stick stuck stuck;strike struck struck;swear swore sworn;swim swam swum;
swing swung swung;tear tore torn;wind wound wound;say said said;can could could;will would would;cost cost cost;
dig dug dug;flee fled fled;fit fit fit;forbid forbade forbidden;lend lent lent;ring rang rung;shrink shrank shrunk;
sting stung stung;stink stank stunk;sweep swept swept;weep wept wept;arise arose arisen;bear bore borne;burn burnt burnt;
dream dreamt dreamt;learn learnt learnt;smell smelt smelt;spell spelt spelt;spill spilt spilt;lay laid laid""".replace("\n", "").split(";"):
    p = line.split()
    if len(p) == 3:
        IRR[p[0]] = (p[1], p[2])

VOW = "aeiou"
def en_s(v):
    if v == "be": return "is"
    if v == "have": return "has"
    if v in ("can", "will", "must", "should"): return v
    if re.search(r"(s|sh|ch|x|z|o)$", v): return v + "es"
    if re.search(r"[^aeiou]y$", v): return v[:-1] + "ies"
    return v + "s"
def en_past(v):
    if v in IRR: return IRR[v][0]
    if v.endswith("e"): return v + "d"
    if re.search(r"[^aeiou]y$", v): return v[:-1] + "ied"
    if re.search(r"^[^aeiou]*[aeiou][^aeiouwxy]$", v): return v + v[-1] + "ed"  # stop -> stopped
    return v + "ed"
def en_pp(v):
    if v in IRR: return IRR[v][1]
    return en_past(v)
def en_ing(v):
    if v == "be": return "being"
    if v.endswith("ie"): return v[:-2] + "ying"
    if v.endswith("e") and not v.endswith("ee") and len(v) > 2: return v[:-1] + "ing"
    if re.search(r"^[^aeiou]*[aeiou][^aeiouwxy]$", v): return v + v[-1] + "ing"
    return v + "ing"
def en_plural(n):
    if " " in n: return None
    if re.search(r"(s|sh|ch|x|z)$", n): return n + "es"
    if re.search(r"[^aeiou]y$", n): return n[:-1] + "ies"
    return n + "s"
PRON = {"1s": "I", "2s": "you", "1p": "we", "2p": "you", "3p": "they"}

def en_conj(v, key):
    """v = verbo inglês na base ('arrive', 'be'); key = 'pres.1s' etc."""
    mood, pn = (key.split(".") + [""])[:2]
    words = v.split(" ", 1)
    base, rest = words[0], (" " + words[1] if len(words) > 1 else "")
    pro = PRON.get(pn)
    if mood == "pres":
        if base == "be":
            f = {"1s": "am", "3s": "is"}.get(pn, "are")
        elif pn == "3s":
            f = en_s(base)
        else:
            f = base
    elif mood in ("pret", "impf"):
        if base == "be":
            f = "was" if pn in ("1s", "3s") else "were"
        else:
            f = en_past(base)
    elif mood == "fut":
        f = "will " + base
    elif mood == "cond":
        f = "would " + base
    elif mood == "ger":
        return en_ing(base) + rest
    elif mood == "pp":
        return en_pp(base) + rest
    else:  # subjuntivo, imperativo, infinitivo pessoal
        return base + rest
    f = f + rest
    return (pro + " " + f) if pro else f

# ---------------------------------------------------------------- etiquetas
def tag_key(tags):
    t = set(tags)
    if "gerund" in t: return "ger"
    if "participle" in t and "past" in t:
        if "feminine" in t or "plural" in t: return None
        return "pp"
    if "infinitive" in t: return None
    person = "1" if "first-person" in t else "2" if "second-person" in t else "3" if "third-person" in t else None
    num = "p" if "plural" in t else "s" if "singular" in t else None
    if not person or not num: return None
    if "indicative" in t and "present" in t and "subjunctive" in t: mood = "pres"
    elif "imperative" in t and "indicative" not in t: mood = "imp"
    elif "subjunctive" in t and "indicative" not in t:
        if "present" in t: mood = "subj"
        else: return None
    elif "conditional" in t: mood = "cond"
    elif "future" in t: mood = "fut"
    elif "preterite" in t and "pluperfect" not in t: mood = "pret"
    elif "imperfect" in t: mood = "impf"
    elif "present" in t: mood = "pres"
    else: return None
    if any(x in t for x in ("perfect", "pluperfect", "personal", "negative", "archaic", "obsolete", "dialectal")) and mood != "pret":
        return None
    return f"{mood}.{person}{num}"

PRIORITY = ["pres", "pret", "fut", "impf", "cond", "subj", "imp", "ger", "pp"]
def prio(key): return PRIORITY.index(key.split(".")[0])

BAD_SENSE = {"archaic", "obsolete", "rare", "dated", "historical", "Classical", "Medieval", "Old", "dialectal", "Portugal",
             "Spain", "Mexico", "Argentina", "Chile", "vulgar", "derogatory", "offensive", "ethnic", "slur"}

BAD_GLOSS_RE = re.compile(
    r"\b(given name|surname|only used in|found in|tag question|indefinite pronoun|pronominal verb|"
    r"of|form|plural|feminine|masculine|alternative|spelling|abbreviation|initialism)\b",
    re.I,
)

def clean_gloss(g):
    g = re.sub(r"\([^)]*\)", "", g)
    g = re.sub(r"\[[^]]*\]", "", g)
    g = g.split(";")[0].split(",")[0].split(":")[0].strip().strip(".").strip()
    g = re.sub(r"\s+", " ", g)
    if g.lower().startswith("to "): g = g[3:]
    if not g or len(g) > MAX_LEN: return None
    if re.search(r"[=|\"/\\]", g): return None
    if g[0].isupper() and g.lower() not in ("i",): return None  # nome próprio / explicação
    if BAD_GLOSS_RE.search(g) and (len(g.split()) > 2 or re.search(r"(surname|given name|pronoun|pronominal|tag question)", g, re.I)):
        return None
    return g

def load(lang):
    """lemas: palavra -> [(pos, [sentidos limpos], formas)] ; form_of: forma -> [(lema, chave)]"""
    lemmas = collections.defaultdict(list)
    forms_of = collections.defaultdict(list)
    fr = FREQ[lang]
    with open(f"{SRC}/{lang}.jsonl", encoding="utf-8") as f:
        for line in f:
            try:
                e = json.loads(line)
            except Exception:
                continue
            w = (e.get("word") or "").lower()
            if not w or " " in w or w not in fr and deacc(w) not in fr:
                # lema raro: só interessa se for verbo (as formas dele podem ser comuns)
                if e.get("pos") != "verb": continue
            pos = e.get("pos")
            glosses, fo = [], []
            for s in e.get("senses", []):
                tags = set(s.get("tags", []))
                if s.get("form_of"):
                    k = tag_key(tags)
                    lem = s["form_of"][0].get("word", "").lower()
                    if lem:
                        fo.append((lem, k, "plural" in tags, "feminine" in tags))
                    continue
                if "form-of" in tags or "alt-of" in tags or s.get("alt_of"):
                    continue
                if tags & BAD_SENSE: continue
                gls = s.get("glosses", [])
                pick = gls[:1]
                if gls and re.search(r"\bsenses?\b", gls[0], re.I) and len(gls) > 1: pick = gls[-1:]
                for g in pick:
                    c = clean_gloss(g)
                    if c:
                        alts = [c]
                        for part in re.sub(r"\([^)]*\)", "", g).split(";")[0].split(",")[1:3]:
                            cp = clean_gloss(part)
                            if cp and cp != c: alts.append(cp)
                        glosses.append(alts)
            for lem, k, pl, fem in fo:
                forms_of[w].append((lem, k, pl, fem, pos))
            vforms = {}
            if pos == "verb":
                for fm in e.get("forms", []):
                    k = tag_key(fm.get("tags", []))
                    ff = (fm.get("form") or "").lower()
                    if k and ff and " " not in ff and k not in vforms:
                        vforms[k] = ff
            if glosses or vforms:
                lemmas[w].append((pos, glosses, vforms))
    return lemmas, forms_of

def best_gloss(entries, want_pos=None):
    for pos, gl, _ in entries:
        if want_pos and pos != want_pos: continue
        if gl: return pos, [a[0] for a in gl]
    if want_pos: return best_gloss(entries)
    return None, []

print("lendo pt..."); PT, PT_FO = load("pt")
print("lendo es..."); ES, ES_FO = load("es")
print("pt lemas", len(PT), "formas", len(PT_FO), "| es lemas", len(ES), "formas", len(ES_FO))

def verb_forms(lex, lemma):
    for pos, _, vf in lex.get(lemma, []):
        if pos == "verb" and vf: return vf
    return {}

# inglês -> lema (pt/es): o mais usado entre os que têm aquele sentido primeiro
SCORE = {}
def invert(lex, lang):
    best = {}
    for w, entries in lex.items():
        r = FREQ[lang].get(w) or FREQ[lang].get(deacc(w))
        if not r: continue
        for pos, gl, _ in entries:
            for si, alts in enumerate(gl[:3]):
                for ai, g in enumerate(alts):
                    key = (g.lower(), pos == "verb")
                    score = r + si * 2500 + ai * 1000
                    if key not in best or score < best[key][0]:
                        best[key] = (score, w)
    SCORE[lang] = {k: v[0] for k, v in best.items()}
    return {k: v[1] for k, v in best.items()}

def glosses_of(lex, w):
    out = set()
    for pos, gl, _ in lex.get(w, []):
        for alts in gl[:3]:
            for g in alts: out.add(g.lower())
    return out

EN2PT = invert(PT, "pt")
EN2ES = invert(ES, "es")
# palavras do espanhol que são palavrão em boa parte da América Latina: troca
AVOID_ES = {"coger": "tomar", "concha": "caracola", "pinche": "ayudante de cocina", "bicho": "animal"}
EN2ES = {k: AVOID_ES.get(v, v) for k, v in EN2ES.items()}

def via_en(g, is_verb, table, same=None, target=None):
    # mesma palavra nas duas línguas com o mesmo sentido (estar/estar, querer/querer) ganha
    if same and target is not None and same in target and g.lower() in glosses_of(target, same):
        return AVOID_ES.get(same, same) if target is ES else same
    return table.get((g.lower(), is_verb)) or table.get((g.lower(), not is_verb))

out = {"pt_en": {}, "pt_es": {}, "en_pt": {}, "es_pt": {}}
prefer = {k: {} for k in out}  # chave -> rank (para escolher entre grafias iguais sem acento)

def put(d, key, val, rank):
    if not key or not val or "=" in key or ";" in key or "=" in val or ";" in val: return
    if d == "pt_es" and re.match(r"(cog[ieí]|coj[ae]|coge)", val): return  # (coger: palavrão na América Latina)
    if key in prefer[d] and prefer[d][key] <= rank: return
    out[d][key] = val
    prefer[d][key] = rank

# ---------------------------------------------------------------- português -> inglês / espanhol
for w, r in FREQ["pt"].items():
    if r > MAX_RANK or not re.fullmatch(r"[a-zà-ÿ'-]+", w): continue
    key = deacc(w)
    entries = PT.get(w)
    common_verb = any(k and (FREQ["pt"].get(lem) or 99999) < 400 for lem, k, *_ in PT_FO.get(w, []))
    if common_verb: entries = None
    if entries:
        pos, gl = best_gloss(entries)
        if gl:
            g = gl[0]
            put("pt_en", key, g, r)
            es = via_en(g, pos == "verb", EN2ES, w, ES)
            if es: put("pt_es", key, es, r)
            continue
    # forma de outra palavra (verbo conjugado, plural, feminino)
    for lem, k, pl, fem, pos in sorted(PT_FO.get(w, []), key=lambda x: (prio(x[1]) if x[1] else 50, FREQ["pt"].get(x[0]) or 99999)):
        le = PT.get(lem)
        if not le: continue
        lpos, gl = best_gloss(le, "verb" if k else None)
        if not gl: continue
        g = gl[0]
        if k and lpos == "verb":
            en = en_conj(g, k)
            put("pt_en", key, en, r)
            if k.endswith("3s") and k.startswith("pres"):
                put("pt_en", "~" + key, g, r)  # "você tem" = you have
            esl = via_en(g, True, EN2ES, lem, ES)
            vf = verb_forms(ES, esl) if esl else {}
            if k in vf:
                put("pt_es", key, vf[k], r)
                k2 = k[:-2] + "2s"
                if k.endswith("3s") and k2 in vf: put("pt_es", "~" + key, vf[k2], r)
            elif esl and k in ("ger", "pp") and vf.get(k):
                put("pt_es", key, vf[k], r)
        elif not k:
            en = (en_plural(g) if pl and lpos == "noun" else g) or g
            put("pt_en", key, en, r)
            esl = via_en(g, False, EN2ES, lem, ES)
            if esl:
                if pl and lpos == "noun":
                    esl = esl + ("es" if re.search(r"[^aeiouáéíóú]$", esl) else "s")
                put("pt_es", key, esl, r)
        break

# ---------------------------------------------------------------- espanhol -> português
def pt_form(ptl, k):
    vf = verb_forms(PT, ptl)
    # tú/vosotros = você/vocês no Brasil (verbo na 3ª pessoa)
    if k and k[-2:] in ("2s", "2p"):
        k = k[:-2] + "3" + k[-1]
    return vf.get(k)

for w, r in FREQ["es"].items():
    if r > MAX_RANK or not re.fullmatch(r"[a-zà-ÿ'-]+", w): continue
    entries = ES.get(w)
    if any(k and (FREQ["es"].get(lem) or 99999) < 400 for lem, k, *_ in ES_FO.get(w, [])): entries = None
    done = False
    if entries:
        pos, gl = best_gloss(entries)
        if gl:
            pt = via_en(gl[0], pos == "verb", EN2PT, w, PT)
            if pt:
                put("es_pt", w, pt, r); put("es_pt", deacc(w), pt, r)
                done = True
    if done: continue
    for lem, k, pl, fem, pos in sorted(ES_FO.get(w, []), key=lambda x: (prio(x[1]) if x[1] else 50, FREQ["es"].get(x[0]) or 99999)):
        le = ES.get(lem)
        if not le: continue
        lpos, gl = best_gloss(le, "verb" if k else None)
        if not gl: continue
        ptl = via_en(gl[0], lpos == "verb", EN2PT, lem, PT)
        if not ptl: continue
        if k and lpos == "verb":
            f = pt_form(ptl, k)
            if f:
                put("es_pt", w, f, r); put("es_pt", deacc(w), f, r)
        elif not k:
            v = ptl
            if pl and lpos == "noun":
                v = ptl + ("es" if re.search(r"[rz]$", ptl) else "s")
            put("es_pt", w, v, r); put("es_pt", deacc(w), v, r)
        break

# ---------------------------------------------------------------- inglês -> português (só a base; o addon já tira -s/-ed/-ing)
best_en = {}
for (g, is_verb), ptw in EN2PT.items():
    if " " in g: continue
    sc = SCORE["pt"][(g, is_verb)]
    if g not in best_en or sc < best_en[g][0]: best_en[g] = (sc, ptw)
for g, (sc, ptw) in best_en.items():
    r = FREQ["en"].get(g)
    if not r or r > MAX_RANK: continue
    put("en_pt", g, ptw, r)

# ---------------------------------------------------------------- verbos do inglês conjugados
# "~v:arrive" = presente "chega|chego|chegamos|chegam" (ele|eu|nós|eles); "~p:arrived" = passado;
# "arriving" = gerúndio; "arrived" = particípio (quando não há pessoa)
PERS4 = ("3s", "1s", "1p", "3p")
for g, (sc, ptl) in best_en.items():
    if (g, True) not in EN2PT or EN2PT[(g, True)] != ptl: continue
    vf = verb_forms(PT, ptl)
    if not vf: continue
    r = FREQ["en"].get(g)
    if not r or r > MAX_RANK: continue
    pres = [vf.get("pres." + x) for x in PERS4]
    pret = [vf.get("pret." + x) for x in PERS4]
    if all(pres): put("en_pt", "~v:" + g, "|".join(pres), r)
    if all(pret):
        put("en_pt", "~p:" + en_past(g), "|".join(pret), r)
        if en_pp(g) != en_past(g) and vf.get("pp"): put("en_pt", en_pp(g), vf["pp"], r)
    if vf.get("ger"): put("en_pt", en_ing(g), vf["ger"], r)
    if pres[0]: put("en_pt", en_s(g), pres[0], r + 1)

# ---------------------------------------------------------------- escreve
def esc(s): return s.replace("]]", "] ]")
with open(OUT, "w", encoding="utf-8", newline="\n") as f:
    f.write("-- Engenhoca - dicionário grande (gerado; não editar à mão).\n")
    f.write("-- Dados: Wiktionary (CC BY-SA 4.0, via kaikki.org) e FrequencyWords (CC BY-SA 4.0).\n")
    f.write("-- Créditos completos em CREDITOS.txt. Lido só quando a tradução é usada.\n")
    f.write("local _, NS = ...\nNS.LangBig = {\n")
    for d in ("pt_en", "pt_es", "en_pt", "es_pt"):
        items = sorted(out[d].items(), key=lambda kv: prefer[d][kv[0]])
        body = ";".join(f"{k}={v}" for k, v in items)
        f.write(f"\t{d} = [[{esc(body)}]],\n")
        print(d, len(items))
    f.write("}\n")
