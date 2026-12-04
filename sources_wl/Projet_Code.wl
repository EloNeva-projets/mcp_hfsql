// =============================================================================
// Élément WinDev : code du projet mcp_hfsql
// (Explorateur de projet > clic droit sur le projet > Code)
//
// Le code d'initialisation du projet porte aussi ses DÉCLARATIONS GLOBALES.
// En WinDev 2025, une variable déclarée dans une collection de procédures n'est
// visible que des procédures de cette collection : toutes les variables
// partagées entre collections (ou lues par FEN_Supervision) sont donc déclarées
// ici. Les constantes, elles, restent dans leurs collections.
//
// Deux configurations partagent ce code :
//   - "Exécutable Windows 64 bits" (mise au point) : première fenêtre
//     FEN_Supervision, qui démarre et arrête le serveur ;
//   - "Service MCP HFSQL" (production) : le serveur démarre dès l'initialisation.
// Le nom de la configuration service dans <COMPILE SI> doit être identique à
// celui donné dans l'assistant de création de la configuration.
// =============================================================================


// -----------------------------------------------------------------------------
// [Initialisation du projet]
// -----------------------------------------------------------------------------
// --- Configuration, renseignée par ConfigCharge (COL_Config)
// [HTTP]
gsHttpAdresse			est une chaîne	= "127.0.0.1"
gnHttpPort				est un entier	= 8080
gsHttpChemin			est une chaîne	= "/mcp"
gnHttpCorpsMax			est un entier	= 1048576	// octets
gnHttpDélaiLectureCs	est un entier	= 1000		// centièmes de seconde (10 s)
gtabOriginesAutorisées	est un tableau de chaînes	// vide : tout en-tête Origin est refusé
gsJetonAuth				est une chaîne				// jamais journalisé
// [HFSQL]
gsHFServeur				est une chaîne	= "localhost:4900"
gsHFBase				est une chaîne
gsHFUtilisateur			est une chaîne
gsHFMotDePasse			est une chaîne				// jamais journalisé
// [MCP]
gtabVersionsProtocole	est un tableau de chaînes	// la première est la version préférée
gnLimiteDéfaut			est un entier	= 50
gnLimiteMax				est un entier	= 100
gtabTablesAutorisées	est un tableau de chaînes	// en majuscules ; vide = toutes les tables
gtabColonnesMasquées	est un tableau de chaînes	// en majuscules, "TABLE.COLONNE" ou "*.COLONNE"
gbErreursDétaillées		est un booléen	= Faux
// [Journal]
gsRepJournal			est une chaîne
gsNiveauJournal			est une chaîne	= "INFO"	// DEBUG, INFO, AVERT, ERREUR
gbConfigChargée			est un booléen	= Faux

// --- État du serveur (COL_HttpServeur, lu par FEN_Supervision)
gbServeurActif			est un booléen	= Faux
gnRequêtesTraitées		est un entier	= 0
gdhServeurDémarrage		est une DateHeure

// --- Initialisation
SI PAS ConfigCharge() ALORS
	JournalEcrit(JOURNAL_ERREUR, "Projet", "Configuration invalide : voir les lignes précédentes du journal.")
FIN

<COMPILE SI Configuration = "Service MCP HFSQL">
	SI PAS ServeurDémarre() ALORS
		JournalEcrit(JOURNAL_ERREUR, "Service", "Le serveur MCP n'a pas pu démarrer.")
	FIN
<FIN>

quand EXCEPTION
	trace (ExceptionInfo(errComplet))
	stop
FIN


// -----------------------------------------------------------------------------
// [Fermeture du projet]
// -----------------------------------------------------------------------------
ServeurArrête()
HFSQLDéconnecte()


// =============================================================================
// Procédure globale placée dans COL_HttpServeur (le générateur l'y injecte)
// pour la configuration Service.
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE ServiceBoucle
// À désigner comme traitement exécuté en boucle par le service si l'assistant
// de configuration Service le demande (période conseillée : 5 s). Elle relance
// l'écoute si le thread s'est arrêté de façon inattendue. Le travail réel est
// fait par le thread d'écoute : cette procédure doit rester brève.
// -----------------------------------------------------------------------------
PROCÉDURE ServiceBoucle()

SI PAS gbServeurActif ALORS
	ServeurDémarre()
SINON
	ServeurVérifie()
FIN
