# Projet VéloCité — Journal

**Groupe [N°]** · Thomas SANTOS · Antoni [NOM] · David CHUEV · Justin [NOM] · graine **12507072** · MySQL 8.0 · rendu du 23/12/2026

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
| **D-11** B7 | L'abonné 261 a deux trajets « les plus longs » (28 min, n° 981 et 2159) ; le sujet en veut un seul. | Garder les deux (16 lignes) ; départager. | **`ROW_NUMBER()`** : le plus long, puis le plus ancien, puis le plus petit numéro (981). 15 lignes. |
| **D-12** B6, D1 | B6 : moyenne des coûts sur quels vélos ? D1 : « nombre de trajets » = tous ou valides ? | B6 : vélos entretenus ou les 40. D1 : tous ou valides. | **B6** : les 40 vélos, un vélo sans maintenance compte 0 ; coûts NULL non additionnés (D-05). 18 lignes. **D1** : tous les trajets, comme l'objectif, pour ne corriger que les défauts de la requête. |

### Partie C — Programmation

| N° | Question | Options envisagées | Choix et raison |
|---|---|---|---|
| **D-13** C1 | Que renvoie `tarif_trajet` pour une entrée invalide (durée ≤ 0 ou NULL, formule ou type inconnus) ? | 0 € ; une erreur (`SIGNAL`) ; NULL. | **NULL** = montant indéterminable : 0 ferait croire à un trajet gratuit, une erreur bloquerait toute une requête (calcul des 2 471 montants). 18 cas de test, 18 OK. |
| **D-14** C3 | Comment compter les minutes ? `TIMESTAMPDIFF` tronque : 10 min 30 s comptent 10 min. | Minutes tronquées ; arrondies ; entamées (`CEIL(secondes / 60)`). | **Minutes entamées**, comme les tranches « entamées » du §4.2 : 10 min 30 s en ticket = 2,00 € (testé). Fin pas après le début (« fin avant le début ») : refus, le trajet reste en cours. |
| **D-15** C2 | Faut-il contrôler l'expiration de l'abonnement ? | Refuser hors période ; ne pas contrôler. | **Pas de contrôle** : reconduction tacite (D-09), aucune résiliation dans la base ; et la table s'arrête au 30/09/2026 pour les mensuels, donc un contrôle à `NOW()` les refuserait à tort. |
| **D-16** C2, C3 | Que faire d'un appel incorrect (abonné, vélo, trajet ou station inexistant, station pleine…) ? | Modifier en partie ; refuser. | **Refus avec message explicite et `ROLLBACK`** : rien n'est modifié ; station pleine : le trajet reste en cours ; erreur MySQL imprévue captée par un handler. 22 appels testés (C5), 22 conformes, base remise à l'identique. |
| **D-17** C4 | Où est le vélo après une maintenance ? | Station d'origine ; station la plus vide ; « disponible » sans station. | **« Disponible », sans station** (= D-01) : l'atelier n'est dans aucune station, et la station d'origine peut être pleine. `replacer_velo` le remet dans une station non pleine. Il reste en maintenance si une autre intervention est ouverte ; une intervention sur un vélo en trajet est refusée. |
| **D-18** C2, C3, E | Deux appels simultanés (même vélo, dernière place libre) ? | Ne rien faire ; compter sur les index uniques ; verrouiller. | **`SELECT … FOR UPDATE`** dans la transaction : le second appel attend, puis voit l'état à jour. Les index uniques de A2 servent de filet de sécurité. |

### Partie D — Diagnostic

| N° | Question | Options envisagées | Choix et raison |
|---|---|---|---|
| **D-19** D1 à D5 | Certains défauts ne se voient plus après le nettoyage (D3 : 0 trajet négatif sur la base travail). Sur quelle base les prouver ? | La base brute seule ; la base nettoyée seule ; les deux. | **Les deux** : preuve exécutable dans `05` sur la base travail, chiffres de la base brute en commentaire (D3 : 17 trajets négatifs, mars 32,38 au lieu de 32,56 ; D2 : 213 au lieu de 247). `05` ne tourne pas sur la base brute (D5 y créerait un index). |

## 2. Déclaration d'usage de l'IA

La dernière colonne est remplie par chaque membre, après avoir rejoué et compris le résultat sur notre base. Le détail de chaque demande figure dans `ia_log.md` (dépôt du groupe).

| Question | Outil utilisé | Ce que j'ai demandé | Ce que j'ai vérifié ou corrigé |
|---|---|---|---|
| Organisation, mise en place (Thomas) | Claude (claude.ai), Claude Code | Comprendre le sujet, planifier le travail ; organiser la repo, écrire les scripts de rejeu (`rejouer`) | [à remplir par Thomas] |
| A1 (Thomas) | Claude (claude.ai), Claude Code | Repérer les anomalies et écrire le nettoyage ; recalculer avec notre graine ; options pour le vélo 27 et les trajets « en cours » | [à remplir par Thomas] |
| A2, A3 (Thomas) | Claude (claude.ai), Claude Code | Contraintes, index, erreurs MySQL ; table `abonnements` et migration | [à remplir par Thomas] |
| B : paramètres, B3, B6, B8, B9, B10a, B10b (Antoni) | Claude | Explication des paramètres, durée d'un trajet, coût au-dessus de la moyenne, semaine précédente, `WITH RECURSIVE`, paires non comptées deux fois, trajet précédent sans `LAG` | [à remplir par Antoni] |
| B1, B2, B5, B7, B9 ; chiffres de D (Thomas) | Claude Code | Relire B et D ; corriger B7 (égalités) et B9 (tout mois), filtres de dates ; remesurer les chiffres après la partie A | [à remplir par Thomas] |
| D1 à D5 (David) | [à déclarer par David] | [à déclarer par David] | [à remplir par David] |
| C1 à C5 (Thomas) | Claude Code | Options sur les zones d'ombre de C, écriture de la fonction, des procédures, des triggers et du scénario de test | [à remplir par Thomas] |
| Journal (Thomas) | Claude Code | Condenser le journal et le mettre en forme | [à remplir par Thomas] |

## 3. Fiche de contribution

| Membre | Partie principale | Ce que j'ai fait | Ce que j'ai relu ou testé |
|---|---|---|---|
| 1 — Thomas SANTOS | A, C, intégration | Partie A (`01_anomalies.sql`, `02_schema.sql`, D-01 à D-09) ; partie C (`04_programmation.sql`, `04_tests.sql`, D-13 à D-18) ; dépôt Git, scripts de rejeu, assemblage du journal | Relecture et rejeu de B et D ; corrections de B7 et B9, remesure des chiffres de B et D après la partie A |
| 2 — Antoni [NOM] | B | `03_requetes.sql` : B1 à B10 | [à compléter par Antoni] |
| 3 — David CHUEV | D | `05_diagnostic.sql` : D1 à D5, EXPLAIN avant et après, preuves sur les deux bases (D-19) | [à compléter par David] |
| 4 — Justin [NOM] | [à compléter] | [à compléter par Justin] | [à compléter par Justin] |
