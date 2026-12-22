-- =====================================================================
--  02_schema.sql — Partie A2 (schéma fiabilisé) et A3 (table abonnements)
--  Projet VéloCité — Groupe N° __
--
--  Ordre : velos_generation.sql -> 01_anomalies.sql -> 02_schema.sql -> ...
--  Ce script suppose les données nettoyées par 01 : sur la base brute, plusieurs
--  contraintes sont refusées (voir la section 0, erreurs réellement obtenues).
--
--  Rejouabilité : velos_generation.sql supprime et recrée ses 5 tables, ce qui
--  efface aussi leurs contraintes et index. Seule la table abonnements, créée ici,
--  survivrait : on la supprime donc en tête de script.
-- =====================================================================

-- USE nom_de_votre_base;
SET NAMES utf8mb4;
DROP TABLE IF EXISTS abonnements;


-- =====================================================================
-- 0. ERREURS OBTENUES EN APPLIQUANT LES CONTRAINTES SUR LA BASE BRUTE
--    (chaque contrainte testée seule, juste après velos_generation.sql,
--     graine du groupe 12507072 ; MySQL 8.0.46, le 20/12/2026)
-- ---------------------------------------------------------------------
-- UNIQUE(email) sur abonnes :
--   ERROR 1062 (23000): Duplicate entry 'lola.vincent274@mail.fr' for key 'abonnes.uq_abonnes_email'
--   -> le doublon est en MAJUSCULES, mais la collation utf8mb4_0900_ai_ci ignore la
--      casse : pour l'index unique, les deux e-mails sont identiques. Résolu en 01 §1.
--
-- CHECK (fin IS NULL OR fin > debut) sur trajets :
--   ERROR 3819 (HY000): Check constraint 'ck_trajets_duree' is violated.
--   -> les 17 trajets à durée négative. Résolu en 01 §2.
--
-- FOREIGN KEY trajets(id_abonne) -> abonnes :
--   ERROR 1452 (23000): Cannot add or update a child row: a foreign key constraint fails (...)
--   -> les 6 trajets de l'abonné 9003, qui n'existe pas. Résolu en 01 §2.
--
-- Index unique « un seul trajet en cours par abonné » (voir A2.1) : accepté avec notre
-- graine (aucun abonné n'a deux trajets en cours), mais refusé avec la graine 20000033
-- (environ 3 % des graines sont concernées ; revérifié le 20/12/2026) :
--   ERROR 1062 (23000): Duplicate entry '111' for key 'trajets.uq_trajets_un_en_cours_par_abonne'
--   -> l'abonné 111 a deux trajets en cours (2495 et 2497). Résolu en 01 §4a.
--
-- Erreurs de conception (refusées quelles que soient les données) :
--   CHECK (debut <= NOW())
--   ERROR 3814 (HY000): An expression of a check constraint 'ck_test_now' contains disallowed function: now.
--   -> un CHECK doit donner le même résultat à chaque évaluation ; NOW(), CURDATE()
--      ou RAND() changent d'une exécution à l'autre, donc sont interdits.
--
--   CHECK (capacite >= (SELECT COUNT(*) FROM velos ...))
--   ERROR 3815 (HY000): An expression of a check constraint 'ck_test' contains disallowed function.
--   -> un CHECK ne voit que la ligne en cours : pas de sous-requête. La règle
--      « une station ne dépasse pas sa capacité » porte sur PLUSIEURS lignes de velos :
--      elle sera contrôlée dans la procédure restituer_velo (C3).
--
--   CHECK (etat = 'disponible' OR id_station IS NULL) + FOREIGN KEY ... ON DELETE SET NULL
--   ERROR 3823 (HY000): Column 'id_station' cannot be used in a check constraint
--   'ck_velos_station_si_disponible': needed in a foreign key constraint 'fk_velos_station'
--   referential action.
--   -> MySQL interdit qu'une colonne serve à la fois dans un CHECK et dans une action
--      ON DELETE/ON UPDATE (SET NULL, CASCADE). On garde le CHECK et une clé
--      étrangère sans action (RESTRICT par défaut) : supprimer une station qui
--      contient des vélos sera refusé, ce qui est de toute façon souhaitable.


-- =====================================================================
-- A2.1  NOT NULL, CHECK, UNIQUE, AUTO_INCREMENT, colonne montant
-- ---------------------------------------------------------------------
-- Rappel utile : un CHECK est respecté quand son expression vaut VRAI ou INCONNU
-- (NULL). Ainsi CHECK (cout >= 0) accepte un coût NULL. On écrit quand même
-- « fin IS NULL OR ... » quand le NULL a un sens métier, pour que ce soit lisible.
-- =====================================================================

ALTER TABLE stations
    MODIFY nom      VARCHAR(60) NOT NULL,
    MODIFY quartier VARCHAR(40) NOT NULL,
    MODIFY capacite INT         NOT NULL,
    ADD CONSTRAINT uq_stations_nom      UNIQUE (nom),
    ADD CONSTRAINT ck_stations_capacite CHECK (capacite > 0);

ALTER TABLE velos
    MODIFY type_velo         VARCHAR(15) NOT NULL,
    MODIFY date_mise_service DATE        NOT NULL,
    MODIFY etat              VARCHAR(20) NOT NULL DEFAULT 'disponible',
    ADD CONSTRAINT ck_velos_type CHECK (type_velo IN ('classique', 'electrique')),
    ADD CONSTRAINT ck_velos_etat CHECK (etat IN ('disponible', 'en_maintenance', 'hors_service')),
    -- règle du script de génération : un vélo non disponible n'est dans aucune station
    ADD CONSTRAINT ck_velos_station_si_disponible CHECK (etat = 'disponible' OR id_station IS NULL);

ALTER TABLE abonnes
    MODIFY nom              VARCHAR(40)  NOT NULL,
    MODIFY prenom           VARCHAR(40)  NOT NULL,
    MODIFY email            VARCHAR(100) NOT NULL,
    MODIFY date_inscription DATE         NOT NULL,
    MODIFY formule          VARCHAR(10)  NOT NULL,
    -- id_station_ref reste NULL-able : un abonné peut n'avoir aucune station de référence
    ADD CONSTRAINT uq_abonnes_email   UNIQUE (email),
    ADD CONSTRAINT ck_abonnes_email   CHECK (email LIKE '_%@_%._%'),
    ADD CONSTRAINT ck_abonnes_formule CHECK (formule IN ('ticket', 'mensuel', 'annuel'));

ALTER TABLE trajets
    MODIFY id_trajet         INT      NOT NULL AUTO_INCREMENT,   -- demandé par le sujet
    MODIFY id_abonne         INT      NOT NULL,
    MODIFY id_velo           INT      NOT NULL,
    MODIFY id_station_depart INT      NOT NULL,
    MODIFY debut             DATETIME NOT NULL,
    -- fin et id_station_arrivee restent NULL-ables : un trajet en cours n'en a pas
    ADD COLUMN montant DECIMAL(6,2) NULL AFTER fin,             -- demandé par le sujet
    ADD CONSTRAINT ck_trajets_duree   CHECK (fin IS NULL OR fin > debut),
    -- un trajet est soit en cours (ni fin ni arrivée), soit clôturé (les deux)
    ADD CONSTRAINT ck_trajets_cloture CHECK ((fin IS NULL) = (id_station_arrivee IS NULL)),
    -- 4.2 : le montant total d'un trajet est plafonné à 15,00 €
    ADD CONSTRAINT ck_trajets_montant CHECK (montant >= 0 AND montant <= 15);
-- La colonne montant est NULL pour les trajets existants : elle sera remplie
-- avec la fonction tarif_trajet (C1), une fois celle-ci écrite.

-- Règle 4.1 « un abonné ne peut pas avoir deux trajets en cours » : un CHECK ne voit
-- qu'une ligne, mais un INDEX UNIQUE FONCTIONNEL (MySQL >= 8.0.13) suffit :
--   l'expression vaut id_abonne pour un trajet en cours, NULL sinon ;
--   un index unique accepte autant de NULL qu'on veut, mais pas deux fois le même id.
-- Même idée pour le vélo : il ne peut pas faire deux trajets en cours à la fois.
CREATE UNIQUE INDEX uq_trajets_un_en_cours_par_abonne
    ON trajets ((IF(fin IS NULL, id_abonne, NULL)));
CREATE UNIQUE INDEX uq_trajets_un_en_cours_par_velo
    ON trajets ((IF(fin IS NULL, id_velo, NULL)));
-- Limite : les chevauchements entre trajets TERMINÉS (01 §8) ne peuvent pas être
-- interdits par une contrainte ; il faudrait un trigger.

ALTER TABLE maintenances
    MODIFY id_maintenance    INT         NOT NULL AUTO_INCREMENT,  -- pratique pour C4
    MODIFY id_velo           INT         NOT NULL,
    MODIFY date_debut        DATE        NOT NULL,
    MODIFY type_intervention VARCHAR(30) NOT NULL,
    -- cout reste NULL-able : NULL = coût inconnu (décision 01 §7)
    ADD CONSTRAINT ck_maint_dates CHECK (date_fin IS NULL OR date_fin >= date_debut),
    ADD CONSTRAINT ck_maint_type  CHECK (type_intervention IN
                                         ('freins', 'pneus', 'chaine', 'batterie', 'revision')),
    ADD CONSTRAINT ck_maint_cout  CHECK (cout >= 0);


-- =====================================================================
-- A2.2  INDEX
-- ---------------------------------------------------------------------
-- Rappels :
--  - InnoDB range chaque table selon sa clé primaire : chercher par id est déjà rapide.
--  - Une clé étrangère EXIGE un index sur la colonne fille ; si aucun n'existe,
--    MySQL le crée tout seul. On crée donc d'abord nos index composites dont la
--    PREMIÈRE colonne est la colonne de la clé étrangère : MySQL s'en servira pour
--    la clé étrangère au lieu d'en ajouter un autre.
--  - Un index composite (a, b) sert pour un filtre sur a, ou sur a puis b
--    (préfixe gauche), mais pas pour un filtre sur b seul.
--
--  - Avec 2 471 trajets, l'optimiseur préfère parfois lire toute la table : chaque
--    justification ci-dessous a été CONFIRMÉE par EXPLAIN sur les requêtes de
--    03_requetes.sql et 05_diagnostic.sql (velocite_travail, 22/12/2026).
--    key_len = 4 (taille d'un INT) : seule la 1re colonne de l'index sert à la
--    recherche ; « Using index condition » : la 2e colonne filtre dans l'index.
-- =====================================================================

-- B9 et D5 cherchent des trajets par date.
-- EXPLAIN B9 : « Range checked for each record (index map: 0x8) » : pour chaque jour
-- généré par la CTE, MySQL lit dans cet index la plage [jour ; jour + 1[ au lieu de
-- parcourir les 2 471 trajets. EXPLAIN D5 (corrigée) : type range, key
-- idx_trajets_debut, 15 lignes lues au lieu de 2 471.
-- Non utilisé par B8 : WEEK(debut) est une fonction appliquée à la colonne, ce qui
-- empêche l'usage de l'index (même défaut que D5) ; B8 regroupe de toute façon tous
-- les trajets, donc une lecture complète est normale.
CREATE INDEX idx_trajets_debut ON trajets (debut);

-- B1 compte les départs de chaque station sur le mois.
-- EXPLAIN B1 : type ref, key idx_trajets_depart_debut, key_len 4 : pour chaque station,
-- MySQL lit seulement ses trajets (environ 205) au lieu de toute la table, puis
-- filtre le mois. Sert aussi à la clé étrangère vers la station de départ.
CREATE INDEX idx_trajets_depart_debut ON trajets (id_station_depart, debut);

-- B2 (abonnés mensuels sans trajet valide dans le mois) et B7 (trajet le plus long
-- des abonnés de la station @p_station).
-- EXPLAIN B2 : type ref, key idx_trajets_abonne_debut, « Not exists » : MySQL change
-- le NOT IN en anti-jointure et cherche les trajets de chaque abonné (environ 8).
-- EXPLAIN B7 : type ref, même index, pour les 15 abonnés de la station.
-- Non utilisé par B4 : B4 additionne les trajets de TOUS les abonnés, une lecture
-- complète de la table est alors le plus rapide. Sert aussi à la clé étrangère vers
-- abonnes.
CREATE INDEX idx_trajets_abonne_debut ON trajets (id_abonne, debut);

-- B6 (trajets valides de chaque vélo), B10a (trajets qui se chevauchent sur un même
-- vélo) et B10b (trajet précédent du même vélo).
-- EXPLAIN B6 : type ref sur cet index ; EXPLAIN B10a et B10b : type ref, « Using
-- index condition » : MySQL trouve les trajets du même vélo (environ 61) et compare
-- les dates de début directement dans l'index. Sert aussi à la clé étrangère vers velos.
CREATE INDEX idx_trajets_velo_debut ON trajets (id_velo, debut);

-- Index volontairement NON créés :
--  - abonnes(formule) pour B2 : 3 valeurs seulement, chacune environ 1/3 des lignes.
--    Un index aussi peu sélectif coûte plus qu'il ne rapporte : lire la table est
--    aussi rapide.
--  - maintenances(id_velo) pour B6 : créé automatiquement par la clé étrangère.
--  - abonnes(id_station_ref) pour B7 : idem.


-- =====================================================================
-- A2.3  CLÉS ÉTRANGÈRES
-- ---------------------------------------------------------------------
-- Pas d'ON DELETE CASCADE : supprimer un abonné ne doit pas effacer son historique
-- de trajets, ni supprimer une station les trajets qui y sont passés. Le comportement
-- par défaut (RESTRICT) refuse ces suppressions, ce qui protège l'historique.
-- =====================================================================

ALTER TABLE velos
    ADD CONSTRAINT fk_velos_station
        FOREIGN KEY (id_station) REFERENCES stations (id_station);

ALTER TABLE abonnes
    ADD CONSTRAINT fk_abonnes_station_ref
        FOREIGN KEY (id_station_ref) REFERENCES stations (id_station);

ALTER TABLE trajets
    ADD CONSTRAINT fk_trajets_abonne
        FOREIGN KEY (id_abonne)          REFERENCES abonnes  (id_abonne),
    ADD CONSTRAINT fk_trajets_velo
        FOREIGN KEY (id_velo)            REFERENCES velos    (id_velo),
    ADD CONSTRAINT fk_trajets_station_depart
        FOREIGN KEY (id_station_depart)  REFERENCES stations (id_station),
    ADD CONSTRAINT fk_trajets_station_arrivee
        FOREIGN KEY (id_station_arrivee) REFERENCES stations (id_station);

ALTER TABLE maintenances
    ADD CONSTRAINT fk_maintenances_velo
        FOREIGN KEY (id_velo) REFERENCES velos (id_velo);

-- Vérification : les clés étrangères de trajets ont réutilisé nos index composites
-- (préfixe gauche) ; seule fk_trajets_station_arrivee, qui n'en avait pas, a reçu
-- un index créé automatiquement par MySQL.
SHOW INDEX FROM trajets;

-- Vérification : liste des contraintes posées (28 lignes)
SELECT TABLE_NAME, CONSTRAINT_NAME, CONSTRAINT_TYPE
FROM information_schema.TABLE_CONSTRAINTS
WHERE TABLE_SCHEMA = DATABASE()
  AND TABLE_NAME IN ('stations', 'velos', 'abonnes', 'trajets', 'maintenances')
ORDER BY TABLE_NAME, CONSTRAINT_TYPE, CONSTRAINT_NAME;


-- =====================================================================
-- A3  TABLE abonnements : historique des formules
-- ---------------------------------------------------------------------
-- Une ligne = une PÉRIODE de validité [date_debut, date_fin[ (date_fin exclue) :
-- l'abonnement est valide le jour d tant que date_debut <= d < date_fin.
-- date_fin NULL = pas d'échéance.
--
-- HYPOTHÈSES sur les durées de validité (à reprendre dans le journal) :
--   H1. ticket  : paiement à l'usage, sans engagement -> une seule ligne, sans
--                 échéance (date_fin NULL). C'est cohérent avec la tarification :
--                 0 minute gratuite, chaque tranche est payée.
--   H2. mensuel : période d'un mois à partir de la date d'inscription, RECONDUITE
--                 tacitement chaque mois.
--   H3. annuel  : période d'un an, reconduite tacitement chaque année.
--   H4. La reconduction est constatée jusqu'à la date de référence @date_ref = la
--       date du dernier trajet enregistré (fin des données). On ne prolonge pas
--       au-delà : après cette date, on n'a plus d'information.
--   H5. Aucun abonné n'a changé de formule (la base ne garde que la formule
--       actuelle) : tout son historique est dans sa formule actuelle.
--
-- Pourquoi la reconduction tacite (H2, H3) ? Les inscriptions vont de janvier 2025
-- à février 2026 et les trajets de mars à août 2026. Sans reconduction, un
-- abonnement mensuel serait expiré bien avant le premier trajet : la requête de
-- contrôle plus bas montre que près de la moitié des trajets (45,9 %) tomberait
-- alors hors abonnement. Or les abonnés continuent à rouler : ils renouvellent donc.
-- =====================================================================

CREATE TABLE abonnements (
    id_abonnement INT AUTO_INCREMENT PRIMARY KEY,
    id_abonne     INT         NOT NULL,
    formule       VARCHAR(10) NOT NULL,
    date_debut    DATE        NOT NULL,
    date_fin      DATE        NULL,          -- exclue ; NULL = sans échéance
    CONSTRAINT fk_abonnements_abonne  FOREIGN KEY (id_abonne) REFERENCES abonnes (id_abonne),
    CONSTRAINT ck_abonnements_formule CHECK (formule IN ('ticket', 'mensuel', 'annuel')),
    CONSTRAINT ck_abonnements_dates   CHECK (date_fin IS NULL OR date_fin > date_debut),
    -- un abonné ne commence pas deux périodes le même jour ; sert aussi d'index
    -- pour la clé étrangère et pour « quelle période couvre la date d ? »
    CONSTRAINT uq_abonnements_periode UNIQUE (id_abonne, date_debut)
) DEFAULT CHARSET = utf8mb4;

SET @date_ref = (SELECT DATE(MAX(debut)) FROM trajets);   -- (2026-08-31)

-- Migration (INSERT ... SELECT). Une CTE récursive numérote les périodes k = 0, 1, 2...
-- La période k va de  origine + k mois  à  origine + (k+1) mois  (ou ans).
-- On calcule toujours à partir de l'ORIGINE, jamais d'une période à l'autre : en
-- enchaînant +1 mois, une inscription du 31 janvier dériverait (31/01 -> 28/02 -> 28/03...),
-- alors que 31/01 + 2 mois donne bien 31/03.
INSERT INTO abonnements (id_abonne, formule, date_debut, date_fin)
WITH RECURSIVE periodes AS (
    SELECT id_abonne, formule, date_inscription AS origine, 0 AS k
    FROM abonnes
    WHERE formule IN ('mensuel', 'annuel')
    UNION ALL
    SELECT id_abonne, formule, origine, k + 1
    FROM periodes
    -- on ouvre la période k+1 seulement si elle commence au plus tard à @date_ref
    WHERE CASE formule
              WHEN 'mensuel' THEN origine + INTERVAL (k + 1) MONTH
              ELSE                origine + INTERVAL (k + 1) YEAR
          END <= @date_ref
)
SELECT id_abonne, formule,
       CASE formule WHEN 'mensuel' THEN origine + INTERVAL k MONTH
                    ELSE                origine + INTERVAL k YEAR END,
       CASE formule WHEN 'mensuel' THEN origine + INTERVAL (k + 1) MONTH
                    ELSE                origine + INTERVAL (k + 1) YEAR END
FROM periodes
UNION ALL
SELECT id_abonne, 'ticket', date_inscription, NULL
FROM abonnes
WHERE formule = 'ticket';
-- (1 750 lignes insérées)

-- Contrôle 1 : nombre de périodes par formule (3 lignes : annuel 152 · mensuel 1 502 · ticket 96)
SELECT formule, COUNT(*) AS nb_periodes, COUNT(DISTINCT id_abonne) AS nb_abonnes,
       MIN(date_debut) AS premiere, MAX(date_fin) AS derniere_fin
FROM abonnements
GROUP BY formule;

-- Contrôle 2 : chaque abonné a au moins une période (résultat : 0)
SELECT COUNT(*) AS abonnes_sans_periode
FROM abonnes a
WHERE NOT EXISTS (SELECT 1 FROM abonnements p WHERE p.id_abonne = a.id_abonne);

-- Contrôle 3 : trajets effectués hors de toute période de validité
--   (a) avec nos hypothèses (résultat : 0)
SELECT COUNT(*) AS trajets_hors_abonnement
FROM trajets t
WHERE NOT EXISTS (SELECT 1 FROM abonnements p
                   WHERE p.id_abonne = t.id_abonne
                     AND p.date_debut <= DATE(t.debut)
                     AND (p.date_fin IS NULL OR DATE(t.debut) < p.date_fin));

--   (b) si l'on supposait AUCUNE reconduction (une seule période par abonné)
--       -> justifie H2/H3 (résultat : 1 134 trajets sur 2 471, soit 45,9 %)
SELECT COUNT(*) AS trajets_hors_abonnement_sans_reconduction,
       ROUND(100 * COUNT(*) / (SELECT COUNT(*) FROM trajets), 1) AS pct
FROM trajets t
JOIN abonnes a ON a.id_abonne = t.id_abonne
WHERE a.formule <> 'ticket'
  AND DATE(t.debut) >= CASE a.formule
                           WHEN 'mensuel' THEN a.date_inscription + INTERVAL 1 MONTH
                           ELSE                a.date_inscription + INTERVAL 1 YEAR
                       END;

-- Exemple d'usage : abonnés dont l'abonnement est valide le jour @d
-- (pour l'état au jour même, prendre @d = CURDATE() ; avec H4, les formules
--  mensuelles apparaîtront alors expirées, faute d'information après @date_ref)
SET @d = @date_ref;
SELECT p.formule, COUNT(*) AS abonnes_valides_le_jour_d
FROM abonnements p
WHERE p.date_debut <= @d AND (p.date_fin IS NULL OR @d < p.date_fin)
GROUP BY p.formule;
