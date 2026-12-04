@echo off
chcp 65001 >nul
rem Запуск игры "Выживание на острове" в отдельном окне браузера
set GAME=%~dp0SurvivalOnIsland.html
where msedge >nul 2>nul && (start "" msedge --app="file:///%GAME%" --start-maximized & exit /b)
if exist "%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe" (start "" "%ProgramFiles(x86)%\Microsoft\Edge\Application\msedge.exe" --app="file:///%GAME%" --start-maximized & exit /b)
if exist "%ProgramFiles%\Google\Chrome\Application\chrome.exe" (start "" "%ProgramFiles%\Google\Chrome\Application\chrome.exe" --app="file:///%GAME%" --start-maximized & exit /b)
start "" "%GAME%"
