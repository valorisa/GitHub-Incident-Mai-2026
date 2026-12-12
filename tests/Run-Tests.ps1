#Requires -Version 7.0
<#
.SYNOPSIS
    Tests de scripts/Check-Exposure.ps1 avec des environnements factices.

.DESCRIPTION
    Chaque cas lance le script dans un processus pwsh enfant avec un HOME temporaire,
    des variables d'environnement contrôlées et des stubs pnpm. Rien n'est lu dans le
    vrai profil de l'utilisateur. Aucun module externe (Pester) n'est requis.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest

$Root = Split-Path -Parent $PSScriptRoot
$Script = Join-Path $Root 'scripts/Check-Exposure.ps1'
$PwshExe = (Get-Process -Id $PID).Path
$Secret = 's3cr3t-valeur-factice-42'
$Tmp = Join-Path ([IO.Path]::GetTempPath()) ("exposure-tests-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $Tmp | Out-Null

$script:Pass = 0
$script:Fail = 0
$script:Counter = 0

function New-Home {
    $script:Counter++
    $dir = Join-Path $Tmp "home$($script:Counter)"
    New-Item -ItemType Directory -Path $dir | Out-Null
    return $dir
}

function New-PnpmStub {
    param([string]$Version)
    $script:Counter++
    $dir = Join-Path $Tmp "stub$($script:Counter)"
    New-Item -ItemType Directory -Path $dir | Out-Null
    if ($IsWindows) {
        Set-Content -LiteralPath (Join-Path $dir 'pnpm.cmd') -Value "@echo $Version"
    } else {
        $file = Join-Path $dir 'pnpm'
        Set-Content -LiteralPath $file -Value "#!/bin/sh`necho $Version"
        & chmod +x $file
    }
    return $dir
}

function Get-SettingsDir {
    param([string]$HomeDir)
    if ($IsWindows) { return Join-Path $HomeDir 'AppData/Roaming/Code/User' }
    if ($IsMacOS) { return Join-Path $HomeDir 'Library/Application Support/Code/User' }
    return Join-Path $HomeDir '.config/Code/User'
}

function Invoke-Case {
    param(
        [string]$Name,
        [int]$WantCode,
        [string]$WantPattern,
        [string]$HomeDir,
        [hashtable]$ExtraEnv = @{},
        [string]$PnpmVersion = '10.15.0'
    )
    $stub = New-PnpmStub -Version $PnpmVersion
    $names = @('HOME', 'USERPROFILE', 'APPDATA', 'GH_CONFIG_DIR', 'XDG_CONFIG_HOME', 'PATH',
        'GH_TOKEN', 'GITHUB_TOKEN', 'NPM_TOKEN', 'NODE_AUTH_TOKEN') + @($ExtraEnv.Keys)
    $saved = @{}
    foreach ($n in $names) { $saved[$n] = [Environment]::GetEnvironmentVariable($n) }
    try {
        foreach ($n in 'GH_TOKEN', 'GITHUB_TOKEN', 'NPM_TOKEN', 'NODE_AUTH_TOKEN', 'XDG_CONFIG_HOME') {
            [Environment]::SetEnvironmentVariable($n, $null)
        }
        $env:HOME = $HomeDir
        $env:USERPROFILE = $HomeDir
        $env:APPDATA = Join-Path $HomeDir 'AppData/Roaming'
        $env:GH_CONFIG_DIR = Join-Path $HomeDir '.config/gh'
        $env:PATH = $stub + [IO.Path]::PathSeparator + $saved['PATH']
        foreach ($k in $ExtraEnv.Keys) { [Environment]::SetEnvironmentVariable($k, $ExtraEnv[$k]) }
        $out = (& $PwshExe -NoProfile -File $Script 2>&1 | Out-String)
        $code = $LASTEXITCODE
    } finally {
        foreach ($n in $saved.Keys) { [Environment]::SetEnvironmentVariable($n, $saved[$n]) }
    }
    $good = ($code -eq $WantCode)
    if ($WantPattern -ne '-' -and $out -notmatch $WantPattern) { $good = $false }
    if ($out.Contains($Secret)) { $good = $false; Write-Host '  FUITE de la valeur du jeton dans la sortie' }
    if ($good) {
        $script:Pass++; Write-Host "PASS  $Name"
    } else {
        $script:Fail++
        Write-Host "FAIL  $Name (code=$code, attendu=$WantCode, motif=$WantPattern)"
        ($out -split "`n") | ForEach-Object { Write-Host "      $_" }
    }
}

try {
    # 1. Environnement propre
    $h = New-Home
    Invoke-Case 'environnement propre' 0 'Rien à signaler' $h

    # 2. Nx Console 18.95.0 installée
    $h = New-Home
    New-Item -ItemType Directory -Path (Join-Path $h '.vscode/extensions/nrwl.angular-console-18.95.0') -Force | Out-Null
    Invoke-Case 'Nx Console 18.95.0 détectée' 2 'ALERTE.*18\.95\.0' $h

    # 3. Même version avec suffixe de plateforme
    $h = New-Home
    New-Item -ItemType Directory -Path (Join-Path $h '.vscode/extensions/nrwl.angular-console-18.95.0-universal') -Force | Out-Null
    Invoke-Case '18.95.0 avec suffixe de plateforme' 2 'ALERTE' $h

    # 4. Version saine
    $h = New-Home
    New-Item -ItemType Directory -Path (Join-Path $h '.vscode/extensions/nrwl.angular-console-18.96.0') -Force | Out-Null
    Invoke-Case 'Nx Console 18.96.0 acceptée' 0 'version 18\.96\.0' $h

    # 5. Version voisine non confondue
    $h = New-Home
    New-Item -ItemType Directory -Path (Join-Path $h '.vscode/extensions/nrwl.angular-console-18.95.1') -Force | Out-Null
    Invoke-Case '18.95.1 non confondue avec 18.95.0' 0 'version 18\.95\.1' $h

    # 6. Extension dans .vscode-server
    $h = New-Home
    New-Item -ItemType Directory -Path (Join-Path $h '.vscode-server/extensions/nrwl.angular-console-18.95.0') -Force | Out-Null
    Invoke-Case 'détection dans .vscode-server' 2 'ALERTE' $h

    # 7. Trace dans .obsolete
    $h = New-Home
    New-Item -ItemType Directory -Path (Join-Path $h '.vscode/extensions') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $h '.vscode/extensions/.obsolete') -Value '{"nrwl.angular-console-18.95.0":true}'
    Invoke-Case 'trace dans .obsolete' 1 'WARN.*obsolete' $h

    # 8. Fichier de porte dérobée
    $h = New-Home
    New-Item -ItemType Directory -Path (Join-Path $h '.local/share/kitty') -Force | Out-Null
    New-Item -ItemType File -Path (Join-Path $h '.local/share/kitty/cat.py') | Out-Null
    Invoke-Case 'cat.py présent' 2 'ALERTE.*cat\.py' $h

    # 9. Jeton gh en clair (la valeur ne doit pas fuiter)
    $h = New-Home
    New-Item -ItemType Directory -Path (Join-Path $h '.config/gh') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $h '.config/gh/hosts.yml') -Value "github.com:`n    oauth_token: $Secret`n    user: test"
    Invoke-Case 'jeton gh en clair, sans fuite' 1 'WARN.*hosts\.yml' $h

    # 10. hosts.yml sans jeton
    $h = New-Home
    New-Item -ItemType Directory -Path (Join-Path $h '.config/gh') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $h '.config/gh/hosts.yml') -Value "github.com:`n    user: test"
    Invoke-Case 'hosts.yml sans jeton' 0 'Rien à signaler' $h

    # 11. .npmrc avec jeton en clair
    $h = New-Home
    Set-Content -LiteralPath (Join-Path $h '.npmrc') -Value "//registry.npmjs.org/:_authToken=$Secret"
    Invoke-Case 'jeton npm en clair, sans fuite' 1 'WARN.*npmrc' $h

    # 12. .npmrc avec référence à une variable
    $h = New-Home
    Set-Content -LiteralPath (Join-Path $h '.npmrc') -Value '//registry.npmjs.org/:_authToken=${NPM_TOKEN}'
    Invoke-Case '.npmrc avec référence de variable' 0 'Rien à signaler' $h

    # 13. pnpm 10.14.x
    $h = New-Home
    Invoke-Case 'pnpm 10.14.0 signalé' 1 'WARN.*pnpm 10\.14\.0' $h -PnpmVersion '10.14.0'

    # 14. pnpm autre version
    $h = New-Home
    Invoke-Case 'pnpm 10.15.0 accepté' 0 'pnpm 10\.15\.0' $h -PnpmVersion '10.15.0'

    # 15. Mises à jour automatiques désactivées
    $h = New-Home
    $sd = Get-SettingsDir $h
    New-Item -ItemType Directory -Path $sd -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $sd 'settings.json') -Value "{`n  `"extensions.autoUpdate`": false`n}"
    Invoke-Case 'autoUpdate désactivé' 0 'OK.*autoUpdate' $h

    # 16. Mises à jour automatiques non définies
    $h = New-Home
    $sd = Get-SettingsDir $h
    New-Item -ItemType Directory -Path $sd -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $sd 'settings.json') -Value '{}'
    Invoke-Case 'autoUpdate non défini' 0 'INFO.*autoUpdate' $h

    # 17. Variable d'environnement de jeton
    $h = New-Home
    Invoke-Case 'variable GITHUB_TOKEN signalée sans fuite' 1 'WARN.*GITHUB_TOKEN' $h -ExtraEnv @{ GITHUB_TOKEN = $Secret }

    # 18. Priorité de l'alerte sur l'avertissement
    $h = New-Home
    New-Item -ItemType Directory -Path (Join-Path $h '.vscode/extensions/nrwl.angular-console-18.95.0') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $h '.npmrc') -Value "//registry.npmjs.org/:_authToken=$Secret"
    Invoke-Case 'alerte prioritaire sur avertissement' 2 'ALERTE' $h
} finally {
    Remove-Item -LiteralPath $Tmp -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ''
Write-Host "$($script:Pass) réussi(s), $($script:Fail) échec(s)"
exit ([int]($script:Fail -gt 0))
