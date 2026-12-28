' ====================================================================
' components/DataLoaderTask.brs
' Lazy-loading, Parser Robusto de M3U e API Xtream
' ====================================================================

sub init()
    m.top.functionName = "executeTask"
end sub

sub executeTask()
    action = m.top.action
    if action = invalid or action = ""
        action = "init_or_cache"
    end if

    ' 1. Obter credenciais
    auth = m.top.authConfig
    if auth = invalid or auth.type = invalid
        auth = readCredentialsFromRegistry()
    end if

    if auth.type = invalid or (auth.serverUrl = "" and auth.m3uUrl = "")
        m.top.error = "Credenciais não configuradas."
        return
    end if

    if action = "init_or_cache"
        handleInitOrCache(auth)
    else if action = "parse_live"
        handleParseLive(auth)
    else if action = "parse_movies"
        handleParseMovies(auth)
    else if action = "parse_series"
        handleParseSeries(auth)
    else if action = "get_series_info"
        handleGetSeriesInfo(auth)
    end if
end sub

' ====================================================================
' ROTINAS DE CARREGAMENTO SOB DEMANDA (LAZY LOADING)
' ====================================================================

sub handleInitOrCache(auth as Object)
    m.top.progress = 20
    m.top.statusMessage = "Conectando ao provedor..."

    if auth.type = "xtream"
        base = sanitizeUrl(auth.serverUrl)
        authUrl = base + "/player_api.php?username=" + auth.username + "&password=" + auth.password
        authJsonStr = httpGetString(authUrl)
        if authJsonStr = ""
            m.top.error = "Não foi possível conectar ao servidor Xtream."
            return
        end if
        authObj = ParseJson(authJsonStr)
        if authObj = invalid or authObj.user_info = invalid or authObj.user_info.auth = 0
            m.top.error = "Usuário ou senha inválidos no servidor."
            return
        end if
    else
        ' M3U: Baixar e salvar em tmp:/playlist.m3u se não existir ou se solicitado
        m.top.statusMessage = "Baixando lista de canais..."
        m.top.progress = 30
        success = downloadM3uToCache(auth.m3uUrl)
        if not success
            m.top.error = "Falha ao baixar lista M3U."
            return
        end if
    end if

    m.top.progress = 100
    m.top.statusMessage = "Conectado!"
    m.top.loadFinished = true
end sub

sub handleParseLive(auth as Object)
    m.top.progress = 20
    m.top.statusMessage = "Carregando Canais ao Vivo..."

    liveRoot = CreateObject("roSGNode", "ContentNode")

    ' Injeta Favoritos como primeira seção se existirem
    sec = CreateObject("roRegistrySection", "N29Favorites")
    favKeys = sec.GetKeyList()
    if favKeys <> invalid and favKeys.Count() > 0
        favNode = liveRoot.CreateChild("ContentNode")
        favNode.title = "★ FAVORITOS"
        favNode.contentType = "SECTION"

        for each key in favKeys
            val = sec.Read(key)
            parts = val.Split("|||")
            if parts.Count() >= 2
                chNode = favNode.CreateChild("ContentNode")
                chNode.title = parts[0]
                chNode.url = parts[1]
                if parts.Count() > 2 then chNode.HDPosterUrl = parts[2]
                if parts.Count() > 3 then chNode.streamFormat = parts[3]
                chNode.contentType = "LIVE"
            end if
        end for
    end if

    if auth.type = "xtream"
        base = sanitizeUrl(auth.serverUrl)
        fetchXtreamSection(base, auth.username, auth.password, "get_live_categories", "get_live_streams", liveRoot, "live")
    else
        ensureM3uCached(auth.m3uUrl)
        parseM3uForType("live", liveRoot)
    end if

    if liveRoot.getChildCount() = 0
        m.top.error = "Nenhum canal encontrado na lista."
        return
    end if

    m.top.liveCategories = liveRoot
    m.top.progress = 100
    m.top.statusMessage = "Canais carregados!"
    m.top.loadFinished = true
end sub

sub handleParseMovies(auth as Object)
    m.top.progress = 20
    m.top.statusMessage = "Carregando Catálogo de Filmes..."

    movieRoot = CreateObject("roSGNode", "ContentNode")

    if auth.type = "xtream"
        base = sanitizeUrl(auth.serverUrl)
        fetchXtreamSection(base, auth.username, auth.password, "get_vod_categories", "get_vod_streams", movieRoot, "movie")
    else
        ensureM3uCached(auth.m3uUrl)
        parseM3uForType("movie", movieRoot)
    end if

    if movieRoot.getChildCount() = 0
        m.top.error = "Nenhum filme encontrado na lista."
        return
    end if

    m.top.movieCategories = movieRoot
    m.top.progress = 100
    m.top.statusMessage = "Filmes carregados!"
    m.top.loadFinished = true
end sub

sub handleParseSeries(auth as Object)
    m.top.progress = 20
    m.top.statusMessage = "Carregando Catálogo de Séries..."

    seriesRoot = CreateObject("roSGNode", "ContentNode")

    if auth.type = "xtream"
        base = sanitizeUrl(auth.serverUrl)
        fetchXtreamSection(base, auth.username, auth.password, "get_series_categories", "get_series", seriesRoot, "series")
    else
        ensureM3uCached(auth.m3uUrl)
        parseM3uForType("series", seriesRoot)
    end if

    if seriesRoot.getChildCount() = 0
        m.top.error = "Nenhuma série encontrada na lista."
        return
    end if

    m.top.seriesCategories = seriesRoot
    m.top.progress = 100
    m.top.statusMessage = "Séries carregadas!"
    m.top.loadFinished = true
end sub

sub ensureM3uCached(m3uUrl as String)
    cachePath = "tmp:/playlist.m3u"
    testContent = ReadAsciiFile(cachePath)
    if testContent = ""
        m.top.statusMessage = "Baixando lista de canais..."
        downloadM3uToCache(m3uUrl)
    end if
end sub

sub handleGetSeriesInfo(auth as Object)
    sId = m.top.seriesId
    if sId = invalid or sId = "" then return

    seasonsRoot = CreateObject("roSGNode", "ContentNode")

    if auth.type = "xtream"
        base = sanitizeUrl(auth.serverUrl)
        u = auth.username
        p = auth.password
        infoUrl = base + "/player_api.php?username=" + u + "&password=" + p + "&action=get_series_info&series_id=" + sId
        jsonStr = httpGetString(infoUrl)
        if jsonStr <> ""
            infoObj = ParseJson(jsonStr)
            if infoObj <> invalid and infoObj.episodes <> invalid
                ' infoObj.episodes é um mapa associativo: {"1": [ep1, ep2], "2": [ep1, ep2]}
                episodesMap = infoObj.episodes
                for each sNum in episodesMap
                    epList = episodesMap[sNum]
                    if type(epList) = "roArray"
                        sNode = seasonsRoot.CreateChild("ContentNode")
                        sNode.title = "Temporada " + sNum.ToStr()
                        for each ep in epList
                            epNode = sNode.CreateChild("ContentNode")
                            epTitle = "E" + ep.episode_num.ToStr() + " - " + ep.title
                            epNode.title = epTitle
                            ext = "mp4"
                            if ep.container_extension <> invalid and ep.container_extension <> ""
                                ext = ep.container_extension
                            end if
                            epNode.url = base + "/series/" + u + "/" + p + "/" + ep.id.ToStr() + "." + ext
                            epNode.streamFormat = ext
                        end for
                    end if
                end for
            end if
        end if
    end if

    ' Fallback se for M3U ou lista simples
    if seasonsRoot.getChildCount() = 0
        sNode = seasonsRoot.CreateChild("ContentNode")
        sNode.title = "Temporada 1"
        epNode = sNode.CreateChild("ContentNode")
        epNode.title = "Episódio 1"
        epNode.url = ""
        epNode.streamFormat = "mp4"
    end if

    m.top.seriesInfoResult = seasonsRoot
    m.top.loadFinished = true
end sub

' ====================================================================
' PERSISTÊNCIA: roRegistry
' ====================================================================
function readCredentialsFromRegistry() as Object
    sec = CreateObject("roRegistrySection", "N29Auth")
    auth = {
        type: "xtream",
        serverUrl: "",
        username: "",
        password: "",
        m3uUrl: ""
    }
    if sec.Exists("loginType") then auth.type = sec.Read("loginType")
    if sec.Exists("serverUrl") then auth.serverUrl = sec.Read("serverUrl")
    if sec.Exists("username")  then auth.username = sec.Read("username")
    if sec.Exists("password")  then auth.password = sec.Read("password")
    if sec.Exists("m3uUrl")    then auth.m3uUrl = sec.Read("m3uUrl")
    return auth
end function

' ====================================================================
' HTTP TRANSFER
' ====================================================================
function createHttpTransfer(url as String) as Object
    xfer = CreateObject("roUrlTransfer")
    xfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    xfer.InitClientCertificates()
    xfer.RetainBodyOnError(true)
    xfer.SetUrl(url)
    xfer.AddHeader("User-Agent", "N29-IPTV-Player/2.0 (RokuOS)")
    return xfer
end function

function httpGetString(url as String) as String
    xfer = createHttpTransfer(url)
    port = CreateObject("roMessagePort")
    xfer.SetPort(port)
    if not xfer.AsyncGetToString() then return ""

    msg = wait(30000, port)
    if type(msg) = "roUrlEvent"
        if msg.GetResponseCode() >= 200 and msg.GetResponseCode() < 300
            return msg.GetString()
        end if
    else
        xfer.AsyncCancel()
    end if
    return ""
end function

function downloadM3uToCache(url as String) as Boolean
    xfer = createHttpTransfer(url)
    port = CreateObject("roMessagePort")
    xfer.SetPort(port)

    cachePath = "tmp:/playlist.m3u"
    if not xfer.AsyncGetToFile(cachePath)
        return false
    end if

    msg = wait(45000, port)
    if type(msg) = "roUrlEvent"
        if msg.GetResponseCode() >= 200 and msg.GetResponseCode() < 300
            return true
        end if
    else
        xfer.AsyncCancel()
    end if
    return false
end function

' ====================================================================
' XTREAM PIPELINE
' ====================================================================
sub fetchXtreamSection(base as String, u as String, p as String, catAction as String, streamAction as String, targetRoot as Object, contentType as String)
    catUrl = base + "/player_api.php?username=" + u + "&password=" + p + "&action=" + catAction
    catJsonStr = httpGetString(catUrl)
    if catJsonStr = "" then return
    catList = ParseJson(catJsonStr)
    if catList = invalid or type(catList) <> "roArray" then return

    catNodeMap = {}
    for each cat in catList
        cNode = targetRoot.CreateChild("ContentNode")
        cNode.id = cat.category_id
        cNode.title = cat.category_name
        cNode.contentType = "SECTION"
        catNodeMap[cat.category_id] = cNode
    end for

    streamsUrl = base + "/player_api.php?username=" + u + "&password=" + p + "&action=" + streamAction
    streamsJsonStr = httpGetString(streamsUrl)
    if streamsJsonStr = "" then return
    streamsList = ParseJson(streamsJsonStr)
    if streamsList = invalid or type(streamsList) <> "roArray" then return

    for each item in streamsList
        catId = item.category_id
        targetCatNode = catNodeMap[catId]

        if targetCatNode <> invalid
            itemNode = targetCatNode.CreateChild("ContentNode")

            if contentType = "live"
                itemNode.id = item.stream_id.ToStr()
                itemNode.title = item.name
                itemNode.HDPosterUrl = item.stream_icon
                itemNode.contentType = "LIVE"
                itemNode.url = base + "/live/" + u + "/" + p + "/" + item.stream_id.ToStr() + ".m3u8"
                itemNode.streamFormat = "hls"
                itemNode.epgChannelId = item.epg_channel_id

            else if contentType = "movie"
                itemNode.id = item.stream_id.ToStr()
                itemNode.title = item.name
                itemNode.HDPosterUrl = item.stream_icon
                itemNode.contentType = "MOVIE"
                ext = "mp4"
                if item.container_extension <> invalid and item.container_extension <> ""
                    ext = item.container_extension
                end if
                itemNode.url = base + "/movie/" + u + "/" + p + "/" + item.stream_id.ToStr() + "." + ext
                itemNode.streamFormat = ext
                if item.rating <> invalid then itemNode.rating = item.rating.ToStr()

            else if contentType = "series"
                itemNode.id = item.series_id.ToStr()
                itemNode.title = item.name
                itemNode.HDPosterUrl = item.cover
                itemNode.contentType = "SERIES"
                if item.plot <> invalid then itemNode.description = item.plot
                if item.rating <> invalid then itemNode.rating = item.rating.ToStr()
            end if
        end if
    end for
end sub

' ====================================================================
' PARSER M3U RIGOROSO (Regex e String Matching para group-title e title)
' ====================================================================
sub parseM3uForType(filterType as String, targetRoot as Object)
    cachePath = "tmp:/playlist.m3u"
    m3uContent = ReadAsciiFile(cachePath)
    if m3uContent = "" then return

    lines = m3uContent.Split(chr(10))
    totalLines = lines.Count()
    categoryMap = {}

    currentExtInf = invalid

    for i = 0 to totalLines - 1
        line = lines[i].Trim()

        if line.Left(7) = "#EXTINF"
            currentExtInf = parseExtInfStrict(line)
        else if line <> "" and line.Left(1) <> "#" and currentExtInf <> invalid
            currentExtInf.url = line

            ' Identifica o tipo do item
            itemType = classifyM3uItemType(currentExtInf)

            if itemType = filterType
                groupName = currentExtInf.groupTitle
                catNode = categoryMap[groupName]
                if catNode = invalid
                    catNode = targetRoot.CreateChild("ContentNode")
                    catNode.title = groupName
                    catNode.contentType = "SECTION"
                    categoryMap[groupName] = catNode
                end if

                channelNode = catNode.CreateChild("ContentNode")
                channelNode.title = currentExtInf.title
                channelNode.HDPosterUrl = currentExtInf.logo
                channelNode.url = currentExtInf.url
                channelNode.epgChannelId = currentExtInf.epgId
                channelNode.contentType = UCase(filterType)
                channelNode.streamFormat = detectStreamFormat(currentExtInf.url)
            end if

            currentExtInf = invalid
        end if

        if i mod 6000 = 0 and totalLines > 0
            m.top.progress = 20 + Int((i / totalLines) * 75)
        end if
    end for
end sub

function parseExtInfStrict(line as String) as Object
    item = {
        title: "",
        groupTitle: "CANAIS GERAIS",
        logo: "",
        epgId: "",
        url: ""
    }

    ' 1. O NOME DO CANAL é SEMPRE tudo após a última vírgula da linha #EXTINF
    lastComma = -1
    lineLen = Len(line)
    for pIdx = lineLen to 1 step -1
        if line.Mid(pIdx, 1) = ","
            lastComma = pIdx
            exit for
        end if
    end for

    if lastComma > 0 and lastComma < lineLen
        item.title = line.Mid(lastComma + 1).Trim()
    else
        item.title = line.Trim()
    end if

    ' 2. Extrai estritamente group-title="..."
    gt = extractAttributeValue(line, "group-title")
    if gt <> ""
        item.groupTitle = gt.Trim()
    end if

    ' 3. Extrai tvg-logo="..."
    logo = extractAttributeValue(line, "tvg-logo")
    if logo <> "" then item.logo = logo.Trim()

    ' 4. Extrai tvg-id="..."
    epg = extractAttributeValue(line, "tvg-id")
    if epg <> "" then item.epgId = epg.Trim()

    if item.title = ""
        tvgName = extractAttributeValue(line, "tvg-name")
        if tvgName <> ""
            item.title = tvgName.Trim()
        else
            item.title = "Canal sem Nome"
        end if
    end if

    return item
end function

function extractAttributeValue(sourceStr as String, attrName as String) as String
    needle = attrName + "=" + chr(34)
    startPos = sourceStr.Instr(needle)
    if startPos > 0
        startIdx = startPos + Len(needle)
        endIdx = sourceStr.Instr(startIdx, chr(34))
        if endIdx > 0
            return sourceStr.Mid(startIdx, endIdx - startIdx)
        end if
    end if

    needle = attrName + "="
    startPos = sourceStr.Instr(needle)
    if startPos > 0
        startIdx = startPos + Len(needle)
        endIdx = sourceStr.Instr(startIdx, " ")
        if endIdx <= 0 then endIdx = sourceStr.Instr(startIdx, ",")
        if endIdx > 0
            return sourceStr.Mid(startIdx, endIdx - startIdx)
        else
            return sourceStr.Mid(startIdx)
        end if
    end if

    return ""
end function

function classifyM3uItemType(item as Object) as String
    g = LCase(item.groupTitle)
    u = LCase(item.url)

    if g.Instr("filme") > 0 or g.Instr("movie") > 0 or g.Instr("vod") > 0 or u.Instr("/movie/") > 0 or u.Right(4) = ".mp4" or u.Right(4) = ".mkv" or u.Right(4) = ".avi"
        return "movie"
    else if g.Instr("série") > 0 or g.Instr("serie") > 0 or g.Instr("series") > 0 or u.Instr("/series/") > 0
        return "series"
    end if

    return "live"
end function

function detectStreamFormat(url as String) as String
    u = LCase(url)
    if u.Instr(".m3u8") > 0 or u.Instr("/live/") > 0
        return "hls"
    else if u.Instr(".mp4") > 0
        return "mp4"
    else if u.Instr(".mkv") > 0
        return "mkv"
    else if u.Instr(".ts") > 0
        return "ts"
    end if
    return "hls"
end function

function sanitizeUrl(url as String) as String
    cleaned = url.Trim()
    if cleaned.Right(1) = "/"
        cleaned = cleaned.Left(Len(cleaned) - 1)
    end if
    return cleaned
end function
