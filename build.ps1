<#
.SYNOPSIS
Builds EV Override for Windows: sets up the engine, compiles it, and packs the game as a folder and a zip.

.DESCRIPTION
Run it again after changing something: only what changed is compiled again. The result is in build\package.

.PARAMETER NoHD
Leave out the HD pictures.

.PARAMETER Test
Also run the engine's own tests.
#>
[CmdletBinding()]
param([switch]$NoHD, [switch]$Test)
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$release = Join-Path $root 'KestrelEngine\build-release'
if (-not (Get-Command git -ErrorAction SilentlyContinue)) { throw 'Git was not found. Install it from https://git-scm.com.' }

# 1. The engine: the pinned Kestrel, with this port's changes. The marker is written last, so a download that was cut
# short is noticed.
$ready = Join-Path $root 'KestrelEngine\.ev-override-ready'
if (-not (Test-Path -LiteralPath $ready)) {
    if (Test-Path -LiteralPath (Join-Path $root 'KestrelEngine')) {
        throw 'KestrelEngine is there but was not finished. Delete that folder and run this again.'
    }
    & (Join-Path $root 'engine-patches\apply.ps1')
    Set-Content -LiteralPath $ready -Value 'Set up by build.ps1.'
}
& (Join-Path $root 'build-kestrel.ps1') -Config Release -BuildDir $release -SkipTests:(-not $Test)

# 2. The original game's data.
$data = Join-Path $root 'build\override'
$null = New-Item -ItemType Directory -Force -Path (Join-Path $data 'installed')
Copy-Item -Path (Join-Path $root 'game-data\*.rsrc') -Destination (Join-Path $data 'installed') -Force
Copy-Item -LiteralPath (Join-Path $root 'game-data\override_layouts.lua') -Destination $data -Force
$layouts = 'component<LuaScript, #2> overrideLayouts {' + "`n" + '    files ("' + $data.Replace('\', '/') +
    '") { "override_layouts.lua" -> "Generated Override layouts"; };' + "`n};`n"
[IO.File]::WriteAllText((Join-Path $data 'override_layouts.kdl'), $layouts)

# 3. The game. Plug-ins are packed only if there is a prepared plugins-rsrc folder.
$plugins = Test-Path -LiteralPath (Join-Path $root 'plugins-rsrc\plugin_manifest.json')
& (Join-Path $root 'override\package.ps1') -Build $release -NoHD:$NoHD -NoPlugins:(-not $plugins) -Smoke
Write-Host "`nDone. To play, open: $(Join-Path $root 'build\package\EV Override\Play EV Override.cmd')"
