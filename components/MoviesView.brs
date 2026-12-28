' ====================================================================
' components/MoviesView.brs
' Catálogo de filmes e suporte a favoritos no botão *
' ====================================================================

sub init()
    m.categoriesList        = m.top.findNode("categoriesList")
    m.moviesPosterGrid      = m.top.findNode("moviesPosterGrid")
    m.currentCategoryTitle  = m.top.findNode("currentCategoryTitle")
    m.movieDetailsModal     = m.top.findNode("movieDetailsModal")
    m.toastGroup            = m.top.findNode("toastGroup")
    m.toastLabel            = m.top.findNode("toastLabel")
    m.toastTimer            = m.top.findNode("toastTimer")

    m.categoriesList.observeField("itemFocused", "onCategoryFocused")
    m.categoriesList.observeField("itemSelected", "onCategorySelected")
    m.moviesPosterGrid.observeField("itemSelected", "onMovieSelected")

    m.movieDetailsModal.observeField("playRequested", "onModalPlayRequested")
    m.movieDetailsModal.observeField("closeRequested", "onModalCloseRequested")
    m.toastTimer.observeField("fire", "onToastTimerFired")

    m.focusZone = 0
end sub

sub onCategoriesContentChange()
    content = m.top.categoriesContent
    if content = invalid or content.getChildCount() = 0 then return

    ' Cria uma lista plana de títulos de categorias para o LabelList funcionar corretamente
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

    loadMoviesForCategoryIndex(0)
end sub

sub loadMoviesForCategoryIndex(catIdx as Integer)
    rootContent = m.activeCategoriesTree
    if rootContent = invalid or catIdx < 0 or catIdx >= rootContent.getChildCount() then return

    selectedCat = rootContent.getChild(catIdx)
    m.currentCategoryTitle.text = UCase(selectedCat.title)

    m.moviesPosterGrid.content = selectedCat
    m.moviesPosterGrid.jumpToItem = 0
end sub

sub onCategoryFocused()
    loadMoviesForCategoryIndex(m.categoriesList.itemFocused)
end sub

sub onCategorySelected()
    m.focusZone = 1
    m.moviesPosterGrid.setFocus(true)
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
            favKey = "MOV_" + target.title.Replace(" ", "_").Replace("/", "_")

            if sec.Exists(favKey)
                sec.Delete(favKey)
                sec.Flush()
                showToast("☆ Removido dos Favoritos: " + target.title)
            else
                favData = target.title + "|||" + target.url + "|||" + target.HDPosterUrl + "|||" + target.streamFormat
                sec.Write(favKey, favData)
                sec.Flush()
                showToast("★ Adicionado aos Favoritos: " + target.title)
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

    if key = "right"
        if m.focusZone = 0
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
            m.top.requestBack = true
            handled = true
        end if
    else if key = "back"
        if m.focusZone = 1
            m.focusZone = 0
            m.categoriesList.setFocus(true)
            handled = true
        else if m.focusZone = 0
            m.top.requestBack = true
            handled = true
        end if
    end if

    return handled
end function
