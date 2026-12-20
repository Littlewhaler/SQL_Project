# Organisation du projet VéloCité

Référence : le sujet du professeur (`docs/Projet_MySQL_VeloCite_Sujet.docx`, texte dans `docs/sujet.md`).
Chaque exigence ci-dessous renvoie à la section du sujet (§). En cas de doute, **le sujet fait foi**.

## 1. Cadre

| Élément | Valeur |
|---|---|
| Rendu du groupe | mercredi **23/12/2026 à 23h59** sur EPI (viser le dépôt avant 22h) |
| Fiche individuelle | envoyée après le rendu, **48 h** pour la renvoyer (§8) |
| Graine du groupe | **12507072** (§2 : le plus petit des quatre numéros étudiants) |
| Paramètres de B (§5) | @p_station = 1 (Gare Centrale), @p_mois = 3 (mars 2026), @p_seuil = 10 |
| Serveur | MySQL 8.0.16 ou plus, 8.4 LTS recommandée ; ni MariaDB, ni XAMPP/WAMP (§3) |
| Travail | Thomas Santos réalise l'ensemble du travail (au 20/12) |

Barème (§2) : A 3 · B 4 · C 3 · D 2 (rendu commun : 12) · fiche individuelle 8 · bonus E +2 (note plafonnée à 20).
Le journal est pris en compte dans A, C et D. « Une réponse correcte en général mais fausse sur vos données est une
réponse fausse » (§2) : tout chiffre vient d'une exécution sur notre base.

## 2. Calendrier

| Jour | Travail | Sortie |
|---|---|---|
| Dim. 20/12 | Mise en place ; **partie A finalisée** (dont journal des décisions A) | `01`, `02`, `journal.md` |
| Lun. 21/12 | B1 à B10 ; confirmation des index de A2 avec EXPLAIN | `03_requetes.sql` |
| Mar. 22/12 | C1 à C5, puis D1 à D5 | `04_programmation.sql`, `04_tests.sql`, `05_diagnostic.sql` |
| Mer. 23/12 | E si le temps le permet ; journal, capture, rejeu final sur le PC de Thomas ; zip ; dépôt | `06_bonus.sql`, `journal.pdf`, zip |

## 3. Exigences du sujet, partie par partie (« terminé » = toutes les cases)

**Partie A (§5)**
- A1 : au moins **4 catégories** d'anomalies ; pour chacune : requête de détection, **nombre de lignes sur notre base**,
  traitement (correction, suppression, archive…) **avec justification**.
- A2 : script `ALTER TABLE` avec clés étrangères, NOT NULL, UNIQUE, CHECK ; **auto-incrément de `trajets.id_trajet`** ;
  colonne **`montant DECIMAL(6,2)`** ; index utiles à B, **chacun justifié par la requête concernée**.
  **Garder la trace des erreurs** de MySQL sur les données non nettoyées.
- A3 : table `abonnements` (historique, dates de début et de fin), **migration par `INSERT ... SELECT`**, **hypothèses**
  sur les durées de validité expliquées.

**Partie B (§5)**
- Bloc de paramètres du sujet en tête du fichier ; **une seule instruction SQL par requête** (CTE autorisées et encouragées) ;
  **nombre de lignes obtenu en commentaire**.
- B1 toutes les stations même à 0 · B2 aucun trajet **valide** · B5 taux de remplissage · B6 vélos au-dessus de la
  **moyenne** des coûts totaux · B7 **un seul trajet par abonné** · B8 semaine précédente et variation en % ·
  B9 **CTE récursive, pas de table de calendrier**, jours sans trajet inclus · B10 (a) chevauchements, (b) pourcentage
  **et commentaire** sur ce qu'il dit des données.
- Statistiques sur les **trajets valides** (terminés, durée strictement positive) sauf mention contraire (§4.1).

**Partie C (§5)**
- `04_programmation.sql` **rejouable** (`DROP ... IF EXISTS`).
- C1 `tarif_trajet(p_duree INT, p_formule VARCHAR(10), p_type VARCHAR(15))` selon §4.2 ; réaction cohérente aux entrées
  invalides (durée nulle ou négative, formule inconnue) ; **table de tests d'au moins 8 cas** dont 10, 11, 30, 31 et 46 min,
  le plafond, un vélo électrique en période gratuite.
- C2 `emprunter_velo(IN p_id_abonne INT, IN p_id_velo INT, OUT p_message VARCHAR(100))` : **transaction** ; vérifie
  abonné existant sans trajet en cours, vélo disponible et en station ; crée le trajet (départ = station du vélo,
  début = NOW()), retire le vélo de la station ; sinon message explicite **et aucune modification**.
- C3 `restituer_velo(IN p_id_trajet INT, IN p_id_station INT, OUT p_montant DECIMAL(6,2), OUT p_message VARCHAR(100))` :
  clôture, station non pleine, vélo replacé, montant calculé avec `tarif_trajet` et enregistré dans `trajets.montant`.
- C4 trigger(s) sur `maintenances` : ouverture sans date de fin → vélo `en_maintenance` et hors station ; clôture →
  vélo de nouveau utilisable ; **lieu du vélo après maintenance décidé et justifié** (décision D-01 du journal).
- C5 `04_tests.sql` : appels **réussis et refusés**, état des tables **avant et après**.

**Partie D (§5)** — pour chacune de D1 à D5 : **défaut expliqué précisément**, **preuve sur notre base** (chiffre ou
contre-exemple, par comparaison avec une requête juste), **version corrigée**. D5 : sortie d'**EXPLAIN avant et après**
(correction + index), commentaire des colonnes **type, key, rows**.

**Partie E (§5, bonus)** — deux sessions en parallèle sur une copie de la procédure **sans verrou** avec `SELECT SLEEP(10);`,
résultat décrit ; version avec `SELECT ... FOR UPDATE` et ce que vit la seconde session ; niveau d'isolation par défaut
d'InnoDB et son effet ici.

## 4. Livrables (§6)

Un seul zip **`Groupe_N_NOM1_NOM2_NOM3_NOM4.zip`** (numéro et noms à compléter), contenant à plat :
`00_verification.png` (capture de `SELECT VERSION();` et du comptage 12 / 40 / 306 / 2500 / 120, prise sur le PC de Thomas),
`01_anomalies.sql`, `02_schema.sql`, `03_requetes.sql`, `04_programmation.sql`, `04_tests.sql`, `05_diagnostic.sql`,
`06_bonus.sql` (facultatif), `journal.pdf`.
**Les fichiers 01 à 05 doivent pouvoir être rejoués dans l'ordre, à la suite du script de génération, sans erreur** :
vérifié avec `scripts\rejouer` sur une base neuve avant le dépôt.

## 5. Journal, déclaration IA, contribution (§7) et fiche individuelle (§8)

- `journal.md` → `journal.pdf`, **2 pages maximum** : pour chaque zone d'ombre, question, options, choix et raison ;
  tableau de déclaration IA (Question / Outil / Ce que j'ai demandé / Ce que j'ai vérifié ou corrigé) ; fiche de
  contribution (partie principale, ce que j'ai fait, ce que j'ai relu ou testé), **exacte** : elle est confrontée aux fiches
  individuelles.
- `ia_log.md` est le registre détaillé : une ligne par demande à l'IA, avec la question concernée. La dernière colonne est
  remplie **par Thomas** après avoir exécuté et compris le résultat. Le tableau IA du journal en est le résumé.
- Fiche individuelle : 6 questions pièges sur la **base brute**, avec des paramètres tirés du numéro étudiant de chacun
  (pour Thomas : 12507072, donc les mêmes que ceux du groupe), chiffre **et** explication ; résumé de contribution
  (fichiers et objets, une difficulté, une décision de zone d'ombre, une erreur corrigée, un élément écrit par un autre et
  expliqué). Préparation : après chaque partie, explication pas à pas puis rejeu des requêtes sur `velocite_brut`.

## 6. Décisions de structure (prises le 20/12)

- **S1 — Preuves de D.** `05_diagnostic.sql` tourne sur la base nettoyée (rejeu 01 → 05), où certains défauts ne se voient
  plus (D3 : les trajets invalides ont été archivés). Choix : chaque preuve est **exécutable dans 05** quand le défaut se voit
  sur la base nettoyée, et **les chiffres mesurés sur `velocite_brut`** figurent en commentaire, avec la requête qui les
  produit. Raison : la fiche individuelle porte sur la base brute, et le correcteur peut rejouer chaque preuve.
- **S2 — Tests de C sans effet sur la suite.** `04_tests.sql` crée des trajets et modifie des vélos. Choix : il **remet la
  base dans son état de départ à la fin** (en supprimant ce qu'il a créé et en restaurant ce qu'il a modifié), et le rejeu
  vérifie que les comptages sont identiques avant et après. Raison : les chiffres de 05 ne dépendent pas de l'exécution
  des tests, et chaque fichier reste vrai seul.
- **S3 — Colonne `montant` des trajets existants.** Choix : remplie dans `04_programmation.sql`, juste après la création de
  `tarif_trajet`, pour tous les trajets valides ; NULL pour un trajet en cours. Raison : une seule formule de calcul (C1),
  annoncée dès `02_schema.sql`.

## 7. Méthode de travail

1. Une partie à la fois, dans l'ordre A → B → C → D → E.
2. Chaque fichier commence par `SET NAMES utf8mb4;` (et `SET @seed = 12507072;` si les paramètres de B servent).
3. Après chaque modification : `scripts\rejouer` (base neuve, arrêt à la première erreur), puis mise à jour des chiffres en
   commentaire à partir de l'exécution réelle.
4. Une zone d'ombre → options présentées, choix de Thomas, entrée dans `journal.md`.
5. Une ligne dans `ia_log.md` par demande ; commit (message en français) seulement avec l'accord de Thomas.
6. Autres membres du groupe : leur demander au minimum de rejouer le projet ou de relire une partie, et le déclarer tel quel
   dans la fiche de contribution.
