# SKIN

**Ele está usando a sua skin.**

Terror multiplayer para Roblox, em estilo analog horror. Um jogo de **epikdata** e **yink64**.

São cinco noites numa casa, das 22:00 às 06:00, gravadas numa fita VHS. Lá fora existe o **Ocupante**. Ele copia o avatar de quem está dentro da casa, bate na porta e espera alguém abrir.

---

## O menu e o lobby

Ao entrar, você está no fim de um **corredor escuro de uma casa velha**. Lá no fundo, perto da janela, existe alguém parado: é **você**, com o seu próprio avatar.

- Cada vez que as lâmpadas piscam, ele está **mais perto**.
- Primeiro ele só fica parado. Depois passa a **encarar** a câmera. Depois **inclina a cabeça** de um jeito errado.
- Quando chega perto o bastante, as luzes apagam, e quem aparece é o **Ocupante**, colado na tela.
- Aí tudo recomeça, com o título piscando frases como "ESSA NÃO É VOCÊ".

O menu tem **JOGAR**, **COMO JOGAR** e **CRÉDITOS**. Tudo aparece como a tela de um videocassete: o título "SKIN" com as cores escorregando, a opção escolhida vira uma barra clara, contador de fita, ruído e "◀◀ REW" ao entrar no jogo.

- Cada **fita** do lobby aparece como uma fita cassete de verdade: etiqueta escrita à mão com o nome do dono, os rostos de quem já entrou, os lugares vazios e o carimbo **CHEIA** quando lota.
- Ao gravar uma fita nova, você escolhe quantas pessoas vão na casa vendo **bonequinhos**. Sempre aparece **um a mais**, vermelho, um pouco mais alto e tremendo: "se a TV contar 5, uma delas não é gente".
- Dentro da fita, cada pessoa tem um quadrinho com foto. Os lugares vazios mostram estática. Quando a fita vai começar, uma **contagem enorme** aparece por cima do corredor.

**Controles do menu:** mouse ou toque; no teclado, **↑ ↓** escolhem, **Enter** confirma, **Backspace** volta e **← →** mudam o número de pessoas; no controle, o direcional, **A** e **B**.

No celular, a tela fica maior e o menu vai para o lado do texto do videocassete, para nada ficar embaixo dele.

### Fitas (grupos de 1 a 8 pessoas)

Em **JOGAR** aparece a lista de **fitas**. Cada fita é um grupo que vai jogar junto, numa casa só dele.

- **+ GRAVAR NOVA FITA:** escolha quantas pessoas vão na casa, de **1 a 8** (1 = **sozinho**). Pode marcar **SÓ AMIGOS** para que só os amigos de quem criou possam entrar.
- **ENTRAR:** entra numa fita que ainda tem vaga. Se a fita estiver cheia, aparece **CHEIA**.
- Quando a fita **enche**, ela começa sozinha depois de alguns segundos. A fita de 1 pessoa começa em 3 segundos.
- O **dono** da fita (marcado como **DONO**) pode:
  - mudar o número de pessoas com **◀ ▶**, mas nunca para menos do que as que já estão lá;
  - ligar ou desligar **SÓ AMIGOS**;
  - **TIRAR** alguém da fita;
  - apertar **COMEÇAR AGORA** sem esperar encher.
- Se o dono sair, a próxima pessoa da fita vira dona.
- **SAIR DA FITA** volta para a lista. Se alguém sair durante a contagem, a contagem para, a não ser que o dono tenha mandado começar.

Quando a fita começa, a tela rebobina e todo mundo da fita vai junto para um **servidor só deles**, onde as cinco noites acontecem. Lá, o jogo espera todas as pessoas da fita chegarem (no máximo 30 segundos) antes de começar.

Depois do final, ou para quem foi levado e está só assistindo, aparece o botão **VOLTAR AO LOBBY**. No fim da fita, todo mundo volta para o lobby automaticamente.

---

## Como se joga

- A **TV da sala** conta quantas pessoas existem na casa. Se a contagem tiver uma pessoa a mais, uma delas não é gente.
- A cada noite a TV ensina **um jeito de reconhecer as cópias**:
  - não têm sombra;
  - não fazem barulho ao andar;
  - não param de olhar para você;
  - escrevem o próprio nome errado;
  - são um pouco mais altas;
  - fazem as luzes piscarem perto delas.
- **Agarre** quem você acha que é uma cópia (segure **E**). Leve até a **porta da frente** e **jogue pra fora**.
  - Se for uma cópia, ela se desdobra e mostra o que é.
  - Se for uma pessoa, ela fica do lado de fora e precisa bater na porta para alguém abrir.
- Quem é agarrado **se debate** (aperte **ESPAÇO** rápido, ou toque na tela no celular) para se soltar.
- **Nunca fique sozinho com ninguém.** Uma cópia sozinha com você leva você.
- Se ninguém abrir a porta, a cópia quebra uma janela e entra assim mesmo.
- Lá fora, **não olhe para os postes**. O Ocupante, gigante, aparece no poste mais longe e chega um poste mais perto a cada vez que as luzes piscam. Quando ele chega na casa, quem ainda está lá fora some.
- **A energia cai:** o quadro de luz fica na garagem.
- **A TV perde o sinal:** a antena fica no jardim da frente. Sem TV, não tem contagem.
- A partir da **noite 4**, quem fica sozinho pode ser trocado por uma cópia sem perceber.
- **F** liga a lanterna. Quem é levado assiste aos outros (**Z** / **X** para trocar de pessoa) e volta na próxima noite.

O jogo aparece em português ou em inglês, conforme o idioma do Roblox de cada jogador.

---

## Publicar (passo a passo)

### 1. Abrir

Abra **`SKIN.rbxl`** no Roblox Studio. Depois vá em **File → Publish to Roblox** e crie a experiência.

### 2. Liberar o monstro (obrigatório)

O Ocupante é montado dentro do jogo a partir dos dados da escultura aprovada, sem precisar enviar nenhum arquivo. Para isso, a experiência precisa permitir essas APIs:

**Home → Game Settings → Security → "Allow Mesh / Image APIs"**: ligue e salve.

Se o Roblox pedir verificação de idade ou de identidade para usar essas APIs, faça a verificação. Se não der, use a opção B abaixo.

**Opção B: importar o monstro à mão**

1. Use **File → Import 3D** em cada arquivo de `assets/meshes/`:
   - `OccupantHead.glb`
   - `OccupantStand.glb`
   - `OccupantFold.glb`
   - `OccupantReach.glb`
2. Coloque o que foi importado dentro de **ReplicatedStorage → SkinAssets**, mantendo os nomes `OccupantHead`, `OccupantStand`, `OccupantFold` e `OccupantReach`.

O jogo usa esses modelos automaticamente quando as APIs não estão liberadas. Se nenhuma das duas opções estiver disponível, ele usa uma versão feita de peças (`SkinAssets.Creature`), mais simples.

### 3. Som (um arquivo só)

Todos os sons do jogo estão num único arquivo, **`sounds/skin_sounds.ogg`** (2 min 25 s).

1. Envie esse arquivo pelo **Creator Hub → Development Items → Audio**, ou pelo **Asset Manager** do Studio.
2. Copie o número do ID.
3. Abra **ReplicatedStorage → Shared → Config** e troque `SOUND_ID = 0` pelo número, por exemplo `SOUND_ID = 123456789`.
4. Publique de novo.

Com `SOUND_ID = 0` o jogo funciona, mas fica sem som (só os passos usam um som padrão do Roblox).

### 4. Questionário de maturidade

O jogo tem sustos fortes e uma criatura perturbadora. Vá em **Creator Hub → sua experiência → Experience Questionnaire** e responda com sinceridade. O resultado esperado é **Moderate** (violência / terror moderados). Sem o questionário, a experiência não aparece para todo mundo.

### 5. Antes de lançar

- **Ícone e thumbnails:** use imagens do Ocupante com o filtro VHS.
- **Tamanho do servidor:** em **Game Settings → Places → Max Players**, use por volta de **16**. Esse número vale para o lobby (onde várias fitas se formam ao mesmo tempo). A casa de cada fita só recebe as pessoas da própria fita (no máximo 8), então o número não deve ser menor que 8.
- **As fitas só levam para outro servidor no jogo publicado.** O Roblox não deixa teleportar dentro do Studio (veja "Testar no Studio").
- Teste com amigos no jogo publicado, ou no Studio com **Test → Clients and Servers → 2 ou 3 jogadores**.

---

## Testar no Studio

Ao apertar **Play** no Studio, aparece o menu. Vá em **JOGAR → + GRAVAR NOVA FITA**, escolha **1** e aperte **GRAVAR**.

Como o Studio não deixa teleportar, a fita começa **no mesmo servidor**: o menu some e a casa aparece. Por isso, no Studio, use só uma fita por teste. Para ver o lobby com várias pessoas, use **Test → Clients and Servers** com 2 ou 3 jogadores, ou teste no jogo publicado.

Dentro da casa, a primeira noite começa em 6 segundos. Existem teclas de teste que só funcionam no Studio:

| Tecla | O que faz |
|---|---|
| N | termina a noite |
| C | uma cópia bate na porta |
| V | uma cópia aparece dentro da casa |
| J | o susto final (jumpscare) |
| P | liga/desliga a energia |
| Q | derruba/arruma a antena |
| O | te joga para fora |
| G | o gigante anda um poste |
| R | a revelação na porta |

Para desligar essas teclas, mude `DEBUG_KEYS = false` no Config.

---

## Ajustes (Config)

Tudo o que dá para ajustar está em **ReplicatedStorage → Shared → Config**:

- tamanho máximo das fitas (`MAX_PARTY`), contagem antes de uma fita cheia começar (`PARTY_COUNTDOWN`) e quanto a casa espera a fita chegar (`PARTY_WAIT`);
- duração da noite (`NIGHT_LENGTH`) e número de noites;
- quando as cópias chegam, quantas podem existir e quanto tempo esperam;
- velocidade do gigante, e chance de cair a energia e a antena.

Os valores de cada lista são por noite (1 a 5).

### Se o monstro aparecer estranho

- **Aparece "do avesso"** (dá para ver por dentro): mude `MESH_FLIP_WINDING = true`.
- **A pele aparece embaralhada:** mude `MESH_FLIP_V = true`.

---

## Para quem for mexer no código

O projeto usa **Rojo 7**: `default.project.json` monta o lugar a partir das pastas.

| Pasta | O que tem |
|---|---|
| `src/server` | lobby e fitas (`Lobby`), rodadas, cópias, agarrar e jogar pra fora, porta, gigante, energia e antena |
| `src/client` | menu (`Menu`: o corredor; `MenuUi`: as telas), filtro VHS, HUD, TV, sustos, lanterna, passos, espectador |
| `src/first` | a tela de carregamento (fita "PLAY") |
| `src/shared` | Config, textos em PT/EN, mapa dos sons e dados do Ocupante |
| `assets` | o mapa (`Map.rbxm`), o corredor do menu (`Menu.rbxm`), a criatura de peças e os `.glb` |
| `tools` | geradores do mapa, do corredor, da escultura e do arquivo de som |

O mesmo lugar funciona de dois jeitos: num servidor público ele é o **lobby**; num servidor reservado (criado quando uma fita começa) ele é a **casa**.

Comandos:

- Montar o lugar:
  ```bash
  rojo build -o SKIN.rbxl
  ```
- Trabalhar ao vivo com o Studio:
  ```bash
  rojo serve
  ```
- Refazer o mapa, o corredor do menu e a criatura de peças (precisa do Lune):
  ```bash
  lune run tools/build_assets.luau
  ```
- Refazer a escultura e os dados embutidos (Python com numpy, numba, scikit-image, fast-simplification, xatlas e Pillow):
  ```bash
  python3 tools/sculpt/embed.py
  ```

---

## Créditos

**SKIN**: um jogo de **epikdata** e **yink64**.
