@echo off
title Flow Desktop Launcher
echo ==========================================================
echo  Flow Desktop Launcher
echo  Requesting Administrator privileges to setup and launch...
echo ==========================================================
powershell -NoProfile -ExecutionPolicy Bypass -Command "Start-Process powershell -Verb RunAs -ArgumentList '-NoExit -ExecutionPolicy Bypass -File """%~dp0scripts\setup_and_launch.ps1"""'"
