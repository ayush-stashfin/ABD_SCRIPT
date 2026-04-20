# ==================================================
# STASHFIN ANDROID PERFORMANCE PROFILING SCRIPT v7
# REAL HOME → DETAIL → BACK FLOW
# ==================================================

$PACKAGE = "com.stashfin.android"

# -------------------------------
# REPORT SETUP
# -------------------------------
$REPORT_DIR = "stashfin_reports"
if (!(Test-Path $REPORT_DIR)) {
    New-Item -ItemType Directory -Name $REPORT_DIR | Out-Null
}

$TIMESTAMP = Get-Date -Format "yyyy-MM-dd_HH-mm-ss"
$REPORT = "$REPORT_DIR\stashfin_report_$TIMESTAMP.txt"

# -------------------------------
# THRESHOLDS
# -------------------------------
$CPU_ACTIVE_MAX = 30
$CPU_IDLE_MAX   = 5
$MEMORY_MAX_MB  = 300

# -------------------------------
# HEADER
# -------------------------------
"===== STASHFIN PERFORMANCE PROFILING REPORT =====" | Out-File $REPORT
"Generated On : $(Get-Date)" | Out-File $REPORT -Append
"Package      : $PACKAGE" | Out-File $REPORT -Append
"Flow         : Home → Item → Back → Home" | Out-File $REPORT -Append
"" | Out-File $REPORT -Append


function Get-AppPID {
    param([string]$PACKAGE)

    $pid = adb shell pidof $PACKAGE
    if ($pid) {
        return $pid.Trim()
    }
    return $null
}
# --------------------------------------------------
# HOME SCREEN TILE COORDINATES (UPDATE PER DEVICE)
# --------------------------------------------------
$HOME_TILES = @(
    @{ X = 202; Y = 1023 },   # Tile 1
    @{ X = 565; Y = 1036 },   # Tile 2
    @{ X = 304; Y = 1222 },   # Tile 3
    @{ X = 271; Y = 1516 },   # Tile 4
    @{ X = 451; Y = 1523 }    # Tile 5
)
# ==================================================
# HELPER: HOME → ITEM → BACK FLOW (STABLE & SYNCED)
# ==================================================
function Navigate-HomeItems {
    param(
        [string]$PACKAGE,
        [int]$ITERATIONS = 5
    )

    # Ensure app is on Home
    adb shell monkey -p $PACKAGE -c android.intent.category.LAUNCHER 1 | Out-Null
    Start-Sleep -Seconds 4   # let Home fully load

    $tileCount = $HOME_TILES.Count
    $tileIndex = 0

    for ($i = 1; $i -le $ITERATIONS; $i++) {

        $tile = $HOME_TILES[$tileIndex]

        Write-Host "Opening tile $i at X=$($tile.X), Y=$($tile.Y)"
        Write-Host "Waiting for screen to load..."

        # 1️⃣ Open tile
        adb shell input tap $tile.X $tile.Y

        # ✅ CRITICAL: wait for content to load
        Start-Sleep -Seconds 5

        # 2️⃣ Optional light scroll (forces rendering, safe)
        adb shell input swipe $tile.X 1500 $tile.X 600 300
        Start-Sleep -Seconds 1

        Write-Host "Navigating back to Home..."

        # 3️⃣ BACK (use hardware back – stable for now)
        adb shell input keyevent 4

        # ✅ CRITICAL: wait for Home to stabilize
        Start-Sleep -Seconds 3

        # Next tile (round-robin)
        $tileIndex = ($tileIndex + 1) % $tileCount
    }
}




# ==================================================
# COLD START
# ==================================================
"--- COLD START ---" | Out-File $REPORT -Append

adb shell am force-stop $PACKAGE | Out-Null
Start-Sleep -Seconds 2

$COLD = [math]::Round(
    (Measure-Command {
        adb shell monkey -p $PACKAGE -c android.intent.category.LAUNCHER 1 | Out-Null
    }).TotalMilliseconds
)

"Cold Start (Approx): $COLD ms" | Out-File $REPORT -Append
"" | Out-File $REPORT -Append

# ==================================================
# ACTIVE CPU (NAVIGATION FLOW)
# ==================================================
"--- ACTIVE CPU (Home Navigation) ---" | Out-File $REPORT -Append

Navigate-HomeItems -PACKAGE $PACKAGE -ITERATIONS 6
Start-Sleep -Seconds 2

$ACTIVE_CPU = @()
for ($i=0; $i -lt 5; $i++) {
    $LINE = adb shell dumpsys cpuinfo | Select-String $PACKAGE | Select-Object -First 1
    if ($LINE -match "(\d+)%") {
        $ACTIVE_CPU += [int]$Matches[1]
    }
    Start-Sleep -Milliseconds 500
}

if ($ACTIVE_CPU.Count -gt 0) {
    $ACTIVE_MAX = ($ACTIVE_CPU | Measure-Object -Maximum).Maximum
    "CPU Samples (Active): $($ACTIVE_CPU -join ', ') %" | Out-File $REPORT -Append
    "Max Active CPU       : $ACTIVE_MAX %" | Out-File $REPORT -Append

    if ($ACTIVE_MAX -gt 100) {
        "BUG: Active CPU >100% (multi-core overuse)" | Out-File $REPORT -Append
    } elseif ($ACTIVE_MAX -gt $CPU_ACTIVE_MAX) {
        "BUG: High Active CPU (> $CPU_ACTIVE_MAX %)" | Out-File $REPORT -Append
    } else {
        "OK: Active CPU within limit" | Out-File $REPORT -Append
    }
} else {
    "WARN: Active CPU not captured" | Out-File $REPORT -Append
}

"" | Out-File $REPORT -Append

# ==================================================
# IDLE CPU (1 MINUTE)
# ==================================================
"--- IDLE CPU (1 Minute Idle) ---" | Out-File $REPORT -Append

adb shell monkey -p $PACKAGE -c android.intent.category.LAUNCHER 1 | Out-Null
Start-Sleep -Seconds 60

$IDLE_CPU = @()
for ($i=0; $i -lt 5; $i++) {
    $LINE = adb shell dumpsys cpuinfo | Select-String $PACKAGE | Select-Object -First 1
    if ($LINE -match "(\d+)%") {
        $IDLE_CPU += [int]$Matches[1]
    }
    Start-Sleep -Milliseconds 500
}

if ($IDLE_CPU.Count -gt 0) {
    $IDLE_MAX = ($IDLE_CPU | Measure-Object -Maximum).Maximum
    "CPU Samples (Idle): $($IDLE_CPU -join ', ') %" | Out-File $REPORT -Append
    "Max Idle CPU       : $IDLE_MAX %" | Out-File $REPORT -Append

    if ($IDLE_MAX -gt $CPU_IDLE_MAX) {
        "BUG: High Idle CPU (> $CPU_IDLE_MAX %)" | Out-File $REPORT -Append
    } else {
        "OK: Idle CPU within limit" | Out-File $REPORT -Append
    }
} else {
    "WARN: Idle CPU not captured" | Out-File $REPORT -Append
}

"" | Out-File $REPORT -Append

# ==================================================
# MEMORY
# ==================================================
"--- MEMORY ---" | Out-File $REPORT -Append

$MEM = adb shell dumpsys meminfo $PACKAGE | Select-String "TOTAL PSS" | Select-Object -First 1
if ($MEM -match "TOTAL PSS:\s+(\d+)") {
    $MEM_MB = [math]::Round([int]$Matches[1]/1024)
    "Memory (PSS): $MEM_MB MB" | Out-File $REPORT -Append

    if ($MEM_MB -gt $MEMORY_MAX_MB) {
        "BUG: Memory exceeds $MEMORY_MAX_MB MB" | Out-File $REPORT -Append
    } else {
        "OK: Memory within limit" | Out-File $REPORT -Append
    }
}

"" | Out-File $REPORT -Append

# ==================================================
# UI JANK (BEST EFFORT)
# ==================================================
"--- UI JANK ---" | Out-File $REPORT -Append
adb shell dumpsys gfxinfo $PACKAGE reset | Out-Null
Navigate-HomeItems -PACKAGE $PACKAGE -ITERATIONS 5
Start-Sleep -Seconds 3

$JANK = adb shell dumpsys gfxinfo $PACKAGE | Select-String "Janky frames" | Select-Object -First 1
if ($JANK) {
    $JANK | Out-File $REPORT -Append
} else {
    "INFO: No janky frames reported via adb gfxinfo." | Out-File $REPORT -Append
    "NOTE: Use Android Studio Profiler for detailed UI frame analysis." | Out-File $REPORT -Append
}

"" | Out-File $REPORT -Append

# ==================================================
# SUMMARY
# ==================================================
"===== FINAL SUMMARY =====" | Out-File $REPORT -Append
"Active CPU measured during real Home navigation." | Out-File $REPORT -Append
"Idle CPU measured after 1 minute inactivity." | Out-File $REPORT -Append
"UI jank via ADB is best-effort only." | Out-File $REPORT -Append

Write-Host "✅ Profiling completed."
Write-Host "📄 Report saved to $REPORT"
