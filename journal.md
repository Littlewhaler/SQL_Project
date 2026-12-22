# Projet VéloCité — Journal

**TD02** · Thomas SANTOS (A, E) · Antoni (B) · Iustin (C) · David CHUEV (D) · graine **12507072** · MySQL 8.0 · rendu du 23/12/2026

## 1. Journal de décisions

**Principes communs.** Aucune donnée inventée ; toute ligne retirée est d'abord archivée avec son motif ; ce qu'on ne peut pas trancher est conservé et signalé (vue `v_audit`, 22 contrôles). Tous les chiffres sont mesurés sur notre base. Les numéros (D-xx) sont cités dans les commentaires des fichiers SQL. La version détaillée est dans `docs/journal_detaille.md` (dépôt du groupe).

### Partie A — Qualité des données et schéma

| N° | Question | Options envisagées | Choix et raison |
|---|---|---|---|
| **D-01** A1, C4 | Le vélo 27 est « en_maintenance » (intervention 96 ouverte depuis le 13/01) mais fait 62 trajets dès le 06/03. Quel état lui donner ? | Le laisser en maintenance (crée une anomalie : 4 → 5 cas) ; « disponible » sans station ; ne pas clôturer (contredit 62 trajets) ; « hors_service » (rien ne l'indique). | **« Disponible », sans station**, ancien état tracé (`velos_remises_en_service`). Une seule règle pour tout le projet, reprise par le trigger de C4 (D-17) ; sans station, car on ignore où il a été déposé. |
| **D-02** A1 | 6 abonnés (324 à 574) ont l'e-mail d'un autre, en majuscules, avec les mêmes informations. Doublons ? | Nom + prénom (84 couples partagés par 247 abonnés : faux doublons) ; e-mail sans la casse + mêmes informations. | **E-mail + mêmes informations** : la plus ancienne inscription est gardée, le doublon archivé (`abonnes_doublons`, 6). Seul l'e-mail identifie une personne ; sans cela, `UNIQUE(email)` est refusé (erreur 1062, collation insensible à la casse). |
| **D-03** A1, A2 | 17 trajets de durée négative ; 6 trajets de l'abonné 9003, qui n'existe pas. | Inverser début et fin, ou fin à NULL (invente) ; rattacher à un autre abonné (invente) ; archiver. | **Archivés avec leur motif** (`trajets_rejetes`, 23) puis supprimés. Durée ou payeur inconnus ; non valides (§4.1), donc statistiques inchangées ; le CHECK `fin > debut` (3819) et la clé étrangère (1452) l'exigent. |
| **D-04** A1 | 10 interventions sans date de fin, mais chaque vélo a roulé ensuite (6 à 68 trajets). | Les laisser ouvertes ; inventer une durée ; clôturer au premier trajet suivant. | **Clôture au jour du premier trajet suivant**, tracée (`maintenances_clotures_estimees`, 10). C'est une borne sûre : ce jour-là au plus tard, le vélo roulait. |
| **D-05** A1 | 7 coûts de maintenance inconnus (NULL). | 0 € ; moyenne du même type ; NULL. | **NULL conservé** (« inconnu ») : 0 fausserait les moyennes. SUM et AVG ignorent NULL : le coût d'un vélo concerné est un minimum (B6, D1). |
| **D-06** A1 | 109 paires de trajets se chevauchent sur un même vélo (207 trajets, 8,4 %) ; 92 trajets pendant une intervention. | Supprimer l'un des deux (lequel ?) ; tout supprimer ; conserver et signaler. | **Conservés et signalés** (contrôles 9 et 10), analysés en B10 : rien ne dit lequel est faux, et un CHECK ne peut pas l'interdire. |
| **D-07** A1 | Vélos 11, 25, 31, 32 « en_maintenance » sans intervention ouverte. | Les remettre disponibles ; créer une intervention ; conserver. | **Conservés et signalés** (contrôle 7) : aucune date ni station ne peut être donnée sans l'inventer. |
| **D-08** A1 | 6 trajets « en cours » depuis des mois, alors que le même vélo et le même abonné ont roulé après (vélo du trajet 2497, du 13/04 : 45 trajets depuis). | (a) Les garder et retirer le vélo de sa station ; (b) les archiver comme jamais clôturés ; (c) les clôturer à une heure estimée. | **(b) Archivés** (`trajets_rejetes`, 6 ; contrôle 18). La suite des données prouve le retour du vélo ; la durée est inconnue (comme en D-03) ; non valides, donc statistiques inchangées. |
| **D-09** A3 | Quand un abonnement expire-t-il (§4.3) ? | Sans reconduction, 45,9 % des trajets (1 134) tomberaient hors abonnement ; reconduction tacite. | **Ticket sans échéance ; mensuel et annuel reconduits tacitement** jusqu'au dernier trajet (31/08/2026) ; formule inchangée. Résultat : 0 trajet hors abonnement, 1 750 périodes migrées par `INSERT … SELECT` (CTE récursive). |

### Partie B — Requêtes

| N° | Question | Options envisagées | Choix et raison |
|---|---|---|---|
| **D-10** B2 | « Abonné mensuel » en mars, alors que la base ne garde que la formule actuelle ? | Formule actuelle ; exiger en plus une période valide en mars. | **Formule actuelle** : avec D-09, les 109 abonnés mensuels ont tous une période en mars (vérifié). 22 lignes. |
| **D-11** B7 | L'abonné 261 a deux trajets « les plus longs » (28 min, n° 981 et 2159) ; le sujet en veut un seul. | Garder les deux (16 lignes) ; départager. | **Départager** : sous-requête `ORDER BY` durée `DESC`, `id_trajet` puis `LIMIT 1` ; le plus long, et en cas d'égalité le plus petit numéro (981). 15 lignes. |
| **D-12** B6, D1 | B6 : moyenne des coûts sur quels vélos ? D1 : « nombre de trajets » = tous ou valides ? | B6 : vélos entretenus ou les 40. D1 : tous ou valides. | **B6** : les 40 vélos, un vélo sans maintenance compte 0 ; coûts NULL non additionnés (D-05). 18 lignes. **D1** : tous les trajets, comme l'objectif, pour ne corriger que les défauts de la requête. |

### Partie C — Programmation

| N° | Question | Options envisagées | Choix et raison |
|---|---|---|---|
| **D-13** C1 | Que renvoie `tarif_trajet` pour une entrée invalide (durée ≤ 0 ou NULL, formule ou type inconnus) ? | 0 € ; une erreur (`SIGNAL`) ; NULL. | **NULL** = montant indéterminable : 0 ferait croire à un trajet gratuit, une erreur bloquerait toute une requête (calcul des 2 471 montants). 21 cas de test, 21 OK. |
| **D-14** C3 | Comment compter les minutes ? `TIMESTAMPDIFF` tronque : 10 min 30 s comptent 10 min. | Minutes tronquées ; arrondies ; entamées (`CEIL(secondes / 60)`). | **Minutes entamées**, comme les tranches « entamées » du §4.2 : 10 min 30 s en ticket = 2,00 € (testé). Fin pas après le début (« fin avant le début ») : refus, le trajet reste en cours. |
| **D-15** C2 | Faut-il contrôler l'expiration de l'abonnement ? | Refuser hors période ; ne pas contrôler. | **Pas de contrôle** : reconduction tacite (D-09), aucune résiliation dans la base ; et la table s'arrête au 30/09/2026 pour les mensuels, donc un contrôle à `NOW()` les refuserait à tort. |
| **D-16** C2, C3 | Que faire d'un appel incorrect (abonné, vélo, trajet ou station inexistant, station pleine…) ? | Modifier en partie ; refuser. | **Refus avec message explicite et `ROLLBACK`** : rien n'est modifié ; station pleine : le trajet reste en cours. 19 appels testés (C5), 19 conformes, base remise à l'identique. |
| **D-17** C4 | Où est le vélo après une maintenance ? | Station d'origine ; station la plus vide ; « disponible » sans station. | **« Disponible », sans station** (= D-01) : l'atelier n'est dans aucune station, et la station d'origine peut être pleine. l'équipe le remet ensuite dans une station non pleine. Il reste en maintenance si une autre intervention est ouverte ; une intervention sur un vélo en trajet est refusée. |
| **D-18** C2, C3, E | Deux appels simultanés (même vélo, dernière place libre) ? | Ne rien faire ; compter sur les index uniques ; passer en `SERIALIZABLE` ; verrouiller. | **`SELECT … FOR UPDATE`** (ligne du vélo, ligne de la station) dans la transaction : le second appel attend, puis voit l'état à jour. Mesuré en E (deux sessions, `SLEEP(10)`) : sans verrou ni index unique, deux trajets sur le même vélo ; avec `FOR UPDATE`, B attend 8 s puis est refusé proprement ; `SERIALIZABLE` finit en *deadlock*. L'index unique de A2 reste le filet de sécurité. |

### Partie D — Diagnostic

| N° | Question | Options envisagées | Choix et raison |
|---|---|---|---|
| **D-19** D1 à D5 | Certains défauts ne se voient plus après le nettoyage (D3 : 0 trajet négatif sur la base travail). Sur quelle base les prouver ? | La base brute seule ; la base nettoyée seule ; les deux. | **Les deux** : preuve exécutable dans `05` sur la base travail, chiffres de la base brute en commentaire (D3 : 17 trajets négatifs, mars 32,38 au lieu de 32,56 ; D2 : 213 au lieu de 247). `05` ne tourne pas sur la base brute (D5 y créerait un index). |

## 2. Déclaration d'usage de l'IA

Chaque résultat produit avec l'aide d'un outil a été exécuté sur notre base avant d'être gardé ; le détail de chaque demande figure dans `ia_log.md` (dépôt du groupe).

| Question | Outil utilisé | Ce que j'ai demandé | Ce que j'ai vérifié ou corrigé |
|---|---|---|---|
| Organisation, mise en place (Thomas) | Claude (claude.ai), Claude Code | Comprendre le sujet, planifier le travail ; organiser le dépôt, écrire les scripts de rejeu (`rejouer`) | Organisation confrontée au sujet (§2 à §8) ; règle imposée : chaque fichier rejoué sur une base vierge, à la suite du script de génération, avant d'être déclaré fini |
| A1 (Thomas) | Claude (claude.ai), Claude Code | Repérer les anomalies, écrire le nettoyage ; options pour le vélo 27 et les trajets « en cours » | Contradiction relevée sur le vélo 27 (contrôle 7 : 4 → 5) avant de choisir (D-01) ; option d'archivage choisie pour les 6 trajets contredits par la suite des données (D-08) ; cas limite traité (deux trajets en cours pour un même abonné : erreur 1062 évitée) |
| A2, A3 (Thomas) | Claude (claude.ai), Claude Code | Contraintes, index, erreurs MySQL ; table `abonnements` et migration | Erreur de l'outil corrigée : chiffres estimés remplacés par des résultats exécutés ; six erreurs MySQL relevées sur la base brute (1062, 3819, 1452, 3814, 3815, 3823) ; « plus de la moitié » corrigé en 45,9 % après mesure |
| B : paramètres, B3, B6, B7, B8, B9, B10a, B10b (Antoni) | Claude | Explication des paramètres, durée d'un trajet, coût au-dessus de la moyenne, semaine précédente, `WITH RECURSIVE`, paires non comptées deux fois, trajet précédent sans `LAG` ; B7 : garder un seul trajet par abonné en cas d'égalité | Chaque requête exécutée, nombre de lignes noté ; B7 : égalité de l'abonné 261 repérée après la mise à jour de A (16 lignes au lieu de 15), corrigée avec `ORDER BY … LIMIT 1` → 15 lignes ; B9 recoupé avec B8 (semaines 10 à 13 : 97, 105, 85, 88) ; pièges notés : `COUNT(t.id_trajet)` et non `COUNT(*)`, filtre dans le `ON` du `LEFT JOIN`, coûts NULL ignorés par `SUM` ; B10b interprété (86,1 %) |
| B1, B2, B5, B9 ; chiffres de D (Thomas) | Claude Code | Relire B et D ; corriger B9, filtres de dates ; remesurer les chiffres après la partie A | B9 testé sur un mois de 30 jours (« 31 avril ») et rendu valable pour tout mois ; contradiction entre B et D5 (fonction sur `debut`) supprimée ; chiffres remesurés |
| D1, D2, D3 (David) | Claude | Analyse du défaut et correction de D1, D2 et D3 | Chaque défaut prouvé par un chiffre sur les deux bases : D1 136 = 68 × 2 trajets pour le vélo 1 ; D2 213 + 34 = 247 ; D3 17 durées négatives, mars 32,38 au lieu de 32,56 ; chaque correction comparée au résultat attendu |
| C1 à C5 (Iustin) | Claude Code | Options sur les zones d'ombre de C ; aide pour la fonction, les procédures, les triggers et les tests, au niveau du cours (EPI) | Choix parmi les options (D-13 à D-18) ; C1 : 21 cas, 21 OK ; C2 à C4 : 19 appels (6 réussis, 13 refusés), base remise à l'identique ; données finales identiques à la version précédente (CHECKSUM TABLE) |
| E, bonus concurrence (Thomas) | Claude Code | Reproduire le double emprunt avec deux sessions, montrer l'effet de `FOR UPDATE`, répondre sur l'isolation | 7 expériences réelles à deux sessions (dont `READ COMMITTED`, `SERIALIZABLE`) ; erreur de l'outil corrigée : copie « sans `FOR UPDATE` » encore verrouillée par ses `IF EXISTS` (*deadlock* observé dans `data_locks`), d'où une copie vraiment sans verrou ; base remise à l'identique (empreinte) |
| Journal (Thomas) | Claude Code | Condenser le journal et le mettre en forme | Aucune décision supprimée (D-01 à D-19) ; chiffres repris des fichiers SQL ; décisions tenues en 2 pages |

## 3. Fiche de contribution

| Membre | Partie principale | Ce que j'ai fait | Ce que j'ai relu ou testé |
|---|---|---|---|
| 1 — Thomas SANTOS | A, bonus E ; intégration et journal | `01_anomalies.sql` (vue `v_audit`, 22 contrôles ; doublons, trajets rejetés, interventions clôturées), `02_schema.sql` (28 contraintes, index, table `abonnements` et migration), décisions D-01 à D-09 ; `06_bonus.sql` (7 expériences à deux sessions) ; dépôt Git et scripts de rejeu (Windows, Mac/Linux) ; intégration de B, C et D ; assemblage du journal | Base brute du groupe reconstruite sur sa machine avec les scripts de rejeu (22/12) ; B et D relus et rejoués : B9 et filtres de dates corrigés, chiffres de B et D remesurés ; C rejouée dans la séquence complète |
| 2 — Antoni | B | `03_requetes.sql` : B1 à B10 avec les paramètres de la graine, nombre de lignes et interprétation sous chaque requête (B8 semaines partielles, B10b 86,1 %) | Base brute du groupe reconstruite sur sa machine avec les scripts de rejeu (22/12) ; partie A relue pour s'appuyer sur ses résultats (trajets valides, coûts NULL conservés) ; B rejouée après la mise à jour de A, B7 recorrigé (égalité de l'abonné 261) ; B9 recoupé avec B8 |
| 3 — Iustin | C | `04_programmation.sql` : `tarif_trajet`, montants des 2 471 trajets, `emprunter_velo`, `restituer_velo`, 2 triggers sur `maintenances` ; `04_tests.sql` : 21 cas de test de C1, 19 appels avec état avant et après ; décisions D-13 à D-18 | Base brute du groupe reconstruite sur sa machine avec les scripts de rejeu (22/12) ; partie A relue pour rester cohérent : règle de D-01 reprise par le trigger, contraintes de A2 (`fin > debut`, un trajet en cours par abonné et par vélo), table `abonnements` (D-15) |
| 4 — David CHUEV | D | `05_diagnostic.sql` : D1 à D5, défaut expliqué, preuve chiffrée et correction ; EXPLAIN avant et après, index créé seulement s'il manque ; preuves sur les deux bases (D-19) | Base brute du groupe reconstruite sur sa machine avec les scripts de rejeu (22/12) ; partie A relue : effets du nettoyage mesurés (D3), doublons d'abonnés recoupés en D4 (229 e-mails distincts) ; index de A2 utilisé en D5 |
