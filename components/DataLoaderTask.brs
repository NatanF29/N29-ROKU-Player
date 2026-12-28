' ====================================================================
' components/DataLoaderTask.brs
' Lazy-loading híbrido (Xtream & M3U), indexação em TSV e busca rápida
' ====================================================================

sub init()
    m.top.functionName = "executeTask"
end sub

sub executeTask()
    action = m.top.action
    if action = invalid or action = ""
        action = "init_or_cache"
    end if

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
    else if action = "load_categories"
        handleLoadCategories(auth)
    else if action = "load_category_items"
        handleLoadCategoryItems(auth)
    else if action = "search_category_step"
        handleSearchCategoryStep(auth)
    else if action = "get_series_info"
        handleGetSeriesInfo(auth)
    end if
end sub

' ====================================================================
' INICIALIZAÇÃO / DOWNLOAD CACHE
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
        m.top.statusMessage = "Baixando lista de mídia..."
        m.top.progress = 30
        ' Limpa índices antigos ao trocar de lista
        DeleteFile("tmp:/m3u_indexed.flag")
        clearXtreamCategoryCache()
        success = downloadM3uToCache(auth.m3uUrl)
        if not success
            m.top.error = "Falha ao baixar lista M3U."
            return
        end if
    end if

    if auth.type = "xtream"
        clearXtreamCategoryCache()
    end if

    m.top.progress = 100
    m.top.statusMessage = "Conectado!"
    m.top.loadFinished = true
end sub

' ====================================================================
' LIVE TV (Carrega categorias + canais)
' ====================================================================

sub handleParseLive(auth as Object)
    m.top.progress = 15
    m.top.statusMessage = "Carregando Canais ao Vivo..."

    liveRoot = CreateObject("roSGNode", "ContentNode")

    if auth.type = "xtream"
        base = sanitizeUrl(auth.serverUrl)
        fetchXtreamSection(base, auth.username, auth.password, "get_live_categories", "get_live_streams", liveRoot, "live")
    else
        ensureM3uIndexed(auth.m3uUrl)
        loadIndexedM3uLiveTree(liveRoot)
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

' ====================================================================
' LAZY LOADING HÍBRIDO: FILMES & SÉRIES (Etapa 1: Categorias + 1ª Aba)
' ====================================================================

sub handleLoadCategories(auth as Object)
    mediaType = m.top.mediaType
    if mediaType = invalid or mediaType = "" then mediaType = "movie"

    m.top.progress = 20
    if mediaType = "series"
        m.top.statusMessage = "Carregando categorias de séries..."
    else
        m.top.statusMessage = "Carregando categorias de filmes..."
    end if

    catsMeta = CreateObject("roSGNode", "ContentNode")
    firstItems = CreateObject("roSGNode", "ContentNode")

    if auth.type = "xtream"
        base = sanitizeUrl(auth.serverUrl)
        u = auth.username
        p = auth.password
        catAction = "get_vod_categories"
        if mediaType = "series" then catAction = "get_series_categories"

        catUrl = base + "/player_api.php?username=" + u + "&password=" + p + "&action=" + catAction
        catJsonStr = httpGetString(catUrl)
        if catJsonStr = ""
            m.top.error = "Não foi possível obter as categorias."
            return
        end if

        catList = ParseJson(catJsonStr)
        if catList = invalid or type(catList) <> "roArray" or catList.Count() = 0
            m.top.error = "Nenhuma categoria encontrada."
            return
        end if

        for i = 0 to catList.Count() - 1
            cat = catList[i]
            cNode = catsMeta.CreateChild("ContentNode")
            cNode.id = cat.category_id.ToStr()
            cNode.title = cat.category_name
            cNode.contentType = "SECTION"
        end for

        ' Carrega imediatamente apenas os itens da 1ª categoria
        m.top.progress = 65
        m.top.statusMessage = "Abrindo catálogo..."
        firstCatId = catsMeta.getChild(0).id
        fetchXtreamCategoryItems(base, u, p, mediaType, firstCatId, firstItems)
    else
        ' M3U: Indexa 1x para arquivos TSV leves por categoria e lê apenas a categoria 0
        ensureM3uIndexed(auth.m3uUrl)
        loadM3uCategoryHeaders(mediaType, catsMeta)
        if catsMeta.getChildCount() = 0
            m.top.error = "Nenhum título encontrado nesta categoria."
            return
        end if
        m.top.progress = 75
        m.top.statusMessage = "Abrindo catálogo..."
        loadM3uCategoryItemsFromCache(mediaType, 0, firstItems)
    end if

    m.top.categoriesMeta = catsMeta
    m.top.categoryItemsResult = firstItems
    m.top.progress = 100
    m.top.statusMessage = "Pronto!"
    m.top.loadFinished = true
end sub

' ====================================================================
' LAZY LOADING HÍBRIDO: Etapa 2 (Itens da Categoria sob Demanda)
' ====================================================================

sub handleLoadCategoryItems(auth as Object)
    mediaType = m.top.mediaType
    catId = m.top.categoryId
    catIndex = m.top.categoryIndex
    if mediaType = invalid or mediaType = "" then mediaType = "movie"

    itemsNode = CreateObject("roSGNode", "ContentNode")

    if auth.type = "xtream"
        base = sanitizeUrl(auth.serverUrl)
        fetchXtreamCategoryItems(base, auth.username, auth.password, mediaType, catId, itemsNode)
    else
        loadM3uCategoryItemsFromCache(mediaType, catIndex, itemsNode)
    end if

    m.top.categoryItemsResult = itemsNode
    m.top.loadFinished = true
end sub

' ====================================================================
' BUSCA PROGRESSIVA POR CATEGORIA (ULTRA-LEVE, SEM ARQUIVO DE 30MB)
' ====================================================================

sub handleSearchCategoryStep(auth as Object)
    mediaType = m.top.mediaType
    if mediaType = invalid or mediaType = "" then mediaType = "movie"
    catId = m.top.categoryId
    catIndex = m.top.categoryIndex
    query = m.top.searchQuery
    if query = invalid then query = ""
    qNorm = normalizeSearchText(query.Trim())

    resultsNode = CreateObject("roSGNode", "ContentNode")
    if qNorm = ""
        m.top.searchResults = resultsNode
        m.top.loadFinished = true
        return
    end if

    if auth.type = "xtream"
        tsvPath = getXtreamCategoryTsvPath(mediaType, catId)
        fs = CreateObject("roFileSystem")
        if not fs.Exists(tsvPath)
            base = sanitizeUrl(auth.serverUrl)
            cacheXtreamCategoryToTsv(base, auth.username, auth.password, mediaType, catId, tsvPath)
        end if
        filterTsvToContentNode(tsvPath, qNorm, mediaType, true, resultsNode, 0)
    else
        tsvPath = "tmp:/m3u_" + mediaType + "_cat_" + catIndex.ToStr() + ".tsv"
        filterTsvToContentNode(tsvPath, qNorm, mediaType, false, resultsNode, 0)
    end if

    m.top.searchResults = resultsNode
    m.top.loadFinished = true
end sub

function getXtreamCategoryTsvPath(mediaType as String, catId as String) as String
    safeId = catId.Replace("/", "_").Replace("\", "_").Replace(":", "_")
    return "tmp:/xt_cat_" + mediaType + "_" + safeId + ".tsv"
end function

sub clearXtreamCategoryCache()
    fs = CreateObject("roFileSystem")
    files = fs.GetDirectoryListing("tmp:/")
    if files <> invalid
        for each f in files
            if f.Left(7) = "xt_cat_"
                DeleteFile("tmp:/" + f)
            end if
        end for
    end if
end sub

sub cacheXtreamCategoryToTsv(base as String, u as String, p as String, mediaType as String, catId as String, tsvPath as String)
    streamAction = "get_vod_streams"
    if mediaType = "series" then streamAction = "get_series"

    url = base + "/player_api.php?username=" + u + "&password=" + p + "&action=" + streamAction + "&category_id=" + catId
    jsonStr = httpGetString(url)
    if jsonStr = "" then return

    items = ParseJson(jsonStr)
    if items = invalid or type(items) <> "roArray" or items.Count() = 0
        WriteAsciiFile(tsvPath, "#EMPTY")
        return
    end if

    sep = chr(9)
    nl = chr(10)
    buf = []

    for each item in items
        if mediaType = "movie"
            itemId = item.stream_id.ToStr()
            title = cleanTsvField(item.name)
            poster = cleanTsvField(item.stream_icon)
            ext = "mp4"
            if item.container_extension <> invalid and item.container_extension <> ""
                ext = item.container_extension
            end if
            itemUrl = base + "/movie/" + u + "/" + p + "/" + itemId + "." + ext
            rating = ""
            if item.rating <> invalid then rating = item.rating.ToStr()
            buf.Push(itemId + sep + title + sep + itemUrl + sep + poster + sep + ext + sep + rating)
        else
            itemId = item.series_id.ToStr()
            title = cleanTsvField(item.name)
            poster = cleanTsvField(item.cover)
            rating = ""
            if item.rating <> invalid then rating = item.rating.ToStr()
            buf.Push(itemId + sep + title + sep + "" + sep + poster + sep + "mp4" + sep + rating)
        end if
    end for

    WriteAsciiFile(tsvPath, buf.Join(nl))
end sub

sub filterTsvToContentNode(tsvPath as String, qNorm as String, mediaType as String, isXtreamFormat as Boolean, targetNode as Object, maxItems as Integer)
    tsvContent = ReadAsciiFile(tsvPath)
    if tsvContent = "" or tsvContent = "#EMPTY" then return

    sep = chr(9)
    lines = tsvContent.Split(chr(10))
    count = 0

    for each line in lines
        if line <> "" and line <> "#EMPTY"
            parts = line.Split(sep)
            if isXtreamFormat and parts.Count() >= 5
                if qNorm = "" or normalizeSearchText(parts[1]).Instr(qNorm) >= 0
                    node = targetNode.CreateChild("ContentNode")
                    node.id = parts[0]
                    node.title = parts[1]
                    node.shortDescriptionLine1 = parts[1]
                    node.url = parts[2]
                    node.HDPosterUrl = parts[3]
                    node.streamFormat = parts[4]
                    if parts.Count() > 5 and parts[5] <> "" then node.rating = parts[5]
                    if mediaType = "series"
                        node.contentType = "SERIES"
                    else
                        node.contentType = "MOVIE"
                    end if
                    count = count + 1
                    if maxItems > 0 and count >= maxItems then exit for
                end if
            else if not isXtreamFormat and parts.Count() >= 4
                if qNorm = "" or normalizeSearchText(parts[0]).Instr(qNorm) >= 0
                    node = targetNode.CreateChild("ContentNode")
                    node.title = parts[0]
                    node.shortDescriptionLine1 = parts[0]
                    node.url = parts[1]
                    node.HDPosterUrl = parts[2]
                    node.streamFormat = parts[3]
                    node.contentType = UCase(mediaType)
                    count = count + 1
                    if maxItems > 0 and count >= maxItems then exit for
                end if
            end if
        end if
    end for
end sub

function normalizeSearchText(s as String) as String
    if s = invalid or s = "" then return ""
    t = LCase(s)
    t = t.Replace("Á", "a").Replace("á", "a").Replace("À", "a").Replace("à", "a").Replace("Ã", "a").Replace("ã", "a").Replace("Â", "a").Replace("â", "a")
    t = t.Replace("É", "e").Replace("é", "e").Replace("È", "e").Replace("è", "e").Replace("Ê", "e").Replace("ê", "e")
    t = t.Replace("Í", "i").Replace("í", "i").Replace("Ì", "i").Replace("ì", "i").Replace("Î", "i").Replace("î", "i")
    t = t.Replace("Ó", "o").Replace("ó", "o").Replace("Ò", "o").Replace("ò", "o").Replace("Õ", "o").Replace("õ", "o").Replace("Ô", "o").Replace("ô", "o")
    t = t.Replace("Ú", "u").Replace("ú", "u").Replace("Ù", "u").Replace("ù", "u").Replace("Ü", "u").Replace("ü", "u")
    t = t.Replace("Ç", "c").Replace("ç", "c").Replace("Ñ", "n").Replace("ñ", "n")
    return t
end function

' ====================================================================
' SÉRIES: DETALHES DE TEMPORADAS E EPISÓDIOS
' ====================================================================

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
    xfer.AddHeader("User-Agent", "Lavf/58.76.100")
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

function downloadUrlToFile(url as String, destPath as String) as Boolean
    xfer = createHttpTransfer(url)
    port = CreateObject("roMessagePort")
    xfer.SetPort(port)

    if not xfer.AsyncGetToFile(destPath)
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

function downloadM3uToCache(url as String) as Boolean
    return downloadUrlToFile(url, "tmp:/playlist.m3u")
end function

' ====================================================================
' XTREAM HELPERS (Live TV completo & Categoria isolada para VOD/Séries)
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
        cNode.id = cat.category_id.ToStr()
        cNode.title = cat.category_name
        cNode.contentType = "SECTION"
        catNodeMap[cNode.id] = cNode
    end for

    streamsUrl = base + "/player_api.php?username=" + u + "&password=" + p + "&action=" + streamAction
    streamsJsonStr = httpGetString(streamsUrl)
    if streamsJsonStr = "" then return
    streamsList = ParseJson(streamsJsonStr)
    if streamsList = invalid or type(streamsList) <> "roArray" then return

    for each item in streamsList
        catId = ""
        if item.category_id <> invalid then catId = item.category_id.ToStr()
        targetCatNode = catNodeMap[catId]

        if targetCatNode <> invalid
            itemNode = targetCatNode.CreateChild("ContentNode")
            populateXtreamItemNode(itemNode, item, base, u, p, contentType)
        end if
    end for
end sub

sub fetchXtreamCategoryItems(base as String, u as String, p as String, mediaType as String, catId as String, targetNode as Object)
    tsvPath = getXtreamCategoryTsvPath(mediaType, catId)
    fs = CreateObject("roFileSystem")
    if not fs.Exists(tsvPath)
        cacheXtreamCategoryToTsv(base, u, p, mediaType, catId, tsvPath)
    end if
    filterTsvToContentNode(tsvPath, "", mediaType, true, targetNode, 0)
end sub

sub populateXtreamItemNode(itemNode as Object, item as Object, base as String, u as String, p as String, contentType as String)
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
        itemNode.shortDescriptionLine1 = item.name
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
        itemNode.shortDescriptionLine1 = item.name
        itemNode.HDPosterUrl = item.cover
        itemNode.contentType = "SERIES"
        if item.plot <> invalid then itemNode.description = item.plot
        if item.rating <> invalid then itemNode.rating = item.rating.ToStr()
    end if
end sub

' ====================================================================
' PARSER & INDEXADOR M3U RÁPIDO EM PASSADA ÚNICA (TSV POR CATEGORIA)
' ====================================================================

sub ensureM3uIndexed(m3uUrl as String)
    if ReadAsciiFile("tmp:/m3u_indexed.flag") = "1"
        return
    end if

    cachePath = "tmp:/playlist.m3u"
    m3uContent = ReadAsciiFile(cachePath)
    if m3uContent = ""
        m.top.statusMessage = "Baixando lista de mídia..."
        downloadM3uToCache(m3uUrl)
        m3uContent = ReadAsciiFile(cachePath)
        if m3uContent = "" then return
    end if

    m.top.statusMessage = "Indexando catálogo..."
    lines = m3uContent.Split(chr(10))
    totalLines = lines.Count()

    ' Estruturas em memória leve (sem alocar ContentNodes pesados aqui)
    buckets = {
        live:   { cats: [], map: {}, all: [] },
        movie:  { cats: [], map: {}, all: [] },
        series: { cats: [], map: {}, all: [] }
    }

    sep = chr(9)
    nl = chr(10)
    currentExtInf = invalid

    for i = 0 to totalLines - 1
        line = lines[i].Trim()

        if line.Left(7) = "#EXTINF"
            currentExtInf = parseExtInfFast(line)
        else if line <> "" and line.Left(1) <> "#" and currentExtInf <> invalid
            itemUrl = line
            itemType = classifyM3uItemType(currentExtInf.groupTitle, itemUrl)
            bucket = buckets[itemType]

            groupName = currentExtInf.groupTitle
            catEntry = bucket.map[groupName]
            if catEntry = invalid
                catIdx = bucket.cats.Count()
                catEntry = { idx: catIdx, title: groupName, rows: [] }
                bucket.cats.Push(catEntry)
                bucket.map[groupName] = catEntry
            end if

            sFormat = detectStreamFormat(itemUrl)
            rowLine = cleanTsvField(currentExtInf.title) + sep + cleanTsvField(itemUrl) + sep + cleanTsvField(currentExtInf.logo) + sep + sFormat + sep + cleanTsvField(currentExtInf.epgId)
            catEntry.rows.Push(rowLine)
            bucket.all.Push(rowLine)

            currentExtInf = invalid
        end if

        if i mod 8000 = 0 and totalLines > 0
            m.top.progress = 20 + Int((i / totalLines) * 55)
        end if
    end for

    ' Salva os índices leves por categoria em tmp:/
    for each mType in ["live", "movie", "series"]
        b = buckets[mType]
        catNames = []
        for each c in b.cats
            catNames.Push(cleanTsvField(c.title))
            WriteAsciiFile("tmp:/m3u_" + mType + "_cat_" + c.idx.ToStr() + ".tsv", c.rows.Join(nl))
        end for
        WriteAsciiFile("tmp:/m3u_" + mType + "_cats.tsv", catNames.Join(nl))
        WriteAsciiFile("tmp:/m3u_" + mType + "_all.tsv", b.all.Join(nl))
    end for

    WriteAsciiFile("tmp:/m3u_indexed.flag", "1")
end sub

sub loadIndexedM3uLiveTree(targetRoot as Object)
    catsStr = ReadAsciiFile("tmp:/m3u_live_cats.tsv")
    if catsStr = "" then return

    catNames = catsStr.Split(chr(10))
    sep = chr(9)

    for idx = 0 to catNames.Count() - 1
        catTitle = catNames[idx].Trim()
        if catTitle <> ""
            catNode = targetRoot.CreateChild("ContentNode")
            catNode.id = idx.ToStr()
            catNode.title = catTitle
            catNode.contentType = "SECTION"

            rowsStr = ReadAsciiFile("tmp:/m3u_live_cat_" + idx.ToStr() + ".tsv")
            if rowsStr <> ""
                rows = rowsStr.Split(chr(10))
                for each r in rows
                    if r <> ""
                        parts = r.Split(sep)
                        if parts.Count() >= 4
                            chNode = catNode.CreateChild("ContentNode")
                            chNode.title = parts[0]
                            chNode.url = parts[1]
                            chNode.HDPosterUrl = parts[2]
                            chNode.streamFormat = parts[3]
                            if parts.Count() > 4 then chNode.epgChannelId = parts[4]
                            chNode.contentType = "LIVE"
                        end if
                    end if
                end for
            end if
        end if
    end for
end sub

sub loadM3uCategoryHeaders(mediaType as String, catsMeta as Object)
    catsStr = ReadAsciiFile("tmp:/m3u_" + mediaType + "_cats.tsv")
    if catsStr = "" then return

    catNames = catsStr.Split(chr(10))
    for idx = 0 to catNames.Count() - 1
        catTitle = catNames[idx].Trim()
        if catTitle <> ""
            cNode = catsMeta.CreateChild("ContentNode")
            cNode.id = idx.ToStr()
            cNode.title = catTitle
            cNode.contentType = "SECTION"
        end if
    end for
end sub

sub loadM3uCategoryItemsFromCache(mediaType as String, catIndex as Integer, targetNode as Object)
    rowsStr = ReadAsciiFile("tmp:/m3u_" + mediaType + "_cat_" + catIndex.ToStr() + ".tsv")
    if rowsStr = "" then return

    rows = rowsStr.Split(chr(10))
    sep = chr(9)
    cType = UCase(mediaType)

    for each r in rows
        if r <> ""
            parts = r.Split(sep)
            if parts.Count() >= 4
                itemNode = targetNode.CreateChild("ContentNode")
                itemNode.title = parts[0]
                itemNode.shortDescriptionLine1 = parts[0]
                itemNode.url = parts[1]
                itemNode.HDPosterUrl = parts[2]
                itemNode.streamFormat = parts[3]
                itemNode.contentType = cType
            end if
        end if
    end for
end sub

function parseExtInfFast(line as String) as Object
    item = {
        title: "",
        groupTitle: "CANAIS GERAIS",
        logo: "",
        epgId: ""
    }

    ' Salta para a última vírgula usando Instr nativo (muito mais rápido que loop por caractere)
    lastComma = 0
    searchPos = 1
    while true
        found = line.Instr(searchPos, ",")
        if found <= 0 then exit while
        lastComma = found
        searchPos = found + 1
    end while

    if lastComma > 0 and lastComma < Len(line)
        item.title = line.Mid(lastComma + 1).Trim()
    else
        item.title = line.Trim()
    end if

    gt = extractAttributeValue(line, "group-title")
    if gt <> "" then item.groupTitle = gt.Trim()

    logo = extractAttributeValue(line, "tvg-logo")
    if logo <> "" then item.logo = logo.Trim()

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

function classifyM3uItemType(groupTitle as String, url as String) as String
    g = normalizeSearchText(groupTitle)
    u = LCase(url)

    if g.Instr("filme") >= 0 or g.Instr("movie") >= 0 or g.Instr("vod") >= 0 or u.Instr("/movie/") >= 0 or u.Right(4) = ".mp4" or u.Right(4) = ".mkv" or u.Right(4) = ".avi"
        return "movie"
    else if g.Instr("serie") >= 0 or g.Instr("series") >= 0 or u.Instr("/series/") >= 0
        return "series"
    end if

    return "live"
end function

function detectStreamFormat(url as String) as String
    u = LCase(url)
    if u.Instr(".m3u8") >= 0 or u.Instr("/live/") >= 0
        return "hls"
    else if u.Instr(".mp4") >= 0
        return "mp4"
    else if u.Instr(".mkv") >= 0
        return "mkv"
    else if u.Instr(".ts") >= 0
        return "ts"
    end if
    return "hls"
end function

function cleanTsvField(val as Dynamic) as String
    if val = invalid then return ""
    s = val.ToStr()
    return s.Replace(chr(9), " ").Replace(chr(10), " ").Replace(chr(13), "")
end function

function sanitizeUrl(url as String) as String
    cleaned = url.Trim()
    if cleaned.Right(1) = "/"
        cleaned = cleaned.Left(Len(cleaned) - 1)
    end if
    return cleaned
end function
