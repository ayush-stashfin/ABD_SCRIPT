$PACKAGE = "com.stashfin.android.debug"

$SPLASH_FULL = "Displayed com.stashfin.android.debug/com.stashfin.android.activity.NewSplashScreen"
$HOME_FULL   = "Displayed com.stashfin.android.debug/com.stashfin.android.activity.HomeActivity"

$ITERATIONS = 10

Write-Host "=============================================="
Write-Host " COLD START (USER-PERCEIVED) IN SECONDS"
Write-Host "=============================================="

for ($i = 1; $i -le $ITERATIONS; $i++) {

    adb wait-for-device

    adb shell am force-stop $PACKAGE | Out-Null
    adb logcat -c | Out-Null

    adb shell monkey -p $PACKAGE -c android.intent.category.LAUNCHER 1 > $null 2>&1

    $splashMs = $null
    $homeMs = $null

    for ($j = 0; $j -lt 30; $j++) {
        Start-Sleep -Milliseconds 300
        $logs = adb logcat -d

        if (-not $splashMs) {
            $splashLine = $logs | Select-String -SimpleMatch $SPLASH_FULL
            if ($splashLine -match "\+([0-9]+)ms") {
                $splashMs = [int]$matches[1]
            }
            elseif ($splashLine -match "\+([0-9]+)s([0-9]+)ms") {
                $splashMs = ([int]$matches[1] * 1000) + [int]$matches[2]
            }
        }

        if (-not $homeMs) {
            $homeLine = $logs | Select-String -SimpleMatch $HOME_FULL
            if ($homeLine -match "\+([0-9]+)ms") {
                $homeMs = [int]$matches[1]
            }
            elseif ($homeLine -match "\+([0-9]+)s([0-9]+)ms") {
                $homeMs = ([int]$matches[1] * 1000) + [int]$matches[2]
            }
        }

        if ($homeMs) { break }
    }

    if ($splashMs -and $homeMs) {
        $totalMs = $splashMs + $homeMs
    }
    elseif ($homeMs) {
        $totalMs = $homeMs
    }
    else {
        $totalMs = $null
    }

    if ($totalMs) {
        $seconds = [Math]::Round($totalMs / 1000, 2)
        Write-Host "Iteration $i : $seconds seconds (Cold Start)"
    } else {
        Write-Host "Iteration $i : Not captured"
    }

    Start-Sleep -Seconds 3
}

Write-Host "=============================================="
Write-Host " DONE"
Write-Host "=============================================="
