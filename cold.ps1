$PACKAGE = "com.stashfin.android"
$ACTIVITY = ".MainActivity"
$RUNS = 5

Write-Host "===== HOT START TEST ====="

# Initial launch
adb shell am start "$PACKAGE/$ACTIVITY"
Start-Sleep -Seconds 3

for ($i = 1; $i -le $RUNS; $i++) {
    Write-Host "Run #$i"

    adb shell input keyevent KEYCODE_HOME
    Start-Sleep -Seconds 1

    adb shell am start -W "$PACKAGE/$ACTIVITY" | Select-String "TotalTime|ThisTime|WaitTime"
    Write-Host "----------------------------"
}
