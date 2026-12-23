-- Partie B : requêtes
-- A lancer après velos_generation.sql, 01_anomalies.sql et 02_schema.sql
-- Les nombres de lignes viennent de notre base (graine 12507072)
-- Auteur : Antoni (21/12). Corrections d'intégration (22/12, Thomas avec Claude Code) :
--   B1, B2, B9 : filtre du mois écrit debut >= @mois_debut AND debut < @mois_fin
--     (une fonction sur la colonne, YEAR(debut) ou MONTH(debut), empêche l'usage de
--      l'index : c'est le défaut de D5) ;
--   B9 : les jours sont générés de @mois_debut à @mois_fin (exclu), pour tout mois ;
--   + correction par Antoni avec Claude Code (22/12) B7 : un seul trajet par abonné, même en cas d'égalité (ORDER BY  DESC et LIMIT) ;
--   chiffres remesurés après la partie A finalisée (2 471 trajets, plus aucun en cours).

SET NAMES utf8mb4;
-- USE nom_de_votre_base;

-- paramètres du groupe
SET @seed = 12507072;
SET @p_station  = 1 + @seed MOD 12;   -- donne 1 (Gare Centrale)
SET @p_mois     = 3 + @seed MOD 6;    -- donne 3 (mars)
SET @p_seuil    = 8 + @seed MOD 5;    -- donne 10
SET @mois_debut = MAKEDATE(2026, 1) + INTERVAL (@p_mois - 1) MONTH;   -- 1er mars 2026
SET @mois_fin   = @mois_debut + INTERVAL 1 MONTH;                     -- 1er avril 2026


-- B1 : départs par station en mars
-- LEFT JOIN pour garder les stations à 0, et les conditions sont dans le ON
-- sinon le WHERE enlève les stations sans départ
-- COUNT(t.id_trajet) et pas COUNT(*) sinon une station vide compte 1
-- debut < @mois_fin (et pas <= 31 mars) : un DATETIME du 31 mars à 18h est bien compté
-- en cas d'égalité, on trie par numéro de station pour un ordre toujours identique
SELECT s.id_station, s.nom, COUNT(t.id_trajet) AS nb_departs FROM stations s
LEFT JOIN trajets t ON t.id_station_depart = s.id_station
AND t.debut >= @mois_debut
AND t.debut <  @mois_fin
AND t.fin IS NOT NULL
AND t.fin > t.debut
GROUP BY s.id_station, s.nom
ORDER BY nb_departs DESC, s.id_station;
-- 12 lignes


-- B2 : abonnés mensuels sans trajet valide en mars
-- on prend la formule actuelle sans regarder la date d'inscription (journal, D-10)
-- NOT IN marche bien ici car id_abonne ne peut pas être NULL dans trajets
SELECT id_abonne, nom, prenom FROM abonnes
WHERE formule = 'mensuel' 
AND id_abonne NOT IN (
SELECT id_abonne FROM trajets
WHERE debut >= @mois_debut AND debut < @mois_fin AND fin IS NOT NULL AND fin > debut )
ORDER BY id_abonne;
-- 22 lignes


-- B3 : nombre de trajets et durée moyenne par type de vélo
-- TIMESTAMPDIFF(MINUTE, debut, fin) = durée du trajet en minutes
SELECT v.type_velo, COUNT(*) AS nb_trajets,
ROUND(AVG(TIMESTAMPDIFF(MINUTE, t.debut, t.fin)), 1) AS duree_moyenne_min
FROM trajets t
JOIN velos v ON v.id_velo = t.id_velo
WHERE t.fin IS NOT NULL AND t.fin > t.debut
GROUP BY v.type_velo
ORDER BY v.type_velo;
-- 2 lignes : classique 1986 trajets / 31.7 min, electrique 485 trajets / 32.2 min
-- ça fait 2471 trajets valides au total : tous les trajets restants après la partie A
-- (les 6 trajets « en cours » ont été archivés, journal D-08)


-- B4 : abonnés avec au moins 10 trajets valides
-- WHERE garde les trajets valides avant le GROUP BY,
-- HAVING garde les abonnés avec assez de trajets après
SELECT a.id_abonne, a.nom, a.prenom, COUNT(*) AS nb_trajets,
SUM(TIMESTAMPDIFF(MINUTE, t.debut, t.fin)) AS duree_cumulee_min
FROM trajets t
JOIN abonnes a ON a.id_abonne = t.id_abonne
WHERE t.fin IS NOT NULL AND t.fin > t.debut
GROUP BY a.id_abonne, a.nom, a.prenom
HAVING COUNT(*) >= @p_seuil
ORDER BY nb_trajets DESC, a.id_abonne;
-- 91 lignes, le max c'est 16 trajets (abonnés 245 et 290)
-- en cas d'égalité, tri par numéro d'abonné pour un ordre toujours identique


-- B5 : vélos présents et taux de remplissage par station
-- même idée que B1 avec le LEFT JOIN pour garder les stations vides
SELECT s.id_station, s.nom, s.capacite, COUNT(v.id_velo) AS nb_velos,
ROUND(COUNT(v.id_velo) * 100 / s.capacite, 1) AS taux_remplissage_pct
FROM stations s
LEFT JOIN velos v ON v.id_station = s.id_station
GROUP BY s.id_station, s.nom, s.capacite
ORDER BY taux_remplissage_pct DESC, s.id_station;
-- 12 lignes, la plus remplie c'est Place du Marché (28.6 %)
-- 28 vélos sont en station, les 12 autres ont id_station à NULL (7 hors service,
-- 4 en maintenance, et le vélo 27 remis en service sans station : journal D-01)


-- B6 : vélos dont le coût de maintenance dépasse la moyenne
-- on joint seulement maintenances, et le nombre de trajets est dans une
-- sous-requête : si on joint aussi trajets, les lignes se multiplient (problème de D1)
-- moyenne = total des coûts / nombre de vélos (40), donc les vélos sans
-- maintenance comptent comme 0
-- attention : les coûts NULL (gardés en partie A) ne sont pas comptés par SUM
SELECT v.id_velo, v.type_velo,
(SELECT COUNT(*) FROM trajets t
WHERE t.id_velo = v.id_velo AND t.fin IS NOT NULL AND t.fin > t.debut) AS nb_trajets,
SUM(m.cout) AS cout_total
FROM velos v
JOIN maintenances m ON m.id_velo = v.id_velo
GROUP BY v.id_velo, v.type_velo
HAVING SUM(m.cout) > (SELECT SUM(cout) FROM maintenances) / (SELECT COUNT(*) FROM velos)
ORDER BY cout_total DESC;
-- 18 lignes, le plus cher c'est le vélo 9 (503.92 €)


-- B7 : trajet le plus long de chaque abonné de la station 1
-- Première version (sous-requête avec MAX, comme dans le TD2) : elle garde TOUS les
-- trajets dont la durée = la durée max de l'abonné. Sur notre base, elle renvoie
-- 16 lignes pour 15 abonnés : l'abonné 261 a deux trajets de 28 min (981 et 2159)
-- et apparaît deux fois, alors que le sujet demande UN SEUL trajet par abonné.
-- Correction : je choisis directement le trajet avec ORDER BY durée DESC, id_trajet 
-- LIMIT 1. En cas d'égalité, on garde le plus petit id.
-- Les abonnés sans trajet valide n'apparaîtraient pas : aucun ici (15 abonnés ont la
-- station 1 comme référence, et tous ont au moins un trajet valide).
SELECT a.id_abonne, a.nom, a.prenom, t.id_trajet,
TIMESTAMPDIFF(MINUTE, t.debut, t.fin) AS duree_min
FROM abonnes a
JOIN trajets t ON t.id_abonne = a.id_abonne
WHERE a.id_station_ref = @p_station AND t.fin IS NOT NULL AND t.fin > t.debut
AND t.id_trajet = (
SELECT t2.id_trajet FROM trajets t2
WHERE t2.id_abonne = a.id_abonne
AND t2.fin IS NOT NULL
AND t2.fin > t2.debut
ORDER BY TIMESTAMPDIFF(MINUTE, t2.debut, t2.fin) DESC, t2.id_trajet
LIMIT 1 )
ORDER BY duree_min DESC;
-- 15 lignes (une par abonné), le plus long : abonné 15 (Petit Zoe), 60 min
-- abonné 261 : trajet 981 (07/04, 28 min) gardé, 2159 (24/06, 28 min) écarté


-- B8 : trajets par semaine + semaine d'avant + variation en %
-- WEEK(debut, 1) donne le numéro de la semaine (du lundi au dimanche)
-- la semaine d'avant c'est juste le numéro - 1 (tout est en 2026)
-- et les semaines 9 à 36 se suivent sans trou (vérifié : 28 semaines), donc la
-- semaine numéro - 1 est toujours la semaine précédente réelle
-- LEFT JOIN sinon la 1ère semaine disparaît (elle n'a pas de semaine avant)
WITH semaines AS (
SELECT WEEK(debut, 1) AS semaine, COUNT(*) AS nb_trajets
FROM trajets
WHERE fin IS NOT NULL AND fin > debut
GROUP BY semaine
)
SELECT s.semaine, s.nb_trajets, p.nb_trajets AS nb_semaine_precedente,
ROUND((s.nb_trajets - p.nb_trajets) * 100 / p.nb_trajets, 1) AS variation_pct
FROM semaines s
LEFT JOIN semaines p ON p.semaine = s.semaine - 1
ORDER BY s.semaine;
-- 28 lignes, et la somme fait bien 2471 comme en B3
-- la 1ère semaine (juste le dimanche 1er mars) et la dernière (31 août)
-- sont incomplètes donc +506.3 % et -87 % ça ne veut rien dire


-- B9 : trajets valides par jour du mois @p_mois, même les jours à 0
-- la CTE récursive crée les DATES du mois : elle part de @mois_debut et ajoute un jour
-- tant qu'on reste avant @mois_fin. Le nombre de jours (28 à 31) s'adapte donc au mois
-- (avec des numéros 1 à 31 écrits en dur, un mois d'avril afficherait un « 31 avril »).
-- CAST(... AS DATE) : une variable @ garde une date sous forme de texte ; la CTE doit
-- partir d'une vraie date pour que jour + INTERVAL 1 DAY reste une date.
-- puis on compte les trajets de chaque jour avec un LEFT JOIN comme en B1
WITH RECURSIVE jours AS (
SELECT CAST(@mois_debut AS DATE) AS jour
UNION ALL
SELECT jour + INTERVAL 1 DAY FROM jours
WHERE jour + INTERVAL 1 DAY < @mois_fin
)
SELECT j.jour, COUNT(t.id_trajet) AS nb_trajets FROM jours j
LEFT JOIN trajets t ON t.debut >= j.jour
AND t.debut < j.jour + INTERVAL 1 DAY
AND t.fin IS NOT NULL
AND t.fin > t.debut
GROUP BY j.jour
ORDER BY j.jour;
-- 31 lignes (du 2026-03-01 au 2026-03-31), 421 trajets en mars,
-- de 9 à 19 trajets par jour : aucun jour à 0 chez nous (la CTE les afficherait à 0)
-- vérif : en additionnant par semaine on retrouve 97, 105, 85, 88 comme en B8
-- (semaines 10 à 13, entièrement en mars ; revérifié le 22/12)


-- B10 a : trajets qui se chevauchent sur un même vélo
-- 2 trajets se chevauchent si chacun commence avant que l'autre finisse
-- t1.id_trajet < t2.id_trajet pour ne pas avoir chaque paire 2 fois
SELECT t1.id_velo,
t1.id_trajet AS trajet_1, t1.debut AS debut_1, t1.fin AS fin_1,
t2.id_trajet AS trajet_2, t2.debut AS debut_2, t2.fin AS fin_2
FROM trajets t1
JOIN trajets t2 ON t1.id_velo = t2.id_velo
AND t1.id_trajet < t2.id_trajet
AND t1.debut < t2.fin
AND t2.debut < t1.fin
WHERE t1.fin IS NOT NULL AND t1.fin > t1.debut AND t2.fin IS NOT NULL AND t2.fin > t2.debut
ORDER BY t1.id_velo, t1.debut;
-- 109 lignes (= 109 paires)



-- B10 b : % de trajets qui partent d'une autre station que celle où le
-- vélo a été rendu au trajet d'avant
-- étape 1 (avant) : pour chaque trajet, on cherche la station d'arrivée du
-- trajet d'avant du même vélo (le plus récent qui a commencé avant lui)
-- étape 2 : on compte les cas où les deux stations sont différentes
-- le 1er trajet de chaque vélo n'a pas de trajet avant (NULL) donc on l'enlève
WITH avant AS (
SELECT t.id_trajet, t.id_station_depart,
(SELECT t2.id_station_arrivee FROM trajets t2
WHERE t2.id_velo = t.id_velo AND t2.debut < t.debut AND t2.fin IS NOT NULL AND t2.fin > t2.debut
ORDER BY t2.debut DESC
LIMIT 1) AS station_avant
FROM trajets t
WHERE t.fin IS NOT NULL AND t.fin > t.debut
)
SELECT COUNT(*) AS nb_trajets_compares,
SUM(CASE WHEN id_station_depart <> station_avant THEN 1 ELSE 0 END) AS nb_differents,
ROUND(SUM(CASE WHEN id_station_depart <> station_avant THEN 1 ELSE 0 END) * 100 / COUNT(*), 1) AS pct_differents
FROM avant
WHERE station_avant IS NOT NULL;
-- 1 ligne : 2430 trajets comparés, 2093 différents, donc 86.1 %
-- 2430 = 2471 trajets valides - 41 sans trajet d'avant : le premier trajet de
-- chacun des 40 vélos, plus un : le vélo 15 a deux premiers trajets à la même
-- minute (1178 et 1986, 02/03 à 07:47), aucun des deux n'a de trajet « avant »
-- normalement ça devrait être proche de 0 % : un vélo repart de la station où
-- on l'a rendu (sauf si un camion le déplace, mais ce n'est pas dans la base)
-- 86 % c'est presque comme si les stations étaient tirées au hasard
-- avec les 109 chevauchements du a), on peut conclure que les trajets d'un même
-- vélo ne se suivent pas logiquement : les données marchent pour des stats
-- globales (B1 à B9) mais pas pour suivre le parcours d'un vélo
