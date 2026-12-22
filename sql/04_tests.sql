-- =====================================================================
--  VéloCité — Partie C5 : scénario de test de C2, C3 et C4
--  À exécuter sur velocite_travail, juste après 04_programmation.sql.
--  (Les tests de C1, 18 cas, sont dans 04_programmation.sql : tests_tarif_trajet.)
--
--  Principe :
--   1. on choisit les objets de test PAR REQUÊTE (abonnés, vélos, stations) :
--      le scénario reste valable avec une autre graine ;
--   2. on photographie l'état des tables (empreinte) ;
--   3. on enchaîne 22 appels, réussis ET refusés ; chaque résultat est rangé
--      dans la table temporaire resultats_tests, avec le résultat attendu ;
--   4. on affiche l'état des tables concernées avant et après ;
--   5. on remet la base dans son état de départ (décision S2,
--      docs/organisation.md) et on vérifie que l'empreinte est identique :
--      05_diagnostic.sql donne donc les mêmes chiffres, tests joués ou non.
--  Chiffres en commentaire : graine 12507072, MySQL 8.0.46, 22/12/2026.
-- =====================================================================
SET NAMES utf8mb4;
SET SQL_SAFE_UPDATES = 0;

-- ---------------------------------------------------------------------
-- 0. Objets de test
-- ---------------------------------------------------------------------
-- Abonné « ticket » : sert à vérifier le montant (aucune minute gratuite).
SELECT MIN(a.id_abonne) INTO @ab_ticket
FROM abonnes a
WHERE a.formule = 'ticket'
  AND NOT EXISTS (SELECT 1 FROM trajets t WHERE t.id_abonne = a.id_abonne AND t.fin IS NULL);

-- Second abonné (annuel) pour les refus et le scénario de maintenance.
SELECT MIN(a.id_abonne) INTO @ab_annuel
FROM abonnes a
WHERE a.formule = 'annuel'
  AND NOT EXISTS (SELECT 1 FROM trajets t WHERE t.id_abonne = a.id_abonne AND t.fin IS NULL);

-- Vélo A : classique, disponible, en station (emprunt puis restitution).
SELECT MIN(id_velo) INTO @velo_a
FROM velos
WHERE etat = 'disponible' AND type_velo = 'classique' AND id_station IS NOT NULL;

-- Vélo B : disponible, en station, autre que A (scénario de maintenance).
SELECT MIN(id_velo) INTO @velo_b
FROM velos
WHERE etat = 'disponible' AND id_station IS NOT NULL AND id_velo <> @velo_a;

-- Vélo en maintenance et vélo disponible sans station (cas refusés).
SELECT MIN(id_velo) INTO @velo_maint FROM velos WHERE etat = 'en_maintenance';
SELECT MIN(v.id_velo) INTO @velo_sans_station
FROM velos v
WHERE v.etat = 'disponible' AND v.id_station IS NULL
  AND NOT EXISTS (SELECT 1 FROM trajets t WHERE t.id_velo = v.id_velo AND t.fin IS NULL);

-- Station de retour : celle qui a le plus de places libres.
SELECT s.id_station INTO @st_retour
FROM stations s
LEFT JOIN velos v ON v.id_station = s.id_station
GROUP BY s.id_station, s.capacite
ORDER BY s.capacite - COUNT(v.id_velo) DESC, s.id_station
LIMIT 1;

-- Station qu'on rendra pleine pour le test (au moins un vélo, autre que le retour).
SELECT MIN(s.id_station) INTO @st_pleine
FROM stations s
WHERE s.id_station <> @st_retour
  AND EXISTS (SELECT 1 FROM velos v WHERE v.id_station = s.id_station);

SELECT @ab_ticket AS ab_ticket, @ab_annuel AS ab_annuel, @velo_a AS velo_a,
       @velo_b AS velo_b, @velo_maint AS velo_maint, @velo_sans_station AS velo_sans_station,
       @st_retour AS st_retour, @st_pleine AS st_pleine;
-- ab_ticket 10 | ab_annuel 2 | velo_a 1 | velo_b 3 | velo_maint 11 |
-- velo_sans_station 27 | st_retour 1 (Gare Centrale) | st_pleine 2 (Place du Marché)

-- ---------------------------------------------------------------------
-- 1. État AVANT : empreinte des tables et sauvegarde de ce que les tests modifient
-- ---------------------------------------------------------------------
-- Empreinte : nombre de lignes + somme des CRC32 (somme de contrôle) de chaque
-- ligne. Si une seule valeur change, l'empreinte change (sauf hasard infime).
SELECT CONCAT_WS(' | ',
  (SELECT CONCAT(COUNT(*), '/', SUM(CRC32(CONCAT_WS('#', id_velo, etat, IFNULL(id_station, '-')))))
     FROM velos),
  (SELECT CONCAT(COUNT(*), '/', SUM(CRC32(CONCAT_WS('#', id_trajet, id_abonne, id_velo,
            id_station_depart, IFNULL(id_station_arrivee, '-'), debut, IFNULL(fin, '-'),
            IFNULL(montant, '-')))))
     FROM trajets),
  (SELECT CONCAT(COUNT(*), '/', SUM(CRC32(CONCAT_WS('#', id_maintenance, id_velo, date_debut,
            IFNULL(date_fin, '-'), type_intervention, IFNULL(cout, '-')))))
     FROM maintenances),
  (SELECT CONCAT(COUNT(*), '/', SUM(CRC32(CONCAT_WS('#', id_station, capacite)))) FROM stations)
) INTO @empreinte_avant;

SELECT MAX(id_trajet)      INTO @max_trajet FROM trajets;
SELECT MAX(id_maintenance) INTO @max_maint  FROM maintenances;

DROP TEMPORARY TABLE IF EXISTS sauv_velos;
CREATE TEMPORARY TABLE sauv_velos AS SELECT id_velo, etat, id_station FROM velos;
DROP TEMPORARY TABLE IF EXISTS sauv_stations;
CREATE TEMPORARY TABLE sauv_stations AS SELECT id_station, capacite FROM stations;

-- Vue d'ensemble avant les tests
SELECT (SELECT COUNT(*) FROM trajets)                    AS trajets,
       (SELECT COUNT(*) FROM trajets WHERE fin IS NULL)  AS trajets_en_cours,
       (SELECT COUNT(*) FROM maintenances)               AS maintenances,
       (SELECT COUNT(*) FROM maintenances WHERE date_fin IS NULL) AS interventions_ouvertes,
       (SELECT COUNT(*) FROM velos WHERE id_station IS NOT NULL)  AS velos_en_station;
-- 2471 trajets, 0 en cours, 120 maintenances, 0 intervention ouverte, 28 vélos en station

-- Les vélos et les stations du scénario, avant
SELECT v.id_velo, v.type_velo, v.etat, v.id_station
FROM velos v
WHERE v.id_velo IN (@velo_a, @velo_b, @velo_maint, @velo_sans_station)
ORDER BY v.id_velo;
-- (4 lignes) vélo 1 : disponible, station 5 ; vélo 3 : disponible, station 1 ;
-- vélo 11 : en_maintenance, sans station ; vélo 27 : disponible, sans station (D-01)

SELECT s.id_station, s.nom, s.capacite, COUNT(v.id_velo) AS nb_velos
FROM stations s
LEFT JOIN velos v ON v.id_station = s.id_station
WHERE s.id_station IN (@st_retour, @st_pleine)
GROUP BY s.id_station, s.nom, s.capacite
ORDER BY s.id_station;
-- (2 lignes) station 1 : capacité 29, 3 vélos ; station 2 : capacité 14, 4 vélos

-- Résultats des appels : attendu = 'OK' ou 'Refusé' ; obtenu = le message reçu.
DROP TEMPORARY TABLE IF EXISTS resultats_tests;
CREATE TEMPORARY TABLE resultats_tests (
    num      INT PRIMARY KEY,
    test     VARCHAR(90),
    attendu  VARCHAR(10),
    message  VARCHAR(120)
);

-- Procédure d'aide (supprimée à la fin) : ouvre une intervention et récupère le
-- refus du trigger (erreur 45000) sous forme de message, au lieu d'arrêter le
-- script (le client mysql s'arrête à la première erreur).
DROP PROCEDURE IF EXISTS test_ouvrir_intervention;
DELIMITER $$
CREATE PROCEDURE test_ouvrir_intervention(IN p_id_velo INT, OUT p_message VARCHAR(120))
BEGIN
    DECLARE v_erreur TEXT;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_erreur = MESSAGE_TEXT;
        SET p_message = LEFT(CONCAT('Refusé (trigger) : ', v_erreur), 120);
    END;
    INSERT INTO maintenances (id_velo, date_debut, date_fin, type_intervention, cout)
    VALUES (p_id_velo, CURDATE(), NULL, 'revision', NULL);
    SET p_message = CONCAT('OK : intervention ', LAST_INSERT_ID(), ' ouverte');
END$$
DELIMITER ;

-- ---------------------------------------------------------------------
-- 2. C2 — emprunter_velo
-- ---------------------------------------------------------------------
CALL emprunter_velo(@ab_ticket, @velo_a, @msg);
INSERT INTO resultats_tests VALUES (1, 'C2 emprunt normal (abonné ticket, vélo A)', 'OK', @msg);
SELECT MAX(id_trajet) INTO @t1 FROM trajets;

CALL emprunter_velo(@ab_ticket, @velo_b, @msg);
INSERT INTO resultats_tests VALUES (2, 'C2 abonné qui a déjà un trajet en cours', 'Refusé', @msg);

CALL emprunter_velo(@ab_annuel, @velo_a, @msg);
INSERT INTO resultats_tests VALUES (3, 'C2 vélo déjà emprunté (plus en station)', 'Refusé', @msg);

CALL emprunter_velo(99999, @velo_b, @msg);
INSERT INTO resultats_tests VALUES (4, 'C2 abonné inexistant', 'Refusé', @msg);

CALL emprunter_velo(@ab_annuel, 99999, @msg);
INSERT INTO resultats_tests VALUES (5, 'C2 vélo inexistant', 'Refusé', @msg);

CALL emprunter_velo(@ab_annuel, @velo_maint, @msg);
INSERT INTO resultats_tests VALUES (6, 'C2 vélo en maintenance', 'Refusé', @msg);

CALL emprunter_velo(@ab_annuel, @velo_sans_station, @msg);
INSERT INTO resultats_tests VALUES (7, 'C2 vélo disponible mais sans station', 'Refusé', @msg);

-- Le trajet créé et le vélo A, après l'emprunt
SELECT t.id_trajet, t.id_abonne, t.id_velo, t.id_station_depart, t.fin, t.montant,
       v.etat, v.id_station AS station_du_velo
FROM trajets t JOIN velos v ON v.id_velo = t.id_velo
WHERE t.id_trajet = @t1;
-- (1 ligne) trajet 2495 : abonné 10, vélo 1, départ station 5, fin NULL,
-- montant NULL ; vélo 1 toujours « disponible » mais sans station (il roule)

-- ---------------------------------------------------------------------
-- 3. C3 — restituer_velo
-- ---------------------------------------------------------------------
-- Pour ne pas attendre 10 minutes, on recule le début du trajet de 630 s
-- (10 min 30 s). Avec TIMESTAMPDIFF(MINUTE) on compterait 10 min, soit 1,00 € ;
-- en minutes entamées (journal D-14) : 11 min, soit 2 tranches = 2,00 €.
UPDATE trajets SET debut = NOW() - INTERVAL 630 SECOND WHERE id_trajet = @t1;

CALL restituer_velo(99999, @st_retour, @montant, @msg);
INSERT INTO resultats_tests VALUES (8, 'C3 trajet inexistant', 'Refusé', @msg);

CALL restituer_velo(@t1, 99, @montant, @msg);
INSERT INTO resultats_tests VALUES (9, 'C3 station inexistante', 'Refusé', @msg);

-- Station pleine : on ramène temporairement sa capacité au nombre de vélos
-- présents (restaurée à la fin, section 6).
UPDATE stations s
SET s.capacite = (SELECT COUNT(*) FROM velos v WHERE v.id_station = s.id_station)
WHERE s.id_station = @st_pleine;

CALL restituer_velo(@t1, @st_pleine, @montant, @msg);
INSERT INTO resultats_tests VALUES (10, 'C3 station pleine (le trajet reste en cours)', 'Refusé', @msg);

SELECT id_trajet, fin, id_station_arrivee, montant FROM trajets WHERE id_trajet = @t1;
-- (1 ligne) trajet 2495 : fin NULL, arrivée NULL, montant NULL : rien n'a changé

CALL restituer_velo(@t1, @st_retour, @montant, @msg);
INSERT INTO resultats_tests VALUES (11, 'C3 restitution normale (10 min 30 s, ticket : 2,00 €)', 'OK', @msg);
SELECT @montant AS montant_renvoye;
-- 2.00

CALL restituer_velo(@t1, @st_retour, @montant, @msg);
INSERT INTO resultats_tests VALUES (12, 'C3 trajet déjà clôturé', 'Refusé', @msg);

-- Le trajet et le vélo A, après la restitution
SELECT t.id_trajet, t.id_station_depart, t.id_station_arrivee,
       TIMESTAMPDIFF(SECOND, t.debut, t.fin) AS duree_s, t.montant,
       v.etat, v.id_station AS station_du_velo
FROM trajets t JOIN velos v ON v.id_velo = t.id_velo
WHERE t.id_trajet = @t1;
-- (1 ligne) trajet 2495 : départ 5, arrivée 1, 630 s, 2.00 € ;
-- vélo 1 : disponible, station 1

-- ---------------------------------------------------------------------
-- 4. C4 — triggers sur maintenances (et replacer_velo)
-- ---------------------------------------------------------------------
INSERT INTO maintenances (id_velo, date_debut, date_fin, type_intervention, cout)
VALUES (@velo_b, CURDATE(), NULL, 'freins', NULL);
SET @m1 = LAST_INSERT_ID();
INSERT INTO resultats_tests
SELECT 13, 'C4 ouverture : vélo B passe en_maintenance, sans station', 'OK',
       CONCAT(IF(etat = 'en_maintenance' AND id_station IS NULL, 'OK', 'ÉCHEC'),
              ' : état ', etat, ', station ', IFNULL(id_station, 'aucune'))
FROM velos WHERE id_velo = @velo_b;

CALL emprunter_velo(@ab_annuel, @velo_b, @msg);
INSERT INTO resultats_tests VALUES (14, 'C2 vélo en maintenance (ouverte par le trigger)', 'Refusé', @msg);

-- Deuxième intervention ouverte, puis clôture de la première : il en reste une.
INSERT INTO maintenances (id_velo, date_debut, date_fin, type_intervention, cout)
VALUES (@velo_b, CURDATE(), NULL, 'pneus', NULL);
SET @m2 = LAST_INSERT_ID();
UPDATE maintenances SET date_fin = CURDATE(), cout = 40.00 WHERE id_maintenance = @m1;
INSERT INTO resultats_tests
SELECT 15, 'C4 clôture avec une autre intervention ouverte : reste en_maintenance', 'OK',
       CONCAT(IF(etat = 'en_maintenance', 'OK', 'ÉCHEC'), ' : état ', etat)
FROM velos WHERE id_velo = @velo_b;

UPDATE maintenances SET date_fin = CURDATE(), cout = 25.00 WHERE id_maintenance = @m2;
INSERT INTO resultats_tests
SELECT 16, 'C4 dernière clôture : disponible, sans station (D-01, D-17)', 'OK',
       CONCAT(IF(etat = 'disponible' AND id_station IS NULL, 'OK', 'ÉCHEC'),
              ' : état ', etat, ', station ', IFNULL(id_station, 'aucune'))
FROM velos WHERE id_velo = @velo_b;

CALL emprunter_velo(@ab_annuel, @velo_b, @msg);
INSERT INTO resultats_tests VALUES (17, 'C2 vélo sorti de maintenance, pas encore replacé', 'Refusé', @msg);

CALL replacer_velo(@velo_b, @st_retour, @msg);
INSERT INTO resultats_tests VALUES (18, 'C4 replacer_velo : vélo B remis en station', 'OK', @msg);

CALL emprunter_velo(@ab_annuel, @velo_b, @msg);
INSERT INTO resultats_tests VALUES (19, 'C2 emprunt du vélo B replacé', 'OK', @msg);
SELECT MAX(id_trajet) INTO @t2 FROM trajets;

CALL test_ouvrir_intervention(@velo_b, @msg);
INSERT INTO resultats_tests VALUES (20, 'C4 intervention sur un vélo en cours de trajet', 'Refusé', @msg);

CALL replacer_velo(@velo_b, @st_retour, @msg);
INSERT INTO resultats_tests VALUES (21, 'C4 replacer un vélo en cours de trajet', 'Refusé', @msg);

-- « Fin avant le début » (zone d'ombre) : début placé dans le futur, comme avec
-- une horloge décalée. La restitution est refusée, le trajet reste en cours.
UPDATE trajets SET debut = NOW() + INTERVAL 1 HOUR WHERE id_trajet = @t2;
CALL restituer_velo(@t2, @st_retour, @montant, @msg);
INSERT INTO resultats_tests VALUES (22, 'C3 fin avant le début (horloge décalée)', 'Refusé', @msg);

-- ---------------------------------------------------------------------
-- 5. Bilan et état APRÈS les tests (avant remise en état)
-- ---------------------------------------------------------------------
SELECT num, test, attendu, message,
       IF(message LIKE CONCAT(attendu, '%'), 'conforme', 'NON CONFORME') AS verdict
FROM resultats_tests
ORDER BY num;
-- (22 lignes), toutes « conforme » :
--  1 OK : trajet 2495 commencé à la station 5
--  2 Refusé : abonné 10 a déjà un trajet en cours
--  3 Refusé : vélo 1 dans aucune station (en trajet ou à replacer)
--  4 Refusé : abonné 99999 inexistant
--  5 Refusé : vélo 99999 inexistant
--  6 Refusé : vélo 11 non disponible (en_maintenance)
--  7 Refusé : vélo 27 dans aucune station (en trajet ou à replacer)
--  8 Refusé : trajet 99999 inexistant
--  9 Refusé : station 99 inexistante
-- 10 Refusé : station 2 pleine (4/4), le trajet reste en cours
-- 11 OK : trajet 2495 clôturé à la station 1, 11 min, 2.00 €
-- 12 Refusé : trajet 2495 déjà clôturé le <date et heure de l'exécution>
-- 13 OK : état en_maintenance, station aucune
-- 14 Refusé : vélo 3 non disponible (en_maintenance)
-- 15 OK : état en_maintenance
-- 16 OK : état disponible, station aucune
-- 17 Refusé : vélo 3 dans aucune station (en trajet ou à replacer)
-- 18 OK : vélo 3 replacé à la station 1
-- 19 OK : trajet 2496 commencé à la station 1
-- 20 Refusé (trigger) : Intervention refusée : le vélo est en cours de trajet
-- 21 Refusé : vélo 3 en cours de trajet (utiliser restituer_velo)
-- 22 Refusé : trajet 2496 : durée nulle ou négative (fin avant le début)

SELECT COUNT(*) AS nb_tests,
       SUM(attendu = 'OK')     AS reussis_attendus,
       SUM(attendu = 'Refusé') AS refus_attendus,
       SUM(message LIKE CONCAT(attendu, '%')) AS conformes
FROM resultats_tests;
-- 22 tests : 7 réussis attendus, 15 refus attendus, 22 conformes

SELECT (SELECT COUNT(*) FROM trajets)                    AS trajets,
       (SELECT COUNT(*) FROM trajets WHERE fin IS NULL)  AS trajets_en_cours,
       (SELECT COUNT(*) FROM maintenances)               AS maintenances,
       (SELECT COUNT(*) FROM maintenances WHERE date_fin IS NULL) AS interventions_ouvertes,
       (SELECT COUNT(*) FROM velos WHERE id_station IS NOT NULL)  AS velos_en_station;
-- 2473 trajets, 1 en cours (2496), 122 maintenances, 0 intervention ouverte,
-- 27 vélos en station (vélo 1 arrivé en station 1 ; vélo 3 parti de la station 1)

SELECT v.id_velo, v.type_velo, v.etat, v.id_station
FROM velos v
WHERE v.id_velo IN (@velo_a, @velo_b, @velo_maint, @velo_sans_station)
ORDER BY v.id_velo;
-- (4 lignes) vélo 1 : disponible, station 1 ; vélo 3 : disponible, sans station
-- (en trajet) ; vélos 11 et 27 : inchangés (les refus n'ont rien modifié)

SELECT id_trajet, id_abonne, id_velo, id_station_depart, id_station_arrivee, fin, montant
FROM trajets WHERE id_trajet > @max_trajet ORDER BY id_trajet;
-- (2 lignes) 2495 : clôturé en station 1, 2.00 € ; 2496 : en cours, montant NULL

SELECT id_maintenance, id_velo, date_fin IS NULL AS ouverte, type_intervention, cout
FROM maintenances WHERE id_maintenance > @max_maint ORDER BY id_maintenance;
-- (2 lignes) 121 (freins, 40.00) et 122 (pneus, 25.00), clôturées

-- ---------------------------------------------------------------------
-- 6. Remise en état (décision S2) et vérification
-- ---------------------------------------------------------------------
DELETE FROM trajets      WHERE id_trajet      > @max_trajet;
DELETE FROM maintenances WHERE id_maintenance > @max_maint;

UPDATE velos v JOIN sauv_velos s ON s.id_velo = v.id_velo
SET v.etat = s.etat, v.id_station = s.id_station;

UPDATE stations st JOIN sauv_stations s ON s.id_station = st.id_station
SET st.capacite = s.capacite;

-- Compteurs AUTO_INCREMENT : une valeur inférieure au maximum est ramenée par
-- InnoDB à MAX(id) + 1, c'est-à-dire la valeur d'avant les tests.
ALTER TABLE trajets      AUTO_INCREMENT = 1;
ALTER TABLE maintenances AUTO_INCREMENT = 1;

DROP PROCEDURE IF EXISTS test_ouvrir_intervention;

SELECT CONCAT_WS(' | ',
  (SELECT CONCAT(COUNT(*), '/', SUM(CRC32(CONCAT_WS('#', id_velo, etat, IFNULL(id_station, '-')))))
     FROM velos),
  (SELECT CONCAT(COUNT(*), '/', SUM(CRC32(CONCAT_WS('#', id_trajet, id_abonne, id_velo,
            id_station_depart, IFNULL(id_station_arrivee, '-'), debut, IFNULL(fin, '-'),
            IFNULL(montant, '-')))))
     FROM trajets),
  (SELECT CONCAT(COUNT(*), '/', SUM(CRC32(CONCAT_WS('#', id_maintenance, id_velo, date_debut,
            IFNULL(date_fin, '-'), type_intervention, IFNULL(cout, '-')))))
     FROM maintenances),
  (SELECT CONCAT(COUNT(*), '/', SUM(CRC32(CONCAT_WS('#', id_station, capacite)))) FROM stations)
) INTO @empreinte_apres;

SELECT @empreinte_avant = @empreinte_apres AS base_identique_a_l_etat_initial,
       @empreinte_avant AS empreinte;
-- base_identique_a_l_etat_initial = 1 (empreinte
-- 40/93653944769 | 2471/5254329784482 | 120/253701641894 | 12/30352650197) ;
-- compteurs AUTO_INCREMENT revenus à 2495 (trajets) et 121 (maintenances).
