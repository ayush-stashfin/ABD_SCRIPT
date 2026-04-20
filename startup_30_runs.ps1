$PACKAGE = "com.stashfin.android.debug"
$TARGET_ACTIVITY = "HomeActivity"
$ITERATIONS = 30   # change to 40 if needed

$RESULTS = @()

function Get-Timestamp($line) {
    if ($line -match "(\d\d-\d\d \d\d:\d\d:\d\d\.\d\d\d)") {
        return [DateTime]::ParseExact($matches[1], "MM-dd HH:mm:ss.fff", $null)
    }
    return $null
}

function Launch-And-Measure {
    adb logcat -c | Out-Null
    adb shell monkey -p $PACKAGE -c android.intent.category.LAUNCHER 1 > $null 2>&1

    $startTs = $null

    for ($i = 0; $i -lt 20; $i++) {
        Start-Sleep -Milliseconds 300
        $logs = adb logcat -d

        # Capture START timestamp (for Hot)
        if (-not $startTs) {
            $startLine = $logs | Select-String "START .*${TARGET_ACTIVITY}"
            if ($startLine) {
                $startTs = Get-Timestamp $startLine.ToString()
            }
        }

        # Displayed = Cold/Warm
        $displayed = $logs | Select-String "Displayed .*${TARGET_ACTIVITY}"
        if ($displayed -match "\+([0-9]+s[0-9]+ms|[0-9]+ms)") {
            return @{
                Mode = "DISPLAYED"
                Time = [int]($matches[1] -replace '[^\d]', '')
            }
        }

        # Resumed = Hot
        if ($startTs) {
            $resumed = $logs | Select-String "Resumed .*${TARGET_ACTIVITY}"
            if ($resumed) {
                $endTs = Get-Timestamp $resumed.ToString()
                if ($endTs) {
                    return @{
                        Mode = "RESUMED"
                        Time = [Math]::Round(($endTs - $startTs).TotalMilliseconds)
                    }
                }
            }
        }
    }

    return @{ Mode = "UNKNOWN"; Time = "NA" }
}

Write-Host "=============================================================="
Write-Host " ITERATION-WISE COLD / WARM / HOT (NUMERIC, CONTROLLED)"
Write-Host "=============================================================="

for ($iter = 1; $iter -le $ITERATIONS; $iter++) {

    Write-Host "`nIteration $iter"

    # ---------------- COLD ----------------
    adb shell am force-stop $PACKAGE | Out-Null
    adb shell settings put global always_finish_activities 0 | Out-Null

    $cold = Launch-And-Measure
    $RESULTS += [PSCustomObject]@{
        Iteration = $iter
        StartType = "COLD"
        TimeMs    = $cold.Time
    }
    Write-Host "  Cold : $($cold.Time) ms"

    Start-Sleep -Seconds 2

    # ---------------- WARM ----------------
    adb shell settings put global always_finish_activities 1 | Out-Null
    adb shell input keyevent 3 | Out-Null

    $warm = Launch-And-Measure
    $RESULTS += [PSCustomObject]@{
        Iteration = $iter
        StartType = "WARM"
        TimeMs    = $warm.Time
    }
    Write-Host "  Warm : $($warm.Time) ms"

    Start-Sleep -Seconds 2

    # ---------------- HOT ----------------
    adb shell settings put global always_finish_activities 0 | Out-Null
    adb shell input keyevent 3 | Out-Null

    $hot = Launch-And-Measure
    $RESULTS += [PSCustomObject]@{
        Iteration = $iter
        StartType = "HOT"
        TimeMs    = $hot.Time
    }
    Write-Host "  Hot  : $($hot.Time) ms"

    # -------- RESET AFTER ITERATION --------
    adb shell settings put global always_finish_activities 0 | Out-Null

    Start-Sleep -Seconds 3
}

# Final safety reset
adb shell settings put global always_finish_activities 0 | Out-Null

# Export CSV
$csvPath = "C:\adb-scripts\startup_30_iterations_numeric.csv"
$RESULTS | Export-Csv $csvPath -NoTypeInformation

Write-Host "`n=============================================================="
Write-Host " Results saved to: $csvPath"
Write-Host "=============================================================="
