@echo off
title Quetra FR Telsiz
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0quetra_fr_telsiz\telsiz.ps1"
if errorlevel 1 pause
