@echo off
rem Rendu degrade (OpenGL) pour les postes sans Vulkan/Direct3D 12 recents.
start "" "%~dp0BreachCulture.exe" --rendering-method gl_compatibility
