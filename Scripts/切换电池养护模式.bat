@echo off
set "DIR=%~dp0"
"C:\Program Files\PowerShell\7\pwsh.exe" -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; try { $f = Get-ChildItem -LiteralPath $env:DIR -Filter '*Battery*.ps1' | Select-Object -First 1 -ExpandProperty FullName; if (-not $f) { throw 'Cannot find *Battery*.ps1 in script folder.' }; Start-Process 'C:\Program Files\PowerShell\7\pwsh.exe' -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File', ([char]34 + $f + [char]34)) } catch { if ($_.Exception.NativeErrorCode -eq 1223) { exit 0 }; Write-Host $_.Exception.Message -ForegroundColor Red; exit 1 }"
if errorlevel 1 pause
