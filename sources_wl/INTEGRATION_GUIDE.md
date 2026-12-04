# HFSQL MCP server in WinDev 2025: integration guide

*English translation of [`LISEZMOI_integration.md`](LISEZMOI_integration.md) (French). Code identifiers, configuration keys, WinDev menu names and WinDev messages are left in French, as they appear in the code and in a French WinDev installation; a translation is given in parentheses where useful.*

This folder contains the WLangage code of the MCP server defined in `cahier_des_charges.md` (requirements). The code is split by WinDev element, to be created in the editor. The project files (`.wdp`, `.wdg`) are never edited directly, because their `internal_properties` are encrypted.

## 1. Delivered content

| File | WinDev element to create | Role |
|---|---|---|
| `COL_Config.wl` | `COL_Config` collection | INI file and environment variables, column masking |
| `COL_Journal.wl` | `COL_Journal` collection | Daily log, incident identifiers |
| `COL_GardeSQL.wl` | `COL_GardeSQL` collection | Read-only filter (pure functions) |
| `COL_JsonRpc.wl` | `COL_JsonRpc` collection | JSON-RPC 2.0 / MCP engine and JSON helpers |
| `COL_OutilsMCP.wl` | `COL_OutilsMCP` collection | `tools/list`, `tools/call` routing, argument checks |
| `COL_HFSQL.wl` | `COL_HFSQL` collection | C/S connection, listing, description, bounded SELECT |
| `COL_HttpServeur.wl` | `COL_HttpServeur` collection | HTTP/1.1 server on sockets, life cycle |
| `Projet_Code.wl` | Project code + `ServiceBoucle` procedure | Initialization and closing, service loop |
| `FEN_Supervision.wl` | `FEN_Supervision` window | Start/Stop, log, unit tests |
| `..\tests\TestsUnitaires.wl` | `COL_Tests` collection | Tests without database or network |
| `..\tests\Test-McpServeur.ps1` | (PowerShell 7 script) | End-to-end HTTP tests |
| `..\tests\base_test.sql` | (HFSQL Control Center) | Test database and instructions for the read-only user |
| `..\config\mcp_hfsql.ini.exemple` | (to copy as `mcp_hfsql.ini`) | Configuration |

Architecture: `socket` → `COL_HttpServeur` (HTTP checks) → `TraiteMessage` (`COL_JsonRpc`) → `COL_OutilsMCP` → `COL_GardeSQL` / `COL_HFSQL`. The JSON-RPC engine knows nothing about HTTP: `TraiteMessage(corps)` returns `(HTTP status, body)`.

## 2. Integration into the project

1. **Collections.** The empty `mcp_procedures` collection can be renamed to `COL_Config` or deleted. For each `COL_*.wl` file:
   - create the global procedure collection with the same name;
   - copy the `[Déclarations globales de …]` (global declarations) block into the global declarations of the collection;
   - create one global procedure per `PROCÉDURE …` block, with the same name and the code that follows (the header comment can be pasted too).
2. **Project code.** Paste the `[Initialisation du projet]` (project initialization) and `[Fermeture du projet]` (project closing) sections of `Projet_Code.wl`. Put the `ServiceBoucle` procedure in `COL_HttpServeur`. The initialization holds the **global declarations of the project**: in WinDev 2025, a variable declared in a collection is only visible to the procedures of that collection (constants and procedures, however, are visible everywhere). Any variable shared between collections, or read by the window, is therefore declared in the project code.
3. **`FEN_Supervision` window.** Create a blank window with the controls listed at the top of `FEN_Supervision.wl`, paste the event code, then create the local procedure `RafraîchitAffichage`. It becomes the **first window** of the "Exécutable Windows 64 bits" (Windows 64-bit executable) configuration.
4. **Compilation.** The collections call each other: compile once everything is pasted (Ctrl+F7 / "Recompiler le projet"). The project uses **neither an analysis nor ODBC**.
5. **Configuration.** Copy `config\mcp_hfsql.ini.exemple` to `mcp_hfsql.ini` next to the executable. When debugging from the editor, `fRepExe()` points to the project's `Exe` directory. Then set the secrets:

```powershell
# Random token of 64 hexadecimal characters
$jeton = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
[Environment]::SetEnvironmentVariable('MCP_AUTH_TOKEN', $jeton, 'Machine')        # admin console
[Environment]::SetEnvironmentVariable('MCP_HFSQL_MOTDEPASSE', '<password>', 'Machine')
```

For debugging, the `User` level is enough; then restart WinDev so that it sees the variables. Without a token (or with a token shorter than 24 characters), **the server refuses to start**.

## 3. API points to check at the first compilation

The code was written without a WinDev compiler at hand. Each uncertain point is isolated in a single procedure, to be fixed in one place if needed.

| Point | Where | What to check |
|---|---|---|
| Reading an environment variable | `VariableEnvironnement` (`COL_Config`) | `SysEnvironnement(nom)` does return the value of the variable; otherwise, adapt this procedure only. |
| Access by name to the members of a `Variant` | `JsonExiste` / `JsonMembre` (`COL_JsonRpc`), `HFSQLLigneVersVariant` (`COL_HFSQL`), `vPropLimite["default"]` | Syntax `v[sNom]` and `v[sNom]..Existe`. |
| Member case and empty objects or arrays in JSON | `TestsJson` (`COL_Tests`) | The unit tests check that `VariantVersJSON` keeps the case of `protocolVersion`/`isError`. MCP is case-sensitive: if the case is not kept, these objects must be built with the `JSON` type. Empty objects and arrays go through markers (`JSON_OBJET_VIDE`, `JSON_TABLEAU_VIDE`). |
| `wl*` constants | `JsonEstChaîne` (`COL_JsonRpc`), `TypeCatégorie` (`COL_HFSQL`) | Remove any constant that does not exist (for example `wlChaîneAnsi`). |
| Raw HTTP sockets | `HttpTraiteConnexion` | `SocketChangeModeTransmission(canal, SocketSansMarqueurFin)` is **mandatory**. `SocketLit` / `SocketAttendConnexion` timeouts are in hundredths of a second. |
| `Position` on a `Buffer` | `HttpLitEntêtes` | Search for `CR LF CR LF` in a buffer. Otherwise, search in `UTF8VersChaîne(buffer)`: HTTP headers are ASCII. |
| Named connections | `HFSQLConnecte` | `HDécritConnexion(nom, utilisateur, mot de passe, serveur, base, hAccèsHFClientServeur, hOLecture)`, then the connection **name** passed to `HOuvreConnexion`, `HListeFichier`, `HDéclareExterne` and `HExécuteRequêteSQL`. |
| `HListeFichier(connexion)` | `HFSQLTablesDisponibles` | Format of the names returned in C/S, with or without `.fic`. `HFSQLNomLogique` normalizes both forms. |
| `HDéclareExterne(<nom>.fic, alias, connexion)` | `HFSQLDécrireTable` | C/S syntax confirmed by the documentation: physical name relative to the database, extension included (`.\sousrep\fichier.fic` if the database has subdirectories). The "chaîne secrète" (secret string) warning is a false positive caused by the Classic syntax. A password-protected file requires `HPasse(alias, mot de passe)` before the call (done by `HFSQLAppliqueMotDePasse`). |
| Item properties | `HFSQLDescriptionColonne` | `..Type`, `..Taille`, `..Libellé` through the `{alias.rubrique, indRubrique}` indirection. |
| NULL in queries | `HFSQLValeurVersJson` | `..Null` only returns True if NULL handling is enabled; otherwise, a NULL value arrives empty or as 0. |
| `<COMPILE SI Configuration = "…">` | Project code | The name must be exactly the name of the Service configuration. |
| Service loop | `ServiceBoucle` | Depending on the Service configuration wizard (see §4). |

### WinDev 2025 quirks found during integration

| Finding | Consequence in the code |
|---|---|
| A variable declared in a collection is only visible to the procedures of that collection (constants and procedures are visible everywhere). | Shared variables are declared in the project initialization code. |
| `TypeVar(v)` on a `Variant` returns `wlVariant` (31). | The type of the contained value is read with `v..Type`. |
| A multiple return value does not accept any value in a slot of type `Variant` (error 1021). | The tools return their objects as JSON text: `(boolean, string, string)`. |
| A `Variant` holding a WLangage array becomes an "array (variant)" again once returned, and can no longer be passed as a `Variant` parameter. | JSON arrays are written as text (`JsonTableauChaînes`, `JsonTableauJson`), then reinjected by `JsonSérialise`. |
| The loop variable of a `POUR TOUTE CHAÎNE` (for each string) loop cannot be modified. | An intermediate variable is used. |
| The constant of the HFSQL C/S provider is `hAccèsHFClientServeur`. | — |
| `HDécritConnexion(…, hOLecture, "", hCryptageNon)` fails (error 70501, "constante incorrecte", incorrect constant); `hCryptageRC5_16` is accepted. | Without encryption, `HFSQLConnecte` does not send the options parameter. |
| Without an analysis, an SQL query fails, even in Client/Server and whatever the mode (`hRequêteDéfaut` or `hRequêteSansCorrection`): "Aucune analyse n'est ouverte et le fichier de données <X> n'a pas été décrit" (no analysis is open and data file <X> has not been described; error 70018, returned by the server). | `HFSQLDéclareTables` declares on demand, with `HDéclareExterne`, the tables named after `FROM`/`JOIN`, under their own name (once per connection, and only the exposed tables). |
| An HFSQL date item (type code `..Type` = 14) arrives as a `YYYYMMDD` string: `TypeVar` classifies it as text. | `HFSQLCatégorieColonne` gives priority to the HFSQL code (`HFSQL_TYPE_DATE`), and the value is reformatted as `YYYY-MM-DD`. Times and date-times are not recognized yet (no test column) and are returned raw. |
| HFSQL type codes (`..Type`) observed: 1, 5, 19 integer; 9 and 20 integer (classified as "other" by `TypeVar`); 2 text; 15 text memo; 14 date; 18 binary or image memo; 24 date-time; 27 boolean; 31 numeric; 38 JSON. | `HFSQLCatégorieColonne` recognizes 9, 14, 20 and 38 by their code; date-time (24) is correctly typed by `TypeVar` and is returned as `YYYY-MM-DDTHH:mm:SS`. |
| Without NULL handling, a NULL value is read as empty (`""`, 0). | Only empty dates become `null`. For faithful `null` values, NULL handling would have to be enabled on the HFSQL side. |
| Any successful `H*` call resets the current HFSQL error. | `HErreurInfo` is read right after the failure, before any other `H*` function. |

### Updating the code from the `.wl` files

The project is in text format: the code of the collections is stored in clear text in the `.wdg` files. `outils\Convert-WlVersWdg.ps1` injects a `.wl` file into an **existing** collection: it replaces the global declarations and the procedures, keeps the identifiers of the procedures already known, and deletes the `.wdg.cache` file. The **project must be closed** in WinDev during the operation. A collection must first be created in WinDev, because its entry in the `.wdp` file carries an encrypted block.

## 4. Windows service configuration (production)

1. Create a configuration with *Projet > Nouvelle configuration > Service* (Project > New configuration > Service) and name it **`Service MCP HFSQL`** (same name as in the `<COMPILE SI>` of the project code).
2. The project initialization code starts the server in this configuration. **You must declare `ServiceBoucle` as the loop procedure** in the description of the Service configuration (every 5 seconds). This procedure also restarts listening if the thread has stopped. Without a loop procedure, the application exits as soon as the project initialization ends. The log then shows "Serveur MCP démarré" (MCP server started) followed a few milliseconds later by "Serveur MCP arrêté" (MCP server stopped), and Windows reports error 1067 (observed on 2026-12-04).
3. Do not include `FEN_Supervision` or `COL_Tests` in this configuration (*Projet > Configurations > Éléments*).
4. Service account: a dedicated local account without privileges. It needs to read the executable's directory and to write to the log directory. Set up automatic start and restart on failure.
5. Secrets and settings: see §4 bis. Restart the service after any change.

## 4 bis. Configuration: sources and priorities

**File read.** The server reads, in this order:
1. the file given by the `/config=<path>` command-line parameter;
2. otherwise the one given by the `MCP_CONFIG` variable;
3. otherwise `mcp_hfsql.ini` next to the executable.

A relative path starts from the executable's directory. A file designated explicitly (`/config` or `MCP_CONFIG`) but not found blocks the startup.

**Override by environment variable.** Each key of the file can be replaced by the variable `MCP_<SECTION>_<KEY>`, in upper case. The keys of the `[MCP]` section are written `MCP_<KEY>`. The variable takes precedence over the file, which itself takes precedence over the default value.

| Key | Variable |
|---|---|
| `[HFSQL] base` | `MCP_HFSQL_BASE` |
| `[HFSQL] serveur` | `MCP_HFSQL_SERVEUR` |
| `[HFSQL] utilisateur` | `MCP_HFSQL_UTILISATEUR` |
| `[HTTP] port` | `MCP_HTTP_PORT` |
| `[MCP] tables_autorisees` | `MCP_TABLES_AUTORISEES` |
| `[Journal] niveau` | `MCP_JOURNAL_NIVEAU` |

At startup, the log shows the file read and where each value comes from (`variable …`, `fichier` (file) or `défaut` (default)). A secret only appears as `(défini)` (set) or `(vide)` (empty), never in clear text.

**Secrets.** For the token (`[HTTP] jeton…`) as for the HFSQL password (`[HFSQL] mot_de_passe…`), the server looks in this order:
1. the environment variable named by `jeton_variable` or `mot_de_passe_variable` (by default `MCP_AUTH_TOKEN` and `MCP_HFSQL_MOTDEPASSE`);
2. the first line of the `jeton_fichier` or `mot_de_passe_fichier` file. A designated file that is missing or empty blocks the startup;
3. the `jeton` or `mot_de_passe` key itself, reserved for debugging.

**Service-specific variables rather than machine variables.** A Machine variable can be read by every process on the machine. Windows lets you give environment variables to a single service, through the `Environment` value (REG_MULTI_SZ) of its registry key. Example, in an administrator console:

```powershell
$service = '<service name>'            # Get-Service | Where-Object DisplayName -like '*MCP*'
$jeton   = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$service" -Name Environment -Type MultiString -Value @(
    "MCP_AUTH_TOKEN=$jeton",
    'MCP_HFSQL_MOTDEPASSE=<password>',
    'MCP_HFSQL_BASE=COMPTA'
)
Restart-Service $service
```

Another option: a secret file, readable only by the service account.

```powershell
Set-Content -Path 'D:\mcp\secrets\jeton.txt' -Value $jeton -Encoding ascii -NoNewline
icacls 'D:\mcp\secrets\jeton.txt' /inheritance:r /grant:r '<service account>:R' 'Administrators:F'
# then, in the .ini file: [HTTP] jeton_fichier=D:\mcp\secrets\jeton.txt
```

On a French Windows installation, the administrators group is named `Administrateurs`.

**Several databases in one server.** `[HFSQL] base` designates the default database, and `[HFSQL] bases` lists the other exposed databases. The name of each database (letters, digits, `_`) is the one the agent sees.

Each database inherits the settings of `[HFSQL]` (server, user, password) and of `[MCP]` (`tables_autorisees`, `colonnes_masquees`). An optional `[Base_<NAME>]` section overrides all or part of these settings: `base` (actual name on the server), `serveur`, `utilisateur`, `mot_de_passe_variable` / `mot_de_passe_fichier`, `tables_autorisees` (`*` = all), `colonnes_masquees` and `description`.

The password of `[HFSQL]` is only inherited if the user is the same. Environment variables follow the general rule: `MCP_BASE_<NAME>_<KEY>`, for example `MCP_BASE_COMPTA_SERVEUR`.

```ini
[HFSQL]
serveur=srv-hfsql:4900
base=VENTES
bases=COMPTA
utilisateur=mcp_lecteur

[Base_COMPTA]
description=Accounting: entries, accounts, third parties
utilisateur=mcp_compta
mot_de_passe_variable=MCP_COMPTA_MOTDEPASSE
tables_autorisees=*
colonnes_masquees=*.IBAN
```

On the agent side:
- the 4th tool, `hfsql_lister_bases`, returns the name, the description and the default database. The actual database name, the server and the user are not disclosed;
- the three other tools accept an optional `base` argument, whose possible values are listed in the schema (`enum`). Without this argument, the default database is used;
- a database that is not exposed is rejected (`isError`) before any HFSQL access.

Each database has its own HFSQL connection, named `MCP_CNX_<NAME>`, described by `HDécritConnexion` and opened on first use. A query only targets a single database: there are no joins between databases.

Tables are declared under their own name. Before each query, a referenced table that would still be declared for another database is therefore removed: the query cannot read, by mistake, the table with the same name in another database.

**Encrypted connection and protected files.**
- `cryptage` (encryption: `non`, `rc5_12`, `rc5_16`), in `[HFSQL]` or `[Base_<NAME>]`, is passed to `HDécritConnexion`. It is mandatory when the HFSQL server requires an encrypted connection.
- `mot_de_passe_fichiers` is the password of protected or encrypted data files. It is a secret, resolved like the others: `mot_de_passe_fichiers_variable`, otherwise `mot_de_passe_fichiers_fichier`, otherwise the key itself. It is given by `HPasse` to the logical name (alias) of each table **before** `HDéclareExterne`, for `hfsql_decrire_table` as well as for `hfsql_requete_lecture`. In Client/Server, `HDéclareExterne` has no password parameter, and without a prior `HPasse` the server answers "Mot de passe incorrect pour le fichier de données" (incorrect password for the data file). According to the documentation, `HPasse("*", …)` only applies to files described in the analysis.

**Value size.**
- `[MCP] taille_max_valeur` (2,000 characters by default) truncates long texts (text memos) and gives their original length.
- Binary content (image memo, null byte) becomes `<binaire N octets>` (binary, N bytes).
- `[MCP] taille_max_reponse` (1,000,000 characters by default) stops reading when the result becomes too large: `tronque` (truncated) and `tronque_taille` are then `true`.
- A JSON item (HFSQL code 38, category `json`) is returned as **complete** text, never truncated, since a cut JSON would be unusable. The agent decodes it itself; only `taille_max_reponse` limits the volume.
- An empty binary memo is `null`.

**Several instances.** You can also run one instance per database (separate port, token and account), with:
- one `.ini` file per instance, passed with `/config=`;
- or `MCP_HFSQL_BASE` / `MCP_HTTP_PORT` variables specific to each instance.

Give each instance a different `jeton_variable`, or a secret file. With a WinDev service, one instance corresponds to one installed service; installing several services from the same executable has not been tested.

## 5. Behind Traefik (Let's Encrypt TLS)

The server speaks plain HTTP: it must stay on `127.0.0.1`. Only Traefik is exposed.

```yaml
# Traefik dynamic configuration (file provider)
http:
  routers:
    mcp-hfsql:
      rule: "Host(`mcp.example.com`) && Path(`/mcp`)"
      entryPoints: [websecure]
      service: mcp-hfsql
      tls:
        certResolver: letsencrypt
  services:
    mcp-hfsql:
      loadBalancer:
        servers:
          - url: "http://127.0.0.1:8080"
```

If Traefik runs in Docker on the same machine, the container does not see the host's `127.0.0.1`. You then need to:
- use `http://host.docker.internal:8080`;
- listen on the address of the Docker interface (`[HTTP] adresse`);
- restrict port 8080 in the Windows firewall.

The `Authorization` header is forwarded as is by Traefik.

## 6. Connecting an MCP client

```powershell
# Claude Code
claude mcp add --transport http hfsql https://mcp.example.com/mcp --header "Authorization: Bearer $env:MCP_AUTH_TOKEN"

# MCP Inspector: "Streamable HTTP" transport, server URL, header Authorization: Bearer <token>
npx @modelcontextprotocol/inspector
```

The server implements the Streamable HTTP transport in JSON-response-only mode:
- `POST /mcp` returns `application/json`;
- `GET /mcp` returns `405` (no SSE stream);
- there is no session (`Mcp-Session-Id`).

## 7. Tests

1. **Unit tests** (no database): from the debug executable, "Tests unitaires" button. The report must end with `0 KO` (0 failed).
2. **Test database**: create the `MCP_TEST` database, run `tests\base_test.sql` in the HFSQL Control Center, then create the read-only user `mcp_lecteur` (instructions at the top of the script).
3. **End-to-end HTTP tests**: start the server, then run:

```powershell
pwsh -File tests\Test-McpServeur.ps1 -Url http://127.0.0.1:8080/mcp -Jeton $env:MCP_AUTH_TOKEN
```

The exit code is 0 if all cases pass, 1 on failure and 2 if the server cannot be reached. The cases covered follow §5 of the requirements:
- MCP initialization;
- table listing;
- schema description;
- bounded SELECT (limits 5, 50 by default, and 500 capped at 100);
- rejection of write queries;
- rejection of unauthenticated calls;
- HTTP status codes and JSON-RPC errors.

## 8. Security and known limitations

- **Read-only.** The guarantee relies first on the HFSQL user `mcp_lecteur`, with read permission only and only on the exposed tables. `COL_GardeSQL` is a defense in depth, which rejects:
  - any statement other than `SELECT`;
  - multiple statements and comments;
  - write or schema keywords, and `INTO`;
  - tables outside `tables_autorisees`.
- **Accepted false positives.** A column passed to `EXTRACT(... FROM col)` or `TRIM(... FROM col)` is taken for a table when `tables_autorisees` is set. A double-quoted literal containing a forbidden word (`"DROP"`) is rejected. `WITH` (CTE) is refused.
- **Column masking.** It can be bypassed with an alias in a query (`SELECT MotDePasse AS x`). For a truly sensitive column, deny its reading to `mcp_lecteur` in HFSQL, or do not expose the table.
- **Volume.** The server reads at most `limite + 1` rows and adds `LIMIT limite+1` when the query has neither `TOP` nor `LIMIT`. Queries are processed one at a time (one listening thread); the maximum execution time of a query depends on the HFSQL server settings.
- **Errors.** The client only receives a generic message and an incident identifier. The details (`HErreurInfo(hErrComplet)`, exceptions) are written to `Journal\mcp_YYYYMMDD.log`. The token and the password are never logged. `[MCP] erreurs_detaillees=1` also returns the HFSQL message, which helps the agent fix its SQL syntax.
- **HTTP.** The server accepts:
  - one request per connection (`Connection: close`);
  - no `Transfer-Encoding: chunked` (`411`);
  - headers ≤ 16 KB (`431`);
  - a body ≤ `corps_max_octets` (`413`).

  The token is compared in constant time. Any request with an `Origin` header not listed in `origines_autorisees` is rejected (`403`).
