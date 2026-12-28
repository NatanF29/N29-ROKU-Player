' ====================================================================
' components/MainScene.brs
' Router Global, Inicialização no Launcher e Lazy Loading Sob Demanda
' ====================================================================

sub init()
    m.loginScene            = m.top.findNode("loginScene")
    m.launcherView          = m.top.findNode("launcherView")
    m.viewContainer         = m.top.findNode("viewContainer")
    m.fullscreenMoviePlayer = m.top.findNode("fullscreenMoviePlayer")
    m.loadingGroup          = m.top.findNode("loadingGroup")
    m.loadingStatusLabel    = m.top.findNode("loadingStatusLabel")
    m.loadingProgressLabel  = m.top.findNode("loadingProgressLabel")

    m.currentViewNode = invalid
    m.cachedLiveCategories = invalid
    m.cachedMovieInitData = invalid
    m.cachedSeriesInitData = invalid
    m.pendingAction = ""
    m.pendingMediaType = ""

    ' Observadores
    m.loginScene.observeField("loginSuccess", "onLoginSuccess")
    m.loginScene.observeField("requestBack", "onLoginRequestBack")
    m.launcherView.observeField("menuSelected", "onLauncherMenuSelected")

    ' Garante que o LoginScene possa interceptar eventos quando visível
    m.loginScene.observeField("visible", "onLoginSceneVisibleChange")

    ' Verifica se já há credenciais salvas no roRegistry
    sec = CreateObject("roRegistrySection", "N29Auth")
    if sec.Exists("serverUrl") or sec.Exists("m3uUrl")
        ' Credenciais já existem -> inicia direto no Launcher!
        showLauncher()
    else
        ' Primeira execução -> exibe formulário de Login
        m.loginScene.visible = true
        m.loginScene.setFocus(true)
    end if
end sub

' ====================================================================
' NAVEGAÇÃO DO LAUNCHER
' ====================================================================

sub showLauncher()
    cleanupCurrentView()

    m.loginScene.visible = false
    m.loadingGroup.visible = false
    m.fullscreenMoviePlayer.visible = false

    m.launcherView.visible = true
    m.launcherView.setFocus(true)
    ' Dispara explicitamente para garantir foco interno na launcherList
    m.launcherView.takeFocus = true
end sub

sub onLauncherMenuSelected(event as Object)
    menuId = event.getData()

    if menuId = "live"
        if m.cachedLiveCategories <> invalid
            displayLiveTvView(m.cachedLiveCategories)
        else
            startLazyTask("parse_live", "", "Carregando canais ao vivo...")
        end if

    else if menuId = "movies"
        if m.cachedMovieInitData <> invalid
            displayMoviesView(m.cachedMovieInitData)
        else
            startLazyTask("load_categories", "movie", "Carregando categorias de filmes...")
        end if

    else if menuId = "series"
        if m.cachedSeriesInitData <> invalid
            displaySeriesView(m.cachedSeriesInitData)
        else
            startLazyTask("load_categories", "series", "Carregando categorias de séries...")
        end if

    else if menuId = "settings"
        cleanupCurrentView()
        m.launcherView.visible = false
        m.loginScene.visible = true
        m.loginScene.activate = true
        m.loginScene.setFocus(true)
    end if
end sub

sub onLoginRequestBack()
    ' Ao apertar Voltar dentro de Configurações/Login, retorna com segurança ao Launcher
    showLauncher()
end sub

sub onLoginSceneVisibleChange()
    if m.loginScene.visible = true
        m.loginScene.setFocus(true)
    end if
end sub

' ====================================================================
' LAZY LOADING VIA TASK (Segmentado por demanda)
' ====================================================================

sub startLazyTask(action as String, mediaType as String, initialMsg as String)
    m.pendingAction = action
    m.pendingMediaType = mediaType
    m.launcherView.visible = false
    m.loadingGroup.visible = true
    m.loadingStatusLabel.text = initialMsg
    m.loadingProgressLabel.text = "0%"

    m.dataTask = CreateObject("roSGNode", "DataLoaderTask")
    m.dataTask.action = action
    if mediaType <> ""
        m.dataTask.mediaType = mediaType
    end if

    m.dataTask.observeField("statusMessage", "onTaskStatusMessage")
    m.dataTask.observeField("progress", "onTaskProgress")
    m.dataTask.observeField("error", "onTaskError")
    m.dataTask.observeField("loadFinished", "onTaskFinished")

    m.dataTask.control = "RUN"
end sub

sub onTaskStatusMessage(event as Object)
    m.loadingStatusLabel.text = event.getData()
end sub

sub onTaskProgress(event as Object)
    m.loadingProgressLabel.text = event.getData().ToStr() + "%"
end sub

sub onTaskFinished(event as Object)
    if event.getData() = true
        m.loadingGroup.visible = false

        if m.pendingAction = "parse_live"
            m.cachedLiveCategories = m.dataTask.liveCategories
            displayLiveTvView(m.cachedLiveCategories)

        else if m.pendingAction = "load_categories"
            initData = {
                categoriesMeta: m.dataTask.categoriesMeta,
                firstItems: m.dataTask.categoryItemsResult
            }
            if m.pendingMediaType = "movie"
                m.cachedMovieInitData = initData
                displayMoviesView(initData)
            else if m.pendingMediaType = "series"
                m.cachedSeriesInitData = initData
                displaySeriesView(initData)
            end if

        else if m.pendingAction = "init_or_cache"
            ' Cache inicial concluído, abre o Launcher
            showLauncher()
        end if
    end if
end sub

sub onTaskError(event as Object)
    errMsg = event.getData()
    if errMsg <> ""
        m.loadingGroup.visible = false
        showLauncher()
        dialog = CreateObject("roSGNode", "StandardMessageDialog")
        dialog.title = "Aviso"
        dialog.message = [errMsg]
        dialog.buttons = ["OK"]
        dialog.observeField("buttonSelected", "onErrorDialogClosed")
        m.top.dialog = dialog
    end if
end sub

sub onErrorDialogClosed(event as Object)
    dialog = event.getRoSGNode()
    dialog.close = true
    m.launcherView.takeFocus = true
end sub

' ====================================================================
' MONTAGEM E DESMONTAGEM DAS VIEWS (ROUTER)
' ====================================================================

sub displayLiveTvView(categoriesNode as Object)
    cleanupCurrentView()

    newView = CreateObject("roSGNode", "LiveTvView")
    newView.categoriesContent = categoriesNode
    newView.observeField("requestBack", "onViewRequestBackToLauncher")

    m.currentViewNode = newView
    m.viewContainer.appendChild(m.currentViewNode)

    m.launcherView.visible = false
    m.currentViewNode.setFocus(true)
end sub

sub displayMoviesView(initData as Object)
    cleanupCurrentView()

    newView = CreateObject("roSGNode", "MoviesView")
    newView.catalogInitData = initData
    newView.observeField("requestBack", "onViewRequestBackToLauncher")
    newView.observeField("playMovie", "onPlayVod")

    m.currentViewNode = newView
    m.viewContainer.appendChild(m.currentViewNode)

    m.launcherView.visible = false
    m.currentViewNode.setFocus(true)
end sub

sub displaySeriesView(initData as Object)
    cleanupCurrentView()

    newView = CreateObject("roSGNode", "SeriesView")
    newView.catalogInitData = initData
    newView.observeField("requestBack", "onViewRequestBackToLauncher")
    newView.observeField("playEpisode", "onPlayVod")

    m.currentViewNode = newView
    m.viewContainer.appendChild(m.currentViewNode)

    m.launcherView.visible = false
    m.currentViewNode.setFocus(true)
end sub

sub cleanupCurrentView()
    if m.currentViewNode <> invalid
        ' Se tiver player tocando na view sendo destruída, interrompe
        player = m.currentViewNode.findNode("videoPlayer")
        if player <> invalid
            player.control = "stop"
        end if

        ' Libera referências pesadas de grid antes de desmontar
        mGrid = m.currentViewNode.findNode("moviesPosterGrid")
        if mGrid <> invalid then mGrid.content = invalid
        sGrid = m.currentViewNode.findNode("seriesPosterGrid")
        if sGrid <> invalid then sGrid.content = invalid

        m.viewContainer.removeChild(m.currentViewNode)
        m.currentViewNode = invalid
    end if
end sub

sub onViewRequestBackToLauncher()
    ' Ao apertar Back na raiz de qualquer tela, destrói a view e volta ao Launcher
    showLauncher()
end sub

' ====================================================================
' LOGIN & AUTO-DOWNLOAD
' ====================================================================

sub onLoginSuccess(event as Object)
    ' Limpa caches de listas anteriores
    m.cachedLiveCategories = invalid
    m.cachedMovieInitData = invalid
    m.cachedSeriesInitData = invalid

    authData = event.getData()
    m.loginScene.visible = false

    ' Faz o download inicial/validação em background e abre o Launcher
    m.pendingAction = "init_or_cache"
    m.loadingGroup.visible = true
    m.loadingStatusLabel.text = "Conectando ao provedor..."
    m.loadingProgressLabel.text = "0%"

    m.dataTask = CreateObject("roSGNode", "DataLoaderTask")
    m.dataTask.action = "init_or_cache"
    m.dataTask.authConfig = authData

    m.dataTask.observeField("statusMessage", "onTaskStatusMessage")
    m.dataTask.observeField("progress", "onTaskProgress")
    m.dataTask.observeField("error", "onTaskError")
    m.dataTask.observeField("loadFinished", "onTaskFinished")

    m.dataTask.control = "RUN"
end sub

' ====================================================================
' REPRODUÇÃO GLOBAL VOD
' ====================================================================

sub onPlayVod(event as Object)
    item = event.getData()
    if item = invalid or item.url = invalid or item.url = "" then return

    videoContent = CreateObject("roSGNode", "ContentNode")
    videoContent.url = item.url
    videoContent.title = item.title
    videoContent.streamFormat = item.streamFormat
    videoContent.HttpHeaders = ["User-Agent: Lavf/58.76.100"]

    if m.currentViewNode <> invalid
        m.currentViewNode.visible = false
    end if

    m.fullscreenMoviePlayer.content = videoContent
    m.fullscreenMoviePlayer.visible = true
    m.fullscreenMoviePlayer.setFocus(true)
    m.fullscreenMoviePlayer.control = "play"
end sub

' ====================================================================
' EVENTOS GLOBAIS DE CONTROLE REMOTO (onKeyEvent)
' ====================================================================

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false

    ' Pressionar Back dentro do player fullscreen de filmes/séries retorna ao catálogo
    if m.fullscreenMoviePlayer.visible
        if key = "back"
            m.fullscreenMoviePlayer.control = "stop"
            m.fullscreenMoviePlayer.visible = false
            if m.currentViewNode <> invalid
                m.currentViewNode.visible = true
                ' Se estiver na tela de séries e o modal estiver aberto, devolve o foco ao modal de episódios
                if m.currentViewNode.isSubType("SeriesView")
                    modal = m.currentViewNode.findNode("seriesDetailsModal")
                    if modal <> invalid and modal.visible = true
                        modal.setFocus(true)
                    else
                        m.currentViewNode.setFocus(true)
                    end if
                else
                    m.currentViewNode.setFocus(true)
                end if
            end if
            return true
        end if
        return false
    end if

    return false
end function
