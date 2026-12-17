# ==============================================================================
# Daily News Web Magazine — 14대 매체(종합 5 · 경제 9) 뉴스 수집 · 요약 · 키워드 추출기
# Sources:
#   [종합 5] Google 뉴스, 중앙일보, 조선일보, 동아일보, 연합뉴스
#   [경제 9] 매일경제, 한국경제, 머니투데이, 이데일리, 서울경제, 조선비즈, 헤럴드경제, 아시아경제, 파이낸셜뉴스
# Zero external dependencies — pure Windows PowerShell 5.1 + .NET
# ==============================================================================

param(
    [string]$OutDir = ""
)

$ErrorActionPreference = "Continue"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Add-Type -AssemblyName System.Web

if ([string]::IsNullOrWhiteSpace($OutDir)) {
    $ScriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
    $ProjectRoot = Split-Path -Parent $ScriptRoot
    $OutDir = Join-Path $ProjectRoot "data"
}

$ArchiveDir = Join-Path $OutDir "archive"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
New-Item -ItemType Directory -Force -Path $ArchiveDir | Out-Null

$KstZone = [System.TimeZoneInfo]::FindSystemTimeZoneById("Korea Standard Time")
$Now = [System.TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow, $KstZone)
$DateStr = $Now.ToString("yyyy-MM-dd")
$DisplayDate = $Now.ToString("yyyy년 M월 d일")
$DayNames = @("일", "월", "화", "수", "목", "금", "토")
$DayKor = $DayNames[[int]$Now.DayOfWeek]
$UpdatedAt = $Now.ToString("yyyy-MM-dd HH:mm")

Write-Host "==================================================" -ForegroundColor Cyan
Write-Host " THE DAILY TEN NEWS by Yujin — 뉴스 수집 시작 ($DisplayDate ${DayKor}요일)" -ForegroundColor Cyan
Write-Host "==================================================" -ForegroundColor Cyan

function Get-XmlText {
    param($Node)
    if ($null -eq $Node) { return "" }
    if ($Node -is [string]) { return $Node }
    if ($Node.InnerText) { return [string]$Node.InnerText }
    if ($Node.'#cdata-section') { return [string]$Node.'#cdata-section' }
    if ($Node.'#text') { return [string]$Node.'#text' }
    return [string]$Node
}

function New-WebClient {
    $wc = New-Object System.Net.WebClient
    $wc.Encoding = [System.Text.Encoding]::UTF8
    $wc.Headers.Add("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36")
    $wc.Headers.Add("Accept-Language", "ko-KR,ko;q=0.9,en;q=0.8")
    return $wc
}

function Fetch-String {
    param([string]$Url, [int]$TimeoutMs = 9000)
    $userAgents = @(
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
        "Mozilla/5.0"
    )
    foreach ($ua in $userAgents) {
        try {
            $req = [System.Net.HttpWebRequest]::Create($Url)
            $req.UserAgent = $ua
            $req.Headers.Add("Accept-Language", "ko-KR,ko;q=0.9,en;q=0.8")
            $req.Timeout = $TimeoutMs
            $req.ReadWriteTimeout = $TimeoutMs
            $req.AllowAutoRedirect = $true
            $req.AutomaticDecompression = [System.Net.DecompressionMethods]::GZip -bor [System.Net.DecompressionMethods]::Deflate
            $resp = $req.GetResponse()
            $stream = $resp.GetResponseStream()
            $reader = New-Object System.IO.StreamReader($stream, [System.Text.Encoding]::UTF8)
            $text = $reader.ReadToEnd()
            $reader.Close()
            $resp.Close()
            return $text
        } catch {
            continue
        }
    }
    return $null
}

function Clean-Text {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return "" }
    $t = [System.Web.HttpUtility]::HtmlDecode($Text)
    $t = $t -replace '<[^>]+>', ' '
    $t = $t -replace '&nbsp;|&#160;', ' '
    $t = $t -replace '\s+', ' '
    return $t.Trim()
}

function Strip-HeadlineNoise {
    param([string]$Title, [string]$SourceSuffix = "")
    $t = Clean-Text $Title
    # Remove trailing " - 언론사명" or " | 언론사명"
    $t = $t -replace '\s*\|\s*(중앙일보|조선일보|동아일보|연합뉴스|매일경제|한국경제|머니투데이|이데일리|서울경제|조선비즈|헤럴드경제|아시아경제|파이낸셜뉴스)\s*$', ''
    $t = $t -replace '\s*-\s*(중앙일보|조선일보|동아일보|연합뉴스|매일경제|한국경제|머니투데이|이데일리|서울경제|조선비즈|조선경제|헤럴드경제|아시아경제|파이낸셜뉴스)\s*$', ''
    if (-not [string]::IsNullOrWhiteSpace($SourceSuffix)) {
        $escaped = [regex]::Escape($SourceSuffix)
        $t = $t -replace "\s*[-|]\s*$escaped\s*$", ''
    }
    return $t.Trim()
}

function Extract-MetaTag {
    param([string]$Html, [string]$PropName)
    if ([string]::IsNullOrWhiteSpace($Html)) { return "" }
    $patterns = @(
        "property=[`"']$PropName[`"'][^>]*content=[`"']([^`"']+)[`"']",
        "content=[`"']([^`"']+)[`"'][^>]*property=[`"']$PropName[`"']",
        "name=[`"']$PropName[`"'][^>]*content=[`"']([^`"']+)[`"']",
        "content=[`"']([^`"']+)[`"'][^>]*name=[`"']$PropName[`"']"
    )
    foreach ($p in $patterns) {
        $m = [regex]::Match($Html, $p, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
        if ($m.Success) {
            return (Clean-Text $m.Groups[1].Value)
        }
    }
    return ""
}

function Clean-SummaryText {
    param([string]$Text)
    if ([string]::IsNullOrWhiteSpace($Text)) { return "" }
    $t = Clean-Text $Text
    # Remove typical Korean news bylines & brackets at start
    $t = $t -replace '^\s*[\(\[【][^\]\)】]{2,30}[\)\]】]\s*', ''
    $t = $t -replace '^\s*[가-힣]{2,4}\s*(인턴기자|특파원|기자|앵커|선임기자|논설위원|객원기자)\s*[=·:]\s*', ''
    $t = $t -replace '\s*사진\s*=\s*[^\s]+', ''
    $t = $t -replace '\s*ⓒ.*$', ''
    $t = $t -replace '\s*무단\s*전재.*$', ''
    $t = $t -replace '\s+', ' '
    return $t.Trim()
}

function Build-ExtractiveSummary {
    param(
        [string]$OgDesc,
        [string[]]$Paragraphs,
        [string]$FallbackTitle = ""
    )
    $candidates = New-Object System.Collections.Generic.List[string]

    if (-not [string]::IsNullOrWhiteSpace($OgDesc)) {
        $cleanOg = Clean-SummaryText $OgDesc
        if ($cleanOg.Length -ge 28) {
            $candidates.Add($cleanOg)
        }
    }

    if ($Paragraphs) {
        foreach ($p in $Paragraphs) {
            $cp = Clean-SummaryText $p
            if ($cp.Length -ge 35 -and $cp.Length -le 420) {
                if ($cp -notmatch '기자\s*$|무단전재|저작권|구독|제보|이메일|@|클릭|바로가기|관련기사') {
                    $candidates.Add($cp)
                }
            }
            if ($candidates.Count -ge 6) { break }
        }
    }

    # Combine unique sentences into a crisp 2-3 sentence magazine brief (~150-240 chars)
    $selected = New-Object System.Collections.Generic.List[string]
    $totalLen = 0
    foreach ($cand in $candidates) {
        $sents = $cand -split '(?<=[\.\!\?다요죠]\s)'
        foreach ($s in $sents) {
            $st = $s.Trim()
            if ($st.Length -lt 18) { continue }
            $isDup = $false
            foreach ($ex in $selected) {
                $prefix = $st.Substring(0, [Math]::Min(18, $st.Length))
                if ($ex.Contains($prefix) -or $st.Contains($ex.Substring(0, [Math]::Min(18, $ex.Length)))) {
                    $isDup = $true
                    break
                }
            }
            if (-not $isDup) {
                $selected.Add($st)
                $totalLen += $st.Length
                if ($selected.Count -ge 3 -or $totalLen -ge 210) { break }
            }
        }
        if ($selected.Count -ge 3 -or $totalLen -ge 210) { break }
    }

    if ($selected.Count -gt 0) {
        $result = ($selected -join " ").Trim()
        if ($result.Length -gt 260) {
            $cut = $result.Substring(0, 255)
            $lastDot = $cut.LastIndexOf('.')
            if ($lastDot -gt 120) {
                $result = $cut.Substring(0, $lastDot + 1)
            } else {
                $result = $cut.TrimEnd() + "…"
            }
        }
        return $result
    }

    return $FallbackTitle
}

function Parse-PubDate {
    param([string]$RawDate)
    if ([string]::IsNullOrWhiteSpace($RawDate)) {
        return $Now.ToString("yyyy-MM-dd HH:mm")
    }
    try {
        $dto = [DateTimeOffset]::Parse($RawDate)
        $dt = [System.TimeZoneInfo]::ConvertTime($dto, $KstZone).DateTime
        return $dt.ToString("yyyy-MM-dd HH:mm")
    } catch {
        return $Now.ToString("yyyy-MM-dd HH:mm")
    }
}

function Make-RelativeTime {
    param([string]$IsoLocal)
    try {
        $dt = [DateTime]::ParseExact($IsoLocal, "yyyy-MM-dd HH:mm", $null)
        $diff = $Now - $dt
        if ($diff.TotalMinutes -lt 5) { return "방금 전" }
        if ($diff.TotalMinutes -lt 60) { return "$([int]$diff.TotalMinutes)분 전" }
        if ($diff.TotalHours -lt 24) { return "$([int]$diff.TotalHours)시간 전" }
        $days = [int][Math]::Floor($diff.TotalDays)
        if ($days -eq 1) { return "어제" }
        if ($days -le 7) { return "${days}일 전" }
        return $dt.ToString("M월 d일")
    } catch {
        return "오늘"
    }
}

function Extract-GoogleRssRelatedSummary {
    param([string]$DescHtml, [string]$MainTitle, [string]$OutletLabel)
    if ([string]::IsNullOrWhiteSpace($DescHtml)) { return "" }
    $decoded = [System.Web.HttpUtility]::HtmlDecode($DescHtml)
    $anchors = [regex]::Matches($decoded, '<a[^>]*>([^<]+)</a>\s*(?:&nbsp;|\s)*<font[^>]*>([^<]*)</font>')
    $related = New-Object System.Collections.Generic.List[string]
    $mainNorm = ($MainTitle -replace '[^가-힣a-zA-Z0-9]', '')
    foreach ($a in $anchors) {
        $rt = (Clean-Text $a.Groups[1].Value)
        $rp = (Clean-Text $a.Groups[2].Value)
        $rtNorm = ($rt -replace '[^가-힣a-zA-Z0-9]', '')
        if ($rt.Length -ge 10 -and $rtNorm -ne $mainNorm) {
            if (-not [string]::IsNullOrWhiteSpace($rp)) {
                $related.Add("'$rt'($rp)")
            } else {
                $related.Add("'$rt'")
            }
        }
        if ($related.Count -ge 2) { break }
    }
    if ($related.Count -gt 0) {
        return "주요 보도 흐름: " + ($related -join " · ") + " 등 관련 후속 보도가 이어지고 있습니다."
    }
    return ""
}

$AllArticles = New-Object System.Collections.Generic.List[object]
$SourceStats = @{}

$NonEconomyPattern = '로또|당첨번호|호우|폭우|돌풍|천둥|기상청|울릉도|독도|날씨|운세|K리그|승격|강등|완파|김민재|뮌헨|원태인|구자욱|강민호|비예나|발리볼|배구|축구|야구|농구|골프|올림픽|서핑|유니폼|경기력|실사단|AFC|재계약|오타니|거포|BTS|아미|김우빈|아유미|유연석|주헌|효민|박주미|연예|아이돌|드라마|영화|가수|배우|콘서트|열애|결혼|이별|혐한|SNS\s*광고|모델\s*교체|레깅스|각선미|드레스|노출|♥|국민의힘|민주당|대통령|국회|여야|지방선거|도의원|시의원|청문회|고발|수사권|중수청|기소|탄핵|계엄|내란|2심|감형|징역|유시민|한준호|나경원|김영진|조작징계|극좌|극우|불륜|녹취록|구급차|차주|추락사|화재|심정지|경찰|내신|유네스코|무형유산|태권도|참다랑어|오분자기|어획|욱일기|판다|송바오|육아|캠핑|마약|체포|살인|폭행|수능|교도소|성범죄|GMO|표시의무제'
$StrongFinancePattern = '증시|코스피|코스닥|나스닥|다우|S&P|주가|주식|특징주|ETF|금리|연준|(?<![가-힣])한은|기준금리|환율|달러|원달러|엔화|비트코인|가상화폐|코인|채권|투자|배당|상장|IPO|자본시장|주주환원|자사주|사이드카|서킷브레이커|매수|매도|목표가|투자의견|증권|은행|펀드|금융|물가|인플레이션|GDP|성장률|OECD|경기침체|경기부양|경기회복|경기둔화|실적|영업이익|매출|순이익|분기보고서|어닝|관세|무역|수출|수입|공급망|통상|유가|원유|OPEC|정유사|반도체|파운드리|메모리|HBM|낸드|D램|AI|인공지능|엔비디아|삼성전자|SK하이닉스|하이닉스|현대차|기아|배터리|전기차|로봇|빅테크|클라우드|데이터센터|인수|합병|M&A|스타트업|기업|경영|수주|공장|상장사|바이오|조선|방산|(?<![가-힣])항공|유통|플랫폼|부동산|아파트|전세|월세|분양|재건축|청약|집값|주담대|대출|가계부채|상권|자영업|소상공인|최저임금|고용|일자리|세금|세수|예산|재정|소비|물류|연금|국민연금|소득|경제|시장|산업|가격|점유율|철도망|GTX'

function Test-IsEconomyHeadline {
    param([string]$Title)
    if ([string]::IsNullOrWhiteSpace($Title)) { return $false }
    if ($Title -match $NonEconomyPattern) {
        # Only allow through if it's clearly a hard macro/market headline (e.g. Trump tariff / Fed rate)
        $hasHardMacro = $Title -match '증시|코스피|코스닥|나스닥|주가|특징주|ETF|금리|환율|관세|반도체|영업이익|배당|상장|자사주|사이드카|성장률|물가|부동산|집값|대출|수출|무역|원유|유가'
        $isPureGossipOrAccident = $Title -match '♥|레깅스|각선미|드레스|노출|화재|심정지|경찰|내신|유네스코|태권도|오타니|거포|로또|호우|폭우'
        if ($isPureGossipOrAccident -or (-not $hasHardMacro)) { return $false }
    }
    return ($Title -match $StrongFinancePattern)
}

function Collect-RssOutlet {
    param(
        [int]$StepNum,
        [int]$TotalSteps,
        [string]$SourceId,
        [string]$SourceName,
        [string]$DefaultCategory,
        [string]$DefaultCategoryLabel,
        [string[]]$RssUrls,
        [string]$GoogleSiteQuery,
        [int]$Limit = 7,
        [switch]$EconomyOnly
    )

    Write-Host "[$StepNum/$TotalSteps] $SourceName 수집 중..." -ForegroundColor Yellow
    $count = 0
    $seenTitles = @{}

    # 1) Try official RSS feeds first (richer summaries & images)
    foreach ($rssUrl in $RssUrls) {
        if ([string]::IsNullOrWhiteSpace($rssUrl)) { continue }
        $raw = Fetch-String $rssUrl 8000
        if (-not $raw) { continue }
        $raw = $raw.TrimStart([char]0xFEFF)
        try {
            [xml]$xml = $raw
            $items = $xml.rss.channel.item
            if (-not $items) { continue }
            foreach ($it in $items) {
                $link = (Get-XmlText $it.link).Trim()
                if ($link -match '/(jp|en|cn)/') { continue }
                $title = Strip-HeadlineNoise -Title (Get-XmlText $it.title) -SourceSuffix $SourceName
                if ([string]::IsNullOrWhiteSpace($title) -or $title.Length -lt 10) { continue }
                if ($title -match '\[포토\]|\[사진\]|\[부고\]|\[인사\]|운세|오늘의\s*날씨') { continue }
                if ($EconomyOnly -and -not (Test-IsEconomyHeadline $title)) { continue }
                if ($seenTitles.ContainsKey($title)) { continue }
                $seenTitles[$title] = $true

                $rawDesc = Get-XmlText $it.description
                $encoded = ""
                if ($it.encoded) { $encoded = Get-XmlText $it.encoded }

                $img = ""
                if ($it.content -and $it.content.url) {
                    $img = [string]$it.content.url
                } elseif ($it.enclosure -and $it.enclosure.url) {
                    $img = [string]$it.enclosure.url
                } elseif ($encoded -match '<img[^>]+src="([^"]+)"') {
                    $img = $Matches[1]
                } elseif ($rawDesc -match '<img[^>]+src="([^"]+)"') {
                    $img = $Matches[1]
                }

                $paras = @()
                if (-not [string]::IsNullOrWhiteSpace($encoded)) {
                    $pmList = [regex]::Matches($encoded, '<p[^>]*>(.*?)</p>', [System.Text.RegularExpressions.RegexOptions]::Singleline)
                    foreach ($pm in $pmList) { $paras += $pm.Groups[1].Value }
                }

                $summary = Build-ExtractiveSummary -OgDesc $rawDesc -Paragraphs $paras -FallbackTitle ""
                $hasReal = ($summary.Length -ge 30)
                if (-not $hasReal) {
                    $summary = "[$SourceName 브리핑] ${SourceName}가 전한 최신 주요 기사입니다. 원문 기사에서 상세 배경과 분석을 확인해 보세요."
                }
                $pubLocal = Parse-PubDate (Get-XmlText $it.pubDate)
                $count++
                $AllArticles.Add([PSCustomObject]@{
                    id = "$SourceId-$count"
                    sourceId = $SourceId
                    sourceName = $SourceName
                    subSource = $SourceName
                    category = $DefaultCategory
                    categoryLabel = $DefaultCategoryLabel
                    sourceRank = $count
                    title = $title
                    summary = $summary
                    hasRealDesc = $hasReal
                    url = $link
                    image = $img
                    publishedAt = $pubLocal
                    relativeTime = Make-RelativeTime $pubLocal
                    keywords = @()
                    editorialScore = 0
                    topRank = 0
                })
                if ($count -ge $Limit) { break }
            }
        } catch {}
        if ($count -ge $Limit) { break }
    }

    # 2) Fallback / top-up via Google News RSS site query
    if ($count -lt $Limit -and -not [string]::IsNullOrWhiteSpace($GoogleSiteQuery)) {
        $fullQuery = if ($EconomyOnly) {
            "$GoogleSiteQuery (경제 OR 증시 OR 금융 OR 반도체 OR 기업 OR 부동산 OR 환율 OR 금리) when:2d"
        } else {
            "$GoogleSiteQuery when:2d"
        }
        $qEnc = [System.Uri]::EscapeDataString($fullQuery)
        $gRaw = Fetch-String "https://news.google.com/rss/search?q=$qEnc&hl=ko&gl=KR&ceid=KR:ko" 8000
        if ($gRaw) {
            $gRaw = $gRaw.TrimStart([char]0xFEFF)
            try {
                [xml]$gXml = $gRaw
                foreach ($it in $gXml.rss.channel.item) {
                    $title = Strip-HeadlineNoise -Title (Get-XmlText $it.title) -SourceSuffix $SourceName
                    if ([string]::IsNullOrWhiteSpace($title) -or $title.Length -lt 10) { continue }
                    if ($title -match '\[포토\]|\[사진\]|\[부고\]|\[인사\]|운세|오늘의\s*날씨') { continue }
                    if ($EconomyOnly -and -not (Test-IsEconomyHeadline $title)) { continue }
                    if ($seenTitles.ContainsKey($title)) { continue }
                    $seenTitles[$title] = $true

                    $pubLocal = Parse-PubDate (Get-XmlText $it.pubDate)
                    $topicHint = if ($DefaultCategory -eq "economy") { "경제·산업" } else { "종합 뉴스" }
                    if ($title -match '증시|코스피|코스닥|주가|ETF|금리|환율|비트코인|채권|투자|배당|상장|자본시장') { $topicHint = "금융·증시" }
                    elseif ($title -match '반도체|AI|엔비디아|삼성|SK|현대|배터리|로봇|테크|클라우드|수출') { $topicHint = "산업·테크" }
                    elseif ($title -match '부동산|아파트|전세|분양|재건축|청약') { $topicHint = "부동산·민생" }
                    elseif ($title -match '관세|트럼프|미국|중국|연준|무역|수입') { $topicHint = "글로벌·통상" }

                    $summary = "[$topicHint 브리핑] ${SourceName}가 전한 최신 핵심 기사입니다. '$title'의 상세 배경과 내용을 원문 기사에서 확인해 보세요."
                    $count++
                    $AllArticles.Add([PSCustomObject]@{
                        id = "$SourceId-$count"
                        sourceId = $SourceId
                        sourceName = $SourceName
                        subSource = $topicHint
                        category = $DefaultCategory
                        categoryLabel = $DefaultCategoryLabel
                        sourceRank = $count
                        title = $title
                        summary = $summary
                        hasRealDesc = $false
                        url = (Get-XmlText $it.link).Trim()
                        image = ""
                        publishedAt = $pubLocal
                        relativeTime = Make-RelativeTime $pubLocal
                        keywords = @()
                        editorialScore = 0
                        topRank = 0
                    })
                    if ($count -ge $Limit) { break }
                }
            } catch {}
        }
    }

    $SourceStats[$SourceId] = $count
    Write-Host "  -> $SourceName ${count}건 수집 완료" -ForegroundColor Green
}

# ==============================================================================
# [종합 1/14] Google 뉴스 (종합 뉴스·포털)
# ==============================================================================
Write-Host "[1/14] Google 뉴스 수집 중..." -ForegroundColor Yellow
$gCount = 0
$gXmlRaw = Fetch-String "https://news.google.com/rss?hl=ko&gl=KR&ceid=KR:ko"
if ($gXmlRaw) {
    try {
        [xml]$gXml = $gXmlRaw
        $items = $gXml.rss.channel.item | Select-Object -First 10
        $rank = 0
        foreach ($it in $items) {
            $rawTitle = [string]$it.title
            $publisher = ""
            if ($it.source) {
                $publisher = if ($it.source -is [string]) { $it.source } else { [string]$it.source.'#text' }
            }
            $title = Strip-HeadlineNoise -Title $rawTitle -SourceSuffix $publisher
            if ([string]::IsNullOrWhiteSpace($title) -or $title.Length -lt 8) { continue }
            $rank++
            $descHtml = [string]$it.description
            $relSummary = Extract-GoogleRssRelatedSummary -DescHtml $descHtml -MainTitle $title -OutletLabel $publisher
            $hasRealDesc = -not [string]::IsNullOrWhiteSpace($relSummary)
            if (-not $hasRealDesc) {
                $relSummary = if ($publisher) {
                    "$publisher 보도로 구글 뉴스 주요 헤드라인에 선정된 이슈입니다. 원문 기사에서 상세 배경과 최신 경과를 확인할 수 있습니다."
                } else {
                    "구글 뉴스 대한민국 주요 헤드라인에 오른 핵심 기사입니다. 원문 링크를 통해 전체 맥락을 확인해 보세요."
                }
            }
            $pubLocal = Parse-PubDate ([string]$it.pubDate)
            $AllArticles.Add([PSCustomObject]@{
                id = "google-$rank"
                sourceId = "google"
                sourceName = "Google 뉴스"
                subSource = $publisher
                category = "general"
                categoryLabel = "종합 뉴스·포털"
                sourceRank = $rank
                title = $title
                summary = $relSummary
                hasRealDesc = $hasRealDesc
                url = [string]$it.link
                image = ""
                publishedAt = $pubLocal
                relativeTime = Make-RelativeTime $pubLocal
                keywords = @()
                editorialScore = 0
                topRank = 0
            })
            $gCount++
        }
    } catch {
        Write-Host "  Google 뉴스 파싱 오류: $($_.Exception.Message)" -ForegroundColor Red
    }
}
$SourceStats["google"] = $gCount
Write-Host "  -> Google 뉴스 ${gCount}건 수집 완료" -ForegroundColor Green

# ==============================================================================
# [종합 2/14] 중앙일보 (직접 기사 수집 + 본문 요약 / 실패 시 RSS 폴백)
# ==============================================================================
Write-Host "[2/14] 중앙일보 수집 중..." -ForegroundColor Yellow
$jCount = 0
$jaHome = Fetch-String "https://www.joongang.co.kr/"
if ($jaHome) {
    $jLinks = [regex]::Matches($jaHome, 'href="(https://www\.joongang\.co\.kr/article/\d+)"') |
        ForEach-Object { $_.Groups[1].Value } |
        Select-Object -Unique |
        Select-Object -First 10
    $rank = 0
    foreach ($url in $jLinks) {
        $html = Fetch-String $url 6500
        if (-not $html) { continue }
        $ogTitle = Strip-HeadlineNoise (Extract-MetaTag $html "og:title") "중앙일보"
        if ([string]::IsNullOrWhiteSpace($ogTitle) -or $ogTitle.Length -lt 8) { continue }
        $ogDesc = Extract-MetaTag $html "og:description"
        $ogImg = Extract-MetaTag $html "og:image"
        $pubMeta = Extract-MetaTag $html "article:published_time"
        $paras = @()
        $pMatches = [regex]::Matches($html, '<p[^>]*data-divno="\d+"[^>]*>(.*?)</p>', [System.Text.RegularExpressions.RegexOptions]::Singleline)
        foreach ($pm in $pMatches) { $paras += $pm.Groups[1].Value }
        if ($paras.Count -eq 0) {
            $pMatches2 = [regex]::Matches($html, '<p[^>]*>(.*?)</p>', [System.Text.RegularExpressions.RegexOptions]::Singleline)
            foreach ($pm in $pMatches2) {
                if ($pm.Groups[1].Value.Length -ge 45) { $paras += $pm.Groups[1].Value }
                if ($paras.Count -ge 6) { break }
            }
        }
        $summary = Build-ExtractiveSummary -OgDesc $ogDesc -Paragraphs $paras -FallbackTitle $ogTitle
        $pubLocal = Parse-PubDate $pubMeta
        $rank++
        $AllArticles.Add([PSCustomObject]@{
            id = "joongang-$rank"
            sourceId = "joongang"
            sourceName = "중앙일보"
            subSource = "중앙일보"
            category = "general"
            categoryLabel = "종합 뉴스"
            sourceRank = $rank
            title = $ogTitle
            summary = $summary
            hasRealDesc = $true
            url = $url
            image = $ogImg
            publishedAt = $pubLocal
            relativeTime = Make-RelativeTime $pubLocal
            keywords = @()
            editorialScore = 0
            topRank = 0
        })
        $jCount++
        if ($jCount -ge 8) { break }
    }
}
if ($jCount -eq 0) {
    Collect-RssOutlet -StepNum 2 -TotalSteps 14 -SourceId "joongang" -SourceName "중앙일보" -DefaultCategory "general" -DefaultCategoryLabel "종합 뉴스" -RssUrls @() -GoogleSiteQuery "site:joongang.co.kr" -Limit 8
} else {
    $SourceStats["joongang"] = $jCount
    Write-Host "  -> 중앙일보 ${jCount}건 수집 완료" -ForegroundColor Green
}

# ==============================================================================
# [종합 3~5/14] 조선일보 · 동아일보 · 연합뉴스
# ==============================================================================
Collect-RssOutlet -StepNum 3 -TotalSteps 14 -SourceId "chosun" -SourceName "조선일보" -DefaultCategory "general" -DefaultCategoryLabel "종합 뉴스" `
    -RssUrls @("https://www.chosun.com/arc/outboundfeeds/rss/?outputType=xml") `
    -GoogleSiteQuery "site:chosun.com" -Limit 8

Collect-RssOutlet -StepNum 4 -TotalSteps 14 -SourceId "donga" -SourceName "동아일보" -DefaultCategory "general" -DefaultCategoryLabel "종합 뉴스" `
    -RssUrls @("https://rss.donga.com/total.xml") `
    -GoogleSiteQuery "site:donga.com" -Limit 8

Collect-RssOutlet -StepNum 5 -TotalSteps 14 -SourceId "yna" -SourceName "연합뉴스" -DefaultCategory "general" -DefaultCategoryLabel "종합 뉴스" `
    -RssUrls @("https://www.yna.co.kr/rss/news.xml") `
    -GoogleSiteQuery "site:yna.co.kr" -Limit 8

# ==============================================================================
# [경제 6~14/14] 매일경제 · 한국경제 · 머니투데이 · 이데일리 · 서울경제 · 조선비즈 · 헤럴드경제 · 아시아경제 · 파이낸셜뉴스
# (경제·증권·산업 전용 피드 우선 + 경제 기사 필터링 적용)
# ==============================================================================
Collect-RssOutlet -StepNum 6 -TotalSteps 14 -SourceId "mk" -SourceName "매일경제" -DefaultCategory "economy" -DefaultCategoryLabel "경제·정책" `
    -RssUrls @("https://www.mk.co.kr/rss/30100041/", "https://www.mk.co.kr/rss/50200011/") `
    -GoogleSiteQuery "site:mk.co.kr" -Limit 7 -EconomyOnly

Collect-RssOutlet -StepNum 7 -TotalSteps 14 -SourceId "hankyung" -SourceName "한국경제" -DefaultCategory "economy" -DefaultCategoryLabel "경제·정책" `
    -RssUrls @("https://www.hankyung.com/feed/economy", "https://www.hankyung.com/feed/finance") `
    -GoogleSiteQuery "site:hankyung.com" -Limit 7 -EconomyOnly

Collect-RssOutlet -StepNum 8 -TotalSteps 14 -SourceId "mt" -SourceName "머니투데이" -DefaultCategory "economy" -DefaultCategoryLabel "경제·정책" `
    -RssUrls @("https://rss.mt.co.kr/mt_news.xml") `
    -GoogleSiteQuery "site:mt.co.kr" -Limit 7 -EconomyOnly

Collect-RssOutlet -StepNum 9 -TotalSteps 14 -SourceId "edaily" -SourceName "이데일리" -DefaultCategory "economy" -DefaultCategoryLabel "경제·정책" `
    -RssUrls @("http://rss.edaily.co.kr/economy_news.xml", "http://rss.edaily.co.kr/stock_news.xml") `
    -GoogleSiteQuery "site:edaily.co.kr" -Limit 7 -EconomyOnly

Collect-RssOutlet -StepNum 10 -TotalSteps 14 -SourceId "sedaily" -SourceName "서울경제" -DefaultCategory "economy" -DefaultCategoryLabel "경제·정책" `
    -RssUrls @("https://www.sedaily.com/RSS/S11.xml", "https://www.sedaily.com/RSS/S12.xml") `
    -GoogleSiteQuery "site:sedaily.com" -Limit 7 -EconomyOnly

Collect-RssOutlet -StepNum 11 -TotalSteps 14 -SourceId "chosunbiz" -SourceName "조선비즈" -DefaultCategory "economy" -DefaultCategoryLabel "경제·정책" `
    -RssUrls @("https://biz.chosun.com/arc/outboundfeeds/rss/?outputType=xml", "https://www.chosun.com/arc/outboundfeeds/rss/category/economy/?outputType=xml") `
    -GoogleSiteQuery "site:biz.chosun.com" -Limit 7 -EconomyOnly

Collect-RssOutlet -StepNum 12 -TotalSteps 14 -SourceId "herald" -SourceName "헤럴드경제" -DefaultCategory "economy" -DefaultCategoryLabel "경제·정책" `
    -RssUrls @("https://biz.heraldcorp.com/common/rss_xml.php?ct=0") `
    -GoogleSiteQuery "site:biz.heraldcorp.com OR site:heraldcorp.com" -Limit 7 -EconomyOnly

Collect-RssOutlet -StepNum 13 -TotalSteps 14 -SourceId "asiae" -SourceName "아시아경제" -DefaultCategory "economy" -DefaultCategoryLabel "경제·정책" `
    -RssUrls @("https://www.asiae.co.kr/rss/economy.htm", "https://www.asiae.co.kr/rss/stock.htm") `
    -GoogleSiteQuery "site:asiae.co.kr" -Limit 7 -EconomyOnly

Collect-RssOutlet -StepNum 14 -TotalSteps 14 -SourceId "fnnews" -SourceName "파이낸셜뉴스" -DefaultCategory "economy" -DefaultCategoryLabel "경제·정책" `
    -RssUrls @("https://www.fnnews.com/rss/r20/fn_realnews_stock.xml", "https://www.fnnews.com/rss/r20/fn_realnews_all.xml") `
    -GoogleSiteQuery "site:fnnews.com" -Limit 7 -EconomyOnly

# ==============================================================================
# 7. Korean Tokenizer + Similarity-Based Deduplication (원문 언론사 우선 병합)
# ==============================================================================
$StopWords = @(
    "오늘","어제","내일","올해","작년","내년","최근","현재","지금","이번","지난","다음","이후","이전","당시",
    "기자","뉴스","단독","속보","종합","포토","영상","사진","보도","발표","공개","확인","예정","계획","진행",
    "관련","대한","위한","통한","따른","대해","위해","통해","따라","경우","때문","정도","이상","이하","사이",
    "가운데","이후로","등으로","으로","에서","까지","부터","처럼","만큼","보다","까지도","에서도","으로는",
    "한국","국내","우리","사람","모두","하나","가지","부분","문제","이유","상황","결과","내용","사실","입장",
    "가능","필요","중요","주요","최대","최소","최초","가장","매우","더욱","이미","다시","계속","직접","함께",
    "전망","분석","논란","우려","기대","영향","변화","확대","강화","추진","검토","논의","결정","시작","완료",
    "한국경제","매일경제","조선경제","조선비즈","서울경제","머니투데이","이데일리","헤럴드경제","아시아경제","파이낸셜뉴스","중앙일보","조선일보","동아일보","연합뉴스","구글","뉴스1","브리핑","큐레이션","아티클","이슈",
    "원문","기사","상세","배경","확인할","있습니다","합니다","된다","됐다","했다","한다","있다","없다","밝혔다",
    "말했다","전했다","보였다","나타났다","알려졌다","이어지고","주목받는","핵심","최신","실시간","검색","모음",
    "금융","증시","테크","산업","글로벌","경제","시사","트렌드","해설","소식","흐름","후속","맥락","선정된",
    "복잡한","친근하게","풀어낸","정리를","바로","읽어보세요","파급","효과를","자세한","내용을","만들어가고",
    "어떻게","무엇","누구","어디","언제","왜","정말","진짜","역시","결국","한편","반면","다만","또한","그리고",
    "하지만","그러나","그래서","따라서","때문에","위해서","대해서","통해서","있는","없는","하는","되는","같은",
    "다른","새로운","많은","적은","높은","낮은","크게","작게","빠르게","쉽게","어렵게","못해","못한","안돼",
    "일부","전체","모든","각각","서로","스스로","직접적","간접적","공식","비공식","국내외","세계","글로벌",
    "CEO","뉴스룸","스톡커","단독보도","기획","특집","인터뷰","칼럼","사설","리포트","체크","포인트",
    "시간","현지시간","규모","이어","따르면","기준","대비","수준","지난해","전년","이날","당일","관계자",
    "기록","강조","지적","설명","주장","추가","개월","이후","이전","가까이","매체","언론","당국","예상","전망"
)
$StopSet = @{}
foreach ($sw in $StopWords) { $StopSet[$sw] = $true }

function Extract-Tokens {
    param([string]$Text)
    $tokens = New-Object System.Collections.Generic.List[string]
    if ([string]::IsNullOrWhiteSpace($Text)) { return $tokens }

    $matches = [regex]::Matches($Text, '[가-힣]{2,10}|[A-Z]{2,6}(?:\d+)?|AI|ETF|GDP|GPU|IPO|SUV|FOMC|K-[가-힣]{1,5}')
    foreach ($m in $matches) {
        $w = $m.Value
        if ($w -match '^[가-힣]+$') {
            if ($w -notmatch '주의$') {
                $w = $w -replace '(에서부터|으로부터|에서|에게|한테|으로|까지|부터|처럼|만큼|마저|조차|이나|라도|이며|이고|에도|에는|에의|로의|과는|와는|이든|는지|라는|라고|한다|했다|된다|됐다|이다|였다|있는|없는|하는|되는|은|는|이|가|을|를|의|에|로|와|과|도|만|께|서)$', ''
            }
            if ($w.Length -lt 2) { continue }
            if ($w -match '(했다|한다|된다|됐다|있다|없다|이다|였다|하며|하고|하여|해서|지만|는데|으며|으면|면서|라고|라는|적인|스러운)$') { continue }
        }
        if ($w.Length -lt 2) { continue }
        if ($StopSet.ContainsKey($w)) { continue }
        $tokens.Add($w)
    }
    return $tokens
}

function Get-PublisherPriority {
    param([string]$SourceId)
    # 1 = 원문 언론사 우선 (종합 4 + 경제 9)
    # 2 = 포털 (Google 뉴스)
    if ($SourceId -ne "google") { return 1 }
    return 2
}

function Test-HeadlineDuplicate {
    param(
        [string]$NormA,
        [string[]]$TokensA,
        [string]$NormB,
        [string[]]$TokensB
    )
    if ($NormA.Length -ge 10 -and $NormB.Length -ge 10) {
        $pLen = [Math]::Min(14, [Math]::Min($NormA.Length, $NormB.Length))
        if ($NormA.Substring(0, $pLen) -eq $NormB.Substring(0, $pLen)) {
            return $true
        }
    }
    if ($TokensA.Count -lt 2 -or $TokensB.Count -lt 2) { return $false }

    $overlap = 0
    foreach ($t in $TokensA) {
        if ($TokensB -contains $t) { $overlap++ }
    }
    if ($overlap -lt 2) { return $false }

    $minCnt = [Math]::Min($TokensA.Count, $TokensB.Count)
    $containment = $overlap / [double]$minCnt
    $dice = (2.0 * $overlap) / [double]($TokensA.Count + $TokensB.Count)

    # Core-token overlap >= 55% (containment) or Dice >= 50%, or 3+ identical core keywords
    if ($containment -ge 0.55 -or $dice -ge 0.50 -or $overlap -ge 3) {
        return $true
    }
    return $false
}

# Sort candidates so original publishers & richer summaries ALWAYS win during deduplication
$OrderedCandidates = $AllArticles | Sort-Object -Property `
    @{Expression={ Get-PublisherPriority $_.sourceId }; Ascending=$true}, `
    @{Expression={ if ($_.hasRealDesc) { 0 } else { 1 } }; Ascending=$true}, `
    @{Expression={ if (-not [string]::IsNullOrWhiteSpace($_.image)) { 0 } else { 1 } }; Ascending=$true}, `
    @{Expression={ $_.sourceRank }; Ascending=$true}

$UniqueArticles = New-Object System.Collections.Generic.List[object]
$AcceptedMeta = New-Object System.Collections.Generic.List[object]
$MergedBoost = @{}
$DupDropped = 0

foreach ($art in $OrderedCandidates) {
    $norm = ($art.title -replace '[^가-힣a-zA-Z0-9]', '').ToLowerInvariant()
    $toks = @(Extract-Tokens $art.title | Select-Object -Unique)

    $dupIdx = -1
    for ($i = 0; $i -lt $AcceptedMeta.Count; $i++) {
        $ex = $AcceptedMeta[$i]
        if (Test-HeadlineDuplicate -NormA $norm -TokensA $toks -NormB $ex.norm -TokensB $ex.tokens) {
            $dupIdx = $i
            break
        }
    }

    if ($dupIdx -ge 0) {
        $DupDropped++
        $winnerId = $UniqueArticles[$dupIdx].id
        if (-not $MergedBoost.ContainsKey($winnerId)) { $MergedBoost[$winnerId] = 0 }
        $MergedBoost[$winnerId] += 4
        continue
    }

    $UniqueArticles.Add($art)
    $AcceptedMeta.Add([PSCustomObject]@{ norm = $norm; tokens = $toks })
}

Write-Host "`n중복·유사 기사 ${DupDropped}건 자동 병합(원문 언론사 우선) -> 최종 기사 $($UniqueArticles.Count)건" -ForegroundColor Cyan

# Update per-source stats to reflect deduplicated articles
foreach ($k in @($SourceStats.Keys)) { $SourceStats[$k] = 0 }
foreach ($art in $UniqueArticles) {
    $SourceStats[$art.sourceId] = ($SourceStats[$art.sourceId] + 1)
}

# ==============================================================================
# 8. Mutually Exclusive Topic Classification (종합 뉴스 vs 경제 — 제목 우선 정밀 분류)
# ==============================================================================
function Classify-ArticleTopic {
    param($Article)
    $title = [string]$Article.title
    $text = $title
    if ($Article.hasRealDesc -and $Article.sourceId -ne "google" -and -not [string]::IsNullOrWhiteSpace($Article.summary)) {
        $text += " " + $Article.summary
    }

    if (Test-IsEconomyHeadline $title) {
        if ($title -match '증시|코스피|코스닥|나스닥|다우|S&P|주가|주식|특징주|ETF|금리|연준|(?<![가-힣])한은|기준금리|환율|달러|원달러|엔화|비트코인|가상화폐|코인|채권|투자|배당|상장|IPO|자본시장|주주환원|자사주|사이드카|서킷브레이커|매수|매도|목표가|투자의견|은행|증권|펀드|금융|물가|인플레이션|GDP|성장률|OECD|경기침체|경기부양|경기회복|경기둔화|실적|영업이익|분기보고서|매출|순이익|어닝|신용|연금|국민연금') {
            return [PSCustomObject]@{ category = "economy"; topic = "금융·증시" }
        }
        if ($title -match '관세|무역|수출|수입|공급망|제재|통상|호르무즈|유가|원유|OPEC|정유사|외환|미중\s*무역|FTA') {
            return [PSCustomObject]@{ category = "economy"; topic = "글로벌·통상" }
        }
        if ($title -match '반도체|파운드리|메모리|HBM|낸드|D램|AI|인공지능|엔비디아|삼성전자|SK하이닉스|하이닉스|현대차|기아|배터리|전기차|로봇|빅테크|클라우드|데이터센터|인수|합병|M&A|스타트업|기업|경영|수주|공장|상장사|행동주의|이사회|바이오|조선|방산|(?<![가-힣])항공|유통|플랫폼|점유율') {
            return [PSCustomObject]@{ category = "economy"; topic = "산업·테크" }
        }
        if ($title -match '부동산|아파트|전세|월세|분양|재건축|청약|집값|주담대|대출|가계부채|상권|자영업|소상공인|최저임금|고용|일자리|세금|세수|예산|재정|소비|물류|소득|철도망|GTX|가격') {
            return [PSCustomObject]@{ category = "economy"; topic = "부동산·민생" }
        }
        return [PSCustomObject]@{ category = "economy"; topic = "경제·정책" }
    }

    # General News sub-categories (non-overlapping with economy)
    if ($text -match '대통령|국회|여야|민주당|국민의힘|정당|탄핵|계엄|내란|정치|선거|장관|의원|고발|학력|청문회|법원|재판|징역|감형|검찰|특검|중수청|기소|극좌|극우|정상회담|북중|외교|안보|유시민|한준호|나경원') {
        return [PSCustomObject]@{ category = "general"; topic = "정치·정책" }
    }
    if ($text -match 'AFC|K리그|승격|강등|실사단|골프|야구|축구|배구|농구|올림픽|서핑|김민재|원태인|구자욱|강민호|연예|아이돌|BTS|가수|배우|드라마|영화|콘서트|열애|결혼') {
        return [PSCustomObject]@{ category = "general"; topic = "스포츠·연예" }
    }
    if ($text -match '판다|송바오|육아|커피|여행|맛집|패션|롱패딩|슬리퍼|게임|GTA|전시|책|독서|건강|의료|날씨|호우|폭우|기상청|돌풍|캠핑|수능|학교|교육|로또') {
        return [PSCustomObject]@{ category = "general"; topic = "생활·문화" }
    }
    if ($text -match '미국|중국|일본|유럽|러시아|우크라이나|이란|이스라엘|중동|북한|트럼프|시진핑|해외|외신') {
        return [PSCustomObject]@{ category = "general"; topic = "국제" }
    }
    return [PSCustomObject]@{ category = "general"; topic = "사회" }
}

$EconomyCount = 0
$GeneralCount = 0
foreach ($art in $UniqueArticles) {
    $cls = Classify-ArticleTopic $art
    $art.category = $cls.category
    $art.categoryLabel = $cls.topic
    if ($cls.category -eq "economy") { $EconomyCount++ } else { $GeneralCount++ }
}
Write-Host "  -> 상호 배타적 주제 분류 완료: 종합 뉴스 ${GeneralCount}건 / 경제 ${EconomyCount}건" -ForegroundColor Cyan

# ==============================================================================
# 9. Reusable Keyword TOP 3 Engine (All News + Economy-Only)
# ==============================================================================
function Get-TopKeywords {
    param(
        $ArticleList,
        [bool]$BoostZum = $false
    )
    $kwScore = @{}
    $kwArticles = @{}
    $kwSources = @{}

    foreach ($art in $ArticleList) {
        $titleTokens = Extract-Tokens $art.title
        $sumTokens = if ($art.hasRealDesc -and $art.sourceId -ne "google") { Extract-Tokens $art.summary } else { @() }
        $artSeen = @{}

        foreach ($t in $titleTokens) {
            if (-not $kwScore.ContainsKey($t)) {
                $kwScore[$t] = 0
                $kwArticles[$t] = New-Object System.Collections.Generic.HashSet[string]
                $kwSources[$t] = New-Object System.Collections.Generic.HashSet[string]
            }
            $kwScore[$t] += 3
            [void]$kwArticles[$t].Add($art.id)
            [void]$kwSources[$t].Add($art.sourceName)
            $artSeen[$t] = $true
        }
        foreach ($t in $sumTokens) {
            if ($artSeen.ContainsKey($t)) { continue }
            if (-not $kwScore.ContainsKey($t)) {
                $kwScore[$t] = 0
                $kwArticles[$t] = New-Object System.Collections.Generic.HashSet[string]
                $kwSources[$t] = New-Object System.Collections.Generic.HashSet[string]
            }
            $kwScore[$t] += 1
            [void]$kwArticles[$t].Add($art.id)
            [void]$kwSources[$t].Add($art.sourceName)
            $artSeen[$t] = $true
        }
    }

    if ($BoostZum) {
        foreach ($zi in $ZumHotIssues) {
            $zTokens = Extract-Tokens $zi.keyword
            foreach ($zt in $zTokens) {
                if ($kwScore.ContainsKey($zt)) {
                    $kwScore[$zt] += 2
                }
            }
        }
    }

    $ranked = New-Object System.Collections.Generic.List[object]
    foreach ($k in $kwScore.Keys) {
        $aCount = $kwArticles[$k].Count
        $sCount = $kwSources[$k].Count
        $finalScore = $kwScore[$k] + ($aCount * 3) + ($sCount * 4)
        $ranked.Add([PSCustomObject]@{
            keyword = $k
            count = $aCount
            sourceCount = $sCount
            sources = @($kwSources[$k])
            score = $finalScore
        })
    }

    $topList = New-Object System.Collections.Generic.List[object]
    $sorted = $ranked | Sort-Object -Property @{Expression={$_.score}; Descending=$true}, @{Expression={$_.count}; Descending=$true}
    foreach ($cand in $sorted) {
        if ($cand.count -lt 2 -and $topList.Count -lt 3 -and $sorted.Count -gt 10) { continue }
        $overlap = $false
        foreach ($picked in $topList) {
            if ($cand.keyword.Contains($picked.keyword) -or $picked.keyword.Contains($cand.keyword)) {
                $overlap = $true
                break
            }
        }
        if (-not $overlap) {
            $topList.Add([PSCustomObject]@{
                rank = $topList.Count + 1
                keyword = $cand.keyword
                count = $cand.count
                sourceCount = $cand.sourceCount
                sources = $cand.sources
                score = $cand.score
            })
        }
        if ($topList.Count -ge 3) { break }
    }

    if ($topList.Count -lt 3) {
        foreach ($cand in $sorted) {
            $exists = $false
            foreach ($p in $topList) { if ($p.keyword -eq $cand.keyword) { $exists = $true; break } }
            if (-not $exists) {
                $topList.Add([PSCustomObject]@{
                    rank = $topList.Count + 1
                    keyword = $cand.keyword
                    count = $cand.count
                    sourceCount = $cand.sourceCount
                    sources = $cand.sources
                    score = $cand.score
                })
            }
            if ($topList.Count -ge 3) { break }
        }
    }
    return $topList
}

$TopKeywords = Get-TopKeywords -ArticleList $UniqueArticles -BoostZum $false
$EconomyArticles = @($UniqueArticles | Where-Object { $_.category -eq "economy" })
$EconomyTopKeywords = Get-TopKeywords -ArticleList $EconomyArticles -BoostZum $false

# 9개 매체 교차 언급 기반 '실시간 통합 이슈' 상위 9개 산출 (다매체 공통 언급에 강한 가중치)
function Get-IntegratedIssues {
    param($AllRawArticles, [int]$Limit = 9)
    $kwTitleWeight = @{}
    $kwArticles = @{}
    $kwSources = @{}

    foreach ($art in $AllRawArticles) {
        $titleTokens = Extract-Tokens $art.title
        $sumTokens = if ($art.hasRealDesc -and $art.sourceId -ne "google") { Extract-Tokens $art.summary } else { @() }
        $artSeen = @{}

        foreach ($t in $titleTokens) {
            if (-not $kwTitleWeight.ContainsKey($t)) {
                $kwTitleWeight[$t] = 0
                $kwArticles[$t] = New-Object System.Collections.Generic.HashSet[string]
                $kwSources[$t] = New-Object System.Collections.Generic.HashSet[string]
            }
            $kwTitleWeight[$t] += 3
            [void]$kwArticles[$t].Add($art.id)
            [void]$kwSources[$t].Add($art.sourceName)
            $artSeen[$t] = $true
        }
        foreach ($t in $sumTokens) {
            if ($artSeen.ContainsKey($t)) { continue }
            if (-not $kwTitleWeight.ContainsKey($t)) {
                $kwTitleWeight[$t] = 0
                $kwArticles[$t] = New-Object System.Collections.Generic.HashSet[string]
                $kwSources[$t] = New-Object System.Collections.Generic.HashSet[string]
            }
            $kwTitleWeight[$t] += 1
            [void]$kwArticles[$t].Add($art.id)
            [void]$kwSources[$t].Add($art.sourceName)
            $artSeen[$t] = $true
        }
    }

    $ranked = New-Object System.Collections.Generic.List[object]
    foreach ($k in $kwTitleWeight.Keys) {
        $aCount = $kwArticles[$k].Count
        $sCount = $kwSources[$k].Count
        # Strongly prioritize cross-outlet consensus (sourceCount >= 2); penalize single-outlet repetition
        $crossScore = if ($sCount -ge 2) {
            ($sCount * $sCount * 14) + ($aCount * 3) + $kwTitleWeight[$k]
        } else {
            [int](($aCount * 2 + $kwTitleWeight[$k]) * 0.35)
        }
        $ranked.Add([PSCustomObject]@{
            keyword = $k
            count = $aCount
            sourceCount = $sCount
            sources = @($kwSources[$k])
            score = $crossScore
        })
    }

    $sorted = $ranked | Sort-Object -Property @{Expression={$_.sourceCount}; Descending=$true}, @{Expression={$_.score}; Descending=$true}, @{Expression={$_.count}; Descending=$true}
    $picked = New-Object System.Collections.Generic.List[object]
    foreach ($cand in $sorted) {
        $overlap = $false
        foreach ($p in $picked) {
            if ($cand.keyword.Contains($p.keyword) -or $p.keyword.Contains($cand.keyword)) {
                $overlap = $true
                break
            }
        }
        if ($overlap) { continue }
        $picked.Add([PSCustomObject]@{
            rank = $picked.Count + 1
            keyword = $cand.keyword
            count = $cand.count
            sourceCount = $cand.sourceCount
            sources = $cand.sources
            url = "https://news.google.com/search?q=" + [System.Uri]::EscapeDataString($cand.keyword) + "&hl=ko&gl=KR&ceid=KR:ko"
        })
        if ($picked.Count -ge $Limit) { break }
    }
    return $picked
}

$IntegratedIssues = Get-IntegratedIssues -AllRawArticles $AllArticles -Limit 9

$Top3Names = @($TopKeywords | ForEach-Object { $_.keyword })
$EcoTop3Names = @($EconomyTopKeywords | ForEach-Object { $_.keyword })
$IssueNames = @($IntegratedIssues | ForEach-Object { "$($_.keyword)($($_.sourceCount)매체)" })
Write-Host ("  -> 전체 핵심 키워드 TOP 3: " + ($Top3Names -join ", ")) -ForegroundColor Magenta
Write-Host ("  -> 경제 키워드 TOP 3: " + ($EcoTop3Names -join ", ")) -ForegroundColor DarkCyan
Write-Host ("  -> 14개 매체 통합 이슈: " + ($IssueNames -join " · ")) -ForegroundColor Yellow

# Build one-line market/economy briefing caption
$TopEcoSectors = @($EconomyArticles | Group-Object categoryLabel | Sort-Object Count -Descending | Select-Object -First 2)
$SectorPhrase = ($TopEcoSectors | ForEach-Object { "$($_.Name)($($_.Count)건)" }) -join " 및 "
$EconomyBriefLine = if ($EcoTop3Names.Count -gt 0 -and $SectorPhrase) {
    "오늘 경제 뉴스 ${EconomyCount}건은 '$($EcoTop3Names -join ' · ')' 키워드를 축으로 $SectorPhrase 이슈가 시장의 핵심 흐름을 이끌고 있습니다."
} else {
    "오늘 수집된 경제 핵심 기사 ${EconomyCount}건의 주요 키워드 요약입니다."
}

# Tag each article with matched keywords & compute editorialScore
foreach ($art in $UniqueArticles) {
    $matchedKws = New-Object System.Collections.Generic.List[string]
    $artText = $art.title + " " + $art.summary
    $refKws = if ($art.category -eq "economy") { $EconomyTopKeywords } else { $TopKeywords }
    foreach ($tk in $refKws) {
        if ($artText.Contains($tk.keyword)) {
            $matchedKws.Add($tk.keyword)
        }
    }
    $artTokens = Extract-Tokens $art.title
    foreach ($at in $artTokens) {
        if (-not $matchedKws.Contains($at) -and $at.Length -ge 2) {
            $matchedKws.Add($at)
        }
        if ($matchedKws.Count -ge 3) { break }
    }
    $art.keywords = @($matchedKws)

    $score = [Math]::Max(0, 22 - ($art.sourceRank * 2))
    foreach ($tk in $TopKeywords) {
        if ($art.title.Contains($tk.keyword)) { $score += 9 }
        elseif ($art.summary.Contains($tk.keyword)) { $score += 4 }
    }
    if ($MergedBoost.ContainsKey($art.id)) { $score += $MergedBoost[$art.id] }
    if ((Get-PublisherPriority $art.sourceId) -eq 1) { $score += 4 }
    if ($art.category -eq "economy") { $score += 3 }
    if (-not [string]::IsNullOrWhiteSpace($art.image)) { $score += 5 }
    if ($art.summary.Length -ge 110) { $score += 4 }
    $art.editorialScore = $score
}

# Build balanced Integrated Top 10 (original publishers prioritized first)
$Top10 = New-Object System.Collections.Generic.List[object]
$PickedIds = @{}
$PerSourceCount = @{}
$SourceOrder = @("joongang", "chosun", "donga", "yna", "mk", "hankyung", "chosunbiz", "sedaily", "mt", "edaily", "herald", "asiae", "fnnews", "google")

function Is-TopicDuplicate {
    param([string]$TitleA, $ExistingList)
    $tokA = @(Extract-Tokens $TitleA | Select-Object -Unique)
    if ($tokA.Count -lt 2) { return $false }
    foreach ($ex in $ExistingList) {
        $tokB = @(Extract-Tokens $ex.title | Select-Object -Unique)
        $overlap = 0
        foreach ($t in $tokA) {
            if ($tokB -contains $t) { $overlap++ }
        }
        if ($overlap -ge 3 -or ($tokA.Count -le 4 -and $overlap -ge 2)) {
            return $true
        }
    }
    return $false
}

foreach ($sid in $SourceOrder) {
    if ($Top10.Count -ge 10) { break }
    $candidates = $UniqueArticles | Where-Object { $_.sourceId -eq $sid } | Sort-Object -Property @{Expression={$_.editorialScore}; Descending=$true}, @{Expression={$_.sourceRank}; Ascending=$true}
    $best = $null
    foreach ($c in $candidates) {
        if (-not (Is-TopicDuplicate $c.title $Top10)) {
            $best = $c
            break
        }
    }
    if (-not $best) { $best = $candidates | Select-Object -First 1 }
    if ($best) {
        $Top10.Add($best)
        $PickedIds[$best.id] = $true
        $PerSourceCount[$sid] = 1
    }
}

$RemainingSorted = $UniqueArticles | Where-Object { -not $PickedIds.ContainsKey($_.id) } | Sort-Object -Property @{Expression={$_.editorialScore}; Descending=$true}, @{Expression={$_.sourceRank}; Ascending=$true}
foreach ($cand in $RemainingSorted) {
    if ($Top10.Count -ge 10) { break }
    $sc = if ($PerSourceCount.ContainsKey($cand.sourceId)) { $PerSourceCount[$cand.sourceId] } else { 0 }
    if ($sc -ge 3) { continue }
    if (Is-TopicDuplicate $cand.title $Top10) { continue }
    $Top10.Add($cand)
    $PickedIds[$cand.id] = $true
    $PerSourceCount[$cand.sourceId] = $sc + 1
}

# Sort final Top 10: put an article with an image & high editorialScore as #1 Cover Story!
$Top10Final = @($Top10 | Sort-Object -Property @{Expression={ if ($_.image) { $_.editorialScore + 8 } else { $_.editorialScore } }; Descending=$true})
for ($i = 0; $i -lt $Top10Final.Count; $i++) {
    $Top10Final[$i].topRank = $i + 1
}

# ==============================================================================
# 10. Save JSON + Archive + Offline JS Bundle
# ==============================================================================
$SourceStatsObj = New-Object PSObject -Property $SourceStats
$MetaObj = [PSCustomObject]@{
    date = $DateStr
    displayDate = "$DisplayDate ($DayKor)"
    updatedAt = $UpdatedAt
    edition = "Vol. " + $Now.ToString("yy.MM.dd")
    totalCollected = $UniqueArticles.Count
    duplicatesRemoved = $DupDropped
    generalCount = $GeneralCount
    economyCount = $EconomyCount
    topCount = $Top10Final.Count
    economyBrief = $EconomyBriefLine
    sourceStats = $SourceStatsObj
}
$Payload = New-Object PSObject -Property ([ordered]@{
    meta = $MetaObj
    topKeywords = @($TopKeywords)
    economyTopKeywords = @($EconomyTopKeywords)
    integratedIssues = @($IntegratedIssues)
    top10 = @($Top10Final)
    articles = @($UniqueArticles.ToArray())
})

$JsonText = $Payload | ConvertTo-Json -Depth 8

$LatestJsonPath = Join-Path $OutDir "latest.json"
$ArchiveJsonPath = Join-Path $ArchiveDir "$DateStr.json"
$LatestJsPath = Join-Path $OutDir "latest.js"
$ArchiveIndexPath = Join-Path $OutDir "archive_index.json"

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($LatestJsonPath, $JsonText, $Utf8NoBom)
[System.IO.File]::WriteAllText($ArchiveJsonPath, $JsonText, $Utf8NoBom)
[System.IO.File]::WriteAllText($LatestJsPath, "window.__DAILY_BRIEF_DATA__ = " + $JsonText + ";", $Utf8NoBom)

# Update archive index
$ArchiveFiles = Get-ChildItem -Path $ArchiveDir -Filter "*.json" | Sort-Object Name -Descending | Select-Object -First 30
$ArchiveList = @()
foreach ($af in $ArchiveFiles) {
    $dKey = [System.IO.Path]::GetFileNameWithoutExtension($af.Name)
    $ArchiveList += [PSCustomObject]@{
        date = $dKey
        file = "data/archive/$($af.Name)"
    }
}
$ArchiveIdxJson = ConvertTo-Json -InputObject @($ArchiveList) -Depth 4
[System.IO.File]::WriteAllText($ArchiveIndexPath, $ArchiveIdxJson, $Utf8NoBom)

Write-Host "`n==================================================" -ForegroundColor Green
Write-Host " 수집 완료! 저장 위치: $LatestJsonPath" -ForegroundColor Green
Write-Host " Top 10 구성 완료 / 전체 기사 $($UniqueArticles.Count)건 / 키워드: $($Top3Names -join ' · ')" -ForegroundColor Green
Write-Host "==================================================" -ForegroundColor Green

if ($env:GITHUB_ACTIONS -ne "true") {
    $RecordScript = Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) "record_update.ps1"
    if (Test-Path $RecordScript) {
        try {
            & $RecordScript -OutDir $OutDir -Trigger "local" -Status "SUCCESS" -Note "로컬 PC 수집"
        } catch {
            Write-Warning "업데이트 기록 시트 갱신 중 경고: $($_.Exception.Message)"
        }
    }
}
