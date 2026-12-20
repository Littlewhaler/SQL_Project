@echo off
rem Raccourci pour l'invite de commandes Windows : scripts\rejouer 12507072 [base] [-Brut]
rem Lance rejouer.ps1 sans avoir à modifier la politique d'exécution de PowerShell.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0rejouer.ps1" %*
exit /b %ERRORLEVEL%
