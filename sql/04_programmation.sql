-- =====================================================================
--  VéloCité — Partie C : programmation (C1 à C4)
--  À exécuter sur velocite_travail, après 01 à 03.
--  Rejouable : chaque objet est supprimé (DROP ... IF EXISTS) puis recréé.
--  Les tests du scénario C5 sont dans 04_tests.sql.
--
--  Décisions (journal) : D-13 entrée invalide, D-14 durée en minutes entamées,
--  D-15 pas de contrôle d'expiration, D-16 refus sans modification,
--  D-17 vélo après maintenance (confirme D-01), D-18 verrous (concurrence).
--  Chiffres en commentaire : graine 12507072, MySQL 8.0.46, 22/12/2026.
-- =====================================================================
SET NAMES utf8mb4;
SET SQL_SAFE_UPDATES = 0;   -- Workbench refuse sinon les UPDATE sans clé (erreur 1175)

DROP TRIGGER   IF EXISTS trg_maintenances_avant_insertion;
DROP TRIGGER   IF EXISTS trg_maintenances_apres_insertion;
DROP TRIGGER   IF EXISTS trg_maintenances_avant_modification;
DROP TRIGGER   IF EXISTS trg_maintenances_apres_modification;
DROP PROCEDURE IF EXISTS emprunter_velo;
DROP PROCEDURE IF EXISTS restituer_velo;
DROP PROCEDURE IF EXISTS replacer_velo;
DROP FUNCTION  IF EXISTS tarif_trajet;
DROP TABLE     IF EXISTS tests_tarif_trajet;

-- Entre DELIMITER $$ et DELIMITER ; le client mysql (et Workbench) ne coupe plus
-- les instructions aux « ; » : le corps d'une fonction en contient plusieurs.
DELIMITER $$

-- ---------------------------------------------------------------------
-- C1. tarif_trajet(durée en minutes, formule, type de vélo) -> montant en €
--   ticket  : 0 min gratuite,  puis 1,00 € par tranche de 10 min ENTAMÉE
--   mensuel : 30 min gratuites, puis 0,50 € par tranche entamée
--   annuel  : 45 min gratuites, puis 0,50 € par tranche entamée
--   + 0,50 € par trajet en vélo électrique ; total plafonné à 15,00 €.
-- Entrée invalide (durée NULL, nulle ou négative, formule ou type inconnus) :
--   renvoie NULL = « montant indéterminable » (journal D-13). Un 0 ferait croire à
--   un trajet gratuit ; une erreur (SIGNAL) ferait échouer toute une requête pour
--   une seule ligne fausse.
-- DETERMINISTIC : mêmes entrées -> même résultat ; NO SQL : ne lit aucune table.
-- (Avec le journal binaire activé, MySQL exige ces mots pour créer une fonction.)
-- ---------------------------------------------------------------------
CREATE FUNCTION tarif_trajet(p_duree INT, p_formule VARCHAR(10), p_type VARCHAR(15))
RETURNS DECIMAL(6,2)
DETERMINISTIC
NO SQL
BEGIN
    DECLARE v_gratuit     INT;           -- minutes gratuites de la formule
    DECLARE v_prix        DECIMAL(4,2);  -- prix d'une tranche de 10 min
    DECLARE v_supplement  DECIMAL(4,2);  -- supplément électrique
    DECLARE v_tranches    INT;           -- tranches payantes entamées

    IF p_duree IS NULL OR p_duree <= 0 THEN
        RETURN NULL;
    END IF;

    -- Comparaison insensible à la casse (collation de la base, comme le CHECK de
    -- abonnes.formule) : 'Mensuel' est accepté, 'premium' ne l'est pas.
    CASE p_formule
        WHEN 'ticket'  THEN SET v_gratuit = 0,  v_prix = 1.00;
        WHEN 'mensuel' THEN SET v_gratuit = 30, v_prix = 0.50;
        WHEN 'annuel'  THEN SET v_gratuit = 45, v_prix = 0.50;
        ELSE RETURN NULL;                    -- formule inconnue ou NULL
    END CASE;

    CASE p_type
        WHEN 'classique'  THEN SET v_supplement = 0.00;
        WHEN 'electrique' THEN SET v_supplement = 0.50;
        ELSE RETURN NULL;                    -- type inconnu ou NULL
    END CASE;

    -- Minutes payantes = au-delà des minutes gratuites (jamais négatif).
    -- CEIL(x / 10) : nombre de tranches de 10 min entamées (11 min -> 2 tranches).
    SET v_tranches = CEIL(GREATEST(p_duree - v_gratuit, 0) / 10);

    -- Le plafond porte sur le total, supplément compris (sujet, §4.2).
    RETURN LEAST(v_tranches * v_prix + v_supplement, 15.00);
END$$

DELIMITER ;

-- Table de tests de C1 : 18 cas, dont les cas limites demandés par le sujet.
-- « attendu » est calculé à la main à partir de la grille du §4.2 ;
-- « obtenu » est le résultat réel de la fonction.
CREATE TABLE tests_tarif_trajet (
    num_cas  INT PRIMARY KEY,
    cas      VARCHAR(80)  NOT NULL,
    duree    INT,
    formule  VARCHAR(10),
    type_velo VARCHAR(15),
    attendu  DECIMAL(6,2)               -- NULL attendu = entrée invalide
);

INSERT INTO tests_tarif_trajet VALUES
 ( 1, 'ticket : 10 min = 1 tranche',                         10, 'ticket',  'classique',  1.00),
 ( 2, 'ticket : 11 min = 2 tranches entamées',               11, 'ticket',  'classique',  2.00),
 ( 3, 'ticket : 1 min, aucune minute gratuite',               1, 'ticket',  'classique',  1.00),
 ( 4, 'mensuel : 30 min, encore gratuit',                    30, 'mensuel', 'classique',  0.00),
 ( 5, 'mensuel : 31 min, 1 tranche entamée',                 31, 'mensuel', 'classique',  0.50),
 ( 6, 'annuel : 45 min, encore gratuit',                     45, 'annuel',  'classique',  0.00),
 ( 7, 'annuel : 46 min, 1 tranche entamée',                  46, 'annuel',  'classique',  0.50),
 ( 8, 'annuel : 56 min, 2 tranches entamées',                56, 'annuel',  'classique',  1.00),
 ( 9, 'électrique en période gratuite (mensuel 20 min)',     20, 'mensuel', 'electrique', 0.50),
 (10, 'électrique payant (ticket 11 min)',                   11, 'ticket',  'electrique', 2.50),
 (11, 'ticket 150 min = 15 tranches, pile au plafond',      150, 'ticket',  'classique', 15.00),
 (12, 'ticket 151 min = 16 tranches, plafonné',             151, 'ticket',  'classique', 15.00),
 (13, 'plafond supplément compris (ticket électrique 145)', 145, 'ticket',  'electrique',15.00),
 (14, 'invalide : durée nulle',                               0, 'ticket',  'classique',  NULL),
 (15, 'invalide : durée négative',                           -5, 'mensuel', 'classique',  NULL),
 (16, 'invalide : durée inconnue (NULL)',                  NULL, 'annuel',  'classique',  NULL),
 (17, 'invalide : formule inconnue',                         40, 'premium', 'classique',  NULL),
 (18, 'invalide : type de vélo inconnu',                     40, 'ticket',  'tandem',     NULL);

-- <=> compare aussi les NULL : NULL <=> NULL vaut 1 (alors que NULL = NULL vaut NULL).
SELECT num_cas, cas, duree, formule, type_velo, attendu,
       tarif_trajet(duree, formule, type_velo) AS obtenu,
       IF(tarif_trajet(duree, formule, type_velo) <=> attendu, 'OK', 'ÉCHEC') AS verdict
FROM tests_tarif_trajet
ORDER BY num_cas;
-- (18 lignes) : verdict OK pour les 18 cas (cas limites 10/11, 30/31, 45/46 min,
-- plafond à 150 et 151 min, plafond supplément compris, électrique en période
-- gratuite = 0,50 €, et 5 entrées invalides -> NULL).

SELECT COUNT(*) AS nb_cas,
       SUM(tarif_trajet(duree, formule, type_velo) <=> attendu) AS nb_ok
FROM tests_tarif_trajet;
-- 18 cas, 18 OK

-- ---------------------------------------------------------------------
-- Montant des trajets existants (décision de structure S3, docs/organisation.md).
-- Durée en minutes ENTAMÉES : CEIL(secondes / 60), comme dans restituer_velo
-- (journal D-14). Formule = formule actuelle de l'abonné (hypothèse de A3, D-09 :
-- aucun changement de formule). Tous les trajets restants sont valides (A1 et
-- CHECK ck_trajets_duree) ; un trajet en cours (fin NULL) n'aurait pas de montant.
-- ---------------------------------------------------------------------
-- Vérification préalable : sur nos données, les durées tombent sur des minutes
-- rondes, donc minutes entamées = minutes de TIMESTAMPDIFF (les chiffres de B,
-- calculés avec TIMESTAMPDIFF, restent cohérents avec les montants).
SELECT COUNT(*) AS trajets_dont_les_deux_durees_different
FROM trajets
WHERE fin IS NOT NULL
  AND CEIL(TIMESTAMPDIFF(SECOND, debut, fin) / 60) <> TIMESTAMPDIFF(MINUTE, debut, fin);
-- 0 : aucun trajet n'a de secondes ; les deux mesures de durée coïncident ici.

UPDATE trajets t
JOIN abonnes a ON a.id_abonne = t.id_abonne
JOIN velos   v ON v.id_velo   = t.id_velo
SET t.montant = tarif_trajet(CEIL(TIMESTAMPDIFF(SECOND, t.debut, t.fin) / 60),
                             a.formule, v.type_velo)
WHERE t.fin IS NOT NULL;
-- (2471 lignes) : tous les trajets restants (tous clôturés et valides)

SELECT a.formule, COUNT(*) AS nb_trajets,
       SUM(t.montant = 0)  AS gratuits,
       SUM(t.montant = 15) AS au_plafond,
       SUM(t.montant)      AS recette,
       SUM(t.montant IS NULL) AS sans_montant
FROM trajets t
JOIN abonnes a ON a.id_abonne = t.id_abonne
GROUP BY a.formule
ORDER BY a.formule;
-- (3 lignes)
-- annuel  : 837 trajets, 491 gratuits, recette  233.50 €
-- mensuel : 836 trajets, 310 gratuits, recette  522.00 €
-- ticket  : 798 trajets,   0 gratuit,  recette 2908.50 €
-- aucun trajet au plafond (le plus long dure 60 min ; montant maximal 6.50 €),
-- aucun trajet sans montant.

DELIMITER $$

-- ---------------------------------------------------------------------
-- C2. emprunter_velo(abonné, vélo, OUT message)
-- Dans une transaction : l'abonné existe et n'a pas de trajet en cours ; le vélo
-- existe, est « disponible » et se trouve dans une station. Si tout est correct :
-- trajet créé (départ = station du vélo, début = NOW()), vélo retiré de sa station.
-- Sinon : message explicite, ROLLBACK, rien n'est modifié (journal D-16).
-- Expiration d'abonnement non contrôlée (journal D-15).
-- Concurrence (journal D-18) : SELECT ... FOR UPDATE verrouille la ligne de
-- l'abonné et celle du vélo jusqu'au COMMIT/ROLLBACK : deux emprunts simultanés
-- du même vélo (ou par le même abonné) passent l'un après l'autre, et le second
-- voit que le vélo n'est plus en station. Les index uniques de A2 (un seul trajet
-- en cours par abonné et par vélo) restent un filet de sécurité.
-- Toute erreur MySQL imprévue : le handler annule la transaction et renvoie le
-- message d'erreur au lieu d'interrompre le script appelant.
-- Remarque : START TRANSACTION valide une transaction déjà ouverte par l'appelant :
-- on appelle la procédure hors transaction.
-- ---------------------------------------------------------------------
CREATE PROCEDURE emprunter_velo(IN p_id_abonne INT, IN p_id_velo INT,
                                OUT p_message VARCHAR(100))
proc: BEGIN
    DECLARE v_etat     VARCHAR(20);
    DECLARE v_station  INT;
    DECLARE v_erreur   TEXT;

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

    -- 5. Tout est correct : création du trajet, puis le vélo quitte sa station.
    INSERT INTO trajets (id_abonne, id_velo, id_station_depart, debut)
    VALUES (p_id_abonne, p_id_velo, v_station, NOW());

    SET p_message = CONCAT('OK : trajet ', LAST_INSERT_ID(), ' commencé à la station ', v_station);

    UPDATE velos SET id_station = NULL WHERE id_velo = p_id_velo;

    COMMIT;
END$$

-- ---------------------------------------------------------------------
-- C3. restituer_velo(trajet, station, OUT montant, OUT message)
-- Dans une transaction : le trajet existe et est en cours ; la station existe et
-- n'est pas pleine (vélos présents < capacité). Alors : trajet clôturé (fin = NOW(),
-- station d'arrivée), montant calculé par tarif_trajet et enregistré, vélo replacé
-- dans la station. Sinon : message explicite, rien n'est modifié, le trajet reste
-- en cours (journal D-16) ; p_montant vaut NULL.
-- Durée = minutes ENTAMÉES : CEIL(secondes / 60) (journal D-14). Un trajet rendu
-- dans la seconde même de son début, ou dont le début est dans le futur (horloge
-- décalée : « fin avant le début », zone d'ombre du sujet), est refusé et reste en
-- cours : la contrainte ck_trajets_duree (A2) exige fin > debut.
-- Concurrence (journal D-18) : le trajet et la station sont verrouillés
-- (FOR UPDATE) : deux restitutions simultanées dans la même station passent l'une
-- après l'autre et ne peuvent pas dépasser la capacité.
-- ---------------------------------------------------------------------
CREATE PROCEDURE restituer_velo(IN p_id_trajet INT, IN p_id_station INT,
                                OUT p_montant DECIMAL(6,2), OUT p_message VARCHAR(100))
proc: BEGIN
    DECLARE v_velo      INT;
    DECLARE v_abonne    INT;
    DECLARE v_debut     DATETIME;
    DECLARE v_fin       DATETIME;
    DECLARE v_capacite  INT;
    DECLARE v_nb_velos  INT;
    DECLARE v_duree     INT;
    DECLARE v_formule   VARCHAR(10);
    DECLARE v_type      VARCHAR(15);
    DECLARE v_erreur    TEXT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_erreur = MESSAGE_TEXT;
        ROLLBACK;
        SET p_montant = NULL;
        SET p_message = LEFT(CONCAT('Refusé (erreur MySQL) : ', v_erreur), 100);
    END;

    SET p_montant = NULL;
    START TRANSACTION;

    -- 1. Le trajet existe et est en cours (ligne verrouillée).
    IF NOT EXISTS (SELECT 1 FROM trajets WHERE id_trajet = p_id_trajet) THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : trajet ', IFNULL(p_id_trajet, 'NULL'), ' inexistant');
        LEAVE proc;
    END IF;

    SELECT id_velo, id_abonne, debut, fin INTO v_velo, v_abonne, v_debut, v_fin
    FROM trajets WHERE id_trajet = p_id_trajet
    FOR UPDATE;

    IF v_fin IS NOT NULL THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : trajet ', p_id_trajet, ' déjà clôturé le ', v_fin);
        LEAVE proc;
    END IF;

    -- 2. La station existe et n'est pas pleine (ligne de la station verrouillée).
    IF NOT EXISTS (SELECT 1 FROM stations WHERE id_station = p_id_station) THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : station ', IFNULL(p_id_station, 'NULL'), ' inexistante');
        LEAVE proc;
    END IF;

    SELECT capacite INTO v_capacite
    FROM stations WHERE id_station = p_id_station
    FOR UPDATE;

    -- Tous les vélos présents occupent un emplacement (un vélo hors service ou en
    -- maintenance n'a de toute façon pas de station : CHECK de A2).
    SELECT COUNT(*) INTO v_nb_velos FROM velos WHERE id_station = p_id_station;

    IF v_nb_velos >= v_capacite THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : station ', p_id_station, ' pleine (', v_nb_velos, '/',
                               v_capacite, '), le trajet reste en cours');
        LEAVE proc;
    END IF;

    -- 3. Durée en minutes entamées.
    SET v_fin = NOW();
    IF v_fin <= v_debut THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : trajet ', p_id_trajet,
                               ' : durée nulle ou négative (fin avant le début)');
        LEAVE proc;
    END IF;
    SET v_duree = CEIL(TIMESTAMPDIFF(SECOND, v_debut, v_fin) / 60);

    -- 4. Montant (C1) selon la formule de l'abonné et le type du vélo.
    SELECT a.formule, v.type_velo INTO v_formule, v_type
    FROM abonnes a, velos v
    WHERE a.id_abonne = v_abonne AND v.id_velo = v_velo;

    SET p_montant = tarif_trajet(v_duree, v_formule, v_type);

    -- 5. Clôture du trajet, puis le vélo revient en station.
    UPDATE trajets
    SET fin = v_fin, id_station_arrivee = p_id_station, montant = p_montant
    WHERE id_trajet = p_id_trajet;

    UPDATE velos SET id_station = p_id_station WHERE id_velo = v_velo;

    COMMIT;
    SET p_message = CONCAT('OK : trajet ', p_id_trajet, ' clôturé à la station ', p_id_station,
                           ', ', v_duree, ' min, ', p_montant, ' €');
END$$

-- ---------------------------------------------------------------------
-- C4 (complément). replacer_velo(vélo, station, OUT message)
-- Après une maintenance, le vélo est « disponible » mais sans station (journal
-- D-01 et D-17) : il ne peut pas encore être emprunté. Cette procédure le remet
-- dans une station (geste de l'équipe d'exploitation), avec les mêmes contrôles
-- que restituer_velo : vélo disponible, sans station, pas en trajet ; station
-- existante et pas pleine. Sinon : message explicite, rien n'est modifié.
-- ---------------------------------------------------------------------
CREATE PROCEDURE replacer_velo(IN p_id_velo INT, IN p_id_station INT,
                               OUT p_message VARCHAR(100))
proc: BEGIN
    DECLARE v_etat      VARCHAR(20);
    DECLARE v_station   INT;
    DECLARE v_capacite  INT;
    DECLARE v_nb_velos  INT;
    DECLARE v_erreur    TEXT;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_erreur = MESSAGE_TEXT;
        ROLLBACK;
        SET p_message = LEFT(CONCAT('Refusé (erreur MySQL) : ', v_erreur), 100);
    END;

    START TRANSACTION;

    IF NOT EXISTS (SELECT 1 FROM velos WHERE id_velo = p_id_velo) THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', IFNULL(p_id_velo, 'NULL'), ' inexistant');
        LEAVE proc;
    END IF;

    SELECT etat, id_station INTO v_etat, v_station
    FROM velos WHERE id_velo = p_id_velo
    FOR UPDATE;

    IF v_etat <> 'disponible' THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo, ' non disponible (', v_etat, ')');
        LEAVE proc;
    END IF;

    IF v_station IS NOT NULL THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo, ' déjà à la station ', v_station);
        LEAVE proc;
    END IF;

    IF EXISTS (SELECT 1 FROM trajets WHERE id_velo = p_id_velo AND fin IS NULL) THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo,
                               ' en cours de trajet (utiliser restituer_velo)');
        LEAVE proc;
    END IF;

    IF NOT EXISTS (SELECT 1 FROM stations WHERE id_station = p_id_station) THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : station ', IFNULL(p_id_station, 'NULL'), ' inexistante');
        LEAVE proc;
    END IF;

    SELECT capacite INTO v_capacite FROM stations WHERE id_station = p_id_station FOR UPDATE;
    SELECT COUNT(*) INTO v_nb_velos FROM velos WHERE id_station = p_id_station;

    IF v_nb_velos >= v_capacite THEN
        ROLLBACK;
        SET p_message = CONCAT('Refusé : station ', p_id_station, ' pleine (', v_nb_velos, '/',
                               v_capacite, ')');
        LEAVE proc;
    END IF;

    UPDATE velos SET id_station = p_id_station WHERE id_velo = p_id_velo;
    COMMIT;
    SET p_message = CONCAT('OK : vélo ', p_id_velo, ' replacé à la station ', p_id_station);
END$$

-- ---------------------------------------------------------------------
-- C4. Triggers sur maintenances (journal D-17, qui confirme D-01).
-- Ouverture d'une intervention = ligne dont date_fin est NULL (insérée ainsi, ou
-- date_fin remise à NULL). Clôture = date_fin passe de NULL à une date.
--   * Ouverture : le vélo passe « en_maintenance » et quitte sa station.
--     Refusée (erreur 45000) si le vélo est en cours de trajet : on ne peut pas
--     réparer un vélo qui roule ; il faut d'abord le restituer.
--     Un vélo « hors_service » qu'on répare passe lui aussi « en_maintenance ».
--   * Clôture : s'il ne reste AUCUNE autre intervention ouverte sur ce vélo et
--     qu'il est « en_maintenance », il redevient « disponible », sans station
--     (comme le vélo 27 en A1) ; replacer_velo le remet ensuite en station.
--     S'il reste une intervention ouverte, il reste « en_maintenance ».
--     Un vélo déclaré « hors_service » entre-temps le reste.
-- Les triggers ne s'appliquent qu'aux modifications futures : les données
-- existantes ont été mises en cohérence par 01 (vue v_audit).
-- Un trigger ne peut pas modifier la table qui le déclenche (maintenances), mais
-- il peut modifier velos.
-- ---------------------------------------------------------------------
CREATE TRIGGER trg_maintenances_avant_insertion
BEFORE INSERT ON maintenances
FOR EACH ROW
BEGIN
    IF NEW.date_fin IS NULL
       AND EXISTS (SELECT 1 FROM trajets WHERE id_velo = NEW.id_velo AND fin IS NULL) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Intervention refusée : le vélo est en cours de trajet';
    END IF;
END$$

CREATE TRIGGER trg_maintenances_apres_insertion
AFTER INSERT ON maintenances
FOR EACH ROW
BEGIN
    IF NEW.date_fin IS NULL THEN
        UPDATE velos
        SET etat = 'en_maintenance', id_station = NULL
        WHERE id_velo = NEW.id_velo;
    END IF;
END$$

CREATE TRIGGER trg_maintenances_avant_modification
BEFORE UPDATE ON maintenances
FOR EACH ROW
BEGIN
    -- Réouverture (date_fin remise à NULL) : même contrôle qu'à l'insertion.
    IF OLD.date_fin IS NOT NULL AND NEW.date_fin IS NULL
       AND EXISTS (SELECT 1 FROM trajets WHERE id_velo = NEW.id_velo AND fin IS NULL) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Intervention refusée : le vélo est en cours de trajet';
    END IF;
END$$

CREATE TRIGGER trg_maintenances_apres_modification
AFTER UPDATE ON maintenances
FOR EACH ROW
BEGIN
    -- Ouverture par réouverture.
    IF OLD.date_fin IS NOT NULL AND NEW.date_fin IS NULL THEN
        UPDATE velos
        SET etat = 'en_maintenance', id_station = NULL
        WHERE id_velo = NEW.id_velo;
    END IF;

    -- Clôture : le vélo redevient disponible, sans station, s'il n'a plus
    -- d'intervention ouverte.
    IF OLD.date_fin IS NULL AND NEW.date_fin IS NOT NULL
       AND NOT EXISTS (SELECT 1 FROM maintenances
                       WHERE id_velo = NEW.id_velo AND date_fin IS NULL) THEN
        UPDATE velos
        SET etat = 'disponible', id_station = NULL
        WHERE id_velo = NEW.id_velo AND etat = 'en_maintenance';
    END IF;
END$$

DELIMITER ;

-- Objets créés
SELECT ROUTINE_TYPE AS type_objet, ROUTINE_NAME AS nom
FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
UNION ALL
SELECT 'TRIGGER', TRIGGER_NAME
FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = DATABASE()
ORDER BY type_objet, nom;
-- (8 lignes) : 1 fonction (tarif_trajet), 3 procédures (emprunter_velo,
-- replacer_velo, restituer_velo), 4 triggers (avant/après insertion,
-- avant/après modification sur maintenances).
