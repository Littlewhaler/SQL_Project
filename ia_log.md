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
| 20/12 | Tom | Outillage | Claude Code | Mettre en place la repo : lire le sujet, ranger les fichiers, script pour rejouer, tester 01 et 02 | `docs/sujet.md` (conversion du .docx), rangement `sql/` `docs/` `scripts/`, `.gitignore`, `.gitattributes`, `scripts/rejouer.sh`, `.ps1` et `.cmd`, compléments de `CLAUDE.md` ; bases `velocite_brut` et `velocite_travail` (graine 12345678, MySQL 8.0.46) : comptage 12 / 40 / 306 / 2500 / 120 vérifié, 01 et 02 sans erreur ; 2 écarts relevés dans les commentaires de 01 (homonymes, numéros des doublons) | |
| 20/12 | Tom | Outillage / A1 | Claude Code | Recréer les bases avec la graine du groupe 12507072 | Graine 12507072 par défaut dans `scripts/rejouer` ; `velocite_brut` et `velocite_travail` recréées : 12 / 40 / 306 / 2500 / 120, 01 et 02 sans erreur ; relevé des chiffres d'audit de notre graine (contrôle 7 : 4 → 5 après traitement, vélo 27) | |
| 20/12 | Tom | Mise en place | Claude Code | Faire les choix qui comptent pour la note avant le premier commit | Graine 12507072 inscrite dans `sql/velos_generation.sql` (sujet §3, seule modification autorisée) ; rejeu vérifié sans erreur | |
| 20/12 | Tom | A1 / A2 / A3 | Claude Code | Actualiser les chiffres de 01 et 02 avec la graine 12507072 | 43 commentaires mis à jour à partir d'exécutions réelles (audit, erreurs MySQL de 02 §0 rejouées sur une copie de la base brute, A3 : 1 750 lignes, 45,9 %) ; 2 erreurs anciennes corrigées (n° des doublons, homonymes) ; phrase « plus de la moitié » de A3 corrigée ; vélo 27 signalé | |
| 20/12 | Tom | A1 / C4 | Claude Code | Appliquer l'option 2 pour le vélo 27 (sortie de maintenance) | Règle ajoutée dans 01 §5 (vélo remis « disponible », sans station ; trace `velos_remises_en_service`) ; contrôle 7 : 4 au lieu de 5 ; `journal.md` créé avec la décision D-01 ; rejeu sans erreur | |
