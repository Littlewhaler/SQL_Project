-- =====================================================================
--  VéloCité — Partie E (bonus) : concurrence
--  Deux abonnés tentent d'emprunter le même vélo au même instant.
--  À exécuter sur velocite_travail, après 01 à 05 (ne fait pas partie du rejeu).
--
--  Organisation du fichier :
--   1. Préparation (une session) : état de départ mémorisé, trois copies de
--      emprunter_velo, chacune avec SLEEP(10) entre la vérification de
--      disponibilité et la création du trajet :
--        - emprunter_velo_sans_for_update : nos deux FOR UPDATE retirés ;
--        - emprunter_velo_sans_verrou     : aucune lecture verrouillante ;
--        - emprunter_velo_verrou_demo     : notre version de C2, inchangée.
--   2. Déroulé des deux sessions (commandes à taper dans deux fenêtres, et
--      résultats réellement obtenus), trois expériences :
--        E1 copie 1 (FOR UPDATE retirés) ;
--        E2 copie 2 (aucun verrou), avec l'index unique de A2 ;
--        E3 copie 2 sans l'index unique : le double emprunt se produit ;
--        E4 copie 3 (notre emprunter_velo, FOR UPDATE) : le problème est résolu ;
--        E5, E6 : E3 refaite en READ COMMITTED et en SERIALIZABLE.
--   3. Remise en état (une session) et réponse sur le niveau d'isolation.
--  Chiffres et horaires : exécution réelle du 22/12/2026, graine 12507072,
--  MySQL 8.0.46, deux clients mysql lancés en parallèle.
-- =====================================================================
SET NAMES utf8mb4;
SET SQL_SAFE_UPDATES = 0;

-- ---------------------------------------------------------------------
-- 1. Préparation
-- ---------------------------------------------------------------------
-- État de départ (sert à la remise en état de la section 3) : le vélo de la
-- démonstration, sa station, et le plus grand numéro de trajet existant.
DROP TABLE IF EXISTS bonus_etat_initial;
CREATE TABLE bonus_etat_initial AS
SELECT v.id_velo, v.id_station, (SELECT MAX(id_trajet) FROM trajets) AS max_trajet
FROM velos v
WHERE v.id_velo = 1;

SELECT * FROM bonus_etat_initial;
-- +---------+------------+------------+
-- | id_velo | id_station | max_trajet |
-- +---------+------------+------------+
-- |       1 |          5 |       2494 |
-- +---------+------------+------------+

DROP PROCEDURE IF EXISTS emprunter_velo_sans_for_update;
DROP PROCEDURE IF EXISTS emprunter_velo_sans_verrou;
DROP PROCEDURE IF EXISTS emprunter_velo_verrou_demo;

DELIMITER $$

-- Copie 1 « sans verrou » au sens du sujet : texte identique à emprunter_velo
-- (04_programmation.sql), sauf les deux FOR UPDATE retirés et le SLEEP(10)
-- ajouté (lignes marquées AJOUT / RETIRÉ).
CREATE PROCEDURE emprunter_velo_sans_for_update(IN p_id_abonne INT, IN p_id_velo INT,
                                                OUT p_message VARCHAR(100))
proc: BEGIN
    DECLARE v_etat     VARCHAR(20);
    DECLARE v_station  INT;
    DECLARE v_erreur   TEXT;
    DECLARE v_attente  INT;                    -- AJOUT

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_erreur = MESSAGE_TEXT;
        ROLLBACK;
        SET p_message = LEFT(CONCAT('Refusé (erreur MySQL) : ', v_erreur), 100);
    END;

    START TRANSACTION;

    -- 1. L'abonné existe.
    IF NOT EXISTS (SELECT 1 FROM abonnes WHERE id_abonne = p_id_abonne) THEN       -- RETIRÉ : FOR UPDATE
        ROLLBACK;
        SET p_message = CONCAT('Refusé : abonné ', IFNULL(p_id_abonne, 'NULL'), ' inexistant');
        LEAVE proc;
    END IF;

    -- 2. Il n'a pas de trajet en cours.
    IF EXISTS (SELECT 1 FROM trajets WHERE id_abonne = p_id_abonne AND fin IS NULL) THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : abonné ', p_id_abonne, ' a déjà un trajet en cours');
        LEAVE proc;
    END IF;

    -- 3. Le vélo existe.
    IF NOT EXISTS (SELECT 1 FROM velos WHERE id_velo = p_id_velo) THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' inexistant');
        LEAVE proc;
    END IF;

    -- 4. Il est disponible et dans une station (lecture ordinaire).
    SELECT etat, id_station INTO v_etat, v_station
    FROM velos WHERE id_velo = p_id_velo;     -- RETIRÉ : FOR UPDATE

    IF v_etat <> 'disponible' THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo, ' non disponible (', v_etat, ')');
        LEAVE proc;
    END IF;

    IF v_station IS NULL THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo,
                               ' dans aucune station (en trajet ou à replacer)');
        LEAVE proc;
    END IF;

    -- AJOUT : fenêtre de concurrence entre la vérification de disponibilité
    -- et la création du trajet.
    SELECT SLEEP(10) INTO v_attente;

    -- 5. Tout est correct : création du trajet, puis le vélo quitte sa station.
    INSERT INTO trajets (id_abonne, id_velo, id_station_depart, debut)
    VALUES (p_id_abonne, p_id_velo, v_station, NOW());

    SET p_message = CONCAT('OK : trajet ', LAST_INSERT_ID(), ' commencé à la station ', v_station);

    UPDATE velos SET id_station = NULL WHERE id_velo = p_id_velo;

    COMMIT;
END$$

-- Copie 2, réellement sans aucun verrou : comme la copie 1, mais les contrôles
-- « IF [NOT] EXISTS (SELECT ...) » sont réécrits en SELECT ... INTO (lignes
-- MODIFIÉ). Raison (constatée en section 2, expérience E1) : dans une procédure,
-- la sous-requête d'une condition IF pose des verrous PARTAGÉS sur les lignes
-- lues, alors qu'un SELECT ... INTO est une lecture ordinaire, sans verrou.
CREATE PROCEDURE emprunter_velo_sans_verrou(IN p_id_abonne INT, IN p_id_velo INT,
                                            OUT p_message VARCHAR(100))
proc: BEGIN
    DECLARE v_etat     VARCHAR(20);
    DECLARE v_station  INT;
    DECLARE v_erreur   TEXT;
    DECLARE v_attente  INT;                    -- AJOUT
    DECLARE v_n        INT;                    -- AJOUT

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_erreur = MESSAGE_TEXT;
        ROLLBACK;
        SET p_message = LEFT(CONCAT('Refusé (erreur MySQL) : ', v_erreur), 100);
    END;

    START TRANSACTION;

    -- 1. L'abonné existe.                    -- MODIFIÉ : SELECT ... INTO
    SELECT COUNT(*) INTO v_n FROM abonnes WHERE id_abonne = p_id_abonne;
    IF v_n = 0 THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : abonné ', IFNULL(p_id_abonne, 'NULL'), ' inexistant');
        LEAVE proc;
    END IF;

    -- 2. Il n'a pas de trajet en cours.
    SELECT COUNT(*) INTO v_n                   -- MODIFIÉ : SELECT ... INTO
    FROM trajets WHERE id_abonne = p_id_abonne AND fin IS NULL;
    IF v_n > 0 THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : abonné ', p_id_abonne, ' a déjà un trajet en cours');
        LEAVE proc;
    END IF;

    -- 3. Le vélo existe.
    SELECT COUNT(*) INTO v_n FROM velos WHERE id_velo = p_id_velo;   -- MODIFIÉ
    IF v_n = 0 THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' inexistant');
        LEAVE proc;
    END IF;

    -- 4. Il est disponible et dans une station (lecture ordinaire).
    SELECT etat, id_station INTO v_etat, v_station
    FROM velos WHERE id_velo = p_id_velo;     -- RETIRÉ : FOR UPDATE

    IF v_etat <> 'disponible' THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo, ' non disponible (', v_etat, ')');
        LEAVE proc;
    END IF;

    IF v_station IS NULL THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo,
                               ' dans aucune station (en trajet ou à replacer)');
        LEAVE proc;
    END IF;

    -- AJOUT : fenêtre de concurrence entre la vérification de disponibilité
    -- et la création du trajet.
    SELECT SLEEP(10) INTO v_attente;

    -- 5. Tout est correct : création du trajet, puis le vélo quitte sa station.
    INSERT INTO trajets (id_abonne, id_velo, id_station_depart, debut)
    VALUES (p_id_abonne, p_id_velo, v_station, NOW());

    SET p_message = CONCAT('OK : trajet ', LAST_INSERT_ID(), ' commencé à la station ', v_station);

    UPDATE velos SET id_station = NULL WHERE id_velo = p_id_velo;

    COMMIT;
END$$

-- Copie 3 : NOTRE emprunter_velo (avec SELECT ... FOR UPDATE), texte identique
-- sauf le SLEEP(10) ajouté (lignes marquées AJOUT).
CREATE PROCEDURE emprunter_velo_verrou_demo(IN p_id_abonne INT, IN p_id_velo INT,
                                            OUT p_message VARCHAR(100))
proc: BEGIN
    DECLARE v_etat     VARCHAR(20);
    DECLARE v_station  INT;
    DECLARE v_erreur   TEXT;
    DECLARE v_attente  INT;                    -- AJOUT

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_erreur = MESSAGE_TEXT;
        ROLLBACK;
        SET p_message = LEFT(CONCAT('Refusé (erreur MySQL) : ', v_erreur), 100);
    END;

    START TRANSACTION;

    -- 1. L'abonné existe (et sa ligne est verrouillée).
    IF NOT EXISTS (SELECT 1 FROM abonnes WHERE id_abonne = p_id_abonne FOR UPDATE) THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : abonné ', IFNULL(p_id_abonne, 'NULL'), ' inexistant');
        LEAVE proc;
    END IF;

    -- 2. Il n'a pas de trajet en cours.
    IF EXISTS (SELECT 1 FROM trajets WHERE id_abonne = p_id_abonne AND fin IS NULL) THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : abonné ', p_id_abonne, ' a déjà un trajet en cours');
        LEAVE proc;
    END IF;

    -- 3. Le vélo existe.
    IF NOT EXISTS (SELECT 1 FROM velos WHERE id_velo = p_id_velo) THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' inexistant');
        LEAVE proc;
    END IF;

    -- 4. Il est disponible et dans une station (ligne verrouillée).
    SELECT etat, id_station INTO v_etat, v_station
    FROM velos WHERE id_velo = p_id_velo
    FOR UPDATE;

    IF v_etat <> 'disponible' THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo, ' non disponible (', v_etat, ')');
        LEAVE proc;
    END IF;

    IF v_station IS NULL THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo,
                               ' dans aucune station (en trajet ou à replacer)');
        LEAVE proc;
    END IF;

    -- AJOUT : fenêtre de concurrence entre la vérification de disponibilité
    -- et la création du trajet.
    SELECT SLEEP(10) INTO v_attente;

    -- 5. Tout est correct : création du trajet, puis le vélo quitte sa station.
    INSERT INTO trajets (id_abonne, id_velo, id_station_depart, debut)
    VALUES (p_id_abonne, p_id_velo, v_station, NOW());

    SET p_message = CONCAT('OK : trajet ', LAST_INSERT_ID(), ' commencé à la station ', v_station);

    UPDATE velos SET id_station = NULL WHERE id_velo = p_id_velo;

    COMMIT;
END$$

DELIMITER ;

-- ---------------------------------------------------------------------
-- 2. Déroulé des deux sessions (résultats réels)
-- ---------------------------------------------------------------------
-- Ouvrir deux fenêtres (mysql velocite_travail). Dans chacune :
--   SET NAMES utf8mb4;
--   CALL <procédure>(<abonné>, 1, @m);  SELECT @m;
-- Abonnés 1 (session A) et 200 (session B), sans trajet en cours ; vélo 1,
-- disponible à la station 5. Lancer B environ 2 secondes après A.
-- Pour chaque expérience : section 1 (préparation), les deux sessions, puis
-- section 3 (remise en état). Exécuté d'un bloc, le fichier prépare, ne
-- modifie aucune donnée et se remet en état.
--
-- Abonné 1 = mensuel, abonné 200 = annuel. Heures relevées par SYSDATE()
-- au moment de l'appel et au retour de CALL.
--
-- E1. Copie 1 (« sans verrou » au sens du sujet : FOR UPDATE retirés)
--   A  13:35:13  CALL emprunter_velo_sans_for_update(1, 1, @m)
--   B  13:35:15  CALL emprunter_velo_sans_for_update(200, 1, @m)
--   A  13:35:25  OK : trajet 2495 commencé à la station 5
--   B  13:35:25  Refusé (erreur MySQL) : Deadlock found when trying to get lock;
--                try restarting transaction
--   Pas de double emprunt, mais par accident. Les deux sessions ont vu le vélo
--   disponible ; chacune tient un verrou PARTAGÉ (S) sur la ligne du vélo 1,
--   posé par la sous-requête de « IF NOT EXISTS (SELECT 1 FROM velos ...) »
--   (relevé pendant le SLEEP dans performance_schema.data_locks : velos,
--   PRIMARY, S,REC_NOT_GAP, ligne 1, une fois par session). À la fin du SLEEP,
--   chacune veut le verrou EXCLUSIF (X) pour écrire : A attend que B lâche son
--   S, B attend que A lâche le sien. MySQL détecte l'interblocage (deadlock) et
--   annule la transaction de B (erreur 1213). A ne termine qu'à 13:35:25, deux
--   secondes après la fin de son SLEEP, car il attendait B.
--   Défaut : B reçoit une erreur technique au lieu d'un refus clair, et la
--   protection tient à un détail d'écriture (une condition IF), pas à un choix.
--
-- E2. Copie 2 (aucun verrou), index unique uq_trajets_un_en_cours_par_velo présent
--   A  13:35:25  CALL emprunter_velo_sans_verrou(1, 1, @m)
--   B  13:35:27  CALL emprunter_velo_sans_verrou(200, 1, @m)
--   A  13:35:35  OK : trajet 2495 commencé à la station 5
--   B  13:35:37  Refusé (erreur MySQL) : Duplicate entry '1' for key
--                'trajets.uq_trajets_un_en_cours_par_velo'
--   Aucun verrou relevé pendant le SLEEP. Les deux sessions passent tous les
--   contrôles (B lit la même photo : vélo 1 disponible, station 5). Le double
--   emprunt est arrêté au dernier moment par la contrainte de A2 (« un seul
--   trajet en cours par vélo ») : c'est le schéma, pas la procédure, qui protège.
--
-- E3. Copie 2 sans l'index unique : le problème apparaît
--   Avant : DROP INDEX uq_trajets_un_en_cours_par_velo ON trajets;
--   A  13:35:37  CALL emprunter_velo_sans_verrou(1, 1, @m)
--   B  13:35:39  CALL emprunter_velo_sans_verrou(200, 1, @m)
--   A  13:35:47  OK : trajet 2495 commencé à la station 5
--   B  13:35:49  OK : trajet 2496 commencé à la station 5
--   Résultat en base : deux trajets en cours sur le MÊME vélo 1 (2495, abonné 1
--   et 2496, abonné 200), tous deux partis de la station 5. Un vélo physique
--   ne peut pas faire deux trajets : la base est incohérente.
--   Après : section 3 (remise en état), puis
--   CREATE UNIQUE INDEX uq_trajets_un_en_cours_par_velo
--       ON trajets ((IF(fin IS NULL, id_velo, NULL)));      -- comme dans 02
--
-- E4. Copie 3 = notre emprunter_velo (SELECT ... FOR UPDATE)
--   A  13:35:49  CALL emprunter_velo_verrou_demo(1, 1, @m)
--   B  13:35:51  CALL emprunter_velo_verrou_demo(200, 1, @m)
--   A  13:35:59  OK : trajet 2495 commencé à la station 5
--   B  13:35:59  Refusé : vélo 1 dans aucune station (en trajet ou à replacer)
--   Ce qui se passe pour la seconde session : A a verrouillé la ligne du vélo 1
--   en EXCLUSIF (FOR UPDATE) avant son SLEEP. Le SELECT ... FOR UPDATE de B
--   doit prendre le même verrou : B est mis en ATTENTE (8 s, de 13:35:51 à
--   13:35:59) sans rien lire. Au COMMIT de A, le verrou est libéré ; B le
--   reçoit et lit la ligne. Une lecture verrouillante lit toujours la DERNIÈRE
--   version validée (pas la photo de début de transaction) : B voit
--   id_station = NULL, refuse proprement et ne dort jamais. Les deux emprunts
--   sont exécutés l'un APRÈS l'autre : un seul trajet, aucune erreur technique.
--   (B attend au plus innodb_lock_wait_timeout = 50 s, largement plus que 10 s.)
--
-- E5, E6. E3 refaite à d'autres niveaux d'isolation (index unique retiré,
-- puis recréé ; « SET SESSION TRANSACTION ISOLATION LEVEL ... » dans A et B)
--   READ COMMITTED  A 13:35:59 -> 13:36:09 OK trajet 2495
--                   B 13:36:01 -> 13:36:11 OK trajet 2496   => double emprunt
--   SERIALIZABLE    A 13:36:11 -> 13:36:23 OK trajet 2495
--                   B 13:36:13 -> 13:36:23 Refusé (erreur MySQL) : Deadlock ...

-- ---------------------------------------------------------------------
-- 3. Remise en état (à exécuter après chaque expérience ; sans effet sinon)
-- ---------------------------------------------------------------------
-- Supprime les trajets créés par la démonstration et remet le vélo dans sa
-- station de départ.
DELETE FROM trajets
WHERE id_trajet > (SELECT max_trajet FROM bonus_etat_initial);

UPDATE velos v JOIN bonus_etat_initial b ON b.id_velo = v.id_velo
SET v.id_station = b.id_station;

ALTER TABLE trajets AUTO_INCREMENT = 1;   -- ramené à MAX(id_trajet) + 1

SELECT (SELECT COUNT(*) FROM trajets WHERE fin IS NULL) AS trajets_en_cours,
       (SELECT id_station FROM velos WHERE id_velo = 1)  AS station_du_velo_1;
-- trajets_en_cours = 0, station_du_velo_1 = 5 (vérifié après chaque expérience)

DROP TABLE bonus_etat_initial;   -- recréée par la section 1 avant l'expérience suivante

-- ---------------------------------------------------------------------
-- 4. Niveau d'isolation
-- ---------------------------------------------------------------------
SELECT @@transaction_isolation AS niveau_isolation;
-- +------------------+
-- | niveau_isolation |
-- +------------------+
-- | REPEATABLE-READ  |
-- +------------------+
-- Le niveau d'isolation par défaut d'InnoDB est REPEATABLE READ : dans une
-- transaction, un SELECT ordinaire relit toujours la même photo des données
-- (lecture cohérente, sans verrou).
--
-- Cela ne change rien au problème, pour deux raisons.
--  1. REPEATABLE READ garantit qu'une transaction relit les mêmes valeurs, pas
--     que deux transactions ne prennent pas la même décision sur la même valeur.
--     Les deux sessions lisent « vélo disponible » avant que l'autre ait écrit :
--     E3 donne un double emprunt en REPEATABLE READ comme E5 en READ COMMITTED.
--  2. Dans notre version, c'est le verrou FOR UPDATE qui protège, et une lecture
--     verrouillante lit la dernière version validée à tous les niveaux. E4
--     refaite en READ COMMITTED : A 13:37:11 -> 13:37:21 OK trajet 2495 ;
--     B 13:37:13 -> 13:37:21 « Refusé : vélo 1 dans aucune station ».
--  SERIALIZABLE transforme les SELECT ordinaires en lectures avec verrou
--  PARTAGÉ : comme en E1, les deux sessions tiennent un S, puis s'interbloquent
--  (E6). Le double emprunt est évité, mais une session échoue sur une erreur
--  au lieu d'un refus clair, et tout le serveur verrouille davantage.
--  Conclusion : il faut verrouiller explicitement la ligne lue pour décider
--  (SELECT ... FOR UPDATE), et garder en filet de sécurité la contrainte
--  d'unicité de A2. Le niveau d'isolation n'a pas à être changé.
