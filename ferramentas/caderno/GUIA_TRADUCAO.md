# Guia: tradução do chat do WoW (inglês → português do Brasil)

Você vai traduzir trechos reais do chat de um servidor de World of Warcraft clássico ("WoW Forever").
A tradução aparece numa dica quando um jogador brasileiro passa o mouse numa mensagem em inglês.
Objetivo: ler como se um jogador brasileiro tivesse escrito, natural e curto. Nada de tradução literal.

## Entrada
Um arquivo JSON com uma lista de itens:
- `k`: o TRECHO a traduzir, já normalizado (minúsculas, sem pontuação, sem apóstrofo).
  - `#` = um número qualquer.
  - `[x]` = um item do jogo (link).
- `msg`: a mensagem inteira onde o trecho apareceu, só como CONTEXTO. Traduza só o `k`.
- `canal`: grupo, Geral, gritar, dizer, sussurro, Negociar…
- `n`: quantas vezes apareceu.

## Saída
Um arquivo de texto UTF-8, uma linha por item, na MESMA ordem da entrada:

    <k exatamente como veio><TAB><tradução>

Regras da tradução:
1. **Marcadores:** mantenha cada `#` e cada `[x]` com a mesma quantidade e na mesma ordem em que aparecem no `k`. O programa põe o número e o item de volta na ordem.
   - Exemplo: `# agi gloves` → `luvas +# agilidade`.
   - Exemplo: `wtb [x] for #g` → `compro [x] por #g`.
   - Nunca escreva números de verdade no lugar do `#`.
2. **Caracteres proibidos:** sem `;`, `=`, `|`, TAB ou quebra de linha. Use vírgula no lugar.
3. **Pontuação final:** não ponha `.`, `?` ou `!` no fim (o programa recoloca). Pontuação no meio pode.
4. **Primeira letra:** comece com minúscula (o programa põe a maiúscula), a não ser nome próprio.
5. **Erros de digitação:** entenda o que a pessoa quis dizer.
   - `thsi` = this, `shoudl` = should, `ur` = your ou you're conforme o contexto, `u` = you, `r` = are.
6. **Trecho em português:** devolva igual. **Trecho em espanhol:** traduza para português.
7. **Sem sentido ou nome sozinho:** se o trecho for só um nome de jogador, risada ou algo sem sentido, devolva o próprio trecho (ou a risada em português).

## Tom e vocabulário (o jeito do jogador brasileiro)
Informal, como no chat. Pode usar "tô", "pra", "cê" com moderação. "Você" está ok.

Termos que o brasileiro usa assim mesmo (não traduza):
- tank, healer, dps, buff, debuff, boss, mob, pull, aggro, wipe, drop, loot, farm, quest, dungeon, raid, spec, build;
- proc, crit, stack, cooldown (cd), respawn, summon, invite (inv), pet, add, kite, carry, ninja, gg, afk, lol→kkk.

Verbos de jogo aportuguesados:
- puxar (pull), upar (level up), dropar, lootear (ou "pegar o loot"), farmar, tankar, curar;
- buffar, invocar/dar summon, dar invite (convidar), resetar, kitar.

Abreviações comuns:

| Abreviação | Tradução |
|---|---|
| ty, thx | valeu, obrigado |
| np | de nada, tranquilo |
| gg | gg |
| gj | boa |
| gz, grats | parabéns |
| brb | já volto |
| omw | tô indo |
| idk | sei lá, não sei |
| ngl | sinceramente |
| tbh | pra ser sincero |
| imo | na minha opinião |
| rn | agora |
| ofc | claro |
| nvm | deixa pra lá |
| wb | bem-vindo de volta |
| inc | lá vem |
| oom | sem mana |
| lf | procurando |
| lfg | procurando grupo |
| lfm | procurando mais gente |
| wts | vendo |
| wtb | compro |
| lfw | procurando trabalho / ofereço serviço |
| pst, whisper me, /w me | me chama no sussurro |
| pls, plz | por favor |
| sry | foi mal |
| lol, lmao | kkk |

Nomes do jogo em português (como o jogo em pt-BR mostra):

| Inglês | Português |
|---|---|
| Stormwind (SW) | Ventobravo |
| Ironforge (IF) | Altaforja |
| Darnassus (darn) | Darnassus |
| Orgrimmar (org) | Orgrimmar |
| Undercity (UC) | Cidade Baixa |
| Thunder Bluff (TB) | Penhasco do Trovão |
| Booty Bay | Angra do Butim |
| Ratchet | Vila Catraca |
| Goldshire | Vila Dourada |
| Westfall | Cerro Oeste |
| Elwynn | Floresta de Elwynn |
| Duskwood | Floresta do Crepúsculo |
| Stranglethorn | Selva do Espinhaço |
| Barrens | Sertões |
| Ashenvale | Vale Gris |
| Darkshore | Costa Negra |
| Teldrassil | Teldrassil |
| Loch Modan | Loch Modan |
| Wetlands | Pantanal |
| Redridge | Montanhas Cristarrubra |
| Deadmines (DM) | Minas Mortas |
| Wailing Caverns (WC) | Caverna Ululante |
| Shadowfang Keep (SFK) | Bastilha da Presa Negra |
| Blackfathom Deeps (BFD) | Profundezas Negras |
| The Stockade (stocks) | O Cárcere |
| Gnomeregan (gnomer) | Gnomeregan |
| Razorfen Kraul (RFK) | Urzal dos Tuscos |
| Razorfen Downs (RFD) | Urzal dos Mortos |
| Scarlet Monastery (SM) | Monastério Escarlate |
| Ragefire Chasm (RFC) | Cavernas Ígneas |
| Uldaman | Uldaman |
| Zul'Farrak (ZF) | Zul'Farrak |
| Maraudon | Maraudon |
| Blackrock Depths (BRD) | Abismo Rocha Negra |
| Dire Maul (DM) | Gládio Cruel |
| Onyxia (ony) | Onyxia |
| Hyjal | Hyjal |

- Sigla que o jogador usa como nome pode ficar como sigla (BFD, SM, BRD, ZF) se o nome completo deixar a frase pesada.
- Encantamentos (anúncios de encantador):
  - crusader = Cruzado, fiery = Ígneo, spellpower = poder mágico;
  - agi = agilidade, str = força, stam = vigor, int = intelecto, spi/spir = espírito, def = defesa;
  - mats = materiais, tip/tips = gorjeta, "your mats" = "seus materiais", "my mats" = "meus materiais";
  - bracer = braçadeira, gloves = luvas, boots = botas, cloak = capa, chest = peito, neck(lace) = colar;
  - 2h = duas mãos, 1h = uma mão, offhand/offh = mão secundária.
- Classes:
  - warrior = guerreiro, priest = sacerdote, mage = mago, rogue = ladino, hunter = caçador;
  - druid = druida, paladin/pally = paladino, warlock/lock = bruxo, shaman/shammy = xamã.
  - "prot warrior" = "guerreiro prot".

## Exemplos de tom

| Trecho | Tradução |
|---|---|
| can someone kill onyxia pls | alguém mata a Onyxia, por favor |
| need like # secs after this pull | preciso de uns # segundos depois desse pull |
| i thin kwe shoudl go under the bridge | acho que a gente devia ir por baixo da ponte |
| looks like hes back | parece que ele voltou |
| ty for coming boys | valeu por virem, galera |
| how is it feeling | e aí, como tá sendo |
| damn too slow | droga, muito lento |
| its up to everyone | vocês que decidem |
| hard to get those buffs over here lvl # horde will # hit you for fun | difícil pegar esses buffs aqui, a Horda nível # te mata com # golpes só de zoeira |
| wts portals | vendo portais |
| whisper the city | me diz a cidade no sussurro |
| your mats tip | seus materiais + gorjeta |
| buff me please | me buffa, por favor |
| summoning noelle glifs to blackfathom deeps please assist | invocando noelle glifs para Profundezas Negras, ajudem por favor |

Trabalhe com cuidado: leia o `msg` para entender o contexto (ex.: `left` pode ser "esquerda" ou "sobrando"; `run` pode ser "corrida/dungeon" ou "correr").
