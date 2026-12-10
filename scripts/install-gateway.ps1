param([switch]$Sync)

$ErrorActionPreference = 'Stop'

function Invoke-Checked {
    param([string]$Command, [string[]]$Arguments)
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Command exited with code $LASTEXITCODE"
    }
}

Push-Location (Join-Path $PSScriptRoot '..')
$packDir = $null
try {
    if ($Sync) {
        $branch = Invoke-Checked git @('branch', '--show-current')
        if ($branch -ne '9router-gateway' -or (Invoke-Checked git @('status', '--porcelain'))) {
            throw 'Switch to the 9router-gateway branch and commit or stash your edits before syncing.'
        }
        if ('friend' -notin (Invoke-Checked git @('remote'))) {
            Invoke-Checked git @('remote', 'add', 'friend', 'https://github.com/MrAlony/9router-gateway.git')
        }
        Invoke-Checked git @('fetch', '--no-tags', 'origin')
        Invoke-Checked git @('fetch', '--no-tags', 'friend')
        Invoke-Checked git @('merge', '--no-edit', 'origin/9router-gateway')
        Invoke-Checked git @('merge', '--no-edit', 'friend/9router-gateway')
    }

    Invoke-Checked npm.cmd @('install', '--no-audit', '--no-fund', '--no-package-lock')
    Invoke-Checked npm.cmd @('--prefix', 'cli', 'install', '--ignore-scripts', '--no-audit', '--no-fund', '--no-package-lock')
    Invoke-Checked npm.cmd @('--prefix', 'cli', 'run', 'build')

    $packDir = New-Item -ItemType Directory -Path (Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString()))
    $pack = Invoke-Checked npm.cmd @('pack', './cli', '--json', '--ignore-scripts', '--pack-destination', $packDir.FullName) | ConvertFrom-Json
    $archive = Join-Path $packDir.FullName $pack.filename
    foreach ($file in @('src/cli/utils/launcherProcess.js', 'app/custom-server.js', 'app/.next-cli-build/server/app/api/v1/chat/completions/route.js')) {
        if ($file -notin $pack.files.path) {
            throw "Gateway package is missing $file"
        }
    }

    $prefix = Join-Path $env:APPDATA 'npm'
    Invoke-Checked npm.cmd @('install', '--global', '--prefix', $prefix, '--no-audit', '--no-fund', $archive)
    Invoke-Checked (Join-Path $prefix '9router-gateway.cmd') @('--version')
} finally {
    if ($packDir) {
        if ($archive -and (Test-Path -LiteralPath $archive)) {
            Remove-Item -LiteralPath $archive
        }
        if (-not (Get-ChildItem -LiteralPath $packDir.FullName -Force)) {
            Remove-Item -LiteralPath $packDir.FullName
        }
    }
    Pop-Location
}
