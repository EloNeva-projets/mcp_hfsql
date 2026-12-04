# mcp_hfsql

**[English](#english)** · **[Français](#francais)**

<a id="english"></a>

## English: HFSQL MCP server in WinDev 2025

An **MCP** (Model Context Protocol) server written in **WLangage with WinDev 2025**. It lets an MCP client or an AI agent query an **HFSQL Client/Server** database **read-only**, without an ODBC driver. The requirements are described in [`cahier_des_charges.md`](cahier_des_charges.md) (in French).

The code, the tool names and the configuration keys are in French (for example `hfsql_lister_tables`, `[HTTP] jeton_fichier`). The tables below give their meaning.

> **Status (2026-11-23)**: the project compiles without errors under WinDev 2025. The unit tests (114) pass, and the end-to-end tests (`tests/Test-McpServeur.ps1`) pass **64/64** against a local HFSQL Client/Server instance, in the debug executable configuration, with two databases exposed. A real database with an RC5-encrypted connection, password-protected files, image memos, JSON items and date-times is read correctly (`tests/Test-BaseReelle.ps1`). Connecting a real MCP client remains to be validated. The WinDev 2025 quirks encountered and the known limitations are described in §3 of [`sources_wl/LISEZMOI_integration.md`](sources_wl/LISEZMOI_integration.md).
>
> **Renaming (2026-12-04)**: the WinDev project is now called `mcp_hfsql` (`mcp_hfsql.wdp`). The debug executable becomes `windev_mcp_hfsql.exe` (formerly `mcp_windev.exe`), and the default configuration file becomes `mcp_hfsql.ini` (formerly `mcp_windev.ini`). The secrets directory used in the examples (`C:\ProgramData\mcp_windev\`) keeps the old name. After renaming and recompiling, the unit tests (114) pass again and the end-to-end tests pass **64/64**, with `mcp_hfsql.ini` read by default.
>
> **Windows service (2026-12-04)**: validated. The service was installed with `sc.exe` under the LocalSystem account. It reads the token from the secret file (`[HTTP] jeton_fichier`) and exposes a single database. The end-to-end tests pass **63/63**, once right after startup and again a few minutes later. There is one test fewer than with the debug executable because the script adds one test for each database exposed besides the default one. For the service to stay up after the project initialization, the `ServiceBoucle` procedure must be declared as the loop procedure of the Service configuration. Otherwise the application exits immediately and Windows reports error 1067.

### Features

- **Transport**: HTTP, `POST /mcp` (Streamable HTTP, JSON responses only), designed to run behind a TLS reverse proxy (Traefik + Let's Encrypt).
- **Protocol**: JSON-RPC 2.0. Methods `initialize`, `notifications/initialized`, `ping`, `tools/list` and `tools/call`.
- **MCP tools**:

| Tool | Inputs | Output |
|---|---|---|
| `hfsql_lister_bases` (list databases) | none | `{ base_defaut, nombre, bases[{ nom, description, defaut }] }` |
| `hfsql_lister_tables` (list tables) | `base` (optional) | `{ base, nombre, tables[] }` |
| `hfsql_decrire_table` (describe a table) | `table` (required), `base` (optional) | `{ base, table, nombre_colonnes, colonnes[{ nom, type, type_hfsql, taille, libelle }] }` |
| `hfsql_requete_lecture` (read query) | `sql` (SELECT, required), `limite` (default 50, maximum 100), `base` (optional) | `{ base, nombre_lignes, tronque, limite, colonnes[], lignes[] }` |

A single server can expose **several databases** (`[HFSQL] bases`). Each database can have its own server, user, secret, allowed tables and masked columns (section `[Base_<NAME>]`). Without a `base` argument, the tools use the default database.

Execution errors are returned as tool results with `isError: true`. The service is never interrupted.

### Architecture

```
TCP socket ─► COL_HttpServeur ─► COL_JsonRpc ─► COL_OutilsMCP ─► COL_GardeSQL
              (path, method,       (JSON-RPC 2.0,  (descriptors,      (read-only filter)
               Bearer, Origin)      MCP methods)    arguments)      ─► COL_HFSQL
                                                                       (C/S connection, tables,
                                                                        schema, bounded SELECT)
COL_Config (INI + environment variables)   COL_Journal (daily log, incidents)
```

- The HTTP server is a minimal HTTP/1.1 server built on WLangage sockets. A listening thread handles requests one at a time and owns its own HFSQL connection.
- The JSON-RPC engine does not depend on HTTP: `TraiteMessage(corps)` returns `(HTTP status, body)`.
- Tables are discovered dynamically (`HListeFichier`, `HDéclareExterne`): the project has **no analysis** (no WinDev data model).
- Two configurations share this code:
  - **Windows 64-bit executable** (`Exe\Exécutable Windows 64 bits\windev_mcp_hfsql.exe`), for debugging, with the `FEN_Supervision` window;
  - **Windows service** (`Exe\Service MCP HFSQL\Service MCP HFSQL.exe`), for production.

  Each one reads by default the `mcp_hfsql.ini` file next to its executable. If that file is missing, the server still starts with the environment variables and the default values, and writes a warning to the log.

### Repository layout

```
mcp_hfsql/
├── LICENSE                        MIT licence
├── cahier_des_charges.md          initial requirements (French)
├── mcp_hfsql.wdp, *.wdg           WinDev 2025 project (text format)
├── sources_wl/                    WLangage code, one file per WinDev element
│   ├── LISEZMOI_integration.md    detailed integration guide (French)
│   ├── COL_Config.wl              configuration
│   ├── COL_Journal.wl             technical log
│   ├── COL_HttpServeur.wl         HTTP server on sockets
│   ├── COL_JsonRpc.wl             JSON-RPC / MCP engine, JSON helpers
│   ├── COL_OutilsMCP.wl           MCP tools
│   ├── COL_HFSQL.wl               native HFSQL access
│   ├── COL_GardeSQL.wl            read-only filter
│   ├── Projet_Code.wl             project code, service loop
│   └── FEN_Supervision.wl         supervision window
├── config/
│   └── mcp_hfsql.ini.exemple      commented configuration
├── outils/
│   └── Convert-WlVersWdg.ps1      injects a .wl file into a .wdg collection (project closed)
└── tests/
    ├── TestsUnitaires.wl          tests without database or network (COL_Tests collection)
    ├── Test-McpServeur.ps1        end-to-end HTTP tests (PowerShell 7)
    ├── Test-BaseReelle.ps1        exploration of a real database (value types and shapes)
    ├── base_test.sql              HFSQL test database (MCP_TEST)
    └── base_test2.sql             second test database (MCP_TEST2, isolation between databases)
```

### Quick start

Prerequisites: WinDev 2025, an HFSQL Client/Server instance, and PowerShell 7 for the tests.

The template used by the supervision window ("300 Eleven_Palette") belongs to PC SOFT. It is installed with WinDev 2025 and is not included in this repository (the `Themes/` folder is excluded). If WinDev does not find it when opening the project, reapply it from *Project > Description > Style*.

1. **Integrate the code** into the project: create the collections, the window and the project code from `sources_wl/`, as described in [`LISEZMOI_integration.md`](sources_wl/LISEZMOI_integration.md) (§2), then compile.
2. **Prepare the databases**: create the `MCP_TEST` database, run `tests/base_test.sql` in the HFSQL Control Center, then create the `mcp_lecteur` user with read permission only. To test several databases, also create `MCP_TEST2` on the same server, run `tests/base_test2.sql` on it, give `mcp_lecteur` read permission only on this database, then expose it in `mcp_hfsql.ini` (`[HFSQL] bases=MCP_TEST2` and a `[Base_MCP_TEST2]` section with `tables_autorisees=*`).
3. **Configure**: copy `config/mcp_hfsql.ini.exemple` to `mcp_hfsql.ini` next to the executable, then set the secrets:

   ```powershell
   $jeton = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
   [Environment]::SetEnvironmentVariable('MCP_AUTH_TOKEN', $jeton, 'User')
   [Environment]::SetEnvironmentVariable('MCP_HFSQL_MOTDEPASSE', '<password>', 'User')
   ```

   Use `'Machine'` instead of `'User'` for the Windows service.
4. **Run** the executable, click **Démarrer** (Start) in `FEN_Supervision`, then **Tests unitaires** (Unit tests).
5. **Run the end-to-end tests**:

   ```powershell
   pwsh -File tests\Test-McpServeur.ps1 -Url http://127.0.0.1:8080/mcp -Jeton $env:MCP_AUTH_TOKEN
   # or, if the token is in a secret file ([HTTP] jeton_fichier):
   pwsh -File tests\Test-McpServeur.ps1 -FichierJeton C:\ProgramData\mcp_windev\secrets\jeton.txt
   # with the second database, to add the isolation tests between databases:
   pwsh -File tests\Test-McpServeur.ps1 -Jeton $env:MCP_AUTH_TOKEN -Base2 MCP_TEST2
   ```

6. **Connect an MCP client**, for example:

   ```powershell
   claude mcp add --transport http hfsql http://127.0.0.1:8080/mcp --header "Authorization: Bearer $env:MCP_AUTH_TOKEN"
   ```

### Configuration

For each setting, the environment variable `MCP_<SECTION>_<KEY>` takes precedence over the INI file, which itself takes precedence over the default value. Examples: `MCP_HFSQL_BASE`, `MCP_HTTP_PORT`, and `MCP_TABLES_AUTORISEES` for the `[MCP]` section.

The INI file read is, in order of priority:
1. the one given by the `/config=<path>` command-line parameter;
2. otherwise the one given by the `MCP_CONFIG` variable;
3. otherwise `mcp_hfsql.ini` next to the executable.

The startup log shows where each value comes from. The details, per-service secrets and the multi-database case are described in §4 bis of the [integration guide](sources_wl/LISEZMOI_integration.md).

| Section | Main keys |
|---|---|
| `[HTTP]` | `adresse` (address, 127.0.0.1), `port` (8080), `chemin` (path, /mcp), `corps_max_octets` (max body size), `delai_lecture_cs` (read timeout), `origines_autorisees` (allowed origins) |
| `[HFSQL]` | `serveur` (host:port), `base` (default database), `bases` (other exposed databases), `utilisateur` (user), `cryptage` (encryption: `non`, `rc5_12`, `rc5_16`), `mot_de_passe_fichiers…` (protected files, via `HPasse`) |
| `[Base_<NAME>]` | optional, per database: `base` (actual name), `serveur`, `utilisateur`, `mot_de_passe_variable`, `mot_de_passe_fichier`, `tables_autorisees` (`*` = all), `colonnes_masquees`, `description` |
| `[MCP]` | `versions_protocole`, `limite_defaut`, `limite_max`, `tables_autorisees` (allowed tables), `colonnes_masquees` (masked columns), `erreurs_detaillees` (detailed errors), `taille_max_valeur` (text truncated, binary replaced), `taille_max_reponse` |
| `[Journal]` | `repertoire` (log directory), `niveau` (level: DEBUG, INFO, AVERT, ERREUR) |

| Environment variable | Purpose |
|---|---|
| `MCP_CONFIG` | Path of the INI file |
| `MCP_AUTH_TOKEN` | Bearer token expected from clients (24 characters minimum; without a token, the server refuses to start). Name configurable with `[HTTP] jeton_variable`; alternative: `[HTTP] jeton_fichier` |
| `MCP_HFSQL_MOTDEPASSE` | Password of the HFSQL user. Name configurable with `[HFSQL] mot_de_passe_variable`; alternative: `[HFSQL] mot_de_passe_fichier` |
| `MCP_HFSQL_MDP_FICHIERS` | Password of protected HFSQL files (`HPasse`), shared by all databases. Equivalent of the `[HFSQL] mot_de_passe_fichiers` key |
| `MCP_<SECTION>_<KEY>` | Overrides any key of the INI file |

### Security

- **Authentication**: `Authorization: Bearer <token>` is required, otherwise `401`. The token is compared in constant time.
- **Read-only**: the guarantee relies on an HFSQL user that only has read permission. The `COL_GardeSQL` filter adds a layer of protection: it rejects anything that is not a `SELECT`, multiple statements, comments, write or schema keywords (`INSERT`, `UPDATE`, `DELETE`, `DROP`, `ALTER`, `TRUNCATE`, `INTO`…) and tables outside the allow list.
- **Volume**: 100 rows at most, and the server never reads more than `limite + 1` rows.
- **Masking**: the columns listed in `colonnes_masquees` are removed from descriptions and results. An SQL alias bypasses this masking: for sensitive data, remove the permission on the HFSQL side.
- **Network exposure**: the server listens on `127.0.0.1` by default, and TLS is handled by the reverse proxy. Any request carrying an `Origin` header that is not allowed is rejected (`403`).
- **Errors**: the client only receives a generic message and an incident identifier. The details go to `Journal/mcp_YYYYMMDD.log`, where the token and the password are never written.

### Tests

| Level | Tool | Coverage |
|---|---|---|
| Unit | `tests/TestsUnitaires.wl`, "Tests unitaires" button | SQL filter (accepted and rejected cases), JSON serialization, JSON-RPC engine, token comparison, masking |
| End-to-end | `tests/Test-McpServeur.ps1` | MCP initialization, table listing, schema description, bounded SELECT (5, 50, 500 capped at 100), rejection of write queries, rejection of unauthenticated calls, HTTP status codes (202, 400, 401, 403, 404, 405), JSON-RPC errors; with `-Base2`, isolation between databases (cross reads, masking, tables specific to each database) |
| Real database | `tests/Test-BaseReelle.ps1 -Base <name>` | For each table: description, then reading of a few rows. The report (`-Rapport`) gives, for each column, the type and the shape of the values, without their content |

Exit codes of `Test-McpServeur.ps1`: `0` if everything passes, `1` on failure, `2` if the server cannot be reached.

### Documentation

- [`cahier_des_charges.md`](cahier_des_charges.md): requirements (French).
- [`sources_wl/LISEZMOI_integration.md`](sources_wl/LISEZMOI_integration.md): step-by-step integration, API points to check, Windows service configuration, Traefik, known limitations (French).

### License

This project is released under the [MIT](LICENSE) license, © 2026 LG-EloNeva. WinDev, WLangage and HFSQL are trademarks of PC SOFT. The WinDev template and the WinDev framework DLLs are not included in this repository.

---

<a id="francais"></a>

## Français : serveur MCP HFSQL en WinDev 2025

Serveur **MCP** (Model Context Protocol) écrit en **WLangage sous WinDev 2025**. Il permet à un client ou à un agent IA d'interroger une base **HFSQL Client/Serveur** en **lecture seule**, sans driver ODBC. Le besoin est décrit dans [`cahier_des_charges.md`](cahier_des_charges.md).

> **État (23/11/2026)** : le projet compile sans erreur sous WinDev 2025. Les tests unitaires (114) passent, et les tests de bout en bout (`tests/Test-McpServeur.ps1`) donnent **64/64** sur un serveur HFSQL Client/Serveur local, dans la configuration exécutable de mise au point, avec deux bases exposées. Une base réelle avec connexion chiffrée RC5, fichiers protégés par mot de passe, mémos image, rubriques JSON et dates-heures se lit correctement (`tests/Test-BaseReelle.ps1`). Le branchement d'un client MCP réel reste à valider. Les particularités de WinDev 2025 rencontrées et les limites connues sont décrites au §3 de [`sources_wl/LISEZMOI_integration.md`](sources_wl/LISEZMOI_integration.md).
>
> **Renommage (04/12/2026)** : le projet WinDev s'appelle désormais `mcp_hfsql` (`mcp_hfsql.wdp`). L'exécutable de mise au point devient `windev_mcp_hfsql.exe` (au lieu de `mcp_windev.exe`), et le fichier de configuration par défaut devient `mcp_hfsql.ini` (au lieu de `mcp_windev.ini`). Le répertoire des secrets utilisé dans les exemples (`C:\ProgramData\mcp_windev\`) garde l'ancien nom. Après le renommage et la recompilation, les tests unitaires (114) passent de nouveau et les tests de bout en bout donnent **64/64**, avec le fichier `mcp_hfsql.ini` lu par défaut.
>
> **Service Windows (04/12/2026)** : validé. Le service a été installé avec `sc.exe` sous le compte LocalSystem. Il lit le jeton dans le fichier secret (`[HTTP] jeton_fichier`) et n'expose qu'une base. Les tests de bout en bout donnent **63/63**, une première fois juste après le démarrage puis une seconde fois quelques minutes plus tard. Il y a un test de moins qu'avec l'exécutable de test parce que le script ajoute un test par base exposée en plus de la base par défaut. Pour que le service reste actif après l'initialisation du projet, la procédure `ServiceBoucle` doit être déclarée comme traitement en boucle de la configuration Service. Sinon, l'application se termine aussitôt et Windows signale l'erreur 1067.

### Fonctionnalités

- **Transport** : HTTP, `POST /mcp` (Streamable HTTP, réponses JSON uniquement), prévu pour fonctionner derrière un reverse proxy TLS (Traefik + Let's Encrypt).
- **Protocole** : JSON-RPC 2.0. Méthodes `initialize`, `notifications/initialized`, `ping`, `tools/list` et `tools/call`.
- **Outils MCP** :

| Outil | Entrées | Sortie |
|---|---|---|
| `hfsql_lister_bases` | aucune | `{ base_defaut, nombre, bases[{ nom, description, defaut }] }` |
| `hfsql_lister_tables` | `base` (facultatif) | `{ base, nombre, tables[] }` |
| `hfsql_decrire_table` | `table` (obligatoire), `base` (facultatif) | `{ base, table, nombre_colonnes, colonnes[{ nom, type, type_hfsql, taille, libelle }] }` |
| `hfsql_requete_lecture` | `sql` (SELECT, obligatoire), `limite` (défaut 50, maximum 100), `base` (facultatif) | `{ base, nombre_lignes, tronque, limite, colonnes[], lignes[] }` |

Un même serveur peut exposer **plusieurs bases** (`[HFSQL] bases`). Chaque base peut avoir son propre serveur, son utilisateur, son secret, ses tables autorisées et ses colonnes masquées (section `[Base_<NOM>]`). Sans argument `base`, les outils utilisent la base par défaut.

Les erreurs d'exécution sont renvoyées comme résultats d'outil avec `isError: true`. Le service n'est jamais interrompu.

### Architecture

```
socket TCP ─► COL_HttpServeur ─► COL_JsonRpc ─► COL_OutilsMCP ─► COL_GardeSQL
              (chemin, méthode,    (JSON-RPC 2.0,  (descripteurs,     (filtre lecture seule)
               Bearer, Origin)      méthodes MCP)   arguments)      ─► COL_HFSQL
                                                                       (connexion C/S, tables,
                                                                        schéma, SELECT borné)
COL_Config (INI + variables d'environnement)   COL_Journal (journal quotidien, incidents)
```

- Le serveur HTTP est un mini-serveur HTTP/1.1 écrit sur les sockets WLangage. Un thread d'écoute traite les requêtes l'une après l'autre et possède sa propre connexion HFSQL.
- Le moteur JSON-RPC ne dépend pas de HTTP : `TraiteMessage(corps)` renvoie `(code HTTP, corps)`.
- Les tables sont découvertes dynamiquement (`HListeFichier`, `HDéclareExterne`) : le projet n'a **pas d'analyse**.
- Deux configurations partagent ce code :
  - **Exécutable Windows 64 bits** (`Exe\Exécutable Windows 64 bits\windev_mcp_hfsql.exe`), pour la mise au point, avec la fenêtre `FEN_Supervision` ;
  - **Service Windows** (`Exe\Service MCP HFSQL\Service MCP HFSQL.exe`), pour la production.

  Chacune lit par défaut le fichier `mcp_hfsql.ini` placé à côté de son exécutable. Si ce fichier est absent, le serveur démarre quand même avec les variables d'environnement et les valeurs par défaut, et écrit un avertissement dans le journal.

### Arborescence

```
mcp_hfsql/
├── LICENSE                        licence MIT
├── cahier_des_charges.md          besoin initial
├── mcp_hfsql.wdp, *.wdg           projet WinDev 2025 (format texte)
├── sources_wl/                    code WLangage, un fichier par élément WinDev
│   ├── LISEZMOI_integration.md    guide d'intégration détaillé
│   ├── COL_Config.wl              configuration
│   ├── COL_Journal.wl             journal technique
│   ├── COL_HttpServeur.wl         serveur HTTP sur sockets
│   ├── COL_JsonRpc.wl             moteur JSON-RPC / MCP, utilitaires JSON
│   ├── COL_OutilsMCP.wl           outils MCP
│   ├── COL_HFSQL.wl               accès HFSQL natif
│   ├── COL_GardeSQL.wl            filtre lecture seule
│   ├── Projet_Code.wl             code du projet, boucle du service
│   └── FEN_Supervision.wl         fenêtre de supervision
├── config/
│   └── mcp_hfsql.ini.exemple      configuration commentée
├── outils/
│   └── Convert-WlVersWdg.ps1      réinjecte un .wl dans une collection .wdg (projet fermé)
└── tests/
    ├── TestsUnitaires.wl          tests sans base ni réseau (collection COL_Tests)
    ├── Test-McpServeur.ps1        tests HTTP de bout en bout (PowerShell 7)
    ├── Test-BaseReelle.ps1        exploration d'une base réelle (types et formes des valeurs)
    ├── base_test.sql              base de test HFSQL (MCP_TEST)
    └── base_test2.sql             seconde base de test (MCP_TEST2, isolation entre bases)
```

### Démarrage rapide

Prérequis : WinDev 2025, un serveur HFSQL Client/Serveur et PowerShell 7 pour les tests.

Le gabarit utilisé par la fenêtre de supervision (« 300 Eleven_Palette ») appartient à PC SOFT. Il est installé avec WinDev 2025 et n'est pas fourni dans ce dépôt (le dossier `Themes/` est exclu). Si WinDev ne le retrouve pas à l'ouverture du projet, réappliquez-le depuis *Projet > Description > Style*.

1. **Intégrer le code** dans le projet : créer les collections, la fenêtre et le code du projet à partir de `sources_wl/`, comme indiqué dans [`LISEZMOI_integration.md`](sources_wl/LISEZMOI_integration.md) (§2), puis compiler.
2. **Préparer les bases** : créer la base `MCP_TEST`, exécuter `tests/base_test.sql` dans le Centre de Contrôle HFSQL, puis créer l'utilisateur `mcp_lecteur` avec le seul droit de lecture. Pour tester plusieurs bases, créer aussi `MCP_TEST2` sur le même serveur, y exécuter `tests/base_test2.sql`, donner à `mcp_lecteur` le seul droit de lecture sur cette base, puis l'exposer dans `mcp_hfsql.ini` (`[HFSQL] bases=MCP_TEST2` et une section `[Base_MCP_TEST2]` avec `tables_autorisees=*`).
3. **Configurer** : copier `config/mcp_hfsql.ini.exemple` en `mcp_hfsql.ini` à côté de l'exécutable, puis définir les secrets :

   ```powershell
   $jeton = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
   [Environment]::SetEnvironmentVariable('MCP_AUTH_TOKEN', $jeton, 'User')
   [Environment]::SetEnvironmentVariable('MCP_HFSQL_MOTDEPASSE', '<mot de passe>', 'User')
   ```

   Utiliser `'Machine'` à la place de `'User'` pour le service Windows.
4. **Lancer** l'exécutable, cliquer sur **Démarrer** dans `FEN_Supervision`, puis sur **Tests unitaires**.
5. **Tester de bout en bout** :

   ```powershell
   pwsh -File tests\Test-McpServeur.ps1 -Url http://127.0.0.1:8080/mcp -Jeton $env:MCP_AUTH_TOKEN
   # ou, si le jeton est dans un fichier secret ([HTTP] jeton_fichier) :
   pwsh -File tests\Test-McpServeur.ps1 -FichierJeton C:\ProgramData\mcp_windev\secrets\jeton.txt
   # avec la seconde base, pour ajouter les tests d'isolation entre bases :
   pwsh -File tests\Test-McpServeur.ps1 -Jeton $env:MCP_AUTH_TOKEN -Base2 MCP_TEST2
   ```

6. **Brancher un client MCP**, par exemple :

   ```powershell
   claude mcp add --transport http hfsql http://127.0.0.1:8080/mcp --header "Authorization: Bearer $env:MCP_AUTH_TOKEN"
   ```

### Configuration

Pour chaque réglage, la variable d'environnement `MCP_<SECTION>_<CLE>` est prioritaire sur le fichier INI, qui est lui-même prioritaire sur la valeur par défaut. Exemples : `MCP_HFSQL_BASE`, `MCP_HTTP_PORT`, et `MCP_TABLES_AUTORISEES` pour la section `[MCP]`.

Le fichier INI lu est, par ordre de priorité :
1. celui passé par le paramètre `/config=<chemin>` ;
2. sinon celui de la variable `MCP_CONFIG` ;
3. sinon `mcp_hfsql.ini` à côté de l'exécutable.

Le journal de démarrage indique l'origine de chaque valeur. Le détail, les secrets par service et le cas de plusieurs bases sont décrits au §4 bis du [guide d'intégration](sources_wl/LISEZMOI_integration.md).

| Section | Clés principales |
|---|---|
| `[HTTP]` | `adresse` (127.0.0.1), `port` (8080), `chemin` (/mcp), `corps_max_octets`, `delai_lecture_cs`, `origines_autorisees` |
| `[HFSQL]` | `serveur` (hôte:port), `base` (base par défaut), `bases` (autres bases exposées), `utilisateur`, `cryptage` (`non`, `rc5_12`, `rc5_16`), `mot_de_passe_fichiers…` (fichiers protégés, via `HPasse`) |
| `[Base_<NOM>]` | facultatif, par base : `base` (nom réel), `serveur`, `utilisateur`, `mot_de_passe_variable`, `mot_de_passe_fichier`, `tables_autorisees` (`*` = toutes), `colonnes_masquees`, `description` |
| `[MCP]` | `versions_protocole`, `limite_defaut`, `limite_max`, `tables_autorisees`, `colonnes_masquees`, `erreurs_detaillees`, `taille_max_valeur` (texte tronqué, binaire remplacé), `taille_max_reponse` |
| `[Journal]` | `repertoire`, `niveau` (DEBUG, INFO, AVERT, ERREUR) |

| Variable d'environnement | Rôle |
|---|---|
| `MCP_CONFIG` | Chemin du fichier INI |
| `MCP_AUTH_TOKEN` | Jeton Bearer attendu des clients (24 caractères minimum ; sans jeton, le serveur refuse de démarrer). Nom modifiable par `[HTTP] jeton_variable` ; alternative : `[HTTP] jeton_fichier` |
| `MCP_HFSQL_MOTDEPASSE` | Mot de passe de l'utilisateur HFSQL. Nom modifiable par `[HFSQL] mot_de_passe_variable` ; alternative : `[HFSQL] mot_de_passe_fichier` |
| `MCP_HFSQL_MDP_FICHIERS` | Mot de passe des fichiers HFSQL protégés (`HPasse`), commun à toutes les bases. Équivalent de la clé `[HFSQL] mot_de_passe_fichiers` |
| `MCP_<SECTION>_<CLE>` | Surcharge de n'importe quelle clé du fichier INI |

### Sécurité

- **Authentification** : `Authorization: Bearer <jeton>` obligatoire, sinon `401`. Le jeton est comparé en temps constant.
- **Lecture seule** : la garantie repose sur un utilisateur HFSQL qui n'a que le droit de lecture. Le filtre `COL_GardeSQL` ajoute une protection : il rejette tout ce qui n'est pas un `SELECT`, plusieurs instructions, les commentaires, les mots-clés d'écriture ou de structure (`INSERT`, `UPDATE`, `DELETE`, `DROP`, `ALTER`, `TRUNCATE`, `INTO`…) et les tables hors liste blanche.
- **Volumétrie** : 100 lignes au maximum, et le serveur ne lit jamais plus de `limite + 1` lignes.
- **Masquage** : les colonnes de `colonnes_masquees` sont retirées des descriptions et des résultats. Un alias SQL contourne ce masquage : pour une donnée sensible, il faut retirer le droit côté HFSQL.
- **Exposition réseau** : l'écoute se fait sur `127.0.0.1` par défaut, et le TLS est assuré par le reverse proxy. Toute requête qui porte un en-tête `Origin` non autorisé est refusée (`403`).
- **Erreurs** : le client ne reçoit qu'un message générique et un identifiant d'incident. Le détail va dans `Journal/mcp_AAAAMMJJ.log`, où le jeton et le mot de passe ne sont jamais écrits.

### Tests

| Niveau | Outil | Couverture |
|---|---|---|
| Unitaire | `tests/TestsUnitaires.wl`, bouton « Tests unitaires » | Filtre SQL (cas acceptés et rejetés), sérialisation JSON, moteur JSON-RPC, comparaison du jeton, masquage |
| Bout en bout | `tests/Test-McpServeur.ps1` | Initialisation MCP, listage des tables, description de schéma, SELECT borné (5, 50, 500 ramené à 100), rejet des requêtes d'écriture, rejet des appels non authentifiés, codes HTTP (202, 400, 401, 403, 404, 405), erreurs JSON-RPC ; avec `-Base2`, isolation entre bases (lectures croisées, masquage, tables propres à chaque base) |
| Base réelle | `tests/Test-BaseReelle.ps1 -Base <nom>` | Pour chaque table : description puis lecture de quelques lignes. Le rapport (`-Rapport`) donne, par colonne, le type et la forme des valeurs, sans leur contenu |

Codes de sortie de `Test-McpServeur.ps1` : `0` si tout passe, `1` en cas d'échec, `2` si le serveur est injoignable.

### Documentation

- [`cahier_des_charges.md`](cahier_des_charges.md) : besoin et exigences.
- [`sources_wl/LISEZMOI_integration.md`](sources_wl/LISEZMOI_integration.md) : intégration pas à pas, points d'API à vérifier, configuration Service Windows, Traefik, limites connues.

### Licence

Ce projet est distribué sous licence [MIT](LICENSE), © 2026 LG-EloNeva. WinDev, WLangage et HFSQL sont des marques de PC SOFT. Le gabarit WinDev et les DLL du framework WinDev ne sont pas fournis dans ce dépôt.
