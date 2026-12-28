' ====================================================================
' components/MediaGridItem.brs
' Item customizado do MarkupGrid para exibir cartaz e título sempre
' ====================================================================

sub init()
    m.itemPoster    = m.top.findNode("itemPoster")
    m.itemTitle     = m.top.findNode("itemTitle")
    m.fallbackTitle = m.top.findNode("fallbackTitle")
    m.cardBg        = m.top.findNode("cardBg")
end sub

sub onItemContentChanged()
    content = m.top.itemContent
    if content = invalid then return

    titleStr = ""
    if content.title <> invalid
        titleStr = content.title
    end if

    m.itemTitle.text = titleStr
    m.fallbackTitle.text = titleStr

    if content.HDPosterUrl <> invalid and content.HDPosterUrl <> ""
        m.itemPoster.uri = content.HDPosterUrl
    else
        m.itemPoster.uri = ""
    end if
end sub

sub onFocusChanged()
    if m.top.focusPercent > 0.5
        m.itemTitle.color = &hFFFFFFFF
        m.cardBg.color = &h262936FF
    else
        m.itemTitle.color = &hD1D5DBFF
        m.cardBg.color = &h181A22FF
    end if
end sub
