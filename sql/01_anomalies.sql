-- =====================================================================
--  01_anomalies.sql — Partie A1 : audit et traitement des données
--  Projet VéloCité — Groupe N° __
--
--  Ordre d'exécution : velos_generation.sql  ->  01_anomalies.sql  ->  02_schema.sql ...
--  Rejouable : les tables d'archive sont supprimées puis recréées.
--
--  Les nombres en commentaire ont été obtenus en exécutant ce script avec la
--    graine du GROUPE 12507072 (MySQL 8.0.46, le 20/12/2026), juste après
--    velos_generation.sql. Pour les revérifier : SELECT * FROM v_audit; avant et
--    après le traitement.
--
--  Principes suivis pour tous les traitements (à reprendre dans le journal) :
--    1. on n'invente pas de donnée : on corrige seulement ce qui se déduit
--       d'une autre donnée de la base ;
--    2. on ne détruit rien sans trace : une ligne retirée est d'abord copiée
--       dans une table d'archive, avec le motif ;
--    3. ce qu'on ne peut pas trancher est signalé et conservé.
-- =====================================================================

-- USE nom_de_votre_base;
SET NAMES utf8mb4;
SET SQL_SAFE_UPDATES = 0;   -- Workbench refuse sinon les UPDATE/DELETE sans clé (erreur 1175)


-- =====================================================================
-- 0. TABLEAU DE BORD D'AUDIT
--    Une ligne par contrôle, avec le nombre de lignes concernées.
--    On l'interroge AVANT le traitement (état brut) puis APRÈS (vérification).
--    Les contrôles 11 à 20 sont des contrôles « de routine » (clés orphelines,
--    valeurs hors domaine...) : ils valent 0 avec notre graine, mais les
--    exécuter prouve qu'on les a vérifiés. Le 18 dépend de la graine : environ
--    3 % des graines donnent deux trajets en cours au même abonné (traité en §4).
-- =====================================================================
CREATE OR REPLACE VIEW v_audit AS
-- ---- Anomalies -------------------------------------------------------
SELECT 1 AS num, 'abonnes' AS table_concernee,
       'Abonné inscrit deux fois (même e-mail à la casse près, mêmes informations)' AS controle,
       (SELECT COUNT(*) FROM abonnes d
         WHERE EXISTS (SELECT 1 FROM abonnes o
                        WHERE LOWER(o.email) = LOWER(d.email)
                          AND o.id_abonne < d.id_abonne)) AS nb_lignes
UNION ALL
SELECT 2, 'trajets', 'Trajet terminé dont la fin précède le début',
       (SELECT COUNT(*) FROM trajets WHERE fin < debut)
UNION ALL
SELECT 3, 'trajets', 'Trajet rattaché à un abonné inexistant',
       (SELECT COUNT(*) FROM trajets t
         WHERE NOT EXISTS (SELECT 1 FROM abonnes a WHERE a.id_abonne = t.id_abonne))
UNION ALL
SELECT 4, 'trajets/velos', 'Trajet en cours dont le vélo est pourtant rangé dans une station',
       (SELECT COUNT(*) FROM trajets t JOIN velos v ON v.id_velo = t.id_velo
         WHERE t.fin IS NULL AND v.id_station IS NOT NULL)
UNION ALL
SELECT 5, 'maintenances', 'Intervention sans date de fin alors que le vélo a roulé les jours suivants',
       (SELECT COUNT(*) FROM maintenances m
         WHERE m.date_fin IS NULL
           AND EXISTS (SELECT 1 FROM trajets t
                        WHERE t.id_velo = m.id_velo AND t.fin > t.debut
                          AND t.debut >= m.date_debut + INTERVAL 1 DAY))
UNION ALL
SELECT 6, 'velos/maintenances', 'Vélo « disponible » alors qu''une intervention est ouverte',
       (SELECT COUNT(*) FROM velos v
         WHERE v.etat = 'disponible'
           AND EXISTS (SELECT 1 FROM maintenances m
                        WHERE m.id_velo = v.id_velo AND m.date_fin IS NULL))
UNION ALL
SELECT 7, 'velos/maintenances', 'Vélo « en_maintenance » sans aucune intervention ouverte',
       (SELECT COUNT(*) FROM velos v
         WHERE v.etat = 'en_maintenance'
           AND NOT EXISTS (SELECT 1 FROM maintenances m
                            WHERE m.id_velo = v.id_velo AND m.date_fin IS NULL))
UNION ALL
SELECT 8, 'maintenances', 'Intervention sans coût renseigné',
       (SELECT COUNT(*) FROM maintenances WHERE cout IS NULL)
UNION ALL
SELECT 9, 'trajets', 'Trajet valide qui en chevauche un autre sur le même vélo',
       (SELECT COUNT(DISTINCT t1.id_trajet)
          FROM trajets t1 JOIN trajets t2
            ON t2.id_velo = t1.id_velo AND t2.id_trajet <> t1.id_trajet
           AND t1.debut < t2.fin AND t2.debut < t1.fin
         WHERE t1.fin > t1.debut AND t2.fin > t2.debut)
UNION ALL
SELECT 10, 'trajets/maintenances', 'Trajet valide commencé strictement pendant une intervention clôturée',
       (SELECT COUNT(DISTINCT t.id_trajet)
          FROM trajets t JOIN maintenances m ON m.id_velo = t.id_velo
         WHERE t.fin > t.debut AND m.date_fin IS NOT NULL
           AND DATE(t.debut) > m.date_debut AND DATE(t.debut) < m.date_fin)
-- ---- Contrôles de routine (valeur normale : 0) -------------------------
UNION ALL
SELECT 11, 'trajets', 'Trajet sur un vélo inexistant',
       (SELECT COUNT(*) FROM trajets t
         WHERE NOT EXISTS (SELECT 1 FROM velos v WHERE v.id_velo = t.id_velo))
UNION ALL
SELECT 12, 'trajets', 'Trajet avec une station de départ ou d''arrivée inexistante',
       (SELECT COUNT(*) FROM trajets t
         WHERE NOT EXISTS (SELECT 1 FROM stations s WHERE s.id_station = t.id_station_depart)
            OR (t.id_station_arrivee IS NOT NULL
                AND NOT EXISTS (SELECT 1 FROM stations s WHERE s.id_station = t.id_station_arrivee)))
UNION ALL
SELECT 13, 'maintenances', 'Intervention sur un vélo inexistant',
       (SELECT COUNT(*) FROM maintenances m
         WHERE NOT EXISTS (SELECT 1 FROM velos v WHERE v.id_velo = m.id_velo))
UNION ALL
SELECT 14, 'velos/abonnes', 'Station (du vélo ou de référence de l''abonné) inexistante',
       (SELECT COUNT(*) FROM velos v
         WHERE v.id_station IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM stations s WHERE s.id_station = v.id_station))
     + (SELECT COUNT(*) FROM abonnes a
         WHERE a.id_station_ref IS NOT NULL
           AND NOT EXISTS (SELECT 1 FROM stations s WHERE s.id_station = a.id_station_ref))
UNION ALL
SELECT 15, 'toutes', 'Valeur hors domaine (état, type de vélo, formule, type d''intervention)',
       (SELECT COUNT(*) FROM velos WHERE etat NOT IN ('disponible','en_maintenance','hors_service')
                                      OR type_velo NOT IN ('classique','electrique'))
     + (SELECT COUNT(*) FROM abonnes WHERE formule NOT IN ('ticket','mensuel','annuel'))
     + (SELECT COUNT(*) FROM maintenances
         WHERE type_intervention NOT IN ('freins','pneus','chaine','batterie','revision'))
UNION ALL
SELECT 16, 'velos', 'Vélo non disponible mais présent dans une station',
       (SELECT COUNT(*) FROM velos WHERE etat <> 'disponible' AND id_station IS NOT NULL)
UNION ALL
SELECT 17, 'stations', 'Station contenant plus de vélos que sa capacité',
       (SELECT COUNT(*) FROM stations s
         WHERE s.capacite < (SELECT COUNT(*) FROM velos v WHERE v.id_station = s.id_station))
UNION ALL
SELECT 18, 'trajets', 'Trajet en cours alors qu''un trajet en cours plus récent existe (même abonné ou même vélo)',
       (SELECT COUNT(*) FROM trajets t
         WHERE t.fin IS NULL
           AND EXISTS (SELECT 1 FROM trajets t2
                        WHERE t2.fin IS NULL AND t2.id_trajet <> t.id_trajet
                          AND (t2.id_abonne = t.id_abonne OR t2.id_velo = t.id_velo)
                          AND (t2.debut > t.debut
                               OR (t2.debut = t.debut AND t2.id_trajet > t.id_trajet))))
UNION ALL
SELECT 19, 'trajets', 'Trajet à moitié clôturé (fin renseignée sans station d''arrivée, ou l''inverse)',
       (SELECT COUNT(*) FROM trajets WHERE (fin IS NULL) <> (id_station_arrivee IS NULL))
UNION ALL
SELECT 20, 'maintenances', 'Intervention dont la fin précède le début',
       (SELECT COUNT(*) FROM maintenances WHERE date_fin < date_debut)
-- ---- Pour information (pas des anomalies) ------------------------------
UNION ALL
SELECT 21, 'trajets', 'Info : trajets en cours (ni fin ni station d''arrivée)',
       (SELECT COUNT(*) FROM trajets WHERE fin IS NULL)
UNION ALL
SELECT 22, 'abonnes', 'Info : abonnés sans station de référence (NULL autorisé)',
       (SELECT COUNT(*) FROM abonnes WHERE id_station_ref IS NULL);

-- État brut (graine 12507072) :
--   1 → 6 · 2 → 17 · 3 → 6 · 4 → 3 · 5 → 10 · 6 → 5 · 7 → 4 · 8 → 7 · 9 → 207 · 10 → 92
--   11 à 20 → 0 · 21 → 6 · 22 → 34
SELECT * FROM v_audit ORDER BY num;


-- =====================================================================
-- 1. ABONNÉS EN DOUBLE
-- ---------------------------------------------------------------------
-- Constat : 6 abonnés ont été réinscrits avec un nouvel identifiant (6 lignes).
-- Piège : chercher les doublons par (nom, prénom) donne de FAUX doublons.
--   Il n'y a que 20 noms × 20 prénoms = 400 combinaisons pour 300 personnes :
--   les homonymes sont nombreux. La requête suivante le montre (84 lignes : 84 couples
--   nom-prénom partagés par 247 abonnés, doublons compris puisqu'elle tourne avant leur
--   suppression). Hormis les 6 réinscriptions, ce ne sont PAS des doublons : leurs
--   e-mails diffèrent.
SELECT nom, prenom, COUNT(*) AS nb_homonymes
FROM abonnes
GROUP BY nom, prenom
HAVING COUNT(*) > 1
ORDER BY nb_homonymes DESC, nom, prenom;

-- Bonne détection : même e-mail à la casse près ET mêmes informations.
--   - LOWER() rend l'intention explicite (le doublon a son e-mail en MAJUSCULES) ;
--   - <=> est l'égalité « NULL-safe » : id_station_ref peut être NULL des deux
--     côtés, et NULL = NULL vaut NULL (donc faux), alors que NULL <=> NULL vaut 1.
SELECT d.id_abonne AS id_doublon, o.id_abonne AS id_original,
       d.email AS email_doublon, o.email AS email_original
FROM abonnes d
JOIN abonnes o
  ON LOWER(o.email) = LOWER(d.email)
 AND o.id_abonne < d.id_abonne
 AND o.nom = d.nom AND o.prenom = d.prenom
 AND o.date_inscription = d.date_inscription
 AND o.formule = d.formule
 AND o.id_station_ref <=> d.id_station_ref;
-- (6 lignes : doublons 324, 374, 424, 474, 524, 574 des abonnés 24, 74, ..., 274)

-- Autre conséquence : la collation par défaut (utf8mb4_0900_ai_ci) ignore la casse,
-- donc pour MySQL 'a@b.fr' = 'A@B.FR'. Une contrainte UNIQUE(email) serait refusée
-- tant que les doublons sont là (voir 02_schema.sql).

-- Traitement : on garde l'inscription la plus ancienne (plus petit id) ; le doublon
-- est archivé puis supprimé. Ses éventuels trajets sont rattachés à l'original
-- (aucun ici : les trajets ne référencent que les id 1 à 300, mais la requête reste
-- correcte quelle que soit la graine).
DROP TABLE IF EXISTS abonnes_doublons;
CREATE TABLE abonnes_doublons (
    id_abonne        INT PRIMARY KEY,
    nom              VARCHAR(40),
    prenom           VARCHAR(40),
    email            VARCHAR(100),
    date_inscription DATE,
    formule          VARCHAR(10),
    id_station_ref   INT,
    id_abonne_conserve INT NOT NULL,
    motif            VARCHAR(100) NOT NULL,
    date_archivage   DATETIME DEFAULT CURRENT_TIMESTAMP
) DEFAULT CHARSET = utf8mb4;

START TRANSACTION;

INSERT INTO abonnes_doublons
    (id_abonne, nom, prenom, email, date_inscription, formule, id_station_ref,
     id_abonne_conserve, motif)
SELECT d.id_abonne, d.nom, d.prenom, d.email, d.date_inscription, d.formule, d.id_station_ref,
       MIN(o.id_abonne), 'réinscription : même e-mail à la casse près, mêmes informations'
FROM abonnes d
JOIN abonnes o
  ON LOWER(o.email) = LOWER(d.email)
 AND o.id_abonne < d.id_abonne
 AND o.nom = d.nom AND o.prenom = d.prenom
 AND o.date_inscription = d.date_inscription
 AND o.formule = d.formule
 AND o.id_station_ref <=> d.id_station_ref
GROUP BY d.id_abonne, d.nom, d.prenom, d.email, d.date_inscription, d.formule, d.id_station_ref;

UPDATE trajets t
JOIN abonnes_doublons d ON d.id_abonne = t.id_abonne
SET t.id_abonne = d.id_abonne_conserve;          -- (0 ligne)

DELETE a FROM abonnes a
JOIN abonnes_doublons d ON d.id_abonne = a.id_abonne;   -- (6 lignes)

-- Les e-mails sont stockés en minuscules (pas de condition WHERE : avec une
-- collation insensible à la casse, « email <> LOWER(email) » serait toujours faux).
UPDATE abonnes SET email = LOWER(email);

COMMIT;


-- =====================================================================
-- 2 et 3. TRAJETS INEXPLOITABLES : DURÉE NÉGATIVE OU ABONNÉ INEXISTANT
-- ---------------------------------------------------------------------
-- Constat 2 : des trajets se terminent AVANT d'avoir commencé (17 lignes).
--   Leur vraie durée est inconnue : inverser début et fin, ou mettre fin à NULL,
--   reviendrait à inventer (et un fin NULL en ferait des trajets « en cours »).
-- Constat 3 : des trajets pointent vers des abonnés 9000 à 9004, qui n'existent
--   pas (6 lignes, toutes sur l'id 9003 : trajets 333, 733, 1133, 1533, 1933 et
--   2333). On ne peut ni les facturer ni les
--   rattacher à quelqu'un.
SELECT id_trajet, id_abonne, debut, fin,
       TIMESTAMPDIFF(MINUTE, debut, fin) AS duree_min
FROM trajets
WHERE fin < debut;

SELECT t.id_trajet, t.id_abonne, t.debut
FROM trajets t
LEFT JOIN abonnes a ON a.id_abonne = t.id_abonne
WHERE a.id_abonne IS NULL;

-- Traitement : archivage dans trajets_rejetes (avec le motif) puis suppression.
-- Pourquoi ne pas les laisser dans la table ? Parce que les contraintes de
-- 02_schema.sql (CHECK fin > debut, clé étrangère vers abonnes) seraient refusées.
-- Les statistiques n'en souffrent pas : le cahier des charges exclut déjà les
-- trajets non valides. Un seul INSERT couvre les deux motifs, ce qui évite
-- d'archiver deux fois un trajet qui cumulerait les deux défauts.
DROP TABLE IF EXISTS trajets_rejetes;
CREATE TABLE trajets_rejetes (
    id_trajet          INT PRIMARY KEY,
    id_abonne          INT,
    id_velo            INT,
    id_station_depart  INT,
    id_station_arrivee INT,
    debut              DATETIME,
    fin                DATETIME,
    motif              VARCHAR(100) NOT NULL,
    date_archivage     DATETIME DEFAULT CURRENT_TIMESTAMP
) DEFAULT CHARSET = utf8mb4;

START TRANSACTION;

INSERT INTO trajets_rejetes
    (id_trajet, id_abonne, id_velo, id_station_depart, id_station_arrivee, debut, fin, motif)
SELECT t.id_trajet, t.id_abonne, t.id_velo, t.id_station_depart, t.id_station_arrivee,
       t.debut, t.fin,
       CONCAT_WS(' + ',
                 IF(t.fin < t.debut,       'fin antérieure au début', NULL),
                 IF(a.id_abonne IS NULL,   'abonné inexistant',       NULL))
FROM trajets t
LEFT JOIN abonnes a ON a.id_abonne = t.id_abonne
WHERE t.fin < t.debut
   OR a.id_abonne IS NULL;                        -- (23 lignes = 17 + 6, aucun trajet ne cumule les deux)

DELETE t FROM trajets t
JOIN trajets_rejetes r ON r.id_trajet = t.id_trajet;     -- (23 lignes)

COMMIT;


-- =====================================================================
-- 4. TRAJETS EN COURS INCOHÉRENTS
-- ---------------------------------------------------------------------
-- 4a. Plusieurs trajets en cours pour un même abonné (ou un même vélo).
-- La règle 4.1 l'interdit, et l'index unique de 02_schema.sql serait refusé.
-- Ce cas n'apparaît pas avec notre graine (0), mais avec environ 3 % des
-- graines (deux des 6 trajets en cours tirés pour le même abonné).
-- Choix : on garde le trajet en cours le PLUS RÉCENT, le seul qui peut encore
-- être réellement en cours ; le plus ancien n'a jamais été clôturé. On l'archive :
-- rien n'est perdu pour les statistiques, un trajet non terminé n'est pas valide.
SELECT t.id_trajet, t.id_abonne, t.id_velo, t.debut
FROM trajets t
WHERE t.fin IS NULL
  AND EXISTS (SELECT 1 FROM trajets t2
               WHERE t2.fin IS NULL AND t2.id_trajet <> t.id_trajet
                 AND (t2.id_abonne = t.id_abonne OR t2.id_velo = t.id_velo)
                 AND (t2.debut > t.debut
                      OR (t2.debut = t.debut AND t2.id_trajet > t.id_trajet)));
-- (0 ligne)

START TRANSACTION;

INSERT INTO trajets_rejetes
    (id_trajet, id_abonne, id_velo, id_station_depart, id_station_arrivee, debut, fin, motif)
SELECT t.id_trajet, t.id_abonne, t.id_velo, t.id_station_depart, t.id_station_arrivee,
       t.debut, t.fin,
       'en cours alors qu''un trajet en cours plus récent existe (même abonné ou vélo)'
FROM trajets t
WHERE t.fin IS NULL
  AND EXISTS (SELECT 1 FROM trajets t2
               WHERE t2.fin IS NULL AND t2.id_trajet <> t.id_trajet
                 AND (t2.id_abonne = t.id_abonne OR t2.id_velo = t.id_velo)
                 AND (t2.debut > t.debut
                      OR (t2.debut = t.debut AND t2.id_trajet > t.id_trajet)));

DELETE t FROM trajets t
JOIN trajets_rejetes r ON r.id_trajet = t.id_trajet;      -- (0 ligne)

COMMIT;

-- 4b. Trajets en cours dont le vélo est rangé en station.
-- Constat : un trajet en cours (fin NULL) signifie que le vélo roule, il ne peut
-- donc pas être dans une station. Or certains le sont (3 sur 6 : vélos 1, 18 et 30).
SELECT t.id_trajet, t.id_abonne, t.debut, v.id_velo, v.etat, v.id_station
FROM trajets t
JOIN velos v ON v.id_velo = t.id_velo
WHERE t.fin IS NULL;

-- Deux lectures possibles (à reprendre dans le journal) :
--   (a) le trajet dit vrai : le vélo est sorti, il faut le retirer de la station ;
--   (b) le vélo dit vrai : il a été rendu, il faut clôturer le trajet... mais à
--       quelle heure ? Ce serait inventer une fin et un montant.
-- Choix : (a), car il n'invente rien. C'est aussi l'état que produira la procédure
-- emprunter_velo (C2) : vélo « disponible », sans station, pendant le trajet.
-- Remarque : ces trajets ont commencé entre mars et août 2026 ; ils sont « en cours »
-- depuis des mois. On les conserve (le sujet les présente comme des trajets en cours),
-- mais c'est une zone d'ombre à signaler dans le journal.
UPDATE velos v
JOIN trajets t ON t.id_velo = v.id_velo AND t.fin IS NULL
SET v.id_station = NULL;                           -- (3 lignes)


-- =====================================================================
-- 5 et 6. INTERVENTIONS JAMAIS CLÔTURÉES ET ÉTAT DES VÉLOS
-- ---------------------------------------------------------------------
-- Constat : 10 interventions n'ont pas de date de fin (10 lignes). Le sujet dit
-- qu'une date de fin vide signifie « intervention non terminée ». Mais pour
-- CHACUNE, le vélo a ensuite effectué des dizaines de trajets :
SELECT m.id_maintenance, m.id_velo, v.etat, m.date_debut, m.type_intervention,
       COUNT(t.id_trajet)  AS nb_trajets_apres,
       MIN(t.debut)        AS premier_trajet_apres
FROM maintenances m
JOIN velos v ON v.id_velo = m.id_velo
LEFT JOIN trajets t
       ON t.id_velo = m.id_velo
      AND t.fin > t.debut
      AND t.debut >= m.date_debut + INTERVAL 1 DAY
WHERE m.date_fin IS NULL
GROUP BY m.id_maintenance, m.id_velo, v.etat, m.date_debut, m.type_intervention
ORDER BY m.id_velo;
-- (10 lignes, de 6 à 68 trajets valides après le début de l'intervention)
-- Un vélo en réparation ne roule pas : ces interventions sont terminées, mais
-- personne n'a saisi la date de fin. Conséquence visible : 5 vélos sont
-- « disponibles » avec une intervention ouverte (contrôle 6 : vélos 6, 17, 28, 33, 40).

-- Traitement : on clôture ces interventions à une date ESTIMÉE, qui est une borne
-- sûre : le jour du premier trajet qui suit (au plus tard ce jour-là, le vélo
-- roulait de nouveau). On garde la trace de chaque estimation.
-- Une intervention ouverte SANS trajet ensuite reste ouverte : elle est
-- vraisemblablement réellement en cours.
DROP TABLE IF EXISTS maintenances_clotures_estimees;
CREATE TABLE maintenances_clotures_estimees (
    id_maintenance       INT PRIMARY KEY,
    date_fin_estimee     DATE NOT NULL,
    nb_trajets_apres     INT NOT NULL,
    motif                VARCHAR(150) NOT NULL,
    date_archivage       DATETIME DEFAULT CURRENT_TIMESTAMP
) DEFAULT CHARSET = utf8mb4;

-- Trace des vélos remis en service à la suite d'une clôture estimée (voir plus bas).
-- Créée ici, AVANT la transaction : un CREATE TABLE valide implicitement la
-- transaction en cours, il ne doit donc pas se trouver entre START et COMMIT.
DROP TABLE IF EXISTS velos_remises_en_service;
CREATE TABLE velos_remises_en_service (
    id_velo              INT PRIMARY KEY,
    ancien_etat          VARCHAR(20) NOT NULL,
    ancienne_station     INT NULL,
    id_maintenance       INT NOT NULL,
    motif                VARCHAR(150) NOT NULL,
    date_archivage       DATETIME DEFAULT CURRENT_TIMESTAMP
) DEFAULT CHARSET = utf8mb4;

START TRANSACTION;

INSERT INTO maintenances_clotures_estimees
    (id_maintenance, date_fin_estimee, nb_trajets_apres, motif)
SELECT m.id_maintenance,
       DATE(MIN(t.debut)),
       COUNT(*),
       'date de fin absente ; le vélo a roulé ensuite : clôture au jour du premier trajet suivant'
FROM maintenances m
JOIN trajets t
  ON t.id_velo = m.id_velo
 AND t.fin > t.debut
 AND t.debut >= m.date_debut + INTERVAL 1 DAY
WHERE m.date_fin IS NULL
GROUP BY m.id_maintenance;                         -- (10 lignes)

UPDATE maintenances m
JOIN maintenances_clotures_estimees e ON e.id_maintenance = m.id_maintenance
SET m.date_fin = e.date_fin_estimee;               -- (10 lignes)

-- Les interventions qui restent ouvertes sont réelles : le vélo correspondant doit
-- être en maintenance et hors station (règle que fera respecter le trigger de C4).
UPDATE velos v
SET v.etat = 'en_maintenance', v.id_station = NULL
WHERE v.etat = 'disponible'
  AND EXISTS (SELECT 1 FROM maintenances m
               WHERE m.id_velo = v.id_velo AND m.date_fin IS NULL);   -- (0 ligne :
--   les 10 interventions ouvertes ont toutes été clôturées ci-dessus)

-- Vélo qui SORT de maintenance (zone d'ombre du sujet, décision prise le 20/12).
-- Un vélo « en_maintenance » dont on vient de clôturer l'intervention par estimation,
-- et qui n'en a plus aucune d'ouverte, est remis en service : état « disponible »,
-- sans station. C'est la même règle que le trigger de C4 appliquera à la clôture
-- d'une intervention : une seule règle pour tout le projet.
--   Pourquoi sans station ? On ne sait pas où le vélo a été déposé ; et un vélo
--   pris par un trajet en cours est « disponible et hors station », comme après
--   emprunter_velo (C2) et comme en §4b.
-- Options écartées : laisser « en_maintenance » (notre nettoyage créerait alors une
-- anomalie de plus : contrôle 7 de 4 à 5) ; ne pas clôturer l'intervention (le vélo
-- a pourtant roulé ensuite) ; « hors_service » (rien ne l'indique).
-- On ne touche pas aux vélos déjà « en_maintenance » sans intervention ouverte dans
-- l'état brut (cas inverse ci-dessous) : aucune clôture de notre part ne les concerne.
INSERT INTO velos_remises_en_service
    (id_velo, ancien_etat, ancienne_station, id_maintenance, motif)
SELECT v.id_velo, v.etat, v.id_station, MAX(e.id_maintenance),
       'intervention clôturée par estimation (01 §5) : vélo remis en service, sans station'
FROM velos v
JOIN maintenances m                   ON m.id_velo = v.id_velo
JOIN maintenances_clotures_estimees e ON e.id_maintenance = m.id_maintenance
WHERE v.etat = 'en_maintenance'
  AND NOT EXISTS (SELECT 1 FROM maintenances m2
                   WHERE m2.id_velo = v.id_velo AND m2.date_fin IS NULL)
GROUP BY v.id_velo, v.etat, v.id_station;          -- (1 ligne : vélo 27, intervention 96)

UPDATE velos v
JOIN velos_remises_en_service r ON r.id_velo = v.id_velo
SET v.etat = 'disponible', v.id_station = NULL;    -- (1 ligne)

COMMIT;

-- Cas inverse, NON corrigé : vélos « en_maintenance » sans intervention ouverte
-- (4 dans l'état brut : vélos 11, 25, 31, 32). On ne sait ni quand l'intervention a
-- commencé, ni dans quelle station remettre le vélo : corriger serait inventer.
-- On les laisse en l'état et on le signale dans le journal.
-- Ils sont toujours 4 après le traitement (4 lignes) : sans la remise en service
-- ci-dessus, le vélo 27 (intervention 96 ouverte le 13/01/2026, clôturée au 06/03/2026
-- par estimation) serait venu s'y ajouter.
SELECT v.id_velo, v.etat,
       (SELECT MAX(m.date_fin) FROM maintenances m WHERE m.id_velo = v.id_velo) AS derniere_fin
FROM velos v
WHERE v.etat = 'en_maintenance'
  AND NOT EXISTS (SELECT 1 FROM maintenances m
                   WHERE m.id_velo = v.id_velo AND m.date_fin IS NULL);


-- =====================================================================
-- 7. INTERVENTIONS SANS COÛT
-- ---------------------------------------------------------------------
-- Constat : 7 interventions ont un coût NULL (7 lignes).
SELECT id_maintenance, id_velo, date_debut, type_intervention, cout
FROM maintenances
WHERE cout IS NULL;
-- Options : 0 (faux : l'intervention n'était sans doute pas gratuite, et cela tire
-- les moyennes vers le bas), moyenne du même type d'intervention (on invente une
-- valeur), ou NULL conservé.
-- Choix : on CONSERVE NULL, qui veut dire « inconnu » et dit donc la vérité.
-- À savoir pour les requêtes : SUM et AVG ignorent les NULL, donc le coût total
-- d'un vélo concerné est un minimum ; COALESCE(SUM(cout), 0) ne sert que pour un
-- vélo sans aucune intervention (cas de B6 et D1).
-- Aucune modification.


-- =====================================================================
-- 8. TRAJETS QUI SE CHEVAUCHENT SUR UN MÊME VÉLO
-- ---------------------------------------------------------------------
-- Deux intervalles [d1, f1[ et [d2, f2[ se chevauchent si et seulement si
-- d1 < f2 ET d2 < f1. La condition t1.id_trajet < t2.id_trajet évite de compter
-- chaque paire deux fois.
SELECT t1.id_velo,
       t1.id_trajet AS trajet_1, t1.debut AS debut_1, t1.fin AS fin_1,
       t2.id_trajet AS trajet_2, t2.debut AS debut_2, t2.fin AS fin_2
FROM trajets t1
JOIN trajets t2
  ON t2.id_velo = t1.id_velo
 AND t1.id_trajet < t2.id_trajet
 AND t1.debut < t2.fin
 AND t2.debut < t1.fin
WHERE t1.fin > t1.debut AND t2.fin > t2.debut
ORDER BY t1.id_velo, t1.debut;
-- (109 lignes = 109 paires ; 207 trajets différents impliqués, soit 8,4 % des 2 477 trajets)
-- Choix : CONSERVÉS et signalés. Rien ne permet de savoir lequel des deux trajets
-- est faux, et en supprimer 207 fausserait toutes les statistiques.
-- (B10 y revient avec l'analyse détaillée.)


-- =====================================================================
-- 9. TRAJETS PENDANT UNE INTERVENTION CLÔTURÉE
-- ---------------------------------------------------------------------
-- On ne compte que les trajets commencés STRICTEMENT entre le jour de début et le
-- jour de fin : les dates de maintenance n'ont pas d'heure, un trajet le jour même
-- peut avoir eu lieu avant la prise en charge ou après la remise en service.
SELECT t.id_trajet, t.id_velo, t.debut, m.id_maintenance, m.date_debut, m.date_fin
FROM trajets t
JOIN maintenances m ON m.id_velo = t.id_velo
WHERE t.fin > t.debut
  AND m.date_fin IS NOT NULL
  AND DATE(t.debut) > m.date_debut
  AND DATE(t.debut) < m.date_fin
ORDER BY t.id_velo, t.debut;
-- (92 lignes, dans l'état brut comme après traitement : aucun de ces trajets n'a été
--  archivé en section 2, et les clôtures estimées de la section 5 n'en ajoutent
--  aucun : elles tombent le jour même du premier trajet suivant.)
-- Choix : CONSERVÉS et signalés, comme les chevauchements.


-- =====================================================================
-- 10. VÉRIFICATION APRÈS TRAITEMENT
-- =====================================================================
SELECT * FROM v_audit ORDER BY num;
-- Obtenu (graine 12507072) : 1 → 0 · 2 → 0 · 3 → 0 · 4 → 0 · 5 → 0 · 6 → 0
--   7 → 4 (conservés, voir §5-6) · 8 → 7 (conservé)
--   9 → 207 · 10 → 92 (conservés) · 11 à 20 → 0 · 21 → 6 · 22 → 34
SELECT 'abonnes' AS table_name, COUNT(*) AS nb_lignes FROM abonnes
UNION ALL SELECT 'trajets', COUNT(*) FROM trajets
UNION ALL SELECT 'abonnes_doublons', COUNT(*) FROM abonnes_doublons
UNION ALL SELECT 'trajets_rejetes', COUNT(*) FROM trajets_rejetes
UNION ALL SELECT 'maintenances_clotures_estimees', COUNT(*) FROM maintenances_clotures_estimees
UNION ALL SELECT 'velos_remises_en_service', COUNT(*) FROM velos_remises_en_service;
-- Obtenu : 300 / 2477 / 6 / 23 / 10 / 1
