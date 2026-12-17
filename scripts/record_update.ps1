# ==============================================================================
# THE DAILY TEN NEWS by Yujin — 자동 업데이트 기록 & 누락 시간 체크 시트 생성기
# Outputs (in data/):
#   1. data/update_log.csv     — 매 실행 상세 이력 (Excel / Google Sheets 호환)
#   2. data/update_matrix.csv  — 날짜 x 06~22시 체크 매트릭스 (누락 시간 한눈에 확인)
#   3. data/update_status.json — 웹 현황 시트(status.html)용 JSON
# Zero external dependencies — compatible with Windows PowerShell 5.1 & pwsh 7+
# ==============================================================================

param(
    [string]$OutDir = "",
    [string]$Trigger = "manual",
    [string]$ScheduledCron = "",
    [string]$Status = "SUCCESS",
    [int]$DurationSec = 0,
    [string]$Note = "",
    [switch]$RebuildOnly
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($OutDir)) {
    $ScriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
    $ProjectRoot = Split-Path -Parent $ScriptRoot
    $OutDir = Join-Path $ProjectRoot "data"
}

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$KstZone = [System.TimeZoneInfo]::FindSystemTimeZoneById("Korea Standard Time")
$Now = [System.TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow, $KstZone)
$TodayStr = $Now.ToString("yyyy-MM-dd")
$RecordedAt = $Now.ToString("yyyy-MM-dd HH:mm:ss")
$HourSlot = $Now.Hour

$LogCsvPath = Join-Path $OutDir "update_log.csv"
$MatrixCsvPath = Join-Path $OutDir "update_matrix.csv"
$StatusJsonPath = Join-Path $OutDir "update_status.json"
$LatestJsonPath = Join-Path $OutDir "latest.json"

$StartHour = 6
$EndHour = 22
$TargetHours = $StartHour..$EndHour  # 06..22 (17 slots/day)

function Escape-Csv {
    param([string]$Val)
    if ($null -eq $Val) { return "" }
    $s = [string]$Val
    if ($s.Contains(",") -or $s.Contains('"') -or $s.Contains("`n") -or $s.Contains("`r")) {
        return '"' + $s.Replace('"', '""') + '"'
    }
    return $s
}

function Normalize-TriggerLabel {
    param([string]$Trig)
    switch ($Trig) {
        "schedule" { return "schedule" }
        "workflow_dispatch" { return "manual" }
        "manual" { return "manual" }
        "local" { return "local" }
        "backfill" { return "legacy_schedule" }
        default { return $Trig }
    }
}

# 1. Load existing log rows
$Rows = New-Object System.Collections.Generic.List[object]
if (Test-Path $LogCsvPath) {
    try {
        $imported = Import-Csv -Path $LogCsvPath -Encoding UTF8
        foreach ($r in $imported) {
            if ([string]::IsNullOrWhiteSpace($r.recorded_at_kst)) { continue }
            $hInt = 0
            [void][int]::TryParse([string]$r.hour_slot, [ref]$hInt)
            $totInt = 0; [void][int]::TryParse([string]$r.total_articles, [ref]$totInt)
            $genInt = 0; [void][int]::TryParse([string]$r.general_count, [ref]$genInt)
            $ecoInt = 0; [void][int]::TryParse([string]$r.economy_count, [ref]$ecoInt)
            $dupInt = 0; [void][int]::TryParse([string]$r.duplicates_removed, [ref]$dupInt)
            $durInt = 0; [void][int]::TryParse([string]$r.duration_sec, [ref]$durInt)

            $Rows.Add([PSCustomObject]@{
                recorded_at_kst    = [string]$r.recorded_at_kst
                date               = [string]$r.date
                hour_slot          = $hInt
                trigger            = [string]$r.trigger
                scheduled_cron     = [string]$r.scheduled_cron
                status             = [string]$r.status
                total_articles     = $totInt
                general_count      = $genInt
                economy_count      = $ecoInt
                duplicates_removed = $dupInt
                duration_sec       = $durInt
                note               = [string]$r.note
            })
        }
    } catch {
        Write-Warning "Failed to read existing update_log.csv: $($_.Exception.Message)"
    }
}

# 2. Append new execution entry unless RebuildOnly
if (-not $RebuildOnly) {
    $totalArt = 0
    $genCnt = 0
    $ecoCnt = 0
    $dupCnt = 0

    if ($Status -eq "SUCCESS" -and (Test-Path $LatestJsonPath)) {
        try {
            $latestObj = Get-Content -Path $LatestJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($latestObj.meta) {
                $totalArt = [int]$latestObj.meta.totalCollected
                $genCnt   = [int]$latestObj.meta.generalCount
                $ecoCnt   = [int]$latestObj.meta.economyCount
                $dupCnt   = [int]$latestObj.meta.duplicatesRemoved
            }
        } catch {
            Write-Warning "Could not read latest.json metrics: $($_.Exception.Message)"
        }
    }

    $normTrig = Normalize-TriggerLabel $Trigger
    $finalNote = $Note
    if ([string]::IsNullOrWhiteSpace($finalNote)) {
        if ($Status -eq "SUCCESS") {
            $finalNote = "정상 수집 완료"
        } else {
            $finalNote = "수집 실패 (Actions 로그 확인 필요)"
        }
    }

    $Rows.Add([PSCustomObject]@{
        recorded_at_kst    = $RecordedAt
        date               = $TodayStr
        hour_slot          = $HourSlot
        trigger            = $normTrig
        scheduled_cron     = $ScheduledCron
        status             = $Status.ToUpper()
        total_articles     = $totalArt
        general_count      = $genCnt
        economy_count      = $ecoCnt
        duplicates_removed = $dupCnt
        duration_sec       = $DurationSec
        note               = $finalNote
    })
}

# 3. Keep last 90 days & deduplicate identical timestamps, sort newest first
$CutoffDate = $Now.AddDays(-90).ToString("yyyy-MM-dd")
$SeenKey = @{}
$FilteredRows = New-Object System.Collections.Generic.List[object]
foreach ($r in ($Rows | Sort-Object -Property recorded_at_kst -Descending)) {
    if ($r.date -lt $CutoffDate) { continue }
    $k = "$($r.recorded_at_kst)|$($r.trigger)|$($r.status)"
    if ($SeenKey.ContainsKey($k)) { continue }
    $SeenKey[$k] = $true
    $FilteredRows.Add($r)
}

# 4. Write update_log.csv (UTF-8 with BOM for Excel/Google Sheets)
$Utf8Bom = New-Object System.Text.UTF8Encoding($true)
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$LogLines = New-Object System.Collections.Generic.List[string]
$LogLines.Add("recorded_at_kst,date,hour_slot,trigger,scheduled_cron,status,total_articles,general_count,economy_count,duplicates_removed,duration_sec,note")
foreach ($r in $FilteredRows) {
    $hPad = "{0:D2}" -f [int]$r.hour_slot
    $line = @(
        (Escape-Csv $r.recorded_at_kst),
        (Escape-Csv $r.date),
        (Escape-Csv $hPad),
        (Escape-Csv $r.trigger),
        (Escape-Csv $r.scheduled_cron),
        (Escape-Csv $r.status),
        [string]$r.total_articles,
        [string]$r.general_count,
        [string]$r.economy_count,
        [string]$r.duplicates_removed,
        [string]$r.duration_sec,
        (Escape-Csv $r.note)
    ) -join ","
    $LogLines.Add($line)
}
[System.IO.File]::WriteAllText($LogCsvPath, ($LogLines -join "`r`n") + "`r`n", $Utf8Bom)

# 5. Build Date x Hour (06~22) Check Matrix
$AllDatesSet = New-Object System.Collections.Generic.HashSet[string]
[void]$AllDatesSet.Add($TodayStr)
foreach ($r in $FilteredRows) {
    if (-not [string]::IsNullOrWhiteSpace($r.date)) {
        [void]$AllDatesSet.Add($r.date)
    }
}
$SortedDates = @($AllDatesSet | Sort-Object -Descending | Select-Object -First 30)

$MatrixHeaderCols = New-Object System.Collections.Generic.List[string]
$MatrixHeaderCols.Add("날짜")
foreach ($h in $TargetHours) {
    $MatrixHeaderCols.Add(("{0:D2}시" -f $h))
}
$MatrixHeaderCols.Add("기타시간")
$MatrixHeaderCols.Add("완료수")
$MatrixHeaderCols.Add("경과목표")
$MatrixHeaderCols.Add("누락수")
$MatrixHeaderCols.Add("누락시간")
$MatrixHeaderCols.Add("최근업데이트")

$MatrixLines = New-Object System.Collections.Generic.List[string]
$MatrixLines.Add(($MatrixHeaderCols -join ","))

$DaysJsonList = New-Object System.Collections.Generic.List[object]

foreach ($d in $SortedDates) {
    $dayRows = @($FilteredRows | Where-Object { $_.date -eq $d })
    $isToday = ($d -eq $TodayStr)
    $isPastDay = ($d -lt $TodayStr)

    $rowCsvCols = New-Object System.Collections.Generic.List[string]
    $rowCsvCols.Add($d)

    $slotsOrdered = [ordered]@{}
    $successCount = 0
    $expectedCount = 0
    $missedCount = 0
    $missedLabels = New-Object System.Collections.Generic.List[string]
    $missedHoursInt = New-Object System.Collections.Generic.List[int]

    foreach ($h in $TargetHours) {
        $hKey = "{0:D2}" -f $h
        $slotRows = @($dayRows | Where-Object { [int]$_.hour_slot -eq $h } | Sort-Object -Property recorded_at_kst -Descending)
        $succRows = @($slotRows | Where-Object { $_.status -eq "SUCCESS" })
        $failRows = @($slotRows | Where-Object { $_.status -ne "SUCCESS" })

        $slotPassed = $false
        if ($isPastDay) {
            $slotPassed = $true
        } elseif ($isToday) {
            if ($h -lt $Now.Hour) {
                $slotPassed = $true
            } elseif ($h -eq $Now.Hour -and $Now.Minute -ge 50) {
                $slotPassed = $true
            }
        }

        if ($succRows.Count -gt 0) {
            $latest = $succRows[0]
            $hhmm = if ($latest.recorded_at_kst.Length -ge 16) { $latest.recorded_at_kst.Substring(11, 5) } else { "" }
            $rowCsvCols.Add((Escape-Csv "O ($hhmm)"))
            $successCount++
            $expectedCount++
            $slotsOrdered[$hKey] = [ordered]@{
                status   = "ok"
                time     = $hhmm
                count    = $succRows.Count
                trigger  = $latest.trigger
                articles = $latest.total_articles
            }
        } elseif ($failRows.Count -gt 0) {
            $latest = $failRows[0]
            $hhmm = if ($latest.recorded_at_kst.Length -ge 16) { $latest.recorded_at_kst.Substring(11, 5) } else { "" }
            $rowCsvCols.Add((Escape-Csv "FAIL ($hhmm)"))
            $expectedCount++
            $missedCount++
            $missedLabels.Add("${hKey}시(실패)")
            $missedHoursInt.Add($h)
            $slotsOrdered[$hKey] = [ordered]@{
                status   = "fail"
                time     = $hhmm
                count    = $failRows.Count
                trigger  = $latest.trigger
                articles = 0
            }
        } elseif ($slotPassed) {
            $rowCsvCols.Add("X")
            $expectedCount++
            $missedCount++
            $missedLabels.Add("${hKey}시")
            $missedHoursInt.Add($h)
            $slotsOrdered[$hKey] = [ordered]@{
                status   = "missed"
                time     = ""
                count    = 0
                trigger  = ""
                articles = 0
            }
        } else {
            $rowCsvCols.Add("-")
            $slotsOrdered[$hKey] = [ordered]@{
                status   = "pending"
                time     = ""
                count    = 0
                trigger  = ""
                articles = 0
            }
        }
    }

    # Off-hours (before 06:00 or after 22:59)
    $offRows = @($dayRows | Where-Object { ([int]$_.hour_slot -lt $StartHour -or [int]$_.hour_slot -gt $EndHour) -and $_.status -eq "SUCCESS" } | Sort-Object -Property recorded_at_kst)
    $offTimes = @()
    foreach ($orow in $offRows) {
        if ($orow.recorded_at_kst.Length -ge 16) {
            $offTimes += $orow.recorded_at_kst.Substring(11, 5)
        }
    }
    $offTimesUnique = @($offTimes | Select-Object -Unique)
    $offDisplay = if ($offTimesUnique.Count -gt 0) { $offTimesUnique -join " / " } else { "-" }

    $lastSucc = $dayRows | Where-Object { $_.status -eq "SUCCESS" } | Sort-Object -Property recorded_at_kst -Descending | Select-Object -First 1
    $lastUpdatedDay = if ($lastSucc) { $lastSucc.recorded_at_kst.Substring(0, [Math]::Min(16, $lastSucc.recorded_at_kst.Length)) } else { "-" }
    $missedStr = if ($missedLabels.Count -gt 0) { $missedLabels -join " / " } else { "없음" }

    $rowCsvCols.Add((Escape-Csv $offDisplay))
    $rowCsvCols.Add([string]$successCount)
    $rowCsvCols.Add([string]$expectedCount)
    $rowCsvCols.Add([string]$missedCount)
    $rowCsvCols.Add((Escape-Csv $missedStr))
    $rowCsvCols.Add((Escape-Csv $lastUpdatedDay))

    $MatrixLines.Add(($rowCsvCols -join ","))

    $DaysJsonList.Add([ordered]@{
        date          = $d
        slots         = $slotsOrdered
        offHours      = @($offTimesUnique)
        successCount  = $successCount
        expectedCount = $expectedCount
        missedCount   = $missedCount
        missedHours   = @($missedHoursInt.ToArray())
        lastUpdated   = $lastUpdatedDay
    })
}

[System.IO.File]::WriteAllText($MatrixCsvPath, ($MatrixLines -join "`r`n") + "`r`n", $Utf8Bom)

# 6. Write update_status.json (UTF-8 without BOM)
$RecentLogs = New-Object System.Collections.Generic.List[object]
foreach ($r in ($FilteredRows | Select-Object -First 120)) {
    $RecentLogs.Add([ordered]@{
        recordedAtKst     = $r.recorded_at_kst
        date              = $r.date
        hourSlot          = [int]$r.hour_slot
        trigger           = $r.trigger
        scheduledCron     = $r.scheduled_cron
        status            = $r.status
        totalArticles     = [int]$r.total_articles
        generalCount      = [int]$r.general_count
        economyCount      = [int]$r.economy_count
        duplicatesRemoved = [int]$r.duplicates_removed
        durationSec       = [int]$r.duration_sec
        note              = $r.note
    })
}

$StatusPayload = [ordered]@{
    generatedAt = $Now.ToString("yyyy-MM-dd HH:mm:ss")
    timezone    = "Asia/Seoul (KST)"
    schedule    = [ordered]@{
        startHour  = $StartHour
        endHour    = $EndHour
        minute     = 5
        totalSlots = $TargetHours.Count
        label      = "매일 06:05 ~ 22:05 KST (1시간 간격 · 하루 17회)"
        crons      = @("5 21-23 * * *", "5 0-13 * * *")
    }
    days        = @($DaysJsonList.ToArray())
    recentLogs  = @($RecentLogs.ToArray())
}

$StatusJson = $StatusPayload | ConvertTo-Json -Depth 8
[System.IO.File]::WriteAllText($StatusJsonPath, $StatusJson, $Utf8NoBom)

Write-Host "[record_update] Updated log ($($FilteredRows.Count) rows), matrix ($($SortedDates.Count) days), and status JSON." -ForegroundColor Green
