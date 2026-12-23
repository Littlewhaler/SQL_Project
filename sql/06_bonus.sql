-- =====================================================================
--  VéloCité — Partie E (bonus) : concurrence
--  Deux abonnés tentent d'emprunter le même vélo au même instant.
--  À exécuter sur velocite_travail, après 01 à 05 (ne fait pas partie du rejeu).
--
--  Organisation du fichier :
--   1. Préparation (une session) : état de départ mémorisé et trois copies de
--      emprunter_velo, chacune avec SLEEP(10) entre la vérification de
--      disponibilité et la création du trajet :
--        - emprunter_velo_sans_verrou : nos deux FOR UPDATE retirés ;
--        - emprunter_velo_verrou_demo : notre version de C2, inchangée ;
--        - emprunter_velo_if_exists   : copie 1 écrite avec IF EXISTS (remarque).
--   2. Déroulé des deux sessions (commandes à taper dans deux fenêtres et
--      résultats réellement obtenus) :
--        E1 copie 1, avec l'index unique de A2 : arrêtée par l'index ;
--        E2 copie 1 sans l'index unique : le double emprunt se produit ;
--        E3 copie 2 (notre emprunter_velo, FOR UPDATE) : problème résolu ;
--        E4, E5 : E2 refaite en READ COMMITTED et en SERIALIZABLE ;
--        E6 : E3 refaite en READ COMMITTED ;
--        E7 (remarque) : copie 3, verrou caché posé par IF EXISTS.
--   3. Remise en état.   4. Réponse sur le niveau d'isolation.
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

DROP PROCEDURE IF EXISTS emprunter_velo_if_exists;
DROP PROCEDURE IF EXISTS emprunter_velo_sans_verrou;
DROP PROCEDURE IF EXISTS emprunter_velo_verrou_demo;

DELIMITER $$

-- Copie 1, « sans verrou » : texte identique à emprunter_velo (04_programmation.sql),
-- sauf les deux FOR UPDATE et le handler d'erreur retirés, et le SLEEP(10) ajouté
-- (lignes RETIRÉ / AJOUT). Sans handler, une erreur MySQL s'affiche telle quelle : on
-- voit ainsi laquelle se produit (avec le handler, B recevrait seulement « Refusé :
-- erreur MySQL imprévue, rien n'est modifié »).
-- Ses vérifications sont des SELECT COUNT(*) INTO : des lectures ordinaires qui, en
-- REPEATABLE READ, lisent une « photo » des données et ne posent AUCUN verrou.
CREATE PROCEDURE emprunter_velo_sans_verrou(IN p_id_abonne INT, IN p_id_velo INT, OUT p_message VARCHAR(100))
BEGIN
    DECLARE v_nb_abonnes INT;
    DECLARE v_nb_en_cours INT;
    DECLARE v_nb_velos INT;
    DECLARE v_etat VARCHAR(20);
    DECLARE v_station INT;
    DECLARE v_attente INT;                                   -- AJOUT

    -- RETIRÉ : le handler d'erreur de C2, pour voir l'erreur MySQL brute (1062, 1213)

    START TRANSACTION;

    SELECT COUNT(*) INTO v_nb_abonnes FROM abonnes WHERE id_abonne = p_id_abonne;   -- RETIRÉ : FOR UPDATE
    SELECT COUNT(*) INTO v_nb_en_cours FROM trajets WHERE id_abonne = p_id_abonne AND fin IS NULL;
    SELECT COUNT(*) INTO v_nb_velos FROM velos WHERE id_velo = p_id_velo;

    IF v_nb_velos = 1 THEN
        SELECT etat, id_station INTO v_etat, v_station
        FROM velos WHERE id_velo = p_id_velo;                 -- RETIRÉ : FOR UPDATE
    END IF;

    -- AJOUT : fenêtre de concurrence entre la vérification de disponibilité
    -- et la création du trajet
    SELECT SLEEP(10) INTO v_attente;

    IF v_nb_abonnes = 0 THEN
        SET p_message = CONCAT('Refusé : abonné ', IFNULL(p_id_abonne, 'NULL'), ' inexistant');
    ELSEIF v_nb_en_cours > 0 THEN
        SET p_message = CONCAT('Refusé : abonné ', IFNULL(p_id_abonne, 'NULL'), ' a déjà un trajet en cours');
    ELSEIF v_nb_velos = 0 THEN
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' inexistant');
    ELSEIF v_etat <> 'disponible' THEN
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' non disponible (', v_etat, ')');
    ELSEIF v_station IS NULL THEN
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' dans aucune station');
    ELSE
        -- tout est bon : on crée le trajet puis le vélo quitte sa station
        INSERT INTO trajets (id_abonne, id_velo, id_station_depart, debut)
        VALUES (p_id_abonne, p_id_velo, v_station, NOW());
        SET p_message = CONCAT('OK : trajet ', LAST_INSERT_ID(), ' commencé à la station ', v_station);
        UPDATE velos SET id_station = NULL WHERE id_velo = p_id_velo;
    END IF;

    IF p_message LIKE 'OK%' THEN
        COMMIT;
    ELSE
        ROLLBACK;
    END IF;
END$$

-- Copie 2 : NOTRE emprunter_velo (SELECT ... FOR UPDATE sur l'abonné et sur le vélo),
-- texte identique sauf le SLEEP(10) ajouté (lignes AJOUT).
CREATE PROCEDURE emprunter_velo_verrou_demo(IN p_id_abonne INT, IN p_id_velo INT, OUT p_message VARCHAR(100))
BEGIN
    DECLARE v_nb_abonnes INT;
    DECLARE v_nb_en_cours INT;
    DECLARE v_nb_velos INT;
    DECLARE v_etat VARCHAR(20);
    DECLARE v_station INT;
    DECLARE v_attente INT;                                   -- AJOUT

    -- erreur MySQL imprévue (par exemple une contrainte de A2) : on annule tout et on renvoie un
    -- message au lieu de s'arrêter en laissant la transaction ouverte
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_message = 'Refusé : erreur MySQL imprévue, rien n''est modifié';
    END;

    START TRANSACTION;

    SELECT COUNT(*) INTO v_nb_abonnes FROM abonnes WHERE id_abonne = p_id_abonne FOR UPDATE;
    SELECT COUNT(*) INTO v_nb_en_cours FROM trajets WHERE id_abonne = p_id_abonne AND fin IS NULL;
    SELECT COUNT(*) INTO v_nb_velos FROM velos WHERE id_velo = p_id_velo;

    IF v_nb_velos = 1 THEN
        SELECT etat, id_station INTO v_etat, v_station
        FROM velos WHERE id_velo = p_id_velo
        FOR UPDATE;
    END IF;

    -- AJOUT : fenêtre de concurrence entre la vérification de disponibilité
    -- et la création du trajet
    SELECT SLEEP(10) INTO v_attente;

    IF v_nb_abonnes = 0 THEN
        SET p_message = CONCAT('Refusé : abonné ', IFNULL(p_id_abonne, 'NULL'), ' inexistant');
    ELSEIF v_nb_en_cours > 0 THEN
        SET p_message = CONCAT('Refusé : abonné ', IFNULL(p_id_abonne, 'NULL'), ' a déjà un trajet en cours');
    ELSEIF v_nb_velos = 0 THEN
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' inexistant');
    ELSEIF v_etat <> 'disponible' THEN
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' non disponible (', v_etat, ')');
    ELSEIF v_station IS NULL THEN
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' dans aucune station');
    ELSE
        -- tout est bon : on crée le trajet puis le vélo quitte sa station
        INSERT INTO trajets (id_abonne, id_velo, id_station_depart, debut)
        VALUES (p_id_abonne, p_id_velo, v_station, NOW());
        SET p_message = CONCAT('OK : trajet ', LAST_INSERT_ID(), ' commencé à la station ', v_station);
        UPDATE velos SET id_station = NULL WHERE id_velo = p_id_velo;
    END IF;

    IF p_message LIKE 'OK%' THEN
        COMMIT;
    ELSE
        ROLLBACK;
    END IF;
END$$

-- Copie 3 (remarque, expérience E7) : la copie 1, avec la vérification « le vélo existe »
-- écrite IF EXISTS (SELECT ...) au lieu de SELECT COUNT(*) INTO (lignes MODIFIÉ).
CREATE PROCEDURE emprunter_velo_if_exists(IN p_id_abonne INT, IN p_id_velo INT, OUT p_message VARCHAR(100))
BEGIN
    DECLARE v_nb_abonnes INT;
    DECLARE v_nb_en_cours INT;
    DECLARE v_nb_velos INT;
    DECLARE v_etat VARCHAR(20);
    DECLARE v_station INT;
    DECLARE v_attente INT;                                   -- AJOUT

    -- RETIRÉ : le handler d'erreur de C2, pour voir l'erreur MySQL brute (1062, 1213)

    START TRANSACTION;

    SELECT COUNT(*) INTO v_nb_abonnes FROM abonnes WHERE id_abonne = p_id_abonne;   -- RETIRÉ : FOR UPDATE
    SELECT COUNT(*) INTO v_nb_en_cours FROM trajets WHERE id_abonne = p_id_abonne AND fin IS NULL;
    -- MODIFIÉ : la même vérification écrite avec IF EXISTS au lieu de SELECT COUNT(*) INTO
    IF EXISTS (SELECT 1 FROM velos WHERE id_velo = p_id_velo) THEN
        SET v_nb_velos = 1;
    ELSE
        SET v_nb_velos = 0;
    END IF;

    IF v_nb_velos = 1 THEN
        SELECT etat, id_station INTO v_etat, v_station
        FROM velos WHERE id_velo = p_id_velo;                 -- RETIRÉ : FOR UPDATE
    END IF;

    -- AJOUT : fenêtre de concurrence entre la vérification de disponibilité
    -- et la création du trajet
    SELECT SLEEP(10) INTO v_attente;

    IF v_nb_abonnes = 0 THEN
        SET p_message = CONCAT('Refusé : abonné ', IFNULL(p_id_abonne, 'NULL'), ' inexistant');
    ELSEIF v_nb_en_cours > 0 THEN
        SET p_message = CONCAT('Refusé : abonné ', IFNULL(p_id_abonne, 'NULL'), ' a déjà un trajet en cours');
    ELSEIF v_nb_velos = 0 THEN
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' inexistant');
    ELSEIF v_etat <> 'disponible' THEN
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' non disponible (', v_etat, ')');
    ELSEIF v_station IS NULL THEN
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' dans aucune station');
    ELSE
        -- tout est bon : on crée le trajet puis le vélo quitte sa station
        INSERT INTO trajets (id_abonne, id_velo, id_station_depart, debut)
        VALUES (p_id_abonne, p_id_velo, v_station, NOW());
        SET p_message = CONCAT('OK : trajet ', LAST_INSERT_ID(), ' commencé à la station ', v_station);
        UPDATE velos SET id_station = NULL WHERE id_velo = p_id_velo;
    END IF;

    IF p_message LIKE 'OK%' THEN
        COMMIT;
    ELSE
        ROLLBACK;
    END IF;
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
-- à l'appel de CALL et après son retour.
--
-- E1. Copie 1 (« sans verrou »), index unique uq_trajets_un_en_cours_par_velo présent
--   A  21:19:19  CALL emprunter_velo_sans_verrou(1, 1, @m)
--   B  21:19:21  CALL emprunter_velo_sans_verrou(200, 1, @m)
--   A  21:19:29  OK : trajet 2495 commencé à la station 5
--   B  (fin de son SLEEP)  ERROR 1062 (23000): Duplicate entry '1' for key
--                'trajets.uq_trajets_un_en_cours_par_velo'
--   Pendant le SLEEP, performance_schema.data_locks ne montre AUCUN verrou sur
--   les lignes des abonnés et du vélo : B a lu la même photo que A (vélo 1
--   disponible, station 5) et passe toutes les vérifications. Le double emprunt
--   n'est arrêté qu'au dernier moment, par la contrainte de A2 (« un seul trajet
--   en cours par vélo ») : c'est le schéma qui protège, pas la procédure, et B
--   reçoit une erreur MySQL brute au lieu d'un message.
--
-- E2. Copie 1 sans l'index unique : le problème apparaît
--   Avant : DROP INDEX uq_trajets_un_en_cours_par_velo ON trajets;
--   A  21:19:31  CALL emprunter_velo_sans_verrou(1, 1, @m)
--   B  21:19:33  CALL emprunter_velo_sans_verrou(200, 1, @m)
--   A  21:19:41  OK : trajet 2495 commencé à la station 5
--   B  21:19:43  OK : trajet 2496 commencé à la station 5
--   Résultat en base : deux trajets en cours sur le MÊME vélo 1 (2495, abonné 1
--   et 2496, abonné 200), tous deux partis de la station 5. Un vélo physique ne
--   peut pas faire deux trajets : la base est incohérente.
--   Après : section 3 (remise en état), puis
--   CREATE UNIQUE INDEX uq_trajets_un_en_cours_par_velo
--       ON trajets ((IF(fin IS NULL, id_velo, NULL)));      -- comme dans 02
--
-- E3. Copie 2 = notre emprunter_velo (SELECT ... FOR UPDATE)
--   A  21:19:43  CALL emprunter_velo_verrou_demo(1, 1, @m)
--   B  21:19:45  CALL emprunter_velo_verrou_demo(200, 1, @m)
--   A  21:19:53  OK : trajet 2495 commencé à la station 5
--   B  21:20:03  Refusé : vélo 1 dans aucune station
--   Verrous relevés pendant le SLEEP de A (data_locks) :
--     A : abonnes ligne 1 X GRANTED ; velos ligne 1 X GRANTED
--     B : abonnes ligne 200 X GRANTED ; velos ligne 1 X WAITING
--   Ce qui se passe pour la seconde session : A a verrouillé la ligne du vélo 1
--   en exclusif (FOR UPDATE) avant son SLEEP. Le SELECT ... FOR UPDATE de B
--   demande le même verrou : B est mis en ATTENTE (de 21:19:45 au COMMIT de A,
--   21:19:53) sans rien lire. Le verrou libéré, B le reçoit et lit la ligne. Une
--   lecture verrouillante lit la DERNIÈRE version validée (pas la photo de début
--   de transaction) : B voit id_station = NULL. Il fait ensuite son propre SLEEP
--   (placé après les lectures), puis refuse proprement à 21:20:03, sans erreur.
--   Les deux emprunts se sont exécutés l'un APRÈS l'autre : un seul trajet.
--   (B attend au plus innodb_lock_wait_timeout = 50 s.)
--
-- E4, E5. E2 refaite à d'autres niveaux d'isolation (index unique retiré, puis
-- recréé ; « SET SESSION TRANSACTION ISOLATION LEVEL ... » dans A et dans B)
--   READ COMMITTED  A 21:20:03 -> 21:20:13 OK trajet 2495
--                   B 21:20:05 -> 21:20:15 OK trajet 2496     => double emprunt
--   SERIALIZABLE    A 21:20:15 -> 21:20:27 OK trajet 2495
--                   B 21:20:17 -> ERROR 1213 (40001): Deadlock found when trying
--                   to get lock; try restarting transaction
--
-- E6. E3 refaite en READ COMMITTED
--   A 21:20:27 -> 21:20:37 OK trajet 2495
--   B 21:20:29 -> 21:20:47 Refusé : vélo 1 dans aucune station   (même déroulé)
--
-- E7. Remarque : copie 3, la vérification « le vélo existe » écrite IF EXISTS
--   A  21:20:48  CALL emprunter_velo_if_exists(1, 1, @m)
--   B  21:20:50  CALL emprunter_velo_if_exists(200, 1, @m)
--   A  21:21:00  OK : trajet 2495 commencé à la station 5
--   B  ERROR 1213 (40001): Deadlock found when trying to get lock
--   Verrous relevés pendant le SLEEP : velos ligne 1, S (partagé), GRANTED, une
--   fois pour A et une fois pour B. Dans une procédure, la sous-requête d'une
--   condition IF pose un verrou PARTAGÉ sur les lignes lues, sans FOR UPDATE
--   écrit. À la fin du SLEEP, chacun veut le verrou EXCLUSIF pour écrire et
--   attend que l'autre lâche son S : interblocage, MySQL annule B. A ne finit
--   qu'à 21:21:00, deux secondes après son SLEEP, car il attendait B.
--   Conséquence pour C2 : nos vérifications sont des SELECT COUNT(*) INTO, qui
--   ne posent pas de verrou caché ; les seuls verrous sont ceux qu'on écrit
--   (FOR UPDATE), à l'endroit voulu.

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
--     E2 donne un double emprunt en REPEATABLE READ comme E4 en READ COMMITTED.
--  2. Dans notre version, c'est le verrou FOR UPDATE qui protège, et une lecture
--     verrouillante lit la dernière version validée à tous les niveaux : E6
--     (READ COMMITTED) se déroule exactement comme E3.
--  SERIALIZABLE transforme les SELECT ordinaires en lectures avec verrou
--  PARTAGÉ : comme en E7, les deux sessions tiennent un S puis s'interbloquent
--  (E5). Le double emprunt est évité, mais une session échoue sur une erreur au
--  lieu d'un refus clair, et tout le serveur verrouille davantage.
--  Conclusion : il faut verrouiller explicitement les lignes lues pour décider
--  (SELECT ... FOR UPDATE), et garder en filet de sécurité la contrainte
--  d'unicité de A2. Le niveau d'isolation n'a pas à être changé.
