-- Partie B : requêtes
-- A lancer après velos_generation.sql, 01_anomalies.sql et 02_schema.sql
-- Les nombres de lignes viennent de notre base (graine 12507072)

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
SELECT s.id_station, s.nom, COUNT(t.id_trajet) AS nb_departs FROM stations s
LEFT JOIN trajets t ON t.id_station_depart = s.id_station
AND YEAR(t.debut) = 2026
AND MONTH(t.debut) = @p_mois
AND t.fin IS NOT NULL
AND t.fin > t.debut
GROUP BY s.id_station, s.nom
ORDER BY nb_departs DESC;
-- 12 lignes


-- B2 : abonnés mensuels sans trajet valide en mars
-- on prend la formule actuelle sans regarder la date d'inscription (cf journal)
-- NOT IN marche bien ici car id_abonne ne peut pas être NULL dans trajets
SELECT id_abonne, nom, prenom FROM abonnes
WHERE formule = 'mensuel' 
AND id_abonne NOT IN (
SELECT id_abonne FROM trajets
WHERE YEAR(debut) = 2026 AND MONTH(debut) = @p_mois AND fin IS NOT NULL AND fin > debut )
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
-- ça fait 2471 trajets valides au total (2477 - les 6 en cours)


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
ORDER BY nb_trajets DESC;
-- 91 lignes, le max c'est 16 trajets (abonnés 245 et 290)


-- B5 : vélos présents et taux de remplissage par station
-- même idée que B1 avec le LEFT JOIN pour garder les stations vides
SELECT s.id_station, s.nom, s.capacite, COUNT(v.id_velo) AS nb_velos,
ROUND(COUNT(v.id_velo) * 100 / s.capacite, 1) AS taux_remplissage_pct
FROM stations s
LEFT JOIN velos v ON v.id_station = s.id_station
GROUP BY s.id_station, s.nom, s.capacite
ORDER BY taux_remplissage_pct DESC;
-- 12 lignes, la plus remplie c'est Place du Marché (28.6 %)
-- 25 vélos sont en station, les 15 autres ont id_station à NULL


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
-- on garde un trajet seulement si sa durée = la durée max de cet abonné
-- (sous-requête avec MAX, comme dans le TD2)
-- les abonnés sans trajet valide n'apparaissent pas (cf journal)
SELECT a.id_abonne, a.nom, a.prenom, t.id_trajet,
TIMESTAMPDIFF(MINUTE, t.debut, t.fin) AS duree_min
FROM abonnes a
JOIN trajets t ON t.id_abonne = a.id_abonne
WHERE a.id_station_ref = @p_station AND t.fin IS NOT NULL AND t.fin > t.debut
AND TIMESTAMPDIFF(MINUTE, t.debut, t.fin) = (
SELECT MAX(TIMESTAMPDIFF(MINUTE, t2.debut, t2.fin)) FROM trajets t2
WHERE t2.id_abonne = a.id_abonne AND t2.fin IS NOT NULL AND t2.fin > t2.debut
)
ORDER BY duree_min DESC;
-- 15 lignes, le plus long : abonné 15 (Petit Zoe), 60 min
-- chaque abonné n'apparaît qu'une fois, donc pas d'égalité sur nos données


-- B8 : trajets par semaine + semaine d'avant + variation en %
-- WEEK(debut, 1) donne le numéro de la semaine (du lundi au dimanche)
-- la semaine d'avant c'est juste le numéro - 1 (tout est en 2026)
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


-- B9 : trajets valides par jour en mars, même les jours à 0
-- la CTE récursive crée les numéros de jour de 1 à 31 (mars a 31 jours)
-- puis on compte les trajets de chaque jour avec un LEFT JOIN comme en B1
WITH RECURSIVE jours AS (
SELECT 1 AS jour
UNION ALL
SELECT jour + 1 FROM jours
WHERE jour < 31
)
SELECT j.jour, COUNT(t.id_trajet) AS nb_trajets FROM jours j
LEFT JOIN trajets t ON YEAR(t.debut) = 2026
AND MONTH(t.debut) = @p_mois
AND DAY(t.debut) = j.jour
AND t.fin IS NOT NULL
AND t.fin > t.debut
GROUP BY j.jour
ORDER BY j.jour;
-- 31 lignes, 421 trajets en mars, pas de jour à 0 chez nous
-- vérif : en additionnant par semaine on retrouve 97, 105, 85, 88 comme en B8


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
-- normalement ça devrait être proche de 0 % : un vélo repart de la station où
-- on l'a rendu (sauf si un camion le déplace, mais ce n'est pas dans la base)
-- 86 % c'est presque comme si les stations étaient tirées au hasard
-- avec les 109 chevauchements du a), on peut conclure que les trajets d'un même
-- vélo ne se suivent pas logiquement : les données marchent pour des stats
-- globales (B1 à B9) mais pas pour suivre le parcours d'un vélo
