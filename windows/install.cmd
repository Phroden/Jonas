@echo off
rem Installerer Jonas for Windows: dobbeltklikk paa denne fila.
rem Starter install.ps1 med -ExecutionPolicy Bypass, saa Windows ikke stopper skriptet fordi det er lastet ned.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
