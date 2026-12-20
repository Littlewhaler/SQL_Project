# Projet VéloCité — MySQL (L2 Économie, Paris 1, mineure informatique)

## Contexte
- Projet de groupe (4 personnes). Sujet complet : `docs/sujet.md` (converti de `Projet_MySQL_VeloCite_Sujet.docx`).
- Rendu du groupe sur EPI : **mercredi 23 décembre 2026** (heure exacte à vérifier sur EPI ; viser mardi soir).
- Ensuite, chaque membre remplit **seul** une fiche individuelle (48 h, au plus tard le 26/12), sur la **base brute**
  du groupe et avec des paramètres tirés de **son propre** numéro étudiant. Chacun doit donc comprendre tout le projet.
- Répartition : A (qualité des données et schéma), B (requêtes), C (fonction, procédures, trigger),
  D (diagnostic) + E (bonus concurrence) + assemblage du journal. Responsable de chaque partie : voir `journal.md`.
- Graine du groupe (plus petit des 4 numéros étudiants) : **__________** (provisoire en attendant : 12345678).

## Règles impératives
1. **MySQL 8 (≥ 8.0.16)**, jamais MariaDB. Vérifier avec `SELECT VERSION();`.
2. **Ne jamais modifier `sql/velos_generation.sql`**, sauf la ligne `SET @seed = ...;`.
3. Les fichiers `01` à `05` doivent pouvoir être **rejoués dans l'ordre, à la suite du script de génération, sans
   erreur**. Tester avec `scripts/rejouer.sh` sur une base vierge avant de dire qu'un fichier est fini.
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
journal.md           journal de décisions + déclaration IA + fiche de contribution (→ journal.pdf, 2 pages max)
docs/                sujet (.docx et .md), captures (00_verification.png)
sql/
  velos_generation.sql
  01_anomalies.sql          A1
  02_schema.sql             A2 + A3
  03_requetes.sql           B1 à B10
  04_programmation.sql      C1 à C4   (DROP ... IF EXISTS, DELIMITER)
  04_tests.sql              C5
  05_diagnostic.sql         D1 à D5 (+ EXPLAIN avant/après)
  06_bonus.sql              E (facultatif)
scripts/rejouer.sh   graine -> base vierge -> génération -> 01..05, arrêt à la première erreur
```
Livrable final : `Groupe_N_NOM1_NOM2_NOM3_NOM4.zip`, déposé par **chacun des 4 membres**.

## État de la partie A (écrite avec Claude sur claude.ai, testée sur MySQL 8.0)
- `01_anomalies.sql` : vue `v_audit` (22 contrôles, à lancer avant et après) ; traitements :
  doublons d'abonnés (email à la casse près) → `abonnes_doublons` ; trajets à durée négative ou d'abonné inexistant
  → `trajets_rejetes` ; trajets en cours en double pour un abonné → le plus ancien archivé ; vélo d'un trajet en cours
  retiré de sa station ; interventions sans date de fin suivies de trajets → clôture estimée (trace dans
  `maintenances_clotures_estimees`) ; coûts NULL, chevauchements et trajets pendant une intervention conservés et signalés.
- `02_schema.sql` : NOT NULL, CHECK, UNIQUE, clés étrangères (RESTRICT), `AUTO_INCREMENT` sur `trajets` et
  `maintenances`, colonne `montant`, index uniques fonctionnels « un seul trajet en cours par abonné / par vélo »,
  4 index justifiés par B, table `abonnements` (périodes avec reconduction tacite) migrée par INSERT ... SELECT.
- Les chiffres `(test : n)` en commentaire viennent de la graine provisoire 12345678 : **à remplacer** par ceux de la
  graine du groupe. Les décisions de traitement restent **à valider en groupe**.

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
