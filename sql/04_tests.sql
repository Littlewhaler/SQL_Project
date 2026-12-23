-- Partie C : tests (C1 et C5)
-- A lancer juste après 04_programmation.sql
-- Les chiffres en commentaire viennent de notre base (graine 12507072, MySQL 8.0)
-- A la fin, la base est remise dans son état de départ : 05_diagnostic.sql donne les mêmes
-- chiffres, que les tests aient été joués ou non
-- Auteur : Iustin (21/12 et 22/12) ; tests 18 à 23, 25 et 27 à 31 ajoutés par Thomas (22/12) :
-- réouverture et suppression d'une intervention, replacer_velo, paramètres NULL, refus du trigger

SET NAMES utf8mb4;
SET SQL_SAFE_UPDATES = 0;


-- C1 : tests de tarif_trajet
-- « attendu » est calculé à la main avec la grille du sujet (4.2)
-- <=> compare aussi les NULL : NULL <=> NULL vaut 1, alors que NULL = NULL vaut NULL
DROP TEMPORARY TABLE IF EXISTS tests_tarif;
CREATE TEMPORARY TABLE tests_tarif (
    num         INT PRIMARY KEY,
    duree       INT,
    formule     VARCHAR(10),
    type_velo   VARCHAR(15),
    attendu     DECIMAL(6,2),
    explication VARCHAR(80)
);

INSERT INTO tests_tarif VALUES
-- cas limites demandés par le sujet
( 1,  10, 'ticket',  'classique',  1.00, 'ticket : 10 min = 1 tranche'),
( 2,  11, 'ticket',  'classique',  2.00, 'ticket : 11 min = 2 tranches entamées'),
( 3,  30, 'mensuel', 'classique',  0.00, 'mensuel : 30 min encore gratuites'),
( 4,  31, 'mensuel', 'classique',  0.50, 'mensuel : 1 min payante = 1 tranche'),
( 5,  45, 'annuel',  'classique',  0.00, 'annuel : 45 min encore gratuites'),
( 6,  46, 'annuel',  'classique',  0.50, 'annuel : 1 min payante = 1 tranche'),
( 7,  20, 'mensuel', 'electrique', 0.50, 'électrique en période gratuite : supplément seul'),
( 8,  46, 'annuel',  'electrique', 1.00, '1 tranche + supplément'),
( 9,   1, 'ticket',  'classique',  1.00, 'ticket : 1 min = 1 tranche (pas de gratuité)'),
-- plafond de 15,00 €
(10, 140, 'ticket',  'electrique', 14.50, '14 tranches + 0,50 : juste sous le plafond'),
(11, 150, 'ticket',  'classique',  15.00, '15 tranches = 15,00 : pile le plafond'),
(12, 145, 'ticket',  'electrique', 15.00, '15 + 0,50 = 15,50 -> plafonné'),
(13, 600, 'ticket',  'classique',  15.00, '60 tranches -> plafonné'),
(14, 331, 'mensuel', 'electrique', 15.00, '31 x 0,50 + 0,50 = 16,00 -> plafonné'),
-- entrées invalides : NULL attendu (journal D-13)
(15,   0, 'ticket',  'classique',  NULL, 'durée nulle'),
(16,  -5, 'mensuel', 'classique',  NULL, 'durée négative'),
(17, NULL, 'annuel', 'classique',  NULL, 'durée inconnue'),
(18,  20, 'hebdo',   'classique',  NULL, 'formule inconnue'),
(19,  20, NULL,      'classique',  NULL, 'formule absente'),
(20,  20, 'ticket',  'trottinette', NULL, 'type de vélo inconnu'),
-- collation insensible à la casse et aux accents
(21,  31, 'Mensuel', 'Électrique', 1.00, 'casse et accent ignorés : 0,50 + 0,50');

SELECT num, duree, formule, type_velo, attendu,
tarif_trajet(duree, formule, type_velo) AS obtenu,
attendu <=> tarif_trajet(duree, formule, type_velo) AS ok,
explication
FROM tests_tarif
ORDER BY num;
-- 21 lignes, ok = 1 partout

SELECT COUNT(*) AS nb_tests, SUM(attendu <=> tarif_trajet(duree, formule, type_velo)) AS nb_reussis
FROM tests_tarif;
-- 21 tests, 21 réussis


-- C5 : scénario de test de C2, C3 et C4

-- 1. on choisit les abonnés, vélos et stations du test par des requêtes
-- avec une autre graine, il peut manquer un vélo en maintenance ou un vélo disponible sans
-- station : on en fabrique un après la sauvegarde de l'état (section 2), remis à la fin
-- un abonné ticket (pas de minutes gratuites, on voit bien le montant) et un abonné annuel
SELECT MIN(id_abonne) INTO @ab_ticket FROM abonnes WHERE formule = 'ticket';
SELECT MIN(id_abonne) INTO @ab_annuel FROM abonnes WHERE formule = 'annuel';
-- vélo A : classique, disponible, dans une station ; vélo B : un autre vélo disponible en station
SELECT MIN(id_velo) INTO @velo_a FROM velos
WHERE etat = 'disponible' AND type_velo = 'classique' AND id_station IS NOT NULL;
SELECT MIN(id_velo) INTO @velo_b FROM velos
WHERE etat = 'disponible' AND id_station IS NOT NULL AND id_velo <> @velo_a;
-- un vélo en maintenance et un vélo disponible sans station (cas refusés)
SELECT MIN(id_velo) INTO @velo_maint FROM velos WHERE etat = 'en_maintenance';
SELECT MIN(id_velo) INTO @velo_sans_station FROM velos WHERE etat = 'disponible' AND id_station IS NULL;
-- station de retour : celle qui a le plus de places libres
SELECT s.id_station INTO @st_retour FROM stations s
LEFT JOIN velos v ON v.id_station = s.id_station
GROUP BY s.id_station, s.capacite
ORDER BY s.capacite - COUNT(v.id_velo) DESC, s.id_station
LIMIT 1;
-- station qu'on rendra pleine pour un test : une autre station qui a au moins un vélo
SELECT MIN(id_station) INTO @st_pleine FROM velos
WHERE id_station IS NOT NULL AND id_station <> @st_retour;

SELECT @ab_ticket, @ab_annuel, @velo_a, @velo_b, @velo_maint, @velo_sans_station, @st_retour, @st_pleine;
-- abonné ticket 10, abonné annuel 2, vélo A 1, vélo B 3, vélo en maintenance 11,
-- vélo sans station 27, station de retour 1 (Gare Centrale), station pleine 2 (Place du Marché)


-- 2. état AVANT : on garde une copie de ce que les tests vont modifier
SELECT MAX(id_trajet) INTO @max_trajet FROM trajets;
SELECT MAX(id_maintenance) INTO @max_maint FROM maintenances;
DROP TEMPORARY TABLE IF EXISTS sauv_velos;
CREATE TEMPORARY TABLE sauv_velos AS SELECT id_velo, etat, id_station FROM velos;
DROP TEMPORARY TABLE IF EXISTS sauv_stations;
CREATE TEMPORARY TABLE sauv_stations AS SELECT id_station, capacite FROM stations;

-- cas qui peuvent manquer avec une autre graine (rien à faire avec la nôtre : vélos 11 et 27)
SELECT MIN(id_velo) INTO @velo_libre FROM velos
WHERE etat = 'disponible' AND id_station IS NOT NULL AND id_velo NOT IN (@velo_a, @velo_b);
UPDATE velos SET etat = 'en_maintenance', id_station = NULL
WHERE @velo_maint IS NULL AND id_velo = @velo_libre;
SET @velo_maint = IFNULL(@velo_maint, @velo_libre);
SELECT MIN(id_velo) INTO @velo_libre FROM velos
WHERE etat = 'disponible' AND id_station IS NOT NULL AND id_velo NOT IN (@velo_a, @velo_b);
UPDATE velos SET id_station = NULL
WHERE @velo_sans_station IS NULL AND id_velo = @velo_libre;
SET @velo_sans_station = IFNULL(@velo_sans_station, @velo_libre);

SELECT (SELECT COUNT(*) FROM trajets) AS trajets,
(SELECT COUNT(*) FROM trajets WHERE fin IS NULL) AS trajets_en_cours,
(SELECT COUNT(*) FROM maintenances) AS maintenances,
(SELECT COUNT(*) FROM maintenances WHERE date_fin IS NULL) AS interventions_ouvertes,
(SELECT COUNT(*) FROM velos WHERE id_station IS NOT NULL) AS velos_en_station;
-- 2471 trajets, 0 en cours, 120 maintenances, 0 intervention ouverte, 28 vélos en station

SELECT id_velo, type_velo, etat, id_station FROM velos
WHERE id_velo IN (@velo_a, @velo_b, @velo_maint, @velo_sans_station)
ORDER BY id_velo;
-- 4 lignes : vélo 1 disponible en station 5, vélo 3 disponible en station 1,
-- vélo 11 en_maintenance sans station, vélo 27 disponible sans station (journal D-01)

-- chaque appel est rangé dans cette table avec ce qu'on attend : 'OK' ou 'Refusé'
DROP TEMPORARY TABLE IF EXISTS resultats_tests;
CREATE TEMPORARY TABLE resultats_tests (
    num     INT PRIMARY KEY,
    test    VARCHAR(90),
    attendu VARCHAR(10),
    message VARCHAR(120)
);


-- 3. C2 : emprunter_velo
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

SELECT t.id_trajet, t.id_abonne, t.id_velo, t.id_station_depart, t.fin, v.etat, v.id_station
FROM trajets t JOIN velos v ON v.id_velo = t.id_velo
WHERE t.id_trajet = @t1;
-- 1 ligne : trajet 2495, abonné 10, vélo 1, départ station 5, fin NULL ;
-- le vélo 1 est disponible mais sans station (il roule)


-- 4. C3 : restituer_velo
-- pour ne pas attendre, on recule le début du trajet de 630 s (10 min 30 s)
-- en minutes entamées ça fait 11 min, donc 2 tranches = 2,00 € en ticket
-- (avec TIMESTAMPDIFF(MINUTE) on aurait 10 min et 1,00 €)
UPDATE trajets SET debut = NOW() - INTERVAL 630 SECOND WHERE id_trajet = @t1;

CALL restituer_velo(99999, @st_retour, @montant, @msg);
INSERT INTO resultats_tests VALUES (8, 'C3 trajet inexistant', 'Refusé', @msg);

CALL restituer_velo(@t1, 99, @montant, @msg);
INSERT INTO resultats_tests VALUES (9, 'C3 station inexistante', 'Refusé', @msg);

-- station pleine : on met sa capacité au nombre de vélos présents (remise à la fin)
UPDATE stations s
SET s.capacite = (SELECT COUNT(*) FROM velos v WHERE v.id_station = s.id_station)
WHERE s.id_station = @st_pleine;

CALL restituer_velo(@t1, @st_pleine, @montant, @msg);
INSERT INTO resultats_tests VALUES (10, 'C3 station pleine (le trajet reste en cours)', 'Refusé', @msg);

SELECT id_trajet, fin, id_station_arrivee, montant FROM trajets WHERE id_trajet = @t1;
-- 1 ligne : trajet 2495, fin NULL, arrivée NULL, montant NULL (rien n'a changé)

CALL restituer_velo(@t1, @st_retour, @montant, @msg);
INSERT INTO resultats_tests VALUES (11, 'C3 restitution normale (10 min 30 s, ticket : 2,00 €)', 'OK', @msg);
SELECT @montant;
-- 2.00

CALL restituer_velo(@t1, @st_retour, @montant, @msg);
INSERT INTO resultats_tests VALUES (12, 'C3 trajet déjà clôturé', 'Refusé', @msg);

SELECT t.id_trajet, t.id_station_depart, t.id_station_arrivee,
TIMESTAMPDIFF(SECOND, t.debut, t.fin) AS duree_s, t.montant, v.etat, v.id_station
FROM trajets t JOIN velos v ON v.id_velo = t.id_velo
WHERE t.id_trajet = @t1;
-- 1 ligne : trajet 2495, départ 5, arrivée 1, 630 s, 2.00 € ; vélo 1 disponible en station 1


-- 5. C4 : triggers sur maintenances
-- ouverture d'une intervention sur le vélo B
INSERT INTO maintenances (id_velo, date_debut, date_fin, type_intervention, cout)
VALUES (@velo_b, CURDATE(), NULL, 'freins', NULL);
SET @m1 = LAST_INSERT_ID();
SELECT CONCAT('état ', etat, ', station ', IFNULL(id_station, 'aucune')) INTO @msg
FROM velos WHERE id_velo = @velo_b;
INSERT INTO resultats_tests VALUES (13, 'C4 ouverture : vélo B en_maintenance, sans station', 'OK',
IF(@msg = 'état en_maintenance, station aucune', CONCAT('OK : ', @msg), @msg));

CALL emprunter_velo(@ab_annuel, @velo_b, @msg);
INSERT INTO resultats_tests VALUES (14, 'C2 vélo en maintenance (mis par le trigger)', 'Refusé', @msg);

-- une deuxième intervention ouverte, puis on clôture la première : il en reste une ouverte
INSERT INTO maintenances (id_velo, date_debut, date_fin, type_intervention, cout)
VALUES (@velo_b, CURDATE(), NULL, 'pneus', NULL);
SET @m2 = LAST_INSERT_ID();
UPDATE maintenances SET date_fin = CURDATE(), cout = 40.00 WHERE id_maintenance = @m1;
SELECT CONCAT('état ', etat) INTO @msg FROM velos WHERE id_velo = @velo_b;
INSERT INTO resultats_tests VALUES (15, 'C4 clôture, une autre intervention ouverte : reste en_maintenance', 'OK',
IF(@msg = 'état en_maintenance', CONCAT('OK : ', @msg), @msg));

-- clôture de la dernière : disponible, sans station (journal D-01 et D-17)
UPDATE maintenances SET date_fin = CURDATE(), cout = 25.00 WHERE id_maintenance = @m2;
SELECT CONCAT('état ', etat, ', station ', IFNULL(id_station, 'aucune')) INTO @msg
FROM velos WHERE id_velo = @velo_b;
INSERT INTO resultats_tests VALUES (16, 'C4 dernière clôture : disponible, sans station', 'OK',
IF(@msg = 'état disponible, station aucune', CONCAT('OK : ', @msg), @msg));

CALL emprunter_velo(@ab_annuel, @velo_b, @msg);
INSERT INTO resultats_tests VALUES (17, 'C2 vélo sorti de maintenance, pas encore remis en station', 'Refusé', @msg);

-- réouverture de la dernière intervention (date_fin remise à NULL) : de nouveau en_maintenance
UPDATE maintenances SET date_fin = NULL WHERE id_maintenance = @m2;
SELECT CONCAT('état ', etat, ', station ', IFNULL(id_station, 'aucune')) INTO @msg
FROM velos WHERE id_velo = @velo_b;
INSERT INTO resultats_tests VALUES (18, 'C4 réouverture : de nouveau en_maintenance', 'OK',
IF(@msg = 'état en_maintenance, station aucune', CONCAT('OK : ', @msg), @msg));

CALL replacer_velo(@velo_b, @st_retour, @msg);
INSERT INTO resultats_tests VALUES (19, 'C4 replacer un vélo encore en maintenance', 'Refusé', @msg);

-- nouvelle clôture : disponible, sans station
UPDATE maintenances SET date_fin = CURDATE() WHERE id_maintenance = @m2;
SELECT CONCAT('état ', etat, ', station ', IFNULL(id_station, 'aucune')) INTO @msg
FROM velos WHERE id_velo = @velo_b;
INSERT INTO resultats_tests VALUES (20, 'C4 nouvelle clôture : disponible, sans station', 'OK',
IF(@msg = 'état disponible, station aucune', CONCAT('OK : ', @msg), @msg));

-- replacer_velo : l'équipe remet le vélo dans une station non pleine
CALL replacer_velo(@velo_b, @st_pleine, @msg);
INSERT INTO resultats_tests VALUES (21, 'C4 replacer dans une station pleine', 'Refusé', @msg);

CALL replacer_velo(@velo_a, @st_retour, @msg);
INSERT INTO resultats_tests VALUES (22, 'C4 replacer un vélo déjà en station', 'Refusé', @msg);

CALL replacer_velo(@velo_b, @st_retour, @msg);
INSERT INTO resultats_tests VALUES (23, 'C4 replacer le vélo B dans la station de retour', 'OK', @msg);

-- il peut de nouveau être emprunté
CALL emprunter_velo(@ab_annuel, @velo_b, @msg);
INSERT INTO resultats_tests VALUES (24, 'C2 emprunt du vélo B remis en station', 'OK', @msg);
SELECT MAX(id_trajet) INTO @t2 FROM trajets;

CALL replacer_velo(@velo_b, @st_retour, @msg);
INSERT INTO resultats_tests VALUES (25, 'C4 replacer un vélo en cours de trajet', 'Refusé', @msg);

-- intervention sur un vélo en cours de trajet : le trigger la refuse avec une erreur (SIGNAL).
-- Lancée directement, l'erreur arrêterait le client mysql (et le rejeu) : une petite procédure
-- de test l'intercepte (handler) et range le message d'erreur (test 30).

-- fin avant le début (zone d'ombre du sujet) : on met le début dans le futur, comme avec
-- une horloge décalée ; la restitution est refusée et le trajet reste en cours
UPDATE trajets SET debut = NOW() + INTERVAL 1 HOUR WHERE id_trajet = @t2;
CALL restituer_velo(@t2, @st_retour, @montant, @msg);
INSERT INTO resultats_tests VALUES (26, 'C3 fin avant le début (horloge décalée)', 'Refusé', @msg);


-- paramètres NULL : message explicite (et non NULL) ; rien n'est modifié
CALL emprunter_velo(NULL, @velo_a, @msg);
INSERT INTO resultats_tests VALUES (27, 'C2 abonné NULL', 'Refusé', @msg);

CALL restituer_velo(NULL, @st_retour, @montant, @msg);
INSERT INTO resultats_tests VALUES (28, 'C3 trajet NULL', 'Refusé', @msg);

CALL replacer_velo(NULL, @st_retour, @msg);
INSERT INTO resultats_tests VALUES (29, 'C4 replacer un vélo NULL', 'Refusé', @msg);

-- trigger d'ouverture sur un vélo en cours de trajet (vélo B, trajet @t2)
DROP PROCEDURE IF EXISTS test_ouvrir_intervention;
DELIMITER $$
CREATE PROCEDURE test_ouvrir_intervention(IN p_id_velo INT, OUT p_message VARCHAR(120))
BEGIN
    DECLARE v_erreur VARCHAR(100);
    -- si l'INSERT échoue, on récupère le texte de l'erreur au lieu de tout arrêter
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_erreur = MESSAGE_TEXT;
        SET p_message = CONCAT('Refusé : ', v_erreur);
    END;

    INSERT INTO maintenances (id_velo, date_debut, date_fin, type_intervention, cout)
    VALUES (p_id_velo, CURDATE(), NULL, 'revision', NULL);
    SET p_message = CONCAT('OK : intervention ', LAST_INSERT_ID(), ' ouverte');
END$$
DELIMITER ;

CALL test_ouvrir_intervention(@velo_b, @msg);
INSERT INTO resultats_tests VALUES (30, 'C4 intervention sur un vélo en cours de trajet', 'Refusé', @msg);
DROP PROCEDURE test_ouvrir_intervention;

-- suppression d'une intervention encore ouverte (vélo A, revenu en station 1 au test 11)
INSERT INTO maintenances (id_velo, date_debut, date_fin, type_intervention, cout)
VALUES (@velo_a, CURDATE(), NULL, 'batterie', NULL);
SET @m3 = LAST_INSERT_ID();
DELETE FROM maintenances WHERE id_maintenance = @m3;
SELECT CONCAT('état ', etat, ', station ', IFNULL(id_station, 'aucune')) INTO @msg
FROM velos WHERE id_velo = @velo_a;
INSERT INTO resultats_tests VALUES (31, 'C4 suppression d''une intervention ouverte : disponible, sans station', 'OK',
IF(@msg = 'état disponible, station aucune', CONCAT('OK : ', @msg), @msg));


-- 6. bilan et état APRÈS les tests
SELECT num, test, attendu, message,
IF(message LIKE CONCAT(attendu, '%'), 'conforme', 'NON CONFORME') AS verdict
FROM resultats_tests
ORDER BY num;
-- 31 lignes, toutes conformes :
--  1 OK : trajet 2495 commencé à la station 5
--  2 Refusé : abonné 10 a déjà un trajet en cours
--  3 Refusé : vélo 1 dans aucune station
--  4 Refusé : abonné 99999 inexistant
--  5 Refusé : vélo 99999 inexistant
--  6 Refusé : vélo 11 non disponible (en_maintenance)
--  7 Refusé : vélo 27 dans aucune station
--  8 Refusé : trajet 99999 inexistant
--  9 Refusé : station 99 inexistante
-- 10 Refusé : station 2 pleine (4/4), le trajet reste en cours
-- 11 OK : trajet 2495 clôturé à la station 1, 11 min, 2.00 €
-- 12 Refusé : trajet 2495 déjà clôturé le <date et heure de l'exécution>
-- 13 OK : état en_maintenance, station aucune
-- 14 Refusé : vélo 3 non disponible (en_maintenance)
-- 15 OK : état en_maintenance
-- 16 OK : état disponible, station aucune
-- 17 Refusé : vélo 3 dans aucune station
-- 18 OK : état en_maintenance, station aucune
-- 19 Refusé : vélo 3 non disponible (en_maintenance)
-- 20 OK : état disponible, station aucune
-- 21 Refusé : station 2 pleine (4/4)
-- 22 Refusé : vélo 1 déjà en station 1
-- 23 OK : vélo 3 replacé à la station 1
-- 24 OK : trajet 2496 commencé à la station 1
-- 25 Refusé : vélo 3 en cours de trajet (à restituer)
-- 26 Refusé : trajet 2496 : fin avant le début
-- 27 Refusé : abonné NULL inexistant
-- 28 Refusé : trajet NULL inexistant
-- 29 Refusé : vélo NULL inexistant
-- 30 Refusé : Intervention refusée : le vélo est en cours de trajet
-- 31 OK : état disponible, station aucune

SELECT COUNT(*) AS nb_tests, SUM(attendu = 'OK') AS ok_attendus, SUM(attendu = 'Refusé') AS refus_attendus,
SUM(message LIKE CONCAT(attendu, '%')) AS conformes
FROM resultats_tests;
-- 31 tests : 10 OK attendus, 21 refus attendus, 31 conformes

SELECT (SELECT COUNT(*) FROM trajets) AS trajets,
(SELECT COUNT(*) FROM trajets WHERE fin IS NULL) AS trajets_en_cours,
(SELECT COUNT(*) FROM maintenances) AS maintenances,
(SELECT COUNT(*) FROM maintenances WHERE date_fin IS NULL) AS interventions_ouvertes,
(SELECT COUNT(*) FROM velos WHERE id_station IS NOT NULL) AS velos_en_station;
-- 2473 trajets, 1 en cours (2496), 122 maintenances, 0 intervention ouverte, 26 vélos en station

SELECT id_trajet, id_abonne, id_velo, id_station_depart, id_station_arrivee, fin, montant
FROM trajets WHERE id_trajet > @max_trajet ORDER BY id_trajet;
-- 2 lignes : 2495 clôturé en station 1, 2.00 € ; 2496 en cours, montant NULL

SELECT id_maintenance, id_velo, date_fin, type_intervention, cout
FROM maintenances WHERE id_maintenance > @max_maint ORDER BY id_maintenance;
-- 2 lignes : 121 (freins, 40.00) et 122 (pneus, 25.00), clôturées


-- 7. remise en état de la base
DELETE FROM trajets WHERE id_trajet > @max_trajet;
DELETE FROM maintenances WHERE id_maintenance > @max_maint;

UPDATE velos v JOIN sauv_velos s ON s.id_velo = v.id_velo
SET v.etat = s.etat, v.id_station = s.id_station;

UPDATE stations st JOIN sauv_stations s ON s.id_station = st.id_station
SET st.capacite = s.capacite;

-- compteurs AUTO_INCREMENT : une valeur trop petite est remplacée par MAX(id) + 1,
-- donc on revient à la valeur d'avant les tests
ALTER TABLE trajets AUTO_INCREMENT = 1;
ALTER TABLE maintenances AUTO_INCREMENT = 1;

-- vérification : plus aucune différence avec la copie de départ
SELECT (SELECT COUNT(*) FROM trajets) AS trajets,
(SELECT COUNT(*) FROM maintenances) AS maintenances,
(SELECT COUNT(*) FROM velos v JOIN sauv_velos s ON s.id_velo = v.id_velo
 WHERE NOT (v.etat <=> s.etat AND v.id_station <=> s.id_station)) AS velos_differents,
(SELECT COUNT(*) FROM stations st JOIN sauv_stations s ON s.id_station = st.id_station
 WHERE st.capacite <> s.capacite) AS stations_differentes;
-- 2471 trajets, 120 maintenances, 0 vélo différent, 0 station différente
