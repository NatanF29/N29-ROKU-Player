' ====================================================================
' components/MovieDetails.brs
' Controle de foco, exibição de sinopse e disparo de reprodução
' ====================================================================

sub init()
    m.posterImage     = m.top.findNode("posterImage")
    m.movieTitle      = m.top.findNode("movieTitle")
    m.movieDescription= m.top.findNode("movieDescription")
    m.genreBadgeText  = m.top.findNode("genreBadgeText")
    m.ratingBadgeText = m.top.findNode("ratingBadgeText")

    m.btnPlayBg       = m.top.findNode("btnPlayBg")
    m.btnPlayText     = m.top.findNode("btnPlayText")
    m.btnCloseBg      = m.top.findNode("btnCloseBg")
    m.btnCloseText    = m.top.findNode("btnCloseText")

    ' 0 = Assistir Agora (Play), 1 = Fechar
    m.buttonFocus = 0
    updateButtonFocusVisuals()
end sub

sub onMovieDataChange()
    movie = m.top.movieData
    if movie = invalid then return

    m.movieTitle.text = movie.title

    if movie.description <> invalid and movie.description <> ""
        m.movieDescription.text = movie.description
    else
        m.movieDescription.text = "Gênero: " + movie.title + ". Aproveite este título em alta definição direto no seu N29 IPTV Player."
    end if

    if movie.HDPosterUrl <> invalid and movie.HDPosterUrl <> ""
        m.posterImage.uri = movie.HDPosterUrl
    end if

    if movie.rating <> invalid and movie.rating <> ""
        m.ratingBadgeText.text = "★ " + movie.rating
    else
        m.ratingBadgeText.text = "FHD"
    end if

    ' Foco default no botão Assistir Agora
    m.buttonFocus = 0
    updateButtonFocusVisuals()
end sub

sub updateButtonFocusVisuals()
    if m.buttonFocus = 0
        m.btnPlayBg.color = &h6961FFFF ' Roxo brilhante / foco
        m.btnPlayText.color = &hFFFFFFFF
        m.btnCloseBg.color = &h262833FF
        m.btnCloseText.color = &h94A3B8FF
    else
        m.btnPlayBg.color = &h5248E2FF
        m.btnPlayText.color = &hE2E8F0FF
        m.btnCloseBg.color = &h3F4354FF ' Destaque no fechar
        m.btnCloseText.color = &hFFFFFFFF
    end if
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    handled = false

    if key = "right"
        if m.buttonFocus = 0
            m.buttonFocus = 1
            updateButtonFocusVisuals()
            handled = true
        end if
    else if key = "left"
        if m.buttonFocus = 1
            m.buttonFocus = 0
            updateButtonFocusVisuals()
            handled = true
        end if
    else if key = "OK"
        if m.buttonFocus = 0
            ' Dispara evento para iniciar player
            m.top.playRequested = m.top.movieData
        else
            ' Fecha modal
            m.top.closeRequested = true
        end if
        handled = true
    else if key = "back"
        ' Pressionar Back fecha o modal e devolve o foco ao PosterGrid
        m.top.closeRequested = true
        handled = true
    end if

    return handled
end function
