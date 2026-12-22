<#
=====================================================================
 rejouer.ps1 — recrée une base vierge et rejoue le projet (Windows)

 Usage, depuis la racine de la repo :
   scripts\rejouer                                  -> graine du groupe 12507072, velocite_travail
   scripts\rejouer 12507072                         -> velocite_travail : génération + 01..05
   scripts\rejouer 12507072 velocite_brut -Brut     -> génération seule (base jamais modifiée)
 (scripts\rejouer.cmd lance ce fichier ; dans PowerShell : .\scripts\rejouer.ps1 12507072)

 Étapes : 1. DROP + CREATE de la base (elle doit s'appeler velocite_...)
          2. copie de sql\velos_generation.sql avec la graine injectée (l'original n'est
             jamais modifié), puis exécution de la copie
          3. exécution de sql\01_*.sql à sql\05_*.sql, dans l'ordre, s'ils existent
 Le client mysql, quand il lit un fichier, s'arrête à la PREMIÈRE erreur : le script
 s'arrête alors aussi et affiche l'erreur. Sorties complètes : logs\<base>\

 Connexion : aucun mot de passe ici. Le client lit le login-path « client » enregistré
 avec mysql_config_editor. Pour un autre login-path : $env:MYSQL_LOGIN_PATH = "nom"
=====================================================================
#>
param(
    [string]$Graine = '12507072',   # graine du groupe par défaut
    [string]$Base = 'velocite_travail',
    [switch]$Brut
)
$ErrorActionPreference = 'Stop'

function Stop-Script([string]$message) { Write-Host "Erreur : $message" -ForegroundColor Red; exit 1 }

if ($Graine -notmatch '^\d+$') { Stop-Script 'la graine doit être un nombre entier.' }
if ($Base -notmatch '^velocite_[a-z0-9_]+$') { Stop-Script "par sécurité, la base doit s'appeler velocite_... (reçu : $Base)." }

$racine = Split-Path -Parent $PSScriptRoot
$dossierSql = Join-Path $racine 'sql'
$logs = Join-Path (Join-Path $racine 'logs') $Base
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$copie = Join-Path $logs "velos_generation_graine_$Graine.sql"

# Client mysql : dans le PATH, sinon dans le dossier d'installation standard de MySQL.
$mysql = (Get-Command mysql -ErrorAction SilentlyContinue).Source
if (-not $mysql) {
    $trouve = Get-ChildItem 'C:\Program Files\MySQL\MySQL Server 8*\bin\mysql.exe' -ErrorAction SilentlyContinue |
              Sort-Object FullName -Descending | Select-Object -First 1
    if ($trouve) { $mysql = $trouve.FullName } else { Stop-Script 'client mysql introuvable (MySQL 8 est-il installé ?).' }
}
$opts = @()
if ($env:MYSQL_LOGIN_PATH) { $opts += "--login-path=$($env:MYSQL_LOGIN_PATH)" }   # doit être la 1re option
$opts += '--default-character-set=utf8mb4'

# Exécute un fichier SQL dans la base ; s'arrête à la première erreur.
function Invoke-FichierSql([string]$fichier) {
    $nom = [IO.Path]::GetFileNameWithoutExtension($fichier)
    $log = Join-Path $logs "$nom.log"
    $err = Join-Path $logs "$nom.err"
    Write-Host ('  {0,-36} ' -f [IO.Path]::GetFileName($fichier)) -NoNewline
    # Start-Process transmet le fichier octet par octet : pas de problème d'accents.
    $p = Start-Process -FilePath $mysql -ArgumentList ($opts + @('--table', '--show-warnings', $Base)) `
         -RedirectStandardInput $fichier -RedirectStandardOutput $log -RedirectStandardError $err `
         -NoNewWindow -Wait -PassThru
    Get-Content -LiteralPath $err -Encoding UTF8 | Add-Content -LiteralPath $log -Encoding UTF8
    Remove-Item -LiteralPath $err
    if ($p.ExitCode -ne 0) {
        Write-Host 'ÉCHEC' -ForegroundColor Red
        Write-Host "----- fin de $log -----"
        Get-Content -LiteralPath $log -Tail 15 -Encoding UTF8
        Stop-Script "corriger $([IO.Path]::GetFileName($fichier)) puis relancer."
    }
    Write-Host 'OK' -ForegroundColor Green
    return $log
}

Write-Host "== Base $Base, graine $Graine"
$version = & $mysql @opts -N -e 'SELECT VERSION();'
if ($LASTEXITCODE -ne 0) { Stop-Script 'connexion à MySQL impossible (voir le message ci-dessus).' }
if ($version -notmatch '^8\.' -or $version -match 'MariaDB') { Stop-Script "il faut MySQL 8, pas « $version »." }
& $mysql @opts -e "DROP DATABASE IF EXISTS $Base; CREATE DATABASE $Base CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci;"
if ($LASTEXITCODE -ne 0) { Stop-Script "impossible de recréer la base $Base." }

# Graine injectée dans une COPIE (on ne touche jamais à sql\velos_generation.sql).
$texte = [IO.File]::ReadAllText((Join-Path $dossierSql 'velos_generation.sql'), [Text.Encoding]::UTF8)
$ligneGraine = [regex]'(?m)^SET @seed = \d+;'
if ($ligneGraine.Matches($texte).Count -ne 1) { Stop-Script 'ligne « SET @seed = ...; » introuvable dans velos_generation.sql.' }
$texte = $ligneGraine.Replace($texte, "SET @seed = $Graine;", 1)
[IO.File]::WriteAllText($copie, $texte, (New-Object Text.UTF8Encoding $false))   # UTF-8 sans BOM

$log = Invoke-FichierSql $copie
Write-Host '  Comptage (attendu 12 / 40 / 306 / 2500 / 120) :'
Get-Content -LiteralPath $log -Tail 9 -Encoding UTF8 | ForEach-Object { "    $_" }

if (-not $Brut) {
    Get-ChildItem -LiteralPath $dossierSql -Filter '0*.sql' |
        Where-Object { $_.Name -match '^0[1-5]_' } | Sort-Object Name |
        ForEach-Object { $null = Invoke-FichierSql $_.FullName }
}
Write-Host "== Terminé sans erreur. Sorties : logs\$Base\" -ForegroundColor Green
