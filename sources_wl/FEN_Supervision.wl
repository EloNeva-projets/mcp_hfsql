// =============================================================================
// Élément WinDev : fenêtre FEN_Supervision (première fenêtre de la configuration
// « Exécutable Windows 64 bits », pour la mise au point).
//
// Champs à créer (noms attendus par le code) :
//   LIB_Etat        Libellé            état du serveur, adresse, nombre de requêtes
//   SAI_Journal     Saisie multiligne  lecture seule, police à chasse fixe, ancrée
//   BTN_Demarrer    Bouton             « Démarrer »
//   BTN_Arreter     Bouton             « Arrêter »
//   BTN_Tests       Bouton             « Tests unitaires »
//   BTN_Rafraichir  Bouton             « Rafraîchir »
//   SAI_Tests       Saisie multiligne  lecture seule (résultat des tests)
// =============================================================================


// -----------------------------------------------------------------------------
// [Fenêtre - Fin d'initialisation de FEN_Supervision]
// -----------------------------------------------------------------------------
FEN_Supervision..Titre = MCP_TITRE_SERVEUR + " " + MCP_VERSION_SERVEUR
RafraîchitAffichage()
// Rafraîchissement automatique et chien de garde toutes les 2 secondes
TimerSys(RafraîchitAffichage, 200, 1)


// -----------------------------------------------------------------------------
// [Fenêtre - Fermeture de FEN_Supervision]
// -----------------------------------------------------------------------------
FinTimerSys(1)
ServeurArrête()


// -----------------------------------------------------------------------------
// [BTN_Demarrer - Clic]
// -----------------------------------------------------------------------------
SI PAS gbConfigChargée ALORS ConfigCharge()
SI PAS ServeurDémarre() ALORS
	Erreur("Le serveur n'a pas démarré.", "Consulter le journal ci-dessous (jeton, port déjà utilisé, configuration...).")
FIN
RafraîchitAffichage()


// -----------------------------------------------------------------------------
// [BTN_Arreter - Clic]
// -----------------------------------------------------------------------------
ServeurArrête()
RafraîchitAffichage()


// -----------------------------------------------------------------------------
// [BTN_Tests - Clic]
// -----------------------------------------------------------------------------
SAI_Tests = TestsUnitairesExécute()


// -----------------------------------------------------------------------------
// [BTN_Rafraichir - Clic]
// -----------------------------------------------------------------------------
RafraîchitAffichage()


// -----------------------------------------------------------------------------
// PROCÉDURE INTERNE RafraîchitAffichage          (procédure locale de la fenêtre)
// -----------------------------------------------------------------------------
PROCÉDURE RafraîchitAffichage()

ServeurVérifie()
SI gbServeurActif ALORS
	LIB_Etat = ChaîneConstruit("En service sur http://%1:%2%3 depuis %4 — %5 requête(s)", gsHttpAdresse, gnHttpPort, gsHttpChemin, DateHeureVersChaîne(gdhServeurDémarrage, "JJ/MM/AAAA HH:mm:SS"), gnRequêtesTraitées)
SINON
	LIB_Etat = "Arrêté"
FIN
SI gbServeurActif ALORS
	BTN_Demarrer..Etat	= Grisé
	BTN_Arreter..Etat	= Actif
SINON
	BTN_Demarrer..Etat	= Actif
	BTN_Arreter..Etat	= Grisé
FIN
SAI_Journal = JournalDernièresLignes(200)
SAI_Journal..Curseur = Taille(SAI_Journal) + 1
