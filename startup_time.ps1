[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$PACKAGE = "com.stashfin.android"
$LAUNCHER_ACTIVITY = ".AppIconPrimary"
$ITERATIONS = 10

Write-Host "=============================================="
Write-Host " TRUE COLD START TIME (Stashfin)"
Write-Host "=============================================="

for ($i = 1; $i -le $ITERATIONS; $i++) {

    # Force stop
    adb shell am force-stop $PACKAGE | Out-Null

    # Wait until app process is REALLY gone
    for ($k = 0; $k -lt 10; $k++) {
        $appPid = adb shell pidof $PACKAGE
        if (-not $appPid) { break }
        Start-Sleep -Milliseconds 300
    }

    adb logcat -c | Out-Null

    # Cold start
    $raw = adb shell am start -W -n "$PACKAGE/$LAUNCHER_ACTIVITY"
    $output = $raw -join "`n"

    if ($output -match "TotalTime:\s*(\d+)") {
        $ms = [int]$matches[1]
        $sec = [Math]::Round($ms / 1000, 2)
        Write-Host "Iteration $i : $sec sec (Cold)"
    }
    else {
        Write-Host "Iteration $i : Timing not found"
        Write-Host $output
    }

    # Cool-down
    Start-Sleep -Seconds 5
}

Write-Host "=============================================="
Write-Host " DONE"
Write-Host "=============================================="
