-- =====================================================================
--  PROJET MySQL – Réseau de vélos en libre-service
--  Script de génération des données (MySQL 8.0 ou plus)
--
--  ⚠ AVANT D'EXÉCUTER : remplacez la valeur ci-dessous par la GRAINE DE VOTRE GROUPE : le plus petit des numéros
--  étudiant des membres (nombre entier). Vos données dépendent de cette valeur.
-- =====================================================================
SET @seed = 12507072;   -- <-- GRAINE DU GROUPE ICI

-- Placez-vous dans votre base de travail avant d'exécuter ce script :
-- USE nom_de_votre_base;

SET NAMES utf8mb4;
SET SESSION cte_max_recursion_depth = 10000;
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS maintenances, trajets, abonnes, velos, stations, nombres;
SET FOREIGN_KEY_CHECKS = 1;

-- ---------------------------------------------------------------------
-- Table utilitaire : les entiers de 1 à 3000
-- ---------------------------------------------------------------------
CREATE TABLE nombres (n INT PRIMARY KEY);
INSERT INTO nombres
WITH RECURSIVE s AS (
    SELECT 1 AS n
    UNION ALL
    SELECT n + 1 FROM s WHERE n < 3000
)
SELECT n FROM s;

-- ---------------------------------------------------------------------
-- STATIONS (12)
-- ---------------------------------------------------------------------
CREATE TABLE stations (
    id_station INT PRIMARY KEY,
    nom        VARCHAR(60),
    quartier   VARCHAR(40),
    capacite   INT
) DEFAULT CHARSET = utf8mb4;

INSERT INTO stations (id_station, nom, quartier, capacite) VALUES
(1,  'Gare Centrale',    'Centre',     NULL),
(2,  'Place du Marché',  'Centre',     NULL),
(3,  'Université Nord',  'Campus',     NULL),
(4,  'Université Sud',   'Campus',     NULL),
(5,  'Parc des Roses',   'Jardins',    NULL),
(6,  'Port Vieux',       'Port',       NULL),
(7,  'Hôpital',          'Santé',      NULL),
(8,  'Stade Municipal',  'Sport',      NULL),
(9,  'Médiathèque',      'Centre',     NULL),
(10, 'Zone Commerciale', 'Périphérie', NULL),
(11, 'Pont Neuf',        'Port',       NULL),
(12, 'Cité des Arts',    'Jardins',    NULL);

UPDATE stations
SET capacite = 10 + CRC32(CONCAT(@seed, 'cap', id_station)) MOD 21;

-- ---------------------------------------------------------------------
-- VELOS (40)
-- ---------------------------------------------------------------------
CREATE TABLE velos (
    id_velo           INT PRIMARY KEY,
    type_velo         VARCHAR(15),
    date_mise_service DATE,
    etat              VARCHAR(20),
    id_station        INT
) DEFAULT CHARSET = utf8mb4;

INSERT INTO velos
SELECT n,
       IF(CRC32(CONCAT(@seed, 'typ', n)) MOD 10 < 3, 'electrique', 'classique'),
       DATE('2024-01-01') + INTERVAL (CRC32(CONCAT(@seed, 'dms', n)) MOD 700) DAY,
       ELT(1 + CRC32(CONCAT(@seed, 'eta', n)) MOD 10,
           'disponible', 'disponible', 'disponible', 'disponible',
           'disponible', 'disponible', 'disponible', 'disponible',
           'en_maintenance', 'hors_service'),
       1 + CRC32(CONCAT(@seed, 'sta', n)) MOD 12
FROM nombres
WHERE n <= 40;

-- Un vélo qui n'est pas disponible n'est dans aucune station
UPDATE velos SET id_station = NULL WHERE etat <> 'disponible';

-- ---------------------------------------------------------------------
-- ABONNES (300 + quelques doublons)
-- ---------------------------------------------------------------------
CREATE TABLE abonnes (
    id_abonne        INT PRIMARY KEY,
    nom              VARCHAR(40),
    prenom           VARCHAR(40),
    email            VARCHAR(100),
    date_inscription DATE,
    formule          VARCHAR(10),
    id_station_ref   INT
) DEFAULT CHARSET = utf8mb4;

INSERT INTO abonnes (id_abonne, nom, prenom, date_inscription, formule, id_station_ref)
SELECT n,
       ELT(1 + CRC32(CONCAT(@seed, 'nom', n)) MOD 20,
           'Martin','Bernard','Dubois','Thomas','Robert','Richard','Petit',
           'Durand','Leroy','Moreau','Simon','Laurent','Lefebvre','Michel',
           'Garcia','David','Bertrand','Roux','Vincent','Fournier'),
       ELT(1 + CRC32(CONCAT(@seed, 'pre', n)) MOD 20,
           'Lucas','Emma','Hugo','Lea','Louis','Chloe','Nathan','Manon',
           'Jules','Camille','Adam','Sarah','Tom','Ines','Theo','Zoe',
           'Enzo','Lola','Noah','Jade'),
       DATE('2025-01-01') + INTERVAL (CRC32(CONCAT(@seed, 'ins', n)) MOD 400) DAY,
       ELT(1 + CRC32(CONCAT(@seed, 'frm', n)) MOD 10,
           'ticket','ticket','ticket','mensuel','mensuel','mensuel','mensuel',
           'annuel','annuel','annuel'),
       IF(CRC32(CONCAT(@seed, 'nul', n)) MOD 10 = 0,
          NULL,
          1 + CRC32(CONCAT(@seed, 'ref', n)) MOD 12)
FROM nombres
WHERE n <= 300;

UPDATE abonnes
SET email = CONCAT(LOWER(prenom), '.', LOWER(nom), id_abonne, '@mail.fr');

-- Anomalie : 6 abonnés inscrits une seconde fois (nouvel identifiant)
INSERT INTO abonnes
SELECT id_abonne + 300, nom, prenom, UPPER(email), date_inscription,
       formule, id_station_ref
FROM abonnes
WHERE id_abonne MOD 50 = CRC32(CONCAT(@seed, 'dbl')) MOD 50;

-- ---------------------------------------------------------------------
-- TRAJETS (2500, du 1er mars au 31 août 2026)
-- ---------------------------------------------------------------------
CREATE TABLE trajets (
    id_trajet          INT PRIMARY KEY,
    id_abonne          INT,
    id_velo            INT,
    id_station_depart  INT,
    id_station_arrivee INT,
    debut              DATETIME,
    fin                DATETIME
) DEFAULT CHARSET = utf8mb4;

INSERT INTO trajets
SELECT n,
       1 + CRC32(CONCAT(@seed, 'abo', n)) MOD 300,
       1 + CRC32(CONCAT(@seed, 'vel', n)) MOD 40,
       1 + CRC32(CONCAT(@seed, 'dep', n)) MOD 12,
       1 + CRC32(CONCAT(@seed, 'arr', n)) MOD 12,
       TIMESTAMP('2026-03-01 00:00:00')
           + INTERVAL (CRC32(CONCAT(@seed, 'jou', n)) MOD 184) DAY
           + INTERVAL (360 + CRC32(CONCAT(@seed, 'hre', n)) MOD 1020) MINUTE,
       NULL
FROM nombres
WHERE n <= 2500;

UPDATE trajets
SET fin = debut + INTERVAL (3 + CRC32(CONCAT(@seed, 'dur', id_trajet)) MOD 58) MINUTE;

-- Anomalie : trajets dont la fin précède le début
UPDATE trajets
SET fin = debut - INTERVAL (1 + id_trajet MOD 9) MINUTE
WHERE id_trajet MOD 150 = CRC32(CONCAT(@seed, 'neg')) MOD 150;

-- Anomalie : trajets rattachés à un abonné qui n'existe pas
UPDATE trajets
SET id_abonne = 9000 + id_trajet MOD 5
WHERE id_trajet MOD 400 = CRC32(CONCAT(@seed, 'orp')) MOD 400;

-- Trajets en cours (pas encore terminés)
UPDATE trajets
SET fin = NULL, id_station_arrivee = NULL
WHERE id_trajet > 2494;

-- ---------------------------------------------------------------------
-- MAINTENANCES (120)
-- ---------------------------------------------------------------------
CREATE TABLE maintenances (
    id_maintenance    INT PRIMARY KEY,
    id_velo           INT,
    date_debut        DATE,
    date_fin          DATE,
    type_intervention VARCHAR(30),
    cout              DECIMAL(8,2)
) DEFAULT CHARSET = utf8mb4;

INSERT INTO maintenances
SELECT n,
       1 + CRC32(CONCAT(@seed, 'mvl', n)) MOD 40,
       DATE('2026-01-01') + INTERVAL (CRC32(CONCAT(@seed, 'mdb', n)) MOD 240) DAY,
       NULL,
       ELT(1 + CRC32(CONCAT(@seed, 'mty', n)) MOD 5,
           'freins', 'pneus', 'chaine', 'batterie', 'revision'),
       ROUND(5 + (CRC32(CONCAT(@seed, 'mco', n)) MOD 12000) / 100, 2)
FROM nombres
WHERE n <= 120;

UPDATE maintenances
SET date_fin = date_debut + INTERVAL (CRC32(CONCAT(@seed, 'mfi', id_maintenance)) MOD 8) DAY;

-- Anomalies : interventions sans date de fin, ou sans coût renseigné
UPDATE maintenances SET date_fin = NULL WHERE id_maintenance MOD 12 = 0;
UPDATE maintenances SET cout = NULL     WHERE id_maintenance MOD 17 = 0;

-- ---------------------------------------------------------------------
-- Nettoyage et vérification
-- ---------------------------------------------------------------------
DROP TABLE nombres;

SELECT 'stations' AS table_name, COUNT(*) AS nb_lignes FROM stations
UNION ALL SELECT 'velos',        COUNT(*) FROM velos
UNION ALL SELECT 'abonnes',      COUNT(*) FROM abonnes
UNION ALL SELECT 'trajets',      COUNT(*) FROM trajets
UNION ALL SELECT 'maintenances', COUNT(*) FROM maintenances;
-- Résultat attendu : 12 / 40 / 306 / 2500 / 120
