# Journal de décisions — Projet VéloCité

Source de `journal.pdf` (2 pages maximum). Pour chaque zone d'ombre : la question, les options, le choix, la raison.
Les chiffres viennent de notre base (graine 12507072).

## Décisions

### D-01 — Dans quel état est un vélo qui sort de maintenance ? (A1, C4)
- **Question.** Le vélo 27 est « en_maintenance » avec une intervention (n° 96) ouverte depuis le 13/01/2026, mais il a
  fait 62 trajets à partir du 06/03/2026 et il est pris par un trajet en cours. 01 clôture l'intervention au 06/03 (jour du
  premier trajet suivant). Que devient l'état du vélo ?
- **Options.** (1) Le laisser « en_maintenance » : notre nettoyage créerait une anomalie (vélos en maintenance sans
  intervention ouverte : 4 → 5). (2) Le remettre « disponible », sans station. (3) Ne pas clôturer l'intervention : contredit
  les 62 trajets. (4) « hors_service » : rien ne l'indique.
- **Choix : (2).** Clôturer une intervention remet le vélo en service, sans station, et l'ancien état est tracé dans
  `velos_remises_en_service` (1 ligne).
- **Raison.** Une seule règle pour tout le projet : c'est celle que le trigger de C4 appliquera. Sans station, car on ne
  sait pas où le vélo a été déposé et qu'un vélo en trajet est « disponible et hors station » (C2, 01 §4b).
