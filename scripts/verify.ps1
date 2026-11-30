# Stock Ledger quality gate (Windows / cross-platform repo hygiene checks).
# Native Swift tests, simulator renders and IPA builds require macOS + Xcode
# and run in .github/workflows/build-ios.yml.

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$failures = 0

function Pass($msg) { Write-Host "[PASS] $msg" -ForegroundColor Green }
function Fail($msg) { Write-Host "[FAIL] $msg" -ForegroundColor Red; $script:failures++ }
function Info($msg) { Write-Host "[INFO] $msg" -ForegroundColor Cyan }

Push-Location $repo
try {
    if (Get-Command git -ErrorAction SilentlyContinue) {
        Pass "git available"
    } else {
        Fail "git is not installed or not on PATH"
    }

    $forbiddenTracked = '^(build/|artifacts/|__pycache__/)|\.(ipa|p12|p8|mobileprovision|pyc|ips)$|(^|/)\.DS_Store$|^\.github/workflows/.*debug.*\.ya?ml$'
    $tracked = git ls-files
    $badTracked = $tracked | Where-Object { $_ -match $forbiddenTracked }
    if ($badTracked) {
        Fail "forbidden tracked files found: $($badTracked -join ', ')"
    } else {
        Pass "no forbidden tracked files"
    }

    if (Test-Path "ios/App/App/Info.plist") {
        try {
            [xml]$plist = Get-Content -Raw "ios/App/App/Info.plist"
            Pass "Info.plist XML is well-formed"
        } catch {
            Fail "Info.plist XML parse error: $($_.Exception.Message)"
        }
    } else {
        Fail "ios/App/App/Info.plist missing"
    }

    if (Get-Command python -ErrorAction SilentlyContinue) {
        Info "running: python releases/test_publish_release.py"
        python releases/test_publish_release.py
        if ($LASTEXITCODE -eq 0) { Pass "release manifest check passed" }
        else { Fail "release manifest check failed (exit $LASTEXITCODE)" }
    } elseif (Get-Command python3 -ErrorAction SilentlyContinue) {
        Info "running: python3 releases/test_publish_release.py"
        python3 releases/test_publish_release.py
        if ($LASTEXITCODE -eq 0) { Pass "release manifest check passed" }
        else { Fail "release manifest check failed (exit $LASTEXITCODE)" }
    } else {
        Info "python not found; skipped release manifest check"
    }
} finally {
    Pop-Location
}

if ($failures -gt 0) {
    Write-Host "`nQuality gate FAILED with $failures error(s)." -ForegroundColor Red
    exit 1
}
Write-Host "`nQuality gate PASSED." -ForegroundColor Green
