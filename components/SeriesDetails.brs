' ====================================================================
' components/SeriesDetails.brs
' Gerenciamento de Temporadas e Episódios com navegação entre listas
' ====================================================================

sub init()
    m.posterImage         = m.top.findNode("posterImage")
    m.seriesTitle         = m.top.findNode("seriesTitle")
    m.ratingBadgeText     = m.top.findNode("ratingBadgeText")
    m.seasonsList         = m.top.findNode("seasonsList")
    m.episodesList        = m.top.findNode("episodesList")
    m.episodesHeaderLabel = m.top.findNode("episodesHeaderLabel")

    ' Observadores de lista
    m.seasonsList.observeField("itemFocused", "onSeasonFocused")
    m.seasonsList.observeField("itemSelected", "onSeasonSelected")
    m.episodesList.observeField("itemSelected", "onEpisodeSelected")

    ' 0 = Temporadas, 1 = Episódios
    m.innerFocusZone = 0
end sub

sub onSeriesDataChange()
    series = m.top.seriesData
    if series = invalid then return

    m.seriesTitle.text = series.title

    if series.HDPosterUrl <> invalid and series.HDPosterUrl <> ""
        m.posterImage.uri = series.HDPosterUrl
    end if

    if series.rating <> invalid and series.rating <> ""
        m.ratingBadgeText.text = "★ " + series.rating
    else
        m.ratingBadgeText.text = "FHD"
    end if

    if series.id = invalid or series.id = ""
        populateSeriesSeasons(invalid)
        return
    end if

    m.episodesHeaderLabel.text = "Carregando episódios..."

    ' Dispara Task assíncrona para buscar as temporadas e episódios reais da API
    m.infoTask = CreateObject("roSGNode", "DataLoaderTask")
    m.infoTask.action = "get_series_info"
    m.infoTask.seriesId = series.id
    m.infoTask.observeField("seriesInfoResult", "onSeriesInfoLoaded")
    m.infoTask.control = "RUN"
end sub

sub onSeriesInfoLoaded(event as Object)
    populateSeriesSeasons(event.getData())
end sub

sub populateSeriesSeasons(result as Dynamic)
    if result <> invalid and result.getChildCount() > 0
        m.seasonsRoot = result
    else
        ' Fallback para lista M3U simples
        m.seasonsRoot = CreateObject("roSGNode", "ContentNode")
        sNode = m.seasonsRoot.CreateChild("ContentNode")
        sNode.title = "Temporada 1"
        if m.top.seriesData <> invalid and m.top.seriesData.url <> invalid
            ep = sNode.CreateChild("ContentNode")
            ep.title = m.top.seriesData.title
            ep.url = m.top.seriesData.url
            ep.streamFormat = m.top.seriesData.streamFormat
        end if
    end if

    ' Constrói a lista plana de títulos de temporadas para o LabelList
    seasonsListContent = CreateObject("roSGNode", "ContentNode")
    for i = 0 to m.seasonsRoot.getChildCount() - 1
        sChild = m.seasonsRoot.getChild(i)
        itemNode = seasonsListContent.CreateChild("ContentNode")
        itemNode.title = sChild.title
    end for

    m.seasonsList.content = seasonsListContent
    m.seasonsList.jumpToItem = 0

    loadEpisodesForSeasonIndex(0)

    m.innerFocusZone = 0
    m.seasonsList.setFocus(true)
end sub

sub loadEpisodesForSeasonIndex(seasonIdx as Integer)
    if m.seasonsRoot = invalid or seasonIdx < 0 or seasonIdx >= m.seasonsRoot.getChildCount() then return

    season = m.seasonsRoot.getChild(seasonIdx)
    m.episodesHeaderLabel.text = UCase(season.title) + " - EPISÓDIOS"

    ' Lista plana de episódios para o LabelList
    episodesListContent = CreateObject("roSGNode", "ContentNode")
    for i = 0 to season.getChildCount() - 1
        epChild = season.getChild(i)
        epItem = episodesListContent.CreateChild("ContentNode")
        epItem.title = epChild.title
        epItem.url = epChild.url
        epItem.streamFormat = epChild.streamFormat
    end for

    m.activeSeasonNode = season
    m.episodesList.content = episodesListContent
    m.episodesList.jumpToItem = 0
end sub

' ====================================================================
' INTERAÇÕES DO CONTROLE REMOTO
' ====================================================================

sub onSeasonFocused()
    loadEpisodesForSeasonIndex(m.seasonsList.itemFocused)
end sub

sub onSeasonSelected()
    ' Ao apertar OK na temporada, passa o foco para a coluna de episódios
    m.innerFocusZone = 1
    m.episodesList.setFocus(true)
end sub

sub onEpisodeSelected()
    idx = m.episodesList.itemSelected
    if m.activeSeasonNode <> invalid and idx >= 0 and idx < m.activeSeasonNode.getChildCount()
        episode = m.activeSeasonNode.getChild(idx)
        ' Emite o episódio para reprodução com URL válida
        m.top.playEpisode = episode
    end if
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    handled = false

    if key = "right"
        if m.innerFocusZone = 0
            m.innerFocusZone = 1
            m.episodesList.setFocus(true)
            handled = true
        end if
    else if key = "left"
        if m.innerFocusZone = 1
            m.innerFocusZone = 0
            m.seasonsList.setFocus(true)
            handled = true
        else if m.innerFocusZone = 0
            ' Fecha modal
            m.top.closeRequested = true
            handled = true
        end if
    else if key = "back"
        if m.innerFocusZone = 1
            m.innerFocusZone = 0
            m.seasonsList.setFocus(true)
            handled = true
        else if m.innerFocusZone = 0
            m.top.closeRequested = true
            handled = true
        end if
    end if

    return handled
end function
