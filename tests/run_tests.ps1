# Runs every tigr_observability test on the host (windows-x64, or linux-x64 elsewhere):
# the interpreter and a strict native build, plus a leak gate (zero live blocks at exit)
# where --mem-stats is implemented.
#   powershell -NoProfile -ExecutionPolicy Bypass -File tests\run_tests.ps1 [-Daomai daomai] [-Git git]
# Dependencies are looked up beside this checkout; a missing one is cloned there at the
# version update.json (or the depending module's update.json) declares.
param(
    [string]$Daomai = 'daomai',
    [string]$Git = 'git'
)
$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
$parent = Split-Path -Parent $root
Set-Location $root
$out = Join-Path $root 'out'
New-Item -ItemType Directory -Force $out | Out-Null

function Get-Dependency([string]$manifest, [string]$name) {
    $dir = Join-Path $parent $name
    if (-not (Test-Path $dir)) {
        $update = Get-Content $manifest -Raw | ConvertFrom-Json
        $version = $update.versions.($update.latest).dependencies.$name
        if (-not $version) { Write-Host "FAIL $manifest declares no version of $name"; exit 1 }
        & $Git -c core.autocrlf=false clone --quiet --depth 1 --branch $version "https://github.com/conkiubebong/$name.git" $dir
        if ($LASTEXITCODE -ne 0) { Write-Host "FAIL cannot check out $name $version"; exit 1 }
    }
    return $dir
}

$own = Join-Path $root 'update.json'
$wire = Get-Dependency $own 'tigr_wire'
$scheduler = Get-Dependency $own 'tigr_scheduler'
$log = Get-Dependency $own 'tigr_log'
$otel = Get-Dependency $own 'tigr_otel'
$cache = Get-Dependency (Join-Path $scheduler 'update.json') 'tigr_modelcache'
$paths = @()
foreach ($p in $root, (Join-Path $root 'tests'), $wire, $scheduler, $cache, (Join-Path $cache 'module'), $log, $otel) {
    $paths += @('--path', $p)
}

# $env:OS is set only on Windows, in Windows PowerShell 5.1 and pwsh alike.
$onWindows = $env:OS -eq 'Windows_NT'
$hostTarget = if ($onWindows) { 'windows-x64' } else { 'linux-x64' }
$suffix = if ($onWindows) { '.exe' } else { '' }
$fail = 0
function Check([string]$name, [bool]$ok) {
    if ($ok) { Write-Host "ok   $name" } else { Write-Host "FAIL $name"; $script:fail++ }
}

foreach ($test in 'test_tracing', 'test_metrics', 'test_logging_bounded', 'test_scheduler_events', 'test_unsupported') {
    $source = "tests/$test.tg"
    $text = (& $Daomai run @paths --strict --no-cache $source 2>&1 | ForEach-Object { "$_" } | Out-String)
    $code = $LASTEXITCODE
    Write-Host $text.Trim()
    # The linux-x64 interpreter cannot call native libraries, which the clock behind
    # otel and log needs; only that exact trap is skipped, and the native run gates.
    if (-not $onWindows -and $text -match 'trap: native DLL calls \(@extern\) are not supported on Linux') {
        Write-Host "NOT RUN $test interpreter: the linux-x64 interpreter does not support @extern"
    } else {
        Check "$test interpreter" ($code -eq 0 -and $text -match "${test}: \d+ passed, 0 failed")
    }

    $binary = Join-Path $out "$test$suffix"
    Remove-Item $binary -Force -ErrorAction SilentlyContinue
    $flags = @('--strict', '--no-cache', '--target', $hostTarget)
    if ($onWindows) { $flags += '--mem-stats' }
    & $Daomai build $source @paths @flags -o $binary | Out-Host
    Check "$test strict native build" ($LASTEXITCODE -eq 0 -and (Test-Path $binary))

    # A binary that fails to start must not inherit the build's exit code.
    $global:LASTEXITCODE = -1
    if ($onWindows) {
        # The runtime prints the mem line on stderr; cmd merges it into the captured text.
        $text = (cmd /c "`"$binary`" 2>&1" | Out-String)
    } else {
        $text = (& $binary | Out-String)
    }
    $code = $LASTEXITCODE
    Write-Host $text.Trim()
    Check "$test native" ($code -eq 0 -and $text -match "${test}: \d+ passed, 0 failed")
    if ($onWindows) {
        Check "$test leak gate (live=0)" ($text -match '\blive=0\b')
    } else {
        Write-Host "NOT RUN $test leak gate: it needs --mem-stats, which linux-x64 binaries do not implement"
    }
}

if ($fail -gt 0) { Write-Host "FAILED: $fail check(s)"; exit 1 }
Write-Host 'all checks passed'
exit 0
