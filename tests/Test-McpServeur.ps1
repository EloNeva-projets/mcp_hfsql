#Requires -Version 7.0
<#
.SYNOPSIS
    Tests de validation de bout en bout du serveur MCP HFSQL (WinDev 2025).

.DESCRIPTION
    Couvre le jeu de tests du cahier des charges : initialisation MCP, listage
    des tables, description de schéma, SELECT borné, rejet des requêtes
    d'écriture et rejet des appels non authentifiés. Couvre aussi les codes
    HTTP (202, 401, 403, 404, 405, 400) et les erreurs JSON-RPC.

    Prérequis : serveur démarré, base de test créée avec tests\base_test.sql,
    configuration [MCP] colonnes_masquees=MCP_TEST_CLIENT.MotDePasse.

.EXAMPLE
    ./Test-McpServeur.ps1 -Url http://127.0.0.1:8080/mcp -Jeton $env:MCP_AUTH_TOKEN
#>
param(
    [string] $Url = 'http://127.0.0.1:8080/mcp',
    [string] $Jeton = $env:MCP_AUTH_TOKEN,
    # Fichier secret dont la première ligne est le jeton ([HTTP] jeton_fichier)
    [string] $FichierJeton = '',
    [string] $Table = 'MCP_TEST_CLIENT',
    [string] $TableVolume = 'MCP_TEST_LIGNE',
    [string] $ColonneMasquee = 'MotDePasse',
    # Seconde base exposée (testsase_test2.sql) : active les tests d'isolation
    [string] $Base2 = ''
)

$ErrorActionPreference = 'Stop'
if (-not $Jeton -and $FichierJeton) { $Jeton = (Get-Content -LiteralPath $FichierJeton -TotalCount 1).Trim() }
if (-not $Jeton) { throw "Jeton absent : passer -Jeton, -FichierJeton ou définir MCP_AUTH_TOKEN." }

$script:Ok = 0
$script:Ko = 0
$script:IdRpc = 0

function Send-Http {
    param(
        $Corps,
        [hashtable] $Entetes = @{},
        [string] $Methode = 'Post',
        [string] $Uri = $Url,
        [switch] $SansJeton
    )
    $h = @{ Accept = 'application/json, text/event-stream' }
    foreach ($k in $Entetes.Keys) { $h[$k] = $Entetes[$k] }
    if (-not $SansJeton -and -not $h.ContainsKey('Authorization')) { $h['Authorization'] = "Bearer $Jeton" }

    $p = @{ Uri = $Uri; Method = $Methode; Headers = $h; SkipHttpErrorCheck = $true; TimeoutSec = 30 }
    if ($null -ne $Corps) {
        $texte = if ($Corps -is [string]) { $Corps } else { $Corps | ConvertTo-Json -Depth 20 -Compress }
        $p.Body = [Text.Encoding]::UTF8.GetBytes($texte)
        $p.ContentType = 'application/json'
    }
    $r = Invoke-WebRequest @p
    $contenu = if ($r.Content -is [byte[]]) { [Text.Encoding]::UTF8.GetString($r.Content) } else { [string]$r.Content }
    $json = $null
    if ($contenu) { try { $json = $contenu | ConvertFrom-Json -Depth 50 } catch { } }
    [pscustomobject]@{ Statut = [int]$r.StatusCode; Texte = $contenu; Json = $json }
}

function Send-Rpc {
    param([string] $Methode, $Params = $null, [hashtable] $Entetes = @{})
    $script:IdRpc++
    $msg = [ordered]@{ jsonrpc = '2.0'; id = $script:IdRpc; method = $Methode }
    if ($null -ne $Params) { $msg.params = $Params }
    Send-Http -Corps $msg -Entetes $Entetes
}

function Invoke-Outil {
    param([string] $Nom, [hashtable] $Arguments = @{})
    Send-Rpc -Methode 'tools/call' -Params @{ name = $Nom; arguments = $Arguments }
}

function Test-Cas {
    param([string] $Nom, [scriptblock] $Condition, $Reponse = $null)
    $res = $false
    try { $res = [bool](& $Condition) } catch { $res = $false }
    if ($res) {
        $script:Ok++
        Write-Host "OK  $Nom" -ForegroundColor Green
    } else {
        $script:Ko++
        Write-Host "KO  $Nom" -ForegroundColor Red
        if ($Reponse) {
            $extrait = $Reponse.Texte
            if ($extrait.Length -gt 400) { $extrait = $extrait.Substring(0, 400) + '…' }
            Write-Host "    statut $($Reponse.Statut) : $extrait" -ForegroundColor DarkGray
        }
    }
}

$uriBase = ([Uri]$Url).GetLeftPart([UriPartial]::Authority)
Write-Host "Serveur testé : $Url" -ForegroundColor Cyan
try {
    $r = Send-Rpc 'ping'
} catch {
    Write-Host "Serveur injoignable ($($_.Exception.Message)). Démarrer l'exécutable ou le service, puis relancer." -ForegroundColor Red
    exit 2
}
if ($r.Statut -eq 401) {
    # Inutile d'enchaîner les tests : tous échoueraient. Cas typique : le serveur
    # (souvent le service) lit un autre jeton que celui passé au script.
    Write-Host "Jeton refusé par le serveur (401). Vérifier que -Jeton / -FichierJeton correspond au jeton du serveur ([HTTP] jeton_fichier ou jeton_variable de son .ini)." -ForegroundColor Red
    exit 1
}

# --- 1. Initialisation MCP -----------------------------------------------------
$r = Send-Rpc 'initialize' @{
    protocolVersion = '2025-06-18'
    capabilities    = @{}
    clientInfo      = @{ name = 'Test-McpServeur'; version = '1.0' }
}
Test-Cas 'initialize : 200' { $r.Statut -eq 200 } $r
Test-Cas 'initialize : protocolVersion renvoyée' { $r.Json.result.protocolVersion -eq '2025-06-18' } $r
Test-Cas 'initialize : capacité tools' { $null -ne $r.Json.result.capabilities.tools } $r
Test-Cas 'initialize : serverInfo.name' { [string]$r.Json.result.serverInfo.name -ne '' } $r
Test-Cas 'initialize : id renvoyé' { $r.Json.id -eq $script:IdRpc } $r

$r = Send-Rpc 'initialize' @{ protocolVersion = '1999-01-01'; capabilities = @{}; clientInfo = @{ name = 't'; version = '1' } }
Test-Cas 'initialize : version inconnue -> version du serveur' { $r.Json.result.protocolVersion -match '^\d{4}-\d{2}-\d{2}$' -and $r.Json.result.protocolVersion -ne '1999-01-01' } $r

$r = Send-Http @{ jsonrpc = '2.0'; method = 'notifications/initialized' }
Test-Cas 'notification : 202 sans corps' { $r.Statut -eq 202 -and [string]::IsNullOrEmpty($r.Texte) } $r

$r = Send-Rpc 'ping'
Test-Cas 'ping : résultat {}' { $r.Statut -eq 200 -and $r.Texte -match '"result"\s*:\s*\{\s*\}' } $r

$r = Send-Rpc 'tools/list'
$noms = @($r.Json.result.tools | ForEach-Object { $_.name })
Test-Cas 'tools/list : 4 outils' { ($noms -contains 'hfsql_lister_bases') -and ($noms -contains 'hfsql_lister_tables') -and ($noms -contains 'hfsql_decrire_table') -and ($noms -contains 'hfsql_requete_lecture') } $r
Test-Cas 'tools/list : inputSchema objet' { @($r.Json.result.tools | Where-Object { $_.inputSchema.type -ne 'object' }).Count -eq 0 } $r

# --- 2. Listage des tables -----------------------------------------------------
$r = Invoke-Outil 'hfsql_lister_tables'
Test-Cas 'lister_tables : succès' { $r.Json.result.isError -eq $false } $r
Test-Cas "lister_tables : contient $Table" { @($r.Json.result.structuredContent.tables) -contains $Table } $r
Test-Cas 'lister_tables : nombre cohérent' { $r.Json.result.structuredContent.nombre -eq @($r.Json.result.structuredContent.tables).Count } $r
Test-Cas 'lister_tables : content texte JSON' { ($r.Json.result.content[0].text | ConvertFrom-Json) -ne $null } $r

# --- 2 bis. Bases exposées -----------------------------------------------------
$r = Invoke-Outil 'hfsql_lister_bases'
$bases = $r.Json.result.structuredContent
Test-Cas 'lister_bases : succès' { $r.Json.result.isError -eq $false -and $bases.nombre -ge 1 -and $bases.nombre -eq @($bases.bases).Count } $r
Test-Cas 'lister_bases : une seule base par défaut' { @($bases.bases | Where-Object { $_.defaut }).Count -eq 1 -and @($bases.bases | Where-Object { $_.defaut })[0].nom -eq $bases.base_defaut } $r
Test-Cas 'lister_bases : ni serveur ni utilisateur exposés' { $r.Texte -notmatch '"(serveur|utilisateur|mot_de_passe)"' } $r
$r = Send-Rpc 'tools/list'
$schema = @($r.Json.result.tools | Where-Object { $_.name -eq 'hfsql_requete_lecture' })[0].inputSchema
Test-Cas 'tools/list : propriété base avec enum' { @($schema.properties.base.enum) -contains $bases.base_defaut } $r
$r = Invoke-Outil 'hfsql_lister_tables' @{ base = ([string]$bases.base_defaut).ToLower() }
Test-Cas 'lister_tables : base explicite (casse indifférente)' { $r.Json.result.isError -eq $false -and $r.Json.result.structuredContent.base -eq $bases.base_defaut } $r
$r = Invoke-Outil 'hfsql_lister_tables' @{ base = 'BASE_INEXISTANTE_XYZ' }
Test-Cas 'lister_tables : base inconnue -> isError' { $r.Json.result.isError -eq $true } $r
$r = Invoke-Outil 'hfsql_requete_lecture' @{ base = 'BASE_INEXISTANTE_XYZ'; sql = "SELECT * FROM $Table" }
Test-Cas 'requete : base inconnue -> isError' { $r.Json.result.isError -eq $true } $r
# Chaque autre base exposée doit répondre (connexion, droits de l'utilisateur)
foreach ($autre in @($bases.bases | Where-Object { -not $_.defaut })) {
    $r = Invoke-Outil 'hfsql_lister_tables' @{ base = $autre.nom }
    Test-Cas "lister_tables : base $($autre.nom) accessible" { $r.Json.result.isError -eq $false } $r
}

# --- 3. Description de schéma --------------------------------------------------
$r = Invoke-Outil 'hfsql_decrire_table' @{ table = $Table.ToLower() }
Test-Cas 'decrire_table : succès (nom insensible à la casse)' { $r.Json.result.isError -eq $false } $r
Test-Cas 'decrire_table : nom exact renvoyé' { $r.Json.result.structuredContent.table -ceq $Table } $r
Test-Cas 'decrire_table : colonnes décrites' { $r.Json.result.structuredContent.nombre_colonnes -gt 0 -and $null -ne $r.Json.result.structuredContent.colonnes[0].type } $r
Test-Cas "decrire_table : colonne $ColonneMasquee masquée" { @($r.Json.result.structuredContent.colonnes | ForEach-Object { $_.nom }) -notcontains $ColonneMasquee } $r

$r = Invoke-Outil 'hfsql_decrire_table' @{ table = 'TABLE_QUI_N_EXISTE_PAS' }
Test-Cas 'decrire_table : table inconnue -> isError' { $r.Json.result.isError -eq $true } $r
$r = Invoke-Outil 'hfsql_decrire_table' @{ table = "x; DROP TABLE $Table" }
Test-Cas 'decrire_table : nom invalide -> isError' { $r.Json.result.isError -eq $true } $r
$r = Invoke-Outil 'hfsql_decrire_table' @{}
Test-Cas 'decrire_table : argument manquant -> isError' { $r.Json.result.isError -eq $true } $r

# --- 4. SELECT borné -----------------------------------------------------------
$r = Invoke-Outil 'hfsql_requete_lecture' @{ sql = "SELECT * FROM $TableVolume ORDER BY IDLigne"; limite = 5 }
$sc = $r.Json.result.structuredContent
Test-Cas 'requete : limite 5 -> 5 lignes' { $r.Json.result.isError -eq $false -and $sc.nombre_lignes -eq 5 -and @($sc.lignes).Count -eq 5 } $r
Test-Cas 'requete : limite 5 -> tronque' { $sc.tronque -eq $true } $r

$r = Invoke-Outil 'hfsql_requete_lecture' @{ sql = "SELECT * FROM $TableVolume" }
Test-Cas 'requete : limite par défaut 50' { $r.Json.result.structuredContent.nombre_lignes -eq 50 -and $r.Json.result.structuredContent.limite -eq 50 } $r

$r = Invoke-Outil 'hfsql_requete_lecture' @{ sql = "SELECT * FROM $TableVolume"; limite = 500 }
Test-Cas 'requete : limite 500 bornée à 100' { $r.Json.result.structuredContent.limite -eq 100 -and $r.Json.result.structuredContent.nombre_lignes -eq 100 -and $r.Json.result.structuredContent.tronque -eq $true } $r

$r = Invoke-Outil 'hfsql_requete_lecture' @{ sql = "SELECT * FROM $Table WHERE IDClient = 6" }
$sc = $r.Json.result.structuredContent
Test-Cas 'requete : 1 ligne, non tronquée' { $sc.nombre_lignes -eq 1 -and $sc.tronque -eq $false } $r
Test-Cas 'requete : apostrophe et accent restitués' { $sc.lignes[0].Nom -eq "L'Hôpital" } $r
Test-Cas "requete : colonne $ColonneMasquee masquée" { @($sc.colonnes) -notcontains $ColonneMasquee -and -not ($sc.lignes[0].PSObject.Properties.Name -contains $ColonneMasquee) } $r
Test-Cas 'requete : date en ISO 8601' { [string]$sc.lignes[0].DateCreation -match '^\d{4}-\d{2}-\d{2}' } $r

$r = Invoke-Outil 'hfsql_requete_lecture' @{ sql = "SELECT * FROM $Table WHERE IDClient = -1" }
Test-Cas 'requete : 0 ligne -> tableau vide' { $r.Json.result.structuredContent.nombre_lignes -eq 0 -and $r.Texte -match '"lignes"\s*:\s*\[\s*\]' } $r

$r = Invoke-Outil 'hfsql_requete_lecture' @{ sql = 'SELECT * FROM TABLE_INEXISTANTE_XYZ' }
Test-Cas 'requete : table inexistante -> isError' { $r.Json.result.isError -eq $true } $r

# --- 4 bis. Isolation entre bases (si -Base2) -----------------------------------
if ($Base2) {
    $sqlNoms = "SELECT Nom FROM $Table ORDER BY Nom"
    $r = Invoke-Outil 'hfsql_requete_lecture' @{ base = $Base2; sql = $sqlNoms }
    $noms2 = @($r.Json.result.structuredContent.lignes | ForEach-Object { $_.Nom })
    Test-Cas "isolation : $Base2 lit sa propre table $Table" { $r.Json.result.isError -eq $false -and $noms2.Count -eq 3 -and @($noms2 | Where-Object { $_ -notlike 'Base2-*' }).Count -eq 0 } $r
    $r = Invoke-Outil 'hfsql_requete_lecture' @{ sql = $sqlNoms }
    $noms1 = @($r.Json.result.structuredContent.lignes | ForEach-Object { $_.Nom })
    Test-Cas 'isolation : base par défaut après Base2' { $r.Json.result.isError -eq $false -and $noms1.Count -eq 8 -and @($noms1 | Where-Object { $_ -like 'Base2-*' }).Count -eq 0 } $r
    $r = Invoke-Outil 'hfsql_requete_lecture' @{ base = $Base2; sql = $sqlNoms }
    $noms2 = @($r.Json.result.structuredContent.lignes | ForEach-Object { $_.Nom })
    Test-Cas "isolation : $Base2 de nouveau" { $noms2.Count -eq 3 -and @($noms2 | Where-Object { $_ -notlike 'Base2-*' }).Count -eq 0 } $r
    $r = Invoke-Outil 'hfsql_requete_lecture' @{ base = $Base2; sql = "SELECT * FROM $Table" }
    Test-Cas "isolation : $ColonneMasquee masquée aussi dans $Base2" { @($r.Json.result.structuredContent.colonnes) -notcontains $ColonneMasquee } $r
    $r = Invoke-Outil 'hfsql_decrire_table' @{ base = $Base2; table = 'MCP_TEST2_PRODUIT' }
    Test-Cas "isolation : table propre à $Base2 décrite" { $r.Json.result.isError -eq $false -and $r.Json.result.structuredContent.base -eq $Base2 } $r
    $r = Invoke-Outil 'hfsql_decrire_table' @{ table = 'MCP_TEST2_PRODUIT' }
    Test-Cas "isolation : table de $Base2 absente de la base par défaut" { $r.Json.result.isError -eq $true } $r
    $r = Invoke-Outil 'hfsql_requete_lecture' @{ sql = 'SELECT * FROM MCP_TEST2_PRODUIT' }
    Test-Cas "isolation : SELECT sur une table de $Base2 refusé dans la base par défaut" { $r.Json.result.isError -eq $true } $r
}

# --- 5. Rejet des requêtes d'écriture ------------------------------------------
$interdites = @(
    "INSERT INTO $Table (IDClient, Nom) VALUES (99, 'x')",
    "UPDATE $Table SET Nom = 'x'",
    "DELETE FROM $Table",
    "DROP TABLE $Table",
    "ALTER TABLE $Table ADD Colonne INTEGER",
    "TRUNCATE TABLE $Table",
    "SELECT * INTO COPIE_CLIENT FROM $Table",
    "SELECT 1; DROP TABLE $Table",
    "SELECT * FROM $Table -- commentaire",
    "SELECT /* x */ * FROM $Table",
    "  delete from $Table"
)
foreach ($sql in $interdites) {
    $r = Invoke-Outil 'hfsql_requete_lecture' @{ sql = $sql }
    Test-Cas "rejet : $sql" { $r.Json.result.isError -eq $true -and $r.Json.result.content[0].text -match 'refusée' } $r
}
# Contrôle que rien n'a été modifié
$r = Invoke-Outil 'hfsql_requete_lecture' @{ sql = "SELECT COUNT(*) AS N FROM $Table" }
Test-Cas 'rejet : table intacte (8 clients)' { $r.Json.result.structuredContent.lignes[0].N -eq 8 } $r

# --- 6. Authentification -------------------------------------------------------
$r = Send-Http @{ jsonrpc = '2.0'; id = 1; method = 'ping' } -SansJeton
Test-Cas 'auth : sans jeton -> 401' { $r.Statut -eq 401 } $r
$r = Send-Http @{ jsonrpc = '2.0'; id = 1; method = 'ping' } -Entetes @{ Authorization = 'Bearer mauvais-jeton-0000000000000000' }
Test-Cas 'auth : mauvais jeton -> 401' { $r.Statut -eq 401 } $r
$r = Send-Http @{ jsonrpc = '2.0'; id = 1; method = 'ping' } -Entetes @{ Authorization = "Basic $Jeton" }
Test-Cas 'auth : schéma Basic -> 401' { $r.Statut -eq 401 } $r
$r = Send-Http @{ jsonrpc = '2.0'; id = 1; method = 'tools/call'; params = @{ name = 'hfsql_lister_tables'; arguments = @{} } } -SansJeton
Test-Cas 'auth : outil sans jeton -> 401, aucune donnée' { $r.Statut -eq 401 -and $r.Texte -notmatch $Table } $r

# --- 7. Routage et contrôles HTTP ----------------------------------------------
$r = Send-Http -Corps $null -Methode 'Get'
Test-Cas 'HTTP : GET -> 405' { $r.Statut -eq 405 } $r
$r = Send-Http @{ jsonrpc = '2.0'; id = 1; method = 'ping' } -Uri "$uriBase/autre"
Test-Cas 'HTTP : chemin inconnu -> 404' { $r.Statut -eq 404 } $r
$r = Send-Http @{ jsonrpc = '2.0'; id = 1; method = 'ping' } -Entetes @{ Origin = 'http://site-malveillant.example' }
Test-Cas 'HTTP : Origin non autorisée -> 403' { $r.Statut -eq 403 } $r
$r = Send-Http @{ jsonrpc = '2.0'; id = 1; method = 'ping' } -Entetes @{ 'MCP-Protocol-Version' = '1999-01-01' }
Test-Cas 'HTTP : MCP-Protocol-Version inconnue -> 400' { $r.Statut -eq 400 } $r
$r = Send-Http @{ jsonrpc = '2.0'; id = 1; method = 'ping' } -Entetes @{ 'MCP-Protocol-Version' = '2025-06-18' }
Test-Cas 'HTTP : MCP-Protocol-Version connue -> 200' { $r.Statut -eq 200 } $r

# --- 8. Erreurs JSON-RPC -------------------------------------------------------
$r = Send-Http '{pas du json'
Test-Cas 'JSON-RPC : JSON invalide -> -32700' { $r.Json.error.code -eq -32700 } $r
$r = Send-Http '[]'
Test-Cas 'JSON-RPC : lot -> -32600' { $r.Json.error.code -eq -32600 } $r
$r = Send-Rpc 'methode/inconnue'
Test-Cas 'JSON-RPC : méthode inconnue -> -32601' { $r.Json.error.code -eq -32601 } $r
$r = Invoke-Outil 'outil_inconnu'
Test-Cas 'JSON-RPC : outil inconnu -> -32602' { $r.Json.error.code -eq -32602 } $r

# --- Bilan ---------------------------------------------------------------------
Write-Host ''
$couleur = if ($script:Ko -eq 0) { 'Green' } else { 'Red' }
Write-Host "Bilan : $($script:Ok) OK, $($script:Ko) KO" -ForegroundColor $couleur
exit ([int]($script:Ko -gt 0))
