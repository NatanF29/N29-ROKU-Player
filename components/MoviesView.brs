' ====================================================================
' components/MoviesView.brs
' Catálogo de filmes com Lazy Loading por categoria e Busca Global
' ====================================================================

sub init()
    m.searchBoxGroup        = m.top.findNode("searchBoxGroup")
    m.searchBoxBg           = m.top.findNode("searchBoxBg")
    m.searchBoxIcon         = m.top.findNode("searchBoxIcon")
    m.searchBoxLabel        = m.top.findNode("searchBoxLabel")
    m.categoriesList        = m.top.findNode("categoriesList")
    m.moviesPosterGrid      = m.top.findNode("moviesPosterGrid")
    m.currentCategoryTitle  = m.top.findNode("currentCategoryTitle")
    m.gridStatusLabel       = m.top.findNode("gridStatusLabel")
    m.movieDetailsModal     = m.top.findNode("movieDetailsModal")
    m.toastGroup            = m.top.findNode("toastGroup")
    m.toastLabel            = m.top.findNode("toastLabel")
    m.toastTimer            = m.top.findNode("toastTimer")
    m.categoryDebounceTimer = m.top.findNode("categoryDebounceTimer")

    m.categoriesList.observeField("itemFocused", "onCategoryFocused")
    m.categoriesList.observeField("itemSelected", "onCategorySelected")
    m.moviesPosterGrid.observeField("itemSelected", "onMovieSelected")

    m.movieDetailsModal.observeField("playRequested", "onModalPlayRequested")
    m.movieDetailsModal.observeField("closeRequested", "onModalCloseRequested")
    m.toastTimer.observeField("fire", "onToastTimerFired")
    m.categoryDebounceTimer.observeField("fire", "onCategoryDebounceFired")

    m.baseCategories = []
    m.displayedCategories = []
    m.categoryItemsCache = {}
    m.cacheOrder = []
    m.searchMeta = invalid
    m.searchItemsNode = invalid
    m.currentSearchQuery = ""
    m.pendingCategoryIndex = 0
    m.isSearching = false
    m.searchCancelled = false
    m.searchScanIdx = 0
    m.searchTask = invalid

    ' -1 = Busca, 0 = Gêneros, 1 = PosterGrid, 2 = Modal
    m.focusZone = 0
    updateSearchBoxVisuals()
end sub

' ====================================================================
' DATA BINDING (LAZY LOADING POR CATEGORIA)
' ====================================================================

sub onCatalogInitDataChange()
    initData = m.top.catalogInitData
    if initData = invalid or initData.categoriesMeta = invalid then return

    meta = initData.categoriesMeta
    if meta.getChildCount() = 0 then return

    m.baseCategories = []
    for i = 0 to meta.getChildCount() - 1
        catChild = meta.getChild(i)
        m.baseCategories.Push({
            id: catChild.id,
            title: catChild.title,
            origIndex: i
        })
    end for

    m.categoryItemsCache = {}
    m.cacheOrder = []
    if initData.firstItems <> invalid
        cacheCategoryItems(m.baseCategories[0].id, initData.firstItems)
    end if

    rebuildDisplayedCategories(0)
    m.categoriesList.setFocus(true)
    m.focusZone = 0
    updateSearchBoxVisuals()
end sub

sub rebuildDisplayedCategories(targetIdx as Integer)
    m.displayedCategories = []
    m.favoritesItemsNode = buildMovieFavoritesNode()

    if m.searchMeta <> invalid
        m.displayedCategories.Push(m.searchMeta)
    end if

    if m.favoritesItemsNode <> invalid
        m.displayedCategories.Push({ id: "__FAVORITES__", title: "★ FAVORITOS", origIndex: -2 })
    end if

    for each c in m.baseCategories
        m.displayedCategories.Push(c)
    end for

    titleList = CreateObject("roSGNode", "ContentNode")
    for each c in m.displayedCategories
        itemNode = titleList.CreateChild("ContentNode")
        itemNode.title = c.title
    end for

    m.categoriesList.content = titleList

    if m.displayedCategories.Count() > 0
        if targetIdx < 0 or targetIdx >= m.displayedCategories.Count() then targetIdx = 0
        m.categoriesList.jumpToItem = targetIdx
        activateCategoryAtIndex(targetIdx, true)
    end if
end sub

function buildMovieFavoritesNode() as Object
    sec = CreateObject("roRegistrySection", "N29Favorites")
    favKeys = sec.GetKeyList()
    if favKeys = invalid or favKeys.Count() = 0 then return invalid

    favNode = CreateObject("roSGNode", "ContentNode")
    for each key in favKeys
        if key.Left(4) = "MOV_"
            val = sec.Read(key)
            parts = val.Split("|||")
            if parts.Count() >= 2
                itemNode = favNode.CreateChild("ContentNode")
                itemNode.title = parts[0]
                itemNode.shortDescriptionLine1 = parts[0]
                itemNode.url = parts[1]
                if parts.Count() > 2 then itemNode.HDPosterUrl = parts[2]
                if parts.Count() > 3 then itemNode.streamFormat = parts[3]
                itemNode.contentType = "MOVIE"
            end if
        end if
    end for

    if favNode.getChildCount() = 0 then return invalid
    return favNode
end function

sub activateCategoryAtIndex(catIdx as Integer, immediate as Boolean)
    if catIdx < 0 or catIdx >= m.displayedCategories.Count() then return

    cat = m.displayedCategories[catIdx]
    m.currentCategoryTitle.text = UCase(cat.title)
    m.pendingCategoryIndex = catIdx

    ' Se for resultado de busca
    if cat.id = "__SEARCH__"
        m.categoryDebounceTimer.control = "stop"
        if m.searchItemsNode <> invalid
            showGridItems(m.searchItemsNode)
        end if
        return
    end if

    if m.isSearching
        cancelActiveSearch()
    end if

    ' Se for favoritos
    if cat.id = "__FAVORITES__"
        m.categoryDebounceTimer.control = "stop"
        if m.favoritesItemsNode <> invalid
            showGridItems(m.favoritesItemsNode)
        end if
        return
    end if

    ' Se já estiver no cache em memória, exibe na hora
    cached = m.categoryItemsCache[cat.id]
    if cached <> invalid
        m.categoryDebounceTimer.control = "stop"
        showGridItems(cached)
        return
    end if

    ' Ainda não carregada -> mostra indicador leve e carrega sob demanda
    m.moviesPosterGrid.visible = false
    m.gridStatusLabel.text = "Carregando " + cat.title + "..."
    m.gridStatusLabel.visible = true

    if immediate
        m.categoryDebounceTimer.control = "stop"
        fetchCategoryItemsTask(cat)
    else
        m.categoryDebounceTimer.control = "start"
    end if
end sub

sub onCategoryDebounceFired()
    if m.pendingCategoryIndex >= 0 and m.pendingCategoryIndex < m.displayedCategories.Count()
        cat = m.displayedCategories[m.pendingCategoryIndex]
        if cat.id <> "__SEARCH__" and cat.id <> "__FAVORITES__" and m.categoryItemsCache[cat.id] = invalid
            fetchCategoryItemsTask(cat)
        end if
    end if
end sub

sub fetchCategoryItemsTask(cat as Object)
    m.catTask = CreateObject("roSGNode", "DataLoaderTask")
    m.catTask.action = "load_category_items"
    m.catTask.mediaType = "movie"
    m.catTask.categoryId = cat.id
    m.catTask.categoryIndex = cat.origIndex
    m.loadingCatId = cat.id
    m.catTask.observeField("categoryItemsResult", "onCategoryItemsLoaded")
    m.catTask.control = "RUN"
end sub

sub onCategoryItemsLoaded(event as Object)
    itemsNode = event.getData()
    if itemsNode = invalid then return

    cacheCategoryItems(m.loadingCatId, itemsNode)

    ' Só atualiza a tela se o usuário ainda estiver nessa categoria
    if m.pendingCategoryIndex >= 0 and m.pendingCategoryIndex < m.displayedCategories.Count()
        currCat = m.displayedCategories[m.pendingCategoryIndex]
        if currCat.id = m.loadingCatId
            showGridItems(itemsNode)
        end if
    end if
end sub

sub cacheCategoryItems(catId as String, itemsNode as Object)
    if m.categoryItemsCache[catId] = invalid
        m.cacheOrder.Push(catId)
        if m.cacheOrder.Count() > 4
            oldestId = m.cacheOrder[0]
            m.cacheOrder.Delete(0)
            m.categoryItemsCache.Delete(oldestId)
        end if
    end if
    m.categoryItemsCache[catId] = itemsNode
end sub

sub showGridItems(itemsNode as Object)
    if itemsNode = invalid or itemsNode.getChildCount() = 0
        m.moviesPosterGrid.visible = false
        m.gridStatusLabel.text = "Nenhum filme encontrado nesta seção."
        m.gridStatusLabel.visible = true
    else
        m.gridStatusLabel.visible = false
        m.moviesPosterGrid.content = itemsNode
        m.moviesPosterGrid.jumpToItem = 0
        m.moviesPosterGrid.visible = true
    end if
end sub

' ====================================================================
' BARRA DE BUSCA GLOBAL EM FILMES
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
    dialog.title = "Buscar Filme"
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
            startMovieSearchTask(query)
        else
            clearMovieSearch()
        end if
    else if hasActive and btnIdx = 1
        dialog.close = true
        clearMovieSearch()
    else
        dialog.close = true
    end if
end sub

sub onSearchDialogClosed()
    if m.focusZone = -1
        m.searchBoxGroup.setFocus(true)
        updateSearchBoxVisuals()
    else if m.focusZone = 1 and m.moviesPosterGrid.visible
        m.moviesPosterGrid.setFocus(true)
    else
        m.focusZone = 0
        m.categoriesList.setFocus(true)
        updateSearchBoxVisuals()
    end if
end sub

sub startMovieSearchTask(query as String)
    cancelActiveSearch()

    m.isSearching = true
    m.searchCancelled = false
    m.searchScanIdx = 0
    m.currentSearchQuery = query
    m.searchMeta = { id: "__SEARCH__", title: "» Busca: " + query, origIndex: -1 }
    m.searchItemsNode = CreateObject("roSGNode", "ContentNode")
    m.searchBoxLabel.text = query + "..."
    rebuildDisplayedCategories(0)

    totalCats = m.baseCategories.Count()
    m.moviesPosterGrid.content = m.searchItemsNode
    m.moviesPosterGrid.visible = false
    m.gridStatusLabel.text = "Buscando " + query + " (1/" + totalCats.ToStr() + ")... [Voltar] cancelar"
    m.gridStatusLabel.visible = true

    runNextSearchCategoryStep()
end sub

sub runNextSearchCategoryStep()
    if m.searchCancelled or not m.isSearching or m.searchItemsNode = invalid then return

    totalCats = m.baseCategories.Count()
    foundCount = m.searchItemsNode.getChildCount()

    if m.searchScanIdx >= totalCats
        m.isSearching = false
        m.searchTask = invalid
        m.searchBoxLabel.text = m.currentSearchQuery + " (" + foundCount.ToStr() + ")"
        m.currentCategoryTitle.text = "» BUSCA: " + UCase(m.currentSearchQuery) + " (" + foundCount.ToStr() + " ENCONTRADOS)"

        if foundCount = 0
            m.moviesPosterGrid.visible = false
            m.gridStatusLabel.text = "Nenhum filme encontrado para: " + m.currentSearchQuery
            m.gridStatusLabel.visible = true
            m.focusZone = -1
            m.searchBoxGroup.setFocus(true)
            updateSearchBoxVisuals()
        end if
        return
    end if

    cat = m.baseCategories[m.searchScanIdx]
    m.currentCategoryTitle.text = "» BUSCA: " + UCase(m.currentSearchQuery) + " (" + (m.searchScanIdx + 1).ToStr() + "/" + totalCats.ToStr() + " • " + foundCount.ToStr() + " encontrados)"
    if foundCount = 0
        m.gridStatusLabel.text = "Buscando em " + cat.title + " (" + (m.searchScanIdx + 1).ToStr() + "/" + totalCats.ToStr() + ")... [Voltar] cancelar"
    end if

    m.searchTask = CreateObject("roSGNode", "DataLoaderTask")
    m.searchTask.action = "search_category_step"
    m.searchTask.mediaType = "movie"
    m.searchTask.categoryId = cat.id
    m.searchTask.categoryIndex = cat.origIndex
    m.searchTask.searchQuery = m.currentSearchQuery
    m.searchTask.observeField("searchResults", "onMovieSearchStepResults")
    m.searchTask.control = "RUN"
end sub

sub onMovieSearchStepResults(event as Object)
    if m.searchCancelled or not m.isSearching then return

    stepResults = event.getData()
    if stepResults <> invalid and stepResults.getChildCount() > 0
        for i = 0 to stepResults.getChildCount() - 1
            src = stepResults.getChild(i)
            dst = m.searchItemsNode.CreateChild("ContentNode")
            dst.id = src.id
            dst.title = src.title
            dst.shortDescriptionLine1 = src.title
            dst.url = src.url
            dst.HDPosterUrl = src.HDPosterUrl
            dst.streamFormat = src.streamFormat
            dst.rating = src.rating
            dst.contentType = "MOVIE"
        end for

        foundNow = m.searchItemsNode.getChildCount()
        m.searchBoxLabel.text = m.currentSearchQuery + " (" + foundNow.ToStr() + ")"

        if foundNow > 0 and not m.moviesPosterGrid.visible
            if m.pendingCategoryIndex >= 0 and m.pendingCategoryIndex < m.displayedCategories.Count()
                if m.displayedCategories[m.pendingCategoryIndex].id = "__SEARCH__"
                    m.gridStatusLabel.visible = false
                    m.moviesPosterGrid.content = m.searchItemsNode
                    m.moviesPosterGrid.jumpToItem = 0
                    m.moviesPosterGrid.visible = true
                end if
            end if
        end if
    end if

    m.searchScanIdx = m.searchScanIdx + 1
    runNextSearchCategoryStep()
end sub

sub cancelActiveSearch()
    m.searchCancelled = true
    m.isSearching = false
    if m.searchTask <> invalid
        m.searchTask.control = "stop"
        m.searchTask = invalid
    end if
end sub

sub clearMovieSearch()
    cancelActiveSearch()
    m.currentSearchQuery = ""
    m.searchMeta = invalid
    m.searchItemsNode = invalid
    m.searchBoxLabel.text = "Buscar filme..."
    rebuildDisplayedCategories(0)
    m.focusZone = 0
    m.categoriesList.setFocus(true)
    updateSearchBoxVisuals()
end sub

' ====================================================================
' INTERAÇÕES DE NAVEGAÇÃO
' ====================================================================

sub onCategoryFocused()
    activateCategoryAtIndex(m.categoriesList.itemFocused, false)
end sub

sub onCategorySelected()
    idx = m.categoriesList.itemSelected
    activateCategoryAtIndex(idx, true)
    if m.moviesPosterGrid.visible
        m.focusZone = 1
        m.moviesPosterGrid.setFocus(true)
        updateSearchBoxVisuals()
    end if
end sub

sub onMovieSelected()
    idx = m.moviesPosterGrid.itemSelected
    gridContent = m.moviesPosterGrid.content
    if gridContent <> invalid and idx >= 0 and idx < gridContent.getChildCount()
        selectedMovie = gridContent.getChild(idx)
        m.movieDetailsModal.movieData = selectedMovie
        m.movieDetailsModal.visible = true
        m.movieDetailsModal.setFocus(true)
        m.focusZone = 2
    end if
end sub

sub onModalPlayRequested(event as Object)
    movie = event.getData()
    m.movieDetailsModal.visible = false
    m.focusZone = 1
    m.moviesPosterGrid.setFocus(true)
    m.top.playMovie = movie
end sub

sub onModalCloseRequested()
    m.movieDetailsModal.visible = false
    m.focusZone = 1
    m.moviesPosterGrid.setFocus(true)
end sub

' ====================================================================
' FAVORITOS NO POSTERGRID
' ====================================================================

sub toggleFavoriteCurrentMovie()
    if m.focusZone = 1 and m.moviesPosterGrid.content <> invalid
        idx = m.moviesPosterGrid.itemFocused
        if idx >= 0 and idx < m.moviesPosterGrid.content.getChildCount()
            target = m.moviesPosterGrid.content.getChild(idx)
            sec = CreateObject("roRegistrySection", "N29Favorites")
            favKey = "MOV_" + target.title.Replace(" ", "_").Replace("/", "_").Replace(":", "_")

            if sec.Exists(favKey)
                sec.Delete(favKey)
                sec.Flush()
                showToast("☆ Removido dos Favoritos: " + target.title)
            else
                poster = ""
                if target.HDPosterUrl <> invalid then poster = target.HDPosterUrl
                sFormat = "mp4"
                if target.streamFormat <> invalid then sFormat = target.streamFormat
                favData = target.title + "|||" + target.url + "|||" + poster + "|||" + sFormat
                sec.Write(favKey, favData)
                sec.Flush()
                showToast("★ Adicionado aos Favoritos: " + target.title)
            end if

            currCatId = ""
            currCatIdx = m.categoriesList.itemFocused
            if currCatIdx >= 0 and currCatIdx < m.displayedCategories.Count()
                currCatId = m.displayedCategories[currCatIdx].id
            end if

            rebuildDisplayedCategories(0)

            ' Mantém o usuário na mesma categoria em que estava (e no grid)
            newIdx = 0
            for i = 0 to m.displayedCategories.Count() - 1
                if m.displayedCategories[i].id = currCatId
                    newIdx = i
                    exit for
                end if
            end for
            m.categoriesList.jumpToItem = newIdx
            activateCategoryAtIndex(newIdx, true)

            if m.moviesPosterGrid.visible
                if currCatId = "__FAVORITES__" and newIdx <> 0
                    m.focusZone = 0
                    m.categoriesList.setFocus(true)
                else
                    m.focusZone = 1
                    m.moviesPosterGrid.setFocus(true)
                end if
            else
                m.focusZone = 0
                m.categoriesList.setFocus(true)
            end if
        end if
    end if
end sub

sub showToast(msg as String)
    m.toastLabel.text = msg
    m.toastGroup.visible = true
    m.toastTimer.control = "start"
end sub

sub onToastTimerFired()
    m.toastGroup.visible = false
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    handled = false

    if key = "options"
        toggleFavoriteCurrentMovie()
        return true
    end if

    if m.focusZone = 2
        return false
    end if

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
            if m.isSearching
                cancelActiveSearch()
                foundNow = 0
                if m.searchItemsNode <> invalid then foundNow = m.searchItemsNode.getChildCount()
                m.currentCategoryTitle.text = "» BUSCA INTERROMPIDA (" + foundNow.ToStr() + " ENCONTRADOS)"
                showToast("Busca cancelada")
                return true
            end if
            cancelActiveSearch()
            m.top.requestBack = true
            return true
        end if
        return false
    end if

    if key = "right"
        if m.focusZone = 0 and m.moviesPosterGrid.visible
            m.focusZone = 1
            m.moviesPosterGrid.setFocus(true)
            handled = true
        end if
    else if key = "left"
        if m.focusZone = 1
            currItem = m.moviesPosterGrid.itemFocused
            if currItem mod 6 = 0
                m.focusZone = 0
                m.categoriesList.setFocus(true)
                handled = true
            end if
        else if m.focusZone = 0
            ' Seta Esquerda nos gêneros move o foco real para a barra de Busca
            m.focusZone = -1
            m.searchBoxGroup.setFocus(true)
            updateSearchBoxVisuals()
            handled = true
        end if
    else if key = "back"
        if m.isSearching
            cancelActiveSearch()
            foundNow = 0
            if m.searchItemsNode <> invalid then foundNow = m.searchItemsNode.getChildCount()
            m.currentCategoryTitle.text = "» BUSCA INTERROMPIDA (" + foundNow.ToStr() + " ENCONTRADOS)"
            showToast("Busca cancelada")
            return true
        end if
        if m.focusZone = 1
            m.focusZone = 0
            m.categoriesList.setFocus(true)
            handled = true
        else if m.focusZone = 0
            if m.currentSearchQuery <> ""
                clearMovieSearch()
            else
                cancelActiveSearch()
                m.top.requestBack = true
            end if
            handled = true
        end if
    end if

    return handled
end function
