@echo off
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell.exe -Verb RunAs -WorkingDirectory (Get-Location).Path -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','run_uninstall.ps1'"
