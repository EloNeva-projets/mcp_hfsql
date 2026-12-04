# Cahier des Charges (CDC) — Serveur MCP HFSQL en WinDev 2025

## 1. Objet et contexte du projet

Mettre en place un serveur **MCP (Model Context Protocol)** natif développé en **WLanguage sous WinDev 2025**, permettant à un client ou agent IA d’interroger une base **HFSQL** **sans passer par un driver ODBC**.

### Exigence socle — Compatibilité WinDev 2025

* L’ensemble du serveur MCP, de sa couche de transport HTTP, du routeur JSON-RPC 2.0 et des accès aux données HFSQL doit être conçu, compilé et exploité en **WinDev 2025** (avec utilisation des fonctions natives `H*`, `JSONVersVariant` / `VariantVersJSON`, gestion des chaînes/tableaux et types `Variant` / `Source de Données` propres à WLanguage).
* Aucune dépendance à un driver ODBC HFSQL ni à un parseur tiers de fichiers binaires HFSQL n’est retenue.

---

## 2. Périmètre fonctionnel et outils MCP (`tools`)

Le serveur expose les méthodes JSON-RPC 2.0 standards du protocole MCP (`initialize`, `notifications/initialized`, `ping`, `tools/list`, `tools/call`) et fournit les trois outils suivants :

1. **`hfsql_lister_tables`**
* **Objectif :** retourner la liste des tables HFSQL disponibles dans la base connectée (`HListeFichier`).
* **Entrée :** aucun paramètre requis.
* **Sortie :** liste structurée (JSON) des noms de tables.


2. **`hfsql_decrire_table`**
* **Objectif :** retourner la description du schéma d’une table ciblée (`HListeRubrique` avec détails : nom, type HFSQL, taille, libellé).
* **Entrée :** `table` (chaîne obligatoire — nom de la table à inspecter).
* **Sortie :** structure JSON contenant le nom exact de la table, le nombre de colonnes et le détail de chaque rubrique (avec possibilité de filtrer/masquer des colonnes sensibles).


3. **`hfsql_requete_lecture`**
* **Objectif :** exécuter une requête SQL de consultation en **lecture seule** sur HFSQL (`HExécuteRequêteSQL`) et retourner les lignes sous forme JSON.
* **Entrées :**
* `sql` (chaîne obligatoire — requête `SELECT` uniquement) ;
* `limite` (entier optionnel — valeur par défaut `50`, bornée à un maximum de `100` lignes).


* **Sortie :** charge JSON comprenant le nombre de lignes retournées, un indicateur de troncature (`tronque`) et le tableau des enregistrements.



---

## 3. Architecture technique et transport HTTP

* **Transport retenu :** **HTTP** (endpoint principal `POST /mcp`), conçu pour tourner sur un serveur/environnement applicatif et s’intégrer derrière un reverse proxy TLS (ex. Traefik avec certificats Let’s Encrypt).
* **Traitement des messages :**
* Découpage clair entre la couche HTTP (vérification du chemin, méthode `POST`, authentification, codes de statut `200`, `202`, `401`, `404`, `405`) et le moteur JSON-RPC 2.0.
* Absence de réponse JSON-RPC sur les notifications MCP (statut HTTP `202 Accepted` avec corps vide).


* **Accès HFSQL natif :** connexion HFSQL dédiée initialisée dans le binaire WinDev 2025, avec gestion propre des erreurs via `HErreurInfo` et remontée d’erreurs structurées (`isError: true`) sans interruption brutale du service.

---

## 4. Exigences de sécurité et garde-fous

* **Authentification HTTP :** rejet par défaut des requêtes non authentifiées (`401 Unauthorized`) ; validation d’un jeton (`Authorization: Bearer <token>`) configuré via variable d’environnement ou configuration externe.
* **Lecture seule stricte :** blocage systématique des requêtes non `SELECT` ainsi que des mots-clés d’écriture ou de modification de structure (`INSERT`, `UPDATE`, `DELETE`, `DROP`, `ALTER`, `TRUNCATE`).
* **Contrôle d’accès et volumétrie :** vérification de l’existence/autorisation de la table avant inspection ou requête, plafonnement du nombre de lignes retournées, et isolation sur une connexion HFSQL à privilèges restreints.
* **Observabilité :** journalisation des erreurs techniques dans des logs dédiés afin de faciliter le diagnostic sans exposer d’informations sensibles au client.

---

## 5. Livrables attendus (WinDev 2025)

* Projet / modules **WinDev 2025** implémentant le serveur MCP HTTP et les outils `hfsql_lister_tables`, `hfsql_decrire_table` et `hfsql_requete_lecture`.
* Paramétrage externalisé de la connexion HFSQL et du jeton d’authentification HTTP.
* Jeu de tests de validation couvrant : initialisation MCP, listage des tables, description de schéma, exécution d’un `SELECT` borné, rejet des requêtes d’écriture et rejet des appels non authentifiés.