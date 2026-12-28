' ====================================================================
' source/main.brs
' Ponto de entrada da aplicação Roku OS (N29 IPTV)
' ====================================================================

sub Main(args as Dynamic)
    ' Cria a tela principal do SceneGraph em resolução FHD (1920x1080)
    screen = CreateObject("roSGScreen")
    m.port = CreateObject("roMessagePort")
    screen.SetMessagePort(m.port)

    ' Cria a MainScene definida em components/MainScene.xml
    scene = screen.CreateScene("MainScene")
    screen.Show()

    ' Passa argumentos de deep-linking se houver
    if args <> invalid and args.contentId <> invalid
        scene.launchArgs = args
    end if

    ' Loop de eventos da aplicação
    while true
        msg = wait(0, m.port)
        msgType = type(msg)

        if msgType = "roSGScreenEvent"
            if msg.isScreenClosed()
                exit while
            end if
        end if
    end while
end sub
