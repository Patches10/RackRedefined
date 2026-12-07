@echo off
rem Runs fly-demo.ps1 even when PowerShells script policy would block it.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0fly-demo.ps1" %*
