# ==================================================
# STASHFIN ANDROID PERFORMANCE PROFILING SCRIPT v6
# ==================================================

$PACKAGE = "com.stashfin.android"

# -------------------------------
# REPORT FOLDER & FILE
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
"" | Out-File $REPORT -Append

# ==================================================
# HELPER: AGGRESSIVE HOME PAGE EXPLORATION
# ==================================================
function Explore-Home {
    param([string]$PACKAGE)

    adb shell monkey -p $PACKAGE -c android.intent.category.LAUNCHER 1 | Out-Null
    Start-Sleep -Seconds 2

    # Heavy interaction to force CPU + frames
    adb shell monkey -p $PACKAGE `
        --pct-touch 35 `
        --pct-motion 35 `
        --pct-nav 20 `
        --pct-syskeys 0 `
        150 | Out-Null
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
# ACTIVE CPU (HOME EXPLORATION)
# ==================================================
"--- ACTIVE CPU (Home Exploration) ---" | Out-File $REPORT -Append

Explore-Home -PACKAGE $PACKAGE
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
# IDLE CPU (1 MIN IDLE)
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
# UI JANK (DOCUMENTED LIMITATION)
# ==================================================
"--- UI JANK ---" | Out-File $REPORT -Append
adb shell dumpsys gfxinfo $PACKAGE reset | Out-Null
Explore-Home -PACKAGE $PACKAGE
Start-Sleep -Seconds 5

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
"Active CPU, Idle CPU, and Memory are authoritative (ADB)." | Out-File $REPORT -Append
"UI Jank via ADB is best-effort only." | Out-File $REPORT -Append

Write-Host "✅ Profiling completed."
Write-Host "📄 Report saved to $REPORT"
