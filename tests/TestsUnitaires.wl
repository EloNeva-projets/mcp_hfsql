// =============================================================================
// Élément WinDev : collection de procédures globales COL_Tests
// Rôle           : tests unitaires sans base ni réseau (garde SQL, utilitaires
//                  JSON, moteur JSON-RPC). Lancés par le bouton « Tests
//                  unitaires » de FEN_Supervision. Les tests HTTP et HFSQL de
//                  bout en bout sont dans tests\Test-McpServeur.ps1.
// =============================================================================


// -----------------------------------------------------------------------------
// [Déclarations globales de COL_Tests]
// -----------------------------------------------------------------------------
gsTestsRapport	est une chaîne
gnTestsOk		est un entier
gnTestsKo		est un entier


// -----------------------------------------------------------------------------
// PROCÉDURE TestsUnitairesExécute
// Renvoie le rapport (une ligne par cas, puis le bilan).
// -----------------------------------------------------------------------------
PROCÉDURE TestsUnitairesExécute() : chaîne

gsTestsRapport	= ""
gnTestsOk		= 0
gnTestsKo		= 0

SI gtabVersionsProtocole..Occurrence = 0 ALORS Ajoute(gtabVersionsProtocole, "2025-06-18")

TestsGardeSQL()
TestsJson()
TestsJsonRpc()
TestsDivers()

gsTestsRapport += [RC] + ChaîneConstruit("Bilan : %1 OK, %2 KO", gnTestsOk, gnTestsKo)
JournalEcrit(JOURNAL_INFO, "Tests", ChaîneConstruit("Tests unitaires : %1 OK, %2 KO", gnTestsOk, gnTestsKo))
RENVOYER gsTestsRapport


// -----------------------------------------------------------------------------
// PROCÉDURE TestCas
// -----------------------------------------------------------------------------
PROCÉDURE TestCas(LOCAL sNom est une chaîne, LOCAL bCondition est un booléen, LOCAL sDétail est une chaîne = "")

SI bCondition ALORS
	gnTestsOk++
	gsTestsRapport += [RC] + "OK  " + sNom
SINON
	gnTestsKo++
	gsTestsRapport += [RC] + "KO  " + sNom
	SI sDétail <> "" ALORS gsTestsRapport += "  ->  " + sDétail
FIN


// -----------------------------------------------------------------------------
// PROCÉDURE TestGardeAccepte / TestGardeRejette
// -----------------------------------------------------------------------------
PROCÉDURE TestGardeAccepte(LOCAL sSQL est une chaîne, tabTables est un tableau de chaînes)

bValide	est un booléen
sMotif	est une chaîne
sNormal	est une chaîne
(bValide, sMotif, sNormal) = GardeSQLValide(sSQL, tabTables)
TestCas("Garde accepte : " + sSQL, bValide, sMotif)


PROCÉDURE TestGardeRejette(LOCAL sSQL est une chaîne, tabTables est un tableau de chaînes)

bValide	est un booléen
sMotif	est une chaîne
sNormal	est une chaîne
(bValide, sMotif, sNormal) = GardeSQLValide(sSQL, tabTables)
TestCas("Garde rejette : " + Remplace(sSQL, RC, " ") + "  [" + sMotif + "]", PAS bValide)


// -----------------------------------------------------------------------------
// PROCÉDURE TestsGardeSQL
// -----------------------------------------------------------------------------
PROCÉDURE TestsGardeSQL()

tabAucune	est un tableau de chaînes
tabClient	est un tableau de chaînes = ["MCP_TEST_CLIENT", "MCP_TEST_LIGNE"]

// --- Acceptées
TestGardeAccepte("SELECT * FROM MCP_TEST_CLIENT", tabAucune)
TestGardeAccepte("  select Nom, Ville from MCP_TEST_CLIENT where Ville = 'Paris'  ", tabAucune)
TestGardeAccepte("SELECT * FROM MCP_TEST_CLIENT;", tabAucune)
TestGardeAccepte("SELECT Nom FROM MCP_TEST_CLIENT WHERE Nom = 'DROP TABLE; -- x'", tabAucune)
TestGardeAccepte("SELECT Nom FROM MCP_TEST_CLIENT WHERE Nom = 'L''Hôpital'", tabAucune)
TestGardeAccepte("SELECT UPDATED_AT, DELETED_FLAG FROM T", tabAucune)
TestGardeAccepte("SELECT REPLACE(Nom, 'a', 'b') AS N FROM MCP_TEST_CLIENT", tabAucune)
TestGardeAccepte("SELECT c.Nom, l.Libelle FROM MCP_TEST_CLIENT c JOIN MCP_TEST_LIGNE l ON l.IDLigne = c.IDClient", tabClient)
TestGardeAccepte("SELECT * FROM MCP_TEST_CLIENT, MCP_TEST_LIGNE WHERE 1 = 1", tabClient)
TestGardeAccepte("SELECT * FROM (SELECT Nom FROM MCP_TEST_CLIENT) AS s", tabClient)

// --- Rejetées : écriture et structure
TestGardeRejette("INSERT INTO MCP_TEST_CLIENT (Nom) VALUES ('x')", tabAucune)
TestGardeRejette("UPDATE MCP_TEST_CLIENT SET Nom = 'x'", tabAucune)
TestGardeRejette("DELETE FROM MCP_TEST_CLIENT", tabAucune)
TestGardeRejette("DROP TABLE MCP_TEST_CLIENT", tabAucune)
TestGardeRejette("ALTER TABLE MCP_TEST_CLIENT ADD x INT", tabAucune)
TestGardeRejette("TRUNCATE TABLE MCP_TEST_CLIENT", tabAucune)
TestGardeRejette("CREATE TABLE X (A INT)", tabAucune)
TestGardeRejette("SELECT * INTO COPIE FROM MCP_TEST_CLIENT", tabAucune)
TestGardeRejette("select * from MCP_TEST_CLIENT where IDClient in (delete from X)", tabAucune)

// --- Rejetées : contournements
TestGardeRejette("SELECT 1; DROP TABLE MCP_TEST_CLIENT", tabAucune)
TestGardeRejette("SELECT * FROM MCP_TEST_CLIENT -- commentaire", tabAucune)
TestGardeRejette("SELECT /* x */ * FROM MCP_TEST_CLIENT", tabAucune)
TestGardeRejette("SELECT 'non terminé FROM MCP_TEST_CLIENT", tabAucune)
TestGardeRejette("WITH x AS (SELECT 1) SELECT * FROM x", tabAucune)
TestGardeRejette("", tabAucune)
TestGardeRejette("   ;  ", tabAucune)
TestGardeRejette("EXPLAIN SELECT * FROM MCP_TEST_CLIENT", tabAucune)

// --- Rejetées : tables non autorisées
TestGardeRejette("SELECT * FROM SECRET", tabClient)
TestGardeRejette("SELECT * FROM MCP_TEST_CLIENT, SECRET", tabClient)
TestGardeRejette("SELECT * FROM MCP_TEST_CLIENT c JOIN SECRET s ON s.ID = c.IDClient", tabClient)
TestGardeRejette("SELECT * FROM (SELECT * FROM SECRET) AS s", tabClient)

// --- Mots-clés hors littéraux
TestCas("GardeSQLContientMot LIMIT", GardeSQLContientMot("SELECT * FROM T LIMIT 5", "LIMIT"))
TestCas("GardeSQLContientMot ignore les littéraux", PAS GardeSQLContientMot("SELECT * FROM T WHERE a = 'LIMIT'", "LIMIT"))


// -----------------------------------------------------------------------------
// PROCÉDURE TestsJson
// Vérifie au départ le comportement de VariantVersJSON / JSONVersVariant :
// casse des noms de membres, booléens, null, objets et tableaux vides.
// -----------------------------------------------------------------------------
PROCÉDURE TestsJson()

v est un Variant
v.protocolVersion	= "2025-06-18"
v.isError			= Faux
v.vide				= JSON_OBJET_VIDE
v.liste				= JSON_TABLEAU_VIDE
v.rien				= Null
v.nombre			= 42
sJSON est une chaîne = JsonSérialise(v)

TestCas("JSON : casse des membres conservée (protocolVersion)", Position(sJSON, "protocolVersion") > 0, sJSON)
TestCas("JSON : casse des membres conservée (isError)", Position(sJSON, "isError") > 0, sJSON)
TestCas("JSON : booléen -> false", Position(sJSON, "false") > 0, sJSON)
TestCas("JSON : objet vide -> {}", Position(sJSON, "{}") > 0, sJSON)
TestCas("JSON : tableau vide -> []", Position(sJSON, "[]") > 0, sJSON)
TestCas("JSON : nombre non quoté", Position(sJSON, "42") > 0 _ET_ Position(sJSON, Caract(34) + "42" + Caract(34)) = 0, sJSON)

// Tableaux (texte JSON porté par une chaîne marquée JSON_BRUT)
q2		est une chaîne = Caract(34)
tabT	est un tableau de chaînes
Ajoute(tabT, "a")
Ajoute(tabT, "b" + q2 + "c\d")
vObj est un Variant
vObj.nom = "L'Hôpital"
tabO est un tableau de chaînes
Ajoute(tabO, JsonSérialise(vObj))
Ajoute(tabO, JsonSérialise(vObj))
tabVide est un tableau de chaînes
vTab est un Variant
vTab.liste		= JsonTableauChaînes(tabT)
vTab.objets		= JsonTableauJson(tabO)
vTab.vide		= JsonTableauJson(tabVide)
sTab est une chaîne = JsonSérialise(vTab)
sAttendu est une chaîne = "[" + q2 + "a" + q2 + "," + q2 + "b\" + q2 + "c\\d" + q2 + "]"
TestCas("JSON : tableau de chaînes échappées", Position(sTab, sAttendu) > 0, sTab)
TestCas("JSON : tableau d'objets", Position(sTab, "[{") > 0 _ET_ Position(sTab, JSON_BRUT) = 0, sTab)
TestCas("JSON : tableau vide via JsonTableauJson", Position(sTab, "[]") > 0, sTab)
vEnveloppe est un Variant
vEnveloppe.interne = vTab
sEnv est une chaîne = JsonSérialise(vEnveloppe)
TestCas("JSON : double sérialisation", Position(sEnv, sAttendu) > 0 _ET_ Position(sEnv, JSON_BRUT) = 0, sEnv)
bRelu est un booléen = Vrai
vRelu2 est un Variant
QUAND EXCEPTION DANS
	vRelu2 = JSONVersVariant(sEnv)
FAIRE
	bRelu = Faux
FIN
TestCas("JSON : texte produit relisible par JSONVersVariant", bRelu, sEnv)

vRelu est un Variant = JSONVersVariant("{" + Caract(34) + "a" + Caract(34) + ":1," + Caract(34) + "b" + Caract(34) + ":" + Caract(34) + "x" + Caract(34) + "}")
TestCas("JsonExiste membre présent", JsonExiste(vRelu, "a"))
TestCas("JsonExiste membre absent", PAS JsonExiste(vRelu, "zz"))
vB est un Variant = JsonMembre(vRelu, "b")
vA est un Variant = JsonMembre(vRelu, "a")
TestCas("JsonEstChaîne sur chaîne", JsonEstChaîne(vB), "..Type=" + vB..Type + ", JSON=" + VariantVersJSON(vB))
TestCas("JsonEstChaîne sur nombre", PAS JsonEstChaîne(vA), "..Type=" + vA..Type + ", JSON=" + VariantVersJSON(vA))
TestCas("JsonEstChaîne sur objet", PAS JsonEstChaîne(vRelu))
TestCas("JsonEstChaîne sur booléen", PAS JsonEstChaîne(JsonMembre(JSONVersVariant("{" + Caract(34) + "c" + Caract(34) + ":true}"), "c")))
// Diagnostic (toujours OK) : type de la valeur contenue (..Type) d'une chaîne et d'un entier JSON
TestCas(ChaîneConstruit("Diagnostic : ..Type chaîne JSON = %1 (catégorie %2), entier JSON = %3 (catégorie %4)", vB..Type, TypeCatégorie(vB..Type), vA..Type, TypeCatégorie(vA..Type)), Vrai)
bOkBool		est un booléen
nValBool	est un entier
(bOkBool, nValBool) = JsonEntier(JsonMembre(JSONVersVariant("{" + Caract(34) + "c" + Caract(34) + ":true}"), "c"))
TestCas("JsonEntier refuse un booléen", PAS bOkBool)
bEntier	est un booléen
nValeur	est un entier
(bEntier, nValeur) = JsonEntier(JsonMembre(vRelu, "a"))
TestCas("JsonEntier sur 1", bEntier _ET_ nValeur = 1)
(bEntier, nValeur) = JsonEntier(JsonMembre(vRelu, "b"))
TestCas("JsonEntier refuse une chaîne non numérique", PAS bEntier)


// -----------------------------------------------------------------------------
// PROCÉDURE TestsJsonRpc
// TraiteMessage sans HTTP ni base (tools/call vers HFSQL non testé ici).
// -----------------------------------------------------------------------------
PROCÉDURE TestsJsonRpc()

nCode	est un entier
sRép	est une chaîne
q		est une chaîne = Caract(34)

// initialize
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "id" + q + ":1," + q + "method" + q + ":" + q + "initialize" + q + "," + q + "params" + q + ":{" + q + "protocolVersion" + q + ":" + q + gtabVersionsProtocole[1] + q + "}}")
TestCas("initialize : 200", nCode = 200, sRép)
TestCas("initialize : protocolVersion", Position(sRép, q + "protocolVersion" + q) > 0, sRép)
TestCas("initialize : capabilities.tools", Position(sRép, q + "tools" + q) > 0, sRép)
TestCas("initialize : id renvoyé", Position(sRép, q + "id" + q + ":1") > 0 OU Position(sRép, q + "id" + q + " : 1") > 0, sRép)

// notification
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "method" + q + ":" + q + "notifications/initialized" + q + "}")
TestCas("notification : 202 sans corps", nCode = 202 _ET_ sRép = "", nCode + " " + sRép)

// ping avec id chaîne
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "id" + q + ":" + q + "abc" + q + "," + q + "method" + q + ":" + q + "ping" + q + "}")
TestCas("ping : résultat {}", Position(sRép, "{}") > 0, sRép)
TestCas("ping : id chaîne conservé", Position(sRép, q + "abc" + q) > 0, sRép)

// tools/list
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "id" + q + ":2," + q + "method" + q + ":" + q + "tools/list" + q + "}")
TestCas("tools/list : 3 outils", Position(sRép, OUTIL_LISTER_TABLES) > 0 _ET_ Position(sRép, OUTIL_DECRIRE_TABLE) > 0 _ET_ Position(sRép, OUTIL_REQUETE_LECTURE) > 0, sRép)
TestCas("tools/list : inputSchema", Position(sRép, q + "inputSchema" + q) > 0, sRép)
TestCas("tools/list : hfsql_lister_bases", Position(sRép, OUTIL_LISTER_BASES) > 0, sRép)
TestCas("tools/list : propriété base avec enum", Position(sRép, q + "enum" + q) > 0 _ET_ Position(sRép, q + ConfigBaseDéfaut() + q) > 0, sRép)

// hfsql_lister_bases (sans connexion HFSQL)
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "id" + q + ":20," + q + "method" + q + ":" + q + "tools/call" + q + "," + q + "params" + q + ":{" + q + "name" + q + ":" + q + OUTIL_LISTER_BASES + q + "," + q + "arguments" + q + ":{}}}")
TestCas("lister_bases : succès", Position(Remplace(Remplace(Remplace(sRép, " ", ""), TAB, ""), RC, ""), q + "isError" + q + ":false") > 0 _ET_ Position(sRép, q + "base_defaut" + q) > 0 _ET_ Position(sRép, ConfigBaseDéfaut()) > 0, sRép)

// base inconnue : refusée avant tout accès HFSQL
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "id" + q + ":21," + q + "method" + q + ":" + q + "tools/call" + q + "," + q + "params" + q + ":{" + q + "name" + q + ":" + q + OUTIL_LISTER_TABLES + q + "," + q + "arguments" + q + ":{" + q + "base" + q + ":" + q + "BASE_INEXISTANTE_XYZ" + q + "}}}")
TestCas("base inconnue : isError true", Position(Remplace(Remplace(Remplace(sRép, " ", ""), TAB, ""), RC, ""), q + "isError" + q + ":true") > 0 _ET_ Position(sRép, "hfsql_lister_bases") > 0, sRép)
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "id" + q + ":22," + q + "method" + q + ":" + q + "tools/call" + q + "," + q + "params" + q + ":{" + q + "name" + q + ":" + q + OUTIL_LISTER_TABLES + q + "," + q + "arguments" + q + ":{" + q + "base" + q + ":12}}}")
TestCas("base non chaîne : isError true", Position(Remplace(Remplace(Remplace(sRép, " ", ""), TAB, ""), RC, ""), q + "isError" + q + ":true") > 0, sRép)

// erreurs
(nCode, sRép) = TraiteMessage("{pas du json")
TestCas("JSON invalide : -32700", Position(sRép, "-32700") > 0, sRép)
(nCode, sRép) = TraiteMessage("[]")
TestCas("lot : -32600", Position(sRép, "-32600") > 0, sRép)
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "1.0" + q + "," + q + "id" + q + ":3," + q + "method" + q + ":" + q + "ping" + q + "}")
TestCas("jsonrpc 1.0 : -32600", Position(sRép, "-32600") > 0, sRép)
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "id" + q + ":4," + q + "method" + q + ":" + q + "inconnue" + q + "}")
TestCas("méthode inconnue : -32601", Position(sRép, "-32601") > 0, sRép)
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "id" + q + ":5," + q + "method" + q + ":" + q + "tools/call" + q + "," + q + "params" + q + ":{" + q + "name" + q + ":" + q + "outil_inconnu" + q + "}}")
TestCas("outil inconnu : -32602", Position(sRép, "-32602") > 0, sRép)
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "id" + q + ":6," + q + "method" + q + ":" + q + "tools/call" + q + "," + q + "params" + q + ":{" + q + "name" + q + ":" + q + OUTIL_REQUETE_LECTURE + q + "," + q + "arguments" + q + ":{" + q + "sql" + q + ":" + q + "DELETE FROM T" + q + "}}}")
TestCas("requête d'écriture : isError true", Position(sRép, "true") > 0 _ET_ Position(sRép, "isError") > 0, sRép)
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "id" + q + ":7," + q + "method" + q + ":" + q + "tools/call" + q + "," + q + "params" + q + ":{" + q + "name" + q + ":" + q + OUTIL_REQUETE_LECTURE + q + "," + q + "arguments" + q + ":{" + q + "sql" + q + ":" + q + "SELECT 1" + q + "," + q + "limite" + q + ":" + q + "abc" + q + "}}}")
TestCas("limite invalide : isError true", Position(sRép, "true") > 0 _ET_ Position(sRép, "limite") > 0, sRép)
(nCode, sRép) = TraiteMessage("{" + q + "jsonrpc" + q + ":" + q + "2.0" + q + "," + q + "result" + q + ":{}," + q + "id" + q + ":8}")
TestCas("réponse du client : 202", nCode = 202 _ET_ sRép = "", nCode + " " + sRép)


// -----------------------------------------------------------------------------
// PROCÉDURE TestsDivers
// -----------------------------------------------------------------------------
PROCÉDURE TestsDivers()

TestCas("Comparaison temps constant : égal", ChaînesÉgalesTempsConstant("abcdef0123456789abcdef01", "abcdef0123456789abcdef01"))
TestCas("Comparaison temps constant : différent", PAS ChaînesÉgalesTempsConstant("abcdef0123456789abcdef01", "abcdef0123456789abcdef02"))
TestCas("Comparaison temps constant : préfixe", PAS ChaînesÉgalesTempsConstant("abc", "abcd"))
TestCas("Comparaison temps constant : vide", PAS ChaînesÉgalesTempsConstant("", "abcd"))

tabSauve est un tableau de chaînes = gtabColonnesMasquées
gtabColonnesMasquées = ["MCP_TEST_CLIENT.MOTDEPASSE", "*.IBAN", "SECRET"]
TestCas("Masquage TABLE.COL", ColonneMasquée("MCP_TEST_CLIENT", "MotDePasse"))
TestCas("Masquage TABLE.COL autre table", PAS ColonneMasquée("AUTRE", "MotDePasse"))
TestCas("Masquage *.COL", ColonneMasquée("AUTRE", "Iban"))
TestCas("Masquage COL seule", ColonneMasquée("X", "Secret"))
TestCas("Masquage contexte requête (*)", ColonneMasquée("*", "MotDePasse"))
TestCas("Pas de masquage", PAS ColonneMasquée("MCP_TEST_CLIENT", "Nom"))
gtabColonnesMasquées = tabSauve

TestCas("Config : variable section HFSQL", ConfigNomVariable("HFSQL", "base") = "MCP_HFSQL_BASE")
TestCas("Config : variable section HTTP", ConfigNomVariable("Http", "port") = "MCP_HTTP_PORT")
TestCas("Config : variable section MCP", ConfigNomVariable("MCP", "limite_max") = "MCP_LIMITE_MAX")
TestCas("Config : /config absent", ConfigExtraitParamètre("/autre=1", "config") = "")
TestCas("Config : /config simple", ConfigExtraitParamètre("/config=compta.ini", "config") = "compta.ini")
TestCas("Config : /config casse et position", ConfigExtraitParamètre("/x=1 /CONFIG=D:\mcp\a.ini /y=2", "config") = "D:\mcp\a.ini")
TestCas("Config : /config entre guillemets", ConfigExtraitParamètre("/config=" + Caract(34) + "C:\Mes Projets\b.ini" + Caract(34) + " /y=2", "config") = "C:\Mes Projets\b.ini")
TestCas("Config : /config non préfixé", ConfigExtraitParamètre("/monconfig=x.ini", "config") = "")
TestCas("Config : secret première ligne", ConfigNettoieSecret("  abc123  " + Caract(13) + Caract(10) + "ligne2") = "abc123")
TestCas("Config : secret sans caractères de contrôle", ConfigNettoieSecret(Caract(9) + "abc" + Caract(9) + "123" + Caract(13)) = "abc123")
TestCas("Config : secret avec BOM UTF-8 lue en ANSI", ConfigNettoieSecret(Caract(239) + Caract(187) + Caract(191) + "abc123" + Caract(13) + Caract(10)) = "abc123")
TestCas("Config : chemin absolu conservé", ConfigCheminComplet("D:\conf\a.ini") = "D:\conf\a.ini")
TestCas("Config : chemin UNC conservé", ConfigCheminComplet("\\srv\conf\a.ini") = "\\srv\conf\a.ini")
TestCas("Config : chemin relatif", ConfigCheminComplet("a.ini") = fRepExe() + ["\"] + "a.ini")

tabTablesTest est un tableau de chaînes = ConfigListeTables("a, *")
TestCas("Config : tables * = toutes", tabTablesTest..Occurrence = 0)
tabTablesTest = ConfigListeTables("a; b")
TestCas("Config : tables en majuscules", tabTablesTest..Occurrence = 2 _ET_ tabTablesTest[1] = "A")
TestCas("Config : base par défaut", ConfigBaseDéfaut() <> "" _ET_ ConfigBaseRésout("") = ConfigBaseDéfaut())
TestCas("Config : base casse indifférente", ConfigBaseRésout(Minuscule(ConfigBaseDéfaut())) = ConfigBaseDéfaut())
TestCas("Config : base inconnue", ConfigBaseRésout("BASE_INEXISTANTE_XYZ") = "")
TestCas("Config : base par défaut a un serveur", ConfigBaseValeur(ConfigBaseDéfaut(), "serveur") <> "")
tabRèglesTest est un tableau de chaînes = ["COMPTA_CLIENT.IBAN"]
TestCas("Masquage selon les règles d'une base", ColonneMasquéeSelon(tabRèglesTest, "COMPTA_CLIENT", "Iban") _ET_ PAS ColonneMasquéeSelon(tabRèglesTest, "COMPTA_CLIENT", "Nom"))
TestCas("Cryptage : valeurs reconnues", HFSQLCryptageValide("RC5_16") _ET_ HFSQLCryptageValide("rc5_12") _ET_ HFSQLCryptageValide("non") _ET_ HFSQLCryptageValide(""))
TestCas("Cryptage : valeur inconnue refusée", PAS HFSQLCryptageValide("aes"))
TestCas("Valeur texte courte inchangée", HFSQLTexteVersJson("abc") = "abc")
sLongTest est une chaîne = Répète("x", ConfigTailleMaxValeur() + 10)
TestCas("Valeur texte longue tronquée", Taille(HFSQLTexteVersJson(sLongTest)) < ConfigTailleMaxValeur() + 80 _ET_ Position(HFSQLTexteVersJson(sLongTest), "tronqué") > 0)
TestCas("Valeur binaire détectée", Gauche(HFSQLTexteVersJson("PNG" + Caract(0) + "xx"), 9) = "<binaire ")

TestCas("HFSQLNomLogique retire .fic", HFSQLNomLogique("CLIENT.fic") = "CLIENT")
TestCas("HFSQLNomLogique retire le chemin", HFSQLNomLogique("sous\dossier\CLIENT.FIC") = "CLIENT")
