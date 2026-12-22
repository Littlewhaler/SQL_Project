-- Partie C : fonction, procédures et triggers
-- A lancer après velos_generation.sql, 01_anomalies.sql, 02_schema.sql et 03_requetes.sql
-- Les tests (C1 et C5) sont dans 04_tests.sql
-- Les chiffres en commentaire viennent de notre base (graine 12507072, MySQL 8.0)
-- Auteur : Iustin (21/12 et 22/12)

SET NAMES utf8mb4;
SET SQL_SAFE_UPDATES = 0;   -- sinon Workbench refuse les UPDATE sans clé (erreur 1175)

-- rejouable : on supprime les objets avant de les recréer
DROP TRIGGER   IF EXISTS trg_maintenances_ouverture;
DROP TRIGGER   IF EXISTS trg_maintenances_cloture;
DROP PROCEDURE IF EXISTS emprunter_velo;
DROP PROCEDURE IF EXISTS restituer_velo;
DROP FUNCTION  IF EXISTS tarif_trajet;

-- entre DELIMITER $$ et DELIMITER ; une instruction se termine par $$ et plus par ;
-- (le corps d'une fonction contient plusieurs ; qui ne doivent pas l'arrêter)
DELIMITER $$


-- C1 : tarif d'un trajet (section 4.2 du sujet)
-- ticket : 0 min gratuite, mensuel : 30, annuel : 45
-- puis 1,00 € (ticket) ou 0,50 € par tranche de 10 minutes entamée
-- + 0,50 € pour un vélo électrique, et 15,00 € au maximum
-- entrée invalide (durée <= 0 ou NULL, formule ou type inconnu) : on renvoie NULL (journal D-13)
-- les comparaisons ignorent la casse et les accents (collation de la base) : 'Mensuel' marche
CREATE FUNCTION tarif_trajet(p_duree INT, p_formule VARCHAR(10), p_type VARCHAR(15))
RETURNS DECIMAL(6,2)
DETERMINISTIC
BEGIN
    DECLARE gratuit INT;
    DECLARE prix DECIMAL(6,2);
    DECLARE montant DECIMAL(6,2);

    IF p_duree IS NULL OR p_duree <= 0 THEN
        RETURN NULL;
    END IF;

    IF p_formule = 'ticket' THEN
        SET gratuit = 0;
        SET prix = 1.00;
    ELSEIF p_formule = 'mensuel' THEN
        SET gratuit = 30;
        SET prix = 0.50;
    ELSEIF p_formule = 'annuel' THEN
        SET gratuit = 45;
        SET prix = 0.50;
    ELSE
        RETURN NULL;
    END IF;

    -- tranches de 10 minutes entamées après les minutes gratuites (11 min -> 2 tranches)
    IF p_duree > gratuit THEN
        SET montant = CEIL((p_duree - gratuit) / 10) * prix;
    ELSE
        SET montant = 0;
    END IF;

    -- supplément vélo électrique
    IF p_type = 'electrique' THEN
        SET montant = montant + 0.50;
    ELSEIF p_type <> 'classique' OR p_type IS NULL THEN
        RETURN NULL;
    END IF;

    -- plafond, supplément compris
    IF montant > 15 THEN
        SET montant = 15;
    END IF;

    RETURN montant;
END$$

DELIMITER ;


-- montant des trajets déjà dans la base (colonne ajoutée en A2, vide jusqu'ici)
-- durée en minutes entamées : CEIL(secondes / 60), comme dans restituer_velo (journal D-14)
-- on prend la formule actuelle de l'abonné (journal D-09)
UPDATE trajets t
JOIN abonnes a ON a.id_abonne = t.id_abonne
JOIN velos v ON v.id_velo = t.id_velo
SET t.montant = tarif_trajet(CEIL(TIMESTAMPDIFF(SECOND, t.debut, t.fin) / 60), a.formule, v.type_velo)
WHERE t.fin IS NOT NULL;
-- 2471 lignes modifiées (tous les trajets restants après la partie A sont terminés et valides)

SELECT a.formule, COUNT(*) AS nb_trajets, SUM(t.montant = 0) AS gratuits,
SUM(t.montant) AS recette, MAX(t.montant) AS montant_max, SUM(t.montant IS NULL) AS sans_montant
FROM trajets t
JOIN abonnes a ON a.id_abonne = t.id_abonne
GROUP BY a.formule
ORDER BY a.formule;
-- 3 lignes : annuel 837 trajets, 491 gratuits, 233.50 € ; mensuel 836, 310 gratuits, 522.00 € ;
-- ticket 798, 0 gratuit, 2908.50 € ; montant max 1.50, 2.00 et 6.50 €, aucun trajet sans montant
-- le plus long trajet dure 60 min : le plafond de 15 € n'est jamais atteint sur nos données


DELIMITER $$

-- C2 : emprunter un vélo
-- tout se passe dans une transaction : si une vérification échoue, ROLLBACK et rien n'est modifié
-- dans les procédures, les variables commencent par v_ pour ne pas avoir le même nom qu'une
-- colonne (sinon MySQL prend la variable à la place de la colonne)
-- FOR UPDATE verrouille la ligne du vélo jusqu'au COMMIT ou ROLLBACK : si deux abonnés
-- empruntent le même vélo en même temps, le second attend puis voit que le vélo est parti
-- (journal D-18, partie E)
-- on ne regarde pas la date de fin de l'abonnement (journal D-15)
CREATE PROCEDURE emprunter_velo(IN p_id_abonne INT, IN p_id_velo INT, OUT p_message VARCHAR(100))
BEGIN
    DECLARE v_nb_abonnes INT;
    DECLARE v_nb_en_cours INT;
    DECLARE v_nb_velos INT;
    DECLARE v_etat VARCHAR(20);
    DECLARE v_station INT;

    START TRANSACTION;

    SELECT COUNT(*) INTO v_nb_abonnes FROM abonnes WHERE id_abonne = p_id_abonne;
    SELECT COUNT(*) INTO v_nb_en_cours FROM trajets WHERE id_abonne = p_id_abonne AND fin IS NULL;
    SELECT COUNT(*) INTO v_nb_velos FROM velos WHERE id_velo = p_id_velo;

    IF v_nb_velos = 1 THEN
        SELECT etat, id_station INTO v_etat, v_station
        FROM velos WHERE id_velo = p_id_velo
        FOR UPDATE;
    END IF;

    IF v_nb_abonnes = 0 THEN
        SET p_message = CONCAT('Refusé : abonné ', p_id_abonne, ' inexistant');
    ELSEIF v_nb_en_cours > 0 THEN
        SET p_message = CONCAT('Refusé : abonné ', p_id_abonne, ' a déjà un trajet en cours');
    ELSEIF v_nb_velos = 0 THEN
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo, ' inexistant');
    ELSEIF v_etat <> 'disponible' THEN
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo, ' non disponible (', v_etat, ')');
    ELSEIF v_station IS NULL THEN
        SET p_message = CONCAT('Refusé : vélo ', p_id_velo, ' dans aucune station');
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


-- C3 : restituer un vélo
-- vérifie que le trajet existe et est en cours, que la station existe et n'est pas pleine
-- puis clôture le trajet, calcule le montant avec tarif_trajet et replace le vélo
-- sinon ROLLBACK : rien n'est modifié, le trajet reste en cours et p_montant vaut NULL
-- durée en minutes entamées : CEIL(secondes / 60), car TIMESTAMPDIFF(MINUTE) tronque
-- (10 min 30 s donnerait 10 min) (journal D-14)
-- FOR UPDATE sur la station : deux retours en même temps ne dépassent pas la capacité (D-18)
CREATE PROCEDURE restituer_velo(IN p_id_trajet INT, IN p_id_station INT,
                                OUT p_montant DECIMAL(6,2), OUT p_message VARCHAR(100))
BEGIN
    DECLARE v_nb_trajets INT;
    DECLARE v_nb_stations INT;
    DECLARE v_velo INT;
    DECLARE v_debut DATETIME;
    DECLARE v_fin_trajet DATETIME;
    DECLARE v_fin DATETIME;
    DECLARE v_capacite INT;
    DECLARE v_nb_velos INT;
    DECLARE v_duree INT;
    DECLARE v_formule VARCHAR(10);
    DECLARE v_type VARCHAR(15);

    SET p_montant = NULL;

    START TRANSACTION;

    SELECT COUNT(*) INTO v_nb_trajets FROM trajets WHERE id_trajet = p_id_trajet;
    IF v_nb_trajets = 1 THEN
        SELECT t.id_velo, t.debut, t.fin, a.formule, v.type_velo
        INTO v_velo, v_debut, v_fin_trajet, v_formule, v_type
        FROM trajets t
        JOIN abonnes a ON a.id_abonne = t.id_abonne
        JOIN velos v ON v.id_velo = t.id_velo
        WHERE t.id_trajet = p_id_trajet;
    END IF;

    SELECT COUNT(*) INTO v_nb_stations FROM stations WHERE id_station = p_id_station;
    IF v_nb_stations = 1 THEN
        SELECT capacite INTO v_capacite FROM stations WHERE id_station = p_id_station FOR UPDATE;
        SELECT COUNT(*) INTO v_nb_velos FROM velos WHERE id_station = p_id_station;
    END IF;

    IF v_nb_trajets = 0 THEN
        SET p_message = CONCAT('Refusé : trajet ', p_id_trajet, ' inexistant');
    ELSEIF v_fin_trajet IS NOT NULL THEN
        SET p_message = CONCAT('Refusé : trajet ', p_id_trajet, ' déjà clôturé le ', v_fin_trajet);
    ELSEIF v_nb_stations = 0 THEN
        SET p_message = CONCAT('Refusé : station ', p_id_station, ' inexistante');
    ELSEIF v_nb_velos >= v_capacite THEN
        SET p_message = CONCAT('Refusé : station ', p_id_station, ' pleine (', v_nb_velos, '/',
                               v_capacite, '), le trajet reste en cours');
    ELSEIF NOW() <= v_debut THEN
        -- fin avant le début (horloge décalée) : le CHECK fin > debut de A2 refuserait la clôture
        SET p_message = CONCAT('Refusé : trajet ', p_id_trajet, ' : fin avant le début');
    ELSE
        SET v_fin = NOW();
        SET v_duree = CEIL(TIMESTAMPDIFF(SECOND, v_debut, v_fin) / 60);
        SET p_montant = tarif_trajet(v_duree, v_formule, v_type);

        UPDATE trajets
        SET fin = v_fin, id_station_arrivee = p_id_station, montant = p_montant
        WHERE id_trajet = p_id_trajet;

        UPDATE velos SET id_station = p_id_station WHERE id_velo = v_velo;

        SET p_message = CONCAT('OK : trajet ', p_id_trajet, ' clôturé à la station ', p_id_station,
                               ', ', v_duree, ' min, ', p_montant, ' €');
    END IF;

    IF p_message LIKE 'OK%' THEN
        COMMIT;
    ELSE
        ROLLBACK;
    END IF;
END$$


-- C4 : triggers sur maintenances (journal D-17)
-- ouverture = insertion sans date de fin : le vélo passe en_maintenance et quitte sa station
-- on refuse d'ouvrir une intervention sur un vélo en cours de trajet (SIGNAL = erreur 45000,
-- l'insertion est annulée), sinon le vélo serait en maintenance pendant qu'il roule
CREATE TRIGGER trg_maintenances_ouverture
AFTER INSERT ON maintenances
FOR EACH ROW
BEGIN
    DECLARE v_nb_en_cours INT;

    IF NEW.date_fin IS NULL THEN
        SELECT COUNT(*) INTO v_nb_en_cours FROM trajets WHERE id_velo = NEW.id_velo AND fin IS NULL;

        IF v_nb_en_cours > 0 THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Intervention refusée : le vélo est en cours de trajet';
        END IF;

        UPDATE velos SET etat = 'en_maintenance', id_station = NULL WHERE id_velo = NEW.id_velo;
    END IF;
END$$

-- clôture = date_fin passe de NULL à une date
-- le vélo redevient disponible, sans station (même règle que le vélo 27 en A1, journal D-01) :
-- l'atelier n'est dans aucune station, l'équipe le remet ensuite dans une station non pleine
-- s'il reste une autre intervention ouverte sur ce vélo, il reste en maintenance
-- un vélo passé hors_service entre-temps le reste (on ne touche qu'à un vélo en_maintenance)
CREATE TRIGGER trg_maintenances_cloture
AFTER UPDATE ON maintenances
FOR EACH ROW
BEGIN
    DECLARE v_nb_ouvertes INT;

    IF OLD.date_fin IS NULL AND NEW.date_fin IS NOT NULL THEN
        SELECT COUNT(*) INTO v_nb_ouvertes FROM maintenances
        WHERE id_velo = NEW.id_velo AND date_fin IS NULL;

        IF v_nb_ouvertes = 0 THEN
            UPDATE velos SET etat = 'disponible', id_station = NULL
            WHERE id_velo = NEW.id_velo AND etat = 'en_maintenance';
        END IF;
    END IF;
END$$

DELIMITER ;


-- objets créés
SELECT ROUTINE_TYPE AS type_objet, ROUTINE_NAME AS nom FROM information_schema.ROUTINES
WHERE ROUTINE_SCHEMA = DATABASE()
UNION ALL
SELECT 'TRIGGER', TRIGGER_NAME FROM information_schema.TRIGGERS
WHERE TRIGGER_SCHEMA = DATABASE()
ORDER BY type_objet, nom;
-- 5 lignes : tarif_trajet (fonction), emprunter_velo et restituer_velo (procédures),
-- trg_maintenances_cloture et trg_maintenances_ouverture (triggers)
