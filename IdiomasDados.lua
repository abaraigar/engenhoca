-- Engenhoca - dados das outras línguas (sem internet: tudo embutido)
--   EN / ES: palavra -> sentido em português (o 1º antes da "/" vai na frase)
--   EN2 / ES2: expressões de 2-3 palavras
--   MARK_*: palavras que denunciam a língua (para adivinhar qual é)
--   PHRASES: frases prontas (português -> inglês / espanhol)
local _, NS = ...
local LD = {}
NS.LangData = LD

LD.EN = [[
leader=líder;lead=liderar;careful=cuidado;patrol=patrulha;rest=descansar;job=trabalho;hard=difícil/forte;
bio=banheiro;
gtg=preciso ir;g2g=preciso ir;bbl=volto mais tarde;ttyl=falamos depois;hbu=e você?;wbu=e você?;wyd=o que está fazendo?;
nm=nada demais;jk=brincadeira;lmk=me avisa;ngl=sinceramente;smh=que decepção;ikr=pois é;omw=estou indo;otw=a caminho;yw=de nada;
ez=fácil;op=forte demais;rip=já era;oof=ai;bruh=mano;sis=mana;ffs=pelo amor;lmfao=kkkk;lul=kkk;kek=kkk;pog=incrível;
poggers=incrível;bis=o melhor item;pug=grupo aleatório;carry=carregar (ajudar);boost=ajudar a subir;gank=emboscar;ganked=foi emboscado;
kite=puxar correndo;kiting=puxando correndo;trash=monstros comuns;pot=poção;pots=poções;flask=frasco;summ=invocar;tyty=obrigado;
thnx=valeu;thanx=valeu;tnx=valeu;plox=por favor;pliz=por favor;srsly=sério;prolly=provavelmente;kinda=meio que;sorta=tipo;
dunno=não sei;lemme=deixa eu;gimme=me dá;yall=vocês;y'all=vocês;tho=mas;thru=através;iirc=se não me engano;imho=na minha opinião;
fyi=para sua informação;sup=e aí;wassup=e aí;hiya=oi;howdy=oi;cheers=valeu;mate=parceiro;fam=galera;lit=muito bom;
sick=muito bom;dope=muito bom;legit=de verdade;sus=suspeito;salty=bravo;tilted=nervoso;nub=novato;scrub=ruim;
lag=lag;lagging=travando;dc=caiu;disconnected=caiu;relog=relogar;afk=ausente;
the=o/a;a=um/uma;an=um/uma;and=e;or=ou;but=mas;if=se;so=então/tão;because=porque;cause=porque;cuz=porque;bc=porque;
then=então;than=do que;that=isso/que;this=isto/este;these=estes;those=aqueles;it=isso;its=seu;i=eu;me=mim/me;my=meu;mine=meu;
you=você;your=seu;yours=seu;u=você;ur=seu/você é;he=ele;him=ele;his=dele;she=ela;her=ela/dela;we=nós;us=nós;our=nosso;
they=eles;them=eles;their=deles;there=lá;here=aqui;who=quem;what=o quê;wat=o quê;when=quando;where=onde;why=por quê;
how=como;which=qual;all=todos;any=algum;anyone=alguém;anybody=alguém;someone=alguém;somebody=alguém;everyone=todos;
everybody=todos;nobody=ninguém;nothing=nada;something=algo;everything=tudo;anything=qualquer coisa;some=alguns;many=muitos;
much=muito;more=mais;most=a maioria;less=menos;few=poucos;other=outro;others=outros;another=outro;each=cada;every=todo;
both=ambos;only=só;just=só/acabou de;also=também;too=também/demais;very=muito;really=realmente;quite=bem;still=ainda;
already=já;yet=ainda;again=de novo;ever=alguma vez;never=nunca;always=sempre;often=muitas vezes;sometimes=às vezes;
now=agora;soon=logo;later=depois;today=hoje;tonight=hoje à noite;tomorrow=amanhã;yesterday=ontem;time=tempo/vez;day=dia;
night=noite;week=semana;minute=minuto;min=min;mins=min;sec=segundo;secs=segundos;second=segundo;hour=hora;
is=é/está;are=são/estão;am=sou/estou;was=era/estava;were=eram/estavam;be=ser/estar;been=sido;being=sendo;have=ter;has=tem;
had=tinha;do=fazer;does=faz;did=fez;done=feito;doing=fazendo;can=pode/posso;could=poderia;will=vai;would=iria;should=deveria;
must=deve;may=pode;might=talvez;not=não;no=não/nenhum;yes=sim;yeah=sim;yea=sim;yep=sim;ya=sim/você;nope=não;nah=não;ok=ok;
okay=ok;k=ok;kk=ok;sure=claro;maybe=talvez;please=por favor;pls=por favor;plz=por favor;thanks=obrigado;thank=agradecer;
sorry=desculpa;hi=oi;hello=olá;hey=ei;yo=e aí;bye=tchau;welcome=bem-vindo;good=bom;great=ótimo;nice=legal;cool=legal;
awesome=incrível;amazing=incrível;bad=ruim;best=melhor;better=melhor;worse=pior;worst=pior;big=grande;small=pequeno;
little=pouco/pequeno;long=longo;short=curto;high=alto;low=baixo;fast=rápido;quick=rápido;quickly=rápido;slow=lento;
slowly=devagar;easy=fácil;hard=difícil;new=novo;old=velho;first=primeiro;last=último;next=próximo;same=mesmo;
different=diferente;right=certo/direita;left=esquerda/saiu;wrong=errado;true=verdade;real=real;full=cheio;empty=vazio;
free=grátis/livre;ready=pronto;dead=morto;alive=vivo;strong=forte;weak=fraco;rich=rico;poor=pobre;cheap=barato;
expensive=caro;lucky=sortudo;happy=feliz;sad=triste;tired=cansado;busy=ocupado;afk=ausente;back=de volta;away=longe;
off=desligado/fora;on=em/ligado;in=em;at=em;to=para;for=para;from=de;of=de;with=com;without=sem;about=sobre;into=para dentro;
out=fora;up=cima;down=baixo;over=acabou/sobre;under=embaixo;near=perto;far=longe;behind=atrás;inside=dentro;outside=fora;
around=em volta;through=através;after=depois;before=antes;until=até;till=até;while=enquanto;during=durante;by=por;
like=como/gostar;as=como;go=ir;going=indo;gone=foi;went=foi;come=vir;coming=vindo;came=veio;get=pegar;got=pegou;
getting=pegando;give=dar;gave=deu;take=pegar;took=pegou;make=fazer;made=fez;see=ver;saw=viu;seen=visto;look=olhar;
looking=procurando;watch=assistir/cuidado;know=saber;knew=sabia;think=achar;thought=achei;want=querer;wanna=quero;
gonna=vou;gotta=preciso;need=precisar;needs=precisa;needed=precisava;help=ajudar;try=tentar;use=usar;find=achar;found=achou;
keep=manter;let=deixar;put=colocar;say=dizer;said=disse;tell=contar;ask=perguntar;call=chamar;wait=esperar;stop=parar;
start=começar;stay=ficar;leave=sair;leaving=saindo;run=correr/corrida;ran=correu;walk=andar;kill=matar;killed=matou;
kills=mata;die=morrer;died=morreu;dies=morre;dying=morrendo;death=morte;fight=lutar;attack=atacar;hit=bater;pull=puxar;
pulled=puxou;pulling=puxando;tank=tanque;tanking=tanqueando;heal=curar;healer=curador;heals=curas;healing=cura;dps=dano;
damage=dano;dmg=dano;buff=efeito bom;debuff=efeito ruim;rez=ressuscitar;res=ressuscitar;loot=saque;looting=saqueando;
drop=cair (item);drops=itens que caem;dropped=caiu;roll=rolar;greed=ganância;pass=passar;passed=passou;win=ganhar;won=ganhou;
lose=perder;lost=perdeu;play=jogar;playing=jogando;played=jogou;buy=comprar;sell=vender;selling=vendendo;buying=comprando;
trade=trocar;pay=pagar;cost=custa;price=preço;gold=ouro;silver=prata;copper=cobre;money=dinheiro;item=item;items=itens;
gear=equipamento;weapon=arma;armor=armadura;quest=missão;quests=missões;boss=chefe;bosses=chefes;mob=monstro;mobs=monstros;
group=grupo;party=grupo;raid=raide;guild=guilda;dungeon=masmorra;instance=instância;inv=convite;invite=convidar;
join=entrar;spot=vaga;level=nível;lvl=nível;exp=experiência;xp=experiência;skill=habilidade;spell=feitiço;mana=mana;
health=vida;hp=vida;oom=sem mana;drink=beber;eat=comer;food=comida;water=água;mount=montaria;bag=bolsa;bags=bolsas;
bank=banco;mail=correio;town=cidade;city=cidade;zone=zona;map=mapa;way=caminho;road=estrada;place=lugar;home=casa;
world=mundo;server=servidor;game=jogo;friend=amigo;friends=amigos;guy=cara;guys=pessoal;man=cara;dude=cara;bro=mano;
people=pessoas;player=jogador;players=jogadores;noob=novato;pro=craque;team=time;fun=divertido;funny=engraçado;crazy=louco;
stupid=bobo;idiot=idiota;careful=cuidado;almost=quase;enough=suficiente;together=juntos;alone=sozinho;one=um;two=dois;
three=três;four=quatro;five=cinco;six=seis;ten=dez;hundred=cem;thousand=mil;lol=kkk;lmao=kkkk;rofl=rolando de rir;haha=haha;
omg=meu deus;wtf=que diabos;brb=já volto;gg=bom jogo;gj=bom trabalho;wp=bem jogado;np=sem problema;ty=obrigado;thx=valeu;
tyvm=muito obrigado;nvm=deixa pra lá;idk=não sei;imo=na minha opinião;btw=aliás;tbh=sinceramente;asap=o quanto antes;
gl=boa sorte;hf=divirta-se;irl=na vida real;rn=agora;fr=sério;ofc=claro;pst=me chama no privado;lf=procurando;
lfm=procurando mais gente;lfg=procurando grupo;wts=vendo;wtb=compro;inc=vindo aí;cya=até mais;gn=boa noite;wb=bem-vindo de volta;
grats=parabéns;gz=parabéns;gratz=parabéns;congrats=parabéns;fine=tudo bem;well=bem;sounds=parece;sound=som;thing=coisa;
things=coisas;stuff=coisas;lot=muito;lots=muitos;whole=inteiro;part=parte;side=lado;wall=parede;door=porta;room=sala;
floor=chão;water=água;fire=fogo;boat=barco;ship=navio;flight=voo;fly=voar;portal=portal;summon=invocar;port=portal;
hearth=pedra de regresso;spawn=nascer (monstro);respawn=nascer de novo;patrol=patrulha;pat=patrulha;add=monstro extra;
adds=monstros extras;aggro=ameaça;threat=ameaça;sheep=ovelha;trap=armadilha;stun=atordoar;kick=interromper;interrupt=interromper;
cast=lançar;casting=lançando;wipe=todos morreram;wiped=morremos todos;corpse=corpo;ghost=fantasma;spirit=espírito;
upgrade=melhoria;offspec=função secundária;main=principal;spec=especialização;talent=talento;talents=talentos;
craft=fabricar;mats=materiais;enchant=encantar;ore=minério;herb=erva;herbs=ervas;leather=couro;cloth=tecido;
recipe=receita;learn=aprender;train=treinar;trainer=instrutor;vendor=vendedor;repair=consertar;broken=quebrado;focus=focar;mark=marcar;share=compartilhar;skip=pular;pack=grupo de monstros;packs=grupos de monstros;immune=imune;
stand=ficar;skull=caveira;linen=linho;wool=lã;silk=seda;caster=conjurador;casters=conjuradores;aggro=aggro;
score=pontuação;deadmines=Minas Mortas;wc=WC;sm=SM;rfc=RFC;dm=DM;sfk=SFK;bfd=BFD;rfk=RFK;rfd=RFD;ulda=Uldaman;zf=ZF;
mara=Maraudon;brd=BRD;lbrs=LBRS;ubrs=UBRS;strat=Stratholme;scholo=Scholomance;cath=Catedral;gy=Cemitério;lib=Biblioteca;
arm=Arsenal;behind=atrás de;upgrade=melhoria;upgrades=melhorias;
uncle=tio;uncles=tios;year=ano;years=anos;team=time;aunt=tia;
tanks=tanques;healers=curadores;buffs=buffs;pet=mascote;totem=totem;totems=totens;dungeons=masmorras;cc=controle;taunt=provocar;nerf=enfraquecer;buffed=fortalecido;spells=feitiços;melee=corpo a corpo;ranged=à distância;dot=dano contínuo;hot=cura contínua;cooldown=recarga;cd=recarga;proc=proc;crit=crítico;ah=leilão;auction=leilão;stack=pilha;newbie=novato;
homework=dever de casa;beautiful=bonito;internet=internet;
plate=placa;plates=placas;gem=gema;gems=gemas;druid=druida;druids=druidas;peon=peão;peons=peões;peon's=peões;orc=orc;orcs=orcs;dung=masmorra;toilet=banheiro;ress=ressuscitar;r=são;cleave=cleave;camp=acampamento;camps=acampamentos;alarm=alarmar;burn=queimar;finish=acabar;finished=acabou;brother=irmão;even=até;joined=entrou;target=alvo;moon=lua;rare=raro;srry=desculpa;sry=desculpa;sor=desculpa;damn=droga;

]]

LD.EN2 = [[
how much do=quanto;you want=você quer;a patrol=uma patrulha;nice job everyone=bom trabalho pessoal;need tank=precisa de tanque;need healer=precisa de curador;need dps=precisa de dano;
anyone know=alguém sabe;does anyone know=alguém sabe;where is the=onde está o;where the=onde o;quest boss=chefe da missão;
can someone=alguém pode;can anyone=alguém pode;help me with=me ajudar com;with this=com esta;this quest=esta missão;
need 1 more=falta 1;need one more=falta 1;need 2 more=faltam 2;1 more=mais 1;i have to go=eu tenho que ir;have to=tem que;
i have=eu tenho;you have=você tem;we have=nós temos;thanks for the run=obrigado pela masmorra;for the run=pela masmorra;
the run=a masmorra;wait for mana=espera a mana;wait for=espera;dont pull=não puxa;don't pull=não puxa;dont pull yet=não puxa ainda;
don't pull yet=não puxa ainda;whats the price=qual o preço;what's the price=qual o preço;price for this=preço disto;
for this=por isto;i can=eu posso;make it=fazer;the mats=os materiais;that boss=aquele chefe;this boss=este chefe;
hit so hard=bate muito forte;so hard=muito forte;we need to=nós precisamos;need to=precisa;the adds=os monstros extras;
who is the=quem é o;can i=posso;roll need=rolar necessidade;on this=nisto;its an upgrade=é uma melhoria;it's an upgrade=é uma melhoria;
go go go=vai vai vai;nice job=bom trabalho;good job everyone=bom trabalho pessoal;where are you guys=onde vocês estão;
where are you=onde você está;you guys=vocês;im on my way=estou indo;i'm on my way=estou indo;does anyone have=alguém tem;
anyone have=alguém tem;a portal to=um portal para;how much do you want=quanto você quer;do you want=você quer;for it=por ele;
stop pulling=pare de puxar;so many=tantos;you are=você está;doing great=indo muito bem;i think=eu acho que;we should=nós deveríamos;
be careful=cuidado;there is=tem;there are=tem;anyone selling=alguém vendendo;anyone buying=alguém comprando;
ty for the=obrigado pelo;thanks for the=obrigado pelo;thx for the=valeu pelo;u need help=você precisa de ajuda;you need help=você precisa de ajuda;
ty for=obrigado por;thanks for=obrigado por;thx for=valeu por;thanks for the carry=valeu pela ajuda;thx for the carry=valeu pela ajuda;
ty for the carry=valeu pela ajuda;wait for me=me espera;for me=para mim;u need=você precisa;you need=você precisa;need help=precisa de ajuda;
i need=eu preciso;i pulled=eu puxei;i died=eu morri;can you=você pode;summon me=me invocar;invite me=me convida;help me=me ajuda;
follow me=me segue;need a healer=precisa de curador;need a tank=precisa de tanque;
no worries=sem problema;for real=sério;no way=de jeito nenhum;hang on=espera;let me=deixa eu;gotta go=preciso ir;be back=já volto;
good one=boa;nice one=boa;you too=você também;same here=eu também;me too=eu também;thank god=graças a deus;oh my god=meu deus;
what the hell=que diabos;are you kidding me=tá de brincadeira comigo;are you kidding=tá de brincadeira;you're welcome=de nada;
youre welcome=de nada;how are you=como você está;what's up=e aí;whats up=e aí;good night=boa noite;good morning=bom dia;
see you later=até mais;see ya=até mais;take care=se cuida;nice try=boa tentativa;well played=bem jogado;my god=meu deus;
thank you=obrigado;thanks a lot=muito obrigado;watch out=cuidado;be right back=já volto;right now=agora mesmo;
of course=claro;no problem=sem problema;good luck=boa sorte;have fun=divirta-se;well done=muito bem;good job=bom trabalho;
good game=bom jogo;let's go=vamos;lets go=vamos;go go=vai vai;need heal=preciso de cura;need mana=preciso de mana;
one more=mais um;last one=o último;my bad=foi mal;how much=quanto custa;in a sec=num segundo;hold on=espera;
wait for=espera o;come on=vamos lá;on my way=estou indo;see you=até mais;so fast=tão rápido;too fast=rápido demais;
slow down=mais devagar;i'm ready=estou pronto;im ready=estou pronto;are you ready=vocês estão prontos;
thanks for invite=obrigado pelo convite;thanks for the invite=obrigado pelo convite;thanks for inv=obrigado pelo convite;
ty for invite=obrigado pelo convite;ty for the invite=obrigado pelo convite;ty for inv=obrigado pelo convite;
thx for invite=valeu pelo convite;thx for the invite=valeu pelo convite;thx for inv=valeu pelo convite;
thanks for the inv=obrigado pelo convite;for the invite=pelo convite;for invite=pelo convite;for the inv=pelo convite;
thanks for the group=obrigado pelo grupo;ty for the group=obrigado pelo grupo;thx for the group=valeu pelo grupo;
thanks for group=obrigado pelo grupo;ty for group=obrigado pelo grupo;thx for group=valeu pelo grupo;
thanks for the help=obrigado pela ajuda;ty for the help=obrigado pela ajuda;thx for the help=valeu pela ajuda;
thanks for help=obrigado pela ajuda;ty for help=obrigado pela ajuda;thx for help=valeu pela ajuda;
thanks for the heals=obrigado pelas curas;ty for the heals=obrigado pelas curas;thx for the heals=valeu pelas curas;
thanks for heals=obrigado pelas curas;ty for heals=obrigado pelas curas;
thanks for the buff=obrigado pelo buff;ty for the buff=obrigado pelo buff;ty for buff=obrigado pelo buff;
thanks for the summon=obrigado pela invocação;ty for the summon=obrigado pela invocação;ty for summon=obrigado pela invocação;
thanks for the res=obrigado por ressuscitar;ty for the res=obrigado por ressuscitar;ty for res=obrigado por ressuscitar;
ty for rez=obrigado por ressuscitar;thanks for rez=obrigado por ressuscitar;ty for the rez=obrigado por ressuscitar;
thanks for the tank=obrigado por tanquear;ty for tank=obrigado por tanquear;thanks for tanking=obrigado por tanquear;
ty for tanking=obrigado por tanquear;thanks for healing=obrigado por curar;ty for healing=obrigado por curar;
thanks for the trade=obrigado pela troca;ty for the trade=obrigado pela troca;thanks for the gold=obrigado pelo ouro;
thanks for coming=obrigado por vir;ty for coming=obrigado por vir;thanks for waiting=obrigado por esperar;ty for waiting=obrigado por esperar;
thanks everyone=obrigado a todos;thanks all=obrigado a todos;ty all=obrigado a todos;thx all=valeu a todos;ty guys=valeu, pessoal;
thanks guys=valeu, pessoal;thx guys=valeu, pessoal;good luck everyone=boa sorte a todos;good luck all=boa sorte a todos;gl all=boa sorte a todos;gl everyone=boa sorte a todos;
inv please=me convida, por favor;inv pls=me convida, por favor;inv plz=me convida, por favor;invite please=me convida, por favor;
invite pls=me convida, por favor;i will=eu vou;i'll=eu vou;we will=nós vamos;we'll=nós vamos;you will=você vai;
i will tank=eu tanqueio;i'll tank=eu tanqueio;i can tank=eu posso tanquear;i will heal=eu curo;i'll heal=eu curo;
need to drink=preciso beber;need to=preciso;have to=tenho que;wait for the=espera o;wait for=espera;
behind me=atrás de mim;stay behind me=fica atrás de mim;in front of me=na minha frente;
can i roll need=posso rolar necessidade;roll need=rolar necessidade;need on this=necessidade nisto;need on that=necessidade nisso;
on this=nisto;on that=nisso;anyone need this=alguém precisa disto;anyone need that=alguém precisa disso;anyone need=alguém precisa;
need this=preciso disto;i need it=eu preciso;main spec=especialização principal;my main spec=minha especialização principal;
off spec=especialização secundária;is this an upgrade=isso é melhoria;upgrade for you=melhoria para você;
is it an upgrade=é melhoria;have a good night=boa noite;have a good one=até mais;have a good day=bom dia;have fun=divirta-se;
do you have=você tem;do you need=você precisa;do you want=você quer;do you know=você sabe;
whats your=qual é seu;what's your=qual é seu;what is your=qual é seu;gear score=GS;
how much for this=quanto custa isto;how much for that=quanto custa isso;how much for=quanto por;
anyone want to do=alguém quer fazer;anyone want to=alguém quer;anyone wanna=alguém quer;want to do=quer fazer;
the dungeon=a masmorra;the quest=a missão;do the dungeon=fazer a masmorra;one more run=mais uma masmorra;one more=mais um;
skip this pack=pula esse grupo de monstros;skip this=pula esse;watch out for=cuidado com;watch out=cuidado;look out=cuidado;
dont stand in=não fique no;don't stand in=não fique no;do not stand in=não fique no;stand in=ficar no;
my mana is low=minha mana está baixa;mana is low=mana está baixa;low mana=pouca mana;low on mana=com pouca mana;
let me buff you=deixa eu te dar buff;let me buff=deixa eu dar buff;let me=deixa eu;buff me=me dá buff;
nice heals=boas curas;good heals=boas curas;nice tank=bom tanque;nice tanking=bom tanque;great tank=ótimo tanque;
grats on the=parabéns pelo;grats on=parabéns pelo;gratz on=parabéns pelo;congrats on=parabéns pelo;congrats on the=parabéns pelo;
free for all=livre para todos;loot is free=saque livre;i have aggro=estou com o aggro;have aggro=está com o aggro;
i got aggro=estou com o aggro;lost aggro=perdi o aggro;can i join=posso entrar;
linen cloth=tecido de linho;wool cloth=tecido de lã;silk cloth=tecido de seda;mageweave cloth=tecido mágico;
copper ore=minério de cobre;tin ore=minério de estanho;iron ore=minério de ferro;mithril ore=minério de mithril;
thorium ore=minério de tório;copper bar=barra de cobre;iron bar=barra de ferro;mark the skull=marca a caveira;
the boss is=o chefe está;boss is immune=chefe está imune;is immune=está imune;summon please=me invoca, por favor;
summon pls=me invoca, por favor;i died=eu morri;we died=nós morremos;he died=ele morreu;she died=ela morreu;
years old=anos;year old=anos;uncle team=time dos tios;the uncles=os tios;we are the=nós somos o;we're the=nós somos o;
worked out=deu certo;everything worked out=deu tudo certo;it worked=deu certo;this place=este lugar;my internet=minha internet;the internet=a internet;
u guys=vocês;waiting for=esperando;wait for you=espera vocês;for yall=vocês;for y'all=vocês;we joined=nós entramos;i joined=eu entrei;when we joined=quando entramos;were at=estávamos na;was at=estava na;dont need=não precisa de;don't need=não precisa de;do not need=não precisa de;we dont need=não precisamos de;we don't need=não precisamos de;need plate=precisa de placa;you're not gonna=você não vai;youre not gonna=você não vai;not gonna=não vai;gonna=vai;i'm gonna=eu vou;im gonna=eu vou;will ress=vou ressuscitar;will res=vou ressuscitar;will rez=vou ressuscitar;take care with=cuidado com;do the cleave=dão cleave;why u=por que você;why you=por que você;why do you=por que você;you already got=você já tem;already got=já tem;you got=você tem;got one=tem um;you're not even=você nem está;youre not even=você nem está;not even=nem;sor back=desculpa, voltei;sorry back=desculpa, voltei;sry back=desculpa, voltei;have more=tem mais;have now=tem agora;the quest boss=o chefe da missão;mark target=marca o alvo;adds first=monstros extras primeiro;add first=monstro extra primeiro;lets finish=vamos terminar;let's finish=vamos terminar;need to kill fast=precisam morrer rápido;kill fast=matar rápido;
out of mana=sem mana;out of range=fora de alcance;line of sight=linha de visão;ready check=checagem de pronto;pulling now=puxando agora;wait a sec=espera um segundo;wait a bit=espera um pouco;one sec=um segundo;give me a sec=me dá um segundo;gimme a sec=me dá um segundo;almost there=quase lá;almost done=quase terminando;not yet=ainda não;good to go=pronto para ir;all set=tudo pronto;omw back=voltando;on the way=a caminho;what happened=o que aconteceu;what do you mean=o que você quer dizer;makes sense=faz sentido;fair enough=justo;sounds good=parece bom;never mind=deixa pra lá;nevermind=deixa pra lá;my fault=culpa minha;no idea=não faço ideia;for sure=com certeza;right away=agora mesmo;right here=bem aqui;right there=bem ali;next to=perto de;wait up=espera aí;hold up=espera aí;keep up=acompanha;catch up=alcançar;head back=voltar;port me=me dá portal;mage port=portal de mago;need port=preciso de portal;need summon=preciso de invocação;share quest=compartilha a missão;share pls=compartilha, por favor;got dc=caiu a net;lagging hard=travando muito;did someone have=alguém tinha;did anyone have=alguém tinha;does someone have=alguém tem;we're gonna=vamos;they're gonna=eles vão;you're gonna=você vai;youre gonna=você vai;he's gonna=ele vai;she's gonna=ela vai;im not gonna=não vou;i'm not gonna=não vou;we're not gonna=não vamos;

]]

LD.EN_CONTRACT = [[
don't=não;dont=não;can't=não pode;cant=não pode;won't=não vai;wont=não vai;isn't=não é;isnt=não é;aren't=não são;arent=não são;
didn't=não;didnt=não;doesn't=não;doesnt=não;wasn't=não era;wasnt=não era;weren't=não estavam;werent=não estavam;
shouldn't=não deveria;shouldnt=não deveria;wouldn't=não iria;wouldnt=não iria;couldn't=não poderia;couldnt=não poderia;
i'm=eu estou;im=eu estou;you're=você está;youre=você está;we'll=vamos;they'll=eles vão;he'll=ele vai;she'll=ela vai;
it's=é/está;thats=isso é;that's=isso é;let's=vamos;lets=vamos;we're=nós estamos;they're=eles estão;i'll=eu vou;
i've=eu tenho;ive=eu tenho;we've=temos;you've=você tem;they've=eles têm;you'll=você vai;he's=ele é;she's=ela é;there's=tem;what's=o que é;whats=o que é;where's=onde está;
]]

LD.ES = [[
adds=monstros extras;aggro=aggro (a atenção do monstro);agro=aggro (a atenção do monstro);encima=em cima;
quitar=tirar;quita=tira;quitad=tirem;quiten=tirem;quítamelo=tira ele de mim;quitamelo=tira ele de mim;
quitádmelo=tirem ele de mim;quitadmelo=tirem ele de mim;sacar=tirar;saca=tira;ayuda=ajuda;ayudadme=me ajudem;
busco=procuro;tires=role;tira=rola;todavia=ainda;todavía=ainda;cuesta=custa;fuerte=forte;materiales=materiais;
moriste=você morreu;primero=primeiro;estan=estão;bolsas=bolsas;patrulla=patrulha;pega=bate;haciendo=fazendo;diciendo=dizendo;
yendo=indo;viniendo=vindo;durmiendo=dormindo;muriendo=morrendo;pidiendo=pedindo;siguiendo=seguindo;bebiendo=bebendo;
lidera=lidera;mision=missão;
fuiste=foi;fui=fui;
q=que;k=que;xq=porque;porq=porque;tb=também;tmb=também;tmbn=também;x=por;d=de;toy=estou;ta=está;tas=está;ntp=não se preocupe;
npi=não faço ideia;nse=não sei;xfa=por favor;plis=por favor;grax=valeu;grcs=valeu;salu2=saudações;bss=beijos;tqm=te amo muito;
jsjs=kkk;jsjsjs=kkk;wey=cara;güey=cara;guey=cara;che=cara;pana=amigo;tía=moça;chaval=moleque;mola=é legal;chido=legal;
chévere=legal;chevere=legal;bacán=legal;bacan=legal;órale=beleza;orale=beleza;neta=sério;sip=sim;nop=não;ahorita=já já;
manco=ruim (no jogo);rata=pão-duro;joder=droga;mierda=droga;coño=caramba;hostia=caramba;ptm=droga;broma=brincadeira;
lag=lag;tranqui=tranquilo;flipante=incrível;pasada=incrível;crack=craque;
el=o;la=a;los=os;las=as;un=um;una=uma;unos=uns;unas=umas;y=e;o=ou;pero=mas;si=se;sí=sim;no=não;que=que;qué=o quê;
porque=porque;por=por;para=para;con=com;sin=sem;de=de;del=do;al=ao;en=em;a=a;es=é;son=são;está=está;esta=esta/está;
estoy=estou;estás=está;estamos=estamos;están=estão;soy=sou;eres=é;somos=somos;ser=ser;estar=estar;hay=tem/há;tengo=tenho;
tienes=tem;tiene=tem;tenemos=temos;tienen=têm;quiero=quero;quieres=quer;quiere=quer;puedo=posso;puedes=pode;puede=pode;
podemos=podemos;necesito=preciso;necesitas=precisa;necesitamos=precisamos;voy=vou;vas=vai;va=vai;vamos=vamos;van=vão;
ir=ir;ven=venha;vengo=venho;hacer=fazer;hago=faço;hace=faz;hecho=feito;dar=dar;doy=dou;dame=me dá;ver=ver;veo=vejo;
mira=olha;sé=sei;sabes=sabe;saber=saber;creo=acho;pienso=penso;gracias=obrigado;hola=oi;adiós=tchau;adios=tchau;
chao=tchau;buenas=boa;buenos=bons;bueno=bom;buen=bom;buena=boa;días=dias;noches=noites;tardes=tardes;perdón=desculpa;
perdon=desculpa;porfa=por favor;vale=ok;claro=claro;ya=já;ahora=agora;luego=depois;después=depois;despues=depois;
antes=antes;hoy=hoje;mañana=amanhã;ayer=ontem;siempre=sempre;nunca=nunca;también=também;tambien=também;tampoco=também não;
muy=muito;mucho=muito;muchos=muitos;muchas=muitas;poco=pouco;más=mais;mas=mais;menos=menos;todo=tudo;todos=todos;nada=nada;
algo=algo;alguien=alguém;nadie=ninguém;aquí=aqui;aqui=aqui;acá=aqui;aca=aqui;allí=ali;allá=lá;donde=onde;dónde=onde;
cuando=quando;cuándo=quando;como=como;cómo=como;quién=quem;quien=quem;cuál=qual;cual=qual;cuanto=quanto;cuánto=quanto;
yo=eu;tú=você;tu=seu/você;usted=o senhor;él=ele;ella=ela;nosotros=nós;ellos=eles;ellas=elas;mi=meu;mis=meus;me=me;
te=te;se=se;le=lhe;les=lhes;nos=nos;su=seu;sus=seus;este=este;esto=isto;eso=isso;ese=esse;esa=essa;grupo=grupo;
mazmorra=masmorra;jefe=chefe;botín=saque;botin=saque;objeto=item;arma=arma;armadura=armadura;misión=missão;mision=missão;
misiones=missões;sanador=curador;healer=curador;curar=curar;cura=cura;tanque=tanque;daño=dano;matar=matar;mata=mata;
maten=matem;muerto=morto;muere=morre;morir=morrer;muerte=morte;morí=morri;rápido=rápido;rapido=rápido;lento=lento;
despacio=devagar;fácil=fácil;facil=fácil;difícil=difícil;dificil=difícil;bien=bem;mal=mal;mejor=melhor;peor=pior;
nuevo=novo;otro=outro;otra=outra;mismo=mesmo;listo=pronto;listos=prontos;lista=pronta;espera=espera;esperar=esperar;
esperen=esperem;venga=vamos lá;dale=vai lá;sigue=segue;sigan=sigam;cuidado=cuidado;ayuda=ajuda;ayudar=ajudar;
ayúdenme=me ajudem;invitar=convidar;invita=convida;invítame=me convida;unir=entrar;unirme=entrar;entrar=entrar;salir=sair;
salgo=saio;comprar=comprar;vender=vender;vendo=vendo;compro=compro;precio=preço;oro=ouro;plata=prata;cobre=cobre;
dinero=dinheiro;nivel=nível;amigo=amigo;amigos=amigos;gente=pessoal;tío=cara;tio=cara;jaja=kkk;jajaja=kkk;jeje=hehe;
xd=kkk;maná=mana;montura=montaria;bolsa=bolsa;ciudad=cidade;camino=caminho;mapa=mapa;juego=jogo;jugar=jogar;
jugando=jogando;ganar=ganhar;gané=ganhei;perder=perder;tirar=rolar;tiren=rolem;necesidad=necessidade;codicia=ganância;
paso=passo;uno=um;dos=dois;tres=três;cuatro=quatro;cinco=cinco;diez=dez;minuto=minuto;minutos=minutos;segundo=segundo;
segundos=segundos;hora=hora;vez=vez;veces=vezes;día=dia;dia=dia;noche=noite;semana=semana;tiempo=tempo;casa=casa;
mundo=mundo;servidor=servidor;gran=grande;grande=grande;pequeño=pequeno;alto=alto;bajo=baixo;primero=primeiro;
último=último;ultimo=último;siguiente=próximo;bonito=bonito;genial=legal;guay=legal;increíble=incrível;malo=ruim;
verdad=verdade;cierto=certo;seguro=certeza;quizás=talvez;quizas=talvez;entonces=então;pues=pois;aunque=embora;
mientras=enquanto;hasta=até;desde=desde;sobre=sobre;entre=entre;contra=contra;detrás=atrás;cerca=perto;lejos=longe;
arriba=em cima;abajo=embaixo;dentro=dentro;fuera=fora;mejora=melhoria;equipo=equipamento/time;hechizo=feitiço;
habilidad=habilidade;beber=beber;comer=comer;agua=água;comida=comida;sin=sem;necesita=precisa;alguno=algum;
alguna=alguma;ninguno=nenhum;lo=o;ha=tem;he=tenho;has=tem;hemos=temos;han=têm;fue=foi;era=era;eran=eram;invitacion=convite;invitación=convite;minas=minas;bebo=eu bebo;irme=ir embora;necesitas=você precisa;tanquea=tanqueia;
tanqueo=tanqueio;tanquear=tanquear;mori=morri;morí=morri;resucitar=ressuscitar;resucita=ressuscita;resucitame=me ressuscita;
colmillos=presas;colmillo=presa;colimillos=presas;cuantos=quantos;cuántos=quantos;cuantas=quantas;cuántas=quantas;
tienes=você tem;estas=você está;estás=você está;cure=cure;cura=cura;lanzador=conjurador;ritmo=ritmo;años=anos;
latinos=latinos;latino=latino;trayectoria=trajetória;raids=raides;raid=raide;héroes=heróis;heroes=heróis;
bienvenidos=bem-vindos;bienvenido=bem-vindo;ganas=vontade;saludos=saudações;buscamos=procuramos;diferentes=diferentes;
disposicion=disposição;disposición=disposição;abierto=aberto;abierta=aberta;miembros=membros;contamos=contamos;
farms=farms;comunidad=comunidade;busca=procura;horarios=horários;reclutamos=recrutamos;hablanos=fale com a gente;
háblanos=fale com a gente;viene=vem;ambiente=ambiente;full=cheio;pve=PvE;pvp=PvP;wow=WoW;dungeons=masmorras;
ppl=pessoas;gang=turma;azeroth=Azeroth;latin=latino;spam=spam;
mana=mana;tank=tanque;heal=cura;heals=curas;dps=dps;boss=chefe;loot=saque;buff=buff;debuff=debuff;banda=raide;quest=missão;mob=monstro;mobs=monstros;bicho=monstro;bichos=monstros;pet=mascote;mascota=mascote;tótem=totem;totem=totem;item=item;drop=drop;pull=puxar;pullear=puxar;add=monstro extra;inv=convite;lvl=nível;xp=experiência;gg=bom jogo;afk=ausente;ok=ok;mazmorras=masmorras;dungeon=masmorra;hermandad=guilda;guild=guilda;spec=especialização;hechizos=feitiços;cuerpo a cuerpo=corpo a corpo;vendedor=vendedor;reparar=reparar;subasta=leilão;noob=novato;tíos=pessoal;tios=pessoal;parcero=parceiro;
chicos=pessoal;chicas=meninas;chico=garoto;chica=garota;tan=tão;internet=internet;
encantas=você encanta;encanta=encanta;nueva=nova;
vagabundo=vagabundo;vagabunda=vagabunda;moneda=moeda;monedas=moedas;

]]

LD.ES2 = [[
de la=da;de las=das;de los=dos;en la=na;en el=no;por la=pela;por el=pelo;con la=com a;con el=com o;
me puedes ayudar=você pode me ajudar;me puedes=você pode me;me tengo que ir=tenho que ir;tengo que=tenho que;hay que=tem que;
no tires=não role;no tires todavia=não role ainda;cuanto cuesta=quanto custa;cuánto cuesta=quanto custa;lo puedo hacer=posso fazer;
puedo hacer=posso fazer;si tienes=se você tem;matar a los=matar os;matar a la=matar a;a los=aos;para mi=para mim;para mí=para mim;
es mejora=é melhoria;voy en camino=estou a caminho;hay una=tem uma;hay un=tem um;ese jefe=esse chefe;pega fuerte=bate forte;
busco grupo=procuro grupo;
q onda=e aí;te fuiste=você saiu;se fue=saiu;a la=à;vamos a=vamos para;otra vez=de novo;
madre mía=minha nossa;madre mia=minha nossa;no mames=tá de brincadeira;qué onda=e aí;que onda=e aí;qué pasa=e aí;
que pasa=e aí;cómo estás=como você está;como estas=como você está;a ver=vamos ver;da igual=tanto faz;me da igual=tanto faz;
en serio=sério;de verdad=de verdade;ni idea=não faço ideia;no sé=não sei;no se=não sei;lo que sea=tanto faz;buena suerte=boa sorte;
bien hecho=muito bem;buen trabajo=bom trabalho;buena partida=boa partida;ya vengo=já volto;ahora vuelvo=já volto;
estás de broma=tá de brincadeira;estas de broma=tá de brincadeira;me cago en=droga;qué guay=que legal;que guay=que legal;
lo siento=sinto muito;por favor=por favor;tal vez=talvez;otra vez=de novo;de nuevo=de novo;me voy=vou embora;
buenas noches=boa noite;buenos días=bom dia;buenos dias=bom dia;buenas tardes=boa tarde;de nada=de nada;
no pasa nada=tudo bem;muchas gracias=muito obrigado;ya vuelvo=já volto;vamos ya=vamos logo;sin maná=sem mana;
sin mana=sem mana;que tal=tudo bem?;qué tal=tudo bem?;en camino=a caminho;
tengo el aggro=estou com o aggro;tengo aggro=estou com o aggro;tiene el aggro=está com o aggro;tienes el aggro=você está com o aggro;
quitádmelo de encima=tirem ele de cima de mim;quitadmelo de encima=tirem ele de cima de mim;
quítamelo de encima=tira ele de cima de mim;quitamelo de encima=tira ele de cima de mim;
quítenmelo de encima=tirem ele de cima de mim;quitenmelo de encima=tirem ele de cima de mim;
sácamelo de encima=tira ele de cima de mim;sacamelo de encima=tira ele de cima de mim;
me pega=está me batendo;me están pegando=estão me batendo;me estan pegando=estão me batendo;de encima=de cima;hola a todos=oi, pessoal;necesito un=preciso de um;necesito una=preciso de uma;necesitamos un=precisamos de um;necesitamos una=precisamos de uma;por la invitacion=pelo convite;por la invitación=pelo convite;gracias por la invitacion=obrigado pelo convite;
gracias por la invitación=obrigado pelo convite;voy a=vou;vas a=vai;va a=vai;tengo que irme=tenho que ir embora;
necesitas esto=você precisa disto;necesita esto=precisa disto;alguien necesita esto=alguém precisa disto;alguien necesita=alguém precisa;
me morí=morri;me mori=morri;me puedes resucitar=você pode me ressuscitar;cuantos colmillos=quantas presas;cuántos colmillos=quantas presas;
donde estas=onde você está;dónde estás=onde você está;donde estás=onde você está;buen trabajo equipo=bom trabalho, time;
que alguien me cure=alguém me cura;alguien me cure=alguém me cura;mata al=mata o;una mas=mais uma;una más=mais uma;
otra mas=mais uma;otra más=mais uma;a este ritmo=neste ritmo;en este ritmo=neste ritmo;de maná=de mana;
espera que bebo=espera que vou beber;quien tanquea=quem tanqueia;yo tanqueo=eu tanqueio;me invitas=me convida;
se me cayó=caiu;se me cayo=caiu;qué lugar=que lugar;que lugar=que lugar;el internet=a internet;mi internet=minha internet;
sin mana=sem mana;un segundo=um segundo;espera un poco=espera um pouco;todavia no=ainda não;todavía no=ainda não;ya voy=já estou indo;en camino=a caminho;que paso=o que aconteceu;qué pasó=o que aconteceu;no pasa nada=não tem problema;por supuesto=claro;esta bien=tudo bem;está bien=tudo bem;no tengo idea=não faço ideia;casi listo=quase pronto;estoy listo=estou pronto;alguien mas=mais alguém;alguien más=mais alguém;cuanto cuesta=quanto custa;cuánto cuesta=quanto custa;comparte mision=compartilha a missão;comparte misión=comparte a missão;

]]

-- palavras que denunciam a língua (para adivinhar qual é a da mensagem)
LD.MARK_EN = [[gtg brb idk ngl tbh bruh tho gonna kinda dunno lemme thx omw wyd hbu u ur the you is are i it and to of this that what with for have can will need just so they we my your be do not
any lol rofl lmao gonna wanna dont don't im i'm thanks thank please pls ty thx yes yeah no ok guys anyone where when how
why who here there go get got want know think wait one some more from out up down all its it's let's lets first back target mark adds skull rare sorry srry sry damn finished done yall]]
LD.MARK_ES = [[busco tires todavia estan moriste xq toy tas ntp npi wey che pana jsjs mola chido chevere bacan orale neta sip nop porfa plis grax tmb el los las y pero muy yo tú usted hay tengo tienes quiero necesito voy vamos gracias hola qué cómo dónde
está estoy soy eres bueno buenas también ahora jaja jajaja vale ya del al con una unos esto eso porfa quien alguien
nadie aquí puedo puedes tiene tenemos donde cuando mazmorra sanador ayuda esperen]]
LD.MARK_PT = [[vc vcs pq tbm blz vlw flw tmj obg pfv hj cmg ctg kd cade tava pera mano cara zoeira kkk você voce vc não nao sim é tá ta né ne eu meu minha tem tenho quero preciso pra para com uma um do da dos das
no na nos nas mas mais muito obrigado obg vlw valeu oi olá ola tchau kk kkk kkkk rs blz beleza aqui ali onde quando como
porque pq também tbm já agora depois bora galera cara mano então entao ainda fazer foi vai vou está estou isso essa esse
gente alguém ninguém masmorra curador ajuda esperem]]

-- frases prontas: { assunto, português, inglês, espanhol }
LD.PHRASES = {
	{ "group", "Oi! Posso entrar no grupo?", "Hi! Can I join the group?", "¡Hola! ¿Puedo unirme al grupo?" },
	{ "group", "Alguém quer fazer essa masmorra?", "Anyone want to run this dungeon?", "¿Alguien quiere hacer esta mazmorra?" },
	{ "group", "Procurando grupo para missões", "LFG for quests", "Busco grupo para misiones" },
	{ "group", "Pode me convidar?", "Can you invite me?", "¿Me puedes invitar?" },
	{ "group", "Sou curador", "I'm a healer", "Soy sanador" },
	{ "group", "Sou tanque", "I'm a tank", "Soy tanque" },
	{ "group", "Sou dano (DPS)", "I'm DPS", "Soy DPS" },
	{ "group", "Falta um curador", "We need a healer", "Nos falta un sanador" },
	{ "group", "Falta um tanque", "We need a tank", "Nos falta un tanque" },
	{ "group", "Estou chegando", "On my way", "Voy en camino" },
	{ "group", "Onde vocês estão?", "Where are you?", "¿Dónde están?" },
	{ "group", "Pode me invocar?", "Can you summon me?", "¿Me pueden invocar?" },
	{ "group", "Quem está liderando?", "Who's leading?", "¿Quién lidera?" },
	{ "group", "Todos prontos?", "Everyone ready?", "¿Todos listos?" },
	{ "fight", "Pronto!", "Ready!", "¡Listo!" },
	{ "fight", "Esperem, estou sem mana", "Wait, I'm out of mana", "Esperen, estoy sin maná" },
	{ "fight", "Preciso beber, 30 segundos", "Need to drink, 30 sec", "Necesito beber, 30 seg" },
	{ "fight", "Vou puxar", "I'll pull", "Voy a pullear" },
	{ "fight", "Cuidado com os extras", "Watch out for adds", "Cuidado con los adds" },
	{ "fight", "Mais devagar, por favor", "Slow down, please", "Más despacio, por favor" },
	{ "fight", "Esperem o tanque", "Wait for the tank", "Esperen al tanque" },
	{ "fight", "Me ajudem!", "Help me!", "¡Ayúdenme!" },
	{ "fight", "Estou com o aggro", "I have aggro", "Tengo el aggro" },
	{ "fight", "Corram!", "Run!", "¡Corran!" },
	{ "fight", "Morri, alguém me ressuscita?", "I died, can someone rez me?", "Morí, ¿alguien me revive?" },
	{ "fight", "Interrompam o feitiço", "Interrupt the cast", "Interrumpan el hechizo" },
	{ "fight", "Matem o curador primeiro", "Kill the healer first", "Maten al sanador primero" },
	{ "fight", "Boa! Próximo", "Nice! Next one", "¡Bien! El siguiente" },
	{ "loot", "Posso rolar Necessidade? É melhoria pra mim", "Can I need? It's an upgrade for me", "¿Puedo tirar necesidad? Es mejora para mí" },
	{ "loot", "Pode ficar, não preciso", "You can have it, I don't need it", "Quédatelo, no lo necesito" },
	{ "loot", "É melhoria pra você?", "Is it an upgrade for you?", "¿Es mejora para ti?" },
	{ "loot", "Ganância em tudo?", "Greed on everything?", "¿Codicia en todo?" },
	{ "loot", "Parabéns pelo item!", "Grats on the item!", "¡Felicidades por el objeto!" },
	{ "loot", "Alguém precisa disso?", "Does anyone need this?", "¿Alguien necesita esto?" },
	{ "loot", "Preciso do item da missão", "I need the quest item", "Necesito el objeto de misión" },
	{ "loot", "Esperem, vou saquear", "Wait, let me loot", "Esperen, voy a lootear" },
	{ "social", "Obrigado!", "Thanks!", "¡Gracias!" },
	{ "social", "Muito obrigado pela ajuda", "Thanks a lot for the help", "Muchas gracias por la ayuda" },
	{ "social", "De nada", "You're welcome", "De nada" },
	{ "social", "Desculpa, foi mal", "Sorry, my bad", "Perdón, mi culpa" },
	{ "social", "Boa, pessoal! Foi ótimo", "Good run, everyone!", "¡Buena partida, gente!" },
	{ "social", "Preciso sair, valeu o grupo", "Gotta go, thanks for the group", "Me tengo que ir, gracias por el grupo" },
	{ "social", "Volto já", "Be right back", "Ya vuelvo" },
	{ "social", "Sem problema", "No problem", "No hay problema" },
	{ "social", "Desculpa, não falo bem a língua", "Sorry, my English is not very good", "Perdón, no hablo bien español" },
	{ "social", "Sou do Brasil", "I'm from Brazil", "Soy de Brasil" },
	{ "social", "Bom dia!", "Good morning!", "¡Buenos días!" },
	{ "social", "Boa noite!", "Good night!", "¡Buenas noches!" },
	{ "social", "Quer ser meu amigo no jogo?", "Want to add me as a friend?", "¿Me agregas de amigo?" },
	{ "social", "Kkkk", "lol", "jajaja" },
	{ "trade", "Quanto custa?", "How much?", "¿Cuánto cuesta?" },
	{ "trade", "Vendo isto", "Selling this", "Vendo esto" },
	{ "trade", "Compro isto", "Buying this", "Compro esto" },
	{ "trade", "Faz por menos?", "Can you do it cheaper?", "¿Me lo dejas más barato?" },
	{ "trade", "Fechado!", "Deal!", "¡Trato hecho!" },
	{ "trade", "Me manda pelo correio", "Send it by mail, please", "Mándamelo por correo, por favor" },
	{ "trade", "Pode abrir a troca", "Open trade, please", "Abre el comercio, por favor" },
	{ "trade", "Você fabrica isto? Tenho os materiais", "Can you craft this? I have the mats", "¿Puedes fabricar esto? Tengo los materiales" },
	{ "trade", "Quanto você cobra?", "How much do you charge?", "¿Cuánto cobras?" },
	{ "trade", "Não, obrigado", "No, thanks", "No, gracias" },
}

-- português -> inglês / espanhol (para a prévia de quem digita em português).
-- Chaves SEM acento (a busca tira os acentos). Expressões primeiro: valem
-- mais que palavra por palavra.
LD.PT_EN2 = [[
pode ficar com ele=you can keep it;pode ficar com ela=you can keep it;pode ficar=you can keep it;fica pra voce=keep it;fica pra ti=keep it;
eu pego o proximo=I'll take the next one;eu pego=I'll take;pego o proximo=I'll take the next one;o proximo que vier=the next one that comes;
o proximo=the next one;a proxima=the next one;que vier=that comes;que cair=that drops;
tais de sacanagem comigo=are you kidding me;tas de sacanagem comigo=are you kidding me;tais de brincadeira comigo=are you kidding me;
tas de brincadeira comigo=are you kidding me;tais de sacanagem=are you kidding;tais de brincadeira=are you kidding;
para de dar roll=stop rolling;para de rolar=stop rolling;para de dar=stop;para de=stop;dando roll=rolling;dar roll=roll;da roll=roll;
em tudo=on everything;em coisa=on stuff;nao e pra ti=isn't for you;nao e pra voce=isn't for you;nao e para voce=isn't for you;
pra ti=for you;para ti=for you;pra voce=for you;para voce=for you;
se nao der=if it doesn't work out;se der=if possible;fica pra amanha=we'll leave it for tomorrow;fica para amanha=we'll leave it for tomorrow;
deixa pra amanha=let's leave it for tomorrow;to ai=I'm there;estou ai=I'm there;
nao demorem para chegar=don't take long to get here;nao demorem pra chegar=don't take long to get here;nao demora pra chegar=don't take long to get here;
nao demorem=don't take long;nao demora=don't take long;nao demore=don't take long;para chegar=to get here;pra chegar=to get here;
se nao vamos=otherwise we'll;se nao=otherwise;fazer so amanha=do it only tomorrow;fazer so hoje=do it only today;so amanha=only tomorrow;
so hoje=only today;so depois=only later;ja ja=in a bit;daqui a pouco=in a bit;
voce e=you are;vc e=you are;voce eh=you are;vc eh=you are;voce esta=you are;vc ta=you're;voce ta=you're;eu sou=I am;
ele e=he is;ela e=she is;nos somos=we are;eles sao=they are;isso e=this is;isso ta=this is;isso esta=this is;caro demais=too expensive;
ta caro=it's expensive;muito caro=too expensive;voce vem=are you coming;vc vem=are you coming;voces vem=are you guys coming;
pra dg=to the dungeon;pra masmorra=to the dungeon;na dg=in the dungeon;vc saiu do grupo=did you leave the group;
voce saiu do grupo=did you leave the group;saiu do grupo=left the group;vc saiu=did you leave;voce saiu=did you leave;
pocao de mana=mana potion;pocao de vida=health potion;pocoes de mana=mana potions;ainda nao=not yet;nao puxa ainda=don't pull yet;
espera o=wait for the;espera a=wait for the;espera os=wait for the;espera ai=wait a sec;obg pela ajuda=thanks for the help;
vlw pela ajuda=thanks for the help;pela ajuda=for the help;minha net caiu=my internet dropped;
mano do ceu=oh my god;meu deus do ceu=oh my god;meu deus=oh my god;nossa senhora=holy cow;
ta de brincadeira comigo=are you kidding me;esta de brincadeira comigo=are you kidding me;ta de sacanagem comigo=are you kidding me;
ta de brincadeira=are you kidding;esta de brincadeira=are you kidding;ta de sacanagem=are you kidding;so pode ser brincadeira=you gotta be kidding;
to brincando=just kidding;to zoando=just kidding;fala serio=get real;nem a pau=no way;de jeito nenhum=no way;sem chance=no chance;
ta ligado=you know;tipo assim=like;na moral=seriously;de boas=chill;suave na nave=all good;valeu demais=thanks a lot;e nois=we got this;
ta osso=it's tough;ta dificil=it's hard;ta facil=it's easy;que isso=no way;que merda=damn;pera ai=wait a sec;peraí=wait a sec;
pode crer=sure;mo legal=so cool;muito legal=very cool;muito louco=crazy;cade voce=where are you;kd voce=where are you;
caiu a net=my internet dropped;caiu minha net=my internet dropped;to lagado=I'm lagging;ta lagando=it's lagging;
e melhoria pra mim=it's an upgrade for me;e melhoria para mim=it's an upgrade for me;
por ai nao=not that way;por aqui nao=not this way;e serio que voce vai=are you seriously gonna;e serio que vai=are you seriously gonna;
e serio que vais=are you seriously gonna;e serio que voce=are you serious that you;e serio=seriously;serio mesmo=for real;
vais fazer=you're gonna do;tu vais=you're gonna;nao agra=don't aggro;nao agrar=don't aggro;nao puxa=don't pull;nao puxe=don't pull;
nao ataca=don't attack;nao ataque=don't attack;nao corre=don't run;nao corra=don't run;nao mata=don't kill;nao faz=don't do;
nao faca=don't do;nao toca=don't touch;nao pula=don't jump;nao para=don't stop;nao sai=don't leave;nao morre=don't die;
nao esquece=don't forget;nao esqueca=don't forget;nao espera=don't wait;nao vai la=don't go there;os bicho=the mobs;
os bichos=the mobs;esse bicho=this mob;aquele bicho=that mob;pegou agro=pulled aggro;pegou aggro=pulled aggro;
outra coisa=something else;alguma coisa=something;qualquer coisa=anything;nenhuma coisa=nothing;a mesma coisa=the same thing;
outro lugar=somewhere else;algum lugar=somewhere;qualquer lugar=anywhere;outra vez=again;toda vez=every time;
de vez em quando=every now and then;de qualquer jeito=anyway;do mesmo jeito=the same way;sem problema=no problem;
ta na hora do pau=it's time to fight;esta na hora do pau=it's time to fight;na hora do pau=time to fight;hora do pau=time to fight;ta na hora de=it's time to;esta na hora de=it's time to;ta na hora=it's time;esta na hora=it's time;e hora de=it's time to;hora de=time to;chegou a hora=the time has come;quebrar tudo=wreck everything;quebra tudo=wreck everything;vai dar pau=it's gonna go wrong;deu pau=it bugged out;mete o pau nele=beat him up;meter o pau=go all out;mete o pau=go all out;descer o pau=go all out;desce o pau=go all out;senta o pau=go all out;sentar o pau=go all out;pau a pau=neck and neck;que horas=what time;faz tempo=it's been a while;pouco tempo=a little while;muito tempo=a long time;ao mesmo tempo=at the same time;
vamos fazer=let's do;vou fazer=I'll do;vai fazer=will do;
nao vale a pena=it's not worth it;vale a pena=it's worth it;valeu a pena=it was worth it;nao compensa=it's not worth it;
compensa=it's worth it;por ai=that way;por aqui=this way;por la=over there;pra ca=over here;pra la=over there;
nao da pra=you can't;da pra=you can;nao da=can't;nao vai=won't;nao e=it's not;nao tem=there's no;nao precisa=no need;
nao pode=can't;nao vou=I won't;nao consigo=I can't;nao gosto=I don't like;nao entendo=I don't understand;nao faz mal=no worries;
nao se preocupe=don't worry;tanto faz=whatever;ta certo=right;esta certo=right;isso mesmo=exactly;com certeza=definitely;
sei la=dunno;acho que sim=I think so;acho que nao=I don't think so;pode ser=maybe;deixa pra la=never mind;deixa comigo=leave it to me;
pode deixar=I got it;faz sentido=makes sense;que pena=what a pity;que legal=cool;que bom=great;to com pressa=I'm in a hurry;
estou com pressa=I'm in a hurry;to cansado=I'm tired;estou cansado=I'm tired;to com fome=I'm hungry;vou comer=gonna eat;
ja era=it's over;ja foi=it's done;foi bom=it was good;foi otimo=it was great;muito bom=very good;muito obrigado mesmo=thanks so much;
nao foi nada=it was nothing;sem problemas=no problem;ate mais=see you;ate logo=see you soon;ate amanha=see you tomorrow;
mais tarde=later;agora nao=not now;agora sim=now we're talking;so um minuto=just a minute;um minuto=one minute;
um momento=one moment;ja vou=coming;fui=I'm off;bora la=let's go;
e ai=hey, what's up;e aí=hey, what's up;de boa=all good;tudo certo=all good;tudo tranquilo=all good;falou galera=see ya guys;
estou sem mana=I'm out of mana;to sem mana=I'm out of mana;sem mana=oom;preciso de mana=I need mana;preciso beber=I need to drink;
preciso de cura=I need heals;preciso de ajuda=I need help;preciso de=I need;precisa de=needs;precisamos de=we need;
eu preciso=I need;voce precisa=do you need;alguem precisa=does anyone need;alguem tem=does anyone have;alguem quer=anyone want;
alguem pode=can anyone;alguem para=anyone for;voce tem=do you have;voce pode=can you;pode me=can you;me convida=invite me;
me convide=invite me;pode me convidar=can you invite me;posso entrar=can I join;posso ir=can I come;posso rolar=can I roll;
quanto custa=how much for;quanto e=how much is;quanto voce cobra=how much do you charge;tudo bem=all good;ta bom=ok;
esta bom=ok;foi mal=my bad;de nada=you're welcome;por favor=please;por que=why;o que=what;com licenca=excuse me;
bom dia=good morning;boa tarde=good afternoon;boa noite=good night;boa sorte=good luck;bom jogo=good game;boa luta=good fight;
muito obrigado=thanks a lot;muito obrigada=thanks a lot;vamos la=let's go;bora la=let's go;vamos nessa=let's go;
ja volto=brb;volto ja=brb;estou indo=on my way;to indo=on my way;estou chegando=I'm coming;to chegando=I'm coming;
estou aqui=I'm here;to aqui=I'm here;estou pronto=I'm ready;to pronto=I'm ready;estao prontos=are you ready;
todo mundo pronto=everyone ready;nao sei=I don't know;eu sei=I know;nao tenho=I don't have;eu tenho=I have;
nao posso=I can't;eu posso=I can;nao quero=I don't want;eu quero=I want;nao preciso=I don't need;de novo=again;
mais um=one more;mais uma vez=one more time;falta um=we need one more;so um=just one;so mais um=just one more;
esperem=wait;espera=wait;espere=wait;cuidado com=watch out for;tenho que ir=I have to go;preciso ir=I have to go;
vou sair=I'm leaving;vou dormir=going to sleep;valeu o grupo=thanks for the group;obrigado pelo grupo=thanks for the group;
obrigado pela ajuda=thanks for the help;parabens pelo=grats on the;melhoria pra mim=an upgrade for me;melhoria para mim=an upgrade for me;
e melhoria=it's an upgrade;nao e melhoria=it's not an upgrade;quem lidera=who's leading;onde voces estao=where are you;
onde voce esta=where are you;onde fica=where is;como chego=how do I get;como faco=how do I;nao entendi=I didn't understand;
nao falo ingles=I don't speak English;falo portugues=I speak Portuguese;sou do brasil=I'm from Brazil;entrar na=join the;entrar no=join the;ter filho=have kids;ter filhos=have kids;
a gente=we;a gente vai=we're going;a gente ta=we're;deu tudo certo=it all worked out;deu certo=it worked;fica perto=is near;fica perto do=is near the;fica perto da=is near the;perto do=near the;perto da=near the;dever de casa=homework;nunca tinha vindo=had never come;tinha vindo=had come;nunca tinha=had never;
todo mundo=everyone;de todo mundo=from everyone;o drop de todo mundo=everyone's loot;ou não=or not;ou nao=or not;
pow cara=dude;po cara=dude;poxa cara=man;pow mano=bro;po mano=bro;
vou a=I'm going to the;vou ao=I'm going to the;vou pra=I'm going to the;vou pro=I'm going to the;vai a=he's going to the;vamos a=let's go to the;vamos ao=let's go to the;vamos pra=let's go to the;vamos pro=let's go to the;fui a=I went to the;fui ao=I went to the;fui pra=I went to the;
fora de alcance=out of range;sem alcance=out of range;quase la=almost there;quase pronto=almost ready;tudo pronto=all set;nao faco ideia=no idea;culpa minha=my bad;compartilha a missao=share the quest;compartilha missao=share quest;preciso de portal=I need a portal;me da portal=port me;travando muito=lagging hard;o que aconteceu=what happened;bem aqui=right here;bem ali=right there;perto de=next to;
nao ta afim de=aren't you down to;nao esta afim de=aren't you down to;nao ta a fim de=aren't you down to;nao esta a fim de=aren't you down to;ta afim de=down to;esta afim de=down to;ta a fim de=down to;esta a fim de=down to;to afim de=I'm down to;estou afim de=I'm down to;nao to afim de=I'm not down to;afim de=down to;a fim de=down to;vamo logo=let's hurry;vamos logo=let's hurry;bora logo=let's hurry;
tamo junto=we got this;calma ai=hold on;calma ae=hold on;segura ai=hold on;segura ae=hold on;espera ae=wait a sec;pera ae=wait a sec;falta pouco=almost done;quase morri=almost died;deu ruim=it went wrong;deu bom=it worked out;sem querer=by accident;manda inv=send invite;me da inv=invite me;me da res=res me;me da buff=buff me;bolsa cheia=bags full;vou reparar=gonna repair;vou vender=gonna sell;alguem on=anyone on;partiu dg=let's do a dungeon;
poderia nos convidar=could you invite us;poderia me convidar=could you invite me;poderia nos ajudar=could you help us;poderia me ajudar=could you help me;nos convidar=invite us;nos ajudar=help us;nos curar=heal us;nos invocar=summon us;nos ressuscitar=res us;me convidar=invite me;me ajudar=help me;me curar=heal me;me invocar=summon me;
pode testar=can you test;pode baixar=can you download;pode me avisar=can you let me know;me avisa=let me know;me avise=let me know;se gostou=if you liked it;se voce gostou=if you liked it;se vc gostou=if you liked it;se gostar=if you like it;se curtiu=if you liked it;eu agradeco=I appreciate it;te agradeco=I thank you;muito agradecido=much appreciated;nao funciona=doesn't work;ta bugado=it's bugged;esta bugado=it's bugged;ta travando=it's lagging;esta travando=it's lagging;me fala=tell me;me diz=tell me;o que achou=what did you think;que achou=what did you think;o que acha=what do you think;

]]
LD.PT_EN = [[
carro=car;carros=cars;pego=I'll take;pegou=took;vier=comes;cair=drop;caiu=dropped;
tais=you're;tas=you're;ti=you;teu=your;tua=your;teus=your;sacanagem=dirty trick;roll=roll;
chegar=arrive;chegou=arrived;chegando=coming;demorar=take long;demora=delay;senao=otherwise;
dg=dungeon;dung=dungeon;ta=it's;demais=too much;saiu=left;vem=come;pocao=potion;pocoes=potions;
pfv=please;pfvr=please;pf=please;msg=message;qnd=when;qdo=when;qm=who;oq=what;cmg=with me;ctg=with you;hj=today;amn=tomorrow;
td=everything;tds=everyone;mt=very;mto=very;msm=really;n=no;s=yes;ss=yes;nd=nothing;dnv=again;pdc=sure;sdds=miss you;fds=weekend;
tlg=you know;ngm=nobody;alg=someone;agr=now;q=that;kd=where is;cade=where is;eh=is;ne=right;neh=right;tava=was;pera=wait;
peraí=wait;bjs=kisses;zoeira=joke;brincadeira=joke;tipo=like;droga=damn;porra=damn;caralho=damn;puts=dang;putz=dang;aff=ugh;
affs=ugh;oxe=what;oxi=what;eita=whoa;vixe=oh no;vish=oh no;uai=huh;bah=wow;tri=very;irado=awesome;sinistro=awesome;brabo=awesome;
lagado=lagging;travou=froze;dc=disconnected;ceu=sky;inferno=hell;sorte=luck;azar=bad luck;
pow=man;po=man;agra=aggro;agrar=aggro;agrou=pulled aggro;agro=aggro;aggro=aggro;serio=serious;vais=you're gonna;
bixo=mob;bicho=mob;bichos=mobs;
coisa=thing;coisas=things;lugar=place;lugares=places;jeito=way;forma=way;problema=problem;problemas=problems;ideia=idea;
pergunta=question;resposta=answer;parte=part;lado=side;fim=end;comeco=start;meio=middle;volta=way back;rodada=round;
porta=door;sala=room;chao=floor;parede=wall;agua=water;fogo=fire;terra=earth;ar=air;arvore=tree;barco=boat;navio=ship;
estrada=road;ponte=bridge;cima=up;baixo=down;direita=right;esquerda=left;norte=north;sul=south;leste=east;oeste=west;
achou=found;viu=saw;falou=said;disse=said;sabia=knew;queria=wanted;podia=could;tinha=had;estava=was;era=was;foi=was;
fui=I went;fazendo=doing;indo=going;vindo=coming;jogando=playing;
matando=killing;procurando=looking for;esperando=waiting;acabou=it's over;acabei=I finished;terminei=I'm done;comecei=I started;
gosto=I like;gosta=likes;adoro=I love;odeio=I hate;entendi=got it;entende=understand;lembro=I remember;esqueci=I forgot;
cuidado=careful;rapidinho=real quick;agorinha=just now;logo=soon;cedo=early;tarde=late;sozinho=alone;juntos=together;
vale=worth;pena=pity;nossa=wow;caramba=wow;relaxa=relax;calma=calm down;exato=exactly;verdade=true;mentira=lie;
daew=hey;dae=hey;daí=hey;eae=hey;eai=hey;salve=hey;opa=hey;fala=hey;flw=see ya;falou=see ya;tmj=cheers;partiu=let's go;
top=awesome;massa=cool;show=great;suave=cool;firmeza=alright;tranquilo=chill;sussa=chill;demorou=sure;bele=ok;
eu=I;voce=you;vc=you;tu=you;ele=he;ela=she;a gente=we;voces=you guys;vcs=you guys;eles=they;elas=they;meu=my;minha=my;
meus=my;minhas=my;seu=your;sua=your;dele=his;dela=her;nosso=our;nossa=our;me=me;mim=me;te=you;comigo=with me;
o=the;a=the;os=the;as=the;um=a;uma=a;uns=some;umas=some;e=and;ou=or;mas=but;se=if;entao=so;porque=because;pq=because;
que=that;isso=this;isto=this;esse=this;essa=this;este=this;esta=this/is;aquele=that;aquela=that;aqui=here;ali=there;la=there;
ai=there;onde=where;quando=when;como=how;quem=who;qual=which;quais=which;quanto=how much;quantos=how many;
tudo=everything;todos=everyone;todo=every;nada=nothing;algo=something;alguem=someone;ninguem=nobody;algum=some;alguma=some;
muito=very;muitos=many;muita=a lot of;pouco=little;mais=more;menos=less;tambem=also;tbm=also;so=just;somente=only;
ja=already;ainda=still;agora=now;depois=later;antes=before;hoje=today;amanha=tomorrow;ontem=yesterday;sempre=always;
nunca=never;as vezes=sometimes;de=of;do=of the;da=of the;dos=of the;das=of the;em=in;no=in the;na=in the;nos=in the;
nas=in the;para=for;pra=for;pro=for the;com=with;sem=without;por=for;pelo=for the;pela=for the;sobre=about;ate=until;
perto=near;longe=far;dentro=inside;fora=outside;atras=behind;frente=front;nao=no/not;sim=yes;ok=ok;blz=ok;beleza=cool;
claro=sure;talvez=maybe;obrigado=thanks;obrigada=thanks;obg=thanks;vlw=thx;valeu=thanks;desculpa=sorry;desculpe=sorry;
oi=hi;ola=hello;tchau=bye;sou=I'm;estou=I'm;to=I'm;tou=I'm;estamos=we're;estao=they're;ser=be;estar=be;
tenho=I have;tem=has/there is;temos=we have;tinha=had;quero=I want;quer=wants;queremos=we want;preciso=I need;precisa=needs;
precisamos=we need;posso=I can;pode=can;podemos=we can;vou=I'm going to;vai=will;vamos=let's;bora=let's go;fazer=do;faco=I do;
faz=does;fiz=I did;ir=go;vir=come;venha=come;vem=come;ver=see;vi=I saw;olha=look;sabe=know;sei=I know;acho=I think;
achar=find;achei=I found;pegar=get;peguei=I got;pega=take;dar=give;dou=I give;comprar=buy;compro=buying;vender=sell;
vendo=selling;trocar=trade;pagar=pay;matar=kill;mata=kill;matei=I killed;matamos=we killed;morrer=die;morri=I died;
morreu=died;morto=dead;morreram=died;lutar=fight;atacar=attack;puxar=pull;puxa=pull;puxou=pulled;curar=heal;cura=heal;
curo=I heal;tanquear=tank;esperar=wait;parar=stop;comecar=start;ficar=stay;fica=stay;sair=leave;saio=I'm leaving;
entrar=join;entra=join;voltar=come back;volta=come back;correr=run;corre=run;corram=run;ajudar=help;ajuda=help;ajudem=help me;
convidar=invite;convida=invite;chamar=call;chama=call;rolar=roll;ganhar=win;ganhei=I won;perder=lose;perdi=I lost;
jogar=play;usar=use;abrir=open;abre=open;fechar=close;andar=walk;voar=fly;beber=drink;comer=eat;descansar=rest;
grupo=group;masmorra=dungeon;raide=raid;chefe=boss;monstro=mob;monstros=mobs;bicho=mob;bichos=mobs;missao=quest;
missoes=quests;item=item;itens=items;equipamento=gear;arma=weapon;armadura=armor;saque=loot;ouro=gold;prata=silver;
cobre=copper;dinheiro=money;preco=price;espada=sword;machado=axe;maca=mace;cajado=staff;escudo=shield;botas=boots;luvas=gloves;elmo=helm;anel=ring;colar=necklace;capa=cloak;pocao=potion;comida=food;agua=water;erva=herb;minerio=ore;couro=leather;tecido=cloth;barato=cheap;caro=expensive;nivel=level;vida=health;mana=mana;feitico=spell;
habilidade=skill;curador=healer;tanque=tank;dano=damage;necessidade=need;ganancia=greed;melhoria=upgrade;montaria=mount;
bolsa=bag;banco=bank;correio=mail;leilao=auction house;cidade=city;caminho=way;mapa=map;jogo=game;amigo=friend;amigos=friends;
pessoal=guys;galera=guys;cara=dude;mano=bro;gente=people;jogador=player;novato=noob;time=team;guilda=guild;
bom=good;boa=good;otimo=great;legal=cool;ruim=bad;melhor=better;pior=worse;grande=big;pequeno=small;rapido=fast;
devagar=slow;lento=slow;facil=easy;dificil=hard;novo=new;velho=old;primeiro=first;ultimo=last;proximo=next;mesmo=same;
outro=other;outra=other;pronto=ready;prontos=ready;cansado=tired;ocupado=busy;certo=right;errado=wrong;cheio=full;vazio=empty;
dois=two;tres=three;quatro=four;cinco=five;dez=ten;minuto=minute;minutos=minutes;segundo=second;segundos=seconds;
quebrar=break;quebra=break;quebrou=broke;quebrado=broken;quebrei=I broke;hora=hour;horas=hours;dia=day;noite=night;vez=time;vezes=times;kkk=lol;kkkk=lol;kkkkk=lol;rs=lol;haha=haha;ter=have;tenho=I have;temos=we have;filho=kid;filhos=kids;exigencia=requirement;exigencias=requirements;requisito=requirement;
somos=we are;sou=I am;sao=are;estamos=we are;tio=uncle;tios=uncles;tia=aunt;tias=aunts;
nova=new;novas=new;novos=new;atrasado=late;atrasada=late;atrasados=late;lago=lake;querem=they want;vamo=let's go;
drop=loot;drops=loot;pegando=taking;pegamos=we took;pegaram=they took;
poxa=man;
tamo=we're;tamu=we're;vamu=let's go;vdd=true;ctz=for sure;glr=guys;mlk=dude;demoro=let's do it;cheguei=I'm here;voltei=I'm back;tavam=they were;tavamo=we were;nois=we;ae=hey;aew=hey;perae=wait a sec;aguenta=hang on;tankando=tanking;curando=healing;farmando=farming;upando=leveling;rolando=rolling;wipei=I wiped;wipou=wiped;wipamo=we wiped;agrei=I pulled aggro;kitando=kiting;buffa=buff;ressa=res;morremo=we died;matamo=we killed it;precisamo=we need;queremo=we want;
poderia=could you;dps=dps;
testar=test;testa=test;testo=I test;testei=I tested;testou=tested;testando=testing;testado=tested;
gostar=like;gostei=I liked;gostou=liked;gostaria=I would like;gostando=liking;curtir=enjoy;curte=enjoys;curti=I enjoyed;curtiu=enjoyed;
agradecer=thank;agradeco=I appreciate it;agradece=thanks;agradeci=I thanked;agradeceu=thanked;
comentar=comment;comenta=comment;comento=I comment;comentei=I commented;comentou=commented;
baixar=download;baixa=download;baixei=I downloaded;baixou=downloaded;baixando=downloading;instalar=install;instala=install;instalei=I installed;instalou=installed;
atualizar=update;atualiza=update;atualizei=I updated;atualizou=updated;atualizacao=update;
acha=think;avisa=let me know;avisar=let know;avisei=I let know;avisou=let know;
paga=pay;pago=I pay;paguei=I paid;pagou=paid;cobrar=charge;cobra=charge;cobro=I charge;cobrei=I charged;cobrou=charged;
cancelar=cancel;cancela=cancel;cancelo=I cancel;cancelei=I canceled;cancelou=canceled;
sentir=feel;sente=feels;sinto=I feel;senti=I felt;sentiu=felt;leu=read;trago=I bring;mato=I kill;
muda=change;mudo=I change;tirar=remove;tira=remove;tiro=I remove;tirei=I removed;tirou=removed;
mandar=send;manda=send;mando=I send;mandei=I sent;mandou=sent;bater=hit;bate=hits;bato=I hit;bati=I hit;bateu=hit;curei=I healed;curou=healed;
apagar=delete;apaga=delete;apago=I delete;apaguei=I deleted;apagou=deleted;clicar=click;clica=click;clico=I click;cliquei=I clicked;clicou=clicked;
travar=freeze;trava=freezes;travado=stuck;bugar=bug out;buga=bugs out;bugou=bugged out;bugado=bugged;
salva=save;salvo=saved;tento=I try;abro=I open;fecho=I close;mostra=show;escolho=I choose;cria=create;
esquece=forget;entendeu=understood;colocar=put;coloca=put;coloco=I put;coloquei=I put;colocou=put;troca=trade;troco=I trade;troquei=I traded;trocou=traded;

]]
LD.PT_ES2 = [[
pode ficar com ele=puedes quedártelo;pode ficar=puedes quedártelo;fica pra voce=quédatelo;fica pra ti=quédatelo;
eu pego o proximo=yo cojo el próximo;eu pego=yo cojo;o proximo que vier=el próximo que salga;o proximo=el próximo;que vier=que salga;
que cair=que caiga;
tais de sacanagem comigo=¿me estás tomando el pelo;tas de sacanagem comigo=¿me estás tomando el pelo;tais de brincadeira comigo=¿me estás tomando el pelo;
tais de sacanagem=¿estás de broma;para de dar roll=deja de tirar;para de rolar=deja de tirar;para de=deja de;dando roll=tirando;
dar roll=tirar;em tudo=en todo;em coisa=en cosas;nao e pra ti=no es para ti;nao e pra voce=no es para ti;pra ti=para ti;pra voce=para ti;
se nao der=si no se puede;se der=si se puede;fica pra amanha=lo dejamos para mañana;fica para amanha=lo dejamos para mañana;
deixa pra amanha=dejémoslo para mañana;to ai=estoy ahí;estou ai=estoy ahí;
nao demorem para chegar=no tarden en llegar;nao demorem pra chegar=no tarden en llegar;nao demorem=no tarden;nao demora=no tardes;
para chegar=para llegar;pra chegar=para llegar;se nao vamos=si no, vamos a;se nao=si no;fazer so amanha=hacerlo solo mañana;
so amanha=solo mañana;so hoje=solo hoy;ja ja=ahorita;daqui a pouco=en un rato;
mais um chefe=otro jefe;mais um=otro más;
voce e=tú eres;vc e=tú eres;voce esta=estás;vc ta=estás;eu sou=yo soy;ele e=él es;isso e=eso es;isso ta=eso está;
isso esta=eso está;caro demais=demasiado caro;ta caro=está caro;voce vem=¿vienes;vc vem=¿vienes;pra dg=a la mazmorra;
vc saiu do grupo=te fuiste del grupo;voce saiu do grupo=te fuiste del grupo;saiu do grupo=se fue del grupo;pocao de mana=poción de maná;
pocao de vida=poción de vida;ainda nao=todavía no;nao puxa ainda=no pullees todavía;espera o=espera al;espera a=espera a la;
obg pela ajuda=gracias por la ayuda;vlw pela ajuda=gracias por la ayuda;pela ajuda=por la ayuda;caiu minha net=se me cayó internet;
minha net caiu=se me cayó internet;
mano do ceu=madre mía;meu deus do ceu=dios mío;meu deus=dios mío;ta de brincadeira comigo=¿me estás tomando el pelo;
esta de brincadeira comigo=¿me estás tomando el pelo;ta de brincadeira=¿estás de broma;esta de brincadeira=¿estás de broma;
to brincando=es broma;fala serio=en serio;nem a pau=ni de broma;de jeito nenhum=de ninguna manera;sem chance=ni hablar;
ta ligado=¿sabes;na moral=en serio;de boas=tranqui;valeu demais=muchas gracias;que isso=qué va;pera ai=espera un momento;
pode crer=claro;muito legal=muy guay;to lagado=tengo lag;ta lagando=hay lag;caiu a net=se me cayó internet;
e melhoria pra mim=es mejora para mí;e melhoria para mim=es mejora para mí;
por ai nao=por ahí no;e serio que voce vai=¿en serio vas a;e serio que vai=¿en serio vas a;e serio que vais=¿en serio vas a;
e serio=en serio;vais fazer=vas a hacer;nao agra=no hagas aggro;nao puxa=no pullees;nao ataca=no ataques;nao corre=no corras;
nao mata=no mates;nao faz=no hagas;nao sai=no salgas;nao esquece=no olvides;os bicho=los bichos;os bichos=los bichos;
outra coisa=otra cosa;alguma coisa=algo;qualquer coisa=cualquier cosa;a mesma coisa=lo mismo;outro lugar=otro sitio;
algum lugar=algún sitio;outra vez=otra vez;toda vez=cada vez;de qualquer jeito=de todos modos;ta na hora do pau=es hora de pelear;esta na hora do pau=es hora de pelear;na hora do pau=hora de pelear;hora do pau=hora de pelear;ta na hora de=es hora de;esta na hora de=es hora de;ta na hora=ya es hora;esta na hora=ya es hora;e hora de=es hora de;hora de=hora de;chegou a hora=llegó la hora;quebrar tudo=romperlo todo;quebra tudo=rompe todo;vai dar pau=va a salir mal;deu pau=se bugueó;mete o pau nele=dale duro;meter o pau=darle duro;mete o pau=dale duro;descer o pau=darle duro;desce o pau=dale duro;senta o pau=dale duro;sentar o pau=darle duro;pau a pau=parejos;que horas=qué hora;
faz tempo=hace tiempo;muito tempo=mucho tiempo;ao mesmo tempo=al mismo tiempo;
vamos fazer=vamos a hacer;
nao vale a pena=no vale la pena;vale a pena=vale la pena;valeu a pena=valió la pena;por ai=por ahí;por aqui=por aquí;
por la=por allá;nao da pra=no se puede;da pra=se puede;nao da=no se puede;nao vai=no va;nao e=no es;nao tem=no hay;
nao precisa=no hace falta;nao pode=no puede;nao vou=no voy;nao consigo=no puedo;nao gosto=no me gusta;nao entendo=no entiendo;
nao se preocupe=no te preocupes;tanto faz=me da igual;ta certo=está bien;isso mesmo=exacto;com certeza=claro que sí;
sei la=ni idea;acho que sim=creo que sí;acho que nao=creo que no;pode ser=puede ser;deixa pra la=olvídalo;deixa comigo=déjamelo a mí;
pode deixar=yo me encargo;faz sentido=tiene sentido;que pena=qué pena;que legal=qué guay;que bom=qué bien;
to com pressa=tengo prisa;estou com pressa=tengo prisa;to cansado=estoy cansado;estou cansado=estoy cansado;
ja era=ya fue;foi bom=estuvo bien;muito bom=muy bueno;nao foi nada=no fue nada;sem problemas=sin problemas;ate mais=hasta luego;
ate logo=hasta pronto;ate amanha=hasta mañana;mais tarde=más tarde;agora nao=ahora no;um minuto=un minuto;um momento=un momento;
ja vou=ya voy;bora la=vamos;
e ai=hola, qué tal;e aí=hola, qué tal;de boa=todo bien;tudo certo=todo bien;falou galera=chao gente;
estou sem mana=estoy sin maná;to sem mana=estoy sin maná;sem mana=sin maná;preciso de mana=necesito maná;
preciso beber=necesito beber;preciso de cura=necesito curación;preciso de ajuda=necesito ayuda;preciso de=necesito;
precisa de=necesita;precisamos de=necesitamos;alguem tem=¿alguien tiene;alguem quer=¿alguien quiere;alguem pode=¿alguien puede;
voce tem=¿tienes;voce pode=¿puedes;pode me convidar=¿me puedes invitar;me convida=invítame;posso entrar=¿puedo unirme;
posso rolar=¿puedo tirar;quanto custa=¿cuánto cuesta;tudo bem=todo bien;ta bom=vale;foi mal=perdón;de nada=de nada;
por favor=por favor;por que=por qué;o que=qué;bom dia=buenos días;boa tarde=buenas tardes;boa noite=buenas noches;
boa sorte=buena suerte;muito obrigado=muchas gracias;muito obrigada=muchas gracias;vamos la=vamos;ja volto=ya vuelvo;
volto ja=ya vuelvo;estou indo=voy en camino;to indo=voy en camino;estou pronto=estoy listo;to pronto=estoy listo;
nao sei=no sé;eu sei=lo sé;nao tenho=no tengo;eu tenho=tengo;nao posso=no puedo;nao quero=no quiero;nao preciso=no necesito;
de novo=otra vez;mais um=uno más;esperem=esperen;espera=espera;tenho que ir=me tengo que ir;valeu o grupo=gracias por el grupo;
obrigado pela ajuda=gracias por la ayuda;melhoria pra mim=mejora para mí;e melhoria=es mejora;onde voces estao=¿dónde están;
nao entendi=no entendí;sou do brasil=soy de Brasil;entrar na=entrar en la;entrar no=entrar en el;ter filho=tener hijos;ter filhos=tener hijos;
a gente=nosotros;deu tudo certo=salió todo bien;deu certo=salió bien;fica perto=queda cerca;fica perto do=queda cerca del;fica perto da=queda cerca de la;dever de casa=tarea;nunca tinha vindo=nunca había venido;tinha vindo=había venido;
todo mundo=todo el mundo;de todo mundo=de todos;o drop de todo mundo=el botín de todos;ou não=o no;ou nao=o no;
pow cara=tío;po cara=tío;poxa cara=vaya tío;pow mano=tío;po mano=tío;serio mesmo=en serio;
vou a=voy a la;vou ao=voy al;vou pra=voy a la;vou pro=voy al;vai a=va a la;vamos a=vamos a la;vamos ao=vamos al;vamos pra=vamos a la;vamos pro=vamos al;fui a=fui a la;fui ao=fui al;
quase pronto=casi listo;tudo pronto=todo listo;nao faco ideia=no tengo idea;culpa minha=culpa mía;o que aconteceu=qué pasó;compartilha a missao=comparte la misión;preciso de portal=necesito portal;travando muito=con mucho lag;bem aqui=justo aquí;bem ali=justo allí;
nao ta afim de=no tienes ganas de;nao esta afim de=no tienes ganas de;nao ta a fim de=no tienes ganas de;ta afim de=tienes ganas de;esta afim de=tienes ganas de;ta a fim de=tienes ganas de;to afim de=tengo ganas de;estou afim de=tengo ganas de;nao to afim de=no tengo ganas de;afim de=ganas de;a fim de=ganas de;vamo logo=apurémonos;vamos logo=apurémonos;bora logo=apurémonos;
tamo junto=estamos juntos;calma ai=espera un poco;calma ae=espera un poco;segura ai=aguanta;segura ae=aguanta;espera ae=espera un segundo;pera ae=espera un segundo;falta pouco=falta poco;quase morri=casi muero;deu ruim=salió mal;deu bom=salió bien;sem querer=sin querer;manda inv=manda invitación;me da inv=invítame;me da res=resucítame;me da buff=dame buff;bolsa cheia=bolsas llenas;vou reparar=voy a reparar;vou vender=voy a vender;alguem on=¿alguien conectado;partiu dg=vamos a mazmorra;
poderia nos convidar=podrías invitarnos;poderia me convidar=podrías invitarme;poderia nos ajudar=podrías ayudarnos;poderia me ajudar=podrías ayudarme;nos convidar=invitarnos;nos ajudar=ayudarnos;nos curar=curarnos;nos invocar=invocarnos;me convidar=invitarme;me ajudar=ayudarme;me curar=curarme;
pode testar=puedes probar;pode baixar=puedes descargar;pode me avisar=me puedes avisar;me avisa=avísame;me avise=avísame;se gostou=si te gustó;se voce gostou=si te gustó;se vc gostou=si te gustó;se gostar=si te gusta;se curtiu=si te gustó;eu agradeco=te lo agradezco;te agradeco=te lo agradezco;muito agradecido=muy agradecido;nao funciona=no funciona;ta bugado=está bugueado;esta bugado=está bugueado;ta travando=se está trabando;esta travando=se está trabando;me fala=dime;me diz=dime;o que achou=qué te pareció;que achou=qué te pareció;o que acha=qué te parece;

]]
LD.PT_ES = [[
boss=jefe;bosses=jefes;mim=mí;pego=cojo;pegou=tomó;vier=venga;cair=caer;caiu=cayó;
comigo=conmigo;contigo=contigo;
cara=tío;mano=hermano;
tais=estás;tas=estás;ti=ti;teu=tu;tua=tu;sacanagem=broma;roll=tirada;
ai=ahí;
chegar=llegar;chegou=llegó;demorar=tardar;demora=tarda;senao=si no;
dg=mazmorra;ta=está;demais=demasiado;saiu=se fue;vem=vienes;pocao=poción;pela=por la;pelo=por el;
pfv=por favor;pf=por favor;msg=mensaje;qnd=cuando;qm=quién;oq=qué;cmg=conmigo;ctg=contigo;hj=hoy;td=todo;tds=todos;mt=muy;
msm=mismo;n=no;s=sí;nd=nada;dnv=otra vez;agr=ahora;q=que;kd=dónde está;cade=dónde está;eh=es;ne=no;tava=estaba;pera=espera;
bjs=besos;brincadeira=broma;tipo=tipo;droga=mierda;porra=joder;puts=jo;putz=jo;aff=uf;eita=anda;vixe=madre mía;irado=genial;
brabo=genial;lagado=con lag;ceu=cielo;sorte=suerte;
pow=tío;po=tío;agra=aggro;agro=aggro;serio=serio;vais=vas a;bixo=bicho;bicho=bicho;bichos=bichos;
coisa=cosa;coisas=cosas;lugar=lugar;jeito=forma;forma=forma;problema=problema;ideia=idea;pergunta=pregunta;resposta=respuesta;
lado=lado;fim=fin;porta=puerta;agua=agua;fogo=fuego;arvore=árbol;barco=barco;estrada=camino;direita=derecha;esquerda=izquierda;
achou=encontró;viu=vio;disse=dijo;queria=quería;tinha=tenía;estava=estaba;era=era;foi=fue;
fazendo=haciendo;indo=yendo;jogando=jugando;matando=matando;procurando=buscando;esperando=esperando;acabou=se acabó;
terminei=terminé;gosto=me gusta;adoro=me encanta;odeio=odio;entendi=entendido;esqueci=olvidé;cuidado=cuidado;logo=pronto;
cedo=temprano;tarde=tarde;sozinho=solo;juntos=juntos;
vale=vale;pena=pena;nossa=guau;caramba=caramba;relaxa=tranqui;calma=calma;exato=exacto;verdade=verdad;
daew=hola;dae=hola;eae=hola;eai=hola;salve=hola;opa=hola;fala=hola;flw=chao;falou=chao;tmj=saludos;partiu=vamos;
top=genial;massa=genial;show=genial;suave=tranqui;tranquilo=tranquilo;bele=vale;
eu=yo;voce=tú;vc=tú;ele=él;ela=ella;voces=ustedes;vcs=ustedes;eles=ellos;meu=mi;minha=mi;seu=tu;sua=tu;
nosso=nuestro;o=el;a=la;os=los;as=las;um=un;uma=una;e=y;ou=o;mas=pero;se=si;entao=entonces;porque=porque;pq=porque;
que=que;isso=eso;isto=esto;aqui=aquí;ali=allí;la=allá;onde=dónde;quando=cuándo;como=cómo;quem=quién;qual=cuál;
quanto=cuánto;tudo=todo;todos=todos;nada=nada;algo=algo;alguem=alguien;ninguem=nadie;muito=muy;mais=más;menos=menos;
tambem=también;tbm=también;so=solo;ja=ya;ainda=todavía;agora=ahora;depois=después;antes=antes;hoje=hoy;amanha=mañana;
sempre=siempre;nunca=nunca;de=de;do=del;da=de la;em=en;no=en el;na=en la;para=para;pra=para;com=con;sem=sin;por=por;
nao=no;sim=sí;ok=vale;blz=vale;claro=claro;talvez=quizás;obrigado=gracias;obrigada=gracias;obg=gracias;vlw=gracias;
valeu=gracias;desculpa=perdón;oi=hola;ola=hola;tchau=adiós;sou=soy;estou=estoy;to=estoy;estamos=estamos;tenho=tengo;
tem=tiene;temos=tenemos;quero=quiero;preciso=necesito;precisamos=necesitamos;posso=puedo;pode=puede;podemos=podemos;
vou=voy a;vai=va a;vamos=vamos;bora=vamos;fazer=hacer;ir=ir;ver=ver;sei=sé;acho=creo;pegar=tomar;comprar=comprar;
vender=vender;vendo=vendo;compro=compro;matar=matar;mata=mata;morri=morí;morreu=murió;morto=muerto;puxar=pullear;
curar=curar;cura=cura;esperar=esperar;parar=parar;sair=salir;entrar=entrar;voltar=volver;correr=correr;corram=corran;
ajudar=ayudar;ajuda=ayuda;convidar=invitar;rolar=tirar;ganhar=ganar;perder=perder;jogar=jugar;usar=usar;beber=beber;
comer=comer;grupo=grupo;masmorra=mazmorra;chefe=jefe;monstro=monstruo;missao=misión;item=objeto;itens=objetos;
equipamento=equipo;arma=arma;armadura=armadura;saque=botín;ouro=oro;prata=plata;dinheiro=dinero;preco=precio;nivel=nivel;
vida=vida;mana=maná;curador=sanador;tanque=tanque;dano=daño;necessidade=necesidad;ganancia=codicia;melhoria=mejora;
quebrar=romper;quebra=rompe;quebrou=rompió;quebrado=roto;quebrei=rompí;montaria=montura;cidade=ciudad;jogo=juego;amigo=amigo;pessoal=gente;galera=gente;bom=bueno;boa=buena;otimo=genial;
legal=genial;ruim=malo;melhor=mejor;pior=peor;rapido=rápido;devagar=despacio;facil=fácil;dificil=difícil;novo=nuevo;
outro=otro;pronto=listo;prontos=listos;dois=dos;tres=tres;minuto=minuto;minutos=minutos;kkk=jaja;kkkk=jajaja;rs=jaja;ter=tener;filho=hijo;filhos=hijos;exigencia=requisito;exigencias=requisitos;requisito=requisito;
somos=somos;sou=soy;sao=son;estamos=estamos;tio=tío;tios=tíos;tia=tía;tias=tías;
guilda=hermandad;nova=nueva;novas=nuevas;novos=nuevos;atrasado=tarde;atrasada=tarde;perto=cerca;lago=lago;quer=quiere;querem=quieren;queremos=queremos;vamo=vamos;
drop=botín;drops=botín;pegando=tomando;peguei=tomé;pega=toma;pegamos=tomamos;pegaram=tomaron;pegue=toma;
poxa=vaya;puxa=vaya;
tamo=estamos;tamu=estamos;vamu=vamos;vdd=verdad;ctz=seguro;glr=gente;mlk=tío;demoro=dale;cheguei=llegué;voltei=volví;tavam=estaban;tavamo=estábamos;nois=nosotros;ae=hola;aew=hola;perae=espera un segundo;aguenta=aguanta;tankando=tanqueando;curando=curando;farmando=farmeando;upando=subiendo de nivel;rolando=tirando;wipei=morí;wipou=murió;wipamo=morimos;agrei=agarré aggro;kitando=kiteando;buffa=da buff;ressa=resucita;morremo=morimos;matamo=lo matamos;precisamo=necesitamos;queremo=queremos;
poderia=podrías;dps=dps;
testar=probar;testa=prueba;~testa=pruebas;testo=pruebo;testei=probé;testou=probó;~testou=probaste;testando=probando;testado=probado;
gostar=gustar;gosta=gusta;~gosta=te gusta;gostei=me gustó;gostou=te gustó;~gostou=te gustó;gostaria=me gustaría;gostando=gustando;
curtir=disfrutar;curte=disfruta;~curte=disfrutas;curti=me gustó;curtiu=le gustó;~curtiu=te gustó;
agradecer=agradecer;agradeco=agradezco;agradece=agradece;agradeci=agradecí;agradeceu=agradeció;
comentar=comentar;comenta=comenta;~comenta=comentas;comento=comento;comentei=comenté;comentou=comentó;~comentou=comentaste;
baixar=descargar;baixa=descarga;~baixa=descargas;baixei=descargué;baixou=descargó;~baixou=descargaste;baixando=descargando;
instalar=instalar;instala=instala;~instala=instalas;instalei=instalé;instalou=instaló;~instalou=instalaste;
atualizar=actualizar;atualiza=actualiza;atualizei=actualicé;atualizou=actualizó;atualizacao=actualización;
acha=cree;~acha=crees;achar=encontrar;achei=encontré;corre=corre;~corre=corres;puxo=pulleo;puxei=pulleé;puxou=pulleó;~puxou=pulleaste;
bater=pegar;bate=pega;~bate=pegas;bato=pego;bati=pegué;bateu=pegó;~bateu=pegaste;
olhar=mirar;olha=mira;~olha=miras;olho=miro;olhei=miré;olhou=miró;~olhou=miraste;
tirar=quitar;tira=quita;~tira=quitas;tiro=quito;tirei=quité;tirou=quitó;~tirou=quitaste;
mudar=cambiar;muda=cambia;~muda=cambias;mudo=cambio;mudei=cambié;mudou=cambió;~mudou=cambiaste;
avisar=avisar;avisa=avisa;~avisa=avisas;aviso=aviso;avisei=avisé;avisou=avisó;~avisou=avisaste;
pagar=pagar;paga=paga;~paga=pagas;pago=pago;paguei=pagué;pagou=pagó;~pagou=pagaste;
cobrar=cobrar;cobra=cobra;~cobra=cobras;cobro=cobro;cobrei=cobré;cobrou=cobró;~cobrou=cobraste;
cancelar=cancelar;cancela=cancela;~cancela=cancelas;cancelo=cancelo;cancelei=cancelé;cancelou=canceló;
sentir=sentir;sente=siente;~sente=sientes;sinto=siento;senti=sentí;sentiu=sintió;~sentiu=sentiste;
leu=leyó;~leu=leíste;trago=traigo;levar=llevar;leva=lleva;~leva=llevas;levo=llevo;levei=llevé;levou=llevó;~levou=llevaste;
pedir=pedir;pede=pide;~pede=pides;peco=pido;pedi=pedí;pediu=pidió;~pediu=pediste;
convida=invita;~convida=invitas;convido=invito;convidei=invité;convidou=invitó;~convidou=invitaste;
esquecer=olvidar;esquece=olvida;~esquece=olvidas;esqueco=olvido;esqueceu=olvidó;~esqueceu=olvidaste;entendeu=entendió;~entendeu=entendiste;
apagar=borrar;apaga=borra;~apaga=borras;apago=borro;apaguei=borré;apagou=borró;~apagou=borraste;
clicar=hacer clic;clica=haz clic;clico=hago clic;cliquei=hice clic;clicou=hizo clic;
travar=trabarse;trava=se traba;travou=se trabó;travado=trabado;bugar=buguearse;buga=se buguea;bugou=se bugueó;bugado=bugueado;
ficar=quedarse;fica=queda;~fica=quedas;fico=me quedo;fiquei=me quedé;ficou=quedó;~ficou=quedaste;
trocar=cambiar;troca=cambia;~troca=cambias;troco=cambio;troquei=cambié;trocou=cambió;~trocou=cambiaste;
tento=intento;abro=abro;fecho=cierro;escolho=elijo;cria=crea;~cria=creas;salva=salva;~salva=salvas;chama=llama;~chama=llamas;

]]

-- palavras que só mudam pelo acento (conferidas antes, com o acento)
LD.PT_EN_ACC = [[é=is;está=is;dá=give;nós=we;só=just;já=already;até=until;à=to the;às=to the;pôr=put;você=you;vocês=you guys;
]]
LD.PT_ES_ACC = [[é=es;está=está;dá=da;nós=nosotros;só=solo;já=ya;até=hasta;à=a la;você=tú;vocês=ustedes;
]]

-- chamamento no começo da frase, seguido de vírgula: "Bicho, ..." = "Dude, ..."
LD.VOCATIVE = { en = { bixo = "dude", bicho = "dude", mano = "bro", cara = "dude", velho = "dude", vei = "dude", vey = "dude",
	parca = "buddy", parceiro = "buddy", pow = "man", po = "man", galera = "guys", pessoal = "guys" },
	es = { bixo = "tío", bicho = "tío", mano = "hermano", cara = "tío", velho = "tío", vei = "tío", pow = "tío", po = "tío",
	parceiro = "colega", galera = "gente", pessoal = "gente" } }

-- Correções do inglês do chat (medidas com frases reais do caderno): palavra
-- do jogo no sentido certo e conjugação ("a|b|c|d" = ele/você | eu | nós | eles).
-- Estas vencem o EN / EN2 acima.
LD.EN_FIX = [[
pally=paladino;pallys=paladinos;paly=paladino;pali=paladino;shammy=xamã;shamy=xamã;sham=xamã;shaman=xamã;rogue=ladino;rogues=ladinos;
lock=bruxo;locks=bruxos;warlock=bruxo;warlocks=bruxos;mage=mago;mages=magos;druid=druida;priest=sacerdote;warrior=guerreiro;
darn=darnassus;darna=darnassus;darnasus=darnassus;stormwind=ventobravo;ironforge=altaforja;
its=é/está;ur=seu;ill=vou;then=depois;over=lá;up=pra cima;down=pra baixo;think=achar;thinking=pensando;
miss=perder;missing=que falta;missed=perdeu|perdi|perdemos|perderam;light=luz;clear=limpar;clearing=limpando;cleared=limpou|limpei|limpamos|limparam;
work=funcionar;works=funciona;working=funcionando;worked=funcionou;got=pegou|peguei|pegamos|pegaram;lost=perdeu|perdi|perdemos|perderam;
killed=matou|matei|matamos|mataram;went=foi|fui|fomos|foram;forgot=esqueceu|esqueci|esquecemos|esqueceram;did=fez|fiz|fizemos|fizeram;
made=fez|fiz|fizemos|fizeram;found=achou|achei|achamos|acharam;saw=viu|vi|vimos|viram;
summon=invocar;summoning=invocando;summoned=invocado;summ=invocar;summs=invocações;
actually=na verdade;tip=gorjeta;tips=gorjetas;thick=grosso;drinks=bebidas;head=cabeça;heads=cabeças;gotta=tem que;
vial=frasco;vials=frascos;rod=vara;shaft=haste;tablet=tábua;mold=molde;fist=punho;necklace=colar;chain=sequência;chains=sequência;
volley=saraivada;pool=piscina;spawn=aparece;spawned=apareceu;respawn=renasce;former=anterior;lingot=lingote;ingot=lingote;ingots=lingotes;
leather=couro;leathers=couros;leatherworking=couraria;mins=min;drops=itens;dung=masmorra;dungs=masmorras;grp=grupo;
bugged=bugado;rerun=repetir;reset=resetar;mvp=o melhor;bc=porque;cuz=porque;coz=porque;cause=porque;anyways=de qualquer jeito;
enchant=encantamento;fiery=ardente;crusader=cruzado;pretty=bem;lad=cara;dude=cara;dudes=caras;whole=inteiro;shortcut=atalho;
optional=opcional;stuff=coisas;port=portal;ports=portais;lookout=vigia;streamline=agilizar;cleave=golpe em área;camps=acampamentos;
camp=acampamento;peon=peão;peons=peões;fail=falha;faster=mais rápido;slower=mais devagar;closer=mais perto;easier=mais fácil;
yourself=você mesmo;myself=eu mesmo;sacrifice=sacrificar;anotgher=outro;invite=convite;grinding=farmando;till=até;
unless=a não ser que;power=poder;drop=dropar;havent=não;haven't=não;hasnt=não;hasn't=não;wanted=queria|queria|queríamos|queriam;
wants=quer;shit=merda;fuck=porra;graveyard=cemitério;us=a gente;nameless=sem nome;amulet=amuleto;spanish=espanhol;
buff=buff;buffs=buffs;grabbing=pegando;pop=fazer aparecer;combine=juntar;offline=offline;online=online;somewhere=algum lugar;these=esses;
spriest=sacerdote sombra;mallet=marreta;
bracer=braçadeira;bracers=braçadeiras;neck=colar;necks=colares;hands=mãos;gloves=luvas;boots=botas;cloak=capa;chest=peito;shoulders=ombros;wrist=pulso;wrists=pulsos;waist=cintura;legs=pernas;feet=pés;trinket=berloque;trinkets=berloques;
offhand=mão secundária;mainhand=mão principal;twohand=duas mãos;onehand=uma mão;
arcane=arcano;frost=gelo;shadow=sombra;nature=natureza;holy=sagrado;spellpower=poder mágico;spellblasting=explosão mágica;insight=intuição;revelation=revelação;recovery=recuperação;haste=aceleração;stamina=vigor;agility=agilidade;strength=força;intellect=intelecto;defense=defesa;speed=velocidade;
skinning=esfolamento;herbalism=herborismo;mining=mineração;tailoring=alfaiataria;blacksmithing=ferraria;alchemy=alquimia;engineering=engenharia;enchanting=encantamento;enchants=encantamentos;cooking=culinária;fishing=pesca;
]]

-- só na tradução (não ajudam a adivinhar a língua: também são português ou siglas)
LD.EN_GLOSS = [[
sw=ventobravo;org=orgrimmar;ah=leilão;dg=masmorra;em=eles;n=e;til=até;sp=poder mágico;agi=agilidade;str=força;int=intelecto;stam=vigor;def=defesa;
]]

LD.EN2_FIX = [[
dropped the=dropou o;dropped a=dropou um;got it=entendi;the exit=a saída;well go back=vamos voltar;we'll go back=vamos voltar;
i dont think=acho que não;i don't think=acho que não;dont think=acho que não;don't think=acho que não;at hand=do momento;
may have to=tenha que;might have to=tenha que;wont stop=não param de;won't stop=não param de;got em=peguei;its ok=tudo bem;it's ok=tudo bem;its fine=tudo bem;all good=tudo bem;its all good=tudo bem;
screw it=dane-se;messed up=deu ruim;my bad=foi mal;move up=avança;go up=subir;go down=descer;come to me=vem até mim;
over here=aqui;over there=ali;down here=aqui embaixo;down there=lá embaixo;up there=lá em cima;up top=lá em cima;up stairs=lá em cima;upstairs=lá em cima;
in here=aqui dentro;out here=aqui fora;back track=voltar;backtrack=voltar;go back=voltar;come back=voltar;get back=voltar;run back=voltar correndo;
circle back=voltar;turn around=dar a volta;turn in=entregar;this way=por aqui;that way=por ali;wrong way=caminho errado;the wrong way=o caminho errado;
keep going=continuar;how many more=quantos faltam;what ever=qualquer coisa;im up for=eu topo;i'm up for=eu topo;anyone down=alguém topa;
at least=pelo menos;in the middle of=no meio de;in the middle=no meio;on my way=a caminho;on my way over=a caminho;im done=terminei;i'm done=terminei;
get closer=chega mais perto;rare spawn=raro apareceu;it works=funciona;long as=contanto que;as long as=contanto que;look for=procura;
looking for=procurando;be on lookout for=fica de olho no;on lookout=de olho;follow my lead=me segue;the lead=o líder;
it's been=faz;its been=faz;has been=faz;that's all=é tudo;thats all=é tudo;all of=todo o;in middle=no meio;been a long time=faz muito tempo;a long time=muito tempo;
in the time=na hora;as hard=tão forte;really hard=muito forte;hit hard=bate forte;i guess=eu acho;seems like=parece que;
we can=podemos;we cant=não podemos;we can't=não podemos;we gotta=temos que;we have to=temos que;we need to=precisamos;we need=precisamos de;
we should=deveríamos;we may=talvez a gente;we might=talvez a gente;we will=vamos;we'll=vamos;well go=vamos;we could=a gente podia;
i cant=não consigo;i can't=não consigo;i gotta=tenho que;i have to=tenho que;i need to=preciso;i need=preciso de;i might=talvez eu;
i'll=vou;i will=eu vou;im gonna=vou;i'm gonna=vou;i would like to=eu queria;would like to=queria;i dont know=eu não sei;i don't know=eu não sei;
dont know=não sei;don't know=não sei;you dont know=você não sabe;you don't know=você não sabe;
you can=você pode;u can=você pode;you cant=você não pode;u cant=você não pode;u should=você devia;you should=você devia;
you need=você precisa de;u need=você precisa de;you need to=você precisa;u need to=você precisa;
where is he=onde ele está;where is she=onde ela está;where is it=onde está;where u at=onde você está;where are u=onde você está;
where you at=onde você está;where r u=onde você está;
rock guys=caras de pedra;rock guy=cara de pedra;swimming pool=piscina;end boss=chefe final;frost nova=nova de gelo;
running away=fugindo;run away=foge;next time=da próxima vez;around here=por aqui;around that=por ali;the whole thing=tudo;
anyone else=mais alguém;go left=vai pela esquerda;go right=vai pela direita;got out=fugiu;for a sec=por um segundo;
in front of=na frente do;in front=na frente;real quick=rapidinho;get started=começar;we get started=começarmos;
haven't done=nunca fiz;havent done=nunca fiz;tell me=me avisa;tell me when=me avisa quando;on foot=a pé;
might need=talvez precise;might be=talvez seja;might have been=talvez tenha sido;might come back=talvez volte;
we are good=estamos bem;im good=estou bem;i'm good=estou bem;ok back=ok voltei;im back=voltei;i'm back=voltei;
on ah=no leilão;in ah=no leilão;on the ah=no leilão;the rest=o resto;the rest of=o resto dos;as well=também;
most of them=a maioria deles;get in=entrar;leave the=sair do;leave the group=sair do grupo;join our=entra no nosso;
join the group=entra no grupo;thanks for invite=obrigado pelo convite;thanks for the invite=obrigado pelo convite;ty for invite=obrigado pelo convite;
good run=boa masmorra;kill your self=se mata;kill yourself=se mata;gl with it=boa sorte;use it=usa;tips appreciated=gorjetas bem-vindas;
tips are welcome=gorjetas são bem-vindas;flying over=voando para aí;going to=vai;is going to=vai;are going to=vão;
leave form=sair da forma;which one=qual;the one=o que;i did=eu fiz;was it=era;sorry bro=desculpa mano;so plan=então o plano;
really appreciate it=agradeço muito;appreciate it=agradeço;much appreciated=muito obrigado;
]]

-- Ajustes vindos do caderno do chat (dez/2026): palavras e expressões que apareceram no
-- servidor e saíam erradas ou sem tradução. Palavras iguais ao português ficam de fora
-- (atrapalhariam a detecção da língua).
LD.EN_FIX2 = [[
doin=fazendo;wat=o que;
hunter=caçador;hunters=caçadores;paladin=paladino;paladins=paladinos;drood=druida;king=rei;kings=bênção dos reis;
open=abrir;opened=abriu;opening=abrindo;enter=entrar;key=chave;keys=chaves;talk=falar;talking=falando;speak=falar;switch=trocar;
weird=estranho;whack=horrível;scuffed=bugado;valuable=valioso;tempted=tentado;probably=provavelmente;wherever=onde;
whenever=quando quiser;deeper=mais fundo;basically=basicamente;mission=missão;guide=guiar;explore=explorar;save=salvar;
return=voltar;random=aleatória;book=livro;person=pessoa;ramp=rampa;gate=portão;tombs=tumbas;cages=jaulas;body=corpo;
dog=cachorro;green=verde;purple=roxo;purp=roxo;orange=laranja;rocks=pedras;rock=pedra;stone=pedra;iron=ferro;
screen=tela;multiple=várias;dwarf=anão;session=sessão;markers=marcadores;gather=coletar;round=rodada;
smoke=fumar;rent=alugar;house=casa;family=família;necessary=necessário;young=jovem;name=nome;versions=versões;
correct=certo;fighters=lutadores;chinese=chinês;believe=acho;blacksmith=ferreiro;instant=instantâneo;mobility=mobilidade;
hidden=escondida;chamber=câmara;shield=escudo;princess=princesa;prophet=profeta;wep=arma;weap=arma;newbz=novatos;
dawg=mano;ima=vou;theres=tem;shes=ela está;hes=ele está;guess=acho;labyrinth=labirinto;pause=pausar;
using=usando;circles=círculos;fill=encher;jump=pular;check=olhar;following=seguindo;lacking=faltando;tele=teleportar;
form=forma;fat=gordo;shortly=logo;evasion=evasão;whirlwind=redemoinho;crusade=cruzado;heartstone=pedra de regresso;
appreciate=agradeço;else=mais;close=perto;
]]
LD.EN_GLOSS2 = [[
los=linha de visão;lfw=procurando trabalho;ig=eu acho;les=vamos;
]]
LD.EN2_FIX2 = [[
wat up=e aí;what up=e aí;how we doin=como estamos;how we doing=como estamos;how are we doing=como estamos;how u doin=como você está;how you doin=como você está;how u doing=como você está;how you doing=como você está;how r u=como você está;what are you doing=o que você está fazendo;what are you doin=o que você está fazendo;what r u doing=o que você está fazendo;wat r u doing=o que você está fazendo;what u doing=o que você está fazendo;
first time=primeira vez;my first time=minha primeira vez;not sure=não tenho certeza;im not sure=não tenho certeza;i'm not sure=não tenho certeza;
pick up=pegar;picked up=pegou;pick it up=pega;finishing up=terminando;a lot=muito;all day=o dia todo;the past two days=os últimos dois dias;
i got you=deixa comigo;i got you guys=deixa comigo pessoal;thats what she said=foi o que ela disse;that's what she said=foi o que ela disse;
call out=avisar;for ya=para você;see ya=até mais;in and out=entrar e sair;run in and out=entrar e sair correndo;
here that can=aqui que possa;party members=membros do grupo;of our party=do nosso grupo;of our party members=dos membros do nosso grupo;need heals=precisa de cura;
chain pulling=puxando em sequência;chain pull=puxar em sequência;
got your mana=vejo sua mana;he gets back=ele voltar;gets back=voltar;i have run this dungeon=eu fiz essa masmorra;
wont stop coming=não param de vir;won't stop coming=não param de vir;will get done=vai ser feito;where he is=onde ele está;
where she is=onde ela está;where is it=onde está;you right=você tem razão;you're right=você tem razão;ur right=você tem razão;
i dont need=eu não preciso de;i don't need=eu não preciso de;i dont need it=eu não preciso;i don't need it=eu não preciso;
we are finish=terminamos;we are done=terminamos;we're done=terminamos;thanks for grp=obrigado pelo grupo;thx for grp=obrigado pelo grupo;
ty for grp=obrigado pelo grupo;thanks for all=obrigado por tudo;thx guys for all=valeu pessoal por tudo;ty all for=obrigado a todos por;
if needed=se precisar;u havent done=você não fez;you havent done=você não fez;you haven't done=você não fez;so much=tanto;so many=tantos;
let me try=deixa eu tentar;lets me try=deixa eu tentar;what if=e se;that one=aquele;on that one=naquele;the ones that=os que;
for the ones that=para os que;trying to=tentando;trying to do=tentando fazer;i mean=quer dizer;all of them=todos eles;all of us=todos nós;
rain of fire=chuva de fogo;those guys=aqueles caras;its not=não é;it's not=não é;i have no=eu não tenho;have no=não tem;
a summon=uma invocação;i might need=talvez eu precise de;anyone need=alguém precisa de;anyone need to=alguém precisa;hearth out=voltar com a pedra de regresso;
im still missing=ainda me falta;i'm still missing=ainda me falta;try sharing=tenta compartilhar;will dps=vou dar dano;
can i have=pode me dar;can i get=pode me dar;can we=podemos;we left=deixamos;we just left=só deixamos;did we miss=a gente pulou;
we miss=pulamos;we missed=pulamos;come to u=ir até você;come to you=ir até você;running in circles=andando em círculos;
turn off=desliga;go cat=vira felino;go bear=vira urso;cat go bear=felino vira urso;lets go back=vamos voltar;let's go back=vamos voltar;
the final boss=o chefe final;someone else=outra pessoa;going back in=voltando lá para dentro;he's riding=ele está montado;
ive got it=peguei;i've got it=peguei;anyone mind if=alguém se importa se;off healing=curar de apoio;off heal=curar de apoio;
fall damage=dano de queda;take no fall damage=não toma dano de queda;cast bars=barras de lançamento;for free=de graça;
away for free=de graça;open trade=abre a troca;to if=para altaforja;port to if=portal para altaforja;go past=passar de;
bout to=prestes a;about to=prestes a;bout to be there=quase chegando;were close=estamos perto;so close=quase;
]]
LD.ES_FIX = [[
activa=ativa;activo=ativo;activos=ativos;activas=ativas;contenido=conteúdo;jugadores=jogadores;jugador=jogador;mejorar=melhorar;
clase=classe;clases=classes;ofrece=oferece;servicio=serviço;traes=traz;cualquier=qualquer;necesites=precisar;compañeros=companheiros;
compañero=companheiro;progresar=progredir;nuestras=nossas;nuestro=nosso;nuestra=nossa;nuestros=nossos;formacion=formação;formación=formação;
crecimiento=crescimento;reclutando=recrutando;recluta=recruta;reclutamos=recrutamos;primer=primeiro;asegura=garanta;equiparnos=nos equipar;
equiparse=se equipar;disfrutar=curtir;logros=conquistas;recibirán=vão receber;apoyo=apoio;lograr=conseguir;puesto=colocado;
apoyar=apoiar;comunicarse=se comunicar;únete=entre;unete=entre;amarillas=amarelas;trabajar=trabalhar;sirve=serve;salgan=saiam;
toxicidad=toxicidade;whispeame=me chama no sussurro;caja=caixa;invasiones=invasões;debo=devo;encantamiento=encantamento;
encantamientos=encantamentos;cae=cai;cabeza=cabeça;caiga=caia;campear=campar;haciendo=fazendo;viene=vem;incluido=incluído;
usas=usa;aventureros=aventureiros;vivir=viver;crecer=crescer;quedes=fique;flojera=preguiça;alla=lá;allá=lá;algun=algum;
pueda=possa;estancado=preso;mantenimientos=manutenções;mantenimiento=manutenção;ropa=roupa;agarras=pega;llegas=chega;
juguete=brinquedo;fijo=fixo;galleta=bolacha;vial=frasco;duelos=duelos;metro=metrô;chat=chat;disfruta=curte;jengibre=gengibre;picaros=ladinos;pícaros=ladinos;puertas=portas;abiertas=abertas;
valientes=valentes;dispuestos=dispostos;leyendas=lendas;vacio=vazio;vacío=vazio;casi=quase;compromiso=compromisso;enanos=anões;
invernadero=estufa;dime=me diz;patron=receita;patrón=receita;cuero=couro;estabilidad=estabilidade;fuego=fogo;portalsito=portalzinho;
ayudarme=me ajudar;ayude=ajude;razon=razão;razón=razão;compañía=companhia;reír=rir;portales=portais;ajedrez=xadrez;amigable=amigável;
tierras=terras;llega=chega;tenes=você tem;tenés=você tem;peleando=lutando;llegan=chegam;hara=vai fazer;hará=vai fazer;nombre=nome;
reyes=bênção dos reis;salvaje=selvagem;driuda=druida;ni=nem;debes=você deve;leveo=upar;levear=upar;gremio=guilda;dragona=dragoa;
olvides=esqueça;ignea=ígnea;ígnea=ígnea;agilidad=agilidade;paladin=paladino;tiren=soltem;loco=louco;
]]
LD.ES2_FIX = [[
cuanto vale=quanto custa;cuánto vale=quanto custa;de una=na hora;a nadie le importa=ninguém liga;vamos a hacer=vamos fazer;
vamos a ser=vamos ser;no vamos a ser=não vamos ser;ven a=venha;ni llegan=nem chegam;tu sabes=você sabe;tú sabes=você sabe;
dime tu=me diz você;tu traes=você traz;osea=ou seja;o sea=ou seja;re bueno=muito bom;esta re bueno=está muito bom;
a donde=pra onde;tierras del interior=terras agrestes;como se llega=como chega;me de=me dê;niños rata=crianças chatas;
con razon=por isso;con razón=por isso;no te olvides=não esqueça;tiren el buff=soltem o buff;yo tambien ocupo=eu também preciso;
subir de nivel=subir de nível;donde se vende=onde vende;esto te sirve=isso te serve;
]]

-- Revisão com as frases reais do caderno (23/12/2026): o que você escreve
-- (português -> inglês). Chaves sem acento, como as de cima; estas vencem.
LD.PT_EN_FIX = [[
chato=annoying;chata=annoying;chatos=annoying;chatas=annoying;direto=straight;esses=these;essas=these;
ficam=stay;ficava=was;ficavam=were;falta=missing;faltam=missing;faltou=missed;consigo=I can;consegue=can;conseguem=can;
conseguimos=we can;outro=another;outra=another;invocar=summon;invoca=summon;invocou=summoned;mesma=same;agilizar=speed things up;
acabamos=we're done;terminamos=we're done;terminou=it's done;deixamos=left;embaixo=below;curandeiro=healer;curandeira=healer;
curador=healer;bebida=drink;bebidas=drinks;pausa=break;tras=behind;reconectar=reconnect;compartilha=share;compartilhar=share;
compartilhando=sharing;ventobravo=Stormwind;altaforja=Ironforge;
desse=this;dessa=this;desses=these;dessas=these;deste=this;desta=this;porcaria=piece of junk;
]]
LD.PT_EN2_FIX = [[
so estamos=we're just;so estou=I'm just;nos vamos=we're going;
esperar o=wait for the;esperar a=wait for the;esperar os=wait for the;esperar as=wait for the;espera o=wait for the;espera a=wait for the;
esperando o=waiting for the;esperando a=waiting for the;esperando os=waiting for the;esperando as=waiting for the;
ja volta=will be right back;ja vem=is coming;ja temos=we already have;ja tenho=I already have;
me deu=gave me;me da=give me;me de=give me;me passa=pass me;me espera=wait for me;me convida=invite me;me chama=invite me;me manda=send me;
pra que serve=what's the use of;para que serve=what's the use of;
la dentro=in there;ali dentro=in there;aqui fora=out here;la fora=out there;ali embaixo=down there;la embaixo=down there;
aqui embaixo=down here;la em cima=up there;pra tras=behind;para tras=behind;dentro da=inside the;dentro do=inside the;
e uma boa=it's a good idea;na hora de=when it's time to;ate que enfim=finally;pois e=yeah;
sem condicoes=I can't take it anymore;sem condicao=I can't take it anymore;dar uma pausa=take a break;
tambem nao sei=I don't know either;eu tambem nao sei=I don't know either;
amigo nosso=our friend;amiga nossa=our friend;amigo meu=a friend of mine;amiga minha=a friend of mine;
tem como chamar=can you invite us;trocar pra=switch to;trocar para=switch to;
spec de healer=healer spec;spec de cura=healer spec;spec de tank=tank spec;spec de dps=dps spec;
a mesma=the same;o mesmo=the same;os mesmos=the same;as mesmas=the same;
nao esta conseguindo=can't;nao estou conseguindo=I can't;nao estamos conseguindo=we can't;nao estao conseguindo=can't;
mais um pouco=a bit longer;um pouco mais=a bit more;
fazer umas bebidas=make some drinks;fazer uma bebida=make a drink;faz umas bebidas=make some drinks;umas bebidas=some drinks;
uma bebidas=some drinks;fazer bebida=make drinks;
como voce fez isso=how did you do that;como vc fez isso=how did you do that;
falta so=we just need;faltam so=we just need;falta muito=much longer;falta pouco=almost there;ainda falta=still need;
sem estar=without being;sem esperar=without waiting;
bicho de pedra=stone mob;bichos de pedra=stone mobs;os bicho de pedra=the stone mobs;
eu que me confundi=my bad, I got confused;me confundi=I got confused;
sair e entrar=relog;sair e entrar de novo=relog;sair e entrar no jogo=relog;vou sair e entrar=I'm going to relog;
agradeco a todos=thanks everyone;ate gostaria=would really like to;confundo direto=I keep confusing;
sou tank=I'm a tank;eu sou tank=I'm a tank;sou healer=I'm a healer;eu sou healer=I'm a healer;sou curandeiro=I'm a healer;
eu sou curandeiro=I'm a healer;sou curador=I'm a healer;eu sou curador=I'm a healer;sou dps=I'm dps;eu sou dps=I'm dps;
voce e tank=you're a tank;vc e tank=you're a tank;voce e healer=you're a healer;vc e healer=you're a healer;
todas as=all the;todos os=all the;ou nao quer=or not;ou nao=or not;fazer uma bebidas=make some drinks;
ja estamos=we're already;nos ja estamos=we're already;nao tem la dentro=there's none in there;na hora=right away;
ir a=go to;ir pra=go to;ir para=go to;de barco=by boat;cidade baixa=Undercity;penhasco do trovao=Thunder Bluff;
um amigo nosso=a friend of ours;uma amiga nossa=a friend of ours;atras dele=behind him;atras dela=behind her;
na frente dele=in front of him;na frente dela=in front of her;na frente=ahead;ir na frente=go ahead;pode ir na frente=go ahead;
pode ir=you can go;pode pegar=you can take it;pode puxar=you can pull;acabou a mana=I'm out of mana;acabou minha mana=I'm out of mana;
nao sei nao=I don't know;por que nao=why not;pq nao=why not;vamos ou nao=are we going or not;
vai direto=go straight;direto pro=straight to the;direto para o=straight to the;
qual a melhor=what's the best;qual o melhor=what's the best;a melhor=the best;o melhor=the best;
]]
-- Pergunta (o trecho termina com "?") que começa com estas: em inglês a ordem muda
-- ("você quer?" = "do you want?", "consegue fazer?" = "can you make?")
LD.PT_EN2Q = [[
voce quer=do you want;vc quer=do you want;voces querem=do you guys want;vcs querem=do you guys want;
voce tem=do you have;vc tem=do you have;voces tem=do you guys have;vcs tem=do you guys have;
voce e=are you;vc e=are you;voce e tank=are you a tank;vc e tank=are you a tank;voce e healer=are you a healer;
vc e healer=are you a healer;voce e dps=are you dps;vc e dps=are you dps;
voce sabe=do you know;vc sabe=do you know;voce precisa=do you need;vc precisa=do you need;voces precisam=do you guys need;
voce vai=are you going;vc vai=are you going;voces vao=are you guys going;
voce pode=can you;vc pode=can you;voce consegue=can you;vc consegue=can you;voces podem=can you guys;voces conseguem=can you guys;
consegue=can you;conseguem=can you guys;pode=can you;podem=can you guys;poderia=could you;poderiam=could you guys;
tem como=can you;alguem pode=can someone;alguem consegue=can someone;compartilha=can you share;compartilham=can you guys share;
acabou=is it over;acabamos=are we done;terminamos=are we done;terminou=is it done;terminamos por aqui=are we done here;
ta chegando=are you almost here;esta chegando=are you almost here;
voce e de onde=where are you from;vc e de onde=where are you from;tem alguem=is anyone;da pra=can we;
]]
LD.PT_ES2_FIX = [[
na frente=adelante;ventobravo=Ventormenta;altaforja=Forjaz;
]]

-- O que chega (inglês e espanhol -> português)
LD.EN_FIX3 = [[
nw=sem problemas;room=sala;rooms=salas;buf=buff;bracers=braçadeiras;bracer=braçadeira;brcs=braçadeiras;
offhand=mão secundária;stats=atributos;regen=regeneração;plate=placa;mlee=corpo a corpo;ony=Onyxia;onyxia=Onyxia;
mauradon=Maraudon;maraudon=Maraudon;strg=força;agis=agilidade;w2h=arma de duas mãos;pst=me chama no sussurro;
mats=materiais;invi=convite;whisp=sussurro;wisp=sussurro;
]]
LD.EN2_FIX3 = [[
well go=vamos;well go back=vamos voltar;well need=vamos precisar;well pull=vamos puxar;well do=vamos fazer;well wait=vamos esperar;
well kill=vamos matar;well see=vamos ver;well try=vamos tentar;well get=vamos pegar;well have=vamos ter;well be=vamos estar;
well take=vamos pegar;well make=vamos fazer;well clear=vamos limpar;well start=vamos começar;well skip=vamos pular;
well run=vamos correr;well come back=vamos voltar;well rest=vamos descansar;well drink=vamos beber;
hello there=olá;dog water=lixo;may i=posso;this one=esse;is that a yes=isso é um sim;re roll=rolar de novo;only have=só tenho;
]]
LD.ES_FIX3 = [[
invi=convite;pide=pede;aguante=vigor;pecho=peito;brujos=bruxos;brujo=bruxo;chamanes=xamãs;
chaman=xamã;chamán=xamã;tíos=caras;buscando=procurando;hacemos=fazemos;niveles=níveis;
susurra=sussurre;susúrrame=me chama no sussurro;susurrame=me chama no sussurro;wisp=sussurro;whisp=sussurro;
pst=me chama no sussurro;villadorada=Vila Dourada;forjaz=Altaforja;ventormenta=Ventobravo;monedita=moedinha;
bagabunda=vagabunda;deberian=deveriam;deberían=deveriam;enfocada=focada;cancelables=canceláveis;prepagos=pré-pagos;
cerrarnos=nos fechar;onixia=Onyxia;guardia=guarda;buffadita=buffzinho;años=anos;levelear=upar;lumbre=fogo;
wachin=moleque;denme=me deem;
]]
LD.ES2_FIX3 = [[
donde putas=onde diabos;gran mariscal=Grão-Marechal;roca negra=Rocha Negra;cumbre de roca negra=Pico da Rocha Negra;
cumbre de roca negra superior=Pico da Rocha Negra Superior;todas las=todas as;todos los=todos os;me mato=me mato;
pide invi=peça convite;tus mats=seus materiais;sin mats=sem materiais;tengo mats=tenho materiais;los mats=os materiais;mis mats=meus materiais;
tira whisp=manda sussurro;al toque=rapidinho;el foco=o foco;
]]

-- palavras que só existem numa das línguas (para reconhecer frases curtas:
-- "he gives another quest", "algun mago me hace portal")
LD.MARK_EN = LD.MARK_EN .. [[ he she his him them their nobody someone something another too now doesnt didnt cant can't wont
won't isnt isn't was were has had does did would could should been being or but if then than only still very really]]
LD.MARK_ES = LD.MARK_ES .. [[ hace hacer hacen haces algun alguna alguno algunos mejor mucho mucha muchos ustedes tienen uno es
aun sabes dame dime tanke deseas hermandad pues entonces]]
LD.MARK_PT = LD.MARK_PT .. [[ ele ela eles elas dele dela vamos só nós lá aí]]
