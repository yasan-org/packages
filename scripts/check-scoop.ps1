# Installs every Scoop manifest from this checkout and starts each app.
# Usage: scripts/check-scoop.ps1
$ErrorActionPreference = 'Stop'

if (-not (Get-Command scoop -ErrorAction SilentlyContinue)) {
    & ([scriptblock]::Create((Invoke-RestMethod get.scoop.sh))) -RunAsAdmin
    $env:PATH = "$HOME\scoop\shims;$env:PATH"
}

$manifests = @(Get-ChildItem bucket -Filter *.json)
if ($manifests.Count -eq 0) {
    throw 'The bucket has no manifests'
}

foreach ($manifest in $manifests) {
    $package = $manifest.BaseName
    scoop install $manifest.FullName
    if ($LASTEXITCODE -ne 0) {
        throw "scoop could not install $package"
    }
    $command = Get-Command $package -ErrorAction SilentlyContinue
    if (-not $command) {
        throw "$package is not on the PATH after installing it"
    }

    # The app has no way to exit on its own, so it passes if it is still running after a while.
    $executable = (Get-Content $manifest.FullName | ConvertFrom-Json).bin[0][0]
    $process = Start-Process (Join-Path (scoop prefix $package) $executable) -PassThru
    Start-Sleep -Seconds 30
    if ($process.HasExited) {
        throw "$package exited with code $($process.ExitCode) instead of staying open"
    }
    Stop-Process -Id $process.Id -Force
    Write-Output "$package installs and starts"
}
