#Requires -Version 7.0
<#
.SYNOPSIS
    Exploration d'une base réelle via le serveur MCP HFSQL : types et formes des valeurs.

.DESCRIPTION
    Pour chaque table de la base (ou des tables indiquées) : description
    (hfsql_decrire_table), puis lecture de quelques lignes (hfsql_requete_lecture).
    Le rapport donne, par colonne, la catégorie, le code de type HFSQL, la taille,
    et la FORME des valeurs lues : type JSON, longueur, motif (chiffres -> 9,
    lettres -> a), sans leur contenu. Il sert à repérer les types mal convertis
    (date-heure, mémo, JSON, binaire...) sans exposer les données.

.EXAMPLE
    ./Test-BaseReelle.ps1 -Base MA_BASE -Tables CLIENT,FACTURE,LIGNE_FACTURE
    ./Test-BaseReelle.ps1 -Base MA_BASE -Rapport .\rapport_ma_base.md
#>
param(
    [string] $Url = 'http://127.0.0.1:8080/mcp',
    [string] $Jeton = $env:MCP_AUTH_TOKEN,
    # Fichier secret dont la première ligne est le jeton ([HTTP] jeton_fichier)
    [string] $FichierJeton = '',
    [Parameter(Mandatory)] [string] $Base,
    [string[]] $Tables = @(),
    [int] $Lignes = 3,
    [string] $Rapport = ''
)

$ErrorActionPreference = 'Stop'
if (-not $Jeton -and $FichierJeton) { $Jeton = (Get-Content -LiteralPath $FichierJeton -TotalCount 1).Trim() }
if (-not $Jeton) { throw "Jeton absent : passer -Jeton, -FichierJeton ou définir MCP_AUTH_TOKEN." }
$script:IdRpc = 0

function Invoke-Outil {
    param([string] $Nom, [hashtable] $Arguments = @{})
    $script:IdRpc++
    $corps = @{ jsonrpc = '2.0'; id = $script:IdRpc; method = 'tools/call'; params = @{ name = $Nom; arguments = $Arguments } } | ConvertTo-Json -Depth 10 -Compress
    $rep = Invoke-WebRequest -Uri $Url -Method Post -Body ([Text.Encoding]::UTF8.GetBytes($corps)) -ContentType 'application/json; charset=utf-8' `
        -Headers @{ Authorization = "Bearer $Jeton"; Accept = 'application/json, text/event-stream' } -SkipHttpErrorCheck -TimeoutSec 120
    $json = [Text.Encoding]::UTF8.GetString($rep.RawContentStream.ToArray()) | ConvertFrom-Json -Depth 50
    if ($json.error) { return [pscustomobject]@{ Ok = $false; Message = "JSON-RPC $($json.error.code) : $($json.error.message)"; Donnees = $null } }
    if ($json.result.isError) { return [pscustomobject]@{ Ok = $false; Message = $json.result.content[0].text; Donnees = $null } }
    [pscustomobject]@{ Ok = $true; Message = ''; Donnees = $json.result.structuredContent }
}

# Forme d'une valeur, sans son contenu
function Get-Forme {
    param($Valeur)
    if ($null -eq $Valeur) { return 'null' }
    if ($Valeur -is [bool]) { return 'booléen' }
    if ($Valeur -is [int] -or $Valeur -is [long] -or $Valeur -is [double] -or $Valeur -is [decimal]) { return 'nombre' }
    if ($Valeur -is [string]) {
        if ($Valeur -like '<binaire *') { return $Valeur }
        if ($Valeur -match '\[\.\.\. tronqué : (\d+) caractères') { return "texte tronqué ($($Matches[1]) car.)" }
        $motif = ($Valeur -replace '\d', '9' -replace '\p{L}', 'a')
        if ($motif.Length -gt 30) { $motif = $motif.Substring(0, 30) + '…' }
        $json = if ($Valeur.TrimStart().StartsWith('{') -or $Valeur.TrimStart().StartsWith('[')) { ' (JSON ?)' } else { '' }
        return "texte($($Valeur.Length)) « $motif »$json"
    }
    return "objet $($Valeur.GetType().Name)"
}

$sortie = [System.Collections.Generic.List[string]]::new()
function Write-Rapport([string] $Ligne) { $sortie.Add($Ligne); Write-Host $Ligne }

if ($Tables.Count -eq 0) {
    $r = Invoke-Outil 'hfsql_lister_tables' @{ base = $Base }
    if (-not $r.Ok) { throw "hfsql_lister_tables : $($r.Message)" }
    $Tables = @($r.Donnees.tables)
}
Write-Rapport "# Exploration de la base $Base ($($Tables.Count) table(s))"
Write-Rapport ''

$bilan = @{ ok = 0; description = 0; lecture = 0 }
foreach ($table in $Tables) {
    Write-Rapport "## $table"
    $d = Invoke-Outil 'hfsql_decrire_table' @{ base = $Base; table = $table }
    if (-not $d.Ok) { Write-Rapport "- DESCRIPTION EN ÉCHEC : $($d.Message)"; Write-Rapport ''; $bilan.description++; continue }

    $q = Invoke-Outil 'hfsql_requete_lecture' @{ base = $Base; sql = "SELECT * FROM $table"; limite = $Lignes }
    if (-not $q.Ok) { Write-Rapport "- LECTURE EN ÉCHEC : $($q.Message)"; $bilan.lecture++ } else { $bilan.ok++ }

    Write-Rapport '| Colonne | Catégorie | Code HFSQL | Taille | Formes lues |'
    Write-Rapport '|---|---|---|---|---|'
    foreach ($c in @($d.Donnees.colonnes)) {
        $formes = '—'
        if ($q.Ok) {
            $formes = (@($q.Donnees.lignes) | ForEach-Object { Get-Forme ($_.PSObject.Properties[$c.nom].Value) } | Select-Object -Unique) -join ' ; '
            if (-not ($q.Donnees.colonnes -contains $c.nom)) { $formes = '(absente du résultat)' }
        }
        Write-Rapport "| $($c.nom) | $($c.type) | $($c.type_hfsql) | $($c.taille) | $formes |"
    }
    if ($q.Ok) { Write-Rapport "- $($q.Donnees.nombre_lignes) ligne(s) lue(s), tronque=$($q.Donnees.tronque), tronque_taille=$($q.Donnees.tronque_taille)" }
    Write-Rapport ''
}
Write-Rapport "Bilan : $($bilan.ok) table(s) lue(s), $($bilan.description) échec(s) de description, $($bilan.lecture) échec(s) de lecture."

if ($Rapport) { $sortie | Set-Content -Path $Rapport -Encoding utf8; Write-Host "Rapport : $Rapport" }
if ($bilan.description + $bilan.lecture -gt 0) { exit 1 }
exit 0
