// =============================================================================
// Élément WinDev : collection de procédures globales COL_HttpServeur
// Rôle           : mini-serveur HTTP/1.1 sur sockets WLangage (une requête par
//                  connexion, Connection: close). Contrôles HTTP (chemin,
//                  méthode, authentification Bearer, Origin, version MCP) puis
//                  délégation du corps au moteur JSON-RPC (TraiteMessage).
//
// TLS : non géré ici. Le serveur écoute en clair sur 127.0.0.1 par défaut et
// se place derrière un reverse proxy TLS (Traefik + Let's Encrypt).
// =============================================================================


// -----------------------------------------------------------------------------
// [Déclarations globales de COL_HttpServeur]
// -----------------------------------------------------------------------------
CONSTANTE
	HTTP_SOCKET_ECOUTE		= "MCP_ECOUTE"
	HTTP_THREAD_ECOUTE		= "MCP_THREAD_ECOUTE"
	HTTP_ENTETES_MAX		= 16384		// octets
	HTTP_ATTENTE_CNX_CS		= 50		// centièmes : période de contrôle de la demande d'arrêt
FIN

STHttpRequête est une Structure
	sMéthode	est une chaîne
	sChemin		est une chaîne
	taEntêtes	est un tableau associatif de chaînes	// clés en minuscules
	bufCorps	est un Buffer
FIN

// gbServeurActif, gnRequêtesTraitées et gdhServeurDémarrage sont déclarées dans
// les déclarations globales du PROJET : FEN_Supervision les lit aussi.
gbServeurArrêtDemandé	est un booléen = Faux
gbBoucleTerminée		est un booléen = Vrai


// =============================================================================
// Cycle de vie
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE ServeurDémarre
// Crée la socket d'écoute et lance le thread d'écoute. Refuse de démarrer si la
// configuration est invalide (notamment sans jeton).
// -----------------------------------------------------------------------------
PROCÉDURE ServeurDémarre() : booléen

SI gbServeurActif ALORS RENVOYER Vrai

bValide	est un booléen
sMotif	est une chaîne
(bValide, sMotif) = ConfigValide()
SI PAS bValide ALORS
	JournalEcrit(JOURNAL_ERREUR, "Serveur", "Démarrage refusé : " + sMotif)
	RENVOYER Faux
FIN

SI PAS SocketCrée(HTTP_SOCKET_ECOUTE, gnHttpPort, gsHttpAdresse) ALORS
	JournalEcrit(JOURNAL_ERREUR, "Serveur", "Impossible d'écouter sur " + gsHttpAdresse + ":" + gnHttpPort + " : " + ErreurInfo(errComplet))
	RENVOYER Faux
FIN

gbServeurArrêtDemandé	= Faux
gbBoucleTerminée		= Faux
gbServeurActif			= Vrai
gdhServeurDémarrage		= DateHeureSys()
ThreadExécute(HTTP_THREAD_ECOUTE, threadNormal + threadSécurisé, ServeurBoucleEcoute)

JournalEcrit(JOURNAL_INFO, "Serveur", "Serveur MCP démarré sur http://" + gsHttpAdresse + ":" + gnHttpPort + gsHttpChemin + " (version " + MCP_VERSION_SERVEUR + ")")
RENVOYER Vrai


// -----------------------------------------------------------------------------
// PROCÉDURE ServeurArrête
// -----------------------------------------------------------------------------
PROCÉDURE ServeurArrête()

SI PAS gbServeurActif ALORS RETOUR

gbServeurArrêtDemandé = Vrai
// Thread sécurisé : ThreadDemandeArrêt demande l'arrêt, que la boucle constate
// avec ThreadArrêtDemandé (vérifié toutes les HTTP_ATTENTE_CNX_CS centièmes) ;
// une requête en cours est terminée avant l'arrêt.
ThreadDemandeArrêt(HTTP_THREAD_ECOUTE)
ThreadAttend(HTTP_THREAD_ECOUTE, 3000)
SocketFerme(HTTP_SOCKET_ECOUTE)
gbServeurActif = Faux
JournalEcrit(JOURNAL_INFO, "Serveur", "Serveur MCP arrêté (" + gnRequêtesTraitées + " requête(s) traitée(s))")


// -----------------------------------------------------------------------------
// PROCÉDURE ServeurVérifie
// Chien de garde (timer de la fenêtre de supervision ou boucle du service) :
// relance l'écoute si le thread s'est terminé sans demande d'arrêt.
// -----------------------------------------------------------------------------
PROCÉDURE ServeurVérifie()

SI gbServeurActif _ET_ gbBoucleTerminée _ET_ PAS gbServeurArrêtDemandé ALORS
	JournalEcrit(JOURNAL_AVERT, "Serveur", "Le thread d'écoute s'est arrêté de façon inattendue : redémarrage")
	SocketFerme(HTTP_SOCKET_ECOUTE)
	gbServeurActif = Faux
	ServeurDémarre()
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE ServeurBoucleEcoute                         (thread d'écoute)
// Les connexions sont traitées l'une après l'autre dans ce thread, qui possède
// aussi la connexion HFSQL.
// -----------------------------------------------------------------------------
PROCÉDURE ServeurBoucleEcoute()

sCanal est une chaîne

TANTQUE PAS gbServeurArrêtDemandé _ET_ PAS ThreadArrêtDemandé()
	QUAND EXCEPTION DANS
		SI SocketAttendConnexion(HTTP_SOCKET_ECOUTE, HTTP_ATTENTE_CNX_CS) ALORS
			sCanal = SocketAccepte(HTTP_SOCKET_ECOUTE)
			SI sCanal <> "" ALORS HttpTraiteConnexion(sCanal)
		FIN
	FAIRE
		JournalIncident("Serveur", "Exception dans la boucle d'écoute : " + ExceptionInfo(errComplet))
	FIN
FIN

HFSQLDéconnecte()
gbBoucleTerminée = Vrai


// =============================================================================
// Traitement d'une connexion
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE HttpTraiteConnexion
// Lit une requête, la traite, répond, ferme le canal. Ne propage jamais
// d'exception : toute erreur imprévue donne une réponse 500.
// -----------------------------------------------------------------------------
PROCÉDURE HttpTraiteConnexion(LOCAL sCanal est une chaîne)

stRequête	est un STHttpRequête
nCode		est un entier
sMotif		est une chaîne
sIncident	est une chaîne

QUAND EXCEPTION DANS
	// Indispensable : HTTP brut, sans marqueur de fin ni taille préfixée par WinDev
	SocketChangeModeTransmission(sCanal, SocketSansMarqueurFin)

	(nCode, sMotif) = HttpLitEntêtes(sCanal, stRequête)
	SI nCode = -1 ALORS
		// Connexion fermée ou muette avant toute requête : rien à répondre
	SINON SI nCode <> 0 ALORS
		HttpEnvoieErreur(sCanal, nCode, sMotif)
	SINON
		HttpRoute(sCanal, stRequête)
	FIN
FAIRE
	sIncident = JournalIncident("HTTP", ExceptionInfo(errComplet))
	HttpEnvoieErreur(sCanal, 500, "Erreur interne du serveur (incident " + sIncident + ").")
FIN

SocketFerme(sCanal)
gnRequêtesTraitées++


// -----------------------------------------------------------------------------
// PROCÉDURE HttpRoute
// Contrôles dans l'ordre : chemin (404), méthode (405), authentification (401),
// Origin (403), version MCP (400), corps (411/413/400), puis JSON-RPC.
// -----------------------------------------------------------------------------
PROCÉDURE HttpRoute(LOCAL sCanal est une chaîne, stRequête est un STHttpRequête)

// 1. Chemin
SI stRequête.sChemin <> gsHttpChemin ALORS
	HttpEnvoieErreur(sCanal, 404, "Ressource introuvable.")
	RETOUR
FIN

// 2. Méthode (le GET d'ouverture d'un flux SSE n'est pas pris en charge)
SI stRequête.sMéthode <> "POST" ALORS
	HttpEnvoieErreur(sCanal, 405, "Méthode non autorisée : seul POST est accepté.", "Allow: POST" + RC)
	RETOUR
FIN

// 3. Authentification Bearer (refus par défaut)
sAutorisation est une chaîne = HttpEntête(stRequête, "authorization")
sJeton est une chaîne
SI Majuscule(Gauche(sAutorisation, 7)) = "BEARER " ALORS sJeton = GardeRogne(Milieu(sAutorisation, 8))
SI sJeton = "" _OU_ PAS ChaînesÉgalesTempsConstant(sJeton, gsJetonAuth) ALORS
	SI sAutorisation = "" ALORS
		JournalEcrit(JOURNAL_AVERT, "HTTP", "401 : en-tête Authorization absent")
	SINON
		JournalEcrit(JOURNAL_AVERT, "HTTP", "401 : jeton refusé")
	FIN
	HttpEnvoieErreur(sCanal, 401, "Authentification requise.", "WWW-Authenticate: Bearer realm=" + Caract(34) + "mcp" + Caract(34) + RC)
	RETOUR
FIN

// 4. Origin (protection contre le DNS rebinding pour les clients navigateur)
sOrigine est une chaîne = HttpEntête(stRequête, "origin")
SI sOrigine <> "" _ET_ TableauCherche(gtabOriginesAutorisées, tcLinéaire, sOrigine) <= 0 ALORS
	JournalEcrit(JOURNAL_AVERT, "HTTP", "403 : origine refusée : " + JournalTronque(sOrigine, 200))
	HttpEnvoieErreur(sCanal, 403, "Origine non autorisée.")
	RETOUR
FIN

// 5. Version du protocole MCP annoncée par le client (après initialize)
sVersionMCP est une chaîne = HttpEntête(stRequête, "mcp-protocol-version")
SI sVersionMCP <> "" _ET_ TableauCherche(gtabVersionsProtocole, tcLinéaire, sVersionMCP) <= 0 ALORS
	HttpEnvoieErreur(sCanal, 400, "Version du protocole MCP non prise en charge : " + JournalTronque(sVersionMCP, 50))
	RETOUR
FIN

// 6. Corps
sLongueur est une chaîne = HttpEntête(stRequête, "content-length")
SI sLongueur = "" ALORS
	HttpEnvoieErreur(sCanal, 411, "En-tête Content-Length obligatoire.")
	RETOUR
FIN
SI PAS VérifieExpressionRégulière(sLongueur, "[0-9]{1,10}") ALORS
	HttpEnvoieErreur(sCanal, 400, "Content-Length invalide.")
	RETOUR
FIN
nLongueur est un entier = Val(sLongueur)
SI nLongueur > gnHttpCorpsMax ALORS
	HttpEnvoieErreur(sCanal, 413, "Corps de requête trop volumineux (maximum " + gnHttpCorpsMax + " octets).")
	RETOUR
FIN
SI Minuscule(HttpEntête(stRequête, "expect")) = "100-continue" _ET_ Taille(stRequête.bufCorps) < nLongueur ALORS
	SocketEcrit(sCanal, ChaîneVersUTF8("HTTP/1.1 100 Continue" + RC + RC))
FIN
SI PAS HttpLitCorps(sCanal, stRequête, nLongueur) ALORS
	HttpEnvoieErreur(sCanal, 400, "Corps de requête incomplet (délai dépassé).")
	RETOUR
FIN

// 7. JSON-RPC
nCode	est un entier
sRéponse	est une chaîne
(nCode, sRéponse) = TraiteMessage(UTF8VersChaîne(stRequête.bufCorps))
HttpEnvoieRéponse(sCanal, nCode, sRéponse)


// =============================================================================
// Lecture
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE HttpLitEntêtes
// Lit jusqu'à la fin des en-têtes (ligne vide) et remplit stRequête.
// Les octets déjà reçus après les en-têtes vont dans stRequête.bufCorps.
// Renvoie (0, "") si tout va bien, (-1, "") si le client n'a rien envoyé,
// sinon (code HTTP d'erreur, motif).
// -----------------------------------------------------------------------------
PROCÉDURE HttpLitEntêtes(LOCAL sCanal est une chaîne, stRequête est un STHttpRequête) : (entier, chaîne)

bufReçu		est un Buffer
bufMorceau	est un Buffer
bufSéparateur	est un Buffer = ChaîneVersUTF8(RC + RC)
nFin		est un entier = 0

BOUCLE
	nFin = Position(bufReçu, bufSéparateur)
	SI nFin > 0 ALORS SORTIR
	SI Taille(bufReçu) > HTTP_ENTETES_MAX ALORS RENVOYER (431, "En-têtes trop volumineux.")
	bufMorceau = SocketLit(sCanal, Vrai, gnHttpDélaiLectureCs)
	SI Taille(bufMorceau) = 0 ALORS
		SI Taille(bufReçu) = 0 ALORS RENVOYER (-1, "")
		RENVOYER (400, "En-têtes incomplets (délai dépassé).")
	FIN
	bufReçu += bufMorceau
FIN

sEntêtes est une chaîne = UTF8VersChaîne(Gauche(bufReçu, nFin - 1))
stRequête.bufCorps = Milieu(bufReçu, nFin + Taille(bufSéparateur))

nLigne	est un entier = 0
sCible	est une chaîne
nPos	est un entier
POUR TOUTE CHAÎNE sLigne DE sEntêtes SÉPARÉE PAR RC
	nLigne++
	SI nLigne = 1 ALORS
		// Ligne de requête : MÉTHODE CIBLE HTTP/1.x
		stRequête.sMéthode = Majuscule(ExtraitChaîne(sLigne, 1, " "))
		sCible = ExtraitChaîne(sLigne, 2, " ")
		SI stRequête.sMéthode = "" _OU_ sCible = EOT _OU_ sCible = "" ALORS RENVOYER (400, "Ligne de requête invalide.")
		nPos = Position(sCible, "?")
		SI nPos > 0 ALORS sCible = Gauche(sCible, nPos - 1)
		// Forme absolue éventuelle : http://hôte:port/chemin
		SI Position(sCible, "://") > 0 ALORS
			nPos = Position(sCible, "/", Position(sCible, "://") + 3)
			SI nPos > 0 ALORS sCible = Milieu(sCible, nPos) SINON sCible = "/"
		FIN
		// Tolère une barre finale : /mcp/ = /mcp
		SI Taille(sCible) > 1 _ET_ Droite(sCible, 1) = "/" ALORS sCible = Gauche(sCible, Taille(sCible) - 1)
		stRequête.sChemin = sCible
	SINON
		nPos = Position(sLigne, ":")
		SI nPos > 0 ALORS
			stRequête.taEntêtes[Minuscule(GardeRogne(Gauche(sLigne, nPos - 1)))] = GardeRogne(Milieu(sLigne, nPos + 1))
		FIN
	FIN
FIN

SI nLigne = 0 ALORS RENVOYER (400, "Requête vide.")
SI Position(HttpEntête(stRequête, "transfer-encoding"), "chunked") > 0 ALORS RENVOYER (411, "Transfer-Encoding chunked non pris en charge : envoyer Content-Length.")
RENVOYER (0, "")


// -----------------------------------------------------------------------------
// PROCÉDURE HttpLitCorps
// Complète stRequête.bufCorps jusqu'à nLongueur octets.
// -----------------------------------------------------------------------------
PROCÉDURE HttpLitCorps(LOCAL sCanal est une chaîne, stRequête est un STHttpRequête, LOCAL nLongueur est un entier) : booléen

bufMorceau est un Buffer
TANTQUE Taille(stRequête.bufCorps) < nLongueur
	bufMorceau = SocketLit(sCanal, Vrai, gnHttpDélaiLectureCs)
	SI Taille(bufMorceau) = 0 ALORS RENVOYER Faux
	stRequête.bufCorps += bufMorceau
FIN
SI Taille(stRequête.bufCorps) > nLongueur ALORS stRequête.bufCorps = Gauche(stRequête.bufCorps, nLongueur)
RENVOYER Vrai


// -----------------------------------------------------------------------------
// PROCÉDURE HttpEntête
// Valeur d'un en-tête (nom en minuscules), "" s'il est absent.
// -----------------------------------------------------------------------------
PROCÉDURE HttpEntête(stRequête est un STHttpRequête, LOCAL sNom est une chaîne) : chaîne

SI stRequête.taEntêtes[sNom]..Existe ALORS RENVOYER stRequête.taEntêtes[sNom]
RENVOYER ""


// =============================================================================
// Écriture
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE HttpEnvoieRéponse
// sCorps = "" -> réponse sans corps (cas du 202 des notifications).
// sEntêtesSupp : lignes "Nom: valeur" terminées chacune par RC.
// -----------------------------------------------------------------------------
PROCÉDURE HttpEnvoieRéponse(LOCAL sCanal est une chaîne, LOCAL nCode est un entier, LOCAL sCorps est une chaîne = "", LOCAL sEntêtesSupp est une chaîne = "")

bufCorps est un Buffer
SI sCorps <> "" ALORS bufCorps = ChaîneVersUTF8(sCorps)

sEntête est une chaîne = "HTTP/1.1 " + nCode + " " + HttpLibelléStatut(nCode) + RC
SI sCorps <> "" ALORS sEntête += "Content-Type: application/json; charset=utf-8" + RC
sEntête += "Content-Length: " + Taille(bufCorps) + RC
sEntête += "Cache-Control: no-store" + RC
sEntête += "X-Content-Type-Options: nosniff" + RC
sEntête += "Connection: close" + RC
sEntête += sEntêtesSupp
sEntête += RC

bufRéponse est un Buffer = ChaîneVersUTF8(sEntête)
bufRéponse += bufCorps
SI PAS SocketEcrit(sCanal, bufRéponse) ALORS
	JournalEcrit(JOURNAL_AVERT, "HTTP", "Écriture de la réponse " + nCode + " impossible : " + ErreurInfo(errMessage))
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE HttpEnvoieErreur
// Erreur de niveau HTTP : petit corps JSON {"error": "..."} sans détail interne.
// -----------------------------------------------------------------------------
PROCÉDURE HttpEnvoieErreur(LOCAL sCanal est une chaîne, LOCAL nCode est un entier, LOCAL sMessage est une chaîne, LOCAL sEntêtesSupp est une chaîne = "")

vErreur est un Variant
vErreur.error	= sMessage
vErreur.statut	= nCode
HttpEnvoieRéponse(sCanal, nCode, JsonSérialise(vErreur), sEntêtesSupp)


// -----------------------------------------------------------------------------
// PROCÉDURE HttpLibelléStatut
// -----------------------------------------------------------------------------
PROCÉDURE HttpLibelléStatut(LOCAL nCode est un entier) : chaîne

SELON nCode
	CAS 200 : RENVOYER "OK"
	CAS 202 : RENVOYER "Accepted"
	CAS 400 : RENVOYER "Bad Request"
	CAS 401 : RENVOYER "Unauthorized"
	CAS 403 : RENVOYER "Forbidden"
	CAS 404 : RENVOYER "Not Found"
	CAS 405 : RENVOYER "Method Not Allowed"
	CAS 411 : RENVOYER "Length Required"
	CAS 413 : RENVOYER "Payload Too Large"
	CAS 431 : RENVOYER "Request Header Fields Too Large"
	CAS 500 : RENVOYER "Internal Server Error"
	AUTRE CAS : RENVOYER "Status"
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE ChaînesÉgalesTempsConstant
// Comparaison dont la durée ne dépend pas de la position de la première
// différence (évite de deviner le jeton caractère par caractère).
// -----------------------------------------------------------------------------
PROCÉDURE ChaînesÉgalesTempsConstant(LOCAL sA est une chaîne, LOCAL sB est une chaîne) : booléen

nTailleA	est un entier = Taille(sA)
nTailleB	est un entier = Taille(sB)
nDiff		est un entier = OUExclusifBinaire(nTailleA, nTailleB)
nMax		est un entier = Max(nTailleA, nTailleB)
nCarA		est un entier
nCarB		est un entier

POUR i = 1 _À_ nMax
	nCarA = 0
	nCarB = 0
	SI i <= nTailleA ALORS nCarA = Asc(sA[i])
	SI i <= nTailleB ALORS nCarB = Asc(sB[i])
	nDiff = OUBinaire(nDiff, OUExclusifBinaire(nCarA, nCarB))
FIN
RENVOYER nDiff = 0
