' ====================================================================
' components/LiveTvView.brs
' Live TV: Busca global, Favoritos (*), Fullscreen limpo e Watchdog 13%
' ====================================================================

sub init()
    m.videoPlayer          = m.top.findNode("videoPlayer")
    m.epgContainer         = m.top.findNode("epgContainer")
    m.epgChannelLogo       = m.top.findNode("epgChannelLogo")
    m.epgChannelTitle      = m.top.findNode("epgChannelTitle")
    m.epgMetaBadges        = m.top.findNode("epgMetaBadges")

    m.dockedSidebar        = m.top.findNode("dockedSidebar")
    m.searchBoxGroup       = m.top.findNode("searchBoxGroup")
    m.searchBoxBg          = m.top.findNode("searchBoxBg")
    m.searchBoxIcon        = m.top.findNode("searchBoxIcon")
    m.searchBoxLabel       = m.top.findNode("searchBoxLabel")
    m.categoriesList       = m.top.findNode("categoriesList")
    m.channelsList         = m.top.findNode("channelsList")
    m.channelsHeaderLabel  = m.top.findNode("channelsHeaderLabel")

    m.channelOsdBanner     = m.top.findNode("channelOsdBanner")
    m.osdChannelLogo       = m.top.findNode("osdChannelLogo")
    m.osdChannelName       = m.top.findNode("osdChannelName")
    m.osdTimer             = m.top.findNode("osdTimer")

    m.toastGroup           = m.top.findNode("toastGroup")
    m.toastLabel           = m.top.findNode("toastLabel")
    m.toastTimer           = m.top.findNode("toastTimer")
    m.bufferWatchdogTimer  = m.top.findNode("bufferWatchdogTimer")

    m.categoriesList.observeField("itemFocused", "onCategoryFocused")
    m.categoriesList.observeField("itemSelected", "onCategorySelected")
    m.channelsList.observeField("itemSelected", "onChannelSelected")
    m.videoPlayer.observeField("state", "onVideoStateChanged")
    m.osdTimer.observeField("fire", "onOsdTimerFired")
    m.toastTimer.observeField("fire", "onToastTimerFired")
    m.bufferWatchdogTimer.observeField("fire", "onBufferWatchdogFired")

    m.isFullscreen = false
    m.currentActiveChannelId = ""
    m.currentChannelNode = invalid

    ' Estado de recuperação de stream (13% stall / fallback TS -> HLS)
    m.currentBaseUrl = ""
    m.currentBaseFormat = "hls"
    m.currentActivePlayUrl = ""
    m.currentActivePlayFormat = "hls"
    m.triedHlsFallback = false
    m.retryCount = 0

    ' Estrutura de categorias em memória (roArray de ContentNodes)
    m.baseCategoriesArray = []
    m.displayedCategories = []
    m.searchResultsNode = invalid
    m.currentSearchQuery = ""

    ' Foco: -1 = Barra de Busca, 0 = Categorias, 1 = Canais
    m.focusZone = 0
    updateSearchBoxVisuals()
end sub

' ====================================================================
' DATA BINDING E CONSTRUÇÃO DE CATEGORIAS
' ====================================================================

sub onCategoriesContentChange()
    content = m.top.categoriesContent
    if content = invalid or content.getChildCount() = 0 then return

    m.baseCategoriesArray = []
    for i = 0 to content.getChildCount() - 1
        catChild = content.getChild(i)
        if catChild.title <> "★ FAVORITOS"
            m.baseCategoriesArray.Push(catChild)
        end if
    end for

    rebuildDisplayedCategories(0)
    m.categoriesList.setFocus(true)
    m.focusZone = 0
    updateSearchBoxVisuals()
end sub

sub rebuildDisplayedCategories(targetIdx as Integer)
    m.displayedCategories = []

    ' 1. Resultados da Busca (se houver)
    if m.searchResultsNode <> invalid
        m.displayedCategories.Push(m.searchResultsNode)
    end if

    ' 2. Favoritos salvos no roRegistry (exclui MOV_ e SER_)
    favNode = buildLiveFavoritesNode()
    if favNode <> invalid
        m.displayedCategories.Push(favNode)
    end if

    ' 3. Demais categorias da lista
    for each catNode in m.baseCategoriesArray
        m.displayedCategories.Push(catNode)
    end for

    ' Cria lista plana apenas com títulos para o LabelList
    titleList = CreateObject("roSGNode", "ContentNode")
    for each catItem in m.displayedCategories
        itemNode = titleList.CreateChild("ContentNode")
        itemNode.title = catItem.title
    end for

    m.categoriesList.content = titleList

    if m.displayedCategories.Count() > 0
        if targetIdx < 0 or targetIdx >= m.displayedCategories.Count()
            targetIdx = 0
        end if
        m.categoriesList.jumpToItem = targetIdx
        loadChannelsForCategoryIndex(targetIdx)
    end if
end sub

function buildLiveFavoritesNode() as Object
    sec = CreateObject("roRegistrySection", "N29Favorites")
    favKeys = sec.GetKeyList()
    if favKeys = invalid or favKeys.Count() = 0 then return invalid

    favCatNode = CreateObject("roSGNode", "ContentNode")
    favCatNode.title = "★ FAVORITOS"
    favCatNode.contentType = "SECTION"

    for each key in favKeys
        ' Ignora prefixos de Filmes/Séries
        if key.Left(4) <> "MOV_" and key.Left(4) <> "SER_"
            val = sec.Read(key)
            parts = val.Split("|||")
            if parts.Count() >= 2
                chNode = favCatNode.CreateChild("ContentNode")
                chNode.title = parts[0]
                chNode.url = parts[1]
                if parts.Count() > 2 then chNode.HDPosterUrl = parts[2]
                if parts.Count() > 3 then chNode.streamFormat = parts[3]
                chNode.contentType = "LIVE"
            end if
        end if
    end for

    if favCatNode.getChildCount() = 0 then return invalid
    return favCatNode
end function

sub loadChannelsForCategoryIndex(catIdx as Integer)
    if catIdx < 0 or catIdx >= m.displayedCategories.Count() then return

    selectedCat = m.displayedCategories[catIdx]
    m.channelsHeaderLabel.text = UCase(selectedCat.title)

    m.channelsList.content = selectedCat
    m.channelsList.jumpToItem = 0
end sub

' ====================================================================
' BARRA DE BUSCA (TECLADO NATIVO)
' ====================================================================

sub updateSearchBoxVisuals()
    if m.focusZone = -1
        m.searchBoxBg.color = &hE6E6FFFF
        m.searchBoxIcon.blendColor = &h0B0C0EFF
        m.searchBoxLabel.color = &h0B0C0EFF
    else
        m.searchBoxBg.color = &h1C1E26FF
        if m.currentSearchQuery <> ""
            m.searchBoxIcon.blendColor = &h818CF8FF
            m.searchBoxLabel.color = &h818CF8FF
        else
            m.searchBoxIcon.blendColor = &h9CA3AFFF
            m.searchBoxLabel.color = &h9CA3AFFF
        end if
    end if
end sub

sub openSearchKeyboard()
    dialog = CreateObject("roSGNode", "StandardKeyboardDialog")
    dialog.title = "Buscar Canal"
    dialog.text = m.currentSearchQuery
    if m.currentSearchQuery <> ""
        dialog.buttons = ["Buscar", "Limpar Busca", "Cancelar"]
    else
        dialog.buttons = ["Buscar", "Cancelar"]
    end if

    dialog.observeField("buttonSelected", "onSearchDialogButton")
    dialog.observeField("wasClosed", "onSearchDialogClosed")
    m.top.getScene().dialog = dialog
end sub

sub onSearchDialogButton(event as Object)
    dialog = event.getRoSGNode()
    btnIdx = event.getData()
    hasActive = (m.currentSearchQuery <> "")

    if btnIdx = 0
        query = dialog.text.Trim()
        dialog.close = true
        if query <> ""
            executeChannelSearch(query)
        else
            clearChannelSearch()
        end if
    else if hasActive and btnIdx = 1
        dialog.close = true
        clearChannelSearch()
    else
        dialog.close = true
    end if
end sub

sub onSearchDialogClosed()
    if m.focusZone = -1
        m.searchBoxGroup.setFocus(true)
        updateSearchBoxVisuals()
    else if m.focusZone = 1
        m.channelsList.setFocus(true)
    else
        m.categoriesList.setFocus(true)
    end if
end sub

sub executeChannelSearch(query as String)
    m.currentSearchQuery = query
    qNorm = normalizeText(query)

    resultsNode = CreateObject("roSGNode", "ContentNode")
    resultsNode.title = "» Busca: " + query
    resultsNode.contentType = "SECTION"

    count = 0

    for each catNode in m.baseCategoriesArray
        for i = 0 to catNode.getChildCount() - 1
            ch = catNode.getChild(i)
            if normalizeText(ch.title).Instr(qNorm) >= 0
                cloneNode = resultsNode.CreateChild("ContentNode")
                cloneNode.id = ch.id
                cloneNode.title = ch.title
                cloneNode.url = ch.url
                cloneNode.HDPosterUrl = ch.HDPosterUrl
                cloneNode.streamFormat = ch.streamFormat
                cloneNode.contentType = "LIVE"
                count = count + 1
            end if
        end for
    end for

    m.searchResultsNode = resultsNode
    m.searchBoxLabel.text = query + " (" + count.ToStr() + ")"
    rebuildDisplayedCategories(0)

    if count > 0
        m.focusZone = 1
        m.channelsList.setFocus(true)
        updateSearchBoxVisuals()
    else
        showToast("Nenhum canal encontrado para: " + query)
        m.focusZone = -1
        m.searchBoxGroup.setFocus(true)
        updateSearchBoxVisuals()
    end if
end sub

function normalizeText(s as String) as String
    if s = invalid or s = "" then return ""
    t = LCase(s)
    t = t.Replace("Á", "a").Replace("á", "a").Replace("À", "a").Replace("à", "a").Replace("Ã", "a").Replace("ã", "a").Replace("Â", "a").Replace("â", "a")
    t = t.Replace("É", "e").Replace("é", "e").Replace("È", "e").Replace("è", "e").Replace("Ê", "e").Replace("ê", "e")
    t = t.Replace("Í", "i").Replace("í", "i").Replace("Ì", "i").Replace("ì", "i").Replace("Î", "i").Replace("î", "i")
    t = t.Replace("Ó", "o").Replace("ó", "o").Replace("Ò", "o").Replace("ò", "o").Replace("Õ", "o").Replace("õ", "o").Replace("Ô", "o").Replace("ô", "o")
    t = t.Replace("Ú", "u").Replace("ú", "u").Replace("Ù", "u").Replace("ù", "u").Replace("Ü", "u").Replace("ü", "u")
    t = t.Replace("Ç", "c").Replace("ç", "c").Replace("Ñ", "n").Replace("ñ", "n")
    return t
end function

sub clearChannelSearch()
    m.currentSearchQuery = ""
    m.searchResultsNode = invalid
    m.searchBoxLabel.text = "Buscar canal..."
    rebuildDisplayedCategories(0)
    m.focusZone = 0
    m.categoriesList.setFocus(true)
    updateSearchBoxVisuals()
end sub

' ====================================================================
' REPRODUÇÃO, TELA CHEIA E WATCHDOG / FALLBACK TS -> HLS
' ====================================================================

sub onCategoryFocused()
    loadChannelsForCategoryIndex(m.categoriesList.itemFocused)
end sub

sub onCategorySelected()
    if m.channelsList.content <> invalid and m.channelsList.content.getChildCount() > 0
        m.focusZone = 1
        m.channelsList.setFocus(true)
        updateSearchBoxVisuals()
    end if
end sub

sub onChannelSelected()
    idx = m.channelsList.itemSelected
    if m.channelsList.content = invalid or idx < 0 or idx >= m.channelsList.content.getChildCount() then return

    selectedChannel = m.channelsList.content.getChild(idx)

    ' Se o canal clicado já está tocando no mini-player -> Expandir para tela cheia
    if m.currentActiveChannelId = selectedChannel.url or (selectedChannel.id <> "" and m.currentActiveChannelId = selectedChannel.id)
        setFullscreen(true)
    else
        playChannel(selectedChannel, false)
    end if
end sub

sub playChannel(channelNode as Object, triggerOsd as Boolean)
    if channelNode = invalid then return

    m.currentChannelNode = channelNode
    if channelNode.id <> invalid and channelNode.id <> ""
        m.currentActiveChannelId = channelNode.id
    else
        m.currentActiveChannelId = channelNode.url
    end if

    m.currentBaseUrl = channelNode.url
    m.currentBaseFormat = "hls"
    if channelNode.streamFormat <> invalid and channelNode.streamFormat <> ""
        m.currentBaseFormat = channelNode.streamFormat
    end if

    m.triedHlsFallback = false
    m.retryCount = 0

    ' Atualiza informações no painel EPG Docked
    m.epgChannelTitle.text = channelNode.title
    m.epgMetaBadges.text = "• Conectando transmissão..."
    if channelNode.HDPosterUrl <> invalid and channelNode.HDPosterUrl <> ""
        m.epgChannelLogo.uri = channelNode.HDPosterUrl
        m.epgChannelLogo.visible = true
    else
        m.epgChannelLogo.visible = false
    end if

    if triggerOsd or m.isFullscreen
        showOsdBanner(channelNode)
    end if

    startVideoPlayback(m.currentBaseUrl, m.currentBaseFormat)
end sub

sub startVideoPlayback(streamUrl as String, streamFormat as String)
    m.currentActivePlayUrl = streamUrl
    m.currentActivePlayFormat = streamFormat

    m.bufferWatchdogTimer.control = "stop"
    m.videoPlayer.control = "stop"

    videoContent = CreateObject("roSGNode", "ContentNode")
    videoContent.url = streamUrl
    videoContent.title = m.currentChannelNode.title
    videoContent.streamFormat = streamFormat
    videoContent.live = true
    videoContent.HttpHeaders = ["User-Agent: Lavf/58.76.100"]

    m.videoPlayer.content = videoContent
    m.videoPlayer.control = "play"
    m.bufferWatchdogTimer.control = "start"
end sub

sub onVideoStateChanged()
    state = m.videoPlayer.state

    if state = "playing"
        m.bufferWatchdogTimer.control = "stop"
        m.retryCount = 0
        m.epgMetaBadges.text = "• LIVE   •   [OK] 2x Tela Cheia   •   [*] Favoritar"
    else if state = "buffering"
        m.bufferWatchdogTimer.control = "start"
        m.epgMetaBadges.text = "• Carregando transmissão..."
    else if state = "error"
        m.bufferWatchdogTimer.control = "stop"
        print "Video ErrorCode: "; m.videoPlayer.errorCode; " Msg: "; m.videoPlayer.errorMsg
        handleStreamRecoveryOrFailure()
    else if state = "stopped"
        m.bufferWatchdogTimer.control = "stop"
    end if
end sub

sub onBufferWatchdogFired()
    if m.videoPlayer.state = "buffering"
        print "Watchdog: buffer travado em "; m.currentActivePlayUrl
        handleStreamRecoveryOrFailure()
    end if
end sub

sub handleStreamRecoveryOrFailure()
    ' Passo 1: Se for .ts e ainda não tentou HLS, converte automaticamente para .m3u8
    if not m.triedHlsFallback and isTsStreamUrl(m.currentBaseUrl)
        m.triedHlsFallback = true
        hlsUrl = buildHlsFallbackUrl(m.currentBaseUrl)
        showToast("Alternando stream para HLS...")
        m.epgMetaBadges.text = "• Tentando modo HLS alternativo..."
        startVideoPlayback(hlsUrl, "hls")
        return
    end if

    ' Passo 2: Tenta reconectar uma vez caso tenha sido queda momentânea
    if m.retryCount < 1
        m.retryCount = m.retryCount + 1
        showToast("Reconectando canal...")
        m.epgMetaBadges.text = "• Reconectando..."
        startVideoPlayback(m.currentActivePlayUrl, m.currentActivePlayFormat)
        return
    end if

    ' Passo 3: Falha definitiva (exibe mensagem amigável sem travar a UI)
    m.epgMetaBadges.text = "• Canal indisponível ou codec incompatível nesta TV"
    showToast("⚠ Canal indisponível no momento")
end sub

function isTsStreamUrl(url as String) as Boolean
    u = LCase(url)
    return (u.Right(3) = ".ts" or u.Instr(".ts?") >= 0)
end function

function buildHlsFallbackUrl(url as String) as String
    qPos = url.Instr("?")
    if qPos > 0
        basePart = url.Left(qPos - 1)
        queryPart = url.Mid(qPos)
        if LCase(basePart).Right(3) = ".ts"
            return basePart.Left(Len(basePart) - 3) + ".m3u8" + queryPart
        end if
    else if LCase(url).Right(3) = ".ts"
        return url.Left(Len(url) - 3) + ".m3u8"
    end if
    return url
end function

sub setFullscreen(enable as Boolean)
    m.isFullscreen = enable

    if m.isFullscreen
        m.dockedSidebar.visible = false
        m.epgContainer.visible = false

        m.videoPlayer.translation = [0, 0]
        m.videoPlayer.width = 1920
        m.videoPlayer.height = 1080

        m.videoPlayer.setFocus(true)
        if m.currentChannelNode <> invalid
            showOsdBanner(m.currentChannelNode)
        end if
    else
        m.videoPlayer.translation = [740, 60]
        m.videoPlayer.width = 1120
        m.videoPlayer.height = 630

        m.dockedSidebar.visible = true
        m.epgContainer.visible = true

        m.channelsList.setFocus(true)
        m.focusZone = 1
        updateSearchBoxVisuals()
    end if
end sub

sub showOsdBanner(channelNode as Object)
    m.osdChannelName.text = channelNode.title
    if channelNode.HDPosterUrl <> invalid and channelNode.HDPosterUrl <> ""
        m.osdChannelLogo.uri = channelNode.HDPosterUrl
        m.osdChannelLogo.visible = true
    else
        m.osdChannelLogo.visible = false
    end if
    m.channelOsdBanner.visible = true
    m.osdTimer.control = "start"
end sub

sub onOsdTimerFired()
    m.channelOsdBanner.visible = false
end sub

' ====================================================================
' SISTEMA DE FAVORITOS (BOTÃO * OPTIONS & roRegistry)
' ====================================================================

sub toggleFavoriteCurrentItem()
    targetChannel = invalid
    if m.focusZone = 1 and m.channelsList.content <> invalid
        idx = m.channelsList.itemFocused
        if idx >= 0 and idx < m.channelsList.content.getChildCount()
            targetChannel = m.channelsList.content.getChild(idx)
        end if
    end if

    if targetChannel = invalid then return

    sec = CreateObject("roRegistrySection", "N29Favorites")
    favKey = sanitizeKey(targetChannel.title)

    if sec.Exists(favKey)
        sec.Delete(favKey)
        sec.Flush()
        showToast("☆ Removido dos Favoritos: " + targetChannel.title)
    else
        poster = ""
        if targetChannel.HDPosterUrl <> invalid then poster = targetChannel.HDPosterUrl
        sFormat = "hls"
        if targetChannel.streamFormat <> invalid then sFormat = targetChannel.streamFormat

        favData = targetChannel.title + "|||" + targetChannel.url + "|||" + poster + "|||" + sFormat
        sec.Write(favKey, favData)
        sec.Flush()
        showToast("★ Adicionado aos Favoritos: " + targetChannel.title)
    end if

    currCatIdx = m.categoriesList.itemFocused
    rebuildDisplayedCategories(currCatIdx)
    if m.focusZone = 1
        m.channelsList.setFocus(true)
    end if
end sub

function sanitizeKey(k as String) as String
    return k.Replace(" ", "_").Replace("/", "_").Replace(":", "_")
end function

sub showToast(msg as String)
    m.toastLabel.text = msg
    m.toastGroup.visible = true
    m.toastTimer.control = "start"
end sub

sub onToastTimerFired()
    m.toastGroup.visible = false
end sub

' ====================================================================
' CONTROLE REMOTO (onKeyEvent)
' ====================================================================

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    handled = false

    ' 1. Tecla Asterisco (*) / Options para Favoritos
    if key = "options"
        toggleFavoriteCurrentItem()
        return true
    end if

    ' 2. Modo Tela Cheia (Fullscreen)
    if m.isFullscreen
        if key = "down"
            switchChannel(1)
            return true
        else if key = "up"
            switchChannel(-1)
            return true
        else if key = "back"
            setFullscreen(false)
            return true
        end if
        return false
    end if

    ' 3. Barra de Busca em Foco (m.focusZone = -1)
    if m.focusZone = -1
        if key = "OK"
            openSearchKeyboard()
            return true
        else if key = "down" or key = "right"
            m.focusZone = 0
            updateSearchBoxVisuals()
            m.categoriesList.setFocus(true)
            return true
        else if key = "left"
            return true
        else if key = "back"
            m.top.requestBack = true
            return true
        end if
        return false
    end if

    ' 4. Modo Docked (Categorias = 0, Canais = 1)
    if key = "right"
        if m.focusZone = 0
            if m.channelsList.content <> invalid and m.channelsList.content.getChildCount() > 0
                m.focusZone = 1
                m.channelsList.setFocus(true)
                handled = true
            end if
        end if
    else if key = "left"
        if m.focusZone = 1
            m.focusZone = 0
            m.categoriesList.setFocus(true)
            handled = true
        else if m.focusZone = 0
            ' Seta Esquerda nas categorias move o foco real para a barra de Busca
            m.focusZone = -1
            m.searchBoxGroup.setFocus(true)
            updateSearchBoxVisuals()
            handled = true
        end if
    else if key = "back"
        if m.focusZone = 1
            m.focusZone = 0
            m.categoriesList.setFocus(true)
            handled = true
        else if m.focusZone = 0
            if m.currentSearchQuery <> ""
                clearChannelSearch()
            else
                m.top.requestBack = true
            end if
            handled = true
        end if
    end if

    return handled
end function

sub switchChannel(delta as Integer)
    if m.channelsList.content = invalid then return
    total = m.channelsList.content.getChildCount()
    if total = 0 then return

    currIdx = 0
    if m.currentChannelNode <> invalid
        for i = 0 to total - 1
            if m.channelsList.content.getChild(i).title = m.currentChannelNode.title
                currIdx = i
                exit for
            end if
        end for
    end if

    newIdx = currIdx + delta
    if newIdx < 0 then newIdx = total - 1
    if newIdx >= total then newIdx = 0

    nextChan = m.channelsList.content.getChild(newIdx)
    playChannel(nextChan, true)
    m.channelsList.jumpToItem = newIdx
end sub
