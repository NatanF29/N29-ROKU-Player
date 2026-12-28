' ====================================================================
' components/LauncherView.brs
' Menu Launcher Principal com ícones nativos e controle de foco direto
' ====================================================================

sub init()
    m.itemBgs = [
        m.top.findNode("itemBg0"),
        m.top.findNode("itemBg1"),
        m.top.findNode("itemBg2"),
        m.top.findNode("itemBg3")
    ]
    m.itemIcons = [
        m.top.findNode("itemIcon0"),
        m.top.findNode("itemIcon1"),
        m.top.findNode("itemIcon2"),
        m.top.findNode("itemIcon3")
    ]
    m.itemLabels = [
        m.top.findNode("itemLabel0"),
        m.top.findNode("itemLabel1"),
        m.top.findNode("itemLabel2"),
        m.top.findNode("itemLabel3")
    ]

    m.menuIds = ["live", "movies", "series", "settings"]
    m.focusedIndex = 0
    updateVisuals()
end sub

sub onTakeFocusChange()
    if m.top.takeFocus = true
        m.top.setFocus(true)
        updateVisuals()
    end if
end sub

sub updateVisuals()
    for i = 0 to 3
        if i = m.focusedIndex
            m.itemBgs[i].color = &hE6E6FFFF
            m.itemIcons[i].blendColor = &h0B0C0EFF
            m.itemLabels[i].color = &h0B0C0EFF
        else
            m.itemBgs[i].color = &h1C1E26FF
            m.itemIcons[i].blendColor = &h9CA3AFFF
            m.itemLabels[i].color = &hD1D5DBFF
        end if
    end for
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false

    if key = "down"
        if m.focusedIndex < 3
            m.focusedIndex = m.focusedIndex + 1
            updateVisuals()
        end if
        return true
    else if key = "up"
        if m.focusedIndex > 0
            m.focusedIndex = m.focusedIndex - 1
            updateVisuals()
        end if
        return true
    else if key = "OK"
        m.top.menuSelected = m.menuIds[m.focusedIndex]
        return true
    end if

    return false
end function
