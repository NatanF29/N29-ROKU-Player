' ====================================================================
' components/LiveTvView.brs
' Lógica de Live TV, Alternância Fullscreen por OK duplo e Favoritos (*)
' ====================================================================

sub init()
    m.videoPlayer          = m.top.findNode("videoPlayer")
    m.epgContainer         = m.top.findNode("epgContainer")
    m.epgChannelLogo       = m.top.findNode("epgChannelLogo")
    m.epgChannelTitle      = m.top.findNode("epgChannelTitle")
    m.epgCurrentShowTitle  = m.top.findNode("epgCurrentShowTitle")
    m.epgShowDescription   = m.top.findNode("epgShowDescription")

    m.dockedSidebar        = m.top.findNode("dockedSidebar")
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

    m.categoriesList.observeField("itemFocused", "onCategoryFocused")
    m.categoriesList.observeField("itemSelected", "onCategorySelected")
    m.channelsList.observeField("itemSelected", "onChannelSelected")
    m.osdTimer.observeField("fire", "onOsdTimerFired")
    m.toastTimer.observeField("fire", "onToastTimerFired")

    m.isFullscreen = false
    m.currentActiveChannelId = ""
    m.currentChannelNode = invalid

    ' 0 = Categories, 1 = Channels
    m.focusZone = 0
end sub

' ====================================================================
' DATA BINDING
' ====================================================================

sub onCategoriesContentChange()
    content = m.top.categoriesContent
    if content = invalid or content.getChildCount() = 0 then return

    ' Cria uma lista plana de títulos de categorias para garantir que o LabelList renderize apenas a categoria
    categoriesListContent = CreateObject("roSGNode", "ContentNode")
    for i = 0 to content.getChildCount() - 1
        catChild = content.getChild(i)
        itemNode = categoriesListContent.CreateChild("ContentNode")
        itemNode.title = catChild.title
    end for

    m.activeCategoriesTree = content
    m.categoriesList.content = categoriesListContent
    m.categoriesList.jumpToItem = 0
    m.categoriesList.setFocus(true)
    m.focusZone = 0

    loadChannelsForCategoryIndex(0)
end sub

sub loadChannelsForCategoryIndex(catIdx as Integer)
    rootContent = m.activeCategoriesTree
    if rootContent = invalid or catIdx < 0 or catIdx >= rootContent.getChildCount() then return

    selectedCat = rootContent.getChild(catIdx)
    m.channelsHeaderLabel.text = UCase(selectedCat.title)

    m.channelsList.content = selectedCat
    m.channelsList.jumpToItem = 0
end sub

' ====================================================================
' REPRODUÇÃO & TELA CHEIA (REGRA: 1x OK = Toca, 2x OK no mesmo = Tela Cheia)
' ====================================================================

sub onCategoryFocused()
    loadChannelsForCategoryIndex(m.categoriesList.itemFocused)
end sub

sub onCategorySelected()
    m.focusZone = 1
    m.channelsList.setFocus(true)
end sub

sub onChannelSelected()
    idx = m.channelsList.itemSelected
    if m.channelsList.content = invalid or idx < 0 or idx >= m.channelsList.content.getChildCount() then return

    selectedChannel = m.channelsList.content.getChild(idx)

    ' SE O CANAL CLICADO JÁ ESTÁ TOCANDO NO MINI-PLAYER -> EXPANDIR PARA TELA CHEIA!
    if m.currentActiveChannelId = selectedChannel.url or (selectedChannel.id <> "" and m.currentActiveChannelId = selectedChannel.id)
        setFullscreen(true)
    else
        ' 1º CLIQUE: INICIA NO MINI-PLAYER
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

    videoContent = CreateObject("roSGNode", "ContentNode")
    videoContent.url = channelNode.url
    videoContent.title = channelNode.title
    videoContent.streamFormat = channelNode.streamFormat

    m.videoPlayer.content = videoContent
    m.videoPlayer.control = "play"

    ' Atualiza informações no painel EPG Docked
    m.epgChannelTitle.text = channelNode.title
    if channelNode.HDPosterUrl <> invalid and channelNode.HDPosterUrl <> ""
        m.epgChannelLogo.uri = channelNode.HDPosterUrl
        m.epgChannelLogo.visible = true
    else
        m.epgChannelLogo.visible = false
    end if

    if triggerOsd or m.isFullscreen
        showOsdBanner(channelNode)
    end if
end sub

sub setFullscreen(enable as Boolean)
    m.isFullscreen = enable

    if m.isFullscreen
        ' Oculta as listas laterais e o painel EPG
        m.dockedSidebar.visible = false
        m.epgContainer.visible = false

        ' Escala o player para 1920x1080 em [0, 0] (fica sozinho na tela)
        m.videoPlayer.translation = [0, 0]
        m.videoPlayer.width = 1920
        m.videoPlayer.height = 1080

        m.videoPlayer.setFocus(true)
        if m.currentChannelNode <> invalid
            showOsdBanner(m.currentChannelNode)
        end if
    else
        ' Restaura o player para modo docked
        m.videoPlayer.translation = [740, 60]
        m.videoPlayer.width = 1120
        m.videoPlayer.height = 630

        ' Reexibe as listas laterais e painel EPG
        m.dockedSidebar.visible = true
        m.epgContainer.visible = true

        m.channelsList.setFocus(true)
        m.focusZone = 1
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

function buildCategoriesWithFavorites(sourceTree as Object) as Object
    sec = CreateObject("roRegistrySection", "N29Favorites")
    favKeys = sec.GetKeyList()

    newRoot = CreateObject("roSGNode", "ContentNode")

    if favKeys <> invalid and favKeys.Count() > 0
        favCatNode = newRoot.CreateChild("ContentNode")
        favCatNode.title = "★ FAVORITOS"
        favCatNode.contentType = "SECTION"

        for each key in favKeys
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
        end for
    end if

    for i = 0 to sourceTree.getChildCount() - 1
        catChild = sourceTree.getChild(i)
        if catChild.title <> "★ FAVORITOS"
            newRoot.appendChild(catChild)
        end if
    end for

    return newRoot
end function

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

    ' Atualiza dinamicamente a seção ★ FAVORITOS sem reconstrução destrutiva
    updateFavoritesNodeInMemory()
end sub

sub updateFavoritesNodeInMemory()
    if m.activeCategoriesTree = invalid then return

    sec = CreateObject("roRegistrySection", "N29Favorites")
    favKeys = sec.GetKeyList()

    ' Busca se o nó ★ FAVORITOS já existe no topo da árvore
    favCatNode = invalid
    if m.activeCategoriesTree.getChildCount() > 0
        firstChild = m.activeCategoriesTree.getChild(0)
        if firstChild.title = "★ FAVORITOS"
            favCatNode = firstChild
        end if
    end if

    if favCatNode <> invalid
        ' Remove todos os nós antigos de favoritos
        while favCatNode.getChildCount() > 0
            favCatNode.removeChildIndex(0)
        end while

        ' Repopula com a lista atualizada
        if favKeys <> invalid
            for each key in favKeys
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
            end for
        end if

        ' Se o usuário estiver na categoria de favoritos, atualiza a lista da direita imediatamente
        if m.categoriesList.itemFocused = 0
            m.channelsList.content = favCatNode
        end if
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
            ' Sai da tela cheia e volta para a tela docked com as listas
            setFullscreen(false)
            return true
        end if
        return false
    end if

    ' 3. Modo Docked (Categorias e Canais)
    if key = "right"
        if m.focusZone = 0
            m.focusZone = 1
            m.channelsList.setFocus(true)
            handled = true
        end if
    else if key = "left"
        if m.focusZone = 1
            m.focusZone = 0
            m.categoriesList.setFocus(true)
            handled = true
        else if m.focusZone = 0
            ' Solicita retorno para o Launcher Principal
            m.top.requestBack = true
            handled = true
        end if
    else if key = "back"
        if m.focusZone = 1
            m.focusZone = 0
            m.categoriesList.setFocus(true)
            handled = true
        else if m.focusZone = 0
            ' Volta para o Launcher
            m.top.requestBack = true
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
