// =============================================================================
// Élément WinDev : collection de procédures globales COL_JsonRpc
// Rôle           : moteur JSON-RPC 2.0 et méthodes MCP (initialize, ping,
//                  tools/list, tools/call, notifications). Indépendant du HTTP :
//                  TraiteMessage() reçoit le corps et renvoie (code HTTP, corps).
//                  Contient aussi les utilitaires JSON (JSONVersVariant /
//                  VariantVersJSON).
// =============================================================================


// -----------------------------------------------------------------------------
// [Déclarations globales de COL_JsonRpc]
// -----------------------------------------------------------------------------
CONSTANTE
	JSONRPC_PARSE_ERROR			= -32700
	JSONRPC_INVALID_REQUEST		= -32600
	JSONRPC_METHOD_NOT_FOUND	= -32601
	JSONRPC_INVALID_PARAMS		= -32602
	JSONRPC_INTERNAL_ERROR		= -32603

	// Marqueurs remplacés après sérialisation : garantissent {} et [] quelle que
	// soit la façon dont VariantVersJSON traite un objet ou un tableau vide.
	JSON_OBJET_VIDE		= "__MCP_OBJET_VIDE__"
	JSON_TABLEAU_VIDE	= "__MCP_TABLEAU_VIDE__"
	// Préfixe d'une chaîne qui porte un texte JSON brut (tableaux), voir JsonSérialise
	JSON_BRUT			= "__MCP_JSON_BRUT__"
FIN


// =============================================================================
// Moteur JSON-RPC
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE TraiteMessage
// Corps JSON reçu -> (code HTTP, corps JSON de la réponse).
//   200 + réponse JSON-RPC pour une requête (avec id)
//   202 + corps vide pour une notification ou une réponse du client
// -----------------------------------------------------------------------------
PROCÉDURE TraiteMessage(LOCAL sCorps est une chaîne) : (entier, chaîne)

sCorps = GardeRogne(sCorps)
SI sCorps = "" ALORS RENVOYER (200, JsonRpcErreurTexte(Null, JSONRPC_PARSE_ERROR, "Parse error: corps vide"))
SI Gauche(sCorps, 1) = "[" ALORS
	RENVOYER (200, JsonRpcErreurTexte(Null, JSONRPC_INVALID_REQUEST, "Invalid Request: les lots JSON-RPC ne sont pas pris en charge"))
FIN
SI Gauche(sCorps, 1) <> "{" ALORS RENVOYER (200, JsonRpcErreurTexte(Null, JSONRPC_PARSE_ERROR, "Parse error: un objet JSON est attendu"))

vMessage	est un Variant
bLu			est un booléen = Vrai
QUAND EXCEPTION DANS
	vMessage = JSONVersVariant(sCorps)
FAIRE
	bLu = Faux
FIN
SI PAS bLu ALORS RENVOYER (200, JsonRpcErreurTexte(Null, JSONRPC_PARSE_ERROR, "Parse error: JSON invalide"))

bAvecId	est un booléen = JsonExiste(vMessage, "id")
vId		est un Variant = JsonMembre(vMessage, "id")

// Message de réponse envoyé par le client (result / error sans method) : accusé
SI PAS JsonExiste(vMessage, "method") ALORS
	SI JsonExiste(vMessage, "result") OU JsonExiste(vMessage, "error") ALORS RENVOYER (202, "")
	RENVOYER (200, JsonRpcErreurTexte(vId, JSONRPC_INVALID_REQUEST, "Invalid Request: membre method absent"))
FIN

bValide est un booléen = JsonEstChaîne(JsonMembre(vMessage, "jsonrpc")) _ET_ JsonMembre(vMessage, "jsonrpc") = "2.0" _ET_ JsonEstChaîne(JsonMembre(vMessage, "method"))
SI PAS bValide ALORS
	SI PAS bAvecId ALORS RENVOYER (202, "")
	RENVOYER (200, JsonRpcErreurTexte(vId, JSONRPC_INVALID_REQUEST, "Invalid Request: jsonrpc doit valoir 2.0 et method doit être une chaîne"))
FIN

sMéthode est une chaîne = JsonMembre(vMessage, "method")

// Notification : aucune réponse JSON-RPC
SI PAS bAvecId ALORS
	JournalEcrit(JOURNAL_DEBUG, "JSON-RPC", "Notification reçue : " + sMéthode)
	RENVOYER (202, "")
FIN

vParams		est un Variant = JsonMembre(vMessage, "params")
vRésultat	est un Variant
nCodeErreur	est un entier = 0
sMsgErreur	est une chaîne
bAppelValide	est un booléen
sRésultatJSON	est une chaîne
sIncident	est une chaîne

QUAND EXCEPTION DANS
	SELON sMéthode
		CAS "initialize"
			vRésultat = McpInitialize(vParams)

		CAS "ping"
			vRésultat = JSON_OBJET_VIDE

		CAS "tools/list"
			vRésultat = OutilsListe()

		CAS "tools/call"
			// Résultat reçu en texte JSON (pas de Variant dans un retour multiple)
			(bAppelValide, sRésultatJSON, sMsgErreur) = OutilsAppelle(vParams)
			SI bAppelValide ALORS
				vRésultat = JSON_BRUT + sRésultatJSON
			SINON
				nCodeErreur = JSONRPC_INVALID_PARAMS
			FIN

		AUTRE CAS
			nCodeErreur = JSONRPC_METHOD_NOT_FOUND
			sMsgErreur = "Method not found: " + sMéthode
	FIN
FAIRE
	sIncident = JournalIncident("JSON-RPC " + sMéthode, ExceptionInfo(errComplet))
	nCodeErreur = JSONRPC_INTERNAL_ERROR
	sMsgErreur = "Internal error (incident " + sIncident + ")"
FIN

SI nCodeErreur <> 0 ALORS RENVOYER (200, JsonRpcErreurTexte(vId, nCodeErreur, sMsgErreur))
RENVOYER (200, JsonRpcRésultatTexte(vId, vRésultat))


// -----------------------------------------------------------------------------
// PROCÉDURE McpInitialize
// Négociation de version : celle du client si elle est acceptée, sinon la
// version préférée du serveur (le client décide alors s'il continue).
// -----------------------------------------------------------------------------
PROCÉDURE McpInitialize(vParams est un Variant) : Variant

sVersionClient est une chaîne
SI JsonEstChaîne(JsonMembre(vParams, "protocolVersion")) ALORS sVersionClient = JsonMembre(vParams, "protocolVersion")

sVersion est une chaîne = gtabVersionsProtocole[1]
SI sVersionClient <> "" _ET_ TableauCherche(gtabVersionsProtocole, tcLinéaire, sVersionClient) > 0 ALORS sVersion = sVersionClient

sClient est une chaîne = "inconnu"
vInfoClient est un Variant = JsonMembre(vParams, "clientInfo")
SI JsonEstChaîne(JsonMembre(vInfoClient, "name")) ALORS sClient = JsonMembre(vInfoClient, "name")
JournalEcrit(JOURNAL_INFO, "MCP", "initialize : client " + sClient + ", version demandée " + sVersionClient + ", version retenue " + sVersion)

vOutils est un Variant
vOutils.listChanged = Faux

vCapacités est un Variant
vCapacités.tools = vOutils

vServeur est un Variant
vServeur.name		= MCP_NOM_SERVEUR
vServeur.title		= MCP_TITRE_SERVEUR
vServeur.version	= MCP_VERSION_SERVEUR

vRésultat est un Variant
vRésultat.protocolVersion	= sVersion
vRésultat.capabilities		= vCapacités
vRésultat.serverInfo		= vServeur
vRésultat.instructions		= "Accès en lecture seule à une ou plusieurs bases HFSQL. hfsql_lister_bases donne les bases disponibles ; les autres outils acceptent un argument 'base' (base par défaut : " + ConfigBaseDéfaut() + "). Commencer par hfsql_lister_tables, puis hfsql_decrire_table pour connaître les colonnes, puis hfsql_requete_lecture (SELECT uniquement, " + gnLimiteMax + " lignes au maximum, une seule base par requête). Nommer les expressions calculées avec AS."
RENVOYER vRésultat


// -----------------------------------------------------------------------------
// PROCÉDURE JsonRpcRésultatTexte
// -----------------------------------------------------------------------------
PROCÉDURE JsonRpcRésultatTexte(vId est un Variant, vRésultat est un Variant) : chaîne

vRéponse est un Variant
vRéponse.jsonrpc	= "2.0"
vRéponse.id			= vId
vRéponse.result		= vRésultat
RENVOYER JsonSérialise(vRéponse)


// -----------------------------------------------------------------------------
// PROCÉDURE JsonRpcErreurTexte
// -----------------------------------------------------------------------------
PROCÉDURE JsonRpcErreurTexte(vId est un Variant, LOCAL nCode est un entier, LOCAL sMessage est une chaîne) : chaîne

vErreur est un Variant
vErreur.code	= nCode
vErreur.message	= sMessage

vRéponse est un Variant
vRéponse.jsonrpc	= "2.0"
vRéponse.id			= vId
vRéponse.error		= vErreur
RENVOYER JsonSérialise(vRéponse)


// =============================================================================
// Utilitaires JSON
// Points uniques d'accès aux Variant issus de JSONVersVariant : si une syntaxe
// diffère dans votre version de WinDev, c'est ici qu'il faut l'adapter.
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE JsonExiste
// Vrai si l'objet JSON v possède le membre sNom (sensible à la casse côté JSON).
// -----------------------------------------------------------------------------
PROCÉDURE JsonExiste(v est un Variant, LOCAL sNom est une chaîne) : booléen

bExiste est un booléen = Faux
SI v = Null ALORS RENVOYER Faux
QUAND EXCEPTION DANS
	bExiste = v[sNom]..Existe
FAIRE
	bExiste = Faux
FIN
RENVOYER bExiste


// -----------------------------------------------------------------------------
// PROCÉDURE JsonMembre
// Valeur du membre sNom, ou Null s'il est absent.
// -----------------------------------------------------------------------------
PROCÉDURE JsonMembre(v est un Variant, LOCAL sNom est une chaîne) : Variant

SI PAS JsonExiste(v, sNom) ALORS RENVOYER Null
RENVOYER v[sNom]


// -----------------------------------------------------------------------------
// PROCÉDURE JsonEstChaîne
// -----------------------------------------------------------------------------
PROCÉDURE JsonEstChaîne(v est un Variant) : booléen

SI v = Null ALORS RENVOYER Faux

// 1. Types connus (TypeCatégorie, COL_HFSQL). TypeVar(v) renverrait wlVariant
//    (31) : c'est ..Type qui donne le type de la valeur contenue.
sCatégorie est une chaîne = TypeCatégorie(v..Type)
SI sCatégorie = "texte" ALORS RENVOYER Vrai
SI sCatégorie <> "autre" ALORS RENVOYER Faux		// nombre, booléen, date...

// 2. JSONVersVariant peut produire un type de chaîne absent des constantes
//    testées : on se fie alors à la sérialisation JSON de la valeur.
sJSON est une chaîne = GardeRogne(VariantVersJSON(v))
SI Gauche(sJSON, 1) = Caract(34) ALORS RENVOYER Vrai
SI sJSON = "" _OU_ Gauche(sJSON, 1) = "{" _OU_ Gauche(sJSON, 1) = "[" ALORS RENVOYER Faux
SI sJSON = "null" _OU_ sJSON = "true" _OU_ sJSON = "false" ALORS RENVOYER Faux
RENVOYER PAS VérifieExpressionRégulière(sJSON, "-?[0-9][0-9.eE+-]*")


// -----------------------------------------------------------------------------
// PROCÉDURE JsonEntier
// Lit un entier JSON (nombre entier, ou chaîne de chiffres).
// Renvoie (Vrai, valeur) ou (Faux, 0) si la valeur n'est pas un entier.
// -----------------------------------------------------------------------------
PROCÉDURE JsonEntier(v est un Variant) : (booléen, entier)

SI v = Null ALORS RENVOYER (Faux, 0)
// ..Type : type de la valeur contenue (TypeVar(v) renverrait wlVariant)
SI v..Type = wlBooléen ALORS RENVOYER (Faux, 0)
sTexte est une chaîne = GardeRogne(v)
SI PAS VérifieExpressionRégulière(sTexte, "-?[0-9]{1,9}") ALORS RENVOYER (Faux, 0)
RENVOYER (Vrai, Val(sTexte))


// =============================================================================
// Tableaux JSON
// Un Variant ne transporte pas de tableau WLangage de façon fiable (un Variant
// renvoyé par une procédure redevient « tableau (variant) », non convertible en
// Variant). Les tableaux sont donc écrits directement en texte JSON, puis placés
// dans le Variant sous la forme d'une chaîne marquée JSON_BRUT + texte JSON.
// JsonSérialise remplace ensuite chaque chaîne marquée par le JSON qu'elle porte.
// Sans état : thread-safe, et une même valeur peut être sérialisée plusieurs fois.
// =============================================================================

// -----------------------------------------------------------------------------
// PROCÉDURE JsonTableauChaînes
// Tableau de chaînes -> tableau JSON de chaînes (valeur à placer dans un Variant).
// -----------------------------------------------------------------------------
PROCÉDURE JsonTableauChaînes(tabValeurs est un tableau de chaînes) : chaîne

sJSON est une chaîne
POUR TOUT sValeur DE tabValeurs
	sJSON += [","] + JsonTexte(sValeur)
FIN
RENVOYER JSON_BRUT + "[" + sJSON + "]"


// -----------------------------------------------------------------------------
// PROCÉDURE JsonTableauJson
// Tableau de textes JSON (déjà sérialisés, par exemple par JsonSérialise) ->
// tableau JSON (valeur à placer dans un Variant).
// -----------------------------------------------------------------------------
PROCÉDURE JsonTableauJson(tabJSON est un tableau de chaînes) : chaîne

sJSON est une chaîne
POUR TOUT sElément DE tabJSON
	sJSON += [","] + sElément
FIN
RENVOYER JSON_BRUT + "[" + sJSON + "]"


// -----------------------------------------------------------------------------
// PROCÉDURE JsonTexte
// Chaîne WLangage -> littéral de chaîne JSON (guillemets compris).
// Les caractères non ASCII sont laissés tels quels (le corps HTTP est en UTF-8).
// -----------------------------------------------------------------------------
PROCÉDURE JsonTexte(LOCAL sValeur est une chaîne) : chaîne

sRésultat	est une chaîne
c			est une chaîne
nCode		est un entier
POUR i = 1 _À_ Taille(sValeur)
	c = sValeur[i]
	nCode = Asc(c)
	SI c = Caract(34) ALORS
		sRésultat += Caract(92) + Caract(34)
	SINON SI c = Caract(92) ALORS
		sRésultat += Caract(92) + Caract(92)
	SINON SI nCode = 10 ALORS
		sRésultat += Caract(92) + "n"
	SINON SI nCode = 13 ALORS
		sRésultat += Caract(92) + "r"
	SINON SI nCode = 9 ALORS
		sRésultat += Caract(92) + "t"
	SINON SI nCode < 32 ALORS
		sRésultat += Caract(92) + "u" + NumériqueVersChaîne(nCode, "04x")
	SINON
		sRésultat += c
	FIN
FIN
RENVOYER Caract(34) + sRésultat + Caract(34)


// -----------------------------------------------------------------------------
// PROCÉDURE JsonSérialise
// VariantVersJSON, puis remplacement :
//   - des marqueurs d'objet et de tableau vides par {} et [] ;
//   - de chaque chaîne marquée JSON_BRUT par le texte JSON qu'elle porte.
// -----------------------------------------------------------------------------
PROCÉDURE JsonSérialise(v est un Variant) : chaîne

sJSON est une chaîne = VariantVersJSON(v)
sJSON = Remplace(sJSON, Caract(34) + JSON_OBJET_VIDE + Caract(34), "{}")
sJSON = Remplace(sJSON, Caract(34) + JSON_TABLEAU_VIDE + Caract(34), "[]")
RENVOYER JsonRésoutBruts(sJSON)


// -----------------------------------------------------------------------------
// PROCÉDURE JsonRésoutBruts
// Remplace chaque littéral "JSON_BRUT…" par son contenu désechappé.
// VariantVersJSON a échappé le texte JSON porté (\" \\ \/ \n \r \t \b \f) :
// ces séquences sont décodées. Les séquences \uXXXX sont conservées telles
// quelles : dans un texte JSON valide, elles ne peuvent provenir que de
// caractères situés dans des chaînes, où \uXXXX garde le même sens.
// -----------------------------------------------------------------------------
PROCÉDURE JsonRésoutBruts(LOCAL sJSON est une chaîne) : chaîne

sMarque		est une chaîne = Caract(34) + JSON_BRUT
nDébut		est un entier = Position(sJSON, sMarque)
nTaille		est un entier
i			est un entier
c			est une chaîne
c2			est une chaîne
sBrut		est une chaîne
bFermée		est un booléen

TANTQUE nDébut > 0
	sBrut	= ""
	bFermée	= Faux
	nTaille	= Taille(sJSON)
	i		= nDébut + Taille(sMarque)
	TANTQUE i <= nTaille
		c = sJSON[i]
		SI c = Caract(34) ALORS
			bFermée = Vrai
			SORTIR
		FIN
		SI c = Caract(92) _ET_ i < nTaille ALORS
			c2 = sJSON[i + 1]
			SI c2 = Caract(34) _OU_ c2 = Caract(92) _OU_ c2 = "/" ALORS
				sBrut += c2
			SINON SI c2 = "n" ALORS
				sBrut += Caract(10)
			SINON SI c2 = "r" ALORS
				sBrut += Caract(13)
			SINON SI c2 = "t" ALORS
				sBrut += TAB
			SINON SI c2 = "b" ALORS
				sBrut += Caract(8)
			SINON SI c2 = "f" ALORS
				sBrut += Caract(12)
			SINON
				sBrut += Caract(92) + c2		// \uXXXX conservé
			FIN
			i += 2
			CONTINUER
		FIN
		sBrut += c
		i++
	FIN
	SI PAS bFermée ALORS SORTIR		// marqueur mal formé : on laisse le texte tel quel
	sJSON	= Gauche(sJSON, nDébut - 1) + sBrut + Milieu(sJSON, i + 1)
	nDébut	= Position(sJSON, sMarque, nDébut + Taille(sBrut))
FIN
RENVOYER sJSON
