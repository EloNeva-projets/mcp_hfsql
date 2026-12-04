// =============================================================================
// Élément WinDev : collection de procédures globales COL_GardeSQL
// Rôle           : filtre « lecture seule » des requêtes SQL soumises par le client.
//                  Fonctions pures (ni base ni réseau), testables isolément.
//
// IMPORTANT : ce filtre est une défense en profondeur. La garantie réelle de
// lecture seule vient de l'utilisateur HFSQL à droits restreints (droit de
// lecture seul, sur les seules tables exposées).
// =============================================================================


// -----------------------------------------------------------------------------
// [Déclarations globales de COL_GardeSQL]
// -----------------------------------------------------------------------------
CONSTANTE
	GARDE_TAILLE_MAX_SQL	= 20000
	// Mots interdits partout dans la requête (hors littéraux).
	// INTO : SELECT ... INTO crée une table.
	// REPLACE n'y figure pas : c'est aussi une fonction de chaîne HFSQL.
	GARDE_MOTS_INTERDITS	= "INSERT,UPDATE,DELETE,DROP,ALTER,TRUNCATE,CREATE,MERGE,UPSERT,GRANT,REVOKE,EXECUTE,EXEC,CALL,LOCK,UNLOCK,INTO,RENAME,COMMIT,ROLLBACK,SAVEPOINT,TRANSACTION,DECLARE,PROCEDURE,FUNCTION,TRIGGER"
	// Mots qui terminent une liste de tables derrière FROM / JOIN
	GARDE_FIN_LISTE_TABLES	= "WHERE,GROUP,ORDER,HAVING,LIMIT,OFFSET,UNION,EXCEPT,INTERSECT,JOIN,INNER,LEFT,RIGHT,FULL,CROSS,OUTER,ON,USING,TOP,FETCH,FOR"
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE GardeSQLValide
// Renvoie (valide, motif du rejet, SQL normalisé : rogné, sans ';' final).
// tabTablesAutorisées : noms en MAJUSCULES ; tableau vide = pas de contrôle des
// tables (seuls les droits HFSQL s'appliquent).
// -----------------------------------------------------------------------------
PROCÉDURE GardeSQLValide(LOCAL sSQL est une chaîne, LOCAL tabTablesAutorisées est un tableau de chaînes) : (booléen, chaîne, chaîne)

sSQL = GardeRogne(sSQL)
// Un ou plusieurs ';' finaux sont tolérés et retirés
TANTQUE Droite(sSQL, 1) = ";"
	sSQL = GardeRogne(Gauche(sSQL, Taille(sSQL) - 1))
FIN

SI sSQL = "" ALORS RENVOYER (Faux, "La requête est vide.", "")
SI Taille(sSQL) > GARDE_TAILLE_MAX_SQL ALORS RENVOYER (Faux, "La requête dépasse " + GARDE_TAILLE_MAX_SQL + " caractères.", "")

bLittérauxOk	est un booléen
sNeutre			est une chaîne
(bLittérauxOk, sNeutre) = GardeNeutraliseLittéraux(sSQL)
SI PAS bLittérauxOk ALORS RENVOYER (Faux, "Littéral de chaîne non terminé (apostrophe manquante).", "")

SI Position(sNeutre, ";") > 0 ALORS RENVOYER (Faux, "Une seule instruction SQL est autorisée (caractère ';' interdit).", "")
SI Position(sNeutre, "--") > 0 OU Position(sNeutre, "/*") > 0 OU Position(sNeutre, "*/") > 0 ALORS
	RENVOYER (Faux, "Les commentaires SQL ne sont pas autorisés.", "")
FIN

tabJetons est un tableau de chaînes = GardeJetons(sNeutre)
SI tabJetons..Occurrence = 0 _OU_ tabJetons[1] <> "SELECT" ALORS
	RENVOYER (Faux, "Seules les requêtes SELECT sont autorisées (lecture seule).", "")
FIN

tabInterdits est un tableau de chaînes = GardeListe(GARDE_MOTS_INTERDITS)
POUR TOUT sJeton DE tabJetons
	SI TableauCherche(tabInterdits, tcLinéaire, sJeton) > 0 ALORS
		RENVOYER (Faux, "Mot-clé interdit en lecture seule : " + sJeton + ".", "")
	FIN
FIN

SI tabTablesAutorisées..Occurrence > 0 ALORS
	POUR TOUT sTable DE GardeTablesRéférencées(tabJetons)
		SI TableauCherche(tabTablesAutorisées, tcLinéaire, sTable) <= 0 ALORS
			RENVOYER (Faux, "Table inconnue ou non autorisée : " + sTable + ".", "")
		FIN
	FIN
FIN

RENVOYER (Vrai, "", sSQL)


// -----------------------------------------------------------------------------
// PROCÉDURE GardeSQLContientMot
// Vrai si la requête contient le mot-clé (hors littéraux), ex. "TOP", "LIMIT".
// -----------------------------------------------------------------------------
PROCÉDURE GardeSQLContientMot(LOCAL sSQL est une chaîne, LOCAL sMot est une chaîne) : booléen

bOk		est un booléen
sNeutre	est une chaîne
(bOk, sNeutre) = GardeNeutraliseLittéraux(sSQL)
RENVOYER TableauCherche(GardeJetons(sNeutre), tcLinéaire, Majuscule(sMot)) > 0


// -----------------------------------------------------------------------------
// PROCÉDURE GardeNeutraliseLittéraux
// Remplace chaque littéral '...' (échappement '' géré) par '' pour que son
// contenu n'influence ni les mots-clés ni les séparateurs.
// Renvoie (Faux, "") si une apostrophe n'est pas refermée.
// -----------------------------------------------------------------------------
PROCÉDURE GardeNeutraliseLittéraux(LOCAL sSQL est une chaîne) : (booléen, chaîne)

sRésultat	est une chaîne
bDansChaîne	est un booléen = Faux
nTaille		est un entier = Taille(sSQL)
i			est un entier = 1
c			est une chaîne

TANTQUE i <= nTaille
	c = sSQL[i]
	SI bDansChaîne ALORS
		SI c = "'" ALORS
			SI i < nTaille _ET_ sSQL[i + 1] = "'" ALORS
				i += 2		// apostrophe échappée, on reste dans la chaîne
				CONTINUER
			FIN
			bDansChaîne = Faux
			sRésultat += "''"
		FIN
	SINON
		SI c = "'" ALORS
			bDansChaîne = Vrai
		SINON
			sRésultat += c
		FIN
	FIN
	i++
FIN

SI bDansChaîne ALORS RENVOYER (Faux, "")
RENVOYER (Vrai, sRésultat)


// -----------------------------------------------------------------------------
// PROCÉDURE GardeJetons
// Découpe en jetons MAJUSCULES : mots (lettres, chiffres, '_', caractères
// accentués) et symboles utiles à l'analyse : , ( ) . *
// Tout autre caractère sépare les mots : UPDATED_AT reste un seul mot et ne
// déclenche pas UPDATE.
// -----------------------------------------------------------------------------
PROCÉDURE GardeJetons(LOCAL sTexte est une chaîne) : tableau de chaînes

tabJetons	est un tableau de chaînes
sMot		est une chaîne
c			est une chaîne
sTexte = Majuscule(sTexte)

POUR i = 1 _À_ Taille(sTexte)
	c = sTexte[i]
	SI GardeEstCaractèreMot(c) ALORS
		sMot += c
		CONTINUER
	FIN
	SI sMot <> "" ALORS
		Ajoute(tabJetons, sMot)
		sMot = ""
	FIN
	SI c = "," OU c = "(" OU c = ")" OU c = "." OU c = "*" ALORS Ajoute(tabJetons, c)
FIN
SI sMot <> "" ALORS Ajoute(tabJetons, sMot)

RENVOYER tabJetons


// -----------------------------------------------------------------------------
// PROCÉDURE GardeEstCaractèreMot
// -----------------------------------------------------------------------------
PROCÉDURE GardeEstCaractèreMot(LOCAL c est une chaîne) : booléen

SI c >= "A" _ET_ c <= "Z" ALORS RENVOYER Vrai
SI c >= "a" _ET_ c <= "z" ALORS RENVOYER Vrai
SI c >= "0" _ET_ c <= "9" ALORS RENVOYER Vrai
SI c = "_" ALORS RENVOYER Vrai
SI Asc(c) > 127 ALORS RENVOYER Vrai		// lettres accentuées des identifiants HFSQL
RENVOYER Faux


// -----------------------------------------------------------------------------
// PROCÉDURE GardeTablesRéférencées
// Tables citées derrière FROM et JOIN (listes séparées par des virgules
// comprises). Les sous-requêtes "FROM (SELECT ...)" sont analysées par leur
// propre FROM. Limite connue : EXTRACT(x FROM col), TRIM(... FROM col) font
// prendre la colonne pour une table (rejet par excès de prudence).
// -----------------------------------------------------------------------------
PROCÉDURE GardeTablesRéférencées(LOCAL tabJetons est un tableau de chaînes) : tableau de chaînes

tabTables	est un tableau de chaînes
tabFin		est un tableau de chaînes = GardeListe(GARDE_FIN_LISTE_TABLES)
nNb			est un entier = tabJetons..Occurrence
bAttendTable	est un booléen
j			est un entier
sJ			est une chaîne

POUR i = 1 _À_ nNb
	SI tabJetons[i] <> "FROM" _ET_ tabJetons[i] <> "JOIN" ALORS CONTINUER

	bAttendTable = Vrai
	j = i + 1
	TANTQUE j <= nNb
		sJ = tabJetons[j]
		SI bAttendTable ALORS
			SI sJ = "(" ALORS SORTIR				// sous-requête
			SI GardeEstCaractèreMot(sJ[1]) ALORS
				SI TableauCherche(tabTables, tcLinéaire, sJ) <= 0 ALORS Ajoute(tabTables, sJ)
			FIN
			bAttendTable = Faux
		SINON SI sJ = "," ALORS
			bAttendTable = Vrai
		SINON SI sJ = "(" OU sJ = ")" OU TableauCherche(tabFin, tcLinéaire, sJ) > 0 ALORS
			SORTIR
		FIN
		j++
	FIN
FIN

RENVOYER tabTables


// -----------------------------------------------------------------------------
// PROCÉDURE GardeListe
// -----------------------------------------------------------------------------
PROCÉDURE GardeListe(LOCAL sListe est une chaîne) : tableau de chaînes

tabRésultat est un tableau de chaînes
POUR TOUTE CHAÎNE sElément DE sListe SÉPARÉE PAR ","
	Ajoute(tabRésultat, sElément)
FIN
RENVOYER tabRésultat


// -----------------------------------------------------------------------------
// PROCÉDURE GardeRogne
// Retire espaces, tabulations et sauts de ligne en début et en fin.
// -----------------------------------------------------------------------------
PROCÉDURE GardeRogne(LOCAL sTexte est une chaîne) : chaîne

sBlancs est une chaîne = " " + TAB + Caract(13) + Caract(10)
TANTQUE sTexte <> "" _ET_ Position(sBlancs, Gauche(sTexte, 1)) > 0
	sTexte = Milieu(sTexte, 2)
FIN
TANTQUE sTexte <> "" _ET_ Position(sBlancs, Droite(sTexte, 1)) > 0
	sTexte = Gauche(sTexte, Taille(sTexte) - 1)
FIN
RENVOYER sTexte
