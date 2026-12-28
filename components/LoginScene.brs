' ====================================================================
' components/LoginScene.brs
' Lógica de tela de login com suporte a roRegistry e controle de foco TV
' ====================================================================

sub init()
    m.bgOverlay        = m.top.findNode("bgOverlay")
    m.modalCard        = m.top.findNode("modalCard")

    ' Tabs
    m.tabXtreamGroup   = m.top.findNode("tabXtreamGroup")
    m.tabXtreamBg      = m.top.findNode("tabXtreamBg")
    m.tabXtreamText    = m.top.findNode("tabXtreamText")
    m.tabM3uGroup      = m.top.findNode("tabM3uGroup")
    m.tabM3uBg         = m.top.findNode("tabM3uBg")
    m.tabM3uText       = m.top.findNode("tabM3uText")

    ' Forms
    m.formXtream       = m.top.findNode("formXtream")
    m.formM3u          = m.top.findNode("formM3u")

    ' Inputs Xtream
    m.inputServerBg    = m.top.findNode("inputServerBg")
    m.inputServerText  = m.top.findNode("inputServerText")
    m.inputUserBg      = m.top.findNode("inputUserBg")
    m.inputUserText    = m.top.findNode("inputUserText")
    m.inputPassBg      = m.top.findNode("inputPassBg")
    m.inputPassText    = m.top.findNode("inputPassText")

    ' Inputs M3U
    m.inputM3uBg       = m.top.findNode("inputM3uBg")
    m.inputM3uText     = m.top.findNode("inputM3uText")

    ' Submit & Status
    m.btnSubmitBg      = m.top.findNode("btnSubmitBg")
    m.lblStatus        = m.top.findNode("lblStatus")

    ' Cores do Design System (UX Dark / Purple N29)
    m.COLOR_NORMAL_BG   = &h21232BFF
    m.COLOR_FOCUSED_BG  = &h6366F1FF ' Roxo vibrante de foco alto contraste
    m.COLOR_ACCENT      = &h5248E2FF
    m.COLOR_ACCENT_FOC  = &h4ADE80FF ' Verde brilhante em foco
    m.COLOR_TAB_ACTIVE  = &h282A33FF
    m.COLOR_TAB_INACT   = &h16171DFF

    ' Estado interno
    m.loginType = "xtream" ' "xtream" ou "m3u"
    m.serverUrl = ""
    m.username  = ""
    m.password  = ""
    m.m3uUrl    = ""

    ' Ordem de Foco:
    ' Xtream: 0 = TabXtream, 1 = TabM3u, 2 = Server, 3 = User, 4 = Pass, 5 = Submit
    ' M3U:    0 = TabXtream, 1 = TabM3u, 2 = M3U URL, 3 = Submit
    m.focusIndex = 2 ' Inicia com foco no primeiro campo de texto

    ' Carregar dados salvos do roRegistry se existirem
    loadCredentialsFromRegistry()

    updateFocusVisuals()
end sub

sub onActivateChange()
    if m.top.activate = true
        loadCredentialsFromRegistry()
        m.focusIndex = 2
        updateFocusVisuals()
        m.top.setFocus(true)
    end if
end sub

' ====================================================================
' PERSISTÊNCIA: roRegistry
' ====================================================================

sub loadCredentialsFromRegistry()
    sec = CreateObject("roRegistrySection", "N29Auth")
    if sec.Exists("loginType")
        m.loginType = sec.Read("loginType")
    end if

    if sec.Exists("serverUrl")
        m.serverUrl = sec.Read("serverUrl")
    end if

    if sec.Exists("username")
        m.username = sec.Read("username")
    end if

    if sec.Exists("password")
        m.password = sec.Read("password")
    end if

    if sec.Exists("m3uUrl")
        m.m3uUrl = sec.Read("m3uUrl")
    end if

    ' Atualiza labels da UI
    refreshInputLabels()

    ' Alterna aba visualmente
    setLoginType(m.loginType)
end sub

sub saveCredentialsToRegistry()
    sec = CreateObject("roRegistrySection", "N29Auth")
    sec.Write("loginType", m.loginType)
    sec.Write("serverUrl", m.serverUrl)
    sec.Write("username", m.username)
    sec.Write("password", m.password)
    sec.Write("m3uUrl", m.m3uUrl)
    sec.Flush()
end sub

sub refreshInputLabels()
    if m.serverUrl <> ""
        m.inputServerText.text = m.serverUrl
    else
        m.inputServerText.text = "Ex: http://servidor.xyz:80"
    end if

    if m.username <> ""
        m.inputUserText.text = m.username
    else
        m.inputUserText.text = "Usuário"
    end if

    if m.password <> ""
        m.inputPassText.text = String(Len(m.password), "•")
    else
        m.inputPassText.text = "Senha"
    end if

    if m.m3uUrl <> ""
        m.inputM3uText.text = m.m3uUrl
    else
        m.inputM3uText.text = "http://exemplo.com/lista.m3u"
    end if
end sub

sub setLoginType(newType as String)
    m.loginType = newType
    if m.loginType = "xtream"
        m.formXtream.visible = true
        m.formM3u.visible = false
        m.tabXtreamBg.color = m.COLOR_TAB_ACTIVE
        m.tabXtreamText.color = &hFFFFFFFF
        m.tabM3uBg.color = m.COLOR_TAB_INACT
        m.tabM3uText.color = &h8E929BFF
    else
        m.formXtream.visible = false
        m.formM3u.visible = true
        m.tabXtreamBg.color = m.COLOR_TAB_INACT
        m.tabXtreamText.color = &h8E929BFF
        m.tabM3uBg.color = m.COLOR_TAB_ACTIVE
        m.tabM3uText.color = &hFFFFFFFF
    end if
end sub

' ====================================================================
' GERENCIAMENTO DE FOCO E NAVEGAÇÃO POR CONTROLE REMOTO
' ====================================================================

sub updateFocusVisuals()
    ' Reseta todas as cores de fundo dos inputs
    m.inputServerBg.color = m.COLOR_NORMAL_BG
    m.inputUserBg.color   = m.COLOR_NORMAL_BG
    m.inputPassBg.color   = m.COLOR_NORMAL_BG
    m.inputM3uBg.color    = m.COLOR_NORMAL_BG
    m.btnSubmitBg.color   = m.COLOR_ACCENT

    if m.loginType = "xtream"
        if m.focusIndex = 0
            m.tabXtreamBg.color = m.COLOR_FOCUSED_BG
        else if m.focusIndex = 1
            m.tabM3uBg.color = m.COLOR_FOCUSED_BG
        else if m.focusIndex = 2
            m.inputServerBg.color = m.COLOR_FOCUSED_BG
        else if m.focusIndex = 3
            m.inputUserBg.color = m.COLOR_FOCUSED_BG
        else if m.focusIndex = 4
            m.inputPassBg.color = m.COLOR_FOCUSED_BG
        else if m.focusIndex = 5
            m.btnSubmitBg.color = m.COLOR_ACCENT_FOC
        end if
    else
        ' Modo M3U
        if m.focusIndex = 0
            m.tabXtreamBg.color = m.COLOR_FOCUSED_BG
        else if m.focusIndex = 1
            m.tabM3uBg.color = m.COLOR_FOCUSED_BG
        else if m.focusIndex = 2
            m.inputM3uBg.color = m.COLOR_FOCUSED_BG
        else if m.focusIndex = 3
            m.btnSubmitBg.color = m.COLOR_ACCENT_FOC
        end if
    end if
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    handled = false

    if key = "down"
        if m.loginType = "xtream"
            if m.focusIndex = 0 or m.focusIndex = 1
                m.focusIndex = 2 ' Vai para Server
            else if m.focusIndex = 2
                m.focusIndex = 3 ' Vai para User
            else if m.focusIndex = 3 or m.focusIndex = 4
                m.focusIndex = 5 ' Vai para Submit
            end if
        else
            ' Modo M3U
            if m.focusIndex = 0 or m.focusIndex = 1
                m.focusIndex = 2 ' Vai para M3U URL
            else if m.focusIndex = 2
                m.focusIndex = 3 ' Vai para Submit
            end if
        end if
        updateFocusVisuals()
        return true

    else if key = "up"
        if m.loginType = "xtream"
            if m.focusIndex = 5
                m.focusIndex = 3 ' Volta para User
            else if m.focusIndex = 3 or m.focusIndex = 4
                m.focusIndex = 2 ' Volta para Server
            else if m.focusIndex = 2
                m.focusIndex = 0 ' Volta para Tab Xtream
            end if
        else
            if m.focusIndex = 3
                m.focusIndex = 2
            else if m.focusIndex = 2
                m.focusIndex = 1
            end if
        end if
        updateFocusVisuals()
        return true

    else if key = "right"
        if m.focusIndex = 0
            m.focusIndex = 1
            setLoginType("m3u")
            updateFocusVisuals()
            return true
        else if m.loginType = "xtream" and m.focusIndex = 3
            m.focusIndex = 4 ' De User para Pass
            updateFocusVisuals()
            return true
        end if

    else if key = "left"
        if m.focusIndex = 1
            m.focusIndex = 0
            setLoginType("xtream")
            updateFocusVisuals()
            return true
        else if m.loginType = "xtream" and m.focusIndex = 4
            m.focusIndex = 3 ' De Pass para User
            updateFocusVisuals()
            return true
        end if

    else if key = "OK"
        handleOkPress()
        return true

    else if key = "back"
        ' Retorna ao Launcher
        m.top.requestBack = true
        return true
    end if

    return false
end function

' ====================================================================
' AÇÃO DE CLIQUE / TECLADO
' ====================================================================

sub handleOkPress()
    if m.focusIndex = 0
        setLoginType("xtream")
    else if m.focusIndex = 1
        setLoginType("m3u")
    else if m.loginType = "xtream" and m.focusIndex = 2
        openKeyboardDialog("URL do Servidor", m.serverUrl, "serverUrl")
    else if m.loginType = "xtream" and m.focusIndex = 3
        openKeyboardDialog("Usuário", m.username, "username")
    else if m.loginType = "xtream" and m.focusIndex = 4
        openKeyboardDialog("Senha", m.password, "password")
    else if m.loginType = "m3u" and m.focusIndex = 2
        openKeyboardDialog("URL M3U", m.m3uUrl, "m3uUrl")
    else if (m.loginType = "xtream" and m.focusIndex = 5) or (m.loginType = "m3u" and m.focusIndex = 3)
        onSubmitCredentials()
    end if
end sub

sub openKeyboardDialog(title as String, currentText as String, targetField as String)
    dialog = CreateObject("roSGNode", "StandardKeyboardDialog")
    dialog.title = title
    dialog.text = currentText
    dialog.buttons = ["OK", "Cancelar"]
    m.currentEditingField = targetField

    dialog.observeField("buttonSelected", "onKeyboardDialogButton")
    dialog.observeField("wasClosed", "onKeyboardDialogClosed")

    m.top.getScene().dialog = dialog
end sub

sub onKeyboardDialogButton(event as Object)
    dialog = event.getRoSGNode()
    buttonIndex = event.getData()

    if buttonIndex = 0 ' OK
        textEntered = dialog.text
        if m.currentEditingField = "serverUrl"
            m.serverUrl = textEntered
        else if m.currentEditingField = "username"
            m.username = textEntered
        else if m.currentEditingField = "password"
            m.password = textEntered
        else if m.currentEditingField = "m3uUrl"
            m.m3uUrl = textEntered
        end if
        refreshInputLabels()
    end if

    dialog.close = true
end sub

sub onKeyboardDialogClosed()
    m.top.setFocus(true)
end sub

sub onSubmitCredentials()
    ' Validação básica
    if m.loginType = "xtream"
        if m.serverUrl = "" or m.username = "" or m.password = ""
            m.lblStatus.text = "Preencha URL, usuário e senha."
            return
        end if
    else
        if m.m3uUrl = ""
            m.lblStatus.text = "Informe a URL da lista M3U."
            return
        end if
    end if

    m.lblStatus.color = &h34D399FF ' Verde sucesso
    m.lblStatus.text = "Salvando credenciais..."

    ' Salva no roRegistry
    saveCredentialsToRegistry()

    ' Emite evento para a MainScene orquestrar o download assíncrono via Task
    authData = {
        type: m.loginType,
        serverUrl: m.serverUrl,
        username: m.username,
        password: m.password,
        m3uUrl: m.m3uUrl
    }
    m.top.loginSuccess = authData
end sub
