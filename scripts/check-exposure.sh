#!/usr/bin/env bash
# check-exposure.sh — diagnostic passif (lecture seule) lié à l'incident GitHub de mai 2026.
#
# Ce script ne modifie rien, n'envoie rien sur le réseau et n'affiche jamais la valeur
# d'un jeton. Il cherche des indicateurs rapportés publiquement (voir README.md).
#
# Codes de sortie : 0 = rien à signaler, 1 = avertissements, 2 = indicateur de compromission.
#
# Limite importante : l'absence d'indicateur ne prouve pas l'absence d'exposition.
# La version piégée de Nx Console n'est restée en ligne que quelques minutes le
# 18 mai 2026 et a pu être remplacée depuis par une version saine.

set -u

EXT_ID="nrwl.angular-console"
BAD_VERSION="18.95.0"

alerts=0
warns=0

ok()    { printf '[OK]     %s\n' "$*"; }
info()  { printf '[INFO]   %s\n' "$*"; }
warn()  { printf '[WARN]   %s\n' "$*"; warns=$((warns + 1)); }
alert() { printf '[ALERTE] %s\n' "$*"; alerts=$((alerts + 1)); }

printf '== Vérification d'"'"'exposition — incident GitHub de mai 2026 ==\n'
printf 'HOME : %s\n\n' "$HOME"

# --- 1. Extension Nx Console 18.95.0 ----------------------------------------
ext_roots=(
  "$HOME/.vscode/extensions"
  "$HOME/.vscode-server/extensions"
  "$HOME/.vscode-insiders/extensions"
  "$HOME/.vscode-oss/extensions"
  "$HOME/.cursor/extensions"
)
found_ext=0
for root in "${ext_roots[@]}"; do
  [ -d "$root" ] || continue
  for dir in "$root/$EXT_ID-"*; do
    [ -e "$dir" ] || continue
    found_ext=1
    name=$(basename "$dir")
    version=${name#"$EXT_ID-"}
    case "$version" in
      "$BAD_VERSION" | "$BAD_VERSION"-*)
        alert "Nx Console $BAD_VERSION installée : $dir"
        ;;
      *)
        info "Nx Console présente (version $version) dans $root"
        ;;
    esac
  done
  if [ -f "$root/.obsolete" ] && grep -q "$EXT_ID-$BAD_VERSION" "$root/.obsolete" 2>/dev/null; then
    warn "Trace de Nx Console $BAD_VERSION dans $root/.obsolete (version installée puis remplacée)"
  fi
done
if [ "$found_ext" -eq 0 ]; then
  ok "Aucune installation de Nx Console trouvée dans les dossiers d'extensions connus"
fi

# --- 2. Porte dérobée rapportée sous macOS / Linux ---------------------------
backdoor="$HOME/.local/share/kitty/cat.py"
if [ -e "$backdoor" ]; then
  alert "Fichier $backdoor présent (indicateur rapporté par Korben, non vérifié ici). Ne pas l'exécuter."
else
  ok "Fichier $backdoor absent"
fi

# --- 3. Jeton du GitHub CLI stocké en clair ----------------------------------
gh_dir="${GH_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/gh}"
gh_hosts="$gh_dir/hosts.yml"
if [ -f "$gh_hosts" ] && grep -q 'oauth_token:' "$gh_hosts" 2>/dev/null; then
  warn "Jeton GitHub CLI en clair dans $gh_hosts (valeur non affichée)"
else
  ok "Aucun jeton GitHub CLI en clair dans $gh_hosts"
fi

# --- 4. Jetons en clair dans ~/.npmrc ----------------------------------------
npmrc="$HOME/.npmrc"
# shellcheck disable=SC2016  # '${' est recherché littéralement (référence à une variable)
if [ -f "$npmrc" ] && grep -E '_authToken=' "$npmrc" 2>/dev/null | grep -qv '\${'; then
  warn "Jeton npm en clair dans $npmrc (valeur non affichée)"
else
  ok "Aucun jeton npm en clair dans $npmrc"
fi

# --- 5. Variables d'environnement contenant des jetons (noms seulement) ------
check_var() { # $1 = nom, $2 = valeur (non affichée)
  if [ -n "$2" ]; then
    warn "Variable d'environnement $1 définie dans cette session (valeur non affichée)"
  fi
}
check_var GH_TOKEN "${GH_TOKEN:-}"
check_var GITHUB_TOKEN "${GITHUB_TOKEN:-}"
check_var NPM_TOKEN "${NPM_TOKEN:-}"
check_var NODE_AUTH_TOKEN "${NODE_AUTH_TOKEN:-}"

# --- 6. Version de pnpm ------------------------------------------------------
if command -v pnpm > /dev/null 2>&1; then
  pnpm_version=$(cd "$HOME" && pnpm --version 2> /dev/null | head -n 1)
  case "$pnpm_version" in
    10.14 | 10.14.*)
      warn "pnpm $pnpm_version : version citée comme ignorant sans erreur le délai avant adoption d'une nouvelle version (source : Korben)"
      ;;
    "")
      info "pnpm présent mais sa version n'a pas pu être lue"
      ;;
    *)
      ok "pnpm $pnpm_version (différente de 10.14.x)"
      ;;
  esac
else
  info "pnpm non installé"
fi

# --- 7. Mises à jour automatiques des extensions (VS Code / Cursor) ----------
settings_files=(
  "$HOME/.config/Code/User/settings.json"
  "$HOME/.config/Cursor/User/settings.json"
  "$HOME/Library/Application Support/Code/User/settings.json"
  "$HOME/Library/Application Support/Cursor/User/settings.json"
)
found_settings=0
for file in "${settings_files[@]}"; do
  [ -f "$file" ] || continue
  found_settings=1
  line=$(grep -E '"extensions\.autoUpdate"' "$file" 2> /dev/null | head -n 1)
  if [ -z "$line" ]; then
    info "extensions.autoUpdate non défini dans $file (défaut : mises à jour automatiques actives)"
  elif printf '%s' "$line" | grep -q 'false'; then
    ok "extensions.autoUpdate désactivé dans $file"
  else
    info "extensions.autoUpdate défini dans $file : $(printf '%s' "$line" | tr -s ' ')"
  fi
done
if [ "$found_settings" -eq 0 ]; then
  info "Aucun fichier de paramètres VS Code / Cursor trouvé"
fi

# --- Bilan -------------------------------------------------------------------
printf '\n== Bilan : %d indicateur(s) de compromission, %d avertissement(s) ==\n' "$alerts" "$warns"
if [ "$alerts" -gt 0 ]; then
  printf 'Considérer la machine comme compromise : renouveler jetons GitHub et npm, clés SSH, accès cloud, fichiers .env.\n'
  exit 2
fi
if [ "$warns" -gt 0 ]; then
  exit 1
fi
printf 'Rien à signaler. Cela ne prouve pas l'"'"'absence d'"'"'exposition (voir la limite en tête de script).\n'
exit 0
