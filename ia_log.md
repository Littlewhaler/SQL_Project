# Registre d'usage de l'IA — Projet VéloCité

Sert à remplir le tableau « Déclaration d'usage de l'IA » du journal (section 7 du sujet) et la ligne de fin de la
fiche individuelle. Une ligne par usage. La dernière colonne est remplie **par le membre lui-même**, après avoir
exécuté et compris le résultat sur notre base.

| Date | Membre | Question | Outil | Ce que j'ai demandé | Ce que l'outil a produit | Ce que j'ai vérifié ou corrigé |
|---|---|---|---|---|---|---|
| 19/12 | Tom | Organisation | Claude (claude.ai) | Comprendre le sujet et planifier le travail du groupe | Plan jour par jour, pièges du sujet, Whiteboard de planning | |
| 19/12 | Tom | A1 | Claude (claude.ai) | Repérer les anomalies et écrire le nettoyage | `01_anomalies.sql` : vue `v_audit`, détection, traitements, tables d'archive ; testé sur MySQL 8.0 avec 6 graines | |
| 19/12 | Tom | A2 | Claude (claude.ai) | Écrire les contraintes et index | `02_schema.sql` (A2) ; erreurs MySQL relevées sur la base brute (1062, 3819, 1452, 3814, 3815, 3823) | |
| 19/12 | Tom | A3 | Claude (claude.ai) | Créer la table abonnements et migrer | Table `abonnements` (périodes, reconduction tacite), migration par INSERT ... SELECT avec CTE récursive | |
| 19/12 | Tom | A3 | Claude (claude.ai) | — (erreur de l'outil corrigée) | L'outil avait d'abord écrit des chiffres estimés dans les commentaires de A3 ; remplacés par les résultats réels après exécution (1 801 lignes ; 51,6 % des trajets hors abonnement sans reconduction) | |
| 19/12 | Tom | A1 / A2 | Claude (claude.ai) | — (cas limite trouvé par l'outil) | Avec environ 3 % des graines (ex. 20000033), deux trajets en cours pour un même abonné font échouer l'index unique de 02 (erreur 1062) : ajout du traitement §4a dans 01 | |
| 20/12 | Tom | Outillage | Claude (claude.ai) | Comment organiser le travail (IDE, repo, registre) | Recommandation Claude Code ; `CLAUDE.md` et ce registre | |
