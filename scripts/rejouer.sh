#!/usr/bin/env bash
# =====================================================================
#  rejouer.sh — recrée une base vierge et rejoue le projet (Mac / Linux)
#
#  Usage (depuis la racine de la repo) :
#    scripts/rejouer.sh                                  -> graine du groupe 12507072, velocite_travail
#    scripts/rejouer.sh <graine>                         -> velocite_travail : génération + 01..05
#    scripts/rejouer.sh <graine> <base>                  -> idem dans <base>
#    scripts/rejouer.sh <graine> velocite_brut --brut    -> génération seule (base jamais modifiée)
#
#  Étapes : 1. DROP + CREATE de la base (elle doit s'appeler velocite_...)
#           2. copie de sql/velos_generation.sql avec la graine injectée (l'original n'est
#              jamais modifié), puis exécution de la copie
#           3. exécution de sql/01_*.sql à sql/05_*.sql, dans l'ordre, s'ils existent
#  Le client mysql, quand il lit un fichier, s'arrête à la PREMIÈRE erreur : le script
#  s'arrête alors aussi et affiche l'erreur. Sorties complètes : logs/<base>/
#
#  Connexion : aucun mot de passe ici. Le client lit ~/.my.cnf ou le login-path « client »
#  de mysql_config_editor. Pour un autre login-path : MYSQL_LOGIN_PATH=nom scripts/rejouer.sh ...
# =====================================================================
set -euo pipefail

usage() { sed -n '4,8p' "$0" | sed 's/^#  //'; exit 2; }

graine="${1:-12507072}"            # graine du groupe par défaut
base="${2:-velocite_travail}"; mode="${3:-}"
[[ "$graine" =~ ^[0-9]+$ ]] || { echo "Erreur : la graine doit être un nombre entier." >&2; usage; }
[[ "$base" =~ ^velocite_[a-z0-9_]+$ ]] || { echo "Erreur : par sécurité, la base doit s'appeler velocite_... (reçu : $base)." >&2; exit 2; }
[[ -z "$mode" || "$mode" == "--brut" ]] || usage

racine="$(cd "$(dirname "$0")/.." && pwd)"
logs="$racine/logs/$base"; mkdir -p "$logs"
copie="$logs/velos_generation_graine_$graine.sql"

mysql_cmd=(mysql)
[[ -n "${MYSQL_LOGIN_PATH:-}" ]] && mysql_cmd+=("--login-path=$MYSQL_LOGIN_PATH")   # doit être la 1re option
mysql_cmd+=(--default-character-set=utf8mb4 --table)

# Exécute un fichier SQL dans la base ; s'arrête à la première erreur.
executer() {
  local fichier="$1" log="$logs/$(basename "$1" .sql).log"
  printf '  %-32s ' "$(basename "$1")"
  if "${mysql_cmd[@]}" --show-warnings "$base" < "$fichier" > "$log" 2>&1; then
    echo "OK"
  else
    echo "ÉCHEC"
    echo "----- fin de $log -----"; tail -n 15 "$log"
    echo "Arrêt : corriger $(basename "$1") puis relancer." >&2
    exit 1
  fi
}

echo "== Base $base, graine $graine"
"${mysql_cmd[@]}" -e "SELECT VERSION() AS version_mysql;" \
  | grep -q '| 8\.' || { echo "Erreur : il faut MySQL 8 (et pas MariaDB)." >&2; exit 1; }
"${mysql_cmd[@]}" -e "DROP DATABASE IF EXISTS \`$base\`;
  CREATE DATABASE \`$base\` CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;"

# Graine injectée dans une COPIE (on ne touche jamais à sql/velos_generation.sql).
sed -E "s/^SET @seed = [0-9]+;/SET @seed = $graine;/" "$racine/sql/velos_generation.sql" > "$copie"
[[ "$(grep -cE "^SET @seed = $graine;" "$copie")" == 1 ]] \
  || { echo "Erreur : ligne « SET @seed = ...; » introuvable dans velos_generation.sql." >&2; exit 1; }

executer "$copie"
echo "  Comptage (attendu 12 / 40 / 306 / 2500 / 120) :"
tail -n 9 "$logs/$(basename "$copie" .sql).log" | sed 's/^/    /'

if [[ "$mode" != "--brut" ]]; then
  shopt -s nullglob
  for f in "$racine"/sql/0[1-5]_*.sql; do executer "$f"; done
fi
echo "== Terminé sans erreur. Sorties : logs/$base/"
