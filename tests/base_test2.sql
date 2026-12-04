-- =============================================================================
-- Seconde base de test : isolation entre bases (serveur MCP multi-bases)
-- À exécuter dans le Centre de Contrôle HFSQL (onglet Requêtes SQL), connecté
-- en administrateur sur la base MCP_TEST2 (à créer au préalable, sur le même
-- serveur que MCP_TEST).
--
-- Contenu :
--   MCP_TEST_CLIENT   : MÊME NOM qu'une table de MCP_TEST, mais 3 lignes dont
--                       le nom commence par « Base2- ». Une requête sur une
--                       base ne doit jamais renvoyer les lignes de l'autre.
--   MCP_TEST2_PRODUIT : table propre à MCP_TEST2 (absente de MCP_TEST).
--
-- Droits : accorder à mcp_lecteur la seule lecture sur MCP_TEST2, comme pour
-- MCP_TEST (voir base_test.sql).
--
-- Configuration du serveur MCP (mcp_hfsql.ini) :
--   [HFSQL]
--   bases=MCP_TEST2
--   [Base_MCP_TEST2]
--   description=Base de test n°2 (isolation)
--   tables_autorisees=*
-- Puis : Test-McpServeur.ps1 ... -Base2 MCP_TEST2
-- =============================================================================

CREATE TABLE MCP_TEST_CLIENT (
	IDClient INTEGER NOT NULL,
	Nom VARCHAR(50),
	Ville VARCHAR(50),
	DateCreation DATE,
	Solde NUMERIC(10,2),
	Actif BOOLEAN,
	MotDePasse VARCHAR(50),
	PRIMARY KEY (IDClient)
);

INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (1, 'Base2-Alpha', 'Rennes', '20250101', 10.00, 1, 'b2secret1');
INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (2, 'Base2-Beta', 'Brest', '20250202', 20.00, 1, 'b2secret2');
INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (3, 'Base2-Gamma', 'Vannes', '20250303', 30.00, 0, 'b2secret3');

CREATE TABLE MCP_TEST2_PRODUIT (
	IDProduit INTEGER NOT NULL,
	Libelle VARCHAR(50),
	Prix NUMERIC(10,2),
	PRIMARY KEY (IDProduit)
);

INSERT INTO MCP_TEST2_PRODUIT (IDProduit, Libelle, Prix) VALUES (1, 'Produit A', 9.90);
INSERT INTO MCP_TEST2_PRODUIT (IDProduit, Libelle, Prix) VALUES (2, 'Produit B', 19.90);
