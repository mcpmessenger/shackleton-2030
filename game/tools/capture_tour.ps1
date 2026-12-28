# Shackleton 2030 — Automated Capture Tour Runner (Item 2: Explicit Camera Aims)
# Drives existing dev scene keys & user://verify_input.json hooks with explicit
# tour_aim targets, waits >=2s after each change, and captures via `adb screencap`
# into evidence/tour-<date-time>/.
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
    "| Shot | Status | State | How Reached | Aim | Logcat FPS | Script Errors |",
    "|---|---|---|---|---|---|---|"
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

function Launch-And-Capture([string]$ShotName, [string]$StateDesc, [string]$HowReached, [string]$AimDesc, [int]$WaitSec) {
    adb -s $Device shell am force-stop $Pkg | Out-Null
    adb -s $Device logcat -c | Out-Null
    adb -s $Device shell monkey -p $Pkg -c android.intent.category.LAUNCHER 1 | Out-Null
    $waited = 0
    while ($waited -lt 20) {
        Start-Sleep -Seconds 2
        $waited += 2
        $probe = adb -s $Device logcat -d -s godot:I | Select-String "fps="
        if ($probe.Count -ge 2 -and $waited -ge $WaitSec) { break }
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
    $script:ManifestLines += "| ``$ShotName`` | CAPTURED | $StateDesc | $HowReached | $AimDesc | $fpsVal | $errCount |"
    Write-Host "[$ShotName] CAPTURED fps=$fpsVal errs=$errCount"
}

function Mark-Unreachable([string]$ShotName, [string]$StateDesc, [string]$Reason) {
    $script:ManifestLines += "| ``$ShotName`` | UNREACHABLE | $StateDesc | $Reason | — | — | — |"
    Write-Host "[$ShotName] UNREACHABLE: $Reason"
}

# 00_control_no_fps (cabin, tour_fps=false, aimed from forward window bay at FloatCabinConsole clear of lockers)
Set-VerifyCfg '{"start_mode":"cabin","tour_fps":false,"tour_aim":{"pos":[-1.25,1.68,-2.75],"look_at":[-3.25,1.68,-1.35]}}'
Launch-And-Capture "00_control_no_fps" "Cabin (tour_fps=false control)" "verify_input.json start_mode=cabin, tour_fps=false" "pos=[-1.25,1.68,-2.75] look_at=[-3.25,1.68,-1.35] (FloatCabinConsole)" 9

# 01_menu (menu panel centered)
Set-VerifyCfg '{"start_mode":"mission_select","tour_fps":true,"tour_aim":{"pos":[0.0,1.72,0.0],"look_at":[0.0,1.72,-2.5]}}'
Launch-And-Capture "01_menu" "Mission Select menu centered" "verify_input.json start_mode=mission_select, tour_fps=true" "pos=[0.0,1.72,0.0] look_at=[0.0,1.72,-2.5] (menu panel)" 8

# 02_cabin_main_monitor (FloatCabinConsole fully in frame, zero locker occlusion)
Set-VerifyCfg '{"start_mode":"cabin","tour_fps":true,"tour_aim":{"pos":[-1.25,1.68,-2.75],"look_at":[-3.25,1.68,-1.35]}}'
Launch-And-Capture "02_cabin_main_monitor" "Cabin facing FloatCabinConsole" "verify_input.json start_mode=cabin, tour_fps=true" "pos=[-1.25,1.68,-2.75] look_at=[-3.25,1.68,-1.35] (FloatCabinConsole)" 9

# 03_wakeup_seated (seated eye clear of headrest + boot text + SEATBELT FASTENED hint on console)
Set-VerifyCfg '{"start_mode":"full","tour_fps":true,"tour_trigger_belt_hint":true,"tour_aim":{"pos":[-1.82,1.44,0.68],"look_at":[-3.25,1.68,-1.35]}}'
Launch-And-Capture "03_wakeup_seated" "Seated belted wake-up with boot text + belt hint" "verify_input.json start_mode=full, tour_trigger_belt_hint=true" "pos=[-1.82,1.44,0.68] look_at=[-3.25,1.68,-1.35] (console from seat)" 12

# 04_wakeup_unbuckled
Mark-Unreachable "04_wakeup_unbuckled" "Seated wake-up after unbuckle" "Unbuckle requires ray-click on belt buckle or COMMS UNBUCKLE button; no dev key triggers unbuckle."

# 05_airlock_interior (inside airlock cylinder aimed at AIRLOCK sign above outer hatch)
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"tour_aim":{"pos":[0.0,39.55,3.35],"look_at":[0.0,39.88,4.38]}}'
Launch-And-Capture "05_airlock_interior" "Inside Deck 2 airlock cylinder facing AIRLOCK sign" "verify_input.json start_mode=surface, tour_fps=true" "pos=[0.0,39.55,3.35] look_at=[0.0,39.88,4.38] (AIRLOCK sign + outer hatch)" 9

# 06_elevator_top
Mark-Unreachable "06_elevator_top" "Top elevator platform (Deck 2 exterior)" "No surface_script teleport for Deck 2 exterior apron/top elevator without cycling inner/outer hatches."

# 07_elevator_bottom (bottom elevator car centered)
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[0.0,10.5]}],"tour_aim":{"surface_y_offset":1.68,"look_at":[0.0,0.0,5.4],"look_at_surface_y":1.2}}'
Launch-And-Capture "07_elevator_bottom" "Bottom elevator car on Shackleton surface" "surface_script teleport_walk=[0.0,10.5]" "eye=player+1.68m look_at=[0.0,y+1.2,5.4] (elevator car)" 9

# 08_surface_prospect (deposit marker centered)
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[-14.0,-24.0],"toggle_scanner":true,"drop_marker":true},{"t":0.8,"teleport_walk":[-14.0,-21.5]}],"tour_aim":{"surface_y_offset":1.68,"look_at":[-14.0,0.0,-24.0],"look_at_surface_y":0.35}}'
Launch-And-Capture "08_surface_prospect" "Surface prospect site with survey/deposit marker" "surface_script drop_marker at [-14,-24], step back to [-14,-21.5]" "eye=[-14,y+1.68,-21.5] look_at=[-14,y+0.35,-24] (deposit marker)" 9

# 09_rover_loaded (LTV Rover centered at (-22, y, -28))
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[-17.5,-24.5]}],"tour_aim":{"surface_y_offset":1.68,"look_at":[-22.0,0.0,-28.0],"look_at_surface_y":0.95}}'
Launch-And-Capture "09_rover_loaded" "LTV Rover on surface (unloaded; loading requires extraction)" "surface_script teleport_walk=[-17.5,-24.5]" "eye=[-17.5,y+1.68,-24.5] look_at=[-22.0,y+0.95,-28.0] (LTV Rover)" 9

# 10_processor
Mark-Unreachable "10_processor" "Deck 2 processor with batch running" "No surface_script hook to teleport to Deck 2 or seed an active processor batch."

# 11_depot_board (HLS Cargo Starship depot at (-35, y, -195))
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[-35.0,-172.0]}],"tour_aim":{"surface_y_offset":1.68,"look_at":[-35.0,0.0,-195.0],"look_at_surface_y":4.5}}'
Launch-And-Capture "11_depot_board" "HLS Cargo Starship depot area" "surface_script teleport_walk=[-35.0,-172.0]" "eye=[-35.0,y+1.68,-172.0] look_at=[-35.0,y+4.5,-195.0] (cargo depot)" 9

# 12_descent_midride (through cabin windows at Shackleton rim)
Set-VerifyCfg '{"start_mode":"descent","tour_fps":true,"tour_aim":{"yaw_deg":0.0,"pitch_deg":-6.0}}'
Launch-And-Capture "12_descent_midride" "Powered descent mid-ride inside real HLS cabin" "verify_input.json start_mode=descent, tour_fps=true" "yaw=0 deg, pitch=-6 deg (out panoramic windows)" 10

# 13_surface_horizon (level pitch 0 deg on -Z horizon bearing clear of Starship & foreground boulder; note Earth azimuth)
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[34.0,22.0]}],"tour_aim":{"yaw_deg":0.0,"pitch_deg":0.0}}'
Launch-And-Capture "13_surface_horizon" "Surface horizon level at 0 deg pitch (Earth offset to port at [-40, +15+el, -dist])" "surface_script teleport_walk=[34.0,22.0]" "yaw=0 deg, pitch=0 deg (level horizon bearing)" 9

# 14_hls_establishing (HLS Starship centered from surface, clear of foreground rock)
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[4.0,44.0]}],"tour_aim":{"surface_y_offset":1.68,"look_at":[0.0,22.0,0.0]}}'
Launch-And-Capture "14_hls_establishing" "HLS Starship establishing shot from surface" "surface_script teleport_walk=[4.0,44.0]" "eye=[4,y+1.68,44] look_at=[0,22,0] (HLS Starship)" 9

# 15_reactor_yard (front quarter of ReactorYard, LUNAR REACTOR-1 placard legible)
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[-67.0,-187.0]}],"tour_aim":{"surface_y_offset":1.68,"look_at":[-82.0,0.0,-195.0],"look_at_surface_y":2.2}}'
Launch-And-Capture "15_reactor_yard" "ReactorYard front-quarter view with LUNAR REACTOR-1 placard" "surface_script teleport_walk=[-67.0,-187.0]" "eye=[-67,y+1.68,-187] look_at=[-82,y+2.2,-195] (ReactorYard)" 9

# 16_viper_prospect (ViperRover at prospect site, headlights on)
Set-VerifyCfg '{"start_mode":"surface","tour_fps":true,"surface_script":[{"t":0.5,"teleport_walk":[262.0,17.5]}],"tour_aim":{"surface_y_offset":1.68,"look_at":[258.0,0.0,22.0],"look_at_surface_y":1.1}}'
Launch-And-Capture "16_viper_prospect" "ViperRover at prospect site with headlights on" "surface_script teleport_walk=[262.0,17.5]" "eye=[262,y+1.68,17.5] look_at=[258,y+1.1,22] (ViperRover)" 9

Clear-VerifyCfg
$ManifestPath = Join-Path $OutDir "manifest.md"
$ManifestLines -join "`r`n" | Out-File -FilePath $ManifestPath -Encoding utf8
Write-Host "Tour complete: $OutDir"
