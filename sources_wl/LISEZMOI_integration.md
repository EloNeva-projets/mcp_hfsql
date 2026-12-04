# Serveur MCP HFSQL en WinDev 2025 : guide d'intégration

Ce dossier contient le code WLangage du serveur MCP défini par `cahier_des_charges.md`. Le code est découpé par élément WinDev, à créer dans l'éditeur. Les fichiers du projet (`.wdp`, `.wdg`) ne sont jamais modifiés directement, car leurs `internal_properties` sont chiffrés.

## 1. Contenu livré

| Fichier | Élément WinDev à créer | Rôle |
|---|---|---|
| `COL_Config.wl` | Collection `COL_Config` | Fichier INI et variables d'environnement, masquage des colonnes |
| `COL_Journal.wl` | Collection `COL_Journal` | Journal quotidien, identifiants d'incident |
| `COL_GardeSQL.wl` | Collection `COL_GardeSQL` | Filtre lecture seule (fonctions pures) |
| `COL_JsonRpc.wl` | Collection `COL_JsonRpc` | Moteur JSON-RPC 2.0 / MCP et utilitaires JSON |
| `COL_OutilsMCP.wl` | Collection `COL_OutilsMCP` | `tools/list`, routage de `tools/call`, contrôle des arguments |
| `COL_HFSQL.wl` | Collection `COL_HFSQL` | Connexion C/S, liste, description, SELECT borné |
| `COL_HttpServeur.wl` | Collection `COL_HttpServeur` | Serveur HTTP/1.1 sur sockets, cycle de vie |
| `Projet_Code.wl` | Code du projet + procédure `ServiceBoucle` | Initialisation et fermeture, boucle du service |
| `FEN_Supervision.wl` | Fenêtre `FEN_Supervision` | Démarrer/Arrêter, journal, tests unitaires |
| `..\tests\TestsUnitaires.wl` | Collection `COL_Tests` | Tests sans base ni réseau |
| `..\tests\Test-McpServeur.ps1` | (script PowerShell 7) | Tests HTTP de bout en bout |
| `..\tests\base_test.sql` | (Centre de Contrôle HFSQL) | Base de test et consignes pour l'utilisateur en lecture seule |
| `..\config\mcp_hfsql.ini.exemple` | (à copier en `mcp_hfsql.ini`) | Configuration |

Architecture : `socket` → `COL_HttpServeur` (contrôles HTTP) → `TraiteMessage` (`COL_JsonRpc`) → `COL_OutilsMCP` → `COL_GardeSQL` / `COL_HFSQL`. Le moteur JSON-RPC ne connaît rien de HTTP : `TraiteMessage(corps)` renvoie `(code HTTP, corps)`.

## 2. Intégration dans le projet

1. **Collections.** La collection vide `mcp_procedures` peut être renommée en `COL_Config` ou supprimée. Pour chaque fichier `COL_*.wl` :
   - créez la collection de procédures globales du même nom ;
   - copiez le bloc `[Déclarations globales de …]` dans les déclarations globales de la collection ;
   - créez une procédure globale par bloc `PROCÉDURE …`, avec le même nom et le code qui suit (le commentaire d'en-tête peut être collé aussi).
2. **Code du projet.** Collez les sections `[Initialisation du projet]` et `[Fermeture du projet]` de `Projet_Code.wl`. Placez la procédure `ServiceBoucle` dans `COL_HttpServeur`. L'initialisation contient les **déclarations globales du projet** : en WinDev 2025, une variable déclarée dans une collection n'est visible que des procédures de cette collection (les constantes et les procédures, elles, sont visibles partout). Toute variable partagée entre collections, ou lue par la fenêtre, se déclare donc dans le code du projet.
3. **Fenêtre `FEN_Supervision`.** Créez une fenêtre vierge avec les champs listés en tête de `FEN_Supervision.wl`, collez le code des événements, puis créez la procédure locale `RafraîchitAffichage`. Elle devient la **première fenêtre** de la configuration « Exécutable Windows 64 bits ».
4. **Compilation.** Les collections s'appellent entre elles : compilez une fois que tout est collé (Ctrl+F7 / « Recompiler le projet »). Le projet n'utilise **ni analyse ni ODBC**.
5. **Configuration.** Copiez `config\mcp_hfsql.ini.exemple` en `mcp_hfsql.ini` à côté de l'exécutable. Pour le débogage sous l'éditeur, `fRepExe()` désigne le répertoire `Exe` du projet. Définissez ensuite les secrets :

```powershell
# Jeton aléatoire de 64 caractères hexadécimaux
$jeton = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
[Environment]::SetEnvironmentVariable('MCP_AUTH_TOKEN', $jeton, 'Machine')        # console admin
[Environment]::SetEnvironmentVariable('MCP_HFSQL_MOTDEPASSE', '<mot de passe>', 'Machine')
```

Pour la mise au point, le niveau `User` suffit ; relancez ensuite WinDev pour qu'il voie les variables. Sans jeton (ou avec un jeton de moins de 24 caractères), **le serveur refuse de démarrer**.

## 3. Points d'API à vérifier à la première compilation

Le code a été écrit sans compilateur WinDev à disposition. Chaque point incertain est isolé dans une seule procédure, à corriger à un seul endroit si besoin.

| Point | Où | Ce qu'il faut vérifier |
|---|---|---|
| Lecture d'une variable d'environnement | `VariableEnvironnement` (`COL_Config`) | `SysEnvironnement(nom)` renvoie bien la valeur de la variable ; sinon, adapter cette seule procédure. |
| Accès par nom aux membres d'un `Variant` | `JsonExiste` / `JsonMembre` (`COL_JsonRpc`), `HFSQLLigneVersVariant` (`COL_HFSQL`), `vPropLimite["default"]` | Syntaxe `v[sNom]` et `v[sNom]..Existe`. |
| Casse des membres et objets ou tableaux vides en JSON | `TestsJson` (`COL_Tests`) | Les tests unitaires vérifient que `VariantVersJSON` conserve `protocolVersion`/`isError` avec leur casse. MCP y est sensible : si la casse n'est pas conservée, il faut construire ces objets avec le type `JSON`. Les objets et tableaux vides passent par des marqueurs (`JSON_OBJET_VIDE`, `JSON_TABLEAU_VIDE`). |
| Constantes `wl*` | `JsonEstChaîne` (`COL_JsonRpc`), `TypeCatégorie` (`COL_HFSQL`) | Supprimer la constante qui n'existe pas (par exemple `wlChaîneAnsi`). |
| Sockets en HTTP brut | `HttpTraiteConnexion` | `SocketChangeModeTransmission(canal, SocketSansMarqueurFin)` est **indispensable**. Délais `SocketLit` / `SocketAttendConnexion` en centièmes de seconde. |
| `Position` sur un `Buffer` | `HttpLitEntêtes` | Recherche de `CR LF CR LF` dans un buffer. Sinon, chercher dans `UTF8VersChaîne(buffer)` : les en-têtes HTTP sont en ASCII. |
| Connexions nommées | `HFSQLConnecte` | `HDécritConnexion(nom, utilisateur, mot de passe, serveur, base, hAccèsHFClientServeur, hOLecture)`, puis le **nom** de la connexion passé à `HOuvreConnexion`, `HListeFichier`, `HDéclareExterne` et `HExécuteRequêteSQL`. |
| `HListeFichier(connexion)` | `HFSQLTablesDisponibles` | Format des noms renvoyés en C/S, avec ou sans `.fic`. `HFSQLNomLogique` normalise les deux formes. |
| `HDéclareExterne(<nom>.fic, alias, connexion)` | `HFSQLDécrireTable` | Syntaxe C/S confirmée par la documentation : nom physique relatif à la base, extension comprise (`.\sousrep\fichier.fic` si la base a des sous-répertoires). L'avertissement « chaîne secrète » est un faux positif dû à la syntaxe Classic. Un fichier protégé par mot de passe exige `HPasse(alias, mot de passe)` avant l'appel (fait par `HFSQLAppliqueMotDePasse`). |
| Propriétés de rubrique | `HFSQLDescriptionColonne` | `..Type`, `..Taille`, `..Libellé` par indirection `{alias.rubrique, indRubrique}`. |
| NULL dans les requêtes | `HFSQLValeurVersJson` | `..Null` ne renvoie Vrai que si la gestion du NULL est active ; sinon, une valeur NULL arrive vide ou à 0. |
| `<COMPILE SI Configuration = "…">` | Code du projet | Le nom doit être exactement celui de la configuration Service. |
| Boucle du service | `ServiceBoucle` | Selon l'assistant de configuration Service (voir §4). |

### Particularités de WinDev 2025 constatées à l'intégration

| Constat | Conséquence dans le code |
|---|---|
| Une variable déclarée dans une collection n'est visible que des procédures de cette collection (les constantes et les procédures sont visibles partout). | Les variables partagées sont déclarées dans le code d'initialisation du projet. |
| `TypeVar(v)` sur un `Variant` renvoie `wlVariant` (31). | Le type de la valeur contenue se lit avec `v..Type`. |
| Un retour multiple n'accepte aucune valeur dans une case de type `Variant` (erreur 1021). | Les outils renvoient leurs objets en texte JSON : `(booléen, chaîne, chaîne)`. |
| Un `Variant` contenant un tableau WLangage redevient « tableau (variant) » une fois renvoyé, et ne se passe plus en paramètre `Variant`. | Les tableaux JSON sont écrits en texte (`JsonTableauChaînes`, `JsonTableauJson`), puis réinjectés par `JsonSérialise`. |
| On ne peut pas modifier la variable de boucle d'un `POUR TOUTE CHAÎNE`. | Une variable intermédiaire est utilisée. |
| La constante du fournisseur HFSQL C/S est `hAccèsHFClientServeur`. | — |
| `HDécritConnexion(…, hOLecture, "", hCryptageNon)` échoue (erreur 70501, « constante incorrecte ») ; `hCryptageRC5_16` est accepté. | Sans cryptage, `HFSQLConnecte` n'envoie pas le paramètre d'options. |
| Sans analyse, une requête SQL échoue, même en Client/Serveur et quel que soit le mode (`hRequêteDéfaut` ou `hRequêteSansCorrection`) : « Aucune analyse n'est ouverte et le fichier de données <X> n'a pas été décrit » (erreur 70018, renvoyée par le serveur). | `HFSQLDéclareTables` déclare à la demande, par `HDéclareExterne`, les tables citées derrière `FROM`/`JOIN`, sous leur propre nom (une fois par connexion, et seulement les tables exposées). |
| Une rubrique date HFSQL (code de type `..Type` = 14) arrive en chaîne `AAAAMMJJ` : `TypeVar` la classe en texte. | `HFSQLCatégorieColonne` donne la priorité au code HFSQL (`HFSQL_TYPE_DATE`), et la valeur est reformatée en `AAAA-MM-JJ`. Les heures et dates-heures ne sont pas encore reconnues (aucune colonne de test) et sortent brutes. |
| Codes de type HFSQL (`..Type`) relevés : 1, 5, 19 entier ; 9 et 20 entier (classés « autre » par `TypeVar`) ; 2 texte ; 15 mémo texte ; 14 date ; 18 mémo binaire ou image ; 24 date-heure ; 27 booléen ; 31 numérique ; 38 JSON. | `HFSQLCatégorieColonne` reconnaît 9, 14, 20 et 38 par leur code ; la date-heure (24) est bien typée par `TypeVar` et sort en `AAAA-MM-JJTHH:mm:SS`. |
| Sans gestion du NULL, une valeur NULL est lue vide (`""`, 0). | Seules les dates vides deviennent `null`. Pour des `null` fidèles, il faudrait activer la gestion du NULL côté HFSQL. |
| Tout appel `H*` réussi remet l'erreur HFSQL courante à zéro. | `HErreurInfo` est lu juste après l'échec, avant toute autre fonction `H*`. |

### Mise à jour du code depuis les fichiers `.wl`

Le projet est au format texte : le code des collections est stocké en clair dans les `.wdg`. `outils\Convert-WlVersWdg.ps1` réinjecte un `.wl` dans une collection **existante** : il remplace les déclarations globales et les procédures, conserve les identifiants des procédures déjà connues et supprime le `.wdg.cache`. Le **projet doit être fermé** dans WinDev pendant l'opération. Une collection doit d'abord être créée dans WinDev, car son entrée dans le `.wdp` porte un bloc chiffré.

## 4. Configuration Service Windows (production)

1. Créez une configuration avec *Projet > Nouvelle configuration > Service* et nommez-la **`Service MCP HFSQL`** (même nom que dans `<COMPILE SI>` du code projet).
2. Le code d'initialisation du projet démarre le serveur dans cette configuration. **Déclarez obligatoirement `ServiceBoucle` comme traitement exécuté en boucle** dans la description de la configuration Service (toutes les 5 secondes). Cette procédure relance aussi l'écoute si le thread s'est arrêté. Sans traitement en boucle, l'application se termine dès la fin de l'initialisation du projet. Le journal affiche alors « Serveur MCP démarré » puis « Serveur MCP arrêté » quelques millisecondes plus tard, et Windows signale l'erreur 1067 (constaté le 04/12/2026).
3. N'incluez pas `FEN_Supervision` ni `COL_Tests` dans cette configuration (*Projet > Configurations > Éléments*).
4. Compte de service : un compte local dédié et sans privilège. Il a besoin de lire le répertoire de l'exécutable et d'écrire dans le répertoire du journal. Configurez un démarrage automatique et un redémarrage en cas d'échec.
5. Secrets et réglages : voir §4 bis. Redémarrez le service après toute modification.

## 4 bis. Configuration : sources et priorités

**Fichier lu.** Le serveur lit, dans cet ordre :
1. le fichier passé par le paramètre `/config=<chemin>` de la ligne de commande ;
2. sinon celui de la variable `MCP_CONFIG` ;
3. sinon `mcp_hfsql.ini` à côté de l'exécutable.

Un chemin relatif part du répertoire de l'exécutable. Un fichier désigné explicitement (`/config` ou `MCP_CONFIG`) mais introuvable bloque le démarrage.

**Surcharge par variable d'environnement.** Chaque clé du fichier peut être remplacée par la variable `MCP_<SECTION>_<CLE>`, en majuscules. Les clés de la section `[MCP]` s'écrivent `MCP_<CLE>`. La variable est prioritaire sur le fichier, qui est lui-même prioritaire sur la valeur par défaut.

| Clé | Variable |
|---|---|
| `[HFSQL] base` | `MCP_HFSQL_BASE` |
| `[HFSQL] serveur` | `MCP_HFSQL_SERVEUR` |
| `[HFSQL] utilisateur` | `MCP_HFSQL_UTILISATEUR` |
| `[HTTP] port` | `MCP_HTTP_PORT` |
| `[MCP] tables_autorisees` | `MCP_TABLES_AUTORISEES` |
| `[Journal] niveau` | `MCP_JOURNAL_NIVEAU` |

Au démarrage, le journal indique le fichier lu et l'origine de chaque valeur (`variable …`, `fichier` ou `défaut`). Un secret y apparaît seulement comme `(défini)` ou `(vide)`, jamais en clair.

**Secrets.** Pour le jeton (`[HTTP] jeton…`) comme pour le mot de passe HFSQL (`[HFSQL] mot_de_passe…`), le serveur cherche dans cet ordre :
1. la variable d'environnement nommée par `jeton_variable` ou `mot_de_passe_variable` (par défaut `MCP_AUTH_TOKEN` et `MCP_HFSQL_MOTDEPASSE`) ;
2. la première ligne du fichier `jeton_fichier` ou `mot_de_passe_fichier`. Un fichier désigné mais absent ou vide bloque le démarrage ;
3. la clé `jeton` ou `mot_de_passe` elle-même, réservée à la mise au point.

**Variables propres au service plutôt que variables machine.** Une variable Machine est lisible par tous les processus de la machine. Windows permet de donner des variables d'environnement à un seul service, avec la valeur `Environment` (REG_MULTI_SZ) de sa clé de registre. Exemple, dans une console administrateur :

```powershell
$service = '<nom du service>'          # Get-Service | Where-Object DisplayName -like '*MCP*'
$jeton   = [Convert]::ToHexString([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\$service" -Name Environment -Type MultiString -Value @(
    "MCP_AUTH_TOKEN=$jeton",
    'MCP_HFSQL_MOTDEPASSE=<mot de passe>',
    'MCP_HFSQL_BASE=COMPTA'
)
Restart-Service $service
```

Autre possibilité : un fichier secret, lisible par le seul compte du service.

```powershell
Set-Content -Path 'D:\mcp\secrets\jeton.txt' -Value $jeton -Encoding ascii -NoNewline
icacls 'D:\mcp\secrets\jeton.txt' /inheritance:r /grant:r '<compte du service>:R' 'Administrateurs:F'
# puis, dans le .ini : [HTTP] jeton_fichier=D:\mcp\secrets\jeton.txt
```

**Plusieurs bases dans un même serveur.** `[HFSQL] base` désigne la base par défaut, et `[HFSQL] bases` liste les autres bases exposées. Le nom de chaque base (lettres, chiffres, `_`) est celui que voit l'agent.

Chaque base hérite des réglages de `[HFSQL]` (serveur, utilisateur, mot de passe) et de `[MCP]` (`tables_autorisees`, `colonnes_masquees`). Une section facultative `[Base_<NOM>]` surcharge tout ou partie de ces réglages : `base` (nom réel sur le serveur), `serveur`, `utilisateur`, `mot_de_passe_variable` / `mot_de_passe_fichier`, `tables_autorisees` (`*` = toutes), `colonnes_masquees` et `description`.

Le mot de passe de `[HFSQL]` n'est hérité que si l'utilisateur est le même. Les variables d'environnement suivent la règle générale : `MCP_BASE_<NOM>_<CLE>`, par exemple `MCP_BASE_COMPTA_SERVEUR`.

```ini
[HFSQL]
serveur=srv-hfsql:4900
base=VENTES
bases=COMPTA
utilisateur=mcp_lecteur

[Base_COMPTA]
description=Comptabilité : écritures, comptes, tiers
utilisateur=mcp_compta
mot_de_passe_variable=MCP_COMPTA_MOTDEPASSE
tables_autorisees=*
colonnes_masquees=*.IBAN
```

Côté agent :
- le 4ᵉ outil, `hfsql_lister_bases`, renvoie le nom, la description et la base par défaut. Le nom réel de la base, le serveur et l'utilisateur ne sont pas communiqués ;
- les trois autres outils acceptent un argument facultatif `base`, dont les valeurs possibles sont listées dans le schéma (`enum`). Sans cet argument, la base par défaut est utilisée ;
- une base non exposée est refusée (`isError`) avant tout accès HFSQL.

Chaque base a sa propre connexion HFSQL, nommée `MCP_CNX_<NOM>`, décrite par `HDécritConnexion` et ouverte au premier usage. Une requête ne porte que sur une seule base : il n'y a pas de jointure entre bases.

Les tables sont déclarées sous leur propre nom. Avant chaque requête, une table citée qui serait encore déclarée pour une autre base est donc retirée : la requête ne peut pas lire, par erreur, la table homonyme d'une autre base.

**Connexion chiffrée et fichiers protégés.**
- `cryptage` (`non`, `rc5_12`, `rc5_16`), dans `[HFSQL]` ou `[Base_<NOM>]`, est passé à `HDécritConnexion`. Il est obligatoire quand le serveur HFSQL exige une connexion chiffrée.
- `mot_de_passe_fichiers` est le mot de passe des fichiers de données protégés ou cryptés. C'est un secret, résolu comme les autres : `mot_de_passe_fichiers_variable`, sinon `mot_de_passe_fichiers_fichier`, sinon la clé elle-même. Il est donné par `HPasse` au nom logique (alias) de chaque table **avant** `HDéclareExterne`, pour `hfsql_decrire_table` comme pour `hfsql_requete_lecture`. En Client/Serveur, `HDéclareExterne` n'a pas de paramètre de mot de passe, et sans `HPasse` préalable le serveur répond « Mot de passe incorrect pour le fichier de données ». `HPasse("*", …)` ne vaut, selon la documentation, que pour les fichiers décrits dans l'analyse.

**Volume des valeurs.**
- `[MCP] taille_max_valeur` (2 000 caractères par défaut) tronque les textes longs (mémos texte) et indique leur longueur d'origine.
- Un contenu binaire (mémo image, octet nul) devient `<binaire N octets>`.
- `[MCP] taille_max_reponse` (1 000 000 caractères par défaut) arrête la lecture quand le résultat devient trop gros : `tronque` et `tronque_taille` valent alors `true`.
- Une rubrique JSON (code HFSQL 38, catégorie `json`) est renvoyée en texte **complet**, jamais tronquée, puisqu'un JSON coupé serait inutilisable. L'agent la décode lui-même ; seul `taille_max_reponse` borne le volume.
- Un mémo binaire vide vaut `null`.

**Plusieurs instances.** On peut aussi lancer une instance par base (port, jeton et compte distincts), avec :
- un `.ini` par instance, passé par `/config=` ;
- ou des variables `MCP_HFSQL_BASE` / `MCP_HTTP_PORT` propres à chaque instance.

Donnez à chaque instance un `jeton_variable` différent, ou un fichier secret. Avec un service WinDev, une instance correspond à un service installé ; l'installation de plusieurs services à partir du même exécutable n'a pas été testée.

## 5. Derrière Traefik (TLS Let's Encrypt)

Le serveur parle HTTP en clair : il doit rester sur `127.0.0.1`. Seul Traefik est exposé.

```yaml
# Configuration dynamique Traefik (file provider)
http:
  routers:
    mcp-hfsql:
      rule: "Host(`mcp.mondomaine.fr`) && Path(`/mcp`)"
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

Si Traefik tourne dans Docker sur la même machine, le conteneur ne voit pas le `127.0.0.1` de l'hôte. Il faut alors :
- utiliser `http://host.docker.internal:8080` ;
- écouter sur l'adresse de l'interface Docker (`[HTTP] adresse`) ;
- restreindre le port 8080 dans le pare-feu Windows.

L'en-tête `Authorization` est transmis tel quel par Traefik.

## 6. Brancher un client MCP

```powershell
# Claude Code
claude mcp add --transport http hfsql https://mcp.mondomaine.fr/mcp --header "Authorization: Bearer $env:MCP_AUTH_TOKEN"

# MCP Inspector : transport « Streamable HTTP », URL du serveur, en-tête Authorization: Bearer <jeton>
npx @modelcontextprotocol/inspector
```

Le serveur implémente le transport Streamable HTTP en mode réponse JSON uniquement :
- `POST /mcp` renvoie `application/json` ;
- `GET /mcp` renvoie `405` (pas de flux SSE) ;
- il n'y a pas de session (`Mcp-Session-Id`).

## 7. Tests

1. **Tests unitaires** (sans base) : depuis l'exécutable de mise au point, bouton « Tests unitaires ». Le rapport doit se terminer par `0 KO`.
2. **Base de test** : créez la base `MCP_TEST`, exécutez `tests\base_test.sql` dans le Centre de Contrôle HFSQL, puis créez l'utilisateur `mcp_lecteur` en lecture seule (consignes en tête du script).
3. **Tests HTTP de bout en bout** : démarrez le serveur, puis lancez :

```powershell
pwsh -File tests\Test-McpServeur.ps1 -Url http://127.0.0.1:8080/mcp -Jeton $env:MCP_AUTH_TOKEN
```

Le code de sortie vaut 0 si tous les cas passent, 1 en cas d'échec et 2 si le serveur est injoignable. Les cas couverts reprennent le CDC §5 :
- initialisation MCP ;
- listage des tables ;
- description de schéma ;
- SELECT borné (limites 5, 50 par défaut, et 500 ramenée à 100) ;
- rejet des requêtes d'écriture ;
- rejet des appels non authentifiés ;
- codes HTTP et erreurs JSON-RPC.

## 8. Sécurité et limites connues

- **Lecture seule.** La garantie repose d'abord sur l'utilisateur HFSQL `mcp_lecteur`, avec le seul droit de lecture et uniquement sur les tables exposées. `COL_GardeSQL` est une défense en profondeur, qui rejette :
  - toute instruction autre que `SELECT` ;
  - plusieurs instructions et les commentaires ;
  - les mots-clés d'écriture ou de structure, et `INTO` ;
  - les tables hors de `tables_autorisees`.
- **Faux positifs assumés.** Une colonne passée à `EXTRACT(... FROM col)` ou `TRIM(... FROM col)` est prise pour une table quand `tables_autorisees` est renseignée. Un littéral entre guillemets doubles contenant un mot interdit (`"DROP"`) est rejeté. `WITH` (CTE) est refusé.
- **Masquage des colonnes.** Il est contournable par un alias dans une requête (`SELECT MotDePasse AS x`). Pour une colonne réellement sensible, refusez sa lecture à `mcp_lecteur` dans HFSQL, ou n'exposez pas la table.
- **Volumétrie.** Le serveur lit au plus `limite + 1` lignes et ajoute `LIMIT limite+1` quand la requête n'a ni `TOP` ni `LIMIT`. Les requêtes sont traitées l'une après l'autre (un thread d'écoute) ; le délai d'exécution maximal d'une requête relève du paramétrage du serveur HFSQL.
- **Erreurs.** Le client ne reçoit qu'un message générique et un identifiant d'incident. Le détail (`HErreurInfo(hErrComplet)`, exceptions) est écrit dans `Journal\mcp_AAAAMMJJ.log`. Le jeton et le mot de passe ne sont jamais journalisés. `[MCP] erreurs_detaillees=1` renvoie aussi le message HFSQL, ce qui aide l'agent à corriger sa syntaxe SQL.
- **HTTP.** Le serveur accepte :
  - une requête par connexion (`Connection: close`) ;
  - pas de `Transfer-Encoding: chunked` (`411`) ;
  - en-têtes ≤ 16 Ko (`431`) ;
  - un corps ≤ `corps_max_octets` (`413`).

  Le jeton est comparé en temps constant. Toute requête avec un en-tête `Origin` absent de `origines_autorisees` est refusée (`403`).
