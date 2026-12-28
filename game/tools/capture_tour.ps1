# Shackleton 2030 — Automated Capture Tour Runner (Step 2)
# Drives existing dev scene keys & user://verify_input.json hooks, waits >=2s
# after each change, and captures via `adb screencap` into evidence/tour-<date-time>/.
param(
    [string]$Device = "emulator-5554",
    [string]$RepoRoot = "C:\Users\senti\shackleton-2028"
)

$ErrorActionPreference = "Continue"
$Pkg = "com.shackleton2030.game"
$Stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$OutDir = Join-Path $RepoRoot "evidence\tour-$Stamp"
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$Commit = (git -C $RepoRoot rev-parse --short HEAD)
$VersionLine = (Select-String -Path (Join-Path $RepoRoot "game\export_presets.cfg") -Pattern 'version/name=').Line
$CodeLine = (Select-String -Path (Join-Path $RepoRoot "game\export_presets.cfg") -Pattern 'version/code=').Line

$ManifestLines = @(
    "# Capture Tour Manifest — tour-$Stamp",
    "",
    "- **Build:** $VersionLine ($CodeLine)",
    "- **Commit:** ``$Commit``",
    "- **Device:** ``$Device``",
    "- **Output:** ``evidence/tour-$Stamp/``",
    "",
    "| Shot | Status | State | How Reached | Logcat FPS | Script Errors |",
    "|---|---|---|---|---|---|"
)

function Set-VerifyCfg([string]$JsonBody) {
    adb -s $Device wait-for-device | Out-Null
    $tmp = Join-Path $env:TEMP "shackleton_tour_verify.json"
    [System.IO.File]::WriteAllText($tmp, $JsonBody, [System.Text.UTF8Encoding]::new($false))
    adb -s $Device push $tmp /data/local/tmp/verify_input.json | Out-Null
    adb -s $Device shell "run-as $Pkg cp /data/local/tmp/verify_input.json files/verify_input.json" | Out-Null
}

function Clear-VerifyCfg() {
    adb -s $Device wait-for-device | Out-Null
    adb -s $Device shell "run-as $Pkg rm -f files/verify_input.json" | Out-Null
}

function Launch-And-Capture([string]$ShotName, [string]$StateDesc, [string]$HowReached, [int]$WaitSec, [string]$ExtraKey = "") {
    adb -s $Device shell am force-stop $Pkg | Out-Null
    adb -s $Device logcat -c | Out-Null
    adb -s $Device shell monkey -p $Pkg -c android.intent.category.LAUNCHER 1 | Out-Null
    $waited = 0
    while ($waited -lt 18) {
        Start-Sleep -Seconds 2
        $waited += 2
        $probe = adb -s $Device logcat -d -s godot:I | Select-String "fps="
        if ($probe.Count -ge 2 -and $waited -ge $WaitSec) { break }
    }
    if ($ExtraKey -ne "") {
        adb -s $Device shell input keyevent $ExtraKey | Out-Null
        Start-Sleep -Seconds 3
    }
    Start-Sleep -Seconds 2
    $pngPath = Join-Path $OutDir "$ShotName.png"
    adb -s $Device shell screencap -p /sdcard/tour_cap.png | Out-Null
    adb -s $Device pull /sdcard/tour_cap.png $pngPath | Out-Null

    $logAll = adb -s $Device logcat -d -s godot:E godot:W godot:I
    $fpsLine = ($logAll | Select-String "fps=" | Select-Object -Last 1)
    $fpsVal = if ($fpsLine) {
        if ($fpsLine.Line -match "fps=([0-9.]+)") { $matches[1] } else { "n/a" }
    } else { "n/a" }
    $errCount = ($logAll | Select-String "SCRIPT ERROR|Parse Error|Invalid access").Count
    $script:ManifestLines += "| ``$ShotName`` | CAPTURED | $StateDesc | $HowReached | $fpsVal | $errCount |"
    Write-Host "[$ShotName] CAPTURED fps=$fpsVal errs=$errCount"
}

function Mark-Unreachable([string]$ShotName, [string]$StateDesc, [string]$Reason) {
    $script:ManifestLines += "| ``$ShotName`` | UNREACHABLE | $StateDesc | $Reason | — | — |"
    Write-Host "[$ShotName] UNREACHABLE: $Reason"
}

# 00_control_no_fps (cabin, tour_fps=false)
Set-VerifyCfg '{"start_mode":"cabin","tour_fps":false}'
Launch-And-Capture "00_control_no_fps" "Cabin (tour_fps=false control)" "user://verify_input.json start_mode=cabin, tour_fps=false" 9

# 01_menu
Set-VerifyCfg '{"start_mode":"mission_select","tour_fps":true}'
Launch-And-Capture "01_menu" "Mission Select menu" "user://verify_input.json start_mode=mission_select, tour_fps=true" 8

# 02_cabin_main_monitor
Set-VerifyCfg '{"start_mode":"cabin","tour_fps":true,"spawn_head":[-2.15,1.68,-0.75]}'
Launch-And-Capture "02_cabin_main_monitor" "Cabin facing FloatCabinConsole" "verify_input.json start_mode=cabin, spawn_head=[-2.15,1.68,-0.75]" 8

# 03_wakeup_seated
Set-VerifyCfg '{"start_mode":"full","tour_fps":true}'
Launch-And-Capture "03_wakeup_seated" "Seated belted wake-up (boot + belt hint)" "verify_input.json start_mode=full, tour_fps=true" 9

# 04_wakeup_unbuckled
Mark-Unreachable "04_wakeup_unbuckled" "Seated wake-up after unbuckle" "Unbuckle requires ray-click on belt buckle or COMMS UNBUCKLE button; no dev key triggers unbuckle."

# 05_airlock_interior
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true}'
Launch-And-Capture "05_airlock_interior" "Deck 1 / Airlock interior at spawn" "verify_input.json start_mode=surface, tour_fps=true (spawns inside cabin/airlock)" 9

# 06_elevator_top
Mark-Unreachable "06_elevator_top" "Top elevator platform (Deck 2 exterior)" "No surface_script teleport for Deck 2 exterior apron/top elevator without cycling inner/outer hatches."

# 07_elevator_bottom
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[0.0,9.5],"look_yaw":0.0}]}'
Launch-And-Capture "07_elevator_bottom" "Bottom elevator on Shackleton surface" "surface_script teleport_walk=[0.0,9.5], look_yaw=0.0" 9

# 08_surface_prospect
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[-14.0,-24.0],"toggle_scanner":true,"drop_marker":true,"look_yaw":0.0}]}'
Launch-And-Capture "08_surface_prospect" "Surface prospect site with deposit marker" "surface_script teleport_walk=[-14,-24], toggle_scanner=true, drop_marker=true" 9

# 09_rover_loaded
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[5.5,13.0],"board_rover":true,"look_yaw":0.0}]}'
Launch-And-Capture "09_rover_loaded" "LTV Rover boarded on surface (unloaded; loading requires extraction)" "surface_script teleport_walk=[5.5,13.0], board_rover=true" 9

# 10_processor
Mark-Unreachable "10_processor" "Deck 2 processor with batch running" "No surface_script hook to teleport to Deck 2 or seed an active processor batch."

# 11_depot_board
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[11.0,5.0],"look_yaw":90.0}]}'
Launch-And-Capture "11_depot_board" "HLS Cargo Starship depot area" "surface_script teleport_walk=[11.0,5.0], look_yaw=90.0" 9

# 12_descent_midride
Set-VerifyCfg '{"start_mode":"descent","tour_fps":true}'
Launch-And-Capture "12_descent_midride" "Powered descent mid-ride inside real HLS cabin" "verify_input.json start_mode=descent, tour_fps=true" 10

# 13_surface_horizon
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[0.0,18.0],"look_yaw":0.0}]}'
Launch-And-Capture "13_surface_horizon" "Surface horizon looking toward -Z (check Earth in frame)" "surface_script teleport_walk=[0.0,18.0], look_yaw=0.0" 9

# 14_hls_establishing
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[0.0,28.0],"look_yaw":180.0}]}'
Launch-And-Capture "14_hls_establishing" "HLS Starship establishing shot from surface" "surface_script teleport_walk=[0.0,28.0], look_yaw=180.0" 9

Clear-VerifyCfg
$ManifestPath = Join-Path $OutDir "manifest.md"
$ManifestLines -join "`r`n" | Out-File -FilePath $ManifestPath -Encoding utf8
Write-Host "Tour complete: $OutDir"
