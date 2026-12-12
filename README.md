# Incident de sécurité GitHub — mai 2026

[![Tests](https://github.com/valorisa/GitHub-Incident-Mai-2026/actions/workflows/tests.yml/badge.svg)](https://github.com/valorisa/GitHub-Incident-Mai-2026/actions/workflows/tests.yml)

Synthèse en français de l'intrusion dans les dépôts internes de GitHub (mai 2026) : ce qui s'est passé, dans quel ordre, ce qui est établi, ce qui ne l'est pas, et quoi vérifier sur sa propre machine.

> **Dernière mise à jour :** 12 décembre 2026
> **Nature du document :** synthèse de sources publiques secondaires. Ce n'est pas un document officiel de GitHub, de Nx ou de TanStack. Voir [Limites](#limites).

## Sommaire

- [Résumé](#résumé)
- [Chronologie](#chronologie)
- [La chaîne d'attaque expliquée simplement](#la-chaîne-dattaque-expliquée-simplement)
- [Ce que l'attaquant a fait chez GitHub](#ce-que-lattaquant-a-fait-chez-github)
- [Bilan](#bilan)
- [Établi, rapporté, non vérifié](#établi-rapporté-non-vérifié)
- [Que vérifier sur sa machine](#que-vérifier-sur-sa-machine)
- [Scripts de vérification](#scripts-de-vérification)
- [Tests](#tests)
- [Mesures de réduction du risque](#mesures-de-réduction-du-risque)
- [Limites](#limites)
- [Sources](#sources)

## Résumé

En mai 2026, un attaquant a copié environ **4 300 dépôts internes** de GitHub. Il n'a pas forcé les défenses de GitHub : il a empoisonné des outils de développement très utilisés, puis a réutilisé à chaque étape les jetons d'authentification volés à l'étape précédente.

Trois maillons s'enchaînent :

1. des paquets npm de **TanStack** sont piégés (11 mai) ;
2. un contributeur du projet **Nx** en installe un, et son jeton est volé ;
3. ce jeton sert à publier une version piégée de l'extension VS Code **Nx Console** (18 mai), qu'un **employé de GitHub** installe par mise à jour automatique.

## Chronologie

| Date (2026) | Événement | Source |
|---|---|---|
| 11 mai | Des paquets npm de TanStack sont compromis (42 selon Korben). Un contributeur de Nx installe l'un d'eux, publié 77 minutes plus tôt. | Korben |
| 18 mai | Publication de la version piégée **Nx Console 18.95.0**. Elle reste 18 minutes sur le Marketplace de Microsoft (12 h 30 – 12 h 48 UTC). | The Hacker News |
| 18–19 mai | GitHub détecte l'accès non autorisé (le 18 selon le Centre canadien pour la cybersécurité, le 19 selon Sophos) et fait pivoter des secrets critiques. | Cyber Centre, Sophos |
| 19–20 mai | GitHub confirme l'incident. Premier chiffre : environ 3 800 dépôts. | BleepingComputer |
| 21 mai | GitHub relie l'incident à l'attaque TanStack et à l'extension Nx Console. | BleepingComputer |
| 27 mai | La CISA ajoute CVE-2026-45321 (TanStack) et CVE-2026-48027 (Nx Console) à son catalogue des vulnérabilités exploitées. | The Hacker News |
| 10 décembre | GitHub publie son bilan final : environ **4 300 dépôts**. | BleepingComputer |

## La chaîne d'attaque expliquée simplement

**Principe.** Un développeur installe en permanence des logiciels écrits par d'autres (paquets npm, extensions d'éditeur). Si l'un d'eux est piégé, chaque installation exécute le code malveillant sans que personne ne s'en aperçoive.

**Étape 1 — TanStack.** Des paquets npm légitimes sont remplacés par des versions piégées. Un contributeur de Nx lance une installation et récupère l'une d'elles.

**Étape 2 — Une protection qui ne protégeait pas.** Le projet de ce contributeur imposait d'attendre 7 jours avant d'accepter une nouvelle version d'un paquet. Mais sa version de pnpm (10.14) ignorait ce réglage sans afficher d'erreur *(source : Korben, d'après le post-mortem de Nx)*.

**Étape 3 — Le vol du jeton.** Le code malveillant lit le jeton d'authentification du GitHub CLI. Un jeton est une preuve d'identité déjà validée : celui qui le possède agit à la place du compte, sans mot de passe.

**Étape 4 — Nx Console.** Avec ce jeton, l'attaquant publie une version piégée de l'extension. Les extensions VS Code se mettent à jour automatiquement par défaut, sans délai ni validation.

**Étape 5 — GitHub.** Un employé de GitHub reçoit la mise à jour piégée. Son jeton est volé à son tour, et l'attaquant accède aux systèmes internes.

## Ce que l'attaquant a fait chez GitHub

D'après Korben (qui cite le compte rendu de GitHub) :

- ajout de petits workflows GitHub Actions dans des dépôts internes pour afficher les secrets accessibles, puis suppression des traces d'exécution ;
- téléchargement de 3 566 dépôts privés en une heure ;
- clonage d'autres dépôts avec des identifiants de bots récupérés au passage, jusqu'à environ 4 300 ;
- accès à une clé privée qui signe les mises à jour de GitHub Enterprise Server, d'où une rotation de clés côté administrateurs ;
- exploration de l'API interne et du Slack de GitHub, jusqu'à des *canary tokens* (faux secrets placés pour déclencher une alerte).

## Bilan

- **Volume :** environ 4 300 dépôts internes copiés, contre 3 800 annoncés au départ.
- **Contenu :** surtout des informations administratives sur des clients, parfois des noms et contacts professionnels *(Korben)*. En mai, GitHub parlait d'extraits d'échanges avec le support.
- **Clients :** GitHub a prévenu les entreprises concernées et dit n'avoir aucune trace d'accès aux dépôts de ses clients.
- **Autres victimes de la même campagne :** Grafana Labs, OpenAI et Mistral AI figurent parmi les entreprises citées comme touchées via la même chaîne.

## Établi, rapporté, non vérifié

| Élément | Statut |
|---|---|
| Chaîne TanStack → Nx Console → employé de GitHub | Recoupé par plusieurs sources |
| Nx Console 18.95.0, 18 minutes sur le Marketplace | Recoupé (Hacker News, Sophos) |
| Environ 4 300 dépôts copiés | Annonce de GitHub, relayée par BleepingComputer et Korben |
| Revendication par le groupe **TeamPCP** | Rapportée par la presse. Selon Korben, le billet de GitHub n'en parle pas |
| « Aucun accès aux dépôts clients » | Déclaration de GitHub, non vérifiable de l'extérieur |
| Détails fins (3 566 dépôts, clé de signature, `canary tokens`, fichier `cat.py`) | Rapportés par Korben, non relus ici dans le billet de GitHub ni dans le post-mortem de Nx |

## Que vérifier sur sa machine

**Version de l'extension (VS Code).**

```bash
code --list-extensions --show-versions | grep -i nrwl
```

Sous PowerShell :

```powershell
code --list-extensions --show-versions | Select-String nrwl
```

La version à risque est `nrwl.angular-console@18.95.0`. Le Centre canadien pour la cybersécurité indique de la retirer et de revenir à la 18.94.0 ou de passer à la 18.96.0 et suivantes.

**Porte dérobée sous macOS et Linux** (fichier cité par Korben) :

```bash
ls -l ~/.local/share/kitty/cat.py
```

**Si la version 18.95.0 a été installée le 18 mai 2026**, considérer la machine comme compromise et renouveler tout ce qui s'y trouvait : jetons GitHub et npm, clés SSH, accès cloud, fichiers `.env`. Le Centre canadien recommande de renouveler les identifiants exposés sur les postes de développement entre le 11 et le 20 mai 2026.

**Administrateurs de GitHub Enterprise Server :** appliquer la rotation des clés de signature, sinon les prochaines mises à jour risquent d'être rejetées *(Korben)*.

**Applications Slack :** désactiver ou « réinstaller » une application ne change pas son jeton OAuth. Il faut la désinstaller complètement, puis la réinstaller *(Korben)*.

## Scripts de vérification

Deux scripts équivalents, en **lecture seule** : ils ne modifient rien, n'envoient rien sur le réseau et n'affichent jamais la valeur d'un jeton.

| Script | Environnement |
|---|---|
| `scripts/check-exposure.sh` | Linux, macOS, Termux (bash) |
| `scripts/Check-Exposure.ps1` | PowerShell 7 (Windows, Linux, macOS) |

```bash
# [TERMUX] ou Linux / macOS
bash scripts/check-exposure.sh
```

```powershell
# [POWERSHELL]
pwsh -NoProfile -File .\scripts\Check-Exposure.ps1
```

Contrôles effectués :

1. présence de Nx Console **18.95.0** dans les dossiers d'extensions de VS Code et de Cursor, et trace dans le fichier `.obsolete` ;
2. présence du fichier `~/.local/share/kitty/cat.py` (indicateur rapporté par Korben) ;
3. jeton du GitHub CLI stocké en clair dans `hosts.yml` ;
4. jeton npm en clair dans `~/.npmrc` (les références du type `${NPM_TOKEN}` sont ignorées) ;
5. variables d'environnement `GH_TOKEN`, `GITHUB_TOKEN`, `NPM_TOKEN`, `NODE_AUTH_TOKEN` (noms uniquement) ;
6. version de pnpm 10.14.x ;
7. réglage `extensions.autoUpdate` de VS Code et de Cursor.

Codes de sortie : `0` rien à signaler, `1` avertissements, `2` indicateur de compromission.

**Ce que ces scripts ne peuvent pas faire.** La version piégée de Nx Console n'est restée en ligne que quelques minutes le 18 mai. Une machine qui l'a reçue a pu la remplacer ensuite par une version saine : l'absence d'indicateur ne prouve donc pas l'absence d'exposition. Le seul moyen de trancher est de savoir si l'extension (ou un paquet TanStack touché) a été installée ce jour-là.

**Termux.** VS Code n'y est pas installé : seuls les contrôles 2 à 6 sont pertinents. Il n'y a en principe pas de trousseau système, donc un avertissement sur le jeton `gh` en clair est attendu après `gh auth login`.

## Tests

Les tests construisent des environnements factices (dossier personnel temporaire, `PATH` contrôlé, stubs `pnpm`) et ne lisent jamais le vrai profil de l'utilisateur. Ils vérifient les codes de sortie, le contenu de la sortie, et qu'**aucune valeur de jeton n'apparaît** dans ce qui est affiché.

```bash
# [TERMUX] ou Linux / macOS
bash tests/run-tests.sh
```

```powershell
# [POWERSHELL]
pwsh -NoProfile -File .\tests\Run-Tests.ps1
```

Les deux suites couvrent 18 cas : environnement propre, version piégée (avec et sans suffixe de plateforme), version voisine non confondue, trace dans `.obsolete`, `cat.py`, jetons en clair, référence de variable, pnpm 10.14.x et autres versions, réglage `autoUpdate`, priorité de l'alerte sur l'avertissement.

### Intégration continue

Le workflow `.github/workflows/tests.yml` s'exécute à chaque push sur `main`, à chaque pull request et à la demande :

| Job | Contenu | Systèmes |
|---|---|---|
| `bash` | ShellCheck (Linux) et `tests/run-tests.sh` | Ubuntu, macOS |
| `powershell` | `tests/Run-Tests.ps1` | Ubuntu, Windows, macOS |
| `lint-powershell` | PSScriptAnalyzer, erreurs uniquement | Ubuntu |

L'action `actions/checkout` est épinglée par SHA de commit (version 7.0.1), pas par tag mobile : dans un dépôt consacré à une attaque de la chaîne d'approvisionnement, un tag qui peut être déplacé est un risque évitable. Les permissions du workflow sont limitées à la lecture du dépôt.

## Structure du dépôt

```text
.
├── .github/workflows/tests.yml
├── .gitattributes
├── README.md
├── scripts/
│   ├── check-exposure.sh
│   └── Check-Exposure.ps1
└── tests/
    ├── run-tests.sh
    └── Run-Tests.ps1
```

## Mesures de réduction du risque

- **Jeton du GitHub CLI.** Il est stocké dans le trousseau du système ou, à défaut, en clair dans un fichier, et tout processus lancé avec votre session peut le lire (par exemple via `gh auth token`). Nx a interdit l'usage direct de `gh` sur les postes de ses développeurs, au profit d'un gestionnaire de secrets (plugin `gh` de 1Password).
- **Mises à jour automatiques des extensions.** Elles donnent à l'éditeur d'une extension un accès direct à toutes les machines qui l'utilisent. Les désactiver (`extensions.autoUpdate` dans VS Code) réduit ce risque, au prix d'extensions moins à jour.
- **Délai avant adoption d'une nouvelle version de paquet.** Utile, mais à tester : vérifier que le gestionnaire de paquets applique réellement le réglage, ce qui n'était pas le cas ici avec pnpm 10.14.
- **Jetons à courte durée de vie et à périmètre minimal**, plutôt qu'un jeton personnel valable partout.

## Limites

- Ce document s'appuie sur des sources secondaires (presse spécialisée, éditeurs de sécurité, autorités). Les documents primaires (billet de GitHub, post-mortem de Nx) n'ont pas été relus intégralement pour cette synthèse.
- Les chiffres peuvent encore être révisés. Les dates de détection diffèrent légèrement selon les sources.
- Les 18 cas de tests ont réussi sous Linux x86_64 (bash 5.2, PowerShell 7.4.6), sous Termux (bash), puis en intégration continue sur Ubuntu, macOS (bash et PowerShell) et Windows (PowerShell), avec ShellCheck et PSScriptAnalyzer (erreurs uniquement). Ces tests portent sur des environnements factices : ils valident le comportement des scripts, pas l'état réel d'une machine. Les commandes isolées de la section « Que vérifier sur sa machine » n'ont pas été exécutées.

## Sources

- Korben, « Piratage de GitHub — On connaît enfin les détails » (11 décembre 2026) : <https://korben.info/github-incident-mai-depots-internes.html>
- BleepingComputer, « GitHub says hackers breached 4,300 internal repos in May incident » : <https://www.bleepingcomputer.com/news/security/github-says-hackers-breached-4-300-internal-repos-in-may-incident/>
- BleepingComputer, « GitHub confirms breach of 3,800 repos via malicious VSCode extension » : <https://www.bleepingcomputer.com/news/security/github-confirms-breach-of-3-800-repos-via-malicious-vscode-extension>
- BleepingComputer, « GitHub links repo breach to TanStack npm supply-chain attack » : <https://www.bleepingcomputer.com/news/security/github-links-repo-breach-to-tanstack-npm-supply-chain-attack>
- The Hacker News, « GitHub internal repositories breached » : <https://thehackernews.com/2026/05/github-internal-repositories-breached.html>
- Sophos, « GitHub internal repositories breached » : <https://www.sophos.com/en-us/blog/github-internal-repositories-breached>
- Centre canadien pour la cybersécurité, alerte AL26-013 : <https://cyber.gc.ca/en/alerts-advisories/al26-013-security-incident-impacting-github-internal-repositories>
- SANS Internet Storm Center, « TeamPCP Supply Chain Campaign: Activity Through 2026-05-24 » : <https://isc.sans.edu/diary/TeamPCP+Supply+Chain+Campaign+Activity+Through+20260524/33016>
- Grafana Labs, mise à jour de sécurité : <https://grafana.com/blog/grafana-labs-security-update-latest-on-tanstack-npm-supply-chain-ransomware-incident/>
