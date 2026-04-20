[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$PACKAGE = "com.stashfin.android"
$LAUNCHER_ACTIVITY = ".AppIconPrimary"
$ITERATIONS = 10

Write-Host "=============================================="
Write-Host " WARM START TIME (Stashfin)"
Write-Host "=============================================="

# Initial launch
adb shell am start -n "$PACKAGE/$LAUNCHER_ACTIVITY" | Out-Null
Start-Sleep -Seconds 5

for ($i = 1; $i -le $ITERATIONS; $i++) {

    # Destroy activity but keep process
    adb shell am kill $PACKAGE
    Start-Sleep -Seconds 2

    # Relaunch
    $raw = adb shell am start -W -n "$PACKAGE/$LAUNCHER_ACTIVITY"
    $output = $raw -join "`n"

    if ($output -match "TotalTime:\s*(\d+)") {
        $ms = [int]$matches[1]
        Write-Host "Iteration $i : $ms ms (Warm)"
    }
    else {
        Write-Host "Iteration $i : Timing not found"
    }

    Start-Sleep -Seconds 2
}

Write-Host "=============================================="
Write-Host " DONE"
Write-Host "=============================================="
