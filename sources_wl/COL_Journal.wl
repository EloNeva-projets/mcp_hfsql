// =============================================================================
// Élément WinDev : collection de procédures globales COL_Journal
// Rôle           : journal technique (un fichier par jour). Les détails techniques
//                  restent ici ; le client ne reçoit qu'un identifiant d'incident.
// =============================================================================


// -----------------------------------------------------------------------------
// [Déclarations globales de COL_Journal]
// -----------------------------------------------------------------------------
CONSTANTE
	JOURNAL_DEBUG		= "DEBUG"
	JOURNAL_INFO		= "INFO"
	JOURNAL_AVERT		= "AVERT"
	JOURNAL_ERREUR		= "ERREUR"
	JOURNAL_SECTION		= "MCP_JOURNAL"
	JOURNAL_TAILLE_MAX	= 4000		// caractères par message
FIN

gnJournalCompteurIncident est un entier = 0


// -----------------------------------------------------------------------------
// PROCÉDURE JournalEcrit
// Ajoute une ligne horodatée au journal du jour. Ne lève jamais d'exception.
// Ne JAMAIS passer de jeton ni de mot de passe dans sMessage.
// -----------------------------------------------------------------------------
PROCÉDURE JournalEcrit(LOCAL sNiveau est une chaîne, LOCAL sContexte est une chaîne, LOCAL sMessage est une chaîne)

SI JournalNiveauRang(sNiveau) < JournalNiveauRang(gsNiveauJournal) ALORS RETOUR

// Une ligne par entrée
sMessage = Remplace(sMessage, RC, " | ")
sMessage = Remplace(sMessage, Caract(13), " ")
sMessage = Remplace(sMessage, Caract(10), " ")
sMessage = JournalTronque(sMessage, JOURNAL_TAILLE_MAX)

sLigne est une chaîne = DateHeureVersChaîne(DateHeureSys(), "AAAA-MM-JJ HH:mm:SS.CCC") + TAB + sNiveau + TAB + sContexte + TAB + sMessage + RC

QUAND EXCEPTION DANS
	SectionCritiqueDébut(JOURNAL_SECTION)
	SI gsRepJournal <> "" _ET_ PAS fRépertoireExiste(gsRepJournal) ALORS fRepCrée(gsRepJournal)
	fAjouteTexte(JournalFichierDuJour(), sLigne)
	SectionCritiqueFin(JOURNAL_SECTION)
FAIRE
	// Le journal ne doit jamais interrompre le service
	SectionCritiqueFin(JOURNAL_SECTION)
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE JournalIncident
// Journalise une erreur technique et renvoie un identifiant d'incident, qui est
// la seule information transmise au client.
// -----------------------------------------------------------------------------
PROCÉDURE JournalIncident(LOCAL sContexte est une chaîne, LOCAL sDétail est une chaîne) : chaîne

nNuméro est un entier
SectionCritiqueDébut(JOURNAL_SECTION)
gnJournalCompteurIncident++
nNuméro = gnJournalCompteurIncident
SectionCritiqueFin(JOURNAL_SECTION)

sId est une chaîne = DateHeureVersChaîne(DateHeureSys(), "AAAAMMJJ-HHmmSS") + "-" + NumériqueVersChaîne(nNuméro, "04d")
JournalEcrit(JOURNAL_ERREUR, sContexte, "[incident " + sId + "] " + sDétail)
RENVOYER sId


// -----------------------------------------------------------------------------
// PROCÉDURE JournalTronque
// -----------------------------------------------------------------------------
PROCÉDURE JournalTronque(LOCAL sTexte est une chaîne, LOCAL nMax est un entier) : chaîne

SI Taille(sTexte) <= nMax ALORS RENVOYER sTexte
RENVOYER Gauche(sTexte, nMax) + "…[tronqué, " + Taille(sTexte) + " car.]"


// -----------------------------------------------------------------------------
// PROCÉDURE JournalFichierDuJour
// -----------------------------------------------------------------------------
PROCÉDURE JournalFichierDuJour() : chaîne

RENVOYER gsRepJournal + ["\"] + "mcp_" + DateSys() + ".log"


// -----------------------------------------------------------------------------
// PROCÉDURE JournalNiveauRang
// -----------------------------------------------------------------------------
PROCÉDURE JournalNiveauRang(LOCAL sNiveau est une chaîne) : entier

SELON Majuscule(sNiveau)
	CAS JOURNAL_DEBUG	: RENVOYER 0
	CAS JOURNAL_INFO	: RENVOYER 1
	CAS JOURNAL_AVERT	: RENVOYER 2
	CAS JOURNAL_ERREUR	: RENVOYER 3
	AUTRE CAS			: RENVOYER 1
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE JournalDernièresLignes
// Fin du journal du jour (pour la fenêtre de supervision).
// -----------------------------------------------------------------------------
PROCÉDURE JournalDernièresLignes(LOCAL nNbLignes est un entier = 200) : chaîne

sFichier est une chaîne = JournalFichierDuJour()
SI PAS fFichierExiste(sFichier) ALORS RENVOYER ""

sContenu est une chaîne
QUAND EXCEPTION DANS
	sContenu = fChargeTexte(sFichier)
FAIRE
	RENVOYER ""
FIN

tabLignes est un tableau de chaînes
POUR TOUTE CHAÎNE sLigne DE sContenu SÉPARÉE PAR RC
	SI sLigne <> "" ALORS Ajoute(tabLignes, sLigne)
FIN
nDébut est un entier = Max(1, tabLignes..Occurrence - nNbLignes + 1)
sRésultat est une chaîne
POUR i = nDébut _À_ tabLignes..Occurrence
	sRésultat += [RC] + tabLignes[i]
FIN
RENVOYER sRésultat
