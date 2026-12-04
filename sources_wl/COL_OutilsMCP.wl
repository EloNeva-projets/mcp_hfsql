// =============================================================================
// Élément WinDev : collection de procédures globales COL_OutilsMCP
// Rôle           : descripteurs des outils MCP (tools/list), contrôle des
//                  arguments et routage de tools/call vers COL_HFSQL.
// =============================================================================


// -----------------------------------------------------------------------------
// [Déclarations globales de COL_OutilsMCP]
// -----------------------------------------------------------------------------
CONSTANTE
	OUTIL_LISTER_BASES		= "hfsql_lister_bases"
	OUTIL_LISTER_TABLES		= "hfsql_lister_tables"
	OUTIL_DECRIRE_TABLE		= "hfsql_decrire_table"
	OUTIL_REQUETE_LECTURE	= "hfsql_requete_lecture"
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE OutilsListe
// Résultat de tools/list.
// -----------------------------------------------------------------------------
PROCÉDURE OutilsListe() : Variant

tabOutils		est un tableau de chaînes	// descripteurs déjà sérialisés en JSON
sDescription	est une chaîne
vSchéma			est un Variant

// Propriété base, commune aux outils qui lisent une base : ses valeurs possibles
// sont celles de la configuration (enum)
tabBases est un tableau de chaînes = ConfigBases()
vPropBase est un Variant
vPropBase.type			= "string"
vPropBase.description	= "Base HFSQL à utiliser, parmi celles renvoyées par hfsql_lister_bases (défaut : " + ConfigBaseDéfaut() + ")."
vPropBase["enum"]		= JsonTableauChaînes(tabBases)

// --- hfsql_lister_bases
sDescription	= "Renvoie les bases HFSQL exposées par ce serveur (nom, description, base par défaut). Le nom sert d'argument 'base' aux autres outils."
vSchéma			= OutilSchéma(JSON_OBJET_VIDE, JSON_TABLEAU_VIDE)
Ajoute(tabOutils, JsonSérialise(OutilDescripteur(OUTIL_LISTER_BASES, "Lister les bases HFSQL", sDescription, vSchéma)))

// --- hfsql_lister_tables
vPropsLister est un Variant
vPropsLister.base = vPropBase
sDescription	= "Renvoie la liste des tables d'une base HFSQL auxquelles ce serveur donne accès."
vSchéma			= OutilSchéma(vPropsLister, JSON_TABLEAU_VIDE)
Ajoute(tabOutils, JsonSérialise(OutilDescripteur(OUTIL_LISTER_TABLES, "Lister les tables HFSQL", sDescription, vSchéma)))

// --- hfsql_decrire_table
vPropTable est un Variant
vPropTable.type			= "string"
vPropTable.description	= "Nom de la table à décrire (tel que renvoyé par hfsql_lister_tables)."
vPropsDécrire est un Variant
vPropsDécrire.base	= vPropBase
vPropsDécrire.table	= vPropTable
tabRequisDécrire est un tableau de chaînes = ["table"]
sDescription	= "Renvoie le schéma d'une table : nom exact, nombre de colonnes et, pour chaque rubrique, son nom, son type, sa taille et son libellé."
vSchéma			= OutilSchéma(vPropsDécrire, JsonTableauChaînes(tabRequisDécrire))
Ajoute(tabOutils, JsonSérialise(OutilDescripteur(OUTIL_DECRIRE_TABLE, "Décrire une table HFSQL", sDescription, vSchéma)))

// --- hfsql_requete_lecture
vPropSQL est un Variant
vPropSQL.type			= "string"
vPropSQL.description	= "Requête SQL HFSQL en lecture seule : une seule instruction SELECT, sans commentaire. Nommer les expressions calculées avec AS."
vPropLimite est un Variant
vPropLimite.type		= "integer"
vPropLimite.description	= "Nombre maximal de lignes renvoyées (défaut " + gnLimiteDéfaut + ", maximum " + gnLimiteMax + ")."
vPropLimite.minimum		= 1
vPropLimite.maximum		= gnLimiteMax
vPropLimite["default"]	= gnLimiteDéfaut
vPropsRequête est un Variant
vPropsRequête.base		= vPropBase
vPropsRequête.sql		= vPropSQL
vPropsRequête.limite	= vPropLimite
tabRequisRequête est un tableau de chaînes = ["sql"]
sDescription	= "Exécute une requête SELECT en lecture seule et renvoie les lignes en JSON, avec le nombre de lignes et l'indicateur tronque (vrai si d'autres lignes existaient au-delà de la limite). Les textes longs sont tronqués, les binaires (images) remplacés par <binaire N octets>, les rubriques JSON renvoyées en texte complet (catégorie json)."
vSchéma			= OutilSchéma(vPropsRequête, JsonTableauChaînes(tabRequisRequête))
Ajoute(tabOutils, JsonSérialise(OutilDescripteur(OUTIL_REQUETE_LECTURE, "Exécuter un SELECT HFSQL", sDescription, vSchéma)))

vRésultat est un Variant
vRésultat.tools = JsonTableauJson(tabOutils)
RENVOYER vRésultat


// -----------------------------------------------------------------------------
// PROCÉDURE OutilDescripteur
// -----------------------------------------------------------------------------
PROCÉDURE OutilDescripteur(LOCAL sNom est une chaîne, LOCAL sTitre est une chaîne, LOCAL sDescription est une chaîne, vSchéma est un Variant) : Variant

vAnnotations est un Variant
vAnnotations.title				= sTitre
vAnnotations.readOnlyHint		= Vrai
vAnnotations.destructiveHint	= Faux
vAnnotations.idempotentHint		= Vrai
vAnnotations.openWorldHint		= Faux

vOutil est un Variant
vOutil.name			= sNom
vOutil.title		= sTitre
vOutil.description	= sDescription
vOutil.inputSchema	= vSchéma
vOutil.annotations	= vAnnotations
RENVOYER vOutil


// -----------------------------------------------------------------------------
// PROCÉDURE OutilSchéma
// JSON Schema d'entrée : objet sans propriétés supplémentaires.
// -----------------------------------------------------------------------------
PROCÉDURE OutilSchéma(vPropriétés est un Variant, vRequis est un Variant) : Variant

vSchéma est un Variant
vSchéma.type					= "object"
vSchéma.properties				= vPropriétés
vSchéma.required				= vRequis
vSchéma.additionalProperties	= Faux
RENVOYER vSchéma


// -----------------------------------------------------------------------------
// PROCÉDURE OutilsAppelle
// Traitement de tools/call. Renvoie (appel valide, résultat MCP en texte JSON,
// message). Appel invalide (outil inconnu, name absent) -> erreur JSON-RPC
// -32602. Arguments invalides ou échec d'exécution -> résultat avec
// isError = vrai, pour que l'agent puisse corriger son appel.
// NB : un retour multiple WLangage n'accepte pas de Variant (erreur 1021
// « ... ne peut pas être converti vers le type 'variant' ») : les objets
// circulent donc en texte JSON dans les retours multiples.
// -----------------------------------------------------------------------------
PROCÉDURE OutilsAppelle(vParams est un Variant) : (booléen, chaîne, chaîne)

SI PAS JsonEstChaîne(JsonMembre(vParams, "name")) ALORS RENVOYER (Faux, "", "Invalid params: name est obligatoire")
sNom est une chaîne = JsonMembre(vParams, "name")
vArguments est un Variant = JsonMembre(vParams, "arguments")

SI sNom <> OUTIL_LISTER_BASES _ET_ sNom <> OUTIL_LISTER_TABLES _ET_ sNom <> OUTIL_DECRIRE_TABLE _ET_ sNom <> OUTIL_REQUETE_LECTURE ALORS
	RENVOYER (Faux, "", "Invalid params: outil inconnu : " + sNom)
FIN

sRésultat	est une chaîne
bOk			est un booléen
sObjet		est une chaîne		// objet résultat de l'outil, en texte JSON
sMessage	est une chaîne
dhDébut		est une DateHeure = DateHeureSys()
sIncident	est une chaîne
sBase		est une chaîne		// base résolue (outils qui lisent une base)
sErreurBase	est une chaîne
sContexte	est une chaîne = sNom

SI sNom <> OUTIL_LISTER_BASES ALORS
	(sBase, sErreurBase) = OutilBase(vArguments)
	sContexte = sNom + " [" + sBase + "]"
FIN

QUAND EXCEPTION DANS
	SI sErreurBase <> "" ALORS
		(bOk, sObjet, sMessage) = (Faux, "", sErreurBase)
	SINON
		SELON sNom
			CAS OUTIL_LISTER_BASES
				(bOk, sObjet, sMessage) = HFSQLListerBases()

			CAS OUTIL_LISTER_TABLES
				(bOk, sObjet, sMessage) = HFSQLListerTables(sBase)

			CAS OUTIL_DECRIRE_TABLE
				SI PAS JsonEstChaîne(JsonMembre(vArguments, "table")) _OU_ GardeRogne(JsonMembre(vArguments, "table")) = "" ALORS
					(bOk, sObjet, sMessage) = (Faux, "", "Argument 'table' obligatoire (chaîne non vide).")
				SINON
					(bOk, sObjet, sMessage) = HFSQLDécrireTable(sBase, GardeRogne(JsonMembre(vArguments, "table")))
				FIN

			CAS OUTIL_REQUETE_LECTURE
				(bOk, sObjet, sMessage) = OutilRequêteLecture(sBase, vArguments)
		FIN
	FIN
FAIRE
	sIncident = JournalIncident("tools/call " + sContexte, ExceptionInfo(errComplet))
	(bOk, sObjet, sMessage) = (Faux, "", "Erreur interne du serveur (incident " + sIncident + ").")
FIN

duDurée est une Durée = DateHeureSys() - dhDébut
SI bOk ALORS
	JournalEcrit(JOURNAL_INFO, "Outil", sContexte + " : succès en " + duDurée..EnMillisecondes + " ms")
SINON
	JournalEcrit(JOURNAL_INFO, "Outil", sContexte + " : échec en " + duDurée..EnMillisecondes + " ms (" + sMessage + ")")
FIN

SI bOk ALORS
	sRésultat = OutilRésultatSuccès(sObjet)
SINON
	sRésultat = OutilRésultatErreur(sMessage)
FIN
RENVOYER (Vrai, sRésultat, "")


// -----------------------------------------------------------------------------
// PROCÉDURE OutilBase
// Argument facultatif 'base' -> (nom de base configuré, message d'erreur).
// Absent ou null : base par défaut. Base non exposée : erreur pour l'agent.
// -----------------------------------------------------------------------------
PROCÉDURE OutilBase(vArguments est un Variant) : (chaîne, chaîne)

SI PAS JsonExiste(vArguments, "base") ALORS RENVOYER (ConfigBaseDéfaut(), "")
SI JsonMembre(vArguments, "base") = Null ALORS RENVOYER (ConfigBaseDéfaut(), "")
SI PAS JsonEstChaîne(JsonMembre(vArguments, "base")) ALORS RENVOYER ("", "Argument 'base' invalide : une chaîne est attendue.")

sDemandée	est une chaîne = JsonMembre(vArguments, "base")
sBase		est une chaîne = ConfigBaseRésout(sDemandée)
SI sBase = "" ALORS
	RENVOYER ("", "Base inconnue ou non exposée : " + Gauche(sDemandée, 100) + ". Utiliser hfsql_lister_bases pour connaître les bases disponibles.")
FIN
RENVOYER (sBase, "")


// -----------------------------------------------------------------------------
// PROCÉDURE OutilRequêteLecture
// Contrôle des arguments de hfsql_requete_lecture puis exécution.
// -----------------------------------------------------------------------------
PROCÉDURE OutilRequêteLecture(LOCAL sBase est une chaîne, vArguments est un Variant) : (booléen, chaîne, chaîne)

SI PAS JsonEstChaîne(JsonMembre(vArguments, "sql")) ALORS RENVOYER (Faux, "", "Argument 'sql' obligatoire (chaîne).")
sSQL est une chaîne = JsonMembre(vArguments, "sql")

nLimite est un entier = gnLimiteDéfaut
bEntier est un booléen
SI JsonExiste(vArguments, "limite") _ET_ JsonMembre(vArguments, "limite") <> Null ALORS
	(bEntier, nLimite) = JsonEntier(JsonMembre(vArguments, "limite"))
	SI PAS bEntier ALORS RENVOYER (Faux, "", "Argument 'limite' invalide : un entier entre 1 et " + gnLimiteMax + " est attendu.")
FIN
// Bornage (CDC : défaut 50, maximum 100)
SI nLimite < 1 ALORS nLimite = 1
SI nLimite > gnLimiteMax ALORS nLimite = gnLimiteMax

RENVOYER HFSQLRequêteLecture(sBase, sSQL, nLimite)


// -----------------------------------------------------------------------------
// PROCÉDURE OutilRésultatSuccès
// Résultat MCP, en texte JSON : l'objet en texte (content) et le même objet
// (structuredContent). sObjet est le texte JSON de l'objet renvoyé par l'outil.
// -----------------------------------------------------------------------------
PROCÉDURE OutilRésultatSuccès(LOCAL sObjet est une chaîne) : chaîne

vTexte est un Variant
vTexte.type	= "text"
vTexte.text	= sObjet
tabContenu est un tableau de chaînes
Ajoute(tabContenu, JsonSérialise(vTexte))

vRésultat est un Variant
vRésultat.content			= JsonTableauJson(tabContenu)
vRésultat.structuredContent	= JSON_BRUT + sObjet
vRésultat.isError			= Faux
RENVOYER JsonSérialise(vRésultat)


// -----------------------------------------------------------------------------
// PROCÉDURE OutilRésultatErreur
// Résultat MCP d'échec (isError = vrai), en texte JSON.
// -----------------------------------------------------------------------------
PROCÉDURE OutilRésultatErreur(LOCAL sMessage est une chaîne) : chaîne

vTexte est un Variant
vTexte.type	= "text"
vTexte.text	= sMessage
tabContenu est un tableau de chaînes
Ajoute(tabContenu, JsonSérialise(vTexte))

vRésultat est un Variant
vRésultat.content	= JsonTableauJson(tabContenu)
vRésultat.isError	= Vrai
RENVOYER JsonSérialise(vRésultat)
