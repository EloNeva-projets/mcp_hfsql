// =============================================================================
// Élément WinDev : collection de procédures globales COL_HFSQL
// Rôle           : accès HFSQL Client/Serveur natif (sans ODBC, sans analyse) :
//                  connexions, liste des tables, description d'une table,
//                  exécution d'un SELECT borné et conversion des lignes en JSON.
//
// Plusieurs bases peuvent être exposées (COL_Config, ConfigBases). Chaque
// procédure d'outil reçoit le nom de la base (tel que configuré) ; chaque base
// a sa propre connexion nommée, décrite par HDécritConnexion et ouverte à la
// demande.
//
// Toutes ces procédures sont appelées depuis le thread d'écoute HTTP, qui
// possède son propre contexte HFSQL : les connexions sont ouvertes dans ce
// thread, et les requêtes y sont traitées l'une après l'autre.
// =============================================================================


// -----------------------------------------------------------------------------
// [Déclarations globales de COL_HFSQL]
// -----------------------------------------------------------------------------
// Le projet n'a pas d'analyse. Même en Client/Serveur, une requête SQL ne peut
// citer que des fichiers DÉCRITS dans le contexte HFSQL du client, sinon le
// serveur répond « Aucune analyse n'est ouverte et le fichier de données <X>
// n'a pas été décrit » (erreur 70018), quel que soit le mode d'exécution.
// Les tables citées sont donc déclarées à la demande par HDéclareExterne, sous
// leur propre nom (HFSQLDéclareTables), puis la requête est exécutée dans le
// mode documenté pour ce cas.
// Une déclaration est liée à la connexion d'UNE base : avant une requête sur
// une base, toute table citée qui serait encore déclarée pour une autre base
// est d'abord retirée (sinon la requête pourrait lire la table de l'autre base).
HFSQL_MODE_REQUETE	est un entier	= hRequêteDéfaut

CONSTANTE
	// Code de type HFSQL (..Type) d'une rubrique date, relevé sur la base de test
	HFSQL_TYPE_DATE = 14
	// Autres codes relevés sur une base HFSQL 2025 réelle
	HFSQL_TYPE_JSON			= 38	// rubrique JSON : renvoyée en texte complet (jamais tronquée)
	HFSQL_TYPE_ENTIER_2		= 9		// entier sur 2 octets (TypeVar le classe en « autre »)
	HFSQL_TYPE_ENTIER_8		= 20	// entier sur 8 octets (TypeVar le classe en « autre »)
	// Préfixe des noms de connexion (un par base exposée)
	HFSQL_PREFIXE_CONNEXION = "MCP_CNX_"
FIN

gtabHFSQLOuvertes	est un tableau de chaînes				// bases (MAJUSCULES) dont la connexion est ouverte
gnHFSQLCompteur		est un entier	= 0						// noms uniques des alias et requêtes
gtaHFSQLDéclarées	est un tableau associatif de chaînes	// TABLE (MAJUSCULES) -> BASE (MAJUSCULES) + TAB + nom exact


// =============================================================================
// Connexions
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLNomConnexion
// Nom de la connexion HFSQL d'une base exposée.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLNomConnexion(LOCAL sBase est une chaîne) : chaîne

RENVOYER HFSQL_PREFIXE_CONNEXION + Majuscule(sBase)


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLConnecte
// Ouvre à la demande la connexion d'une base exposée (utilisateur HFSQL à
// droits restreints, accès en lecture).
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLConnecte(LOCAL sBase est une chaîne) : booléen

SI TableauCherche(gtabHFSQLOuvertes, tcLinéaire, Majuscule(sBase)) > 0 ALORS RENVOYER Vrai

sConnexion		est une chaîne = HFSQLNomConnexion(sBase)
sServeur		est une chaîne = ConfigBaseValeur(sBase, "serveur")
sBaseRéelle		est une chaîne = ConfigBaseValeur(sBase, "base")
sUtilisateur	est une chaîne = ConfigBaseValeur(sBase, "utilisateur")
SI sBaseRéelle = "" ALORS
	JournalEcrit(JOURNAL_ERREUR, "HFSQL", "Base non exposée : " + sBase)
	RENVOYER Faux
FIN

sCryptage est une chaîne = ConfigBaseValeur(sBase, "cryptage")
bDécrite est un booléen
// Sans cryptage, aucune option n'est passée : hCryptageNon est refusé par
// HDécritConnexion (erreur 70501, « constante incorrecte »).
SI HFSQLConstanteCryptage(sCryptage) = 0 ALORS
	bDécrite = HDécritConnexion(sConnexion, sUtilisateur, ConfigBaseValeur(sBase, "mot_de_passe"), sServeur, sBaseRéelle, hAccèsHFClientServeur, hOLecture)
SINON
	bDécrite = HDécritConnexion(sConnexion, sUtilisateur, ConfigBaseValeur(sBase, "mot_de_passe"), sServeur, sBaseRéelle, hAccèsHFClientServeur, hOLecture, "", HFSQLConstanteCryptage(sCryptage))
FIN
SI PAS bDécrite ALORS
	JournalEcrit(JOURNAL_ERREUR, "HFSQL", "Description de connexion impossible pour " + sBase + " : " + HErreurInfo(hErrComplet))
	RENVOYER Faux
FIN
SI PAS HOuvreConnexion(sConnexion) ALORS
	JournalEcrit(JOURNAL_ERREUR, "HFSQL", "Connexion impossible à " + sServeur + " / " + sBaseRéelle + " (base " + sBase + ") : " + HErreurInfo(hErrComplet))
	RENVOYER Faux
FIN

Ajoute(gtabHFSQLOuvertes, Majuscule(sBase))
JournalEcrit(JOURNAL_INFO, "HFSQL", "Connexion ouverte à " + sServeur + " / " + sBaseRéelle + " (base " + sBase + ", utilisateur " + sUtilisateur + ", cryptage " + sCryptage + ")")
RENVOYER Vrai


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLConstanteCryptage
// Cryptage de la connexion (réglage cryptage : non, rc5_12, rc5_16) -> constante
// WLangage passée à HDécritConnexion, ou 0 sans cryptage.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLConstanteCryptage(LOCAL sCryptage est une chaîne) : entier

SELON Minuscule(SansEspace(sCryptage))
	CAS "rc5_12"
		RENVOYER hCryptageRC5_12
	CAS "rc5_16"
		RENVOYER hCryptageRC5_16
	AUTRE CAS
		// pas de cryptage : aucune option à passer à HDécritConnexion
		RENVOYER 0
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLCryptageValide
// Vrai si la valeur du réglage cryptage est reconnue ("" = non).
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLCryptageValide(LOCAL sCryptage est une chaîne) : booléen

sCryptage = Minuscule(SansEspace(sCryptage))
RENVOYER (sCryptage = "" OU sCryptage = "non" OU sCryptage = "rc5_12" OU sCryptage = "rc5_16")


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLAppliqueMotDePasse
// Mot de passe des fichiers de données de la base, à donner par HPasse sur
// l'alias AVANT HDéclareExterne : en Client/Serveur, HDéclareExterne n'a pas de
// paramètre de mot de passe et le serveur répond sinon « Mot de passe incorrect
// pour le fichier de données ». Toujours appelé, éventuellement avec une chaîne
// vide (= pas de mot de passe) : un alias réutilisé pour une autre base ne garde
// pas le mot de passe précédent. Un refus est journalisé sans bloquer : le
// serveur signalera un vrai mot de passe faux à la déclaration.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLAppliqueMotDePasse(LOCAL sBase est une chaîne, LOCAL sNomLogique est une chaîne)

sMotDePasse est une chaîne = ConfigBaseValeur(sBase, "mot_de_passe_fichiers")
QUAND EXCEPTION DANS
	SI PAS HPasse(sNomLogique, sMotDePasse) ALORS
		JournalEcrit(JOURNAL_AVERT, "HFSQL", "HPasse refusé pour " + sBase + "." + sNomLogique + " : " + HErreurInfo(hErrComplet))
	FIN
FAIRE
	JournalEcrit(JOURNAL_AVERT, "HFSQL", "HPasse en exception pour " + sBase + "." + sNomLogique + " : " + ExceptionInfo(errMessage))
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLDéconnecte
// Ferme toutes les connexions et annule toutes les déclarations.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLDéconnecte()

tabCopie est un tableau de chaînes
POUR TOUT sOuverte DE gtabHFSQLOuvertes
	Ajoute(tabCopie, sOuverte)
FIN
POUR TOUT sOuverte DE tabCopie
	HFSQLDéconnecteBase(sOuverte)
FIN
TableauSupprimeTout(gtabHFSQLOuvertes)
TableauSupprimeTout(gtaHFSQLDéclarées)


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLDéconnecteBase
// Annule les déclarations liées à la base puis ferme sa connexion.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLDéconnecteBase(LOCAL sBase est une chaîne)

sClé		est une chaîne = Majuscule(sBase)
tabNoms		est un tableau de chaînes
POUR TOUT sDéclaration DE gtaHFSQLDéclarées
	SI ExtraitChaîne(sDéclaration, 1, TAB) = sClé ALORS Ajoute(tabNoms, ExtraitChaîne(sDéclaration, 2, TAB))
FIN
POUR TOUT sNomExact DE tabNoms
	HFSQLAnnuleDéclaration(sNomExact)
FIN

nIndice est un entier = TableauCherche(gtabHFSQLOuvertes, tcLinéaire, sClé)
SI nIndice > 0 ALORS
	QUAND EXCEPTION DANS
		HFermeConnexion(HFSQLNomConnexion(sBase))
	FAIRE
		// connexion déjà perdue : rien à faire
	FIN
	TableauSupprime(gtabHFSQLOuvertes, nIndice)
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLAnnuleDéclaration
// Retire la déclaration d'une table (alias = nom exact de la table).
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLAnnuleDéclaration(LOCAL sNomExact est une chaîne)

QUAND EXCEPTION DANS
	HAnnuleDéclaration(sNomExact)
FAIRE
	// déclaration déjà perdue avec sa connexion : rien à faire
FIN
SI gtaHFSQLDéclarées[Majuscule(sNomExact)]..Existe ALORS TableauSupprime(gtaHFSQLDéclarées, Majuscule(sNomExact))
JournalEcrit(JOURNAL_DEBUG, "HFSQL", "Déclaration annulée : " + sNomExact)


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLDéclareTables
// Déclare (HDéclareExterne, nom logique = nom de la table) sur la connexion de
// sBase les tables citées derrière FROM / JOIN dans sSQL, pour que le serveur
// puisse exécuter la requête sans analyse. Une table citée encore déclarée pour
// une autre base est d'abord retirée. Seules les tables exposées par sBase
// (existantes et autorisées) sont déclarées ; un nom inconnu est ignoré et
// HFSQL le signalera à l'exécution. Une table n'est déclarée qu'une fois par
// connexion. Renvoie "" si tout va bien, sinon le message d'erreur pour le client.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLDéclareTables(LOCAL sBase est une chaîne, LOCAL sSQL est une chaîne) : chaîne

sClé			est une chaîne = Majuscule(sBase)
bLittérauxOk	est un booléen
sNeutre			est une chaîne
(bLittérauxOk, sNeutre) = GardeNeutraliseLittéraux(sSQL)
tabCitées est un tableau de chaînes = GardeTablesRéférencées(GardeJetons(sNeutre))
SI tabCitées..Occurrence = 0 ALORS RENVOYER ""

// Isolation des bases : aucune table citée ne doit rester liée à une autre base
POUR TOUT sCitée DE tabCitées
	SI gtaHFSQLDéclarées[sCitée]..Existe _ET_ ExtraitChaîne(gtaHFSQLDéclarées[sCitée], 1, TAB) <> sClé ALORS
		HFSQLAnnuleDéclaration(ExtraitChaîne(gtaHFSQLDéclarées[sCitée], 2, TAB))
	FIN
FIN

tabDisponibles est un tableau de chaînes
sErreur est une chaîne = HFSQLTablesDisponibles(sBase, tabDisponibles)
SI sErreur <> "" ALORS RENVOYER sErreur

POUR TOUT sCitée DE tabCitées
	SI gtaHFSQLDéclarées[sCitée]..Existe ALORS CONTINUER
	POUR TOUT sTable DE tabDisponibles
		SI Majuscule(sTable) <> sCitée ALORS CONTINUER
		// Fichier protégé : HPasse sur l'alias AVANT HDéclareExterne (documentation C/S)
		HFSQLAppliqueMotDePasse(sBase, sTable)
		SI PAS HDéclareExterne(sTable + ".fic", sTable, HFSQLNomConnexion(sBase)) ALORS
			RENVOYER HFSQLMessageErreur("HDéclareExterne " + sBase + "." + sTable, "Impossible de déclarer la table " + sTable)
		FIN
		gtaHFSQLDéclarées[sCitée] = sClé + TAB + sTable
		JournalEcrit(JOURNAL_DEBUG, "HFSQL", "Table déclarée : " + sBase + "." + sTable)
		SORTIR
	FIN
FIN
RENVOYER ""


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLReconnecte
// Une seule tentative ; appelée après un échec qui peut venir d'une connexion
// perdue (redémarrage du serveur HFSQL, coupure réseau...).
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLReconnecte(LOCAL sBase est une chaîne) : booléen

JournalEcrit(JOURNAL_AVERT, "HFSQL", "Tentative de reconnexion à la base " + sBase)
HFSQLDéconnecteBase(sBase)
RENVOYER HFSQLConnecte(sBase)


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLMessageErreur
// Journalise l'erreur HFSQL courante (détail complet) et renvoie le message
// destiné au client : générique, sauf si [MCP] erreurs_detaillees = 1.
// sDétail / sMessageHFSQL : erreur déjà capturée (sinon, l'erreur HFSQL
// courante est lue ici). Tout appel HFSQL réussi remet l'erreur courante à zéro :
// il faut capturer l'erreur juste après l'échec, avant toute autre fonction H*.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLMessageErreur(LOCAL sContexte est une chaîne, LOCAL sMessageClient est une chaîne, LOCAL sDétail est une chaîne = "", LOCAL sMessageHFSQL est une chaîne = "") : chaîne

SI sDétail = "" ALORS
	sDétail			= HErreurInfo(hErrComplet)
	sMessageHFSQL	= HErreurInfo(hErrMessage)
FIN
sIncident		est une chaîne = JournalIncident("HFSQL " + sContexte, sDétail)
SI gbErreursDétaillées _ET_ sMessageHFSQL <> "" ALORS
	RENVOYER sMessageClient + " : " + sMessageHFSQL + " (incident " + sIncident + ")"
FIN
RENVOYER sMessageClient + " (incident " + sIncident + ")."


// =============================================================================
// Bases et tables
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLListerBases                           (outil hfsql_lister_bases)
// Bases exposées, sans connexion. Le nom réel, le serveur et l'utilisateur ne
// sont pas communiqués.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLListerBases() : (booléen, chaîne, chaîne)

tabNoms		est un tableau de chaînes = ConfigBases()
tabBases	est un tableau de chaînes	// objets déjà sérialisés en JSON
sDéfaut		est une chaîne = ConfigBaseDéfaut()
vBase		est un Variant
POUR TOUT sNomBase DE tabNoms
	vBase.nom			= sNomBase
	vBase.description	= ConfigBaseValeur(sNomBase, "description")
	vBase.defaut		= (sNomBase = sDéfaut)
	Ajoute(tabBases, JsonSérialise(vBase))
FIN

vRésultat est un Variant
vRésultat.base_defaut	= sDéfaut
vRésultat.nombre		= tabBases..Occurrence
vRésultat.bases			= JsonTableauJson(tabBases)
RENVOYER (Vrai, JsonSérialise(vRésultat), "")


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLTablesDisponibles
// Remplit tabTables avec les tables exposées par sBase (existantes ET
// autorisées), triées. Point de passage unique pour vérifier l'existence et
// l'autorisation. Renvoie "" si tout va bien, sinon le message pour le client.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLTablesDisponibles(LOCAL sBase est une chaîne, tabTables est un tableau de chaînes) : chaîne

TableauSupprimeTout(tabTables)
SI PAS HFSQLConnecte(sBase) ALORS RENVOYER "Base HFSQL indisponible : " + sBase + "."
sConnexion est une chaîne = HFSQLNomConnexion(sBase)

sListe est une chaîne = HListeFichier(sConnexion)
SI sListe = "" _ET_ HErreur() <> 0 ALORS
	JournalEcrit(JOURNAL_AVERT, "HFSQL", "HListeFichier en échec sur " + sBase + " : " + HErreurInfo(hErrComplet))
	SI PAS HFSQLReconnecte(sBase) ALORS RENVOYER "Base HFSQL indisponible : " + sBase + "."
	sListe = HListeFichier(sConnexion)
	SI sListe = "" _ET_ HErreur() <> 0 ALORS RENVOYER HFSQLMessageErreur("HListeFichier " + sBase, "Impossible de lister les tables")
FIN

tabAutorisées est un tableau de chaînes = ConfigBaseTables(sBase)
sNom est une chaîne
POUR TOUTE CHAÎNE sLigne DE sListe SÉPARÉE PAR RC
	sNom = HFSQLNomLogique(sLigne)
	SI sNom = "" ALORS CONTINUER
	SI tabAutorisées..Occurrence > 0 _ET_ TableauCherche(tabAutorisées, tcLinéaire, Majuscule(sNom)) <= 0 ALORS CONTINUER
	SI TableauCherche(tabTables, tcLinéaire, sNom) <= 0 ALORS Ajoute(tabTables, sNom)
FIN
TableauTrie(tabTables, ttCroissant)
RENVOYER ""


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLNomLogique
// Nom de table sans chemin ni extension .fic.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLNomLogique(LOCAL sNom est une chaîne) : chaîne

sNom = GardeRogne(sNom)
sNom = ExtraitChaîne(sNom, 1, "\", DepuisFin)
sNom = ExtraitChaîne(sNom, 1, "/", DepuisFin)
SI sNom = EOT ALORS RENVOYER ""
SI Minuscule(Droite(sNom, 4)) = ".fic" ALORS sNom = Gauche(sNom, Taille(sNom) - 4)
RENVOYER sNom


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLRésoutTable
// Valide le nom demandé et renvoie le nom exact (casse de la base).
// Table absente et table non autorisée donnent le même message (pas
// d'énumération possible). Renvoie (trouvée, nom exact, message d'erreur).
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLRésoutTable(LOCAL sBase est une chaîne, LOCAL sDemandé est une chaîne) : (booléen, chaîne, chaîne)

SI sDemandé = "" _OU_ PAS GardeEstCaractèreMot(sDemandé[1]) _OU_ (sDemandé[1] >= "0" _ET_ sDemandé[1] <= "9") ALORS
	RENVOYER (Faux, "", "Nom de table invalide.")
FIN
POUR i = 1 _À_ Taille(sDemandé)
	SI PAS GardeEstCaractèreMot(sDemandé[i]) ALORS RENVOYER (Faux, "", "Nom de table invalide.")
FIN

tabTables est un tableau de chaînes
sErreur est une chaîne = HFSQLTablesDisponibles(sBase, tabTables)
SI sErreur <> "" ALORS RENVOYER (Faux, "", sErreur)

POUR TOUT sTable DE tabTables
	SI Majuscule(sTable) = Majuscule(sDemandé) ALORS RENVOYER (Vrai, sTable, "")
FIN
RENVOYER (Faux, "", "Table inconnue ou non autorisée dans la base " + sBase + " : " + sDemandé + ".")


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLListerTables                         (outil hfsql_lister_tables)
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLListerTables(LOCAL sBase est une chaîne) : (booléen, chaîne, chaîne)

tabTables est un tableau de chaînes
sErreur est une chaîne = HFSQLTablesDisponibles(sBase, tabTables)
SI sErreur <> "" ALORS RENVOYER (Faux, "", sErreur)

vRésultat est un Variant
vRésultat.base		= sBase
vRésultat.nombre	= tabTables..Occurrence
vRésultat.tables	= JsonTableauChaînes(tabTables)
RENVOYER (Vrai, JsonSérialise(vRésultat), "")


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLDécrireTable                         (outil hfsql_decrire_table)
// La table (absente de l'analyse) est déclarée avec HDéclareExterne sur la
// connexion de la base, décrite, puis sa déclaration est annulée.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLDécrireTable(LOCAL sBase est une chaîne, LOCAL sDemandé est une chaîne) : (booléen, chaîne, chaîne)

bTrouvée	est un booléen
sTable		est une chaîne
sErreur		est une chaîne
(bTrouvée, sTable, sErreur) = HFSQLRésoutTable(sBase, sDemandé)
SI PAS bTrouvée ALORS RENVOYER (Faux, "", sErreur)

gnHFSQLCompteur++
sAlias est une chaîne = "MCP_DESC_" + gnHFSQLCompteur
tabRègles est un tableau de chaînes = ConfigBaseColonnesMasquées(sBase)

// Syntaxe C/S documentée : (nom physique relatif à la base, alias, connexion).
// L'avertissement « chaîne secrète » du compilateur vient de la syntaxe Classic
// (mot de passe en 3e paramètre) : sans objet ici. Un fichier protégé par mot
// de passe exigerait HPasse avant cet appel.
// Fichier protégé : HPasse sur l'alias AVANT HDéclareExterne (documentation C/S)
HFSQLAppliqueMotDePasse(sBase, sAlias)
SI PAS HDéclareExterne(sTable + ".fic", sAlias, HFSQLNomConnexion(sBase)) ALORS
	RENVOYER (Faux, "", HFSQLMessageErreur("HDéclareExterne " + sBase + "." + sTable, "Impossible de lire la description de la table " + sTable))
FIN

tabColonnes est un tableau de chaînes	// descriptions déjà sérialisées en JSON
QUAND EXCEPTION DANS
	POUR TOUTE CHAÎNE sRubrique DE HListeRubrique(sAlias) SÉPARÉE PAR RC
		SI sRubrique = "" _OU_ ColonneMasquéeSelon(tabRègles, sTable, sRubrique) ALORS CONTINUER
		Ajoute(tabColonnes, JsonSérialise(HFSQLDescriptionColonne(sAlias, sRubrique)))
	FIN
FAIRE
	HAnnuleDéclaration(sAlias)
	ExceptionPropage()
FIN
HAnnuleDéclaration(sAlias)

vRésultat est un Variant
vRésultat.base				= sBase
vRésultat.table				= sTable
vRésultat.nombre_colonnes	= tabColonnes..Occurrence
vRésultat.colonnes			= JsonTableauJson(tabColonnes)
RENVOYER (Vrai, JsonSérialise(vRésultat), "")


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLDescriptionColonne
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLDescriptionColonne(LOCAL sAlias est une chaîne, LOCAL sRubrique est une chaîne) : Variant

sChemin est une chaîne = sAlias + "." + sRubrique

vColonne est un Variant
vColonne.nom		= sRubrique
vColonne.type		= HFSQLCatégorieColonne(sChemin)
vColonne.type_hfsql	= {sChemin, indRubrique}..Type
vColonne.taille		= {sChemin, indRubrique}..Taille
vColonne.libelle	= {sChemin, indRubrique}..Libellé
RENVOYER vColonne


// =============================================================================
// Requête de lecture
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLRequêteLecture                     (outil hfsql_requete_lecture)
// nLimite est déjà bornée par l'appelant (1..limite_max).
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLRequêteLecture(LOCAL sBase est une chaîne, LOCAL sSQL est une chaîne, LOCAL nLimite est un entier) : (booléen, chaîne, chaîne)

tabAutorisées	est un tableau de chaînes = ConfigBaseTables(sBase)
tabRègles		est un tableau de chaînes = ConfigBaseColonnesMasquées(sBase)
bValide			est un booléen
sMotif			est une chaîne
sSQLNormalisée	est une chaîne
(bValide, sMotif, sSQLNormalisée) = GardeSQLValide(sSQL, tabAutorisées)
SI PAS bValide ALORS
	JournalEcrit(JOURNAL_AVERT, "GardeSQL", "Requête rejetée sur " + sBase + " (" + sMotif + ") : " + JournalTronque(sSQL, 2000))
	RENVOYER (Faux, "", "Requête refusée : " + sMotif)
FIN

// Borne le travail du serveur : on ne lit jamais plus de limite + 1 lignes
sSQLExécutée	est une chaîne = sSQLNormalisée
bLimiteAjoutée	est un booléen = Faux
SI PAS GardeSQLContientMot(sSQLNormalisée, "TOP") _ET_ PAS GardeSQLContientMot(sSQLNormalisée, "LIMIT") ALORS
	sSQLExécutée += " LIMIT " + (nLimite + 1)
	bLimiteAjoutée = Vrai
FIN

SI PAS HFSQLConnecte(sBase) ALORS RENVOYER (Faux, "", "Base HFSQL indisponible : " + sBase + ".")
sConnexion est une chaîne = HFSQLNomConnexion(sBase)
sErreurDéclaration est une chaîne = HFSQLDéclareTables(sBase, sSQLNormalisée)
SI sErreurDéclaration <> "" ALORS RENVOYER (Faux, "", sErreurDéclaration)
JournalEcrit(JOURNAL_DEBUG, "HFSQL", "SELECT sur " + sBase + " (limite " + nLimite + ") : " + JournalTronque(sSQLExécutée, 2000))

gnHFSQLCompteur++
sRequête est une chaîne = "MCP_REQ_" + gnHFSQLCompteur
bExécutée		est un booléen = HExécuteRequêteSQL(sRequête, sConnexion, HFSQL_MODE_REQUETE, sSQLExécutée)

SI PAS bExécutée ALORS
	// Capture immédiate : tout appel HFSQL suivant effacerait l'erreur
	sDétail1	est une chaîne = HErreurInfo(hErrComplet)
	sMessage1	est une chaîne = HErreurInfo(hErrMessage)
	sDétail2	est une chaîne

	// 1. Le LIMIT ajouté par le serveur a pu être refusé : nouvel essai avec la
	//    requête d'origine (la boucle de lecture borne toujours le nombre de lignes)
	SI bLimiteAjoutée ALORS
		JournalEcrit(JOURNAL_AVERT, "HFSQL", "Échec avec LIMIT ajouté (" + sMessage1 + ") : nouvel essai sans LIMIT")
		bExécutée = HExécuteRequêteSQL(sRequête, sConnexion, HFSQL_MODE_REQUETE, sSQLNormalisée)
		SI PAS bExécutée ALORS sDétail2 = HErreurInfo(hErrComplet)
	FIN

	// 2. La connexion a pu être perdue (testé APRÈS la capture des erreurs)
	SI PAS bExécutée _ET_ HListeFichier(sConnexion) = "" ALORS
		SI HFSQLReconnecte(sBase) _ET_ HFSQLDéclareTables(sBase, sSQLNormalisée) = "" ALORS
			bExécutée = HExécuteRequêteSQL(sRequête, sConnexion, HFSQL_MODE_REQUETE, sSQLNormalisée)
			SI PAS bExécutée ALORS sDétail2 = HErreurInfo(hErrComplet)
		FIN
	FIN

	SI PAS bExécutée ALORS
		RENVOYER (Faux, "", HFSQLMessageErreur("HExécuteRequêteSQL " + sBase, "La requête a échoué (syntaxe, nom de table ou de colonne, droits)", "SQL : " + JournalTronque(sSQLExécutée, 500) + " | " + sDétail1 + " || nouvel essai : " + sDétail2, sMessage1))
	FIN
	JournalEcrit(JOURNAL_AVERT, "HFSQL", "Requête exécutée au second essai (sans LIMIT ajouté ou après reconnexion)")
FIN

tabColonnes	est un tableau de chaînes
tabLignes	est un tableau de chaînes	// lignes déjà sérialisées en JSON
bTronque	est un booléen = Faux
nLues		est un entier = 0
bTronqueTaille	est un booléen = Faux	// arrêt sur [MCP] taille_max_reponse
nTailleLignes	est un entier = 0
nTailleMax		est un entier = ConfigTailleMaxRéponse()
sLigneJson		est une chaîne

QUAND EXCEPTION DANS
	POUR TOUTE CHAÎNE sColonne DE HListeRubrique(sRequête) SÉPARÉE PAR RC
		SI sColonne = "" _OU_ ColonneMasquéeSelon(tabRègles, "*", sColonne) ALORS CONTINUER
		Ajoute(tabColonnes, sColonne)
	FIN

	HLitPremier(sRequête)
	TANTQUE PAS HEnDehors(sRequête)
		SI nLues >= nLimite ALORS
			bTronque = Vrai
			SORTIR
		FIN
		sLigneJson = HFSQLLigneVersJson(sRequête, tabColonnes)
		// Volume borné : la première ligne est toujours renvoyée
		SI nLues > 0 _ET_ nTailleLignes + Taille(sLigneJson) > nTailleMax ALORS
			bTronque		= Vrai
			bTronqueTaille	= Vrai
			SORTIR
		FIN
		Ajoute(tabLignes, sLigneJson)
		nTailleLignes += Taille(sLigneJson)
		nLues++
		HLitSuivant(sRequête)
	FIN
FAIRE
	HLibèreRequête(sRequête)
	ExceptionPropage()
FIN
HLibèreRequête(sRequête)

vRésultat est un Variant
vRésultat.base			= sBase
vRésultat.nombre_lignes	= nLues
vRésultat.tronque		= bTronque
vRésultat.tronque_taille	= bTronqueTaille
vRésultat.limite		= nLimite
vRésultat.colonnes		= JsonTableauChaînes(tabColonnes)
vRésultat.lignes		= JsonTableauJson(tabLignes)
RENVOYER (Vrai, JsonSérialise(vRésultat), "")


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLLigneVersJson
// Enregistrement courant de la requête -> texte JSON { colonne: valeur }.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLLigneVersJson(LOCAL sRequête est une chaîne, tabColonnes est un tableau de chaînes) : chaîne

SI tabColonnes..Occurrence = 0 ALORS RENVOYER "{}"
vLigne est un Variant
POUR TOUT sColonne DE tabColonnes
	vLigne[sColonne] = HFSQLValeurVersJson(sRequête + "." + sColonne)
FIN
RENVOYER JsonSérialise(vLigne)


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLValeurVersJson
// Valeur d'une rubrique -> valeur JSON :
//   nombres et booléens tels quels, dates et heures en ISO 8601, durées en
//   millisecondes, NULL et dates vides -> null, binaires -> "<binaire N octets>".
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLValeurVersJson(LOCAL sChemin est une chaîne) : Variant

SI {sChemin, indRubrique}..Null ALORS RENVOYER Null

vValeur		est un Variant
sBrut		est une chaîne
dValeur		est une Date
hValeur		est une Heure
dhValeur	est une DateHeure
duValeur	est une Durée
bufValeur	est un Buffer
nTypeValeur	est un entier

SELON HFSQLCatégorieColonne(sChemin)
	CAS "date"
		// Une rubrique date HFSQL arrive le plus souvent en chaîne AAAAMMJJ
		sBrut = {sChemin, indRubrique}
		SI sBrut = "" _OU_ sBrut = "00000000" ALORS RENVOYER Null
		SI Taille(sBrut) = 8 _ET_ VérifieExpressionRégulière(sBrut, "[0-9]{8}") ALORS
			RENVOYER Gauche(sBrut, 4) + "-" + Milieu(sBrut, 5, 2) + "-" + Droite(sBrut, 2)
		FIN
		dValeur = {sChemin, indRubrique}
		RENVOYER DateVersChaîne(dValeur, "AAAA-MM-JJ")

	CAS "heure"
		sBrut = {sChemin, indRubrique}
		SI sBrut = "" ALORS RENVOYER Null
		hValeur = {sChemin, indRubrique}
		RENVOYER HeureVersChaîne(hValeur, "HH:mm:SS")

	CAS "dateheure"
		sBrut = {sChemin, indRubrique}
		SI sBrut = "" _OU_ Gauche(sBrut, 8) = "00000000" ALORS RENVOYER Null
		dhValeur = {sChemin, indRubrique}
		RENVOYER DateHeureVersChaîne(dhValeur, "AAAA-MM-JJTHH:mm:SS")

	CAS "duree"
		duValeur = {sChemin, indRubrique}
		vValeur = duValeur..EnMillisecondes
		RENVOYER vValeur

	CAS "json"
		// Texte complet : un JSON tronqué serait inutilisable ([MCP] taille_max_reponse
		// borne toujours le volume total). Vide -> null.
		sBrut = {sChemin, indRubrique}
		SI sBrut = "" ALORS RENVOYER Null
		SI Position(sBrut, Caract(0)) > 0 ALORS RENVOYER "<binaire " + Taille(sBrut) + " octets>"
		RENVOYER sBrut

	CAS "binaire"
		bufValeur = {sChemin, indRubrique}
		SI Taille(bufValeur) = 0 ALORS RENVOYER Null
		RENVOYER "<binaire " + Taille(bufValeur) + " octets>"

	AUTRE CAS
		vValeur = {sChemin, indRubrique}
		nTypeValeur = vValeur..Type
		// Mémo binaire ou image lu en Buffer
		SI nTypeValeur = wlBuffer ALORS
			bufValeur = vValeur
			SI Taille(bufValeur) = 0 ALORS RENVOYER Null
			RENVOYER "<binaire " + Taille(bufValeur) + " octets>"
		FIN
		SI TypeCatégorie(nTypeValeur) = "texte" ALORS
			sBrut = vValeur
			RENVOYER HFSQLTexteVersJson(sBrut)
		FIN
		RENVOYER vValeur
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLTexteVersJson
// Texte renvoyé au client : un contenu binaire (octet nul, par exemple une image
// lue dans une chaîne) est remplacé par "<binaire N octets>" ; un texte plus
// long que [MCP] taille_max_valeur est tronqué, avec la longueur d'origine. Un
// texte JSON stocké dans une rubrique reste une chaîne JSON.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLTexteVersJson(LOCAL sTexte est une chaîne) : chaîne

SI Position(sTexte, Caract(0)) > 0 ALORS RENVOYER "<binaire " + Taille(sTexte) + " octets>"
nMax est un entier = ConfigTailleMaxValeur()
SI Taille(sTexte) > nMax ALORS
	RENVOYER Gauche(sTexte, nMax) + " [... tronqué : " + Taille(sTexte) + " caractères au total]"
FIN
RENVOYER sTexte


// -----------------------------------------------------------------------------
// PROCÉDURE HFSQLCatégorieColonne
// Catégorie d'une rubrique (fichier déclaré ou résultat de requête) : le code
// de type HFSQL (..Type) prime quand il est connu, car une date HFSQL arrive en
// chaîne AAAAMMJJ (TypeVar la classerait en texte). Sinon, catégorie du type
// WLangage. Codes relevés sur des bases HFSQL 2025 : 1, 5, 19 entier ; 9, 20
// entier (classés « autre » par TypeVar) ; 2 texte ; 15 mémo texte ; 14 date ;
// 18 mémo binaire ou image ; 24 date-heure ; 27 booléen ; 31 numérique ; 38 JSON. Ajuster HFSQL_TYPE_DATE si besoin.
// -----------------------------------------------------------------------------
PROCÉDURE HFSQLCatégorieColonne(LOCAL sChemin est une chaîne) : chaîne

nCodeHFSQL est un entier = {sChemin, indRubrique}..Type
SI nCodeHFSQL = HFSQL_TYPE_DATE ALORS RENVOYER "date"
SI nCodeHFSQL = HFSQL_TYPE_JSON ALORS RENVOYER "json"
SI nCodeHFSQL = HFSQL_TYPE_ENTIER_2 OU nCodeHFSQL = HFSQL_TYPE_ENTIER_8 ALORS RENVOYER "entier"
RENVOYER TypeCatégorie(TypeVar({sChemin, indRubrique}))


// -----------------------------------------------------------------------------
// PROCÉDURE TypeCatégorie
// Type WLangage (TypeVar) -> catégorie lisible exposée au client.
// Si une constante wl* n'existe pas dans votre version, supprimer la ligne : la
// valeur tombe alors dans "autre" et reste renvoyée telle quelle.
// -----------------------------------------------------------------------------
PROCÉDURE TypeCatégorie(LOCAL nType est un entier) : chaîne

SI nType = wlBooléen ALORS RENVOYER "booleen"
SI nType = wlEntier OU nType = wlEntier_1 OU nType = wlEntier_2 OU nType = wlEntier_4 OU nType = wlEntier_8 ALORS RENVOYER "entier"
SI nType = wlRéel OU nType = wlRéel_4 OU nType = wlRéel_8 ALORS RENVOYER "reel"
SI nType = wlMonétaire ALORS RENVOYER "monetaire"
SI nType = wlNumérique ALORS RENVOYER "numerique"
SI nType = wlDate ALORS RENVOYER "date"
SI nType = wlHeure ALORS RENVOYER "heure"
SI nType = wlDateHeure ALORS RENVOYER "dateheure"
SI nType = wlDurée ALORS RENVOYER "duree"
SI nType = wlBuffer ALORS RENVOYER "binaire"
SI nType = wlChaîne OU nType = wlChaîneUNICODE OU nType = wlChaîneAnsi ALORS RENVOYER "texte"
RENVOYER "autre"
