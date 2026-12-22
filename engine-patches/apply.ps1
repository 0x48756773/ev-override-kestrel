<#
.SYNOPSIS
Sets up KestrelEngine at the pinned upstream commit and applies this port's engine patches.

.DESCRIPTION
If KestrelEngine\ does not exist, clones upstream Kestrel from the URL in BASE.txt, checks out the
pinned commit and initialises its submodules. Then checks that KestrelEngine and its
submodules\graphite are at the commits in BASE.txt with no local changes, and that both patches apply,
before changing anything.

This repository uses SHA-256 object IDs and Kestrel uses SHA-1, so Git cannot hold the engine as a
submodule; BASE.txt pins it instead.
#>
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$engine = Join-Path $root 'KestrelEngine'
$repos = @{ 'KestrelEngine' = $engine; 'graphite' = (Join-Path $engine 'submodules\graphite') }
$patches = @{ 'KestrelEngine' = 'kestrel-engine.patch'; 'graphite' = 'graphite.patch' }

$bases = @{}
$urls = @{}
foreach ($line in [IO.File]::ReadAllLines((Join-Path $PSScriptRoot 'BASE.txt'))) {
    $name, $sha, $url = $line -split ' ', 3
    $bases[$name] = $sha
    $urls[$name] = $url
}

function Invoke-Git([string[]]$arguments) {
    & git @arguments
    if ($LASTEXITCODE -ne 0) { throw "git $($arguments -join ' ') failed" }
}

if (-not (Test-Path -LiteralPath $engine)) {
    Write-Host "Cloning $($urls['KestrelEngine']) at $($bases['KestrelEngine'])"
    Invoke-Git @('clone', '--quiet', '--no-checkout', $urls['KestrelEngine'], $engine)
    Invoke-Git @('-C', $engine, 'checkout', '--quiet', '--detach', $bases['KestrelEngine'])
    Invoke-Git @('-C', $engine, 'submodule', 'update', '--quiet', '--init', '--recursive')
}

# Check both repositories before touching either.
foreach ($name in 'KestrelEngine', 'graphite') {
    $repo = $repos[$name]
    $head = (& git -C $repo rev-parse HEAD)
    if ($LASTEXITCODE -ne 0 -or $head.Trim() -ne $bases[$name]) {
        throw "$name is at $head, not the base commit $($bases[$name])."
    }
    $changes = @(& git -C $repo status --porcelain --ignore-submodules=all)
    if ($changes.Count -gt 0) { throw "$name has local changes; the patches expect a clean checkout." }
    & git -C $repo apply --check (Join-Path $PSScriptRoot $patches[$name])
    if ($LASTEXITCODE -ne 0) { throw "$($patches[$name]) does not apply to $name." }
}
foreach ($name in 'KestrelEngine', 'graphite') {
    Invoke-Git @('-C', $repos[$name], 'apply', (Join-Path $PSScriptRoot $patches[$name]))
    Write-Host "Applied $($patches[$name]) to $name"
}
