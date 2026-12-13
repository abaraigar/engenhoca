# Como publicar a Engenhoca no CurseForge

Só a primeira vez dá trabalho. Depois, cada versão nova é: mudar o número, fazer commit e criar uma tag.

## Já pronto (é só usar)

- **Logo do projeto:** `ferramentas/curseforge/logo.png` (512x512, desenho próprio, sem arte da Blizzard).
- **Zip de teste / envio manual:** `.release/Bugiganga-1.0.0.zip` (o mesmo conteúdo que o GitHub vai mandar: 37 arquivos, ~2 MB).
- **Traduções:** os 2135 textos existem em português, inglês e espanhol.

### Textos para colar no CurseForge

| Campo | O que colar |
|---|---|
| Nome | `Engenhoca` |
| Resumo (Summary) | `All-in-one helper for WoW Forever. Starts off: turn on only what you want.` |
| Categoria principal | *Miscellaneous* |
| Outras categorias | *Map & Minimap*, *Professions*, *Auction & Economy*, *Unit Frames*, *Chat & Communication* |
| Licença | *GNU General Public License version 3 (GPLv3)* |
| Descrição | o `README.md` inteiro (o editor aceita Markdown) |
| Logo | `ferramentas/curseforge/logo.png` |

### Fotos para tirar no jogo (a página fica bem melhor com elas)
1. A janela da Engenhoca aberta na aba Personagem (com o exemplo do contorno).
2. O guia do primeiro login num passo com desenho (`/engenhoca guia`).
3. O mapa-múndi com os ícones e a seta de viagem.
4. O chat discreto com uma mensagem traduzida (passe o mouse no [EN]).
5. A janela de profissão com o guia pequeno ao lado.
6. O leilão com a aba Vender/Profissões.


### 1. Criar o projeto no CurseForge
1. Entre em https://authors.curseforge.com e crie um projeto novo: jogo **World of Warcraft**, categoria à sua escolha (ex.: *Miscellaneous* ou *Map & Minimap*).
2. Nome: **Engenhoca**. Resumo: a primeira frase do README. Descrição: cole o README.md.
3. Licença: **GNU General Public License version 3 (GPLv3)**.
4. Anote o **Project ID** (aparece na página do projeto, em "About Project").

### 2. Colocar o Project ID no addon
No `Bugiganga.toc`, logo abaixo de `## X-License`, acrescente a linha:

    ## X-Curse-Project-ID: 123456

(troque 123456 pelo número do seu projeto).

### 3. Criar o token de envio
Em https://legacy.curseforge.com/account/api-tokens (ou em *Account > API Tokens*), gere um token com o nome "GitHub".

### 4. Subir para o GitHub
1. Crie um repositório **vazio** no GitHub chamado `engenhoca`, sem README nem licença.
2. Em *Settings > Secrets and variables > Actions*, crie o segredo **CF_API_KEY** com o token do passo 3.
3. Na pasta `C:\projetos\pessoal\engenhoca`:

       git remote add origin https://github.com/SEU_USUARIO/engenhoca.git
       git push -u origin main

### 5. Publicar a 1.0.0

    git tag v1.0.0
    git push origin v1.0.0

O GitHub (aba *Actions*) empacota a pasta `Bugiganga`, sem README, PUBLICAR e ferramentas, e manda para o CurseForge. Em poucos minutos a versão aparece lá.

Na primeira vez, confira no CurseForge se a versão do jogo saiu como **WoW Forever** (Interface 16001). Se não saiu, ajuste à mão nessa primeira versão.

## Cada versão nova

1. Mude a versão nos dois lugares: `## Version` no `Bugiganga.toc` e `NS.VERSION` no `Bugiganga.lua`.
2. Escreva o que mudou no `CHANGELOG.md` (vai para a página da versão no CurseForge).
3. Faça o commit e crie a tag com o mesmo número:

       git commit -am "Versão 1.0.1"
       git push
       git tag v1.0.1
       git push origin v1.0.1

Tags com `-beta` ou `-alpha` no nome (ex.: `v1.1.0-beta1`) saem como beta/alpha no CurseForge.

## Sem GitHub (manual)
Zipe a pasta do addon com o nome `Bugiganga` dentro do zip, sem `README.md`, `PUBLICAR.md`, `ferramentas`, `.github` e `.git`, e envie em *Upload File* na página do projeto.
