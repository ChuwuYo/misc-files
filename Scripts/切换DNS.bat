@echo off
chcp 65001 >nul
set "SCRIPT=%~dp0一键切换DNS.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File', $env:SCRIPT)"
