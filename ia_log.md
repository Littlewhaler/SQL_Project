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
| 21/12 | Antoni | Partie B: Paramètres du groupe | Claude | Explication des requêtes SET | Explications et résultats | | 
| 21/12 | Antoni | B3 | Claude |  Calculer la durée d'un trajet en minutes | Proposition de requête avec TIMESTAMPDIFF | |
| 21/12 | Antoni | B6 | Claude | Requête coût de maintenance au-dessus de la moyenne | Une version avec WITH et COALESCE, puis une version simple avec sous-requêtes | |
| 21/12 | Antoni | B8 | Claude | Requête par semaine avec la semaine d'avant | Requête avec WITH et LEFT JOIN de la table sur elle-même | |
| 21/12 | Antoni | B9 | Claude | Explication de WITH RECURSIVE et proposition de requête. | Proposition de requête avec un WITH RECURSIVE qui génère les nombres de 1 à 31 | |
| 21/12 | Antoni | B10a | Claude | Comment ne pas compter chaque paire deux fois ?  | Proposition de requête avec t1.id_trajet < t2.id_trajet évitant les doublons | |
| 21/12 | Antoni | B10b | Claude | Trouver le trajet précédent du même vélo sans LAG | Proposition de requête avec un WITH qui, pour chaque trajet, va chercher la station d'arrivée du trajet d'avant, puis un SUM(CASE ...) pour compter les stations différentes et calculer le % ; proposition de commentaire sur l'incohérence des données| |
