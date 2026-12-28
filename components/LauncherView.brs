' ====================================================================
' components/LauncherView.brs
' Menu Launcher Principal
' ====================================================================

sub init()
    m.launcherList = m.top.findNode("launcherList")
    m.launcherList.observeField("itemSelected", "onItemSelected")

    buildMenuItems()
end sub

sub onTakeFocusChange()
    if m.top.takeFocus = true and m.launcherList <> invalid
        m.launcherList.setFocus(true)
    end if
end sub

sub buildMenuItems()
    content = CreateObject("roSGNode", "ContentNode")

    item1 = content.CreateChild("ContentNode")
    item1.title = "TV ao vivo"
    item1.id = "live"

    item2 = content.CreateChild("ContentNode")
    item2.title = "Filmes"
    item2.id = "movies"

    item3 = content.CreateChild("ContentNode")
    item3.title = "Séries"
    item3.id = "series"

    item4 = content.CreateChild("ContentNode")
    item4.title = "Configurações"
    item4.id = "settings"

    m.launcherList.content = content
    m.launcherList.jumpToItem = 0
    m.launcherList.setFocus(true)
end sub

sub onItemSelected()
    idx = m.launcherList.itemSelected
    if m.launcherList.content <> invalid and idx >= 0 and idx < m.launcherList.content.getChildCount()
        selectedItem = m.launcherList.content.getChild(idx)
        m.top.menuSelected = selectedItem.id
    end if
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    ' Só retoma o foco na lista se o próprio Launcher estiver visível
    if m.top.visible = true and m.launcherList <> invalid and not m.launcherList.hasFocus()
        m.launcherList.setFocus(true)
    end if
    return false
end function
