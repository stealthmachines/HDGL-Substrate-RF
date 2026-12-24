@echo off
rem drop-iso: every .iso in the isos folder onto the rfOS stick plugged into this PC
rem (asks for Administrator: raw disk writes past 2 GB only, each ISO read back and compared)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0drop-iso.ps1" %*
