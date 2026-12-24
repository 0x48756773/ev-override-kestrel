[CmdletBinding()]
param([string]$Build, [string]$OutputRoot, [string]$HDFolder, [switch]$NoHD, [string]$PluginFolder, [switch]$NoPlugins, [switch]$Smoke)
# WP6.5: the Windows zip. Assembles a folder that runs on its own (Kestrel.exe, its MinGW DLLs, the
# compiled core, the Override scenario and empty Mods, Fonts and Saves folders), adds a launcher and
# zips it. -Smoke then starts the packaged game with only the system PATH and checks it loads all
# the data in both settings.
# The HD pictures (-HDFolder, default <repository>\upscale) go in ready-packed, so the game never packs them. Without
# them the script stops, so a release can't leave them out unnoticed; -NoHD builds one without them on purpose.
# So do the third-party plug-ins (-PluginFolder, default <repository>\plugins-rsrc), in Plug-ins, all switched off;
# -NoPlugins leaves them out. The Mods folder is for the player's own.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $Build) { $Build = Join-Path $root 'KestrelEngine\build-release' }
if (-not $OutputRoot) { $OutputRoot = Join-Path $root 'build' }
$data = Join-Path $OutputRoot 'override'
$layoutComponent = Join-Path $data 'override_layouts.kdl'
if (-not (Test-Path -LiteralPath $layoutComponent)) {
    throw "No $layoutComponent. Prepare the original game's data first, as README.md describes."
}
if (-not $HDFolder) { $HDFolder = Join-Path $root 'upscale' }
if (-not $NoHD -and -not (Test-Path -Path (Join-Path $HDFolder 'PICT-*.png'))) {
    throw "No HD pictures (PICT-<id>.png) in $HDFolder. Name their folder with -HDFolder, or use -NoHD to leave them out."
}
if (-not $PluginFolder) { $PluginFolder = Join-Path $root 'plugins-rsrc' }
if (-not $NoPlugins -and -not (Test-Path -LiteralPath (Join-Path $PluginFolder 'plugin_manifest.json'))) {
    throw "No plugin_manifest.json in $PluginFolder. Name the plug-ins' folder with -PluginFolder, or use -NoPlugins to leave them out."
}
# MSYS2: named by EVO_MSYS2, beside this repository's files, or where its installer puts it.
$msys = @($env:EVO_MSYS2, (Join-Path $root 'msys64'), 'C:\msys64') |
    Where-Object { $_ -and (Test-Path -LiteralPath (Join-Path $_ 'usr\bin\bash.exe')) } | Select-Object -First 1
if (-not $msys) { throw 'MSYS2 was not found in C:\msys64. Install it from https://www.msys2.org, or name its folder in EVO_MSYS2.' }
$mingw = Join-Path $msys 'mingw64\bin'
$stamp = Get-Date -Format 'yyyy-MM-dd'
$packages = Join-Path $OutputRoot 'package'
$folder = Join-Path $packages 'EV Override'
$zip = Join-Path $packages "EV-Override-Windows-$stamp.zip"
# Someone may have played the last build from its folder. Its pilots and plug-ins are set aside, kept out of the zip,
# and put back afterwards.
$kept = Join-Path $packages 'kept'
if (Test-Path -LiteralPath $kept) { throw "An earlier run left pilots or plug-ins in $kept. Move them somewhere safe first." }
foreach ($name in 'Saves', 'Mods') {
    if (Test-Path -Path (Join-Path $folder "$name\*")) {
        $null = New-Item -ItemType Directory -Force -Path $kept
        Move-Item -LiteralPath (Join-Path $folder $name) -Destination $kept
    }
}
if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse -Force }
$scenario = Join-Path $folder 'Scenarios\Override.scenario'
$null = New-Item -ItemType Directory -Force -Path $scenario, (Join-Path $folder 'Mods'), (Join-Path $folder 'Fonts'), (Join-Path $folder 'Saves')
# WP6.26: the game's own fonts and their licences (override\fonts\README.md), so every platform draws the same text.
Copy-Item -Path (Join-Path $PSScriptRoot 'fonts\*') -Exclude 'README.md' -Destination (Join-Path $folder 'Fonts')
# The licences of the port, the engine and everything built in or shipped beside it.
Copy-Item -Path (Join-Path $root 'LICENSE') -Destination (Join-Path $folder 'LICENSE.txt')
Copy-Item -Path (Join-Path $PSScriptRoot 'licences\THIRD-PARTY-NOTICES.txt') -Destination $folder

foreach ($name in 'EV Override', 'Override Data 1', 'Override Data 2', 'Override Graphics',
                  'Override Music', 'Override Sounds', 'Override Titles') {
    Copy-Item -LiteralPath (Join-Path $data "installed\$name.rsrc") -Destination $scenario
}

$savedPath = $env:Path
Push-Location -LiteralPath $PSScriptRoot
try {
    $env:Path = $mingw + ';' + $savedPath
    $kdl = Join-Path $Build 'kdl.exe'
    & $kdl -f extended -o (Join-Path $scenario 'package.rsrc') package.kdlproj
    if ($LASTEXITCODE) { throw 'Scenario package compilation failed.' }
    & $kdl -f classic -o (Join-Path $folder 'override-core.rsrc') project.kdlproj ($layoutComponent.Replace('\', '/'))
    if ($LASTEXITCODE) { throw 'Game core compilation failed.' }
    # WP6.38: the side panel's typeface, from the game's data.
    & python -I -X utf8 (Join-Path $PSScriptRoot 'panel_font.py') (Join-Path $scenario 'EV Override.rsrc') (Join-Path $folder 'Fonts')
    if ($LASTEXITCODE) { throw "Copying the panel's font failed." }
    if (-not $NoHD) {
        & python -I -X utf8 (Join-Path $PSScriptRoot 'hd_pack.py') pack $HDFolder (Join-Path $scenario 'Override Graphics.rsrc') `
            (Join-Path $scenario 'Override HD.rsrc') --cache (Join-Path $OutputRoot 'hd-cache') | Select-Object -Last 1
        if ($LASTEXITCODE) { throw 'HD picture packing failed.' }
    }

    $pluginCount = 0
    if (-not $NoPlugins) {
        $bundle = & python -I -X utf8 (Join-Path $PSScriptRoot 'plugin_bundle.py') $PluginFolder (Join-Path $folder 'Plug-ins')
        if ($LASTEXITCODE -or "$bundle" -notmatch 'PLUGIN_BUNDLE_OK (\d+) ') { throw "Gathering the plug-ins failed. $bundle" }
        $pluginCount = [int]$matches[1]
        Write-Output "$bundle"
    }

    # Kestrel.exe and every DLL it loads from MinGW, found with ldd.
    $exe = Join-Path $Build 'Kestrel.exe'
    Copy-Item -LiteralPath $exe -Destination $folder
    $ldd = Join-Path $msys 'usr\bin\ldd.exe'
    $dlls = & $ldd $exe | ForEach-Object { if ($_ -match '^\s*(\S+\.dll) => (\S.*?) \(0x') { $matches[1] } } |
        Where-Object { Test-Path -LiteralPath (Join-Path $mingw $_) } | Sort-Object -Unique
    if (-not $dlls) { throw 'ldd found no MinGW DLLs for Kestrel.exe.' }
    foreach ($dll in $dlls) { Copy-Item -LiteralPath (Join-Path $mingw $dll) -Destination $folder }
} finally {
    $env:Path = $savedPath
    Pop-Location
}

# The launcher runs from the folder, so the relative paths and Saves resolve there.
$launcher = @'
@echo off
cd /d "%~dp0"
start "" Kestrel.exe --game override-core.rsrc --scenarios Scenarios --mods Mods --fonts Fonts
'@
[IO.File]::WriteAllText((Join-Path $folder 'Play EV Override.cmd'), ($launcher -replace '\r?\n', "`r`n"))
$hdNote = if ($NoHD) { '' } else { 'HD pictures: off at first. Turn on HD Remaster in the preferences.' }
$pluginNote = if ($NoPlugins) { '' } else { "$pluginCount plug-ins come with the game, all switched off." }
$readme = @"
Escape Velocity Override on the Kestrel engine

Start the game with "Play EV Override.cmd".
Pilots are saved in the Saves folder, beside the preferences.
Plug-ins: click Mods on the Main Screen (or press M) to switch them on and set their order. Changes apply the
next time the game starts. $pluginNote
Plug-ins that interfere with each other can't be on together.
To add your own, put classic .rsrc plug-ins in the Mods folder.
$hdNote
"@
[IO.File]::WriteAllText((Join-Path $folder 'Read Me.txt'), ($readme -replace '\r?\n', "`r`n"))

if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path $folder -DestinationPath $zip
if (Test-Path -LiteralPath $kept) {
    foreach ($item in Get-ChildItem -LiteralPath $kept) {
        Remove-Item -LiteralPath (Join-Path $folder $item.Name) -Recurse -Force
        Move-Item -LiteralPath $item.FullName -Destination $folder
    }
    Remove-Item -LiteralPath $kept
}
$size = [math]::Round((Get-Item -LiteralPath $zip).Length / 1MB, 1)
Write-Output "PACKAGE_OK $zip ($size MB, $($dlls.Count) DLLs)"

if ($Smoke) {
    # Unzip to a fresh folder and run it with only the system PATH, so a missing DLL fails here.
    $trial = Join-Path $packages ('smoke-' + [guid]::NewGuid().ToString('N'))
    Expand-Archive -LiteralPath $zip -DestinationPath $trial
    $game = Join-Path $trial 'EV Override'
    $trials = @(@{ mode = 'original'; plugin = '' }, @{ mode = 'fixed'; plugin = '' })
    if (-not $NoPlugins) { $trials += @{ mode = 'fixed'; plugin = 'Dread Not the Dreadnought.rsrc' } }
    foreach ($run in $trials) {
        $mode = $run.mode
        $start = [Diagnostics.ProcessStartInfo]::new((Join-Path $game 'Kestrel.exe'))
        $start.WorkingDirectory = $game
        $start.UseShellExecute = $false
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $start.Arguments = '--game override-core.rsrc --scenarios Scenarios --mods Mods --fonts Fonts'
        $start.EnvironmentVariables['Path'] = "$env:SystemRoot\System32;$env:SystemRoot"
        $start.EnvironmentVariables['EVO_BEHAVIOUR_MODE'] = $mode
        $start.EnvironmentVariables['EVO_PLUGIN_CHECK'] = '1'
        $start.EnvironmentVariables['EVO_DISPLAY'] = 'windowed'
        $start.EnvironmentVariables['EVO_PLUGINS'] = $run.plugin
        $start.EnvironmentVariables.Remove('EVO_PLUGIN_FOLDER')
        $start.EnvironmentVariables['ALSOFT_DRIVERS'] = 'null'
        $process = [Diagnostics.Process]::Start($start)
        $out = $process.StandardOutput.ReadToEndAsync()
        $err = $process.StandardError.ReadToEndAsync()
        if (-not $process.WaitForExit(60000)) { $process.Kill(); throw "The packaged game did not finish in $mode." }
        $log = $out.GetAwaiter().GetResult() + $err.GetAwaiter().GetResult()
        $line = if ($run.plugin) { "loaded=$([regex]::Escape($run.plugin)) shield=2 padded=true" } else { 'loaded= shield=1500 padded=false' }
        if ($process.ExitCode -ne 0 -or $log -notmatch "(?m)^PLUGIN_CHECK_OK $line\r?$" -or
            $log -notmatch "(?m)^PLUGIN_BUNDLE_CHECK_OK $pluginCount\r?$" -or
            $log -notmatch "(?m)^PLUGIN_CHECK_HD $(-not $NoHD)\r?$") {
            throw "The packaged game failed in $mode (exit $($process.ExitCode)).`n$log"
        }
        Write-Output "PACKAGE_SMOKE_OK $mode the unzipped game loaded all its data with the system PATH only; $pluginCount plug-ins$(if ($run.plugin) { ', with ' + $run.plugin })"
    }
    Remove-Item -LiteralPath $trial -Recurse -Force
}
