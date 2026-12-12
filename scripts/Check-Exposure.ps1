#Requires -Version 7.0
<#
.SYNOPSIS
    Diagnostic passif (lecture seule) lié à l'incident GitHub de mai 2026.

.DESCRIPTION
    Équivalent PowerShell 7 de check-exposure.sh. Ne modifie rien, n'envoie rien sur le
    réseau et n'affiche jamais la valeur d'un jeton. Cherche des indicateurs rapportés
    publiquement (voir README.md).

    Codes de sortie : 0 = rien à signaler, 1 = avertissements, 2 = indicateur de compromission.

    Limite importante : l'absence d'indicateur ne prouve pas l'absence d'exposition.
    La version piégée de Nx Console n'est restée en ligne que quelques minutes le
    18 mai 2026 et a pu être remplacée depuis par une version saine.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest

$ExtId = 'nrwl.angular-console'
$BadVersion = '18.95.0'
$script:Alerts = 0
$script:Warns = 0

function Write-Ok   { param([string]$Message) Write-Host "[OK]     $Message" }
function Write-Info { param([string]$Message) Write-Host "[INFO]   $Message" }
function Write-Warn { param([string]$Message) Write-Host "[WARN]   $Message"; $script:Warns++ }
function Write-Alert { param([string]$Message) Write-Host "[ALERTE] $Message"; $script:Alerts++ }

Write-Host "== Vérification d'exposition — incident GitHub de mai 2026 =="
Write-Host "HOME : $HOME"
Write-Host ''

# --- 1. Extension Nx Console 18.95.0 ----------------------------------------
$extRoots = @(
    '.vscode/extensions',
    '.vscode-server/extensions',
    '.vscode-insiders/extensions',
    '.vscode-oss/extensions',
    '.cursor/extensions'
) | ForEach-Object { Join-Path $HOME $_ }

$foundExt = $false
foreach ($root in $extRoots) {
    if (-not (Test-Path -LiteralPath $root -PathType Container)) { continue }
    foreach ($dir in Get-ChildItem -LiteralPath $root -Directory -Force -Filter "$ExtId-*") {
        $foundExt = $true
        $version = $dir.Name.Substring($ExtId.Length + 1)
        if ($version -eq $BadVersion -or $version.StartsWith("$BadVersion-")) {
            Write-Alert "Nx Console $BadVersion installée : $($dir.FullName)"
        } else {
            Write-Info "Nx Console présente (version $version) dans $root"
        }
    }
    $obsolete = Join-Path $root '.obsolete'
    if ((Test-Path -LiteralPath $obsolete -PathType Leaf) -and
        (Select-String -LiteralPath $obsolete -SimpleMatch "$ExtId-$BadVersion" -Quiet)) {
        Write-Warn "Trace de Nx Console $BadVersion dans $obsolete (version installée puis remplacée)"
    }
}
if (-not $foundExt) {
    Write-Ok "Aucune installation de Nx Console trouvée dans les dossiers d'extensions connus"
}

# --- 2. Porte dérobée rapportée sous macOS / Linux ---------------------------
$backdoor = Join-Path $HOME '.local/share/kitty/cat.py'
if (Test-Path -LiteralPath $backdoor) {
    Write-Alert "Fichier $backdoor présent (indicateur rapporté par Korben, non vérifié ici). Ne pas l'exécuter."
} else {
    Write-Ok "Fichier $backdoor absent"
}

# --- 3. Jeton du GitHub CLI stocké en clair ----------------------------------
if ($env:GH_CONFIG_DIR) {
    $ghDir = $env:GH_CONFIG_DIR
} elseif ($IsWindows -and $env:APPDATA) {
    $ghDir = Join-Path $env:APPDATA 'GitHub CLI'
} elseif ($env:XDG_CONFIG_HOME) {
    $ghDir = Join-Path $env:XDG_CONFIG_HOME 'gh'
} else {
    $ghDir = Join-Path $HOME '.config/gh'
}
$ghHosts = Join-Path $ghDir 'hosts.yml'
if ((Test-Path -LiteralPath $ghHosts -PathType Leaf) -and
    (Select-String -LiteralPath $ghHosts -SimpleMatch 'oauth_token:' -Quiet)) {
    Write-Warn "Jeton GitHub CLI en clair dans $ghHosts (valeur non affichée)"
} else {
    Write-Ok "Aucun jeton GitHub CLI en clair dans $ghHosts"
}

# --- 4. Jetons en clair dans ~/.npmrc ----------------------------------------
$npmrc = Join-Path $HOME '.npmrc'
$plainNpm = $false
if (Test-Path -LiteralPath $npmrc -PathType Leaf) {
    $plainNpm = @(Get-Content -LiteralPath $npmrc |
        Where-Object { $_ -match '_authToken=' -and $_ -notmatch '\$\{' }).Count -gt 0
}
if ($plainNpm) {
    Write-Warn "Jeton npm en clair dans $npmrc (valeur non affichée)"
} else {
    Write-Ok "Aucun jeton npm en clair dans $npmrc"
}

# --- 5. Variables d'environnement contenant des jetons (noms seulement) ------
foreach ($name in 'GH_TOKEN', 'GITHUB_TOKEN', 'NPM_TOKEN', 'NODE_AUTH_TOKEN') {
    if ([Environment]::GetEnvironmentVariable($name)) {
        Write-Warn "Variable d'environnement $name définie dans cette session (valeur non affichée)"
    }
}

# --- 6. Version de pnpm ------------------------------------------------------
if (Get-Command pnpm -ErrorAction SilentlyContinue) {
    Push-Location -LiteralPath $HOME
    try {
        $pnpmVersion = (& pnpm --version 2>$null | Select-Object -First 1)
    } finally {
        Pop-Location
    }
    if (-not $pnpmVersion) {
        Write-Info 'pnpm présent mais sa version n''a pas pu être lue'
    } elseif ($pnpmVersion -match '^10\.14(\.|$)') {
        Write-Warn "pnpm $pnpmVersion : version citée comme ignorant sans erreur le délai avant adoption d'une nouvelle version (source : Korben)"
    } else {
        Write-Ok "pnpm $pnpmVersion (différente de 10.14.x)"
    }
} else {
    Write-Info 'pnpm non installé'
}

# --- 7. Mises à jour automatiques des extensions (VS Code / Cursor) ----------
$settingsFiles = @()
if ($IsWindows -and $env:APPDATA) {
    $settingsFiles += Join-Path $env:APPDATA 'Code/User/settings.json'
    $settingsFiles += Join-Path $env:APPDATA 'Cursor/User/settings.json'
}
$settingsFiles += Join-Path $HOME '.config/Code/User/settings.json'
$settingsFiles += Join-Path $HOME '.config/Cursor/User/settings.json'
$settingsFiles += Join-Path $HOME 'Library/Application Support/Code/User/settings.json'
$settingsFiles += Join-Path $HOME 'Library/Application Support/Cursor/User/settings.json'

$foundSettings = $false
foreach ($file in $settingsFiles) {
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) { continue }
    $foundSettings = $true
    $line = Select-String -LiteralPath $file -Pattern '"extensions\.autoUpdate"' |
        Select-Object -First 1
    if (-not $line) {
        Write-Info "extensions.autoUpdate non défini dans $file (défaut : mises à jour automatiques actives)"
    } elseif ($line.Line -match 'false') {
        Write-Ok "extensions.autoUpdate désactivé dans $file"
    } else {
        Write-Info "extensions.autoUpdate défini dans $file : $($line.Line.Trim())"
    }
}
if (-not $foundSettings) {
    Write-Info 'Aucun fichier de paramètres VS Code / Cursor trouvé'
}

# --- Bilan -------------------------------------------------------------------
Write-Host ''
Write-Host "== Bilan : $($script:Alerts) indicateur(s) de compromission, $($script:Warns) avertissement(s) =="
if ($script:Alerts -gt 0) {
    Write-Host 'Considérer la machine comme compromise : renouveler jetons GitHub et npm, clés SSH, accès cloud, fichiers .env.'
    exit 2
}
if ($script:Warns -gt 0) {
    exit 1
}
Write-Host "Rien à signaler. Cela ne prouve pas l'absence d'exposition (voir la limite en tête de script)."
exit 0
