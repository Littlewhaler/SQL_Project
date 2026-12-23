# Projet VéloCité — MySQL (L2 Économie, Paris 1, mineure informatique)

## Contexte
- Projet de groupe (4 personnes). Sujet complet : `docs/sujet.md` (converti de `docs/Projet_MySQL_VeloCite_Sujet.docx`).
- Barème : A 3 pts, B 4, C 3, D 2 (rendu commun, 12 pts) + fiche individuelle 8 pts + bonus E 2 pts (note plafonnée à 20).
  Le journal compte dans A, C et D. Un écart rendu / fiche individuelle peut faire baisser la note du rendu d'un membre.
- Rendu du groupe sur EPI : **mercredi 23 décembre 2026** (heure exacte à vérifier sur EPI ; viser mardi soir).
- Ensuite, chaque membre remplit **seul** une fiche individuelle (48 h, au plus tard le 26/12), sur la **base brute**
  du groupe et avec des paramètres tirés de **son propre** numéro étudiant. Chacun doit donc comprendre tout le projet.
- Répartition : A (qualité des données et schéma), B (requêtes), C (fonction, procédures, trigger),
  D (diagnostic) + E (bonus concurrence) + assemblage du journal. Responsable de chaque partie : voir `journal.md`.
  Au 22/12 : Thomas Santos = A, mise en place, intégration et relecture de B et D ; Antoni = B (`03_requetes.sql`) ;
  David = D (`05_diagnostic.sql`). Iustin = C (`04_programmation.sql`, `04_tests.sql`, D-13 à D-18), réécrite le 22/12 avec Claude Code au niveau du cours (EPI) ; remplace la première version écrite sur le compte partagé avec Thomas ; intégration Thomas (22/12) : FOR UPDATE sur l'abonné (C2) et le trajet (C3), replacer_velo et réouverture repris ; après relecture : FOR UPDATE sur le comptage des vélos d'une station, IFNULL dans les messages, handler, trigger de suppression, 31 appels. E (`06_bonus.sql`, 22/12) : Thomas avec Claude Code, 7 expériences réelles à deux sessions ; hors rejeu, se remet en état. À refléter honnêtement dans la fiche de contribution.
- Graine du groupe (plus petit des 4 numéros étudiants) : **12507072**, déjà inscrite dans `sql/velos_generation.sql`
  (seule modification autorisée) et graine par défaut de `scripts/rejouer`. Les chiffres en commentaire de 01 et 02 ont
  été recalculés avec cette graine le 20/12 (MySQL 8.0.46).
- Paramètres de B avec la graine du groupe (calculés avec MySQL le 20/12) : @p_station = **1** (Gare Centrale),
  @p_mois = **3** (mars 2026), @p_seuil = **10**.
- ⚠ Dates à vérifier : le planning (`planning/planning_velocite.tex`) fixe des points le 27/12 et le 03/01, après la
  date de rendu indiquée plus haut (23/12). Une des deux est fausse.

## Règles impératives
1. **MySQL 8 (≥ 8.0.16 ; 8.4 LTS recommandée)**, jamais MariaDB ni XAMPP/WAMP. Vérifier avec `SELECT VERSION();`.
2. **Ne jamais modifier `sql/velos_generation.sql`**, sauf la ligne `SET @seed = ...;`.
3. Les fichiers `01` à `05` doivent pouvoir être **rejoués dans l'ordre, à la suite du script de génération, sans
   erreur**. Tester avec `scripts/rejouer.sh` (Mac/Linux) ou `scripts\rejouer.cmd` (Windows) sur une base vierge avant
   de dire qu'un fichier est fini. `04_tests.sql` fait partie de la séquence (il tourne entre `04_programmation` et `05`).
4. **Tout chiffre affirmé vient d'une exécution réelle** sur notre base. Jamais de chiffre estimé ou « attendu ».
   Sous chaque requête : `-- (n lignes)` ou le résultat obtenu.
5. Deux bases locales :
   - `velocite_brut` : génération seule, **jamais modifiée** (preuves de la partie D, fiche individuelle) ;
   - `velocite_travail` : génération puis `01` → `05`.
6. Chaque fichier SQL commence par `SET NAMES utf8mb4;`. Ceux qui utilisent les paramètres de B commencent aussi par
   `SET @seed = <graine>;` (variable de session : perdue dans une nouvelle connexion).
7. **Registre d'IA** : après chaque tâche où tu interviens, ajoute une ligne à `ia_log.md` (date, membre, question,
   ce qui a été demandé, ce que tu as produit). **Ne remplis jamais la colonne « Ce que j'ai vérifié ou corrigé »** :
   c'est au membre de la remplir lui-même.
8. **Git** : ne commit et ne push qu'avec mon accord explicite. Jamais de mot de passe dans la repo
   (utiliser `mysql_config_editor` ou un `~/.my.cnf` hors repo). Messages de commit en français.
9. **Pédagogie** : explique ce que tu fais et pourquoi, étape par étape, sans supposer de connaissances préalables.
   Je dois pouvoir expliquer seul chaque ligne rendue. Quand une décision touche une zone d'ombre du cahier des
   charges, présente les options et laisse-moi choisir ; la décision va ensuite dans `journal.md`.

## Structure de la repo
```
CLAUDE.md            règles (ce fichier)
ia_log.md            registre d'usage de l'IA (→ tableau du journal)
journal.md           version condensée rendue : décisions (2 pages max) + déclaration IA + fiche de contribution
journal.pdf          généré depuis journal.md (pandoc → HTML avec docs/journal.css → PDF via Chromium)
docs/journal_detaille.md  version complète des décisions D-01 à D-19 (non rendue ; base des fiches individuelles)
docs/                sujet (.docx et .md), captures (00_verification.png)
planning/            planning du groupe (.tex + .pdf)
sql/
  velos_generation.sql
  01_anomalies.sql          A1
  02_schema.sql             A2 + A3
  03_requetes.sql           B1 à B10
  04_programmation.sql      C1 à C4   (DROP ... IF EXISTS, DELIMITER)
  04_tests.sql              C5
  05_diagnostic.sql         D1 à D5 (+ EXPLAIN avant/après)
  06_bonus.sql              E (facultatif)
scripts/rejouer.sh   graine -> base vierge -> génération -> 01..05, arrêt à la première erreur (Mac/Linux)
scripts/rejouer.ps1  idem pour Windows ; scripts/rejouer.cmd le lance depuis l'invite de commandes
logs/                sorties de rejouer (ignoré par Git)
```
Utilisation : `scripts\rejouer 12507072` (Windows) ou `scripts/rejouer.sh 12507072` → `velocite_travail` ;
ajouter `velocite_brut -Brut` (Windows) ou `velocite_brut --brut` (Mac/Linux) pour la base brute (génération seule).
`rejouer` injecte la graine demandée dans une copie (`logs/`) : le script ne modifie jamais `sql/velos_generation.sql`.
Connexion sans mot de passe dans la repo : login-path `client` de `mysql_config_editor` (ou `~/.my.cnf` sous Mac/Linux).
Livrable final : `Groupe_2_SANTOS_TOADER_LACHOWICZ_CHUEV.zip` (groupe n° 2), déposé par **chacun des 4 membres**. Contenu exigé par le sujet :
`00_verification.png` (capture de `SELECT VERSION();` + comptage 12 / 40 / 306 / 2500 / 120), `01` à `05`, `04_tests.sql`,
`06_bonus.sql` (facultatif), `journal.pdf` (2 pages max). Le zip est à plat (fichiers SQL sans le dossier `sql/`).

## Cahier des charges (résumé du sujet, §4)
- Un vélo est dans au plus une station ; empruntable seulement s'il est `disponible` ET dans une station.
- Un trajet va d'une station de départ à une station d'arrivée ; un abonné n'a jamais deux trajets en cours.
- Une station n'accueille pas plus de vélos que sa `capacite`. États : `disponible`, `en_maintenance`, `hors_service`.
- **Trajet valide** = terminé ET durée strictement positive. Sauf mention contraire, les statistiques ne portent que
  sur les trajets valides.
- Tarif : ticket 0 min gratuite puis 1,00 € par tranche de 10 min **entamée** ; mensuel 30 min gratuites puis 0,50 € ;
  annuel 45 min gratuites puis 0,50 €. Supplément électrique 0,50 € par trajet (toutes formules). Total plafonné à 15,00 €.
- Zones d'ombre citées par le sujet : fin avant le début, expiration d'abonnement, état et station d'un vélo qui sort de
  maintenance. Chaque décision est justifiée dans le journal (question, options, choix, raison).

## Journal et fiches (sujet §7 et §8)
- `journal.pdf` : journal de décisions + tableau « Déclaration d'usage de l'IA » (Question / Outil / Ce que j'ai demandé /
  Ce que j'ai vérifié ou corrigé) + fiche de contribution (partie principale, ce que j'ai fait, ce que j'ai relu ou testé).
- Fiche individuelle (8 pts, 48 h après le rendu) : résumé de contribution (~10 lignes : fichiers et objets, une difficulté,
  une décision sur une zone d'ombre, une erreur corrigée — la sienne ou celle d'un outil —, un élément écrit par un autre
  et expliqué) + 6 questions pièges sur la **base brute**, avec ses propres paramètres, chiffre ET explication.
  Fin de fiche : une ligne déclarant l'usage de l'IA question par question.

## État de la partie A (écrite avec Claude sur claude.ai, testée sur MySQL 8.0)
- `01_anomalies.sql` : vue `v_audit` (24 contrôles, à lancer avant et après) ; traitements :
  doublons d'abonnés (email à la casse près) → `abonnes_doublons` ; trajets à durée négative ou d'abonné inexistant
  → `trajets_rejetes` ; trajets « en cours » contredits par un trajet ultérieur du même vélo ou abonné (les 6 ici)
  → archivés aussi (décision D-08) ; interventions sans date de fin suivies de trajets → clôture estimée (trace dans
  `maintenances_clotures_estimees`) ; coûts NULL, chevauchements et trajets pendant une intervention conservés et signalés.
- `02_schema.sql` : NOT NULL, CHECK, UNIQUE, clés étrangères (RESTRICT), `AUTO_INCREMENT` sur `trajets` et
  `maintenances`, colonne `montant`, index uniques fonctionnels « un seul trajet en cours par abonné / par vélo »,
  4 index justifiés par B, table `abonnements` (périodes avec reconduction tacite) migrée par INSERT ... SELECT.
- Chiffres en commentaire : graine du groupe 12507072 (mis à jour le 20/12, rejeu vérifié). Les décisions de traitement
  restent **à valider**. Décision D-01 (journal) : un vélo dont l'intervention est clôturée repasse « disponible », sans
  station (vélo 27, trace dans `velos_remises_en_service`) ; le trigger de C4 devra appliquer la même règle.
  Après 01, il ne reste aucun trajet en cours : C5 crée les siens.

## Pièges MySQL déjà rencontrés
- Collation par défaut `utf8mb4_0900_ai_ci` : comparaisons et UNIQUE **insensibles à la casse**.
- CHECK : pas de `NOW()`/`CURDATE()`, pas de sous-requête ; une colonne d'un CHECK ne peut pas avoir d'action
  `ON DELETE SET NULL/CASCADE` ; un CHECK qui vaut NULL est considéré comme respecté.
- Une clé étrangère exige un index : MySQL réutilise un index dont c'est la première colonne, sinon il en crée un.
- Procédures, fonctions, triggers : `DELIMITER $$` dans le client `mysql` et dans Workbench.
- Workbench « safe updates » : `SET SQL_SAFE_UPDATES = 0;` sinon erreur 1175.
- Les instructions DDL (CREATE, ALTER, DROP) valident implicitement la transaction en cours.
- `TIMESTAMPDIFF(MINUTE, ...)` tronque les secondes (zone d'ombre pour la tarification de C1).

## Paramètres de la partie B (en tête de `03_requetes.sql`)
```sql
SET @p_station  = 1 + @seed MOD 12;
SET @p_mois     = 3 + @seed MOD 6;
SET @p_seuil    = 8 + @seed MOD 5;
SET @mois_debut = MAKEDATE(2026, 1) + INTERVAL (@p_mois - 1) MONTH;
SET @mois_fin   = @mois_debut + INTERVAL 1 MONTH;
```
