<div align="center">
  <img src="images/icon_focus_hd.png" alt="N29 ROKU Player Logo" width="180" />
  <h1>N29 ROKU Player</h1>
  <p><strong>Player nativo e leve de IPTV para Roku OS (BrightScript &amp; SceneGraph)</strong></p>
  <p>
    <img src="https://img.shields.io/badge/Plataforma-Roku%20OS-662D91?style=flat-square&logo=roku" alt="Roku OS" />
    <img src="https://img.shields.io/badge/Linguagem-BrightScript%20%2F%20SceneGraph-6366f1?style=flat-square" alt="BrightScript / SceneGraph" />
    <img src="https://img.shields.io/badge/Resolu%C3%A7%C3%A3o-FHD%201080p-10b981?style=flat-square" alt="FHD 1080p" />
  </p>
</div>

---

> [!IMPORTANT]
> **Aviso Legal (Somente Reprodutor / Player Client):**
> O **N29 ROKU Player** é exclusivamente um **aplicativo reprodutor de mídia (player)** desenvolvido para o sistema Roku OS.
> Este projeto **não fornece, não hospeda, não comercializa e não distribui** nenhum tipo de lista IPTV, canal, filme, série, sinal ou dado de transmissão.
> O usuário deve inserir sua própria URL M3U/M3U8 ou credenciais Xtream Codes obtidas de forma independente e é integralmente responsável pelo conteúdo reproduzido.

---

## Sobre o Projeto

O **N29 ROKU Player** foi projetado com foco em leveza, navegação fluida por controle remoto (D-pad) e conformidade com as diretrizes do Roku SceneGraph, evitando travamentos na thread de renderização através do uso de nós `<Task>` em segundo plano e carregamento sob demanda (*lazy loading*).

### Funcionalidades Principais

- **Menu Launcher Central:** acesso rápido para **TV ao vivo**, **Filmes**, **Séries** e **Configurações**, com ícones nativos e retorno ao menu ao pressionar **`[Voltar]`** em qualquer tela.
- **Persistência Local (`roRegistry`):** salva localmente no dispositivo Roku os dados de acesso (Xtream Codes ou URL M3U) e os favoritos de **TV ao vivo**, **Filmes** e **Séries** (`[*]`) sem expor credenciais no código-fonte.
- **Processamento Assíncrono e Lazy Loading (`DataLoaderTask`):** download, indexação leve por categoria em `tmp:/` e carregamento sob demanda, evitando congelamentos e uso excessivo de memória mesmo em catálogos extensos.
- **Busca Global Progressiva:** barra de busca nativa em **TV ao vivo**, **Filmes** e **Séries** (acessível com **`[←]`** nas categorias), ignorando maiúsculas/minúsculas e acentos, exibindo resultados progressivamente em tempo real com opção de cancelar via **`[Voltar]`**.
- **TV ao Vivo:** navegação em duas colunas (`LabelList` para categorias e canais), mini-player integrado com painel informativo, recuperação automática de streams (`.ts` para HLS `.m3u8` + watchdog de buffer), expansão para tela cheia ao pressionar `[OK]` duas vezes no canal ativo e zapping via `[↑/↓]`.
- **Filmes (VOD):** catálogo em `MarkupGrid` (`MediaGridItem`) com título sempre visível mesmo se o cartaz falhar, filtro por gênero, favoritos e modal de detalhes com reprodução em tela cheia.
- **Séries:** catálogo em `MarkupGrid` (`MediaGridItem`) com favoritos e modal de seleção de **Temporadas** e **Episódios** carregados sob demanda (`get_series_info` na API Xtream).

---

## Estrutura do Projeto

```text
N29 ROKU Player/
├── manifest                        # Configurações do canal Roku (FHD, ícones e splash)
├── source/
│   └── main.brs                    # Ponto de entrada (roSGScreen e loop de eventos)
├── components/
│   ├── MainScene.xml / .brs        # Router de telas, Launcher e Player VOD global
│   ├── LauncherView.xml / .brs     # Menu inicial com as 4 seções principais
│   ├── LoginScene.xml / .brs       # Tela de configuração (Xtream Codes / URL M3U)
│   ├── DataLoaderTask.xml / .brs   # Worker assíncrono (<Task>) de rede e parse
│   ├── LiveTvView.xml / .brs       # Tela de TV ao vivo, tela cheia e favoritos
│   ├── MoviesView.xml / .brs       # Catálogo de filmes (MarkupGrid + favoritos + busca)
│   ├── MovieDetails.xml / .brs     # Modal de detalhes e reprodução de filmes
│   ├── SeriesView.xml / .brs       # Catálogo de séries (MarkupGrid + favoritos + busca)
│   ├── SeriesDetails.xml / .brs    # Modal de temporadas e episódios
│   └── MediaGridItem.xml / .brs    # Cartão customizado com pôster e título sempre visível
└── images/                         # Ícones, splash screen e bitmaps de foco do canal
```

---

## Instalação na TV (Sideload via Modo Desenvolvedor)

### 1. Habilitar o Modo Desenvolvedor no Roku
No controle remoto do dispositivo Roku, na tela inicial, pressione em sequência:
`Home (3x)` &rarr; `Cima (2x)` &rarr; `Direita` &rarr; `Esquerda` &rarr; `Direita` &rarr; `Esquerda` &rarr; `Direita`

Anote o endereço IP exibido, habilite o instalador e defina uma senha para o usuário `rokudev`.

### 2. Baixar ou Empacotar o Canal (`.zip`)
Você pode baixar o pacote pronto **`N29-ROKU-Player.zip`** diretamente na página de [**Releases**](https://github.com/NatanF29/N29-ROKU-Player/releases), ou empacotar manualmente a partir do código-fonte:

> [!WARNING]
> **Não compacte a pasta raiz.** O arquivo `manifest` e as pastas `source`, `components` e `images` devem ficar diretamente na raiz do `.zip`.

No PowerShell, dentro da pasta do projeto:

```powershell
Compress-Archive -Path manifest, source, components, images -DestinationPath N29-ROKU-Player.zip -Force
```

### 3. Enviar para o Roku
1. Acesse `http://<IP_DO_ROKU>` no navegador do computador (na mesma rede do dispositivo).
2. Faça login com usuário `rokudev` e a senha configurada.
3. Selecione o `.zip` gerado em **Upload** e clique em **Install**.
