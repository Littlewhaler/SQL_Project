-- =====================================================================
--  PROJET VéloCité – Partie D : diagnostic de requêtes défectueuses
--  Fichier : 05_diagnostic.sql   (à rejouer après velos_generation.sql, 01 à 04)
--
--  Pour chaque requête D1 à D5 : objectif, requête d'origine, défaut,
--  preuve chiffrée sur notre base, version corrigée.
--
--  Sur quelle base sont les preuves ?
--  Les chiffres en commentaire sont donnés sur DEUX bases :
--    - base brute   = génération seule (comme le « développeur pressé » l'a eue) ;
--    - base travail = génération puis 01 et 02 (c'est ce qu'on obtient en rejouant
--                     ce fichier dans l'ordre).
--  Les deux diffèrent parce que la partie A a déjà nettoyé une partie des données
--  (29 trajets mis dans trajets_rejetes, dont les 6 trajets « en cours » jamais
--  clôturés ; 6 doublons d'abonnés supprimés). Pour D3, le défaut ne se voit QUE sur
--  la base brute : voir l'explication en D3.
--
--  ⚠ Ne pas exécuter ce fichier sur velocite_brut : D5 crée l'index idx_trajets_debut
--    s'il manque, ce qui modifierait la base brute. Les chiffres « brute » ont été
--    mesurés par les requêtes de preuve seules (et EXPLAIN, qui ne modifie rien).
--
--  Chiffres obtenus avec la graine du groupe 12507072, sur MySQL 8.0.
--  Auteur : David (21/12). Chiffres « travail » remesurés le 22/12 après la partie A
--  finalisée (Thomas avec Claude Code).
-- =====================================================================
SET NAMES utf8mb4;


-- =====================================================================
-- D1
-- Objectif : pour chaque vélo, son nombre de trajets et son coût total de
-- maintenance (0 s'il n'y en a pas), pour TOUS les vélos.
-- =====================================================================

-- Requête d'origine
SELECT v.id_velo, COUNT(*) AS nb_trajets, SUM(m.cout) AS cout_maintenance
FROM velos v
JOIN trajets t ON t.id_velo = v.id_velo
JOIN maintenances m ON m.id_velo = v.id_velo
GROUP BY v.id_velo;
-- brute : 39 lignes   travail : 39 lignes   (au lieu de 40 vélos)

-- Défaut 1 : JOIN (jointure interne) élimine les vélos sans maintenance (ou sans
-- trajet). Ils disparaissent au lieu d'apparaître avec un coût de 0.
SELECT v.id_velo
FROM velos v
WHERE NOT EXISTS (SELECT 1 FROM maintenances m WHERE m.id_velo = v.id_velo);
-- brute et travail : 1 ligne (vélo 25) -> absent du résultat d'origine.

-- Défaut 2 : on joint deux tables « filles » (trajets et maintenances) en même
-- temps. Chaque trajet d'un vélo est associé à CHACUNE de ses maintenances :
-- un vélo avec 68 trajets et 2 maintenances donne 68 x 2 = 136 lignes.
--   -> COUNT(*) compte 136 au lieu de 68 ;
--   -> SUM(m.cout) additionne chaque coût 68 fois.
-- Preuve sur le vélo 1 :
SELECT (SELECT COUNT(*)  FROM trajets      WHERE id_velo = 1) AS nb_trajets_reel,
       (SELECT COUNT(*)  FROM maintenances WHERE id_velo = 1) AS nb_maintenances,
       (SELECT SUM(cout) FROM maintenances WHERE id_velo = 1) AS cout_reel;
-- brute : 68 | 2 | 45.68   travail : 67 | 2 | 45.68 (le trajet « en cours » 2495
-- du vélo 1 a été archivé par la partie A, journal D-08)
-- Requête d'origine pour le vélo 1 : nb_trajets = 136 (= 68 x 2),
-- cout_maintenance = 3106.24 (= 45.68 x 68) ; travail : 134 et 3060.56 (= 45.68 x 67).
-- Au total, la requête d'origine compte 7 401 « trajets » sur la base brute
-- (7 312 sur la base travail), alors que la table n'en contient que 2 500 (2 471).

-- Défaut 3 (mineur) : SUM d'une colonne vide renvoie NULL et non 0. Il faut
-- COALESCE pour afficher 0 quand un vélo n'a aucune maintenance.

-- Correction : on calcule chaque total SÉPARÉMENT (une ligne par vélo dans chaque
-- CTE), puis on les rattache à TOUS les vélos avec des LEFT JOIN.
WITH nb_t AS (
    SELECT id_velo, COUNT(*) AS nb_trajets
    FROM trajets
    GROUP BY id_velo
),
cout_m AS (
    SELECT id_velo, SUM(cout) AS cout_total
    FROM maintenances
    GROUP BY id_velo
)
SELECT v.id_velo,
       COALESCE(nb_t.nb_trajets, 0)  AS nb_trajets,
       COALESCE(cout_m.cout_total, 0) AS cout_maintenance
FROM velos v
LEFT JOIN nb_t   ON nb_t.id_velo   = v.id_velo
LEFT JOIN cout_m ON cout_m.id_velo = v.id_velo
ORDER BY v.id_velo;
-- brute et travail : 40 lignes ; vélo 1 : 68 trajets (travail : 67), 45.68 ;
-- vélo 25 : coût 0.
-- Remarques :
--   - l'objectif dit « son nombre de trajets » sans préciser « valides » : on compte
--     tous les trajets, comme la requête d'origine ;
--   - les coûts NULL (7 maintenances) sont ignorés par SUM : on les traite comme
--     inconnus, pas comme 0 € (choix de la partie A, voir le journal).


-- =====================================================================
-- D2
-- Objectif : nombre d'abonnés qui ne sont PAS rattachés à une station du
-- quartier 'Centre' (y compris ceux qui n'ont aucune station de référence).
-- =====================================================================

-- Requête d'origine
SELECT COUNT(*)
FROM abonnes
WHERE id_station_ref NOT IN (SELECT id_station
                             FROM stations
                             WHERE quartier = 'Centre');
-- brute : 213   travail : 209

-- Défaut : pour un abonné sans station (id_station_ref NULL), la condition
-- « NULL NOT IN (1, 2, 9) » ne vaut ni vrai ni faux mais INCONNU (NULL).
-- WHERE ne garde que les lignes où la condition est VRAIE : ces abonnés sont
-- donc exclus, alors que l'objectif demande de les compter.
-- Preuve :
SELECT COUNT(*) AS abonnes_sans_station
FROM abonnes
WHERE id_station_ref IS NULL;
-- brute : 34   travail : 34   -> exactement ce qui manque (213 + 34 = 247).

-- Correction : NOT EXISTS ne compare pas directement avec NULL : pour un abonné
-- sans station, la sous-requête ne trouve rien, donc NOT EXISTS est VRAI.
SELECT COUNT(*) AS nb_abonnes_hors_centre
FROM abonnes a
WHERE NOT EXISTS (SELECT 1
                  FROM stations s
                  WHERE s.id_station = a.id_station_ref
                    AND s.quartier = 'Centre');
-- brute : 247   travail : 243
-- (Autre correction possible :
--  WHERE id_station_ref IS NULL OR id_station_ref NOT IN (...).)
-- Écart brute / travail : abonnés en double fusionnés par la partie A.


-- =====================================================================
-- D3
-- Objectif : durée moyenne (en minutes) des trajets, pour chaque mois.
-- =====================================================================

-- Requête d'origine
SELECT MONTH(debut) AS mois,
       AVG(TIMESTAMPDIFF(MINUTE, debut, fin)) AS duree_moyenne
FROM trajets
GROUP BY MONTH(debut);
-- 6 lignes (mois 3 à 8). Brute, mars : 32.38 ; travail, mars : 32.56

-- Défaut 1 : la moyenne prend TOUS les trajets terminés, y compris ceux dont la fin
-- précède le début (durée négative). Or les statistiques ne doivent porter que sur
-- les trajets valides (terminés et de durée strictement positive, § 4.1).
-- (Les trajets en cours, fin NULL, sont déjà ignorés : TIMESTAMPDIFF renvoie NULL
-- et AVG ignore les NULL.)
SELECT COUNT(*) AS trajets_duree_negative_ou_nulle
FROM trajets
WHERE fin <= debut;
-- brute : 17 (ex. trajet 91 : 14:17 -> 14:15, soit -2 min)   travail : 0
-- Effet sur la base brute : mars 32.38 au lieu de 32.56 ; juillet 32.56 au lieu de 33.01.
-- Sur la base travail, la partie A a déjà déplacé ces trajets dans trajets_rejetes
-- et le CHECK ck_trajets_duree les interdit : le résultat est juste PAR HASARD
-- (grâce au nettoyage), mais la requête reste fausse sur des données non nettoyées.

-- Défaut 2 : GROUP BY MONTH(debut) regroupe le même mois de deux années
-- différentes (mars 2025 + mars 2026 dans la même ligne).
SELECT YEAR(debut) AS annee, COUNT(*) AS nb
FROM trajets
GROUP BY YEAR(debut);
-- brute et travail : une seule année (2026) -> sans effet sur NOTRE base
-- aujourd'hui, mais faux dès que la base contiendra une deuxième année.

-- Correction : filtrer les trajets valides et grouper par année ET mois.
SELECT YEAR(debut)  AS annee,
       MONTH(debut) AS mois,
       ROUND(AVG(TIMESTAMPDIFF(MINUTE, debut, fin)), 1) AS duree_moyenne
FROM trajets
WHERE fin IS NOT NULL
  AND fin > debut
GROUP BY YEAR(debut), MONTH(debut)
ORDER BY annee, mois;
-- 6 lignes. Brute : mars 32.6, juillet 33.0 ; travail : mars 32.6, juillet 33.0.
-- (TIMESTAMPDIFF(MINUTE, ...) tronque les secondes, mais nos dates n'ont pas de
--  secondes : vérifié, 0 trajet concerné.)


-- =====================================================================
-- D4
-- Objectif : nombre de personnes différentes ayant fait au moins un trajet
-- en avril 2026.
-- =====================================================================

-- Requête d'origine
SELECT COUNT(id_abonne)
FROM trajets
WHERE debut BETWEEN '2026-04-01' AND '2026-04-30';
-- brute : 390   travail : 387 (le trajet « en cours » 2497 du 13/04 a été archivé)

-- Défaut 1 : COUNT(id_abonne) compte les TRAJETS (une ligne par trajet), pas les
-- personnes. Un abonné qui a fait 5 trajets est compté 5 fois. Il faut DISTINCT.

-- Défaut 2 : debut est un DATETIME. '2026-04-30' veut dire '2026-04-30 00:00:00' :
-- BETWEEN s'arrête à minuit au DÉBUT du 30 avril, donc tous les trajets du 30 avril
-- dans la journée sont exclus.
SELECT COUNT(*) AS trajets_du_30_avril
FROM trajets
WHERE debut >= '2026-04-30' AND debut < '2026-05-01';
-- brute : 9   travail : 9   -> oubliés par la requête d'origine.

-- Preuve que les deux défauts comptent :
SELECT COUNT(DISTINCT id_abonne) AS personnes_avec_between
FROM trajets
WHERE debut BETWEEN '2026-04-01' AND '2026-04-30';
-- brute : 228   travail : 228  (DISTINCT corrigé, mais il manque le 30 avril)

-- Correction : DISTINCT + intervalle semi-ouvert [1er avril ; 1er mai[.
SELECT COUNT(DISTINCT id_abonne) AS nb_personnes_avril
FROM trajets
WHERE debut >= '2026-04-01'
  AND debut <  '2026-05-01';
-- brute : 229   travail : 229
-- Vérification « personnes » et non « numéros d'abonné » : la partie A a trouvé des
-- abonnés en double (même e-mail). En comptant les e-mails distincts sur la base
-- brute, on obtient aussi 229 : aucun doublon n'a roulé en avril avec cette graine.


-- =====================================================================
-- D5
-- Objectif : lister les trajets du 15 avril 2026. Requête correcte mais
-- beaucoup trop lente sur une table de plusieurs millions de lignes.
-- =====================================================================

-- Requête d'origine
SELECT *
FROM trajets
WHERE DATE(debut) = '2026-04-15';
-- brute : 15 lignes   travail : 15 lignes

-- Défaut : la fonction DATE() est appliquée à la colonne debut. MySQL doit
-- calculer DATE(debut) pour CHAQUE ligne avant de comparer : il ne peut pas utiliser
-- un index sur debut (un index est trié sur debut, pas sur DATE(debut)).
-- Résultat : lecture de toute la table (full table scan), même si un index existe.

-- Correction : laisser la colonne « nue » et écrire un intervalle de dates.
-- La condition devient une plage de valeurs de debut, que l'index peut parcourir.
-- Il faut aussi un index sur debut. Il est déjà créé dans 02_schema.sql
-- (idx_trajets_debut). Le bloc ci-dessous le crée seulement s'il manque, pour que
-- ce fichier reste rejouable (MySQL n'a pas de CREATE INDEX IF NOT EXISTS).
SET @idx_existe = (SELECT COUNT(*)
                   FROM information_schema.statistics
                   WHERE table_schema = DATABASE()
                     AND table_name   = 'trajets'
                     AND index_name   = 'idx_trajets_debut');
SET @sql_idx = IF(@idx_existe = 0,
                  'CREATE INDEX idx_trajets_debut ON trajets (debut)',
                  'SELECT ''idx_trajets_debut existe deja'' AS info');
PREPARE stmt FROM @sql_idx;
EXECUTE stmt;
DEALLOCATE PREPARE stmt;

-- Requête corrigée
SELECT *
FROM trajets
WHERE debut >= '2026-04-15'
  AND debut <  '2026-04-16';
-- brute : 15 lignes   travail : 15 lignes   (même résultat que l'origine)

-- EXPLAIN avant (requête d'origine)
EXPLAIN SELECT * FROM trajets WHERE DATE(debut) = '2026-04-15';
-- Base brute, sans index :
-- | type | possible_keys | key  | rows | Extra       |
-- | ALL  | NULL          | NULL | 2500 | Using where |
-- Base travail, AVEC idx_trajets_debut :
-- | ALL  | NULL          | NULL | 2471 | Using where |
--   -> même avec l'index, MySQL lit toute la table : à cause de DATE(),
--      l'index n'est même pas proposé (possible_keys = NULL).

-- EXPLAIN après (requête corrigée + index)
EXPLAIN SELECT * FROM trajets WHERE debut >= '2026-04-15' AND debut < '2026-04-16';
-- Base brute, requête corrigée mais SANS index : ALL, key NULL, rows 2500
--   (vérifié le 22/12 par EXPLAIN seul sur velocite_brut)
--   -> réécrire la requête ne suffit pas, il faut aussi l'index.
-- Avec l'index :
-- | type  | possible_keys     | key               | rows | Extra                 |
-- | range | idx_trajets_debut | idx_trajets_debut |   15 | Using index condition |
--
-- Commentaire des colonnes :
--   type : ALL = parcours complet de la table ; range = MySQL ne parcourt qu'une
--          plage de l'index (du 15 avril 00:00 au 16 avril exclu).
--   key  : index réellement utilisé ; NULL avant, idx_trajets_debut après.
--   rows : estimation du nombre de lignes lues ; 2500 avant, 15 après.
--          Le gain est proportionnel : ici 15 lignes lues sur 2 500 (0,6 %). À
--          proportion égale, sur 3 millions de trajets, on lirait environ
--          18 000 lignes au lieu de 3 millions (15 / 2 500 x 3 000 000).
-- Autre solution possible (MySQL >= 8.0.13) : un index fonctionnel
--   CREATE INDEX idx_trajets_date_debut ON trajets ((DATE(debut)));
-- qui rend la requête d'origine rapide sans la réécrire. On préfère la réécriture :
-- elle sert aussi aux autres requêtes sur des plages de dates (B1, B9...).
