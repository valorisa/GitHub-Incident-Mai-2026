#!/usr/bin/env bash
# run-tests.sh — tests de scripts/check-exposure.sh avec des environnements factices.
#
# Chaque cas construit un HOME temporaire, un PATH réduit (outils nécessaires + stubs)
# et vérifie le code de sortie et le contenu de la sortie. Rien n'est lu dans le vrai HOME.

set -u

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
SCRIPT="$ROOT/scripts/check-exposure.sh"
BASH_BIN=$(command -v bash)

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# PATH minimal : seuls les outils utilisés par le script, plus des stubs au besoin.
tools="$tmp/tools"
mkdir -p "$tools"
for t in grep head basename tr; do
  ln -s "$(command -v "$t")" "$tools/$t"
done

pass=0
fail=0
SECRET="s3cr3t-valeur-factice-42"

new_home() { mktemp -d "$tmp/home.XXXXXX"; }

make_pnpm_stub() { # $1 = dossier, $2 = version
  mkdir -p "$1"
  printf '#!/bin/sh\necho %s\n' "$2" > "$1/pnpm"
  chmod +x "$1/pnpm"
}

# run_case <nom> <code attendu> <motif attendu|-> <home> [dossier de stubs]
run_case() {
  local name=$1 want_code=$2 want_pat=$3 home=$4 stubs=${5:-}
  local path="$tools"
  [ -n "$stubs" ] && path="$stubs:$tools"
  local out code
  out=$(env -i HOME="$home" PATH="$path" "$BASH_BIN" "$SCRIPT" 2>&1)
  code=$?
  local good=1
  [ "$code" -eq "$want_code" ] || good=0
  if [ "$want_pat" != "-" ] && ! printf '%s' "$out" | grep -q -- "$want_pat"; then good=0; fi
  if printf '%s' "$out" | grep -q "$SECRET"; then good=0; echo "  FUITE de la valeur du jeton dans la sortie"; fi
  if [ "$good" -eq 1 ]; then
    pass=$((pass + 1)); printf 'PASS  %s\n' "$name"
  else
    fail=$((fail + 1)); printf 'FAIL  %s (code=%s, attendu=%s, motif=%s)\n' "$name" "$code" "$want_code" "$want_pat"
    printf '%s\n' "$out" | sed 's/^/      /'
  fi
}

# 1. Environnement propre
h=$(new_home); run_case "environnement propre" 0 "Rien à signaler" "$h"

# 2. Nx Console 18.95.0 installée
h=$(new_home); mkdir -p "$h/.vscode/extensions/nrwl.angular-console-18.95.0"
run_case "Nx Console 18.95.0 détectée" 2 "ALERTE.*18.95.0" "$h"

# 3. Même version avec suffixe de plateforme
h=$(new_home); mkdir -p "$h/.vscode/extensions/nrwl.angular-console-18.95.0-universal"
run_case "18.95.0 avec suffixe de plateforme" 2 "ALERTE" "$h"

# 4. Version saine
h=$(new_home); mkdir -p "$h/.vscode/extensions/nrwl.angular-console-18.96.0"
run_case "Nx Console 18.96.0 acceptée" 0 "version 18.96.0" "$h"

# 5. Version voisine qui ne doit pas être confondue avec 18.95.0
h=$(new_home); mkdir -p "$h/.vscode/extensions/nrwl.angular-console-18.95.1"
run_case "18.95.1 non confondue avec 18.95.0" 0 "version 18.95.1" "$h"

# 6. Extension dans .vscode-server
h=$(new_home); mkdir -p "$h/.vscode-server/extensions/nrwl.angular-console-18.95.0"
run_case "détection dans .vscode-server" 2 "ALERTE" "$h"

# 7. Trace dans .obsolete
h=$(new_home); mkdir -p "$h/.vscode/extensions"
printf '{"nrwl.angular-console-18.95.0":true}' > "$h/.vscode/extensions/.obsolete"
run_case "trace dans .obsolete" 1 "WARN.*obsolete" "$h"

# 8. Fichier de porte dérobée
h=$(new_home); mkdir -p "$h/.local/share/kitty"; : > "$h/.local/share/kitty/cat.py"
run_case "cat.py présent" 2 "ALERTE.*cat.py" "$h"

# 9. Jeton gh en clair (la valeur ne doit pas fuiter)
h=$(new_home); mkdir -p "$h/.config/gh"
printf 'github.com:\n    oauth_token: %s\n    user: test\n' "$SECRET" > "$h/.config/gh/hosts.yml"
run_case "jeton gh en clair, sans fuite" 1 "WARN.*hosts.yml" "$h"

# 10. hosts.yml sans jeton (trousseau)
h=$(new_home); mkdir -p "$h/.config/gh"
printf 'github.com:\n    user: test\n' > "$h/.config/gh/hosts.yml"
run_case "hosts.yml sans jeton" 0 "Rien à signaler" "$h"

# 11. .npmrc avec jeton en clair
h=$(new_home); printf '//registry.npmjs.org/:_authToken=%s\n' "$SECRET" > "$h/.npmrc"
run_case "jeton npm en clair, sans fuite" 1 "WARN.*npmrc" "$h"

# 12. .npmrc avec référence à une variable
h=$(new_home)
# shellcheck disable=SC2016  # la référence ${NPM_TOKEN} doit rester littérale
printf '//registry.npmjs.org/:_authToken=${NPM_TOKEN}\n' > "$h/.npmrc"
run_case ".npmrc avec référence de variable" 0 "Rien à signaler" "$h"

# 13. pnpm 10.14.x
h=$(new_home); s="$tmp/stub1"; make_pnpm_stub "$s" "10.14.0"
run_case "pnpm 10.14.0 signalé" 1 "WARN.*pnpm 10.14.0" "$h" "$s"

# 14. pnpm autre version
h=$(new_home); s="$tmp/stub2"; make_pnpm_stub "$s" "10.15.0"
run_case "pnpm 10.15.0 accepté" 0 "pnpm 10.15.0" "$h" "$s"

# 15. Mises à jour automatiques désactivées
h=$(new_home); mkdir -p "$h/.config/Code/User"
printf '{\n  "extensions.autoUpdate": false\n}\n' > "$h/.config/Code/User/settings.json"
run_case "autoUpdate désactivé" 0 "OK.*autoUpdate" "$h"

# 16. Mises à jour automatiques non définies (information, pas d'avertissement)
h=$(new_home); mkdir -p "$h/.config/Code/User"; printf '{}\n' > "$h/.config/Code/User/settings.json"
run_case "autoUpdate non défini" 0 "INFO.*autoUpdate" "$h"

# 17. Variable d'environnement de jeton (nom seul, valeur absente de la sortie)
h=$(new_home)
out=$(env -i HOME="$h" PATH="$tools" GITHUB_TOKEN="$SECRET" "$BASH_BIN" "$SCRIPT" 2>&1); code=$?
if [ "$code" -eq 1 ] && printf '%s' "$out" | grep -q 'WARN.*GITHUB_TOKEN' && ! printf '%s' "$out" | grep -q "$SECRET"; then
  pass=$((pass + 1)); echo "PASS  variable GITHUB_TOKEN signalée sans fuite"
else
  fail=$((fail + 1)); echo "FAIL  variable GITHUB_TOKEN (code=$code)"; printf '%s\n' "$out" | sed 's/^/      /'
fi

# 18. Priorité de l'alerte sur l'avertissement
h=$(new_home); mkdir -p "$h/.vscode/extensions/nrwl.angular-console-18.95.0"
printf '//registry.npmjs.org/:_authToken=%s\n' "$SECRET" > "$h/.npmrc"
run_case "alerte prioritaire sur avertissement" 2 "ALERTE" "$h"

printf '\n%d réussi(s), %d échec(s)\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
