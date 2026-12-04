// =============================================================================
// Élément WinDev : collection de procédures globales COL_Config
// Rôle           : chargement de la configuration externalisée.
//
// Ordre de priorité, pour chaque réglage :
//   1. variable d'environnement MCP_<SECTION>_<CLE> (section MCP : MCP_<CLE>),
//      par exemple MCP_HFSQL_BASE, MCP_HTTP_PORT, MCP_LIMITE_MAX ;
//   2. fichier INI ;
//   3. valeur par défaut.
// Fichier INI : paramètre /config=<chemin> de la ligne de commande, sinon
// variable MCP_CONFIG, sinon mcp_hfsql.ini à côté de l'exécutable. Un chemin
// relatif part du répertoire de l'exécutable.
// Secrets (jeton, mot de passe HFSQL) : variable d'environnement nommée par
// <cle>_variable, sinon fichier <cle>_fichier, sinon la clé elle-même.
// =============================================================================


// -----------------------------------------------------------------------------
// [Déclarations globales de COL_Config]
// -----------------------------------------------------------------------------
CONSTANTE
	MCP_NOM_SERVEUR		= "mcp-hfsql-windev"
	MCP_TITRE_SERVEUR	= "Serveur MCP HFSQL (WinDev 2025)"
	MCP_VERSION_SERVEUR	= "1.0.0"
	MCP_FICHIER_INI		= "mcp_hfsql.ini"
	MCP_ENV_CONFIG		= "MCP_CONFIG"
	MCP_ENV_JETON		= "MCP_AUTH_TOKEN"
	MCP_ENV_MDP_HFSQL	= "MCP_HFSQL_MOTDEPASSE"
	MCP_PARAM_CONFIG	= "config"
	CONFIG_ABSENT		= "__MCP_CLE_ABSENTE__"
FIN

// Les variables de configuration partagées (gsHttpAdresse, gnHttpPort,
// gsJetonAuth, gsHFBase...) sont déclarées dans les déclarations globales du
// PROJET (Projet_Code.wl) : en WinDev 2025, une variable déclarée ici n'est
// visible que des procédures de cette collection. Les variables ci-dessous ne
// servent qu'à COL_Config.
gsConfigFichier		est une chaîne				// fichier INI effectivement lu
gtabConfigTrace		est un tableau de chaînes	// origine de chaque réglage, pour le journal
gsConfigErreur		est une chaîne				// erreur bloquante détectée au chargement
// Bases exposées. gtabConfigBases : noms tels que configurés, la première est
// la base par défaut. gtaConfigBase : "<NOM EN MAJUSCULES>|<clé>" -> valeur
// (serveur, base, utilisateur, mot_de_passe, tables, colonnes, description).
// Lues par les autres collections via ConfigBases, ConfigBaseValeur...
gtabConfigBases		est un tableau de chaînes
gtaConfigBase		est un tableau associatif de chaînes
// Volume des réponses ([MCP] taille_max_valeur, taille_max_reponse), en caractères
gnConfigTailleMaxValeur		est un entier	= 2000
gnConfigTailleMaxRéponse	est un entier	= 1000000


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigCharge
// Charge la configuration (voir l'en-tête de la collection). sFichierINI force
// le fichier à lire. Renvoie Faux si la configuration est inutilisable (le
// motif est journalisé).
// -----------------------------------------------------------------------------
PROCÉDURE ConfigCharge(LOCAL sFichierINI est une chaîne = "") : booléen

TableauSupprimeTout(gtabConfigTrace)
gsConfigErreur = ""
gbConfigChargée = Faux

// --- Fichier INI
sOrigineFichier est une chaîne = "paramètre de la procédure"
SI sFichierINI = "" ALORS
	sFichierINI		= ConfigParamètreLigneCommande(MCP_PARAM_CONFIG)
	sOrigineFichier	= "ligne de commande /" + MCP_PARAM_CONFIG
FIN
SI sFichierINI = "" ALORS
	sFichierINI		= VariableEnvironnement(MCP_ENV_CONFIG)
	sOrigineFichier	= "variable " + MCP_ENV_CONFIG
FIN
SI sFichierINI = "" ALORS
	sFichierINI		= MCP_FICHIER_INI
	sOrigineFichier	= "défaut"
FIN
gsConfigFichier = ConfigCheminComplet(sFichierINI)

// Le répertoire du journal doit être connu avant toute écriture dans le journal
gsRepJournal = ConfigLit("Journal", "repertoire", "")
SI gsRepJournal = "" ALORS
	gsRepJournal = fRepExe() + ["\"] + "Journal"
SINON
	gsRepJournal = ConfigCheminComplet(gsRepJournal)
FIN
gsNiveauJournal = Majuscule(ConfigLit("Journal", "niveau", "INFO"))

SI PAS fFichierExiste(gsConfigFichier) ALORS
	SI sOrigineFichier = "défaut" ALORS
		JournalEcrit(JOURNAL_AVERT, "Config", "Fichier de configuration absent : " + gsConfigFichier + " (variables d'environnement et valeurs par défaut utilisées)")
	SINON
		// Fichier désigné explicitement : son absence est une erreur (fermeture par défaut)
		gsConfigErreur = "Fichier de configuration introuvable : " + gsConfigFichier + " (désigné par " + sOrigineFichier + ")."
	FIN
FIN

// --- [HTTP]
gsHttpAdresse			= ConfigLit("HTTP", "adresse", "127.0.0.1")
gnHttpPort				= Val(ConfigLit("HTTP", "port", "8080"))
gsHttpChemin			= ConfigLit("HTTP", "chemin", "/mcp")
gnHttpCorpsMax			= Val(ConfigLit("HTTP", "corps_max_octets", "1048576"))
gnHttpDélaiLectureCs	= Val(ConfigLit("HTTP", "delai_lecture_cs", "1000"))
gtabOriginesAutorisées	= ConfigListe(ConfigLit("HTTP", "origines_autorisees", ""), Faux)
gsJetonAuth				= ConfigSecret("HTTP", "jeton", MCP_ENV_JETON)

// --- [HFSQL]
gsHFServeur		= ConfigLit("HFSQL", "serveur", "localhost:4900")
gsHFBase		= ConfigLit("HFSQL", "base", "")
gsHFUtilisateur	= ConfigLit("HFSQL", "utilisateur", "")
gsHFMotDePasse	= ConfigSecret("HFSQL", "mot_de_passe", MCP_ENV_MDP_HFSQL)

// --- [MCP]
gtabVersionsProtocole = ConfigListe(ConfigLit("MCP", "versions_protocole", "2025-11-25,2025-06-18,2025-03-26"), Faux)
SI gtabVersionsProtocole..Occurrence = 0 ALORS Ajoute(gtabVersionsProtocole, "2025-06-18")
gnLimiteMax		= Val(ConfigLit("MCP", "limite_max", "100"))
gnLimiteDéfaut	= Val(ConfigLit("MCP", "limite_defaut", "50"))
SI gnLimiteMax < 1 ALORS gnLimiteMax = 100
SI gnLimiteDéfaut < 1 OU gnLimiteDéfaut > gnLimiteMax ALORS gnLimiteDéfaut = Min(50, gnLimiteMax)
sTablesGlobales	est une chaîne = ConfigLit("MCP", "tables_autorisees", "")
sMasquesGlobaux	est une chaîne = ConfigLit("MCP", "colonnes_masquees", "")
gtabTablesAutorisées	= ConfigListeTables(sTablesGlobales)
gtabColonnesMasquées	= ConfigListe(sMasquesGlobaux, Vrai)
gbErreursDétaillées		= (ConfigLit("MCP", "erreurs_detaillees", "0") = "1")
gnConfigTailleMaxValeur		= Val(ConfigLit("MCP", "taille_max_valeur", "2000"))
gnConfigTailleMaxRéponse	= Val(ConfigLit("MCP", "taille_max_reponse", "1000000"))

// --- Bases exposées (héritent de [HFSQL] et [MCP], surchargées par [Base_<NOM>])
ConfigChargeBases(sTablesGlobales, sMasquesGlobaux)

gbConfigChargée = Vrai

// Origine de chaque réglage (les secrets ne sont jamais écrits)
JournalEcrit(JOURNAL_INFO, "Config", "Fichier de configuration : " + gsConfigFichier + " (" + sOrigineFichier + ")")
POUR TOUT sLigneTrace DE gtabConfigTrace
	JournalEcrit(JOURNAL_INFO, "Config", sLigneTrace)
FIN

bValide	est un booléen
sMotif	est une chaîne
(bValide, sMotif) = ConfigValide()
SI PAS bValide ALORS
	JournalEcrit(JOURNAL_ERREUR, "Config", sMotif)
	RENVOYER Faux
FIN

sRésumé est une chaîne = ChaîneConstruit("Configuration chargée : écoute %1:%2%3, base HFSQL %4 sur %5, utilisateur %6", gsHttpAdresse, gnHttpPort, gsHttpChemin, gsHFBase, gsHFServeur, gsHFUtilisateur)
sRésumé += ChaîneConstruit(", %1 table(s) autorisée(s) (0 = toutes), %2 règle(s) de masquage", gtabTablesAutorisées..Occurrence, gtabColonnesMasquées..Occurrence)
sListeBases est une chaîne
POUR TOUT sNomBase DE gtabConfigBases
	SI sListeBases <> "" ALORS sListeBases += ", "
	sListeBases += sNomBase
FIN
sRésumé += ChaîneConstruit(", %1 base(s) exposée(s) : %2 (la première est la base par défaut)", gtabConfigBases..Occurrence, sListeBases)
JournalEcrit(JOURNAL_INFO, "Config", sRésumé)
RENVOYER Vrai


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigValide
// Vérifications bloquantes (fermeture par défaut : pas de jeton = pas de service).
// -----------------------------------------------------------------------------
PROCÉDURE ConfigValide() : (booléen, chaîne)

SI PAS gbConfigChargée ALORS RENVOYER (Faux, "La configuration n'est pas chargée (appeler ConfigCharge).")
SI gsConfigErreur <> "" ALORS RENVOYER (Faux, gsConfigErreur)
SI gsJetonAuth = "" ALORS
	RENVOYER (Faux, "Aucun jeton d'authentification : définir la variable d'environnement " + MCP_ENV_JETON + " (ou celle nommée par [HTTP] jeton_variable), ou [HTTP] jeton_fichier. Le serveur refuse de démarrer sans jeton.")
FIN
SI Taille(gsJetonAuth) < 24 ALORS
	RENVOYER (Faux, "Le jeton d'authentification est trop court (24 caractères minimum).")
FIN
SI gnHttpPort < 1 OU gnHttpPort > 65535 ALORS RENVOYER (Faux, "Port HTTP invalide : " + gnHttpPort)
SI Gauche(gsHttpChemin, 1) <> "/" ALORS RENVOYER (Faux, "Le chemin HTTP doit commencer par '/' : " + gsHttpChemin)
SI gnHttpCorpsMax < 1024 ALORS RENVOYER (Faux, "[HTTP] corps_max_octets doit valoir au moins 1024.")
SI gnHttpDélaiLectureCs < 100 ALORS RENVOYER (Faux, "[HTTP] delai_lecture_cs doit valoir au moins 100 (1 s).")
SI gnConfigTailleMaxValeur < 100 ALORS RENVOYER (Faux, "[MCP] taille_max_valeur doit valoir au moins 100 (caractères).")
SI gnConfigTailleMaxRéponse < 10000 ALORS RENVOYER (Faux, "[MCP] taille_max_reponse doit valoir au moins 10000 (caractères).")
SI gtabConfigBases..Occurrence = 0 ALORS
	RENVOYER (Faux, "Aucune base exposée : renseigner [HFSQL] base (ou variable " + ConfigNomVariable("HFSQL", "base") + ") et, pour plusieurs bases, [HFSQL] bases.")
FIN
POUR TOUT sNomBase DE gtabConfigBases
	SI PAS VérifieExpressionRégulière(sNomBase, "[A-Za-z_][A-Za-z0-9_]*") ALORS
		RENVOYER (Faux, "Nom de base invalide : " + sNomBase + " (lettres, chiffres et _ uniquement ; il sert de nom de section [Base_<NOM>]).")
	FIN
	SI ConfigBaseValeur(sNomBase, "base") = "" ALORS RENVOYER (Faux, "[Base_" + sNomBase + "] base est vide.")
	SI ConfigBaseValeur(sNomBase, "serveur") = "" ALORS RENVOYER (Faux, "Aucun serveur HFSQL pour la base " + sNomBase + " ([HFSQL] serveur ou [Base_" + sNomBase + "] serveur).")
	SI HFSQLCryptageValide(ConfigBaseValeur(sNomBase, "cryptage")) = Faux ALORS
		RENVOYER (Faux, "Cryptage de connexion invalide pour la base " + sNomBase + " : " + ConfigBaseValeur(sNomBase, "cryptage") + " (valeurs : non, rc5_12, rc5_16).")
	FIN
	SI ConfigBaseValeur(sNomBase, "utilisateur") = "" ALORS
		RENVOYER (Faux, "Aucun utilisateur HFSQL pour la base " + sNomBase + " ([HFSQL] utilisateur ou [Base_" + sNomBase + "] utilisateur).")
	FIN
FIN
RENVOYER (Vrai, "")


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigChargeBases
// Bases exposées : [HFSQL] base (base par défaut) puis [HFSQL] bases (liste).
// Chaque base hérite de [HFSQL] (serveur, utilisateur, mot de passe) et de
// [MCP] (tables_autorisees, colonnes_masquees) ; la section [Base_<NOM>] peut
// tout surcharger, ainsi que base (nom réel, défaut : <NOM>) et description.
// Le mot de passe global n'est hérité que si l'utilisateur est le même.
// -----------------------------------------------------------------------------
PROCÉDURE ConfigChargeBases(LOCAL sTablesGlobales est une chaîne, LOCAL sMasquesGlobaux est une chaîne)

TableauSupprimeTout(gtabConfigBases)
TableauSupprimeTout(gtaConfigBase)

tabNoms		est un tableau de chaînes
tabListe	est un tableau de chaînes = ConfigListe(ConfigLit("HFSQL", "bases", ""), Faux)
bPrésent	est un booléen
SI gsHFBase <> "" ALORS Ajoute(tabNoms, gsHFBase)
POUR TOUT sNom DE tabListe
	bPrésent = Faux
	POUR TOUT sDéjà DE tabNoms
		SI Majuscule(sDéjà) = Majuscule(sNom) ALORS bPrésent = Vrai
	FIN
	SI PAS bPrésent ALORS Ajoute(tabNoms, sNom)
FIN

sSection		est une chaîne
sClé			est une chaîne
sUtilisateur	est une chaîne
sMotDePasse		est une chaîne
sMdpFichiers		est une chaîne

// Réglages communs de [HFSQL], hérités par chaque base
sCryptageGlobal		est une chaîne = Minuscule(ConfigLit("HFSQL", "cryptage", "non"))
sMdpFichiersGlobal	est une chaîne = ConfigSecret("HFSQL", "mot_de_passe_fichiers", "MCP_HFSQL_MDP_FICHIERS")
POUR TOUT sAlias DE tabNoms
	Ajoute(gtabConfigBases, sAlias)
	sSection	= "Base_" + sAlias
	sClé		= Majuscule(sAlias) + "|"
	gtaConfigBase[sClé + "serveur"]		= ConfigLit(sSection, "serveur", gsHFServeur)
	gtaConfigBase[sClé + "base"]		= ConfigLit(sSection, "base", sAlias)
	sUtilisateur = ConfigLit(sSection, "utilisateur", gsHFUtilisateur)
	gtaConfigBase[sClé + "utilisateur"]	= sUtilisateur
	sMotDePasse = ConfigSecret(sSection, "mot_de_passe", "")
	SI sMotDePasse = "" _ET_ Majuscule(sUtilisateur) = Majuscule(gsHFUtilisateur) ALORS sMotDePasse = gsHFMotDePasse
	gtaConfigBase[sClé + "mot_de_passe"]	= sMotDePasse
	gtaConfigBase[sClé + "tables"]			= ConfigLit(sSection, "tables_autorisees", sTablesGlobales)
	gtaConfigBase[sClé + "colonnes"]		= ConfigLit(sSection, "colonnes_masquees", sMasquesGlobaux)
	gtaConfigBase[sClé + "description"]	= ConfigLit(sSection, "description", "")
	gtaConfigBase[sClé + "cryptage"]		= Minuscule(ConfigLit(sSection, "cryptage", sCryptageGlobal))
	// Mot de passe des fichiers de données (HPasse) : propre à la base, sinon commun
	sMdpFichiers = ConfigSecret(sSection, "mot_de_passe_fichiers", "")
	SI sMdpFichiers = "" ALORS sMdpFichiers = sMdpFichiersGlobal
	gtaConfigBase[sClé + "mot_de_passe_fichiers"] = sMdpFichiers
FIN

// gsHFBase : nom réel de la base par défaut (affichage)
SI gtabConfigBases..Occurrence > 0 ALORS gsHFBase = ConfigBaseValeur(gtabConfigBases[1], "base")


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigTailleMaxValeur
// Longueur maximale d'une valeur texte renvoyée au client (caractères).
// -----------------------------------------------------------------------------
PROCÉDURE ConfigTailleMaxValeur() : entier

RENVOYER gnConfigTailleMaxValeur


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigTailleMaxRéponse
// Taille maximale cumulée des lignes d'un résultat de requête (caractères JSON).
// -----------------------------------------------------------------------------
PROCÉDURE ConfigTailleMaxRéponse() : entier

RENVOYER gnConfigTailleMaxRéponse


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigBases
// Noms des bases exposées ; la première est la base par défaut.
// -----------------------------------------------------------------------------
PROCÉDURE ConfigBases() : tableau de chaînes

tabCopie est un tableau de chaînes
POUR TOUT sNomBase DE gtabConfigBases
	Ajoute(tabCopie, sNomBase)
FIN
RENVOYER tabCopie


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigBaseDéfaut
// -----------------------------------------------------------------------------
PROCÉDURE ConfigBaseDéfaut() : chaîne

SI gtabConfigBases..Occurrence = 0 ALORS RENVOYER ""
RENVOYER gtabConfigBases[1]


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigBaseRésout
// Nom demandé par le client -> nom configuré (casse indifférente), base par
// défaut si la demande est vide, "" si la base n'est pas exposée.
// -----------------------------------------------------------------------------
PROCÉDURE ConfigBaseRésout(LOCAL sDemandée est une chaîne) : chaîne

sDemandée = SansEspace(sDemandée)
SI sDemandée = "" ALORS RENVOYER ConfigBaseDéfaut()
POUR TOUT sNomBase DE gtabConfigBases
	SI Majuscule(sNomBase) = Majuscule(sDemandée) ALORS RENVOYER sNomBase
FIN
RENVOYER ""


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigBaseValeur
// Réglage d'une base exposée : serveur, base, utilisateur, mot_de_passe,
// tables, colonnes, description. "" si la base ou la clé est inconnue.
// -----------------------------------------------------------------------------
PROCÉDURE ConfigBaseValeur(LOCAL sBase est une chaîne, LOCAL sClé est une chaîne) : chaîne

sClef est une chaîne = Majuscule(sBase) + "|" + sClé
SI gtaConfigBase[sClef]..Existe ALORS RENVOYER gtaConfigBase[sClef]
RENVOYER ""


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigBaseTables
// Tables autorisées d'une base (en majuscules ; vide = toutes).
// -----------------------------------------------------------------------------
PROCÉDURE ConfigBaseTables(LOCAL sBase est une chaîne) : tableau de chaînes

RENVOYER ConfigListeTables(ConfigBaseValeur(sBase, "tables"))


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigBaseColonnesMasquées
// Règles de masquage d'une base (en majuscules).
// -----------------------------------------------------------------------------
PROCÉDURE ConfigBaseColonnesMasquées(LOCAL sBase est une chaîne) : tableau de chaînes

RENVOYER ConfigListe(ConfigBaseValeur(sBase, "colonnes"), Vrai)


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigListeTables
// Liste de tables autorisées ; "*" (seul ou dans la liste) = toutes les tables.
// Permet à une base de lever la restriction héritée de [MCP].
// -----------------------------------------------------------------------------
PROCÉDURE ConfigListeTables(LOCAL sListe est une chaîne) : tableau de chaînes

tabTables est un tableau de chaînes = ConfigListe(sListe, Vrai)
SI TableauCherche(tabTables, tcLinéaire, "*") > 0 ALORS TableauSupprimeTout(tabTables)
RENVOYER tabTables


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigFichier
// Fichier INI lu par le dernier ConfigCharge (pour affichage).
// -----------------------------------------------------------------------------
PROCÉDURE ConfigFichier() : chaîne

RENVOYER gsConfigFichier


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigNomVariable
// Nom de la variable d'environnement qui surcharge une clé :
// MCP_<SECTION>_<CLE>, ou MCP_<CLE> pour la section MCP.
// -----------------------------------------------------------------------------
PROCÉDURE ConfigNomVariable(LOCAL sSection est une chaîne, LOCAL sClé est une chaîne) : chaîne

sSection	= Majuscule(sSection)
sClé		= Majuscule(sClé)
SI sSection = "MCP" ALORS RENVOYER "MCP_" + sClé
RENVOYER "MCP_" + sSection + "_" + sClé


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigLit
// Valeur d'une clé : variable d'environnement, sinon fichier INI, sinon défaut.
// L'origine est notée dans la trace ; la valeur d'un secret n'y figure jamais.
// -----------------------------------------------------------------------------
PROCÉDURE ConfigLit(LOCAL sSection est une chaîne, LOCAL sClé est une chaîne, LOCAL sDéfaut est une chaîne = "", LOCAL bSecret est un booléen = Faux) : chaîne

sVariable	est une chaîne = ConfigNomVariable(sSection, sClé)
sSource		est une chaîne
sValeur		est une chaîne = VariableEnvironnement(sVariable)
SI sValeur <> "" ALORS
	sSource = "variable " + sVariable
SINON
	sValeur = INILit(sSection, sClé, CONFIG_ABSENT, gsConfigFichier)
	SI sValeur = CONFIG_ABSENT ALORS
		sValeur = sDéfaut
		sSource = "défaut"
	SINON
		sSource = "fichier"
	FIN
FIN
ConfigTrace(sSection, sClé, sValeur, sSource, bSecret)
RENVOYER SansEspace(sValeur)


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigSecret
// Résout un secret, dans l'ordre :
//   1. variable d'environnement nommée par <cle>_variable (défaut sVariableDéfaut) ;
//   2. première ligne du fichier <cle>_fichier (protégé par les droits NTFS) ;
//   3. clé <cle> elle-même (variable MCP_<SECTION>_<CLE> ou fichier INI ;
//      réservé à la mise au point).
// Un fichier désigné mais illisible est une erreur bloquante.
// -----------------------------------------------------------------------------
PROCÉDURE ConfigSecret(LOCAL sSection est une chaîne, LOCAL sClé est une chaîne, LOCAL sVariableDéfaut est une chaîne) : chaîne

sValeur	est une chaîne
sContenu	est une chaîne

// 1. Variable d'environnement nommée
sVariable est une chaîne = ConfigLit(sSection, sClé + "_variable", sVariableDéfaut)
SI sVariable <> "" ALORS
	sValeur = ConfigNettoieSecret(VariableEnvironnement(sVariable))
	SI sValeur <> "" ALORS
		ConfigTrace(sSection, sClé, sValeur, "variable " + sVariable, Vrai)
		RENVOYER sValeur
	FIN
FIN

// 2. Fichier
sFichier est une chaîne = ConfigLit(sSection, sClé + "_fichier", "")
SI sFichier <> "" ALORS
	sFichier = ConfigCheminComplet(sFichier)
	QUAND EXCEPTION DANS
		SI fFichierExiste(sFichier) ALORS sContenu = fChargeTexte(sFichier)
	FAIRE
		sContenu = ""
	FIN
	sValeur = ConfigNettoieSecret(sContenu)
	SI sValeur = "" ALORS
		SI gsConfigErreur = "" ALORS gsConfigErreur = ChaîneConstruit("[%1] %2_fichier : fichier introuvable, illisible ou vide : %3", sSection, sClé, sFichier)
		RENVOYER ""
	FIN
	ConfigTrace(sSection, sClé, sValeur, "fichier " + sFichier, Vrai)
	RENVOYER sValeur
FIN

// 3. Valeur directe (mise au point)
RENVOYER ConfigNettoieSecret(ConfigLit(sSection, sClé, "", Vrai))


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigNettoieSecret
// Première ligne, sans marque d'ordre des octets ni espaces de bord.
// -----------------------------------------------------------------------------
PROCÉDURE ConfigNettoieSecret(LOCAL sValeur est une chaîne) : chaîne

// BOM UTF-8 lue en ANSI (ï»¿)
SI Gauche(sValeur, 3) = Caract(239) + Caract(187) + Caract(191) ALORS sValeur = Milieu(sValeur, 4)
// Première ligne seulement
nFinLigne est un entier = Position(sValeur, Caract(10))
SI nFinLigne > 0 ALORS sValeur = Gauche(sValeur, nFinLigne - 1)
// Retire les caractères de contrôle (CR, tabulation...)
sNettoyée	est une chaîne
nCode		est un entier
POUR i = 1 _À_ Taille(sValeur)
	nCode = Asc(sValeur[i])
	SI nCode < 32 _OU_ nCode = 127 ALORS CONTINUER
	sNettoyée += sValeur[i]
FIN
RENVOYER SansEspace(sNettoyée)


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigTrace
// Note l'origine d'un réglage. Un secret n'apparaît que comme "défini" ou "vide".
// -----------------------------------------------------------------------------
PROCÉDURE ConfigTrace(LOCAL sSection est une chaîne, LOCAL sClé est une chaîne, LOCAL sValeur est une chaîne, LOCAL sSource est une chaîne, LOCAL bSecret est un booléen)

sAffichée est une chaîne
SI bSecret ALORS
	SI SansEspace(sValeur) = "" ALORS
		sAffichée = "(vide)"
	SINON
		sAffichée = "(défini)"
	FIN
SINON
	sAffichée = sValeur
	SI Taille(sAffichée) > 200 ALORS sAffichée = Gauche(sAffichée, 200) + "..."
FIN
Ajoute(gtabConfigTrace, ChaîneConstruit("[%1] %2 = %3 (%4)", sSection, sClé, sAffichée, sSource))


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigCheminComplet
// Un chemin relatif part du répertoire de l'exécutable.
// -----------------------------------------------------------------------------
PROCÉDURE ConfigCheminComplet(LOCAL sChemin est une chaîne) : chaîne

sChemin = SansEspace(sChemin)
SI sChemin = "" ALORS RENVOYER ""
SI Milieu(sChemin, 2, 1) = ":" OU Gauche(sChemin, 2) = "\\" ALORS RENVOYER sChemin
RENVOYER fRepExe() + ["\"] + sChemin


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigParamètreLigneCommande
// Valeur du paramètre /<nom>=<valeur> de la ligne de commande (guillemets
// acceptés autour de la valeur), ou "" s'il est absent.
// -----------------------------------------------------------------------------
PROCÉDURE ConfigParamètreLigneCommande(LOCAL sNom est une chaîne) : chaîne

sLigne est une chaîne
QUAND EXCEPTION DANS
	sLigne = LigneCommande()
FAIRE
	sLigne = ""
FIN
RENVOYER ConfigExtraitParamètre(sLigne, sNom)


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigExtraitParamètre
// Analyse d'une ligne de commande (séparée de LigneCommande pour les tests).
// -----------------------------------------------------------------------------
PROCÉDURE ConfigExtraitParamètre(LOCAL sLigne est une chaîne, LOCAL sNom est une chaîne) : chaîne

sMarque	est une chaîne = "/" + Majuscule(sNom) + "="
nPos	est un entier = Position(Majuscule(sLigne), sMarque)
// La marque doit commencer la ligne ou suivre un espace
TANTQUE nPos > 1 _ET_ Milieu(sLigne, nPos - 1, 1) <> " "
	nPos = Position(Majuscule(sLigne), sMarque, nPos + 1)
FIN
SI nPos = 0 ALORS RENVOYER ""

sValeur	est une chaîne = Milieu(sLigne, nPos + Taille(sMarque))
nFin	est un entier
SI Gauche(sValeur, 1) = Caract(34) ALORS
	sValeur	= Milieu(sValeur, 2)
	nFin	= Position(sValeur, Caract(34))
SINON
	nFin	= Position(sValeur, " ")
FIN
SI nFin > 0 ALORS sValeur = Gauche(sValeur, nFin - 1)
RENVOYER SansEspace(sValeur)


// -----------------------------------------------------------------------------
// PROCÉDURE ConfigListe
// Découpe une liste "a, b; c" en tableau (éléments rognés, non vides).
// -----------------------------------------------------------------------------
PROCÉDURE ConfigListe(LOCAL sListe est une chaîne, LOCAL bMajuscules est un booléen) : tableau de chaînes

tabRésultat	est un tableau de chaînes
sValeur		est une chaîne
sListe = Remplace(sListe, ";", ",")
// La variable de boucle d'un POUR TOUTE CHAÎNE ne peut pas être modifiée
POUR TOUTE CHAÎNE sElément DE sListe SÉPARÉE PAR ","
	sValeur = SansEspace(sElément)
	SI sValeur = "" ALORS CONTINUER
	SI bMajuscules ALORS sValeur = Majuscule(sValeur)
	Ajoute(tabRésultat, sValeur)
FIN
RENVOYER tabRésultat


// -----------------------------------------------------------------------------
// PROCÉDURE VariableEnvironnement
// Point unique de lecture d'une variable d'environnement (à adapter ici si la
// fonction WLangage diffère dans votre version).
// -----------------------------------------------------------------------------
PROCÉDURE VariableEnvironnement(LOCAL sNom est une chaîne) : chaîne

sValeur est une chaîne
QUAND EXCEPTION DANS
	sValeur = SysEnvironnement(sNom)
FAIRE
	sValeur = ""
FIN
RENVOYER sValeur


// -----------------------------------------------------------------------------
// PROCÉDURE ColonneMasquée
// Vrai si la colonne doit être cachée au client.
// sTable = "*" : contexte de requête SQL, où la table d'origine d'une colonne est
// inconnue ; toute règle qui porte sur ce nom de colonne s'applique alors.
// -----------------------------------------------------------------------------
PROCÉDURE ColonneMasquée(LOCAL sTable est une chaîne, LOCAL sColonne est une chaîne) : booléen

RENVOYER ColonneMasquéeSelon(gtabColonnesMasquées, sTable, sColonne)


// -----------------------------------------------------------------------------
// PROCÉDURE ColonneMasquéeSelon
// Comme ColonneMasquée, avec les règles d'une base (ConfigBaseColonnesMasquées).
// -----------------------------------------------------------------------------
PROCÉDURE ColonneMasquéeSelon(tabRègles est un tableau de chaînes, LOCAL sTable est une chaîne, LOCAL sColonne est une chaîne) : booléen

sTable		= Majuscule(sTable)
sColonne	= Majuscule(sColonne)
sRègleTable		est une chaîne
sRègleColonne	est une chaîne
POUR TOUT sRègle DE tabRègles
	sRègleTable		= ExtraitChaîne(sRègle, 1, ".")
	sRègleColonne	= ExtraitChaîne(sRègle, 2, ".")
	SI sRègleColonne = EOT OU sRègleColonne = "" ALORS
		// Règle sans table : "COLONNE" vaut "*.COLONNE"
		sRègleColonne	= sRègleTable
		sRègleTable		= "*"
	FIN
	SI sRègleColonne <> sColonne ALORS CONTINUER
	SI sRègleTable = "*" OU sTable = "*" OU sRègleTable = sTable ALORS RENVOYER Vrai
FIN
RENVOYER Faux
