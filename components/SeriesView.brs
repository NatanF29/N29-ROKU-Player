' ====================================================================
' components/SeriesView.brs
' Catálogo de séries com contraste nítido e foco
' ====================================================================

sub init()
    m.categoriesList        = m.top.findNode("categoriesList")
    m.seriesPosterGrid      = m.top.findNode("seriesPosterGrid")
    m.currentCategoryTitle  = m.top.findNode("currentCategoryTitle")
    m.seriesDetailsModal    = m.top.findNode("seriesDetailsModal")

    m.categoriesList.observeField("itemFocused", "onCategoryFocused")
    m.categoriesList.observeField("itemSelected", "onCategorySelected")
    m.seriesPosterGrid.observeField("itemSelected", "onSeriesSelected")

    m.seriesDetailsModal.observeField("playEpisode", "onModalPlayEpisode")
    m.seriesDetailsModal.observeField("closeRequested", "onModalCloseRequested")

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

    loadSeriesForCategoryIndex(0)
end sub

sub loadSeriesForCategoryIndex(catIdx as Integer)
    rootContent = m.activeCategoriesTree
    if rootContent = invalid or catIdx < 0 or catIdx >= rootContent.getChildCount() then return

    selectedCat = rootContent.getChild(catIdx)
    m.currentCategoryTitle.text = UCase(selectedCat.title)

    m.seriesPosterGrid.content = selectedCat
    m.seriesPosterGrid.jumpToItem = 0
end sub

sub onCategoryFocused()
    loadSeriesForCategoryIndex(m.categoriesList.itemFocused)
end sub

sub onCategorySelected()
    m.focusZone = 1
    m.seriesPosterGrid.setFocus(true)
end sub

sub onSeriesSelected()
    idx = m.seriesPosterGrid.itemSelected
    gridContent = m.seriesPosterGrid.content
    if gridContent <> invalid and idx >= 0 and idx < gridContent.getChildCount()
        selectedSeries = gridContent.getChild(idx)
        m.seriesDetailsModal.seriesData = selectedSeries
        m.seriesDetailsModal.visible = true
        m.seriesDetailsModal.setFocus(true)
        m.focusZone = 2
    end if
end sub

sub onModalPlayEpisode(event as Object)
    episode = event.getData()
    ' Mantém o modal visível em segundo plano (não fecha o modal de episódios)
    m.top.playEpisode = episode
end sub

sub onModalCloseRequested()
    m.seriesDetailsModal.visible = false
    m.focusZone = 1
    m.seriesPosterGrid.setFocus(true)
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    handled = false

    if m.focusZone = 2
        return false
    end if

    if key = "right"
        if m.focusZone = 0
            m.focusZone = 1
            m.seriesPosterGrid.setFocus(true)
            handled = true
        end if
    else if key = "left"
        if m.focusZone = 1
            currItem = m.seriesPosterGrid.itemFocused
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
