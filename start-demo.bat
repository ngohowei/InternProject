@echo off
title InternProject - DEMO server
set DEMO_MODE=true
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-wifi.ps1"
