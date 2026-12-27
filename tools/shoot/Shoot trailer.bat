@echo off
cd /d "%~dp0..\.."
python tools\shoot\shoot.py %*
pause
