Réseau de vélos en libre-service – Licence 2 – Base de programmation MySQL – Projet en groupe de 4

**Groupe n° :** \_\_\_\_\_\_\_\_ **Graine du groupe** (le plus petit des quatre numéros étudiants) : \_\_\_\_\_\_\_\_\_\_\_\_\_\_

| **Membre** | **Nom et prénom** | **N° étudiant** | **Partie principale** |
|------------|-------------------|-----------------|-----------------------|
| 1          |                   |                 |                       |
| 2          |                   |                 |                       |
| 3          |                   |                 |                       |
| 4          |                   |                 |                       |

**Date de rendu du groupe :** \_\_\_\_\_\_\_\_\_\_\_\_\_\_ **Date limite des fiches individuelles :** \_\_\_\_\_\_\_\_\_\_\_\_\_\_

# 1. Contexte

La ville de Marinville lance **VéloCité**, un réseau de vélos en libre-service. Des vélos classiques et électriques sont répartis dans 12 stations. Les abonnés empruntent un vélo dans une station et le restituent dans une autre. Les équipes techniques interviennent régulièrement sur les vélos (freins, pneus, batterie…).

Vous êtes chargé(e) de reprendre la base de données du service, d’en vérifier la qualité, de la fiabiliser, de l’interroger pour le suivi de l’activité, puis d’y ajouter la logique métier (tarification, emprunt, restitution, maintenance).

# 2. Règles du jeu

- **Travail en groupe de 4.** Les données de votre groupe sont générées à partir de la **graine du groupe**, c’est-à-dire le plus petit des quatre numéros étudiants. Les résultats attendus sont donc différents de ceux des autres groupes. Un seul rendu par groupe.

- **Répartition du travail.** Chaque membre est responsable principal d’une partie : membre 1 = partie A, membre 2 = partie B, membre 3 = partie C, membre 4 = partie D, bonus et assemblage du journal. Vous pouvez adapter cette répartition, mais elle doit être déclarée dans la fiche de contribution (section 7). **Chaque membre doit comprendre l’ensemble du projet.**

- **L’usage d’outils d’IA est autorisé, à condition de le déclarer** (voir section 7). Vous restez responsables de chaque ligne rendue : chacun devra répondre individuellement de l’ensemble du projet dans sa fiche individuelle (section 8).

- Tout ce que vous affirmez doit être **vérifié sur votre propre base**. Une réponse correcte « en général » mais fausse sur vos données est une réponse fausse.

- Les parties sont de difficulté croissante. Il vaut mieux rendre moins de questions, mais les maîtriser.

**Barème indicatif** (les 12 points du rendu sont communs au groupe, les 8 points de la fiche individuelle sont individuels)

| **Élément**                                                                | **Points**                      |
|----------------------------------------------------------------------------|---------------------------------|
| Partie A – Qualité des données et schéma                                   | 3                               |
| Partie B – Requêtes                                                        | 4                               |
| Partie C – Programmation (fonction, procédures, trigger)                   | 3                               |
| Partie D – Diagnostic de requêtes défectueuses                             | 2                               |
| Journal de décisions, déclaration d’usage de l’IA et fiche de contribution | (pris en compte dans A, C et D) |
| Fiche individuelle (résumé de contribution et questions pièges)            | 8                               |
| Partie E – Bonus (concurrence)                                             | +2 (note plafonnée à 20)        |

> **Attention :** un écart important entre la qualité du rendu du groupe et la fiche individuelle d’un membre peut entraîner une réévaluation à la baisse de la note du rendu de ce membre. De même, une fiche de contribution qui ne correspond pas à la réalité peut être rectifiée par l’enseignant.

**Tout se fait à distance** : le rendu et les fiches individuelles sont déposés en ligne, aucune présence n’est exigée.

# 3. Mise en place

## Prérequis : un serveur MySQL 8

Le projet nécessite **MySQL 8.0.16 ou plus** (MySQL 8.4 LTS est recommandé). Il ne fonctionne pas avec MySQL 5.7, ni correctement avec MariaDB : le script de génération y échoue. Chaque membre du groupe doit pouvoir exécuter des requêtes sur sa propre machine, car la fiche individuelle (section 8) l’exige.

| **Option**                        | **Détail**                                                                                                                                                                    |
|-----------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| Installation locale (recommandée) | MySQL Community Server et MySQL Workbench, gratuits, disponibles sur dev.mysql.com pour Windows, Mac et Linux.                                                                |
| Docker                            | docker run --name mysql-projet -e MYSQL_ROOT_PASSWORD=motdepasse -p 3306:3306 -d mysql:8.4, puis connexion avec MySQL Workbench.                                              |
| Serveur fourni par l’université   | Possible si vous y avez accès à distance. Vérifiez la version et vos droits.                                                                                                  |
| À éviter                          | XAMPP et WAMP, qui installent souvent MariaDB ; les services MySQL gratuits en ligne, dont les offres changent vite (vérifiez la version et les droits avant de vous y fier). |

Il faut avoir le droit de créer des tables, des index, des contraintes, des fonctions, des procédures et des triggers. **Vérifiez votre version** avec la commande suivante : le résultat doit commencer par 8.

> SELECT VERSION();

**1.** Ouvrez le fichier velos_generation.sql et remplacez la valeur de @seed par **la graine de votre groupe** (le plus petit des quatre numéros étudiants, nombre entier).

**2.** Placez-vous dans votre base de travail (USE ...;) puis exécutez le script en entier.

**3.** Vérifiez les effectifs : 12 stations, 40 vélos, 306 abonnés, 2500 trajets, 120 maintenances.

Le script peut être relancé à tout moment : il supprime et recrée les cinq tables. **Attention**, il détruit alors toutes vos modifications. Gardez donc vos propres travaux dans des fichiers séparés (voir section 6) et rejouez-les dans l’ordre.

## Description des tables fournies

| **Table**    | **Colonnes**                                                                     | **Remarque**                                                                    |
|--------------|----------------------------------------------------------------------------------|---------------------------------------------------------------------------------|
| stations     | id_station, nom, quartier, capacite                                              | capacite = nombre d’emplacements                                                |
| velos        | id_velo, type_velo, date_mise_service, etat, id_station                          | id_station = station où se trouve le vélo (NULL s’il n’est dans aucune station) |
| abonnes      | id_abonne, nom, prenom, email, date_inscription, formule, id_station_ref         | formule : ticket, mensuel ou annuel                                             |
| trajets      | id_trajet, id_abonne, id_velo, id_station_depart, id_station_arrivee, debut, fin | un trajet en cours n’a ni fin ni station d’arrivée                              |
| maintenances | id_maintenance, id_velo, date_debut, date_fin, type_intervention, cout           | date_fin vide = intervention non terminée                                       |

Les tables sont volontairement **livrées brutes** : seules les clés primaires sont définies. Il n’y a ni clé étrangère, ni contrainte, ni index, et les données ne sont pas parfaites.

# 4. Cahier des charges

## 4.1 Règles de gestion

- Un vélo se trouve dans **au plus une station** à la fois. Il ne peut être emprunté que s’il est disponible et présent dans une station.

- Un trajet part d’une station de départ et se termine dans une station d’arrivée. Un abonné ne peut pas avoir deux trajets en cours.

- Une station ne peut pas accueillir plus de vélos que sa capacité.

- Les états possibles d’un vélo sont disponible, en_maintenance et hors_service.

- Un trajet est dit **valide** s’il est terminé et si sa durée est strictement positive. Sauf mention contraire, les statistiques ne portent que sur les trajets valides.

## 4.2 Tarification d’un trajet

| **Formule** | **Minutes gratuites** | **Au-delà**                              |
|-------------|-----------------------|------------------------------------------|
| ticket      | 0                     | 1,00 € par tranche de 10 minutes entamée |
| mensuel     | 30                    | 0,50 € par tranche de 10 minutes entamée |
| annuel      | 45                    | 0,50 € par tranche de 10 minutes entamée |

Un **supplément de 0,50 €** s’applique à chaque trajet en vélo électrique, quelle que soit la formule. Le montant total d’un trajet (supplément compris) est **plafonné à 15,00 €**.

## 4.3 Ce que ce cahier des charges ne dit pas

Ce document est volontairement incomplet, comme un vrai cahier des charges. À vous de repérer les zones d’ombre (par exemple : que faire d’un trajet dont la fin précède le début ? un abonnement a-t-il une date d’expiration ? dans quel état et quelle station est un vélo qui sort de maintenance ?). **Chaque décision doit être justifiée en quelques lignes dans votre journal de décisions.**

# 5. Travail demandé

## Partie A – Qualité des données et schéma (3 points)

**A1. Audit des données.** Repérez, **avec des requêtes SQL**, les anomalies présentes dans vos données (il y en a au moins quatre catégories différentes). Pour chaque catégorie : la requête de détection, le nombre de lignes concernées sur **votre** base et le traitement que vous proposez (correction, suppression, mise de côté dans une table d’archive, etc.), avec une justification.

**A2. Schéma fiabilisé.** Écrivez un script ALTER TABLE qui ajoute :

- les clés étrangères, les contraintes NOT NULL, UNIQUE et CHECK que vous jugez nécessaires ;

- l’auto-incrémentation de trajets.id_trajet et une colonne montant DECIMAL(6,2) dans trajets ;

- les index utiles à vos requêtes de la partie B, chacun **justifié** (indiquez la requête concernée).

> **Attention :** certaines contraintes seront refusées par MySQL tant que les données ne sont pas nettoyées. Gardez la trace des erreurs rencontrées : elles prouvent votre démarche et seront utiles pour votre fiche individuelle.

**A3. Évolution du modèle.** Aujourd’hui, rien ne permet de savoir si un abonnement est expiré. Proposez et créez une table abonnements (historique des formules avec dates de début et de fin), **migrez** les données existantes avec une requête INSERT ... SELECT, et expliquez les hypothèses que vous avez faites sur les durées de validité.

## Partie B – Requêtes (4 points)

Utilisez les paramètres de votre groupe, calculés à partir de la graine. Exécutez ce bloc au début de votre fichier de requêtes :

> SET @p_station = 1 + @seed MOD 12; -- une station
>
> SET @p_mois = 3 + @seed MOD 6; -- un mois de 2026 (3 = mars ... 8 = août)
>
> SET @p_seuil = 8 + @seed MOD 5; -- un seuil de nombre de trajets
>
> SET @mois_debut = MAKEDATE(2026, 1) + INTERVAL (@p_mois - 1) MONTH;
>
> SET @mois_fin = @mois_debut + INTERVAL 1 MONTH;

Toutes les requêtes ci-dessous sont à écrire en une seule instruction SQL (les CTE sont autorisées et encouragées). Précisez en commentaire le nombre de lignes obtenues.

**B1.** Pour le mois @p_mois de 2026, le nombre de départs de chaque station (**toutes** les stations doivent apparaître, même avec 0 départ), triées par nombre de départs décroissant.

*Niveau : facile*

**B2.** Les abonnés de formule mensuel qui n’ont effectué **aucun** trajet valide pendant le mois @p_mois.

*Niveau : facile*

**B3.** Par type de vélo, le nombre de trajets et la durée moyenne en minutes (arrondie à 0,1).

*Niveau : facile*

**B4.** Les abonnés ayant effectué **au moins @p_seuil** trajets valides, avec leur nombre de trajets et leur durée cumulée, triés par nombre de trajets décroissant.

*Niveau : moyen*

**B5.** Pour chaque station, le nombre de vélos présents et le **taux de remplissage** en pourcentage (arrondi à 0,1), de la station la plus remplie à la moins remplie.

*Niveau : moyen*

**B6.** Pour chaque vélo : le nombre de trajets valides et le coût total de maintenance (0 si aucun). Ne garder que les vélos dont le coût total dépasse la **moyenne** des coûts totaux de tous les vélos.

*Niveau : moyen*

**B7.** Pour chaque abonné dont la station de référence est @p_station, son trajet valide le plus long (un seul trajet par abonné).

*Niveau : avancé*

**B8.** Le nombre de trajets valides **par semaine**, avec le nombre de trajets de la semaine précédente et la variation en pourcentage.

*Niveau : avancé*

**B9.** Pour chaque jour du mois @p_mois, le nombre de trajets valides, **y compris les jours sans aucun trajet**. Vous ne devez pas utiliser de table de calendrier : générez les jours avec une CTE récursive.

*Niveau : avancé*

**B10.** (a) Les trajets qui **se chevauchent** pour un même vélo (un vélo ne peut pas faire deux trajets en même temps). (b) Le pourcentage de trajets dont la station de départ est différente de la station d’arrivée du trajet précédent du même vélo. **Commentez** ce pourcentage : que peut-on en conclure sur les données ?

*Niveau : avancé*

## Partie C – Programmation (3 points)

Écrivez vos objets dans un fichier 04_programmation.sql rejouable (utilisez DROP ... IF EXISTS).

**C1. Fonction tarif_trajet(p_duree INT, p_formule VARCHAR(10), p_type VARCHAR(15))** qui renvoie le montant d’un trajet selon la tarification de la section 4.2. Elle doit réagir de façon cohérente à une entrée invalide (durée nulle ou négative, formule inconnue). Fournissez une table de tests d’au moins huit cas, dont les cas limites (par exemple 10, 11, 30, 31 et 46 minutes, le plafond, un vélo électrique en période gratuite).

**C2. Procédure emprunter_velo(IN p_id_abonne INT, IN p_id_velo INT, OUT p_message VARCHAR(100)).** Dans une **transaction**, elle vérifie que l’abonné existe et n’a pas de trajet en cours, que le vélo est disponible et présent dans une station. Si tout est correct, elle crée le trajet (départ = station actuelle du vélo, début = NOW()) et retire le vélo de la station. Sinon, elle renvoie un message explicite et ne modifie rien.

**C3. Procédure restituer_velo(IN p_id_trajet INT, IN p_id_station INT, OUT p_montant DECIMAL(6,2), OUT p_message VARCHAR(100)).** Elle clôture le trajet, vérifie que la station n’est pas pleine, replace le vélo dans la station, calcule le montant avec tarif_trajet et l’enregistre dans trajets.montant.

**C4. Trigger(s) sur maintenances.** À l’ouverture d’une intervention (insertion sans date de fin), le vélo passe à l’état en_maintenance et quitte sa station. À la clôture de l’intervention, il redevient utilisable. Décidez, et justifiez dans le journal, où se trouve le vélo après une maintenance.

**C5. Scénario de test.** Un script 04_tests.sql qui enchaîne des appels réussis **et** des appels refusés, et affiche l’état des tables avant et après.

## Partie D – Diagnostic de requêtes défectueuses (2 points)

Les cinq requêtes suivantes ont été écrites par un développeur pressé. Chacune s’exécute **sans erreur** mais ne répond pas à son objectif. Pour **chacune** :

- expliquez précisément le défaut ;

- **prouvez-le sur votre base** avec un chiffre ou un contre-exemple (par exemple, comparez avec le résultat d’une requête que vous savez juste) ;

- fournissez la version corrigée.

**D1**

> -- Objectif : pour chaque vélo, son nombre de trajets et son coût total de
>
> -- maintenance (0 s'il n'y en a pas), pour TOUS les vélos.
>
> SELECT v.id_velo, COUNT(\*) AS nb_trajets, SUM(m.cout) AS cout_maintenance
>
> FROM velos v
>
> JOIN trajets t ON t.id_velo = v.id_velo
>
> JOIN maintenances m ON m.id_velo = v.id_velo
>
> GROUP BY v.id_velo;

**D2**

> -- Objectif : nombre d'abonnés qui ne sont PAS rattachés à une station
>
> -- du quartier 'Centre' (y compris ceux qui n'ont aucune station de référence).
>
> SELECT COUNT(\*)
>
> FROM abonnes
>
> WHERE id_station_ref NOT IN (SELECT id_station
>
> FROM stations
>
> WHERE quartier = 'Centre');

**D3**

> -- Objectif : durée moyenne (en minutes) des trajets, pour chaque mois.
>
> SELECT MONTH(debut) AS mois,
>
> AVG(TIMESTAMPDIFF(MINUTE, debut, fin)) AS duree_moyenne
>
> FROM trajets
>
> GROUP BY MONTH(debut);

**D4**

> -- Objectif : nombre de personnes différentes ayant fait au moins un trajet
>
> -- en avril 2026.
>
> SELECT COUNT(id_abonne)
>
> FROM trajets
>
> WHERE debut BETWEEN '2026-04-01' AND '2026-04-30';

**D5**

> -- Objectif : lister les trajets du 15 avril 2026. Cette requête est
>
> -- correcte mais beaucoup trop lente sur une table de plusieurs millions de lignes.
>
> SELECT \*
>
> FROM trajets
>
> WHERE DATE(debut) = '2026-04-15';

Pour D5, ajoutez une capture ou une copie de la sortie de EXPLAIN **avant et après** votre correction (et la création de l’index nécessaire), et commentez les colonnes type, key et rows.

## Partie E – Bonus : concurrence (+2 points)

Deux abonnés tentent d’emprunter **le même vélo au même instant**.

- Reproduisez le problème avec deux sessions MySQL ouvertes en parallèle, en insérant temporairement un SELECT SLEEP(10); entre la vérification de disponibilité et la création du trajet, dans une copie de votre procédure **sans verrou**. Décrivez le résultat obtenu.

- Montrez que votre version de emprunter_velo (avec SELECT ... FOR UPDATE) résout le problème. Expliquez ce qui se passe pour la seconde session.

- Quel est le niveau d’isolation par défaut d’InnoDB ? Cela change-t-il quelque chose ici ?

# 6. Livrables

**Rendu du groupe.** Un seul dossier compressé nommé Groupe_N_NOM1_NOM2_NOM3_NOM4.zip contenant :

| **Fichier**                          | **Contenu**                                                                                                    |
|--------------------------------------|----------------------------------------------------------------------------------------------------------------|
| 00_verification.png                  | Capture d’écran de SELECT VERSION(); et du comptage final du script de génération (12 / 40 / 306 / 2500 / 120) |
| 01_anomalies.sql                     | Requêtes d’audit et traitement des données (A1)                                                                |
| 02_schema.sql                        | Contraintes, index, table abonnements et migration (A2, A3)                                                    |
| 03_requetes.sql                      | Paramètres et requêtes B1 à B10, avec le nombre de lignes en commentaire                                       |
| 04_programmation.sql et 04_tests.sql | Fonction, procédures, trigger(s) et scénario de test (C1 à C5)                                                 |
| 05_diagnostic.sql                    | Analyses et corrections D1 à D5, sorties d’EXPLAIN                                                             |
| 06_bonus.sql (facultatif)            | Partie E, avec le déroulé des deux sessions                                                                    |
| journal.pdf                          | Journal de décisions (2 pages maximum), déclaration d’usage de l’IA et fiche de contribution                   |

> **Attention :** les fichiers 01 à 05 doivent pouvoir être rejoués dans l’ordre, **à la suite du script de génération**, sans erreur. Testez-le avant de rendre votre travail.

**Fiche individuelle.** Chaque membre dépose séparément sa fiche, nommée NOM_Prenom_fiche, selon la consigne de la section 8.

# 7. Journal de décisions et déclaration d’usage de l’IA

**Journal de décisions (A, C et D).** Pour chaque zone d’ombre rencontrée : la question que vous vous êtes posée, les options possibles, votre choix et la raison.

**Déclaration d’usage de l’IA.** Si vous avez utilisé un outil d’IA, complétez le tableau suivant. Une déclaration honnête n’est jamais pénalisée. En revanche, un usage non déclaré mis en évidence lors de la correction l’est.

| **Question** | **Outil utilisé** | **Ce que j’ai demandé** | **Ce que j’ai vérifié ou corrigé** |
|--------------|-------------------|-------------------------|------------------------------------|
| ex. B8       |                   |                         |                                    |
|              |                   |                         |                                    |
|              |                   |                         |                                    |

Si vous n’avez utilisé aucun outil d’IA, écrivez : « Je déclare ne pas avoir utilisé d’outil d’IA ».

**Fiche de contribution.** Pour chaque membre : sa partie principale, ce qu’il a réellement fait, et ce qu’il a relu ou testé chez les autres. Soyez précis et honnêtes : cette fiche est confrontée aux fiches individuelles.

| **Membre** | **Partie principale** | **Ce que j’ai fait** | **Ce que j’ai relu ou testé** |
|------------|-----------------------|----------------------|-------------------------------|
| 1          |                       |                      |                               |
| 2          |                       |                      |                               |
| 3          |                       |                      |                               |
| 4          |                       |                      |                               |

# 8. Fiche individuelle (8 points)

Après le dépôt du rendu du groupe, l’enseignant vous envoie une **fiche individuelle** à compléter seul(e). Elle remplace la soutenance orale. Elle comporte deux parties :

| **Partie**                    | **Contenu**                                                                                                                                                                                                                                                                                                                                                  | **Points** |
|-------------------------------|--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|------------|
| 1\. Résumé de ma contribution | Une dizaine de lignes précises : ce que vous avez fait (fichiers, noms d’objets), une difficulté rencontrée et sa résolution, une décision prise face à une zone d’ombre du cahier des charges, une erreur (la vôtre ou celle d’un outil) que vous avez corrigée, et un élément du rendu que vous n’avez pas écrit vous-même mais que vous pouvez expliquer. | 2          |
| 2\. Six questions pièges      | Des questions à traiter sur la base brute de votre groupe, avec des paramètres calculés à partir de votre propre numéro étudiant. Vos réponses chiffrées sont donc personnelles. Chaque question demande un résultat, mais aussi une explication : le chiffre seul ne suffit pas.                                                                            | 6          |

## Modalités

- La fiche est envoyée **après** le dépôt du rendu. Vous avez **48 heures** pour la renvoyer (ou, si l’enseignant le décide, un test en ligne chronométré d’environ une heure).

- Chaque question piège suppose que vous **exécutiez des requêtes sur vos données**. Une réponse « de cours » non vérifiée sur votre base sera fausse.

- Vous pouvez utiliser vos notes, le rendu de votre groupe et la documentation MySQL. Les réponses sont strictement individuelles ; deux fiches de membres du même groupe doivent donc être différentes.

- Si vous avez utilisé un outil d’IA, ajoutez une ligne à la fin de la fiche pour dire pour quelles questions. Un usage déclaré n’est pas pénalisé.

**Conseil :** pour vous préparer, assurez-vous de pouvoir rejouer les scripts du groupe sur une base propre, de comprendre les requêtes de vos camarades et d’avoir déjà rencontré, sur vos données, les anomalies de la partie A.
