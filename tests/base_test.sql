-- =============================================================================
-- Base de test du serveur MCP HFSQL
-- À exécuter dans le Centre de Contrôle HFSQL (onglet Requêtes SQL), connecté
-- en administrateur sur la base MCP_TEST (à créer au préalable).
--
-- Contenu :
--   MCP_TEST_CLIENT : 8 clients (dont une colonne MotDePasse à masquer)
--   MCP_TEST_LIGNE  : 120 lignes (pour vérifier la troncature à 5, 50 et 100)
--
-- Utilisateur en lecture seule (Centre de Contrôle HFSQL) :
--   1. Serveur > Utilisateurs > Nouveau : mcp_lecteur, mot de passe fort,
--      ni administrateur ni droit de création de base.
--   2. Base MCP_TEST > Droits > mcp_lecteur : accorder UNIQUEMENT
--      « Se connecter au serveur », « Lire les enregistrements » (et la
--      consultation de la description des fichiers si l'option existe) ;
--      tout le reste refusé (ajout, modification, suppression, création,
--      modification de structure, exécution de procédures...).
--   3. Pour une table à ne pas exposer : refuser la lecture à mcp_lecteur au
--      niveau de la table (onglet Droits de la table).
--   Optionnel, si votre version d'HFSQL prend en charge GRANT :
--      GRANT SELECT ON MCP_TEST_CLIENT TO mcp_lecteur;
--      GRANT SELECT ON MCP_TEST_LIGNE TO mcp_lecteur;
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

INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (1, 'Martin', 'Paris', '20240115', 1250.50, 1, 'secret1');
INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (2, 'Bernard', 'Lyon', '20240203', 0, 1, 'secret2');
INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (3, 'Dubois', 'Marseille', '20240320', -75.20, 0, 'secret3');
INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (4, 'Thomas', 'Lille', '20240411', 310.00, 1, 'secret4');
INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (5, 'Robert', 'Nantes', '20240528', 89.99, 1, 'secret5');
INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (6, 'L''Hôpital', 'Bordeaux', '20240609', 1500.00, 1, 'secret6');
INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (7, 'Petit', 'Paris', '20240722', 42.00, 0, 'secret7');
INSERT INTO MCP_TEST_CLIENT (IDClient, Nom, Ville, DateCreation, Solde, Actif, MotDePasse) VALUES (8, 'Durand', NULL, NULL, NULL, 1, 'secret8');

CREATE TABLE MCP_TEST_LIGNE (
	IDLigne INTEGER NOT NULL,
	Libelle VARCHAR(50),
	Quantite INTEGER,
	PRIMARY KEY (IDLigne)
);

INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (1, 'Ligne 001', 7);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (2, 'Ligne 002', 14);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (3, 'Ligne 003', 21);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (4, 'Ligne 004', 28);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (5, 'Ligne 005', 35);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (6, 'Ligne 006', 42);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (7, 'Ligne 007', 49);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (8, 'Ligne 008', 6);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (9, 'Ligne 009', 13);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (10, 'Ligne 010', 20);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (11, 'Ligne 011', 27);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (12, 'Ligne 012', 34);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (13, 'Ligne 013', 41);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (14, 'Ligne 014', 48);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (15, 'Ligne 015', 5);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (16, 'Ligne 016', 12);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (17, 'Ligne 017', 19);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (18, 'Ligne 018', 26);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (19, 'Ligne 019', 33);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (20, 'Ligne 020', 40);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (21, 'Ligne 021', 47);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (22, 'Ligne 022', 4);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (23, 'Ligne 023', 11);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (24, 'Ligne 024', 18);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (25, 'Ligne 025', 25);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (26, 'Ligne 026', 32);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (27, 'Ligne 027', 39);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (28, 'Ligne 028', 46);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (29, 'Ligne 029', 3);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (30, 'Ligne 030', 10);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (31, 'Ligne 031', 17);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (32, 'Ligne 032', 24);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (33, 'Ligne 033', 31);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (34, 'Ligne 034', 38);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (35, 'Ligne 035', 45);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (36, 'Ligne 036', 2);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (37, 'Ligne 037', 9);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (38, 'Ligne 038', 16);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (39, 'Ligne 039', 23);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (40, 'Ligne 040', 30);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (41, 'Ligne 041', 37);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (42, 'Ligne 042', 44);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (43, 'Ligne 043', 1);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (44, 'Ligne 044', 8);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (45, 'Ligne 045', 15);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (46, 'Ligne 046', 22);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (47, 'Ligne 047', 29);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (48, 'Ligne 048', 36);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (49, 'Ligne 049', 43);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (50, 'Ligne 050', 0);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (51, 'Ligne 051', 7);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (52, 'Ligne 052', 14);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (53, 'Ligne 053', 21);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (54, 'Ligne 054', 28);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (55, 'Ligne 055', 35);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (56, 'Ligne 056', 42);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (57, 'Ligne 057', 49);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (58, 'Ligne 058', 6);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (59, 'Ligne 059', 13);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (60, 'Ligne 060', 20);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (61, 'Ligne 061', 27);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (62, 'Ligne 062', 34);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (63, 'Ligne 063', 41);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (64, 'Ligne 064', 48);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (65, 'Ligne 065', 5);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (66, 'Ligne 066', 12);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (67, 'Ligne 067', 19);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (68, 'Ligne 068', 26);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (69, 'Ligne 069', 33);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (70, 'Ligne 070', 40);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (71, 'Ligne 071', 47);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (72, 'Ligne 072', 4);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (73, 'Ligne 073', 11);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (74, 'Ligne 074', 18);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (75, 'Ligne 075', 25);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (76, 'Ligne 076', 32);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (77, 'Ligne 077', 39);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (78, 'Ligne 078', 46);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (79, 'Ligne 079', 3);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (80, 'Ligne 080', 10);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (81, 'Ligne 081', 17);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (82, 'Ligne 082', 24);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (83, 'Ligne 083', 31);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (84, 'Ligne 084', 38);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (85, 'Ligne 085', 45);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (86, 'Ligne 086', 2);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (87, 'Ligne 087', 9);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (88, 'Ligne 088', 16);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (89, 'Ligne 089', 23);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (90, 'Ligne 090', 30);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (91, 'Ligne 091', 37);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (92, 'Ligne 092', 44);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (93, 'Ligne 093', 1);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (94, 'Ligne 094', 8);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (95, 'Ligne 095', 15);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (96, 'Ligne 096', 22);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (97, 'Ligne 097', 29);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (98, 'Ligne 098', 36);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (99, 'Ligne 099', 43);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (100, 'Ligne 100', 0);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (101, 'Ligne 101', 7);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (102, 'Ligne 102', 14);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (103, 'Ligne 103', 21);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (104, 'Ligne 104', 28);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (105, 'Ligne 105', 35);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (106, 'Ligne 106', 42);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (107, 'Ligne 107', 49);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (108, 'Ligne 108', 6);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (109, 'Ligne 109', 13);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (110, 'Ligne 110', 20);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (111, 'Ligne 111', 27);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (112, 'Ligne 112', 34);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (113, 'Ligne 113', 41);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (114, 'Ligne 114', 48);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (115, 'Ligne 115', 5);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (116, 'Ligne 116', 12);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (117, 'Ligne 117', 19);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (118, 'Ligne 118', 26);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (119, 'Ligne 119', 33);
INSERT INTO MCP_TEST_LIGNE (IDLigne, Libelle, Quantite) VALUES (120, 'Ligne 120', 40);
