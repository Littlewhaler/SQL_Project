# Journal de décisions détaillé — Projet VéloCité

Version détaillée (non rendue) : `journal.md` en est la version condensée, source de `journal.pdf`.
Pour chaque zone d'ombre : la question, les options, le choix, la raison.
Chiffres obtenus sur notre base (graine 12507072). Principes communs : on n'invente aucune donnée ; toute ligne retirée
est d'abord archivée avec son motif ; ce qu'on ne peut pas trancher est conservé et signalé (vue `v_audit`, 24 contrôles).

## Décisions

### D-01 — Dans quel état est un vélo qui sort de maintenance ? (A1, C4)
- **Question.** Le vélo 27 est « en_maintenance » avec une intervention (n° 96) ouverte depuis le 13/01/2026, mais il a
  fait 62 trajets à partir du 06/03/2026. 01 clôture l'intervention au 06/03 (jour du premier trajet suivant). Que devient
  l'état du vélo ?
- **Options.** (1) Le laisser « en_maintenance » : notre nettoyage créerait une anomalie (vélos en maintenance sans
  intervention ouverte : 4 → 5). (2) Le remettre « disponible », sans station. (3) Ne pas clôturer l'intervention : contredit
  les 62 trajets. (4) « hors_service » : rien ne l'indique.
- **Choix : (2).** Clôturer une intervention remet le vélo en service, sans station, et l'ancien état est tracé dans
  `velos_remises_en_service` (1 ligne).
- **Raison.** Une seule règle pour tout le projet : c'est celle que le trigger de C4 appliquera. Sans station, car on ne
  sait pas où le vélo a été déposé.

### D-02 — Abonnés inscrits deux fois (A1)
- **Question.** 6 abonnés (324 à 574) ont le même e-mail qu'un abonné existant, en majuscules, et les mêmes informations.
  Doublons ou homonymes ?
- **Options.** Chercher par nom et prénom (84 couples partagés par 247 abonnés : faux doublons, 400 combinaisons pour
  300 personnes) ; chercher par e-mail à la casse près et mêmes informations.
- **Choix.** E-mail + mêmes informations ; on garde l'inscription la plus ancienne, le doublon est archivé
  (`abonnes_doublons`, 6 lignes) puis supprimé ; e-mails stockés en minuscules.
- **Raison.** Seul l'e-mail identifie une personne ; la collation `utf8mb4_0900_ai_ci` ignore la casse, donc `UNIQUE(email)`
  était refusé (erreur 1062) tant que les doublons restaient.

### D-03 — Trajets dont la fin précède le début, trajets d'un abonné inexistant (A1, A2)
- **Question.** 17 trajets ont une durée négative ; 6 trajets appartiennent à l'abonné 9003, qui n'existe pas.
- **Options.** Inverser début et fin, ou mettre la fin à NULL (invente une durée, ou en fait des trajets « en cours ») ;
  rattacher à un autre abonné (invente) ; archiver.
- **Choix.** Archivés dans `trajets_rejetes` avec leur motif (23 lignes), puis supprimés.
- **Raison.** Leur durée ou leur payeur est inconnu ; ils ne sont pas « valides » (§4.1), donc les statistiques n'y perdent
  rien ; le CHECK `fin > debut` (erreur 3819) et la clé étrangère vers `abonnes` (erreur 1452) l'exigent.

### D-04 — Interventions sans date de fin (A1)
- **Question.** 10 interventions n'ont pas de date de fin (« non terminée » selon le sujet), mais chaque vélo a ensuite
  roulé (de 6 à 68 trajets valides).
- **Options.** Les laisser ouvertes (le vélo serait en réparation tout en roulant) ; inventer une durée de réparation ;
  clôturer au jour du premier trajet suivant.
- **Choix.** Clôture au jour du premier trajet suivant, tracée dans `maintenances_clotures_estimees` (10 lignes). Une
  intervention sans trajet ensuite resterait ouverte (aucune ici).
- **Raison.** C'est une borne sûre : ce jour-là au plus tard, le vélo roulait de nouveau.

### D-05 — Coûts de maintenance manquants (A1)
- **Question.** 7 interventions ont un coût NULL.
- **Options.** 0 (faux, tire les moyennes vers le bas) ; moyenne du même type (invente) ; NULL conservé.
- **Choix.** NULL conservé (« inconnu »), autorisé par le schéma.
- **Raison.** NULL dit la vérité ; SUM et AVG l'ignorent : le coût total d'un vélo concerné est un minimum (B6, D1).

### D-06 — Trajets qui se chevauchent sur un même vélo, trajets pendant une intervention (A1)
- **Question.** 109 paires de trajets valides se chevauchent sur un même vélo (207 trajets, 8,4 %) ; 92 trajets commencent
  strictement pendant une intervention clôturée.
- **Options.** Supprimer l'un des deux trajets (lequel ?) ; tout supprimer (fausse les statistiques) ; conserver et signaler.
- **Choix.** Conservés et signalés (contrôles 9 et 10 de `v_audit`) ; analysés en B10.
- **Raison.** Rien ne permet de savoir quel trajet est faux ; une contrainte ne peut pas l'interdire (il faudrait un trigger).

### D-07 — Vélos « en_maintenance » sans intervention ouverte (A1)
- **Question.** 4 vélos (11, 25, 31, 32) sont « en_maintenance » sans intervention ouverte.
- **Options.** Les remettre « disponibles » (dans quelle station ?) ; créer une intervention (à quelle date ?) ; conserver.
- **Choix.** Conservés et signalés (contrôle 7).
- **Raison.** Aucune donnée ne dit quand la réparation a commencé ni où remettre le vélo.

### D-08 — Trajets « en cours » depuis des mois (A1)
- **Question.** Les 6 trajets sans fin ni station d'arrivée sont présentés comme « en cours ». Mais pour chacun, le même
  vélo et le même abonné ont commencé d'autres trajets après (base brute : de 9 à 53 pour le vélo, de 1 à 9 pour l'abonné ;
  le trajet 2497 date du 13/04, et son vélo a roulé 45 fois depuis). Sont-ils vraiment en cours ?
- **Options.** (a) Les garder et retirer leur vélo de sa station : contredit les trajets suivants. (b) Les archiver comme
  jamais clôturés. (c) Les clôturer à une heure estimée : invente une durée et un montant.
- **Choix : (b).** Archivés dans `trajets_rejetes` (6 lignes, contrôle 18 de `v_audit`) ; les vélos restent dans leur station.
- **Raison.** La suite des données prouve que le vélo est revenu ; la durée est inconnue, comme en D-03. Les statistiques
  n'y perdent rien (un trajet non terminé n'est pas valide). Effet de bord utile : les vélos 20 et 21, « hors_service »,
  n'étaient plus en trajet ; les vélos 1, 18 et 30 restent empruntables pour C2.

### D-09 — Durée de validité d'un abonnement (A3)
- **Question.** Rien ne dit quand un abonnement expire (§4.3).
- **Hypothèses.** Ticket : paiement à l'usage, sans échéance. Mensuel : un mois à partir de l'inscription, reconduit
  tacitement ; annuel : un an, reconduit tacitement. Reconduction constatée jusqu'au dernier trajet enregistré (31/08/2026).
  Aucun changement de formule (la base ne garde que la formule actuelle).
- **Raison.** Les inscriptions vont de janvier 2025 à février 2026 et les trajets de mars à août 2026 : sans reconduction,
  45,9 % des trajets (1 134) tomberaient hors abonnement, alors que les abonnés continuent à rouler. Avec nos hypothèses :
  0 trajet hors abonnement ; 1 750 périodes migrées par `INSERT ... SELECT` (CTE récursive).

### D-10 — B2 : qui est « abonné de formule mensuel » en mars ? (B)
- **Question.** La base ne garde que la formule actuelle ; un abonné mensuel l'était-il déjà en mars ?
- **Choix.** Formule actuelle, sans condition de date : avec nos hypothèses de A3 (aucun changement de formule,
  reconduction tacite), les 109 abonnés mensuels ont tous une période valide en mars (vérifié dans `abonnements`). 22 lignes.

### D-11 — B7 : deux trajets aussi longs pour un même abonné (B)
- **Question.** Le sujet veut un seul trajet par abonné ; l'abonné 261 a deux trajets de 28 min (981 et 2159).
- **Options.** Les garder tous les deux (16 lignes au lieu de 15 : contraire au sujet) ; en choisir un.
- **Choix.** `ROW_NUMBER()` : le plus long, puis le plus ancien, puis le plus petit identifiant (trajet 981). 15 lignes.

### D-12 — B6 et D1 : moyenne des coûts et « nombre de trajets » (B, D)
- **B6.** Moyenne des coûts totaux sur les 40 vélos, un vélo sans maintenance comptant 0 ; les 7 coûts inconnus (NULL,
  D-05) ne sont pas additionnés : le total d'un vélo concerné est un minimum. 18 lignes.
- **D1.** L'objectif dit « nombre de trajets » sans « valides » : la correction compte tous les trajets, comme la requête
  d'origine, pour ne corriger que ses défauts (jointure interne, multiplication des lignes, NULL au lieu de 0).

### D-13 — C1 : que renvoie `tarif_trajet` pour une entrée invalide ? (C)
- **Question.** Durée nulle, négative ou inconnue ; formule ou type de vélo inconnus.
- **Options.** (1) 0 € ; (2) une erreur (`SIGNAL`) ; (3) `NULL`.
- **Choix : (3) `NULL`**, qui veut dire « montant indéterminable ». Un 0 ferait croire à un trajet gratuit et fausserait
  les recettes ; une erreur ferait échouer toute une requête (par exemple le calcul des 2 471 montants) pour une seule
  ligne fausse. Formule et type sont comparés sans tenir compte de la casse, comme le CHECK de `abonnes.formule`.
  Table de tests : 21 cas, 21 OK (dont 10/11, 30/31, 45/46 min, plafond, électrique en période gratuite).

### D-14 — C3 : comment compter les minutes d'un trajet ? (C)
- **Question.** `TIMESTAMPDIFF(MINUTE, …)` tronque les secondes : 10 min 30 s compteraient 10 min, soit une tranche.
- **Options.** (1) Minutes tronquées ; (2) minutes arrondies ; (3) minutes entamées (`CEIL(secondes / 60)`).
- **Choix : (3)**, cohérent avec la règle des tranches *entamées* (§4.2). Testé : 10 min 30 s en ticket = 11 min = 2,00 €.
  Nos données n'ont aucune seconde (0 trajet où les deux mesures diffèrent) : les chiffres de B ne changent pas.
  Un trajet dont la fin n'est pas après le début (rendu dans la même seconde, horloge décalée : « fin avant le
  début ») est refusé et reste en cours, comme l'exige la contrainte `ck_trajets_duree` de A2.

### D-15 — C2 : contrôler l'expiration de l'abonnement ? (C)
- **Options.** (1) Refuser l'emprunt hors période d'abonnement ; (2) ne pas contrôler.
- **Choix : (2).** Avec la reconduction tacite (D-09), un abonné reste couvert tant qu'il n'a pas résilié, et la base
  ne connaît aucune résiliation. Contrôler la table `abonnements` serait même faux : ses périodes ne sont générées que
  jusqu'au dernier trajet (31/08/2026 ; dernière période mensuelle finie le 30/09/2026), donc un emprunt daté de `NOW()` serait
  refusé à tort aux abonnés mensuels. Le sujet ne demande pas ce contrôle dans C2. À revoir si une résiliation était
  ajoutée au modèle.

### D-16 — C2, C3 : que faire d'un appel incorrect ? (C)
- **Choix.** Refus avec un message explicite et `ROLLBACK` : rien n'est modifié. Station pleine pour C3 : le trajet
  reste en cours, l'abonné peut rendre le vélo ailleurs. Les places occupées sont comptées sur tous les vélos présents.
  Chaque vérification remplit le message ; à la fin, `COMMIT` si le message commence par « OK », sinon `ROLLBACK`.
  Paramètre NULL : message explicite (`IFNULL`). Erreur MySQL imprévue : handler (`ROLLBACK` et message), sans quoi la
  transaction resterait ouverte. 31 appels testés (C5 : 10 réussis, 21 refusés), 31 conformes, base remise à l'identique.

### D-17 — C4 : où est le vélo après une maintenance ? (C, confirme D-01)
- **Options.** (1) Retour dans sa station d'origine ; (2) dans la station la plus vide ; (3) « disponible », sans station.
- **Choix : (3)**, la règle déjà appliquée au vélo 27 en A1 (D-01) : en changer créerait une incohérence. L'atelier ne
  se trouve dans aucune station, et la station d'origine peut être pleine entre-temps. Pour qu'il redevienne
  réellement *utilisable*, `replacer_velo` le remet dans une station non pleine (mêmes contrôles que C3 ; testé en C5 :
  station pleine, vélo déjà en station, vélo en maintenance ou en trajet refusés).
  Précisions : s'il reste une autre intervention ouverte, le vélo reste « en_maintenance » ; un vélo déclaré
  « hors_service » entre-temps le reste ; ouvrir une intervention sur un vélo en cours de trajet est refusé (on le
  restitue d'abord ; `SIGNAL`, erreur 1644). Deux triggers (ouverture ; clôture, qui gère aussi la réouverture d'une
  intervention, date de fin remise à NULL, comme une ouverture) et un troisième pour la suppression d'une intervention
  ouverte (traitée comme une clôture, sinon le vélo resterait bloqué « en_maintenance »). Un vélo « hors_service » sur
  lequel on ouvre une intervention passe « en_maintenance » puis « disponible » : réparer, c'est remettre en service ;
  si la réparation échoue, l'équipe le repasse « hors_service ». Les triggers ne touchent que les modifications futures ; 01 a mis l'existant en cohérence.

### D-18 — C2, C3 : deux appels simultanés (C, prépare E)
- **Question.** Deux personnes empruntent le même vélo, ou rendent un vélo dans la dernière place libre, en même temps.
- **Choix.** `SELECT … FOR UPDATE` dans la transaction : les lignes de l'abonné et du vélo (C2), du trajet et de la
  station (C3) sont verrouillées jusqu'au `COMMIT` ; le second appel attend, puis voit l'état à jour et est refusé.
  Vérifié le 22/12 avec deux sessions et des copies avec `SLEEP(5)` : la seconde attend la fin de la première, puis
  « vélo dans aucune station ». Sans le verrou de l'abonné, un même abonné sur deux vélos s'arrêtait sur l'erreur 1062 ;
  sans celui du trajet, un même trajet rendu deux fois donnait deux « OK » (vélo dans la station du second appel).
  Le comptage des vélos d'une station (C3, `replacer_velo`) est lui aussi `FOR UPDATE` : en lecture ordinaire, le second
  appel comptait sur la photo prise avant son attente, et deux retours sur la dernière place répondaient « OK » (6 vélos
  pour 5 places, mesuré après relecture le 22/12).
  Les vérifications sont des `SELECT COUNT(*) INTO` : une condition `IF EXISTS (SELECT …)` pose un verrou partagé
  caché, cause d'un *deadlock* (mesuré en E, expérience E7).
  Les index uniques de A2 (un trajet en cours par abonné et par vélo) restent un filet de sécurité.

### D-19 — Partie D : sur quelle base prouver les défauts ? (D, David ; structure S1)
- **Question.** Certains défauts ne se voient plus après le nettoyage de A : sur la base travail, D3 ne trouve aucun
  trajet de durée négative, et sa requête d'origine y donne le bon résultat « par hasard ».
- **Options.** (1) Prouver seulement sur la base brute ; (2) seulement sur la base nettoyée ; (3) les deux.
- **Choix : (3).** Chaque preuve est exécutable dans `05` sur la base travail ; les chiffres de la base brute figurent en
  commentaire (D3 : 17 trajets négatifs, moyenne de mars 32,38 au lieu de 32,56 ; D2 : 213 au lieu de 247 ; EXPLAIN de D5
  sans index : 2 500 lignes lues). `05` ne doit pas être exécuté sur `velocite_brut` : D5 y créerait un index.
- **Raison.** La fiche individuelle porte sur la base brute ; le correcteur peut rejouer chaque preuve.
