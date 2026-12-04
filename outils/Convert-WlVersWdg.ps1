#Requires -Version 7.0
# Usage (projet FERMÉ dans WinDev) :
#   ./outils/Convert-WlVersWdg.ps1 -Wdg COL_HFSQL.wdg -Wl sources_wl/COL_HFSQL.wl
#   ./outils/Convert-WlVersWdg.ps1 -Wdg COL_HttpServeur.wdg -Wl sources_wl/COL_HttpServeur.wl,sources_wl/Projet_Code.wl -SourcesSansDeclarations sources_wl/Projet_Code.wl
# Injecte le code d'un fichier .wl (déclarations globales + procédures) dans une
# collection WinDev 2025 au format texte (.wdg). Ne touche qu'à la section
# code_elements (p_codes / procedures) ; le reste du fichier est conservé.
param(
    [Parameter(Mandatory)] [string] $Wdg,
    [Parameter(Mandatory)] [string[]] $Wl,          # un ou plusieurs .wl
    [string[]] $SeulementProcedures = @(),           # filtre optionnel (ex. ServiceBoucle)
    [string[]] $SourcesSansDeclarations = @(),       # .wl dont on ignore les déclarations globales
    [switch] $Simulation
)
$ErrorActionPreference = 'Stop'
# Chemins relatifs résolus depuis le répertoire courant PowerShell (pas celui du processus)
$Wdg = (Resolve-Path -LiteralPath $Wdg).Path
$Wl = @($Wl | ForEach-Object { (Resolve-Path -LiteralPath $_).Path })
$SourcesSansDeclarations = @($SourcesSansDeclarations | ForEach-Object { (Resolve-Path -LiteralPath $_).Path })
$utf8 = [Text.UTF8Encoding]::new($false)

function Get-Sections([string] $Chemin) {
    $lignes = [IO.File]::ReadAllText($Chemin, $utf8) -split "\r?\n"
    $estBanniere = { param($l) $l -match '^// [-=]{10,}\s*$' }
    $sections = @()
    $i = 0
    while ($i -lt $lignes.Count) {
        if ((& $estBanniere $lignes[$i]) -and $lignes[$i] -match '^// -') {
            # en-tête : lignes de commentaire jusqu'à la bannière de fermeture
            $j = $i + 1
            while ($j -lt $lignes.Count -and -not (& $estBanniere $lignes[$j]) -and $lignes[$j] -match '^//') { $j++ }
            if ($j -lt $lignes.Count -and (& $estBanniere $lignes[$j])) {
                $entete = $lignes[($i + 1)..($j - 1)]
                $k = $j + 1
                while ($k -lt $lignes.Count -and -not (& $estBanniere $lignes[$k])) { $k++ }
                $corps = if ($k -gt $j + 1) { $lignes[($j + 1)..($k - 1)] } else { @() }
                $sections += [pscustomobject]@{ Entete = $entete; Corps = $corps }
                $i = $k
                continue
            }
        }
        $i++
    }
    $sections
}

function Format-Rogne([string[]] $L) {
    $L = @($L)
    while ($L.Count -gt 0 -and $L[0].Trim() -eq '') { $L = @($L | Select-Object -Skip 1) }
    while ($L.Count -gt 0 -and $L[-1].Trim() -eq '') { $L = @($L[0..($L.Count - 2)]) }
    if ($L.Count -eq 1 -and $L[0] -eq $null) { return @() }
    , $L
}

# --- Lecture des sources
$declarations = @()
$procedures = [Collections.Generic.List[object]]::new()
foreach ($source in $Wl) {
    foreach ($s in Get-Sections $source) {
        $titre = $s.Entete[0]
        if ($titre -match '^// \[Déclarations globales') {
            if ($SourcesSansDeclarations -notcontains $source) { $declarations += Format-Rogne $s.Corps }
            continue
        }
        if ($titre -notmatch '^// PROCÉDURE') { continue }
        $commentaires = @($s.Entete | Select-Object -Skip 1)
        $courant = $null
        foreach ($l in $s.Corps) {
            if ($l -match '^PROCÉDURE\s+(?:INTERNE\s+)?([^\s(]+)') {
                if ($courant) { $procedures.Add($courant) }
                $courant = [pscustomobject]@{ Nom = $Matches[1]; Lignes = [Collections.Generic.List[string]]::new() }
                foreach ($c in $commentaires) { $courant.Lignes.Add($c) }
                $commentaires = @()
            }
            if ($courant) { $courant.Lignes.Add($l) }
        }
        if ($courant) { $procedures.Add($courant) }
    }
}
# Contrôle : toute ligne « PROCÉDURE » des sources doit avoir été extraite
# (un commentaire mal placé entre l'en-tête et la ligne PROCÉDURE la ferait ignorer)
$attendues = @($Wl | ForEach-Object { Select-String -LiteralPath $_ -Pattern '^PROCÉDURE\s+(?:INTERNE\s+)?([^\s(]+)' } | ForEach-Object { $_.Matches[0].Groups[1].Value })
$manquantes = @($attendues | Where-Object { ($procedures | ForEach-Object Nom) -notcontains $_ })
if ($manquantes.Count -gt 0) { throw "Procédures non extraites (en-tête mal formé ?) : $($manquantes -join ', '). Aucun fichier modifié." }
if ($SeulementProcedures.Count -gt 0) {
    $procedures = [Collections.Generic.List[object]]@($procedures | Where-Object { $SeulementProcedures -contains $_.Nom })
}
$doublons = $procedures | Group-Object Nom | Where-Object Count -gt 1
if ($doublons) { throw "Procédures en double : $($doublons.Name -join ', ')" }

# --- Fichier cible
$texte = [IO.File]::ReadAllText($Wdg, $utf8)
$cible = $texte -split "\r\n"
$iPcodes = [Array]::FindIndex($cible, [Predicate[string]] { param($l) $l -match '^  p_codes :' })
$iParams = [Array]::FindIndex($cible, [Predicate[string]] { param($l) $l -match '^ code_parameters :' })
if ($iPcodes -lt 0 -or $iParams -lt $iPcodes) { throw "Structure inattendue dans $Wdg" }

# Identifiants existants : on réutilise celui d'une procédure de même nom
$idsExistants = @{}
$nomCourant = $null
foreach ($l in $cible[$iPcodes..($iParams - 1)]) {
    if ($l -match '^     name : (.+)$') { $nomCourant = $Matches[1].Trim() }
    if ($l -match '^     procedure_id : (\d+)$' -and $nomCourant) { $idsExistants[$nomCourant] = [uint64]$Matches[1] }
}
# Nouveaux identifiants : préfixe propre au générateur + hachage stable du nom
function New-IdProcedure([string] $Nom, [string] $Collection) {
    $sha = [Security.Cryptography.SHA256]::HashData($utf8.GetBytes("$Collection/$Nom"))
    $bas = [BitConverter]::ToUInt32($sha, 0)
    [uint64]0x1B01610000000000 + [uint64]$bas
}
$nomCollection = [IO.Path]::GetFileNameWithoutExtension($Wdg)

function Add-Code([Collections.Generic.List[string]] $Sortie, [string[]] $Code) {
    $Sortie.Add('     code : |1+')
    foreach ($l in $Code) { $Sortie.Add('      ' + $l) }
    $Sortie.Add('      ')
}

$bloc = [Collections.Generic.List[string]]::new()
if ($declarations.Count -gt 0) {
    $bloc.Add('  p_codes :')
    $bloc.Add('   -')
    Add-Code $bloc $declarations
    $bloc.Add('     type : 720896')
} else {
    $bloc.Add('  p_codes : []')
}
if ($procedures.Count -gt 0) {
    $bloc.Add('  procedures :')
    foreach ($p in $procedures) {
        $id = if ($idsExistants.ContainsKey($p.Nom)) { $idsExistants[$p.Nom] } else { New-IdProcedure $p.Nom $nomCollection }
        $bloc.Add('   -')
        $bloc.Add("     name : $($p.Nom)")
        $bloc.Add("     procedure_id : $id")
        $bloc.Add('     type_code : 15')
        Add-Code $bloc (Format-Rogne $p.Lignes.ToArray())
        $bloc.Add('     type : 458752')
    }
    $bloc.Add('  procedure_templates : []')
    $bloc.Add('  property_templates : []')
}

$resultat = @($cible[0..($iPcodes - 1)]) + $bloc + @($cible[$iParams..($cible.Count - 1)])
"{0} : {1} ligne(s) de déclarations, {2} procédure(s) : {3}" -f $nomCollection, $declarations.Count, $procedures.Count, (($procedures | ForEach-Object Nom) -join ', ')
if (-not $Simulation) {
    [IO.File]::WriteAllText($Wdg, ($resultat -join "`r`n"), $utf8)
    $cache = "$Wdg.cache"
    if (Test-Path $cache) { Remove-Item $cache }
}
